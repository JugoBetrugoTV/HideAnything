-- Frame identifier: the picker's hover mode names every named frame under
-- the cursor (also frames that ignore the mouse or are not in the catalog),
-- lets the user mark one with the wheel / Up / Down, hides it on click and
-- adds it to the Own frames list on Shift-click. /hide id opens it directly.
local ADDON_DIR = (HA_DIR or os.getenv("HA_DIR") or ".") .. "/"
local failures, passes = 0, 0
local chat = {}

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
env.C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end,
                NewTimer = function() return { Cancel = function() end } end }
env.C_AddOns = { GetAddOnMetadata = function() return "1.10.0" end }
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
env.SlashCmdList = {}
env.UISpecialFrames = {}
env.StaticPopupDialogs = {}
env.hooksecurefunc = function() end
env.InCombatLockdown = function() return env._combat or false end
env.IsInInstance = function() return false, "none" end
env.IsControlKeyDown = function() return false end
env.IsShiftKeyDown = function() return env._shift or false end
env.IsAltKeyDown = function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.RegisterStateDriver = function() end
env.UnregisterStateDriver = function() end
env.SetCVar = function() end
env.GetCVar = function() return "1" end
env.GetTime = function() return 0 end
env.UnitName = function() return "Tester" end
env.GetRealmName = function() return "Realm" end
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

---------------------------------------------------------------------------
-- UI objects the addon creates: they keep their scripts and texts
---------------------------------------------------------------------------
local allFonts = {}
local UIObj
local M = {}
function M.SetScript(self, k, fn) self._scripts[k] = fn end
function M.GetScript(self, k) return self._scripts[k] end
function M.HookScript(self, k, fn) self._scripts[k] = fn end
function M.Show(self) self._shown = true end
function M.Hide(self)
    local was = self._shown
    self._shown = false
    if was and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function M.IsShown(self) return self._shown end
