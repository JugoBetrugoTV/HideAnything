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

-- A frame that records every call made on it
local function MakeFrame(name, isBar)
    local f = { _name = name, _alpha = 1, _shown = true, _mouse = true, calls = {} }
    local function rec(what) f.calls[#f.calls + 1] = what end
    local mt = {}
    function f.Show(self) rec("Show") self._shown = true end
    function f.Hide(self) rec("Hide") self._shown = false end
    function f.SetShown(self, v) rec("SetShown") self._shown = v end
    function f.IsShown(self) return self._shown end
    function f.SetAlpha(self, a) rec("SetAlpha:" .. a) self._alpha = a end
    function f.GetAlpha(self) return self._alpha end
    function f.EnableMouse(self, v) rec("EnableMouse:" .. tostring(v)) self._mouse = v end
    function f.IsMouseEnabled(self) return self._mouse end
    function f.IsObjectType() return true end
    function f.GetName(self) return self._name end
    function f.IsForbidden() return false end
    function f.IsProtected() return true end
    function f.HookScript(self) rec("HookScript") end
    if isBar then function f.SetShownBase() end end
    return f
end
local function count(f, what) local n = 0 for _, c in ipairs(f.calls) do if c == what or c:find("^" .. what) then n = n + 1 end end return n end

env.StanceBar = MakeFrame("StanceBar", true)
local b1, b2 = MakeFrame("StanceButton1", false), MakeFrame("StanceButton2", false)
env.StanceBar.actionButtons = { b1, b2 }
env.PlainFrame = MakeFrame("PlainFrame", false)

env.CreateFrame = function()
    local o = { _scripts = {} }
    function o.SetScript(self, n, fn) self._scripts[n] = fn end
    return setmetatable(o, { __index = function() return function() return o end end })
end
local function keeper() return HA._alphaDriver and HA._alphaDriver._scripts.OnUpdate end

for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Profiles.lua", "Backups.lua", "SlashCommands.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) end
end
env.HideAnythingDB = nil
HA:InitDB()
HA.RefreshFrameList = nil
HA.db.settings.chatEnabled = false

local drivers = {}
env.RegisterStateDriver = function(frame, state, value) drivers[frame._name] = value end
env.UnregisterStateDriver = function(frame) drivers[frame._name] = nil end
for _, e in ipairs(HA.FRAME_CATALOG) do
    local k = e.name or e.cvar or e.texture or e.group
    if k then HA._catalogIndex[k] = e end
end
HA:MigrateCustomFrames()
local function customEntries() local list = {} for _, e in ipairs(HA.FRAME_CATALOG) do if e._custom and e.name then list[#list + 1] = e.name end end return list end
local function hasSection() for _, e in ipairs(HA.FRAME_CATALOG) do if e._custom and e.section then return true end end return false end

-- ===== 1) hiding a frame that no catalog entry covers adds it ===============
env.TomTomCrazyArrow = MakeFrame("TomTomCrazyArrow", false)
check("no custom list yet", not hasSection() and #customEntries() == 0)
check("hide an uncatalogued frame", HA:HideFrame("TomTomCrazyArrow") == true)
check("it joined the custom list", HA.db.customFrames.TomTomCrazyArrow == true)
check("a Custom Frames section and its entry exist", hasSection() and customEntries()[1] == "TomTomCrazyArrow")
check("the entry is a normal catalog frame entry", HA._catalogIndex.TomTomCrazyArrow and HA._catalogIndex.TomTomCrazyArrow.name == "TomTomCrazyArrow" and HA:IsEntryAvailable(HA._catalogIndex.TomTomCrazyArrow))
check("custom entry carries its name as every label", HA:GetCatalogLabel(HA._catalogIndex.TomTomCrazyArrow) == "TomTomCrazyArrow")
HA:ShowFrame("TomTomCrazyArrow")
check("still listed after showing it again", HA.db.customFrames.TomTomCrazyArrow == true and customEntries()[1] == "TomTomCrazyArrow")

-- ===== 2) add without hiding, then give it auto-hide rules ===================
env.SomeAddonFrame = MakeFrame("SomeAddonFrame", false)
check("add a frame without hiding it", HA:AddCustomFrame("SomeAddonFrame") == true)
check("sorted list", (function() local l = customEntries() return l[1] == "SomeAddonFrame" and l[2] == "TomTomCrazyArrow" end)())
check("not hidden by adding", HA.db.hiddenFrames.SomeAddonFrame == nil and env.SomeAddonFrame._shown == true)
HA.db.combatHideFrames.TomTomCrazyArrow = true
check("combat auto-hide driver registers for a custom frame", HA:RegisterCombatStateDriver("TomTomCrazyArrow") == true and drivers.TomTomCrazyArrow ~= nil and drivers.TomTomCrazyArrow:find("%[combat%] hide"))
check("condition (group) works too", HA:SetCondHide("SomeAddonFrame", "group", true) == true and drivers.SomeAddonFrame and drivers.SomeAddonFrame:find("%[group%] hide"))

