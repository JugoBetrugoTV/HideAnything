-- Minimal WoW stub environment to execute HideAnything's non-visual logic.
local ADDON_DIR = (HA_DIR or os.getenv("HA_DIR") or ".") .. "/"
local failures, passes = 0, 0
local chat = {}

local function Stub()
    local t = {}
    return setmetatable(t, {
        __index = function(_, k)
            if k == "IsObjectType" then return function() return true end end
            if k == "GetName" then return function() return nil end end
            if k == "IsForbidden" then return function() return false end end
            if k == "IsProtected" then return function() return false end end
            if k == "IsShown" or k == "IsVisible" then return function() return true end end
            if k == "GetWidth" or k == "GetHeight" or k == "GetStringHeight" or k == "GetAlpha"
               or k == "GetLeft" or k == "GetTop" or k == "GetScale" or k == "GetEffectiveScale" then
                return function() return 100 end
            end
            if k == "GetText" then return function() return "" end end
            if k == "Low" or k == "High" or k == "Text" or k == "Left" or k == "Right" or k == "Middle" then return Stub() end
            return function() return Stub() end
        end,
        __call = function() return Stub() end,
        __add = function() return 1 end, __sub = function() return 1 end,
        __mul = function() return 1 end, __div = function() return 1 end,
        __unm = function() return 1 end, __concat = function(a, b) return "" end,
        __lt = function() return false end, __le = function() return false end,
    })
end

