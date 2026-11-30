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

for _, f in ipairs({ "Locales.lua", "Config.lua", "Feedback.lua", "Core.lua", "Highlight.lua",
                     "FrameSelector.lua", "Tooltips.lua", "Minimap.lua", "FloatingButton.lua",
                     "UI.lua", "SlashCommands.lua", "Profiles.lua", "Backups.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) failures = failures + 1 end
end

local timers = {}
env.C_Timer.After = function(sec, fn) timers[#timers + 1] = { sec, fn } end
local function runTimers() local t = timers timers = {} for _, x in ipairs(t) do x[2]() end end
local function slash(msg) for i = #chat, 1, -1 do chat[i] = nil end env.SlashCmdList["HIDEANYTHING"](msg) return table.concat(chat, "\n") end

env.HideAnythingDB = nil
HA:InitDB()
check("backups table", type(HA.db.backups) == "table" and #HA.db.backups == 0)

-- 1) manual backup needs content
check("no backup when nothing hidden", HA:CreateBackup("manual") == false)
HA.db.hiddenFrames = { PlayerFrame = true, TargetFrame = true }
HA.db.frameAlphas = { PlayerFrame = 0.5 }
check("manual backup", HA:CreateBackup("manual") == true and #HA.db.backups == 1)
check("backup has no settings", HA.db.backups[1].data.settings == nil)
HA:CreateBackup("manual")
check("identical state is not duplicated", #HA.db.backups == 1)

-- 2) Show all creates a backup, rollback brings it back
HA.db.hiddenFrames = { PlayerFrame = true, TargetFrame = true, MinimapCluster = true }
HA:ShowAllFrames()
check("showall wiped set", next(HA.db.hiddenFrames) == nil)
check("showall made a backup", HA.db.backups[1].label == "showall" and HA.db.backups[1].data.hiddenFrames.MinimapCluster)
local out = slash("backups")
check("backups listing", out:find("Before Show all") and out:find("Manual"))
out = slash("rollback 1")
check("rollback restores frames", HA.db.hiddenFrames.MinimapCluster == true and HA.db.hiddenFrames.PlayerFrame == true)
check("rollback output", out:find("Restored"))
check("no temp profile left", HA.db.profiles["~restore"] == nil and HA.db.activeProfile == nil)
check("rollback itself backed up", HA.db.backups[1].label == "restore" or HA.db.backups[2] ~= nil)
check("backups capped", (function() for i = 1, 12 do HA.db.hiddenFrames = { ["F" .. i] = true } HA:CreateBackup("manual") end return #HA.db.backups <= 5 end)())
out = slash("rollback 99")
check("bad rollback index", out:find("99"))

-- 3) profile load backs up the current state
HA.db.hiddenFrames = { KeepMe = true }
HA.db.profiles["P"] = { hiddenFrames = { Other = true } }
HA:LoadProfile("P")
local found = false
for _, b in ipairs(HA.db.backups) do if b.label == "profile" and b.detail == "P" and b.data.hiddenFrames.KeepMe then found = true end end
check("profile load backed up previous", found)
check("profile applied", HA.db.hiddenFrames.Other == true and HA.db.hiddenFrames.KeepMe == nil)

-- 4) reset keeps backups
local nb = #HA.db.backups
HA:ResetDB()
check("reset keeps backups", HA.db.backups and #HA.db.backups == nb)

-- 5) peek
HA.db.hiddenFrames = { A = true, B = true }
HA.db.condHides = { A = { group = true } }
HA.db.settings.locked = false
slash("peek 5")
check("peek running", HA._peeking == true)
check("peek shows everything", next(HA.db.hiddenFrames) == nil)
check("peek persisted the real set", HA.db.peekBackup and HA.db.peekBackup.hiddenFrames.A)
out = slash("profile save during")
check("save refused during peek", HA.db.profiles["during"] == nil and out:find("peek"))
runTimers()
check("peek ended", HA._peeking == false and HA.db.hiddenFrames.A and HA.db.hiddenFrames.B)
check("peek restored cond hides", HA.db.condHides.A and HA.db.condHides.A.group)
check("peekBackup cleared", HA.db.peekBackup == nil)

-- peek ended early by second call
slash("peek 30")
check("second peek call ends it", (function() slash("peek") return HA._peeking == false and HA.db.hiddenFrames.A end)())

-- peek in combat: end is deferred
slash("peek 5")
env._combat = true
runTimers()
check("peek end deferred in combat", HA._peeking == true and HA._peekEndPending == true)
env._combat = false
HA:EndPeek()
check("peek ends after combat", HA._peeking == false and HA.db.hiddenFrames.A)

-- crash recovery: peekBackup present at login
HA.db.peekBackup = { hiddenFrames = { Recovered = true } }
HA.db.hiddenFrames = {}
HA._peeking = false
HA:RecoverPeek()
check("recover after reload", HA.db.hiddenFrames.Recovered == true and HA.db.peekBackup == nil)

-- peek with nothing hidden
HA.db.hiddenFrames = {}; HA.db.hiddenCVars = {}; HA.db.hiddenTextures = {}; HA.db.frameAlphas = {}
HA.db.combatHideFrames = {}; HA.db.oocHideFrames = {}; HA.db.condHides = {}
slash("peek")
check("peek refuses when empty", HA._peeking ~= true and HA.db.peekBackup == nil)

-- auto switching is blocked while peeking
HA.db.hiddenFrames = { X = true }
HA.db.profiles["W"] = { hiddenFrames = {} }
HA:SetAutoProfile("world", "W")
HA._lastAutoContext = nil
HA._peeking = true
HA:ApplyAutoProfile()
check("no auto switch during peek", HA.db.activeProfile ~= "W")
HA._peeking = false

-- 6) per-character auto profiles
HA.db.autoProfiles = {}
HA.db.profiles["P"] = { hiddenFrames = {} }
HA:SetAutoProfile("raid", "P")
env._char = "Alt"
check("shared mode: alt sees it", HA:GetAutoProfile("raid") == "P")
HA.db.autoPerCharacter = true
check("per-char: alt starts empty", HA:GetAutoProfile("raid") == nil)
HA:SetAutoProfile("raid", "W")
check("per-char: alt value", HA:GetAutoProfile("raid") == "W")
env._char = "Tester"
check("per-char: other char unaffected", HA:GetAutoProfile("raid") == nil)
HA:RenameProfile("W", "W2")
env._char = "Alt"
check("rename follows in char map", HA:GetAutoProfile("raid") == "W2")
HA:DeleteProfile("W2", true)
check("delete clears char map", HA:GetAutoProfile("raid") == nil and HA.db.charAutoProfiles["Alt-Realm"].raid == nil)
HA.db.autoPerCharacter = false
check("shared map untouched", HA.db.autoProfiles.raid == "P")

-- UI still builds (new toggle + card)
local okUI, errUI = pcall(function() HA:ToggleOptionsPanel() HA:SelectTab(3) HA:RefreshSettingsRows() HA:SelectTab(2) HA:RefreshProfileList() end)
check("UI builds: " .. tostring(errUI), okUI)

out = slash("help")
check("help lists peek and rollback", out:find("hide peek") and out:find("hide rollback"))
print(("DONE2: %d passed, %d failed"):format(passes, failures))