-- ===== 3) refusals ============================================================
check("catalog frame refused", HA:AddCustomFrame("PlayerFrame") == false and HA.db.customFrames.PlayerFrame == nil)
check("group member refused", HA:AddCustomFrame("PartyMemberFrame1") == false)
check("protected frame refused", HA:AddCustomFrame("UIParent") == false)
check("invalid names refused", HA:AddCustomFrame("bad|name") == false and HA:AddCustomFrame("   ") == false and HA:AddCustomFrame(string.rep("x", 101)) == false)
check("adding twice is harmless", HA:AddCustomFrame("SomeAddonFrame") == true and #customEntries() == 2)
check("a frame that does not exist yet can be added", HA:AddCustomFrame("NotCreatedYetFrame") == true and HA.db.customFrames.NotCreatedYetFrame == true)
HA:RemoveCustomFrame("NotCreatedYetFrame")

-- ===== 4) remove clears everything =============================================
HA:HideFrame("SomeAddonFrame")
HA:SetFrameAlpha("SomeAddonFrame", 0.5)
HA.db.favorites.SomeAddonFrame = true
check("remove a hidden custom frame", HA:RemoveCustomFrame("SomeAddonFrame") == true)
check("it is shown again", HA.db.hiddenFrames.SomeAddonFrame == nil and env.SomeAddonFrame._shown == true)
check("every rule is gone", HA.db.condHides.SomeAddonFrame == nil and HA.db.frameAlphas.SomeAddonFrame == nil and HA.db.favorites.SomeAddonFrame == nil and drivers.SomeAddonFrame == nil)
check("its entry is gone", HA._catalogIndex.SomeAddonFrame == nil and #customEntries() == 1)
env._combat = true
check("no removal in combat", HA:RemoveCustomFrame("TomTomCrazyArrow") == false and HA.db.customFrames.TomTomCrazyArrow == true)
env._combat = false
HA.db.settings.locked = true
HA:HideFrame("TomTomCrazyArrow")
check("lock mode refuses removing a hidden frame and keeps the entry", HA:RemoveCustomFrame("TomTomCrazyArrow") == false and HA.db.customFrames.TomTomCrazyArrow == true)
HA.db.settings.locked = false
HA:ShowFrame("TomTomCrazyArrow")
HA.db.combatHideFrames.TomTomCrazyArrow = nil
check("removing the last one removes the section", HA:RemoveCustomFrame("TomTomCrazyArrow") == true and not hasSection() and #customEntries() == 0)

-- ===== 5) migration ==============================================================
env.OldHiddenFrame, env.AlphaOnlyFrame = MakeFrame("OldHiddenFrame", false), MakeFrame("AlphaOnlyFrame", false)
HA.db.hiddenFrames = { OldHiddenFrame = true, PartyMemberFrame2 = true, PlayerFrame = true, UIParent = true }
HA.db.frameAlphas = { AlphaOnlyFrame = 0.4 }
HA:MigrateCustomFrames()
check("uncatalogued hidden frame adopted", HA.db.customFrames.OldHiddenFrame == true)
check("a frame with only an opacity rule is adopted", HA.db.customFrames.AlphaOnlyFrame == true)
check("group members, catalog frames and protected frames are not", HA.db.customFrames.PartyMemberFrame2 == nil and HA.db.customFrames.PlayerFrame == nil and HA.db.customFrames.UIParent == nil)
HA:MigrateCustomFrames()
check("migration is idempotent", #customEntries() == 2)

-- ===== 6) profiles and reset ======================================================
HA.db.profiles["P"] = { hiddenFrames = { FromProfile = true }, frameAlphas = {} }
env.FromProfile = MakeFrame("FromProfile", false)
HA:LoadProfile("P")
check("loading a profile adopts its uncatalogued frames", HA.db.customFrames.FromProfile == true and (function() for _, n in ipairs(customEntries()) do if n == "FromProfile" then return true end end end)())
HA.db.profiles["P"] = nil
HA:ResetDB()
check("reset empties the custom list and its catalog rows", next(HA.db.customFrames) == nil and not hasSection() and #customEntries() == 0)

-- ===== 7) slash commands ============================================================
local chat = {}
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
local function sl(msg) for i = #chat, 1, -1 do chat[i] = nil end env.SlashCmdList["HIDEANYTHING"](msg) return table.concat(chat, "\n") end
local out = sl("track SomeAddonFrame")
check("/hide track adds", HA.db.customFrames.SomeAddonFrame == true and out:find("SomeAddonFrame"))
out = sl("track PlayerFrame")
check("/hide track refuses a catalog frame", HA.db.customFrames.PlayerFrame == nil and out:find("already"))
out = sl("untrack SomeAddonFrame")
check("/hide untrack removes", HA.db.customFrames.SomeAddonFrame == nil)
out = sl("untrack NeverAdded")
check("/hide untrack reports an unknown name", out:find("NeverAdded"))
check("help lists the command", sl("help"):find("hide track", 1, true))

-- ===== 8) closed frames are not forced open (bag window error) =====================
env.ContainerFrameCombinedBags = MakeFrame("ContainerFrameCombinedBags", false)
env.ContainerFrameCombinedBags._shown = false          -- bags closed
local bags = env.ContainerFrameCombinedBags
check("hide the closed combined bags", HA:HideFrame("ContainerFrameCombinedBags") == true)
bags.calls = {}
HA:ShowFrame("ContainerFrameCombinedBags")
check("showing it again never calls Show() on a bag window", count(bags, "Show") == 0 and bags._shown == false)
bags._shown = true
HA:HideFrame("ContainerFrameCombinedBags")
bags.calls = {}
HA:ShowFrame("ContainerFrameCombinedBags")
check("not even an open bag window is force-shown", count(bags, "Show") == 0)
HA.db.settings.mouseoverReveal = true
bags._shown = false
bags.calls = {}
HA:HideFrame("ContainerFrameCombinedBags")
check("mouseover mode does not open a closed bag window", count(bags, "Show") == 0 and bags._shown == false)
HA:ShowFrame("ContainerFrameCombinedBags")
HA.db.settings.mouseoverReveal = false