function M.IsVisible(self) return self._shown end
function M.SetText(self, t) self._text = t or "" end
function M.GetText(self) return self._text end
function M.GetName(self) return self._name end
function M.SetWidth(self, w) self._w = w end
function M.SetHeight(self, h) self._h = h end
function M.SetSize(self, w, h) self._w, self._h = w, h end
function M.GetWidth(self) return self._w end
function M.GetHeight(self) return self._h end
function M.GetStringHeight() return 12 end
function M.GetStringWidth() return 50 end
function M.GetEffectiveScale() return 1 end
function M.SetPropagateKeyboardInput(self, v) self._prop = v end
function M.CreateFontString(self)
    local f = UIObj()
    f._parent = self
    allFonts[#allFonts + 1] = f
    return f
end
function M.CreateTexture(self) return UIObj() end
UIObj = function(name)
    local o = { _name = name, _scripts = {}, _shown = true, _text = "", _w = 100, _h = 20 }
    return setmetatable(o, { __index = function(_, k) return M[k] or function() end end })
end
env.CreateFrame = function(_, name)
    local o = UIObj(name)
    if name then env[name] = o end
    return o
end
env.UIParent = UIObj("UIParent")
env.UIParent._w, env.UIParent._h = 1920, 1080
env.GameTooltip = UIObj("GameTooltip")
env.WorldFrame = UIObj("WorldFrame")

---------------------------------------------------------------------------
-- Game frames: a rectangle, visible or not, the methods hiding needs
---------------------------------------------------------------------------
local gameFrames = {}
local function MakeFrame(name, l, b, w, h, visible)
    local f = { _name = name, _alpha = 1, _shown = visible ~= false, _mouse = true, _rect = { l, b, w, h } }
    function f.Show(self) self._shown = true end
    function f.Hide(self) self._shown = false end
    function f.SetShown(self, v) self._shown = v end
    function f.IsShown(self) return self._shown end
    function f.IsVisible(self) return self._shown end
    function f.SetAlpha(self, a) self._alpha = a end
    function f.GetAlpha(self) return self._alpha end
    function f.EnableMouse(self, v) self._mouse = v end
    function f.IsMouseEnabled(self) return self._mouse end
    function f.IsObjectType() return true end
    function f.GetName(self) return self._name end
    function f.IsForbidden() return false end
    function f.IsProtected() return false end
    function f.HookScript() end
    function f.GetRect(self) return unpack(self._rect) end
    function f.GetEffectiveScale() return 1 end
    function f.GetParent() return nil end
    setmetatable(f, { __index = function() return function() end end })
    gameFrames[#gameFrames + 1] = f
    f._index = #gameFrames
    env[name] = f
    return f
end

-- cursor at (120, 120)
local tomtom  = MakeFrame("TomTomCrazyArrow", 100, 100, 50, 50)      -- ignores the mouse, not in the catalog
local player  = MakeFrame("PlayerFrame", 90, 90, 200, 200)           -- what the game reports under the mouse
local big     = MakeFrame("SomeBigBackdrop", 0, 0, 1000, 800)
MakeFrame("HiddenThing", 110, 110, 30, 30, false)                    -- not shown: not listed
MakeFrame("FarAway", 500, 500, 10, 10)                               -- elsewhere: not listed
MakeFrame("HideAnythingSomething", 0, 0, 2000, 2000)                 -- our own: not listed
-- a forbidden frame: any access fails, which must not break the picker
local forbidden = setmetatable({}, { __index = function() error("forbidden object") end })
gameFrames[#gameFrames + 1] = forbidden
local forbiddenIndex = #gameFrames

env.EnumerateFrames = function(f)
    if f == nil then return gameFrames[1] end
    if f == forbidden then return gameFrames[forbiddenIndex + 1] end
    return gameFrames[f._index + 1]
end
env._cx, env._cy = 120, 120
env.GetCursorPosition = function() return env._cx, env._cy end
env.GetMouseFoci = function() return env._foci or {} end

for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua",
                     "FrameSelector.lua", "Profiles.lua", "Backups.lua", "SlashCommands.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) failures = failures + 1 end
end
env.HideAnythingDB = nil
HA:InitDB()
HA.RefreshFrameList = nil
for _, e in ipairs(HA.FRAME_CATALOG) do
    local k = e.name or e.cvar or e.texture or e.group
    if k then HA._catalogIndex[k] = e end
end
HA:MigrateCustomFrames()

local function slash(msg)
    for i = #chat, 1, -1 do chat[i] = nil end
    env.SlashCmdList["HIDEANYTHING"](msg)
    return table.concat(chat, "\n")
end
local picker = env.HideAnythingFramePicker
check("picker found", picker ~= nil)

local function shownFonts(pattern)
    local out = {}
    for _, f in ipairs(allFonts) do
        if f._shown and (not f._parent or f._parent._shown) and f._text:find(pattern, 1, true) then
            out[#out + 1] = f
        end
    end
    return out
end
local function tick(n)
    for _ = 1, (n or 1) do picker._scripts.OnUpdate(picker, 0.2) end
end
local function markedRow()
    for _, f in ipairs(shownFonts("|cff00ff66>|r")) do return f._text end
    return ""
end

-- ===== 1) /hide id opens the picker in identifier mode ======================
env._foci = { player }
slash("id")
check("/hide id opens the picker", picker._shown == true and HA:IsFramePickerActive())
check("in hover (identifier) mode, not the grid", HA:IsPickerGridMode() == false)
check("the instructions name Shift-click and the wheel", #shownFonts("Shift-Click") > 0 and #shownFonts("Mouse wheel") > 0)
check("the saved grid choice is untouched", HA:GetSetting("pickerGrid") ~= false)

-- ===== 2) the list: every named, visible frame under the cursor ============
tick()
local title = shownFonts("Frames under the cursor")
check("list title with the count", #title == 1 and title[1]._text:find("(3)", 1, true))
check("the list is shown", title[1] and title[1]._parent._shown)
check("a frame that ignores the mouse is listed", #shownFonts("TomTomCrazyArrow") > 0)
check("the big backdrop is listed", #shownFonts("SomeBigBackdrop") > 0)
check("hidden frames are not listed", #shownFonts("HiddenThing") == 0)
check("frames elsewhere are not listed", #shownFonts("FarAway") == 0)
check("our own frames are not listed", #shownFonts("HideAnythingSomething") == 0)
check("the frame the game reports is marked first", markedRow():find("PlayerFrame", 1, true))
check("catalog frames say they are in the list", #shownFonts("in list") > 0)
check("sizes are shown", #shownFonts("50x50") > 0 and #shownFonts("200x200") > 0)

-- innermost first: TomTom (smallest), PlayerFrame, the backdrop
local order = {}
for _, f in ipairs(allFonts) do
    if f._shown and f._parent and title[1] and f._parent == title[1]._parent then
        for _, n in ipairs({ "TomTomCrazyArrow", "PlayerFrame", "SomeBigBackdrop" }) do
            if f._text:find(n, 1, true) and not f._text:find("Frames under") then order[#order + 1] = n end
        end
    end
end
check("innermost frame first", order[1] == "TomTomCrazyArrow" and order[2] == "PlayerFrame" and order[3] == "SomeBigBackdrop")

-- ===== 3) wheel and arrow keys move the mark ===============================
picker._scripts.OnMouseWheel(picker, 1)
check("wheel up marks the next frame in", markedRow():find("TomTomCrazyArrow", 1, true))
check("the top line names the marked frame", #shownFonts("|cff00c761TomTomCrazyArrow") > 0)
picker._scripts.OnKeyDown(picker, "DOWN")
check("Down marks the next frame out", markedRow():find("PlayerFrame", 1, true))
check("Up / Down are not passed on to the game", picker._prop == false)
picker._scripts.OnKeyDown(picker, "A")
check("other keys still reach the game", picker._prop == true)
picker._scripts.OnKeyDown(picker, "DOWN")
picker._scripts.OnKeyDown(picker, "DOWN")
check("the mark wraps around", markedRow():find("TomTomCrazyArrow", 1, true))
tick()
check("the same frames keep the mark when the mouse moves on", markedRow():find("TomTomCrazyArrow", 1, true))

-- ===== 4) Shift-click adds the marked frame to Own frames ===================
local listedBefore = #shownFonts("in list")
env._shift = true
picker._scripts.OnMouseDown(picker, "LeftButton")
env._shift = false
check("Shift-click adds it to Own frames", HA.db.customFrames.TomTomCrazyArrow == true)
check("... without hiding it", not HA.db.hiddenFrames.TomTomCrazyArrow and tomtom._shown == true)
check("... and the picker stays open", picker._shown == true)
check("it now says it is in the list", markedRow():find("TomTomCrazyArrow", 1, true)
      and #shownFonts("in list") == listedBefore + 1)

-- ===== 5) a click hides the marked frame ====================================
picker._scripts.OnMouseDown(picker, "LeftButton")
check("click hides the marked frame", HA.db.hiddenFrames.TomTomCrazyArrow == true)
check("the picker closes after hiding", picker._shown == false and not HA:IsFramePickerActive())
HA:ShowFrame("TomTomCrazyArrow")

-- ===== 6) nothing named under the cursor =====================================
env._cx, env._cy = 1500, 1000
env._foci = {}
slash("id")
tick()
check("empty spot: count 0", #shownFonts("Frames under the cursor (0)") == 1)
check("empty spot: explains unnamed frames", #shownFonts("No named frame here") == 1)
local ok = pcall(picker._scripts.OnMouseWheel, picker, -1)
check("wheel on an empty list is harmless", ok)
picker._scripts.OnMouseDown(picker, "LeftButton")
check("click on nothing hides nothing", next(HA.db.hiddenFrames) == nil)
slash("id")
check("/hide id again closes it", picker._shown == false)

-- ===== 7) frames that appear later are found ================================
env._cx, env._cy = 120, 120
env._foci = {}
slash("identify")
tick()
check("alias /hide identify works", picker._shown == true and #shownFonts("(3)") >= 1)
MakeFrame("LateArrival", 115, 115, 10, 10)
tick()
check("not yet in the old snapshot", #shownFonts("LateArrival") == 0)
tick(30)
check("found after the snapshot is rebuilt", #shownFonts("LateArrival") > 0)
-- no mouse focus here, so the catalog look-up by position decides: the
-- smallest catalog frame under the cursor, which since the Shift-click above
-- is TomTomCrazyArrow (an Own frame now)
check("when the frames change, the game's pick is marked again", markedRow():find("TomTomCrazyArrow", 1, true))
slash("id")

-- ===== 8) grid mode leaves the keys alone ===================================
HA:ToggleFramePicker()
check("the normal picker still opens in grid mode", HA:IsPickerGridMode() == true)
picker._scripts.OnKeyDown(picker, "UP")
check("grid mode passes Up on", picker._prop == true)
check("no identifier list in grid mode", #shownFonts("Frames under the cursor") == 0)
HA:ToggleFramePicker()

-- ===== 9) help ==============================================================
local help = slash("help")
check("help lists /hide id", help:find("/hide id", 1, true) ~= nil)

print(("DONE: %d passed, %d failed"):format(passes, failures))
