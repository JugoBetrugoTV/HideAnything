-- Localisation lint: every translated string must be safe to use at runtime.
--
-- The game builds most messages with string.format and the translated text as
-- the format string, so a translation with a different set of placeholders than
-- the English original throws a Lua error - and only for players of that
-- language. This test compares every language with English and also checks the
-- WoW escape codes.

local ADDON_DIR = (HA_DIR or os.getenv("HA_DIR") or ".") .. "/"
local failures, passes = 0, 0
local function check(label, cond)
    if cond then passes = passes + 1 else failures = failures + 1 print("FAIL: " .. label) end
end

local env = setmetatable({}, { __index = _G })
env._G = env
env.C_Timer = { After = function() end }
env.GetLocale = function() return "enUS" end
env.print = function() end          -- the file prints a warning about initialisation

local f, err = loadfile(ADDON_DIR .. "Locales.lua")
assert(f, err)
setfenv(f, env)
local HA = {}
local ok, e = pcall(f, "HideAnything", HA)
check("Locales.lua loads: " .. tostring(e), ok)

local base = HA.LOCALES and HA.LOCALES["enUS"]
check("English base table exists", type(base) == "table")

-- placeholder signature of a format string: "s", "d", "d,s" ... in order
local function signature(text)
    local sig = {}
    local i = 1
    while i <= #text do
        local c = text:sub(i, i)
        if c == "%" and i > 1 and text:sub(i - 1, i - 1):match("%d") and text:sub(i + 1, i + 1):match("[%s%p]") and text:sub(i + 1, i + 1) ~= "%" then
            sig[#sig + 1] = "L"                -- "100% ..." / "0% = ...": a literal percent sign, plain text
            i = i + 1
        elseif c == "%" then
            local spec = text:match("^%%[%-%+ #0]*%d*%.?%d*([%a%%])", i)
            if spec == nil then
                sig[#sig + 1] = "?"            -- a lone % that is not a placeholder
                i = i + 1
            else
                local whole = text:match("^%%[%-%+ #0]*%d*%.?%d*[%a%%]", i)
                if spec ~= "%" then sig[#sig + 1] = spec end
                i = i + #whole
            end
        else
            i = i + 1
        end
    end
    return table.concat(sig, ",")
end

-- positional placeholders (%1$s) are not supported by Lua 5.1
local function hasPositional(text) return text:find("%%%d+%$") ~= nil end

-- WoW escapes: |c|r colour, |T|t texture, |H|h link, |n newline, |K|k, |A|a, || literal bar
local function badEscape(text)
    local i = 1
    while true do
        local at = text:find("|", i, true)
        if not at then return nil end
        local nxt = text:sub(at + 1, at + 1)
        if nxt == "|" then
            i = at + 2
        elseif nxt == "c" then
            if not text:sub(at + 2, at + 9):match("^%x%x%x%x%x%x%x%x$") then return "|c without 8 hex digits near: " .. text:sub(at, at + 12) end
            i = at + 10
        elseif nxt == "r" or nxt == "T" or nxt == "t" or nxt == "H" or nxt == "h" or nxt == "n"
            or nxt == "K" or nxt == "k" or nxt == "A" or nxt == "a" then
            i = at + 2
        else
            return "unknown escape |" .. nxt .. " near: " .. text:sub(math.max(1, at - 6), at + 8)
        end
    end
end

-- dummy arguments for a signature so the string can really be formatted
local function formatWith(text, sig)
    local args = {}
    for spec in sig:gmatch("[^,]+") do
        if spec == "d" or spec == "i" or spec == "u" or spec == "x" or spec == "X" or spec == "c" then args[#args + 1] = 7
        elseif spec == "f" or spec == "g" or spec == "e" then args[#args + 1] = 1.5
        else args[#args + 1] = "text" end
    end
    return pcall(string.format, text, unpack(args))
end

local languages = {}
for lang in pairs(HA.LOCALES or {}) do if lang ~= "enUS" then languages[#languages + 1] = lang end end
table.sort(languages)
check("all five translations are present", #languages == 5)

local keyCount = 0
for key, enText in pairs(base or {}) do
    keyCount = keyCount + 1
    local enSig = signature(enText)

    check("enUS " .. key .. ": no positional placeholders", not hasPositional(enText))
    local bad = badEscape(enText)
    check("enUS " .. key .. ": escape codes" .. (bad and (" (" .. bad .. ")") or ""), bad == nil)
    -- a string with a bare or literal % ("0% = invisible", "100% shows it") is plain
    -- text, never a format string; the signature comparison below still keeps the
    -- languages in step with English
    local plain = enSig:find("?", 1, true) ~= nil or enSig:find("L", 1, true) ~= nil
    if not plain then
        local okFmt = formatWith(enText, enSig)
        check("enUS " .. key .. ": formats with its own placeholders", okFmt)
    end

    for _, lang in ipairs(languages) do
        local text = HA.LOCALES[lang][key]
        if text ~= nil then
            check(lang .. " " .. key .. ": is a string", type(text) == "string")
            if type(text) == "string" then
                local sig = signature(text)
                check(lang .. " " .. key .. ": placeholders match English (" .. enSig .. " vs " .. sig .. ")", sig == enSig)
                check(lang .. " " .. key .. ": no positional placeholders", not hasPositional(text))
                local badL = badEscape(text)
                check(lang .. " " .. key .. ": escape codes" .. (badL and (" (" .. badL .. ")") or ""), badL == nil)
                if sig == enSig and not plain then
                    local okL = formatWith(text, sig)
                    check(lang .. " " .. key .. ": formats without error", okL)
                end
            end
        end
    end
end

-- keys that exist in a translation but not in English can never be reached
local orphans = {}
for _, lang in ipairs(languages) do
    for key in pairs(HA.LOCALES[lang]) do
        if base[key] == nil then orphans[#orphans + 1] = lang .. ":" .. key end
    end
end
table.sort(orphans)
check("no translated key is missing from English: " .. table.concat(orphans, ", "), #orphans == 0)

-- coverage report (informational: untranslated keys fall back to English)
local missing = {}
for _, lang in ipairs(languages) do
    local n = 0
    for key in pairs(base) do if HA.LOCALES[lang][key] == nil then n = n + 1 end end
    missing[#missing + 1] = lang .. "=" .. n
end
print("untranslated keys per language (fall back to English): " .. table.concat(missing, "  "))
print("keys checked: " .. keyCount)

print(("DONE: %d passed, %d failed"):format(passes, failures))