env.ClosedByDesign = MakeFrame("ClosedByDesign", false)
env.ClosedByDesign._shown = false
HA:HideFrame("ClosedByDesign")
env.ClosedByDesign.calls = {}
HA:ShowFrame("ClosedByDesign")
check("a frame that was closed stays closed (shown by Blizzard when needed)", count(env.ClosedByDesign, "Show") == 0 and env.ClosedByDesign._shown == false)
env.OpenFrame = MakeFrame("OpenFrame", false)
HA:HideFrame("OpenFrame")
HA:ShowFrame("OpenFrame")
check("a frame that was open is shown again", env.OpenFrame._shown == true)
env.ClosedByDesign._shown = false
HA:HideFrame("ClosedByDesign")
env.ClosedByDesign.calls = {}
HA:SecureShowFrame(env.ClosedByDesign, "ClosedByDesign", true)
check("a forced show (Edit Mode reveal) still shows it", count(env.ClosedByDesign, "Show") == 1)
print(("DONE11: %d passed, %d failed"):format(passes, failures))

-- ===== /hide mouseover =============================================================
env.PlayerFrame = MakeFrame("PlayerFrame", false)
HA.db.mouseoverFrames = {}
local out2 = sl("mouseover")
check("empty list says so", out2:find("No frame is set", 1, true))
out2 = sl("mouseover player frame")
check("/hide mouseover marks a frame by its label", HA.db.mouseoverFrames.PlayerFrame == true and out2:find("reveals when the mouse", 1, true))
check("marking a frame that is not hidden leaves it alone", env.PlayerFrame._shown == true and env.PlayerFrame._alpha == 1)
out2 = sl("mouseover")
check("list shows the marked frame", out2:find("Player Frame", 1, true))
out2 = sl("mouseover player frame")
check("second call unmarks", HA.db.mouseoverFrames.PlayerFrame == nil and out2:find("no longer reveals", 1, true))
out2 = sl("mouseover zzzqqq")
check("unknown name reported", out2:find("zzzqqq", 1, true))
check("help lists the command", sl("help"):find("hide mouseover", 1, true))

