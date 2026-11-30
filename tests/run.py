#!/usr/bin/env python3
"""
Hide Anything - test runner.

Runs the addon's Lua against a stubbed WoW environment (no game needed) and
checks every .lua file for syntax errors. WoW uses Lua 5.1, so that is what the
tests need: PUC Lua 5.1 or LuaJIT. Lua 5.2+ will not work (the stubs use setfenv).

    python tests/run.py                   run everything
    python tests/run.py doctor            only test files whose name contains "doctor"
    python tests/run.py --lua PATH        use this Lua 5.1 executable or library
    python tests/run.py --list            list the test files

Finding Lua 5.1 (first hit wins):
    1. --lua PATH, or the LUA51 environment variable. An executable (lua5.1,
       luajit) or a shared library (lua51.dll, liblua5.1.so, liblua5.1.dylib).
    2. luajit / lua5.1 / lua51 / lua on PATH (only if it reports Lua 5.1 / LuaJIT).
    3. a Lua 5.1 shared library the system can load by name.

Exit status 0 = everything passed, 1 = a test or a syntax check failed,
2 = no usable Lua 5.1 was found.

This folder is not part of the addon: .pkgmeta in the addon folder keeps it out
of release packages.
"""
import ctypes
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON_DIR = os.path.dirname(HERE)

LIB_NAMES = ["lua51.dll", "lua5.1.dll", "liblua5.1.so.0", "liblua5.1.so", "liblua.so.5.1",
             "liblua5.1.dylib", "libluajit-5.1.so.2", "libluajit-5.1.dylib"]
EXE_NAMES = ["luajit", "lua5.1", "lua51", "lua"]
LIB_SUFFIXES = (".dll", ".so", ".dylib")


# ---------------------------------------------------------------------------
# ctypes engine: one fresh Lua state per script
# ---------------------------------------------------------------------------
def load_library(path):
    lib = ctypes.CDLL(path)
    lib.luaL_newstate.restype = ctypes.c_void_p
    lib.luaL_openlibs.argtypes = [ctypes.c_void_p]
    lib.luaL_loadfile.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
    lib.luaL_loadbuffer.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p]
    lib.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lib.lua_tolstring.restype = ctypes.c_char_p
    lib.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lib.lua_pushstring.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
    lib.lua_setfield.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_char_p]
    lib.lua_close.argtypes = [ctypes.c_void_p]
    return lib


def worker(lib_path, mode, target):
    """Child process: run one script (or syntax-check one file) in a fresh state."""
    lib = load_library(lib_path)
    state = lib.luaL_newstate()
    lib.luaL_openlibs(state)
    # LUA_GLOBALSINDEX is -10002 in Lua 5.1 / LuaJIT
    lib.lua_pushstring(state, ADDON_DIR.replace("\\", "/").encode())
    lib.lua_setfield(state, -10002, b"HA_DIR")
    if mode == "syntax":
        data = open(target, "rb").read()
        status = lib.luaL_loadbuffer(state, data, len(data), b"@" + os.path.basename(target).encode())
    else:
        status = lib.luaL_loadfile(state, target.encode())
        if status == 0:
            status = lib.lua_pcall(state, 0, 0, 0)
    if status:
        message = lib.lua_tolstring(state, -1, None)
        print(("SYNTAX FAIL: " if mode == "syntax" else "LUA ERROR: ") + (message or b"?").decode(errors="replace"))
        sys.stdout.flush()
        os._exit(1)
    sys.stdout.flush()
    os._exit(0)   # skip lua_close: the stubs leave cycles and some DLLs dislike teardown


# ---------------------------------------------------------------------------
# finding an engine
# ---------------------------------------------------------------------------
class Engine:
    def __init__(self, kind, path):
        self.kind, self.path = kind, path

    def label(self):
        return "%s (%s)" % (self.path, "library" if self.kind == "lib" else "executable")

    def run(self, mode, target):
        env = dict(os.environ, HA_DIR=ADDON_DIR.replace("\\", "/"), PYTHONIOENCODING="utf-8")
        if self.kind == "lib":
            cmd = [sys.executable, os.path.abspath(__file__), "--worker", self.path, mode, target]
        elif mode == "syntax":
            cmd = [self.path, "-e", "local f, e = loadfile(%r) if not f then print('SYNTAX FAIL: ' .. e) os.exit(1) end" % target.replace("\\", "/")]
        else:
            cmd = [self.path, target]
        proc = subprocess.run(cmd, capture_output=True, env=env, cwd=ADDON_DIR)
        out = (proc.stdout + proc.stderr).decode("utf-8", errors="replace")
        return proc.returncode, out


