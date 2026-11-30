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

for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Profiles.lua", "Backups.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) end
end
env.HideAnythingDB = nil
HA:InitDB()
HA.RefreshFrameList = nil
HA.db.settings.chatEnabled = false

check("action bar is recognised", HA.IsAlphaOnly(env.StanceBar) == true)
check("plain frame is not", HA.IsAlphaOnly(env.PlainFrame) == false)

-- 1) hiding a bar: alpha only
check("hide stance bar", HA:HideFrame("StanceBar") == true)
local sb = env.StanceBar
check("never Hide()", count(sb, "Hide") == 0)
check("never Show()/SetShown()", count(sb, "Show") == 0 and count(sb, "SetShown") == 0)
check("alpha set to 0", sb._alpha == 0 and count(sb, "SetAlpha:0") >= 1)
check("no hooks installed", count(sb, "HookScript") == 0 and HA.hookedFrames.StanceBar == "alpha")
check("recorded as hidden", HA.db.hiddenFrames.StanceBar == true and HA._alphaHidden.StanceBar == true)
check("mouse off on the bar and its buttons", sb._mouse == false and b1._mouse == false and b2._mouse == false)
check("alpha keeper running", HA._alphaRunning == true and keeper() ~= nil)

-- 2) Blizzard resets the alpha: the timer puts it back (also in combat)
sb._alpha = 1
env._combat = true
keeper()()
check("timer re-hides in combat without touching visibility", sb._alpha == 0 and count(sb, "Hide") == 0)
env._combat = false

-- 3) stance change in combat: nothing of ours runs inside Blizzard's SetShown chain
sb.calls = {}
sb:SetShown(true)                       -- what Blizzard's StanceBar:Update does
check("Blizzard's call is the only call", #sb.calls == 1 and sb.calls[1] == "SetShown")

-- 4) an Edit Mode reveal and the timer do not fight
HA._editModeRevealed.StanceBar = true
sb._alpha = 1
keeper()()
check("timer stands down during Edit Mode reveal", sb._alpha == 1)
HA._editModeRevealed.StanceBar = nil

-- 5) showing it again: alpha back, mouse back, no Show()
sb.calls = {}
check("show stance bar", HA:ShowFrame("StanceBar") ~= false)
check("alpha restored, still no Show()", sb._alpha == 1 and count(sb, "Show") == 0)
check("mouse restored", sb._mouse == true and b1._mouse == true and b2._mouse == true)
check("no longer tracked", HA._alphaHidden.StanceBar == nil and HA.db.hiddenFrames.StanceBar == nil)
keeper()()
check("keeper stops when nothing is left", keeper() == nil and HA._alphaRunning == false)

-- 6) ordinary frames keep the old behaviour (Hide/Show + hooks)
check("hide plain frame", HA:HideFrame("PlainFrame") == true)
check("plain frame is really hidden", count(env.PlainFrame, "Hide") >= 1 and env.PlainFrame._shown == false)
check("plain frame is hooked", HA.hookedFrames.PlainFrame ~= nil and HA.hookedFrames.PlainFrame ~= "alpha")
HA:ShowFrame("PlainFrame")
check("plain frame shown again", env.PlainFrame._shown == true)

-- 7) mouseover reveal mode: still no Show()
HA.db.settings.mouseoverReveal = true
sb.calls = {}
HA:HideFrame("StanceBar")
check("mouseover mode: no Show/Hide on the bar", count(sb, "Show") == 0 and count(sb, "Hide") == 0 and sb._alpha == 0)
HA:ShowFrame("StanceBar")
HA.db.settings.mouseoverReveal = false

-- 8) switching mouseover mode off/on with a hidden bar: still alpha only
HA:HideFrame("StanceBar")
sb.calls = {}
HA.db.settings.mouseoverReveal = true
HA:ApplyMouseoverRevealMode()
HA.db.settings.mouseoverReveal = false
HA:ApplyMouseoverRevealMode()
check("mode switches never call Show/Hide on the bar", count(sb, "Show") == 0 and count(sb, "Hide") == 0)
check("bar ends hidden again", sb._alpha == 0)

-- 9) login reapply and post-combat resweep
sb._alpha = 1
HA:ReapplyHiddenFrames()
check("reapply hides by alpha", sb._alpha == 0 and count(sb, "Hide") == 0)
sb._alpha = 1
HA:ResweepHiddenFrames()
check("resweep hides by alpha", sb._alpha == 0 and count(sb, "Hide") == 0)

-- 10) show all
HA:ShowAllFrames()
check("show all brings the bar back without Show()", sb._alpha == 1 and count(sb, "Show") == 0 and sb._mouse == true)

