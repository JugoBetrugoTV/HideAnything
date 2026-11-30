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

local cat = HA.FRAME_CATALOG
local function key(e) return e.name or e.cvar or e.texture or e.group end
local seen, dup, extras, badLabels, newSections = {}, {}, 0, {}, 0
for i, e in ipairs(cat) do
    local k = key(e)
    if k then
        if seen[k] then dup[#dup + 1] = k end
        seen[k] = true
    end
    if e.ifExists then
        extras = extras + 1
        for _, f in ipairs({ "label", "labelDE", "labelFR", "labelES", "labelRU", "labelIT" }) do
            if type(e[f]) ~= "string" or e[f] == "" then badLabels[#badLabels + 1] = (k or "?") .. ":" .. f end
        end
        if #(e.label) > 34 then badLabels[#badLabels + 1] = k .. ": label long (" .. #e.label .. ")" end
        if e.group and not (e.frames and #e.frames > 0) then badLabels[#badLabels + 1] = k .. ": group without frames" end
    end
    if e.section and (e.label == "Class Resources" or e.label == "Micro Menu Buttons") then newSections = newSections + 1 end
end
print("extra entries:", extras, "catalog size:", #cat)
check("no duplicate keys: " .. table.concat(dup, ","), #dup == 0)
check("all labels present: " .. table.concat(badLabels, ","), #badLabels == 0)
check("two new sections", newSections == 2)
check("extras count plausible", extras >= 150)

-- placement: the Class Resources section sits right before Action Bars
local idx = {}
for i, e in ipairs(cat) do if e.section then idx[e.label] = i end end
check("Class Resources before Action Bars", idx["Class Resources"] and idx["Class Resources"] + 10 == idx["Action Bars"])
check("Micro Menu Buttons before Cooldown Manager", idx["Micro Menu Buttons"] and idx["Micro Menu Buttons"] < idx["Cooldown Manager"])
-- every anchor of the additions exists (otherwise entries land at the very end)

-- availability rules
local function find(k) for _, e in ipairs(cat) do if key(e) == k then return e end end end
local totem, tracking, party, zoom = find("PaladinPowerBarFrame"), find("MinimapCluster.Tracking"), find("ClassicPartyFrames"), find("MinimapZoomButtons")
check("absent frame not offered", HA:IsEntryAvailable(totem) == false)
env.PaladinPowerBarFrame = Stub()
check("present frame offered", HA:IsEntryAvailable(totem) == true)
check("nested absent", HA:IsEntryAvailable(tracking) == false)
env.MinimapCluster = { Tracking = Stub() }
check("nested present", HA:IsEntryAvailable(tracking) == true)
check("group absent", HA:IsEntryAvailable(party) == false)
env.PartyMemberFrame3 = Stub()
check("group offered if any member exists", HA:IsEntryAvailable(party) == true)
env.Minimap = { ZoomIn = Stub() }
check("group nested member", HA:IsEntryAvailable(zoom) == true)

-- the UI builds the list with the new entries, in every edition bucket
HA:InitDB()
local okUI, errUI = pcall(function() HA:ToggleOptionsPanel() HA:SelectTab(1) HA:RefreshFrameList() end)
check("frame list builds: " .. tostring(errUI), okUI)

-- find + hide through the real engine for a nested name
local hid = pcall(function() HA:HideFrame("MinimapCluster.Tracking") end)
check("hiding a nested frame does not throw", hid)
print(("DONE5: %d passed, %d failed"):format(passes, failures))
-- second batch: anchors resolved, sections placed, nested textures usable
local idx2 = {}
for i, e in ipairs(HA.FRAME_CATALOG) do if e.section then idx2[e.label] = i end end
check("Objective Tracker Parts section exists", idx2["Objective Tracker Parts"] ~= nil)
check("tracker section sits before Widgets & Misc", idx2["Objective Tracker Parts"] < idx2["Widgets & Misc"] and idx2["Objective Tracker Parts"] > idx2["Alerts & Info"])
local portrait
for _, e in ipairs(HA.FRAME_CATALOG) do if e.texture == "PlayerFrame.PlayerFrameContainer.PlayerPortrait" then portrait = e end end
check("portrait entry present", portrait ~= nil)
check("portrait absent -> not offered", HA:IsEntryAvailable(portrait) == false)
env.PlayerFrame = { PlayerFrameContainer = { PlayerPortrait = Stub() } }
check("portrait present -> offered", HA:IsEntryAvailable(portrait) == true)
local pos = {}
for i, e in ipairs(HA.FRAME_CATALOG) do pos[e.name or e.cvar or e.texture or e.group or e.label] = i end
check("modern parts sit after Focus ToT", pos["PlayerFrame.PlayerFrameContainer.PlayerPortrait"] > pos["FocusFrameToT"] and pos["PlayerFrame.PlayerFrameContainer.PlayerPortrait"] < pos["PartyFrame"] + 40)
check("value text cvars after statusText", pos["playerStatusText"] == pos["statusText"] + 1)
print(("DONE5b: %d passed, %d failed"):format(passes, failures))
local okT, errT = pcall(function() HA:HideTexture("PlayerFrame.PlayerFrameContainer.PlayerPortrait") end)
check("nested texture hide runs: " .. tostring(errT), okT)
check("nested texture recorded", HA.db.hiddenTextures["PlayerFrame.PlayerFrameContainer.PlayerPortrait"] == true)
local okS = pcall(function() HA:ShowTexture("PlayerFrame.PlayerFrameContainer.PlayerPortrait") end)
check("nested texture show runs", okS and HA.db.hiddenTextures["PlayerFrame.PlayerFrameContainer.PlayerPortrait"] == nil)
print(("DONE5c: %d passed, %d failed"):format(passes, failures))

-- third batch
local pos3 = {}
local sections3 = {}
for i, e in ipairs(HA.FRAME_CATALOG) do
    pos3[e.name or e.cvar or e.texture or e.group or e.label] = i
    if e.section then sections3[e.label] = i end
end
check("Tooltips section exists", sections3["Tooltips"] ~= nil)
check("Tooltips section follows the widgets block", sections3["Tooltips"] > pos3["FramerateFrame"] and pos3["GameTooltipStatusBar"] == sections3["Tooltips"] + 1)
check("tooltip CVars follow the tooltip bar", pos3["UberTooltips"] == pos3["GameTooltipStatusBar"] + 1 and pos3["alwaysCompareItems"] == pos3["UberTooltips"] + 1)
check("Classic bar frames sit after the reputation bar", pos3["ShapeshiftBarFrame"] > pos3["ReputationWatchBar"] and pos3["MainMenuBarArtFrame"] == pos3["ShapeshiftBarFrame"] + 3)
check("chat CVars follow the party chat bubbles", pos3["colorChatNamesByClass"] == pos3["chatBubblesParty"] + 1)
check("modern target parts follow the group indicator", pos3["TargetFrame.TargetFrameContent.TargetFrameContentContextual.NumericalThreat"] > pos3["PlayerFrameGroupIndicator"])
check("third batch added entries (count)", extras >= 180)
local worldTextAvailable = false
for _, e in ipairs(HA.FRAME_CATALOG) do if e.name == "GameTooltipStatusBar" then worldTextAvailable = (HA:IsEntryAvailable(e) == false) end end
check("absent tooltip bar is not offered", worldTextAvailable)
env.GameTooltipStatusBar = Stub()
for _, e in ipairs(HA.FRAME_CATALOG) do if e.name == "GameTooltipStatusBar" then check("present tooltip bar is offered", HA:IsEntryAvailable(e) == true) end end
print(("DONE5d: %d passed, %d failed"):format(passes, failures))
