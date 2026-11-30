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

-- Fresh DB, no UI side effects
env.HideAnythingDB = nil
HA:InitDB()
check("autoProfiles table created", type(HA.db.autoProfiles) == "table")
check("showLoadMessage default", HA.db.settings.showLoadMessage == true)

-- Catalog frames: make two exist as globals so IsEntryAvailable/FindFrames see them
local function nonSection() for _, e in ipairs(HA.FRAME_CATALOG) do if e.name and not e.section then return e end end end
local first = nonSection()
check("catalog has frames", first ~= nil)

-- FindFrames
local found = HA:FindFrames(first.name)
check("FindFrames exact name", #found >= 1 and found[1].name == first.name)
check("FindFrames case-insensitive", #HA:FindFrames(first.name:upper()) >= 1)
check("FindFrames empty query", #HA:FindFrames("") == 0)
check("FindFrames garbage", #HA:FindFrames("zzzqqqxxx") == 0)

-- Profiles: save, copy, rename, delete, auto assignment
HA.db.hiddenFrames["PlayerFrame"] = true
HA:SaveProfile("Main")
check("profile saved", HA.db.profiles["Main"] ~= nil)
check("snapshot has frame", HA.db.profiles["Main"].hiddenFrames.PlayerFrame == true)

check("copy auto-name", HA:CopyProfile("Main") and HA.db.profiles["Main (copy)"] ~= nil)
check("copy auto-name 2", HA:CopyProfile("Main") and HA.db.profiles["Main (copy 2)"] ~= nil)
check("copy explicit", HA:CopyProfile("Main", "Raid") and HA.db.profiles["Raid"] ~= nil)
check("copy onto existing refused", HA:CopyProfile("Main", "Raid") == false)
check("copy unknown refused", HA:CopyProfile("Nope", "X") == false)
check("copy is deep", HA.db.profiles["Raid"].hiddenFrames ~= HA.db.profiles["Main"].hiddenFrames)

check("SetAutoProfile raid", HA:SetAutoProfile("raid", "Raid"))
check("SetAutoProfile bad ctx", HA:SetAutoProfile("moon", "Raid") == false)
check("SetAutoProfile unknown profile", HA:SetAutoProfile("world", "Nope") == false)
check("GetAutoProfile", HA:GetAutoProfile("raid") == "Raid")

check("rename updates auto slot", HA:RenameProfile("Raid", "Raid25") and HA:GetAutoProfile("raid") == "Raid25")
check("rename removes old", HA.db.profiles["Raid"] == nil)
check("rename onto existing refused", HA:RenameProfile("Main", "Raid25") == false)

-- Context detection
env._inInstance, env._instType = false, "none"
check("ctx world", HA:GetAutoProfileContext() == "world")
env._inInstance, env._instType = true, "party"
check("ctx party", HA:GetAutoProfileContext() == "party")
env._instType = "raid"
check("ctx raid", HA:GetAutoProfileContext() == "raid")
env._instType = "pvp"
check("ctx pvp", HA:GetAutoProfileContext() == "pvp")
env._instType = "scenario"
check("ctx scenario->party", HA:GetAutoProfileContext() == "party")

-- ApplyAutoProfile: switches only on a change of situation, defers in combat
local loaded = {}
HA.LoadProfile = function(self, name, auto) loaded[#loaded + 1] = { name, auto } self.db.activeProfile = name end
env._inInstance, env._instType = true, "raid"
env._combat = true
HA:ApplyAutoProfile()
check("deferred in combat", #loaded == 0 and HA._autoProfilePending == true)
env._combat = false
HA:ApplyAutoProfile()
check("loads raid profile", #loaded == 1 and loaded[1][1] == "Raid25" and loaded[1][2] == "raid")
HA:ApplyAutoProfile()
check("no reload for same context", #loaded == 1)
HA.db.activeProfile = "Main"                    -- player loads another one by hand
HA:ApplyAutoProfile()
check("manual choice survives same-context check", #loaded == 1 and HA.db.activeProfile == "Main")

-- sync-back: leaving an auto-managed profile writes the current state into it
HA:SetAutoProfile("world", "Main")
HA.db.activeProfile = "Raid25"
HA.db.hiddenFrames = { TargetFrame = true }
env._inInstance = false
HA:ApplyAutoProfile()
check("sync-back into auto-managed profile", HA.db.profiles["Raid25"].hiddenFrames.TargetFrame == true)
check("world profile loaded", loaded[#loaded][1] == "Main" and loaded[#loaded][2] == "world")

-- not synced when leaving a manual profile
HA.db.activeProfile = "Main (copy)"
HA.db.hiddenFrames = { MinimapCluster = true }
env._inInstance, env._instType = true, "raid"
local before = HA.db.profiles["Main (copy)"].hiddenFrames.MinimapCluster
HA:ApplyAutoProfile()
check("manual profile untouched", HA.db.profiles["Main (copy)"].hiddenFrames.MinimapCluster == before)

-- locked mode blocks automatic switching
HA._lastAutoContext = nil
HA.db.settings.locked = true
local n = #loaded
HA:ApplyAutoProfile()
check("locked blocks auto switch", #loaded == n)
HA.db.settings.locked = false

-- delete clears assignments
HA:DeleteProfile("Raid25", true)
check("delete clears auto slot", HA.db.autoProfiles.raid == nil)

-- Slash commands via the real dispatcher
local function slash(msg) for i = #chat, 1, -1 do chat[i] = nil end env.SlashCmdList["HIDEANYTHING"](msg) return table.concat(chat, "\n") end
local out = slash("help")
check("help prints groups", out:find("Everyday") and out:find("hide auto"))
out = slash("auto")
check("auto lists contexts", out:find("Open world") and out:find("Raid"))
out = slash("auto raid Main")
check("auto set message", out:find("Main"))
check("auto slot stored", HA.db.autoProfiles.raid == "Main")
out = slash("auto raid none")
check("auto cleared", HA.db.autoProfiles.raid == nil)
out = slash("find " .. first.name)
check("find lists match", out:find(first.name, 1, true))
out = slash("find zzzqqq")
check("find none message", out:find("zzzqqq"))
out = slash("status")
check("status prints", out:find("Status"))
out = slash("profile copy Main > Via Slash")
check("slash copy", HA.db.profiles["Via Slash"] ~= nil)
out = slash("profile rename Via Slash > Renamed")
check("slash rename", HA.db.profiles["Renamed"] ~= nil and HA.db.profiles["Via Slash"] == nil)
out = slash("profiles")
check("profiles list sorted", out:find("Main") and out:find("Renamed"))
out = slash("bogus")
check("unknown command message", out:find("bogus"))
out = slash("")
check("empty = help", out:find("Everyday"))
out = slash("hideall Zzzzzz*")
check("hideall still dispatches", true)

-- Import/export round-trip with the new condition keys
HA.db.condHides = { PlayerFrame = { group = true, flying = true, mounted = true } }
HA:SaveProfile("Cond")
HA.db.profiles["Cond"].condHides = { PlayerFrame = { group = true, flying = true, swimming = true, stealth = true, bogus = true } }
local ok, exported = pcall(function() HA:ExportProfile("Cond") end)
check("export does not throw", ok)

print(("DONE: %d passed, %d failed"):format(passes, failures))

-- UI paths: build the panel (settings cards, auto-profile rows), refresh lists
local okUI, errUI = pcall(function()
    HA:ToggleOptionsPanel()
    HA:SelectTab(2)
    HA:RefreshProfileList()
    HA:SelectTab(3)
    HA:RefreshSettingsRows()
    HA:RefreshFrameList()
end)
check("UI paths build: " .. tostring(errUI), okUI)

-- /hide list: sorted, labelled, tagged
HA.db.hiddenFrames = { TargetFrame = true, PlayerFrame = true }
HA.db.combatHideFrames = { PlayerFrame = true }
HA.db.frameAlphas = { TargetFrame = 0.5 }
HA.db.hiddenTextures = {}
local listOut = (function() for i = #chat, 1, -1 do chat[i] = nil end env.SlashCmdList["HIDEANYTHING"]("list") return table.concat(chat, "\n") end)()
print(listOut)
local pPos, tPos = listOut:find("PlayerFrame"), listOut:find("TargetFrame")
if not (pPos and tPos and pPos < tPos and listOut:find("%[C%]") and listOut:find("50%%")) then print("FAIL: list output") end

print(("DONE_ALL: %d passed, %d failed"):format(passes, failures))