def is_lua51_executable(path):
    try:
        proc = subprocess.run([path, "-v"], capture_output=True, timeout=10)
    except Exception:
        return False
    text = (proc.stdout + proc.stderr).decode("utf-8", errors="replace")
    return "Lua 5.1" in text or "LuaJIT" in text


def can_load_lib(path):
    try:
        load_library(path)
        return True
    except Exception:
        return False


def find_engine(explicit):
    explicit = explicit or os.environ.get("LUA51")
    if explicit:
        if explicit.lower().endswith(LIB_SUFFIXES) or ".so" in os.path.basename(explicit):
            return Engine("lib", explicit) if can_load_lib(explicit) else None
        return Engine("exe", explicit) if is_lua51_executable(explicit) else None

    from shutil import which
    for name in EXE_NAMES:
        found = which(name)
        if found and is_lua51_executable(found):
            return Engine("exe", found)
    for name in LIB_NAMES:
        if can_load_lib(name):
            return Engine("lib", name)
    return None


# ---------------------------------------------------------------------------
# running
# ---------------------------------------------------------------------------
def lua_files():
    for root, _dirs, files in os.walk(ADDON_DIR):
        rel = os.path.relpath(root, ADDON_DIR)
        if rel == "tests" or rel.startswith("tests" + os.sep):
            continue
        for name in sorted(files):
            if name.endswith(".lua"):
                yield os.path.join(root, name)


def run_syntax(engine):
    failed = []
    count = 0
    for path in lua_files():
        count += 1
        code, out = engine.run("syntax", path)
        if code != 0 or "SYNTAX FAIL" in out:
            failed.append((os.path.relpath(path, ADDON_DIR), out.strip()))
    return count, failed


def run_test(engine, path):
    code, out = engine.run("test", path)
    problems = [line for line in out.splitlines()
                if line.startswith(("FAIL", "LUA ERROR", "LOAD ERROR", "UI ERROR"))]
    done = re.findall(r"DONE\w*:\s*(\d+) passed,\s*(\d+) failed", out)
    passed = int(done[-1][0]) if done else 0
    failed = int(done[-1][1]) if done else 0
    ok = code == 0 and bool(done) and failed == 0 and not problems
    if not done and not problems:
        problems.append("no result line - the test did not finish (exit code %s)" % code)
    return ok, passed, failed, problems


def main(argv):
    args = argv[1:]
    if args and args[0] == "--worker":
        worker(args[1], args[2], args[3])
        return 0

    lua_path = None
    pattern = None
    list_only = False
    i = 0
    while i < len(args):
        if args[i] == "--lua" and i + 1 < len(args):
            lua_path = args[i + 1]
            i += 2
        elif args[i] == "--list":
            list_only = True
            i += 1
        else:
            pattern = args[i]
            i += 1

    tests = sorted(f for f in os.listdir(HERE) if f.startswith("test_") and f.endswith(".lua"))
    if pattern:
        tests = [t for t in tests if pattern.lower() in t.lower()]
    if list_only:
        print("\n".join(tests))
        return 0

    engine = find_engine(lua_path)
    if not engine:
        print("No Lua 5.1 / LuaJIT found. Install one (e.g. 'luajit' or 'lua5.1') or point --lua / LUA51 at one.")
        return 2
    print("Lua engine:", engine.label())
    print("Addon folder:", ADDON_DIR)
    print()

    exit_code = 0
    if not pattern:
        count, failed = run_syntax(engine)
        print("%-34s %s" % ("syntax (%d files)" % count, "ok" if not failed else "FAILED"))
        for name, message in failed:
            print("    %s: %s" % (name, message))
            exit_code = 1

    total_passed = 0
    for name in tests:
        ok, passed, failed, problems = run_test(engine, os.path.join(HERE, name))
        total_passed += passed
        print("%-34s %s  (%d passed%s)" % (name, "ok" if ok else "FAILED", passed,
                                           (", %d failed" % failed) if failed else ""))
        for line in problems[:15]:
            print("    " + line)
        if not ok:
            exit_code = 1

    print()
    print("%d checks passed in %d test files%s" % (total_passed, len(tests),
          "" if exit_code == 0 else " - FAILURES above"))
    return exit_code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