-- 11) hook report knows the new mode
HA:HideFrame("StanceBar")
local chat2 = {}
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat2[#chat2 + 1] = m end }
HA:PrintHookReport()
check("hook report mentions alpha only", table.concat(chat2, "\n"):find("alpha only", 1, true))

-- ===== micro menu / bags: NOT treated as action bars ========================
local function MakeFrame2(name, opts)
    local f = MakeFrame(name, false)
    f._children = {}
    f.GetChildren = function(self) return unpack(self._children) end
    f.IsMouseOver = function(self) return self._over or false end
    f.GetLeft = function() return opts.l end
    f.GetRight = function() return opts.r end
    f.GetTop = function() return opts.t end
    f.GetBottom = function() return opts.b end
    f.GetEffectiveScale = function() return 1 end
    if opts.shownBase then f.SetShownBase = function() end end
    return f
end

env.MicroMenuContainer = MakeFrame2("MicroMenuContainer", { l = 900, r = 1000, b = 0, t = 40, shownBase = true })  -- has SetShownBase but no actionButtons
local mm = env.MicroMenuContainer
local mb1, mb2 = MakeFrame2("CharacterMicroButton", { l = 900, r = 920, b = 0, t = 40 }), MakeFrame2("BagSlot", { l = 940, r = 960, b = 0, t = 40 })
mm._children = { mb1, mb2 }
check("micro menu is not an action bar", HA.IsAlphaOnly(mm) == false)
check("hide micro menu", HA:HideFrame("MicroMenuContainer") == true)
check("micro menu uses the normal Hide path", count(mm, "Hide") >= 1 and mm._shown == false)
check("micro menu gets the OnShow hook", count(mm, "HookScript") == 1)
HA:ShowFrame("MicroMenuContainer")

-- ===== mouseover mode on a Blizzard bar: children must not answer the mouse ===
local tickers = {}
env.C_Timer.NewTicker = function(sec, fn) local t = { fn = fn, Cancel = function(self) self.cancelled = true end } tickers[#tickers + 1] = t return t end
env.GetScreenWidth = function() return 1920 end
env.GetScreenHeight = function() return 1080 end
env.UIParent = { GetEffectiveScale = function() return 1 end }
local cursor = { 0, 0 }
env.GetCursorPosition = function() return cursor[1], cursor[2] end

HA.db.settings.mouseoverReveal = true
HA:StopMouseoverWatch()
HA._mouseoverTicker = nil
mm._over = false
check("hide micro menu in mouseover mode", HA:HideFrame("MicroMenuContainer") == true)
check("faded out and still shown", mm._alpha == 0 and mm._shown == true)
check("the frame's own mouse is off", mm._mouse == false)
check("children no longer answer the mouse (no tooltips)", mb1._mouse == false and mb2._mouse == false)

local tick = tickers[#tickers].fn
-- cursor far away: nothing happens
cursor = { 100, 500 }
tick()
check("no reveal when the cursor is elsewhere", mm._alpha == 0 and mb1._mouse == false)

-- cursor on another monitor: reported at / beyond the window edge, inside the bar's rectangle when clamped
cursor = { 1920, 20 }          -- clamped to the right edge, level with the bar
mm._over = false
tick()
check("cursor clamped to the window edge does not reveal the bar", mm._alpha == 0)
cursor = { 2500, 20 }          -- right of the window
tick()
check("cursor outside the window does not reveal the bar", mm._alpha == 0)

-- really hovering the bar: IsMouseOver says so
mm._over = true
tick()
check("hovering reveals the bar", mm._alpha == 1)
check("children answer the mouse again while it is shown", mb1._mouse == true and mb2._mouse == true and mm._mouse == true)
mm._over = false
tick()
check("leaving fades it out again", mm._alpha == 0 and mb1._mouse == false and mm._mouse == false)

-- a truly hidden frame (alpha-immune style) is still reachable by position inside the window
mm._shown = false
cursor = { 950, 20 }
mm._over = false
tick()
check("rectangle fallback still works inside the window for hidden frames", mm._alpha == 1)
mm._shown = true
mm._over = false
tick()

-- switching the mode off gives every mouse state back
HA.db.settings.mouseoverReveal = false
HA:ApplyMouseoverRevealMode()
check("mode off: everything hidden normally, mouse states restored", mm._shown == false and mb1._mouse == true and mb2._mouse == true)
HA:ShowFrame("MicroMenuContainer")
check("shown again: mouse on", mm._mouse == true and mb1._mouse == true)

-- ===== mouseover reveal for single frames =============================================
HA.db.settings.mouseoverReveal = false
HA:StopMouseoverWatch()
HA._mouseoverTicker = nil
mm._over = false
mm._shown, mm._alpha, mm._mouse = true, 1, true
mb1._mouse, mb2._mouse = true, true
HA.db.mouseoverFrames = {}
cursor = { 100, 500 }

check("nothing uses mouseover to begin with", HA:UsesMouseover() == false and HA:IsMouseoverFrame("MicroMenuContainer") == false)
check("hide with the global option off: plain hide", HA:HideFrame("MicroMenuContainer") == true and mm._shown == false)

check("mark the hidden frame for mouseover", HA:SetMouseoverFrame("MicroMenuContainer", true) == true and HA.db.mouseoverFrames.MicroMenuContainer == true)
check("it is now faded out but shown (so it can be revealed)", mm._shown == true and mm._alpha == 0)
check("its children no longer answer the mouse", mb1._mouse == false and mb2._mouse == false)
check("only this frame counts", HA:IsMouseoverFrame("MicroMenuContainer") == true and HA:IsMouseoverFrame("PlainFrame") == false)
check("the watcher runs", HA:UsesMouseover() == true and tickers[#tickers] ~= nil and not tickers[#tickers].cancelled)

local tick2 = tickers[#tickers].fn
mm._over = true
tick2()
check("hovering reveals the marked frame", mm._alpha == 1 and mb1._mouse == true)
mm._over = false
tick2()
check("leaving fades it out again", mm._alpha == 0 and mb1._mouse == false)

-- an unmarked hidden frame is untouched by the watcher
env.PlainFrame = MakeFrame2("PlainFrame", { l = 100, r = 200, b = 0, t = 40 })
HA:HideFrame("PlainFrame")
env.PlainFrame._over = true
tick2()
check("an unmarked hidden frame stays hidden under the cursor", env.PlainFrame._shown == false and env.PlainFrame._alpha == 0)
env.PlainFrame._over = false

-- post-combat sweep leaves the marked frame alone and re-hides a stray one
mm._alpha = 0
env.PlainFrame._shown = true
HA:ResweepHiddenFrames()
check("sweep does not fight a mouseover frame", mm._shown == true and mm._alpha == 0)
check("sweep still re-hides an ordinary hidden frame", env.PlainFrame._shown == false)

-- profiles carry the marks
local snap = HA:SnapshotProfile()
check("profile snapshot keeps the marks", snap.mouseoverFrames and snap.mouseoverFrames.MicroMenuContainer == true)
HA.db.profiles["MO"] = { hiddenFrames = { MicroMenuContainer = true }, mouseoverFrames = {} }
HA:LoadProfile("MO")
check("a profile without the mark brings the frame back to plain hidden", HA.db.mouseoverFrames.MicroMenuContainer == nil and mm._shown == false and mb1._mouse == true)
HA.db.profiles["MO"].mouseoverFrames = { MicroMenuContainer = true }
HA:LoadProfile("MO")
check("a profile with the mark reveals on mouseover", mm._shown == true and mm._alpha == 0 and mb1._mouse == false)

-- unmarking
check("unmark", HA:SetMouseoverFrame("MicroMenuContainer", false) == true and HA.db.mouseoverFrames.MicroMenuContainer == nil)
check("the frame is plainly hidden again, mouse input given back", mm._shown == false and mb1._mouse == true and mb2._mouse == true and mm._mouse == true)
check("the watcher stops when nothing uses mouseover", HA:UsesMouseover() == false)
tick2 = tickers[#tickers].fn
tick2()
check("a leftover tick ends the watcher", tickers[#tickers].cancelled == true)

-- hiding a frame that is already marked uses the reveal path from the start
HA:SetMouseoverFrame("MicroMenuContainer", true)
HA:ShowFrame("MicroMenuContainer")
check("showing a marked frame restores it fully", mm._alpha == 1 and mm._mouse == true and mb1._mouse == true)
mm.calls = {}
HA:HideFrame("MicroMenuContainer")
check("hiding a marked frame fades it out without Hide()", count(mm, "Hide") == 0 and mm._shown == true and mm._alpha == 0)
HA:ShowFrame("MicroMenuContainer")

-- combat
env._combat = true
check("no marking in combat", HA:SetMouseoverFrame("PlainFrame", true) == false and HA.db.mouseoverFrames.PlainFrame == nil)
env._combat = false

-- bad input
check("rejects empty and non-string names", HA:SetMouseoverFrame("", true) == false and HA:SetMouseoverFrame(nil, true) == false)

-- the global option still covers everything
HA.db.mouseoverFrames = {}
HA.db.settings.mouseoverReveal = true
check("global option covers every frame", HA:IsMouseoverFrame("AnythingAtAll") == true and HA:UsesMouseover() == true)
HA.db.settings.mouseoverReveal = false
HA:SetMouseoverFrame("MicroMenuContainer", false)
print(("DONE10b: %d passed, %d failed"):format(passes, failures))
