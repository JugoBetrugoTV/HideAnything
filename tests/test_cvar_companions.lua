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

for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Highlight.lua",
                     "FrameSelector.lua", "Tooltips.lua", "Minimap.lua", "FloatingButton.lua",
                     "UI.lua", "SlashCommands.lua", "Profiles.lua", "Backups.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) failures = failures + 1 end
end

local cvarLog = {}
env.SetCVar = function(name, value) cvarLog[#cvarLog + 1] = name .. "=" .. tostring(value) end
env.C_CVar = nil
local present = { UnitNameNPC = "1", UnitNameHostleNPC = "1", UnitNameInteractiveNPC = "1" }   -- no FriendlySpecial on this client
env.GetCVar = function(name) return present[name] end
-- the CVar helpers are captured when Core.lua loads, so reload Core with these stubs
HA2 = nil
local HA = {}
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

local entry = HA._catalogIndex["UnitNameNPC"]
check("NPC Names carries companions", entry and entry.also and #entry.also == 3)

check("hide NPC names", HA:HideCVar("UnitNameNPC") == true)
local joined = table.concat(cvarLog, ",")
check("main CVar written", joined:find("UnitNameNPC=0", 1, true))
check("hostile NPC names written", joined:find("UnitNameHostleNPC=0", 1, true))
check("interactive NPC names written", joined:find("UnitNameInteractiveNPC=0", 1, true))
check("missing companion is skipped", not joined:find("UnitNameFriendlySpecialNPCName", 1, true))
check("companions recorded as hidden", HA.db.hiddenCVars.UnitNameHostleNPC and HA.db.hiddenCVars.UnitNameInteractiveNPC)
check("unknown companion not recorded", HA.db.hiddenCVars.UnitNameFriendlySpecialNPCName == nil)

cvarLog = {}
check("show NPC names", HA:ShowCVar("UnitNameNPC") == true)
joined = table.concat(cvarLog, ",")
check("all restored", joined:find("UnitNameNPC=1", 1, true) and joined:find("UnitNameHostleNPC=1", 1, true) and joined:find("UnitNameInteractiveNPC=1", 1, true))
check("nothing left hidden", next(HA.db.hiddenCVars) == nil)

-- a companion hidden on its own stays hidden by the master (left alone), restored with it
HA.db.hiddenCVars = { UnitNameHostleNPC = true }
HA:HideCVar("UnitNameNPC")
check("already hidden companion untouched, others added", HA.db.hiddenCVars.UnitNameInteractiveNPC == true)

-- settings saved before this change: only the main CVar is recorded
HA.db.hiddenCVars = { UnitNameNPC = true }
cvarLog = {}
HA:ReapplyHiddenCVars()
check("login reapply adds the companions", HA.db.hiddenCVars.UnitNameHostleNPC and HA.db.hiddenCVars.UnitNameInteractiveNPC)
check("login reapply wrote them", table.concat(cvarLog, ","):find("UnitNameHostleNPC=0", 1, true))

-- plain CVars without companions behave as before
HA.db.hiddenCVars = {}
cvarLog = {}
present.chatBubbles = "1"
HA:HideCVar("chatBubbles")
check("plain CVar unaffected", #cvarLog == 1 and cvarLog[1] == "chatBubbles=0")

-- combat: the writes are deferred together
HA.db.hiddenCVars = {}
env._combat = true
HA.inCombat = false
HA:SafeSetCVar("UnitNameHostleNPC", "0")
env._combat = false
check("combat deferral still queues", HA._pendingCVars.UnitNameHostleNPC == "0")
print(("DONE7: %d passed, %d failed"):format(passes, failures))