local env = setmetatable({}, { __index = _G })
env._G = env
env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
env.strsplit = function(d, s, n)
    local out, pos = {}, 1
    while true do
        if n and #out == n - 1 then out[#out + 1] = s:sub(pos) break end
        local a, b = s:find(d, pos, true)
        if not a then out[#out + 1] = s:sub(pos) break end
        out[#out + 1] = s:sub(pos, a - 1); pos = b + 1
    end
    return unpack(out)
end
env.strlower, env.strupper, env.strfind, env.strsub = string.lower, string.upper, string.find, string.sub
env.format = string.format
env.tinsert, env.tremove = table.insert, table.remove
env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
env.date = os.date
env.time = os.time
env.bit = { band = function(a, b) local r, bitv = 0, 1 while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + bitv end a, b, bitv = math.floor(a / 2), math.floor(b / 2), bitv * 2 end return r end,
            bor = function(a, b) return a + b end }
env.GetLocale = function() return "enUS" end
env.GetBuildInfo = function() return "1.60.1", "70009", "Jan 1 2026", 16001 end
env.WOW_PROJECT_ID = 5
env.C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
env.C_AddOns = { GetAddOnMetadata = function() return "1.10.0" end }
env.CreateFrame = function() return Stub() end
env.UIParent = Stub()
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
env.SlashCmdList = {}
env.UISpecialFrames = {}
env.StaticPopupDialogs = {}
env.GameTooltip = Stub()
env.hooksecurefunc = function() end
env.InCombatLockdown = function() return env._combat or false end
env.IsInInstance = function() return env._inInstance or false, env._instType or "none" end
env.IsControlKeyDown = function() return false end
env.IsShiftKeyDown = function() return false end
env.IsAltKeyDown = function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.RegisterStateDriver = function() end
env.UnregisterStateDriver = function() end
env.SetCVar = function() end
env.GetCVar = function() return "1" end
env.GetCursorPosition = function() return 0, 0 end
env.GetTime = function() return 0 end
env.UnitName = function() return env._char or "Tester" end
env.GetRealmName = function() return "Realm" end
env.CreateColor = function() return Stub() end
env.Settings = nil
env.pcall = pcall

local function load(name, ns)
    local f, err = loadfile(ADDON_DIR .. name)
    assert(f, err)
    setfenv(f, env)
    return pcall(f, "HideAnything", ns)
end

local HA = {}
local function check(label, cond)
    if cond then passes = passes + 1 else failures = failures + 1 print("FAIL: " .. label) end
end

local store = { WorldTextScale_v2 = "1.5", chatBubbles = "1", UnitNameNPC = "1" }
env.C_CVar = nil
env.GetCVar = function(name) return store[name] end
env.SetCVar = function(name, value) store[name] = tostring(value) end
for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Profiles.lua", "Backups.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) end
end
env.HideAnythingDB = nil
HA:InitDB()
for _, e in ipairs(HA.FRAME_CATALOG) do
    local k = e.name or e.cvar or e.texture or e.group
    if k then HA._catalogIndex[k] = e end
end
HA.RefreshFrameList = nil
HA.db.settings.chatEnabled = false

local entry = HA._catalogIndex["WorldTextScale_v2"]
check("entry exists with its own values", entry and entry.hideValue == "1000" and entry.showValue == "1")
check("offered when the client has the CVar", HA:IsEntryAvailable(entry) == true)
store.WorldTextScale_v2 = nil
check("not offered when the client lacks it", HA:IsEntryAvailable(entry) == false)
store.WorldTextScale_v2 = "1.5"

-- hide remembers the player's own scale
check("hide", HA:HideCVar("WorldTextScale_v2") == true)
check("pushed out of view", store.WorldTextScale_v2 == "1000")
check("own value remembered", HA.db.cvarPrev.WorldTextScale_v2 == "1.5")
check("recorded as hidden", HA.db.hiddenCVars.WorldTextScale_v2 == true)

-- show puts the player's value back
check("show", HA:ShowCVar("WorldTextScale_v2") == true)
check("own scale restored, not the default", store.WorldTextScale_v2 == "1.5")
check("memory cleared", HA.db.cvarPrev.WorldTextScale_v2 == nil and HA.db.hiddenCVars.WorldTextScale_v2 == nil)

-- reload while hidden: the game forgets, login reapply hides it again, memory survives
HA:HideCVar("WorldTextScale_v2")
store.WorldTextScale_v2 = "1.5"            -- a reload that did not keep it
HA:ReapplyHiddenCVars()
check("login reapply uses the hide value", store.WorldTextScale_v2 == "1000")
check("login reapply keeps the memory", HA.db.cvarPrev.WorldTextScale_v2 == "1.5")
-- reapply while it already is 1000 must not overwrite the memory
HA:ReapplyHiddenCVars()
check("memory not overwritten by the hide value", HA.db.cvarPrev.WorldTextScale_v2 == "1.5")

-- undo / redo
check("undo restores via show value", (function() HA:ShowCVar("WorldTextScale_v2") HA:HideCVar("WorldTextScale_v2") HA:Undo() return store.WorldTextScale_v2 == "1.5" end)())
check("redo hides again", (function() HA:Redo() return store.WorldTextScale_v2 == "1000" end)())

-- show all
HA:ShowAllFrames()
check("show all restores the own value", store.WorldTextScale_v2 == "1.5" and next(HA.db.hiddenCVars) == nil and HA.db.cvarPrev.WorldTextScale_v2 == nil)

-- a hide that is interrupted (value already 1000, e.g. after a crash) does not store 1000 as "own"
store.WorldTextScale_v2 = "1000"
HA:HideCVar("WorldTextScale_v2")
check("never remembers the hide value as the player's own", HA.db.cvarPrev.WorldTextScale_v2 == nil)
HA:ShowCVar("WorldTextScale_v2")
check("falls back to the default scale", store.WorldTextScale_v2 == "1")

-- profile load restores through the show value
store.WorldTextScale_v2 = "2"
HA:HideCVar("WorldTextScale_v2")
HA.db.profiles["Empty"] = { hiddenFrames = {}, hiddenCVars = {} }
HA:LoadProfile("Empty")
check("profile load puts the player's scale back", store.WorldTextScale_v2 == "2")

-- plain switches unchanged
HA:HideCVar("chatBubbles")
check("plain CVar hides with 0", store.chatBubbles == "0")
HA:ShowCVar("chatBubbles")
check("plain CVar shows with 1", store.chatBubbles == "1")
check("plain CVar leaves no memory", HA.db.cvarPrev.chatBubbles == nil)

-- sanitising
HA.db.cvarPrev = { Good = "1", Bad = 5, [3] = "x" }
HA:InitDB()
check("bad memory entries dropped", HA.db.cvarPrev.Good == "1" and HA.db.cvarPrev.Bad == nil and HA.db.cvarPrev[3] == nil)
print(("DONE9: %d passed, %d failed"):format(passes, failures))
