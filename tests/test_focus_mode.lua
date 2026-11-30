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

for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Profiles.lua", "Backups.lua", "SlashCommands.lua", "Doctor.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) end
end
env.HideAnythingDB = nil
HA:InitDB()
HA.RefreshFrameList = nil
HA.db.settings.chatEnabled = false

local chat = {}
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
local function said() return table.concat(chat, "\n") end
local function clearChat() for i = #chat, 1, -1 do chat[i] = nil end end
local function sl(msg) clearChat() env.SlashCmdList["HIDEANYTHING"](msg) return said() end

HA.RefreshFrameList = nil
HA.db.settings.chatEnabled = true
for _, e in ipairs(HA.FRAME_CATALOG) do
    local k = e.name or e.cvar or e.texture or e.group
    if k then HA._catalogIndex[k] = e end
end

-- a small "client": some catalog frames exist, one is a group member, one is protected
local names = { "PlayerFrame", "TargetFrame", "FocusFrame", "ChatFrame1", "MinimapCluster", "BuffFrame",
                "PartyMemberFrame1", "PartyMemberFrame2", "EditModeManagerFrame", "GameTooltip" }
for _, name in ipairs(names) do env[name] = MakeFrame(name, false) end
env.HideAnythingOptionsFrame = MakeFrame("HideAnythingOptionsFrame", false)

-- ===== refusals ===========================================================================
check("focus is off at the start", HA:FocusActive() == false)
check("no favorites: refused with a hint", HA:StartFocus() == false and sl("focus"):find("have none", 1, true) ~= nil)
check("nothing was changed by the refusal", next(HA.db.hiddenFrames) == nil and HA:FocusActive() == false)

HA:SetFavorite("PlayerFrame", true)
HA:SetFavorite("TargetFrame", true)
env._combat = true
check("refused in combat", HA:StartFocus() == false and HA:FocusActive() == false)
env._combat = false
HA.db.settings.locked = true
check("refused in lock mode", HA:StartFocus() == false)
HA.db.settings.locked = false
HA._peeking = true
check("refused during a peek", HA:StartFocus() == false)
HA._peeking = false

-- ===== turning it on ==========================================================================
HA.db.hiddenFrames = { BuffFrame = true }          -- already hidden before
HA.db.hiddenCVars = { chatBubbles = true }
HA.db.frameAlphas = { FocusFrame = 0.5 }
HA.db.combatHideFrames = { ChatFrame1 = true }
HA.db.activeProfile = "MyProfile"
local before = HA:DeepCopy(HA.db.hiddenFrames)

local list, kept = HA:CollectFocusFrames()
local listed = {}
for _, n in ipairs(list) do listed[n] = true end
check("favorites are never in the list to hide", not listed.PlayerFrame and not listed.TargetFrame and kept == 2)
check("other frames of the client are", listed.FocusFrame and listed.ChatFrame1 and listed.MinimapCluster)
check("group members are included", listed.PartyMemberFrame1 and listed.PartyMemberFrame2)
check("protected frames are excluded", not listed.GameTooltip)
check("Edit Mode manager is excluded", not listed.EditModeManagerFrame)
check("the addon windows are excluded", not listed.HideAnythingOptionsFrame)
check("frames the client lacks are not listed", not listed.ObjectiveTrackerFrame)

clearChat()
check("turn on", HA:StartFocus() == true and HA:FocusActive() == true)
check("a safety copy was made", HA.db.backups[1] and HA.db.backups[1].label == "focus")
check("favorites stay visible", HA.db.hiddenFrames.PlayerFrame == nil and HA.db.hiddenFrames.TargetFrame == nil and env.PlayerFrame._shown == true)
check("everything else is hidden", HA.db.hiddenFrames.FocusFrame and HA.db.hiddenFrames.ChatFrame1 and HA.db.hiddenFrames.MinimapCluster and HA.db.hiddenFrames.PartyMemberFrame1)
check("really hidden in the client", env.ChatFrame1._shown == false and env.MinimapCluster._shown == false)
check("what was hidden before is still hidden", HA.db.hiddenFrames.BuffFrame == true)
check("CVars, opacity and rules are untouched", HA.db.hiddenCVars.chatBubbles == true and HA.db.frameAlphas.FocusFrame == 0.5 and HA.db.combatHideFrames.ChatFrame1 == true)
check("the active profile marker is kept", HA.db.activeProfile == "MyProfile")
check("the message reports the numbers", said():find("Focus mode on", 1, true) and said():find("2", 1, true))
check("the previous state is stored for the way back", HA.db.focusBackup and HA.db.focusBackup.hiddenFrames.BuffFrame == true and HA.db.focusBackup.hiddenFrames.ChatFrame1 == nil)
check("turning on twice does nothing", HA:StartFocus() == false)