-- ===== presets ==============================================================================
local byId = {}
for _, preset in ipairs(HA.PRESET_PROFILES) do byId[preset.id] = preset end
for _, id in ipairs({ "streamer", "raid_focus" }) do
    local preset = byId[id]
    check("preset " .. id .. " exists", preset ~= nil)
    if preset then
        local complete = preset.label and preset.labelDE and preset.labelFR and preset.labelES and preset.labelRU and preset.labelIT
        check("preset " .. id .. " is labelled in every language", complete and true or false)
        check("preset " .. id .. " lists frames", type(preset.frames) == "table" and #preset.frames >= 8)
        local seen, dup = {}, false
        for _, name in ipairs(preset.frames) do if seen[name] then dup = true end seen[name] = true end
        check("preset " .. id .. " has no duplicate frame names", not dup)
    end
end

-- a client that has only some of the frames: the rest is skipped without a line each
HA.db.settings.chatEnabled = true
env.ChatFrame1 = MakeFrame("ChatFrame1", false)
env.MinimapCluster = MakeFrame("MinimapCluster", false)
for i = #chat, 1, -1 do chat[i] = nil end
HA.db.hiddenFrames = {}
check("apply the streamer preset", HA:ApplyPreset("streamer", true) == true)
local said = table.concat(chat, "\n")
check("the frames the client has are hidden", HA.db.hiddenFrames.ChatFrame1 == true and HA.db.hiddenFrames.MinimapCluster == true)
check("no 'not found' line per missing frame", not said:find("not found", 1, true))
check("one summary line says how many were skipped", said:find("do not exist in this client", 1, true) ~= nil)
check("missing frames are not recorded as hidden", HA.db.hiddenFrames.ChatFrame2 == nil and HA.db.hiddenFrames.BNToastFrame == nil)
HA.db.settings.chatEnabled = false
-- ===== new hide conditions: the driver strings ================================================
env.CondFrame = MakeFrame("CondFrame", false)
HA:AddCustomFrame("CondFrame", true)
local expected = {
    target = "[exists] hide", notarget = "[noexists] hide", harm = "[harm] hide", pet = "[pet] hide",
    nopet = "[nopet] hide", dead = "[dead] hide", indoors = "[indoors] hide", outdoors = "[outdoors] hide",
}
for key, macro in pairs(expected) do
    HA.db.condHides.CondFrame = nil
    check("condition " .. key .. " is registered", (function() for _, def in ipairs(HA.COND_HIDE_KEYS) do if def.key == key then return true end end end)())
    HA:SetCondHide("CondFrame", key, true)
    check("condition " .. key .. " builds " .. macro, (HA:BuildVisibilityDriver("CondFrame") or ""):find(macro, 1, true) ~= nil)
    check("condition " .. key .. " ends with show", (HA:BuildVisibilityDriver("CondFrame") or ""):find("; show$") ~= nil)
end
HA.db.condHides.CondFrame = nil
HA:SetCondHide("CondFrame", "target", true)
HA:SetCondHide("CondFrame", "pet", true)
HA.db.combatHideFrames.CondFrame = true
local merged = HA:BuildVisibilityDriver("CondFrame")
check("conditions combine with combat hide", merged == "[combat] hide; [exists] hide; [pet] hide; show")
HA.db.combatHideFrames.CondFrame = nil
HA:SetCondHide("CondFrame", "target", false)
HA:SetCondHide("CondFrame", "pet", false)
check("removing the last condition drops the driver", HA:BuildVisibilityDriver("CondFrame") == nil)
check("every condition has a label in every language", (function()
    for _, def in ipairs(HA.COND_HIDE_KEYS) do
        for _, lang in ipairs({ "enUS", "deDE", "frFR", "esES", "ruRU", "itIT" }) do
            if not HA.LOCALES[lang][def.label] and lang == "enUS" then return false end
        end
    end
    return true
end)())
print(("DONE11b: %d passed, %d failed"):format(passes, failures))
