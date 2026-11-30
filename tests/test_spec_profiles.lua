-- Specialization profiles: assignments, switching on spec change, precedence,
-- rename/delete, /hide auto spec, clients without specializations.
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
-- frames record their events and scripts (the event frame is the first one)
local registered = {}
env.CreateFrame = function()
    local f = Stub()
    local own = {}
    rawset(f, "RegisterEvent", function(_, ev) registered[ev] = true end)
    rawset(f, "SetScript", function(_, k, fn) own[k] = fn end)
    rawset(f, "_scripts", own)
    return f
end
-- a druid with three specializations
local SPECS = { { 102, "Balance", 1 }, { 104, "Guardian", 2 }, { 105, "Restoration", 3 } }
env.GetSpecialization = function() return env._spec end
env.GetNumSpecializations = function() return #SPECS end
env.GetSpecializationInfo = function(i) local s = SPECS[i] if s then return s[1], s[2], "desc", s[3] end end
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


-- ===========================================================================
-- Specialization profiles
-- ===========================================================================
env.HideAnythingDB = {
    specAutoProfiles = {
        ["Tester-Realm"] = { [105] = "Kept", foo = "bad key", [102] = 5 },
        [7] = {},                       -- bad character key
        ["Other-Realm"] = "not a table",
    },
}
HA:InitDB()
local sm = HA.db.specAutoProfiles
check("spec map kept", type(sm) == "table" and type(sm["Tester-Realm"]) == "table")
check("good spec entry kept", sm["Tester-Realm"][105] == "Kept")
check("bad spec entries dropped", sm["Tester-Realm"].foo == nil and sm["Tester-Realm"][102] == nil)
check("bad character keys dropped", sm[7] == nil and sm["Other-Realm"] == nil)

env.HideAnythingDB = nil
HA:InitDB()
check("fresh DB has a spec map", type(HA.db.specAutoProfiles) == "table")

-- the spec API
env._spec = nil
check("no spec chosen -> nil", HA:GetCurrentSpec() == nil)
env._spec = 3
local id, name, icon = HA:GetCurrentSpec()
check("current spec", id == 105 and name == "Restoration" and icon == 3)
local list = HA:GetSpecList()
check("spec list", #list == 3 and list[1].id == 102 and list[3].name == "Restoration")
check("spec change event registered", registered.PLAYER_SPECIALIZATION_CHANGED == true)

-- assignments
HA.db.hiddenFrames = { PlayerFrame = true }
HA:SaveProfile("Heal")
HA.db.hiddenFrames = { TargetFrame = true }
HA:SaveProfile("Dps")
HA.db.hiddenFrames = { MinimapCluster = true }
HA:SaveProfile("Raid")
check("set spec profile", HA:SetSpecAutoProfile(105, "Heal") and HA:SetSpecAutoProfile(102, "Dps"))
check("unknown profile refused", HA:SetSpecAutoProfile(104, "Nope") == false)
check("bad spec id refused", HA:SetSpecAutoProfile("x", "Heal") == false)
check("get spec profile", HA:GetSpecAutoProfile(105) == "Heal" and HA:GetSpecAutoProfile(104) == nil)
check("stored per character", HA.db.specAutoProfiles["Tester-Realm"][105] == "Heal")

-- automatic switching
local loaded = {}
local realLoad = HA.LoadProfile
HA.LoadProfile = function(self, n, auto) loaded[#loaded + 1] = { n, auto } self.db.activeProfile = n end
env._inInstance, env._instType = false, "none"
HA.db.activeProfile = nil
HA._lastAutoContext, HA._lastAutoSpec = nil, nil
HA:ApplyAutoProfile()
check("spec profile loads in the open world", loaded[1] and loaded[1][1] == "Heal" and loaded[1][2] == "Restoration")
HA:ApplyAutoProfile()
check("no reload without a change", #loaded == 1)
HA.db.activeProfile = "Raid"                       -- loaded by hand
HA:ApplyAutoProfile()
check("manual choice stays", #loaded == 1 and HA.db.activeProfile == "Raid")

-- switching spec fires the event; C_Timer runs at once here
env.C_Timer.After = function(_, fn) fn() end
env._spec = 1
rawget(HA.eventFrame, "_scripts").OnEvent(HA.eventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
check("spec change loads that spec's profile", loaded[#loaded][1] == "Dps" and loaded[#loaded][2] == "Balance")
local n = #loaded
rawget(HA.eventFrame, "_scripts").OnEvent(HA.eventFrame, "PLAYER_SPECIALIZATION_CHANGED", "party1")
check("other units' spec changes are ignored", #loaded == n)

-- a situation with its own profile comes first
HA:SetAutoProfile("raid", "Raid")
env._inInstance, env._instType = true, "raid"
HA:ApplyAutoProfile()
check("situation profile wins over spec", loaded[#loaded][1] == "Raid" and loaded[#loaded][2] == "raid")
env._inInstance, env._instType = false, "none"
HA:ApplyAutoProfile()
check("back in the world: spec profile again", loaded[#loaded][1] == "Dps")

-- sync-back covers spec-assigned profiles
HA.db.activeProfile = "Dps"
HA.db.hiddenFrames = { FocusFrame = true }
env._spec = 3
HA:ApplyAutoProfile()
check("leaving a spec profile writes the state back", HA.db.profiles["Dps"].hiddenFrames.FocusFrame == true)
check("then the new spec's profile loads", loaded[#loaded][1] == "Heal")

-- another character has its own set
env._char = "Alt"
check("other character has no spec profile", HA:GetSpecAutoProfile(105) == nil)
env._char = nil

-- rename and delete keep the spec map in step
check("rename updates spec slot", HA:RenameProfile("Heal", "Healer") and HA:GetSpecAutoProfile(105) == "Healer")
HA:DeleteProfile("Healer", true)
check("delete clears spec slot", HA.db.specAutoProfiles["Tester-Realm"][105] == nil)
check("clearing works", HA:SetSpecAutoProfile(102, nil) and HA:GetSpecAutoProfile(102) == nil)
check("empty character map removed", HA.db.specAutoProfiles["Tester-Realm"] == nil)

-- slash command
local function sl(msg) for i = #chat, 1, -1 do chat[i] = nil end env.SlashCmdList["HIDEANYTHING"](msg) return table.concat(chat, "\n") end
env._spec = 1
sl("auto spec Dps")
check("/hide auto spec sets the current spec", HA:GetSpecAutoProfile(102) == "Dps")
local listing = sl("auto")
check("/hide auto lists specs", listing:find("Balance", 1, true) and listing:find("Dps", 1, true))
sl("auto spec none")
check("/hide auto spec none clears it", HA:GetSpecAutoProfile(102) == nil)
env._spec = nil
local out = sl("auto spec Dps")
check("/hide auto spec without a spec explains", out:find(HA.L["AUTOPROFILE_NO_SPEC"], 1, true) ~= nil)

-- a client without specializations
env.GetSpecialization = nil
check("no API -> no current spec", HA:GetCurrentSpec() == nil)
check("no API -> empty spec list", #HA:GetSpecList() == 0)
HA:SetAutoProfile("world", "Raid")
HA._lastAutoContext, HA._lastAutoSpec = nil, nil
HA.db.activeProfile = nil
HA:ApplyAutoProfile()
check("situations still work without the API", loaded[#loaded][1] == "Raid" and loaded[#loaded][2] == "world")

HA.LoadProfile = realLoad
print(("DONE: %d passed, %d failed"):format(passes, failures))
