-- 1.11.1: fades (combat, show in between), undo of textures and profile loads,
-- rules after showing a frame, frames that appear late, the login message
-- filter, C_SpecializationInfo, init steps that fail on their own.
local ADDON_DIR = (HA_DIR or os.getenv("HA_DIR") or ".") .. "/"
local failures, passes = 0, 0
local chat = {}

local frames = {}            -- every CreateFrame, for its OnUpdate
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
env.GetBuildInfo = function() return "12.1.7", "71087", "Dec 1 2026", 120107 end
env.WOW_PROJECT_ID = 1
env.C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
env.C_AddOns = { GetAddOnMetadata = function() return "1.10.0" end }
-- frames record their events and scripts (the event frame is the first one)
local registered = {}
env.CreateFrame = function()
    local f = Stub()
    local own = {}
    rawset(f, "RegisterEvent", function(_, ev) registered[ev] = true end)
    rawset(f, "UnregisterEvent", function(_, ev) registered[ev] = nil end)
    rawset(f, "SetScript", function(_, k, fn) own[k] = fn end)
    rawset(f, "_scripts", own)
    frames[#frames + 1] = f
    return f
end
-- a druid with three specializations
local SPECS = { { 102, "Balance", 1 }, { 104, "Guardian", 2 }, { 105, "Restoration", 3 } }
env.GetNumSpecializations = function() return #SPECS end
env.C_SpecializationInfo = { GetSpecialization = function() return env._spec end }
env.C_SpecializationInfo.GetSpecializationInfo = function(i) local s = SPECS[i] if s then return s[1], s[2], "desc", s[3] end end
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


local timers = {}
env.C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
local function RunTimers() local t = timers timers = {} for _, fn in ipairs(t) do fn() end end
local function Tick(dt)
    for _, f in ipairs(frames) do
        local fn = rawget(f, "_scripts").OnUpdate
        if fn then fn(f, dt) end
    end
end
local function Event(...) rawget(HA.eventFrame, "_scripts").OnEvent(HA.eventFrame, ...) end

-- a frame with real state; Show / Hide in combat on a protected one is counted
local blocked = 0
local function Frame(name, shown, protected)
    local f = { shown = shown, alpha = 1, mouse = true }
    local function set(v)
        if protected and env._combat then blocked = blocked + 1 return end
        f.shown = v
    end
    function f:Show() set(true) end
    function f:Hide() set(false) end
    function f:SetShown(v) set(v) end
    function f:IsShown() return f.shown end
    function f:SetAlpha(a) f.alpha = a end
    function f:GetAlpha() return f.alpha end
    function f:IsObjectType() return true end
    function f:IsProtected() return protected end
    function f:GetName() return name end
    function f:IsMouseOver() return f.over or false end
    function f:IsMouseEnabled() return f.mouse end
    function f:EnableMouse(v) f.mouse = v end
    env[name] = f
    return f
end
local drivers = {}
env.RegisterStateDriver = function(f, _, d) drivers[f] = d end
env.UnregisterStateDriver = function(f) drivers[f] = nil end

env.HideAnythingDB = nil
HA:InitDB()
for _, e in ipairs(HA.FRAME_CATALOG) do
    local k = e.name or e.cvar or e.texture or e.group
    if k then HA._catalogIndex[k] = e end
end
local S = HA.db.settings

-- C_SpecializationInfo ------------------------------------------------------
check("retail edition", HA.edition == "retail")
env._spec = 2
local id, specName = HA:GetCurrentSpec()
check("spec read without the old globals", id == 104 and specName == "Guardian")
check("spec list without the old globals", #HA:GetSpecList() == 3)
check("spec event registered without the old globals", registered.PLAYER_SPECIALIZATION_CHANGED == true)
HA.edition = "classic"
check("namespace ignored on Classic Era", HA:GetCurrentSpec() == nil and #HA:GetSpecList() == 0)
HA.edition = "retail"

-- fades ---------------------------------------------------------------------
S.fadeEnabled = true
local f = Frame("FadeProt", true, true)
HA:HideFrame("FadeProt")
check("hidden at once in the saved set", HA.db.hiddenFrames.FadeProt == true and f.shown)
env._combat = true
Tick(5)
check("fade end in combat does not touch a protected frame", blocked == 0 and f.alpha == 0 and f.shown)
env._combat = false
Event("PLAYER_REGEN_ENABLED")
check("it is hidden when combat ends", f.shown == false)

local g = Frame("FadeFree", true)
HA:HideFrame("FadeFree")
Tick(0.05)
HA:ShowFrame("FadeFree")
check("show during the fade-out works", HA.db.hiddenFrames.FadeFree == nil)
Tick(5) Tick(5)
check("and the frame stays visible", g.shown and g.alpha == 1)
HA:HideFrame("FadeFree")
Tick(0.05)
HA:ShowAllFrames(true)
Tick(5)
check("show all during the fade-out wins", g.shown and g.alpha == 1 and not HA.db.hiddenFrames.FadeFree)
HA:HideFrame("FadeFree") Tick(5)
HA:ShowFrame("FadeFree") Tick(0.05)
HA:Undo() Tick(5)
check("a running fade-in does not bring a hidden frame back", g.shown == false and g.alpha == 0)
HA:ShowFrame("FadeFree") Tick(5)

-- fade + mouseover: mouse input and the map come back
local mm = Frame("Minimap", true)
S.mouseoverReveal = true
HA:HideFrame("Minimap") Tick(5)
check("mouseover mode blanks the minimap", mm.shown == false and mm.mouse == false)
HA:ShowFrame("Minimap") Tick(5)
check("fade-in gives map and mouse back", mm.shown and mm.mouse == true and mm.alpha == 1)
S.mouseoverReveal = false
S.fadeEnabled = false

-- rules after showing ---------------------------------------------------------
local r = Frame("RuleFrame", true)
HA.db.hiddenFrames.RuleFrame = true
HA.db.condHides.RuleFrame = { mounted = true }
HA:RunLoginReapply()
check("no driver while hidden", drivers[r] == nil and r.shown == false)
HA:ShowFrame("RuleFrame")
check("rule works again right after showing", drivers[r] == "[mounted] hide; show")
HA:SetCondHide("RuleFrame", "mounted", false)
check("clearing the rule drops the driver", drivers[r] == nil and r.shown)

local closed = Frame("ClosedWindow", false)
HA:AddCustomFrame("ClosedWindow", true)
HA:RemoveCustomFrame("ClosedWindow")
check("removing an own frame does not open a closed window", closed.shown == false)

-- late frames -----------------------------------------------------------------
registered.ADDON_LOADED = nil
HA.db.hiddenFrames.LateWindow = true
HA.db.frameAlphas.LateAlpha = 0.5
HA:RunLoginReapply()
check("waits for missing frames", registered.ADDON_LOADED == true)
timers = {}
local late = Frame("LateWindow", true)
Event("ADDON_LOADED", "Blizzard_Late")
Event("ADDON_LOADED", "Blizzard_Late2")
check("one check for several addons", #timers == 1)
RunTimers()
check("late frame is hidden", late.shown == false)
check("still waiting for the other one", registered.ADDON_LOADED == true)
local la = Frame("LateAlpha", true)
env._combat = true
Event("ADDON_LOADED", "Other") RunTimers()
check("nothing in combat", la.alpha == 1)
env._combat = false
Event("PLAYER_REGEN_ENABLED")
check("opacity follows after combat", la.alpha == 0.5)
check("and the event is dropped", registered.ADDON_LOADED == nil)

-- a retry must not hide what was shown meanwhile
HA.db.hiddenFrames.RetryFrame = true
HA:ReapplyHiddenFrames()
HA.db.hiddenFrames.RetryFrame = nil
local rf = Frame("RetryFrame", true)
RunTimers()
check("retry respects a changed set", rf.shown)

-- undo ------------------------------------------------------------------------
HA:ShowAllFrames(true)
local wipe = env.wipe
wipe(HA._undoStack) wipe(HA._redoStack)
local tex = Frame("SomeTexture", true)
HA:HideTexture("SomeTexture")
HA:Undo()
check("texture undo", tex.shown and #HA._undoStack == 0 and #HA._redoStack == 1)
HA:Redo()
check("texture redo", tex.shown == false and #HA._undoStack == 1 and #HA._redoStack == 0)
HA:Undo()
wipe(HA._undoStack) wipe(HA._redoStack)

local a, b = Frame("ProfA", true), Frame("ProfB", true)
HA.db.hiddenFrames = { ProfA = true }
HA:SaveProfile("A")
HA:ShowAllFrames(true)
HA:HideFrame("ProfB")
HA.db.activeProfile = nil
wipe(HA._undoStack)
HA:LoadProfile("A")
check("profile loaded", a.shown == false and b.shown and HA.db.activeProfile == "A")
HA:Undo()
check("undo brings the state before it back", a.shown and b.shown == false and HA.db.activeProfile == nil)
HA:Redo()
check("redo loads it again", a.shown == false and b.shown and HA.db.activeProfile == "A")
HA:Undo()
check("and undo once more", a.shown and b.shown == false)
HA:Redo()
S.locked = true
check("lock mode blocks undo", HA:Undo() == false and a.shown == false and #HA._undoStack == 1)
S.locked = false

-- login messages --------------------------------------------------------------
local filter
env.ERR_FRIEND_ONLINE_SS = "|Hplayer:%s|h[%s]|h has come online."
env.ERR_FRIEND_OFFLINE_S = "%s has gone offline."
env.ChatFrameUtil = { AddMessageEventFilter = function(_, fn) filter = fn end }
HA._loginMsgHooked = false
HA:SetupLoginMessageHide()
S.hideLoginMsg = true
check("friend online is filtered", filter(nil, nil, "|Hplayer:Bob|h[Bob]|h has come online.") == true)
check("friend offline is filtered", filter(nil, nil, "Bob has gone offline.") == true)
check("other messages stay", filter(nil, nil, "Bob has gone fishing.") == false)
env.issecretvalue = function() return true end
check("secret text is left alone", filter(nil, nil, "Bob has gone offline.") == false)
env.issecretvalue = nil
S.hideLoginMsg = false

-- init ------------------------------------------------------------------------
local reached = false
HA.SetupLoginMessageHide = function() error("gone in a new patch") end
HA.RegisterSettingsCategory = function() reached = true end
HA._initDone = false
HA:OnInitialize()
check("one failing part does not stop the rest", reached and HA._initDone == true)

print(("DONE: %d passed, %d failed"):format(passes, failures))