-- ===== survives a reload ===========================================================================
check("the stored state is plain data (survives saving)", type(HA.db.focusBackup) == "table")
HA:RunLoginReapply()
check("after a login reapply focus mode is still on", HA:FocusActive() and HA.db.hiddenFrames.ChatFrame1 == true)

-- ===== turning it off ============================================================================
env._combat = true
check("not in combat", HA:EndFocus() == false and HA:FocusActive() == true)
env._combat = false
clearChat()
check("turn off", HA:EndFocus() == true and HA:FocusActive() == false)
check("exactly the previous hidden set is back", (function()
    for k in pairs(before) do if not HA.db.hiddenFrames[k] then return false end end
    for k in pairs(HA.db.hiddenFrames) do if not before[k] then return false end end
    return true
end)())
check("frames are shown again", env.ChatFrame1._shown == true and env.MinimapCluster._shown == true)
check("the previously hidden frame stays hidden", env.BuffFrame._shown == false)
check("CVars, opacity and rules still untouched", HA.db.hiddenCVars.chatBubbles == true and HA.db.frameAlphas.FocusFrame == 0.5 and HA.db.combatHideFrames.ChatFrame1 == true)
check("active profile marker kept", HA.db.activeProfile == "MyProfile")
check("the stored state is gone", HA.db.focusBackup == nil and said():find("Focus mode off", 1, true) ~= nil)
check("ending when it is not on does nothing", HA:EndFocus() == false)

-- ===== a deliberate new state ends the mode ======================================================
HA:StartFocus()
HA:ShowAllFrames(true)
check("Show all ends focus mode", HA:FocusActive() == false and next(HA.db.hiddenFrames) == nil)
HA.db.hiddenFrames = {}
HA:StartFocus()
HA.db.profiles["P"] = { hiddenFrames = { MinimapCluster = true } }
HA:LoadProfile("P")
check("loading a profile ends focus mode and uses the profile", HA:FocusActive() == false and HA.db.hiddenFrames.MinimapCluster == true and HA.db.hiddenFrames.ChatFrame1 == nil)
-- an automatic profile switch is not a choice: it leaves focus mode alone
HA.db.hiddenFrames = {}
HA:StartFocus()
HA:LoadProfile("P", "world")
check("an automatic switch does not end focus mode", HA:FocusActive() == true)
HA:EndFocus()

-- ===== slash, toggle, doctor ======================================================================
HA.db.hiddenFrames = {}
local out = sl("focus")
check("/hide focus turns it on", HA:FocusActive() and out:find("Focus mode on", 1, true))
check("doctor reports it", table.concat(HA:BuildDoctorReport(), "\n"):find("Focus mode: ON", 1, true) ~= nil)
out = sl("focus")
check("/hide focus again turns it off", not HA:FocusActive() and out:find("Focus mode off", 1, true))
check("help lists the command", sl("help"):find("hide focus", 1, true))
HA:SetFavorite("PlayerFrame", false)
HA:SetFavorite("TargetFrame", false)
check("favorites that do not exist in the client do not count", (function() HA:SetFavorite("NotInThisClient", true) return HA:StartFocus() == false end)())

-- bad saved data is dropped on load
HA.db.focusBackup = "garbage"
HA:InitDB()
check("a corrupt stored state is ignored", HA.db.focusBackup == nil and HA:FocusActive() == false)
print(("DONE: %d passed, %d failed"):format(passes, failures))
