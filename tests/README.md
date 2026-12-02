# Hide Anything - tests

These tests run the addon's real Lua files against a stubbed WoW environment, so
they need no game. They check logic (profiles, backups, peek, auto-profiles,
custom frames, CVars, the hiding rules for action bars and bag windows, the
settings page, the diagnostic report ...) and that every `.lua` file parses.

**They do not replace playing the game.** The stubs record calls; they cannot
show how a window looks or how Blizzard's own code reacts. A passing run means
"the addon does what it is meant to do against these stubs", not "it works in
the client".

## Running

WoW uses Lua 5.1, so the tests need **Lua 5.1 or LuaJIT** (Lua 5.2+ will not
work). From the addon folder:

```
python tests/run.py                  # everything: syntax check + all test files
python tests/run.py doctor           # only files whose name contains "doctor"
python tests/run.py --list           # list the test files
python tests/run.py --lua PATH       # use this Lua 5.1 executable or library
```

`PATH` (or the `LUA51` environment variable) can be an executable (`luajit`,
`lua5.1`) or a shared library (`lua51.dll`, `liblua5.1.so`, `liblua5.1.dylib`).
Without it the runner looks for `luajit`, `lua5.1`, `lua51` or `lua` on `PATH`
(only if they report Lua 5.1 / LuaJIT), then for a Lua 5.1 library the system
can load.

Exit status: `0` all passed, `1` a test or the syntax check failed, `2` no Lua
5.1 found.

Only the library mode (a shared library driven through Python's `ctypes`) has
been exercised so far; the executable mode is simple but untested.

## Layout

Every `test_*.lua` file is self-contained and runs in a fresh Lua state: it
builds a small WoW stub environment, loads the addon files it needs from the
folder named by `HA_DIR` (the runner sets it), and prints `FAIL: ...` lines and a
final `DONE...: N passed, M failed` line, which the runner reads.

| file | covers |
| --- | --- |
| `test_core_profiles.lua` | profiles, copy / rename, auto-profiles, slash commands, `/hide list` |
| `test_backups_peek.lua` | safety copies, rollback, peek, per-character auto-profiles |
| `test_totem_catalog.lua`, `test_raid_panel_search.lua`, `test_catalog_extra.lua` | catalog entries, availability rules, search aliases |
| `test_settings_ui.lua` | the settings page (sidebar, pages, search across pages, changed markers, reset per option / page, overview, list of safety copies, window size and reset, fade duration, the page following the window width), keyboard shortcuts (modifiers, exact match, clashes, capture), favorites, custom frames in the list |
| `test_cvar_companions.lua`, `test_cvar_values.lua` | "NPC Names" companions, hide / show values, remembered values |
| `test_action_bars.lua` | action bars hidden by alpha only (taint), keeper, mouse input |
| `test_micro_menu_mouseover.lua` | micro menu / bags in mouseover mode, cursor outside the window |
| `test_custom_frames_bags.lua` | custom frames, migration, closed frames never forced open |
| `test_doctor.lua` | `/hide doctor`, `/hide bug` (links + report), the spec line |
| `test_spec_profiles.lua` | profiles per specialization: saved-data checks, switching on a spec change, a situation profile coming first, rename / delete, `/hide auto spec`, clients without specializations |
| `test_reliability.lua` | fades (combat, showing in between, mouseover), undo / redo of textures and profile loads, rules after showing a frame, frames that appear late, login message filter, `C_SpecializationInfo`, init steps that fail on their own |
| `test_window_ui.lua` | the whole window: tab icons, frame list sidebar and views (all, hidden, favorites, recent, own frames, one category), search, folding, rows inside cards, Show All / Reset All, status bar, profiles tab, about tab |
| `test_focus_mode.lua` | focus mode (hide everything but the favorites, and the way back) |
| `test_frame_identifier.lua` | `/hide id`: every named frame under the cursor (also ones that ignore the mouse), innermost first, wheel / Up / Down, click hides, Shift-click adds to Own frames, forbidden frames, frames that appear later |
| `test_locales.lua` | every translation: same placeholders as English, valid escape codes, formats without error |

## Adding a test

Copy the smallest existing file that loads the modules you need (the first
~100 lines are the stub environment and loader), keep the `ADDON_DIR` line as it
is, add `check("what should hold", condition)` lines, and end with
`print(("DONE: %d passed, %d failed"):format(passes, failures))`. When a bug is
reported and fixed, add the case that would have caught it.

Some files build on each other's stubs by copy, not by `require`; that is
deliberate, so each file runs alone and a failure points at one place.
