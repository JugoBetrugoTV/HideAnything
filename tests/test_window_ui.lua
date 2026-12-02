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


-- Recording frames: remember visibility, text, scripts and the parent chain
local allObjs = {}
local methods = {}
local function visible(o)
    while type(o) == "table" do
        if o._shown == false then return false end
        o = o._parent
    end
    return true
end

local function NewObj(kind, parent, name)
    if type(parent) ~= "table" then parent = nil end
    local o = { _kind = kind, _parent = parent, _shown = true, _text = "", _scripts = {},
                _children = {}, _name = name, _height = 0 }
    if parent and parent._children then parent._children[#parent._children + 1] = o end
    allObjs[#allObjs + 1] = o
    return setmetatable(o, {
        __index = function(t, k)
            if k == "initialized" or k == "refreshTimer" or k == "cat" or k == "_reset" or k == "_isModified" then return nil end
            if methods[k] then return methods[k] end
            if k == "Low" or k == "High" or k == "Text" or k == "Left" or k == "Right" or k == "Middle" then
                return NewObj("fs", t)
            end
            return function() return NewObj("x", t) end
        end,
        __call = function() return NewObj("x", t) end,
        __add = function() return 1 end, __sub = function() return 1 end, __mul = function() return 1 end,
        __div = function() return 1 end, __unm = function() return 1 end, __concat = function() return "" end,
        __lt = function() return false end, __le = function() return false end,
    })
end
methods.Show = function(o) o._shown = true end
methods.Hide = function(o) o._shown = false end
methods.SetShown = function(o, v) o._shown = v and true or false end
methods.IsShown = function(o) return o._shown end
methods.IsVisible = function(o) return visible(o) end
methods.SetText = function(o, t) o._text = t or "" end
methods.GetText = function(o) return o._text end
methods.SetScript = function(o, name, fn) o._scripts[name] = fn end
methods.GetScript = function(o, name) return o._scripts[name] end
methods.CreateFontString = function(o) local c = NewObj("fs", o) c._owner = o return c end
methods.CreateTexture = function(o) return NewObj("tex", o) end
methods.GetStringHeight = function() return 12 end
methods.GetWidth = function() return 520 end
methods.GetHeight = function(o) return o._height end
methods.SetHeight = function(o, h) o._height = h end
methods.SetSize = function(o, w, h) o._height = h end
methods.IsObjectType = function() return true end
methods.GetName = function(o) return o._name end
methods.IsForbidden = function() return false end
methods.IsProtected = function() return false end
methods.SetVerticalScroll = function(o, v) o._scroll = v end
methods.GetAlpha = function() return 1 end
methods.SetAlpha = function(o, a) o._alpha = a end
methods.SetValue = function(o, v) o._value = v end
methods.GetValue = function(o) return o._value or 0 end
env.CreateFrame = function(kind, name, parent) return NewObj(kind, parent, name) end
env.UIParent = NewObj("Frame", nil, "UIParent")
env.EditModeManagerFrame = NewObj("Frame", nil, "EditModeManagerFrame")
for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Highlight.lua",
                     "FrameSelector.lua", "Tooltips.lua", "Minimap.lua", "FloatingButton.lua",
                     "UI.lua", "SlashCommands.lua", "Profiles.lua", "Backups.lua", "Doctor.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) failures = failures + 1 end
end


env.HideAnythingDB = nil
HA:InitDB()
HA.db.profiles["P"] = { hiddenFrames = {} }
HA.L = HA.L or {}
local L = HA.L

-- ===================================================================
-- The whole window: frames tab (sidebar, views, search, cards),
-- profiles tab, about tab, tabs and status bar.
-- ===================================================================
env.C_Timer.NewTimer = function() return { Cancel = function() end } end
-- pooled widgets move between cards: the stub has to follow SetParent like the client does
methods.SetParent = function(o, p) o._parent = p end
local popups = {}
env.StaticPopup_Show = function(name) popups[#popups + 1] = name end
for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "ChatFrame1", "MinimapCluster", "SomeAddonFrame", "TomTomCrazyArrow" }) do
    env[name] = NewObj("Frame", nil, name)
end
HA.db.hiddenFrames = {}
HA.db.activeProfile = nil

HA:ToggleOptionsPanel()
HA:SelectTab(1)
HA:DoRefreshFrameList()

local function fsWith(text, exact)
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and visible(o) then
            if exact and o._text == text then return o end
            if not exact and o._text:find(text, 1, true) then return o end
        end
    end
end
local function shown(text) return fsWith(text, false) ~= nil end
-- a sidebar entry of the frame list: a visible button with an id
local function nav(label)
    for _, o in ipairs(allObjs) do
        local owner = o._kind == "fs" and rawget(o, "_owner")
        if owner and o._text == label and type(rawget(owner, "id")) == "string" and visible(owner) then return owner end
    end
end
local function open(label) local b = nav(label) b._scripts.OnClick(b) end
-- the catalog row that shows a label (rows are pooled: only visible ones count)
local function row(label)
    for _, o in ipairs(allObjs) do
        local owner = o._kind == "fs" and rawget(o, "_owner")
        local plain = o._kind == "fs" and o._text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        if owner and rawget(owner, "_toggleBg") and visible(owner) and plain:find(label, 1, true) and o == owner._label then return owner end
    end
end
local function byName(n)
    for _, o in ipairs(allObjs) do if rawget(o, "_name") == n then return o end end
end

-- 1) tabs and sidebar
local tabsWithIcons = 0
for _, o in ipairs(allObjs) do
    local n = rawget(o, "_name")
    if o._kind == "Button" and type(n) == "string" and n:find("^HideAnythingTab%d") and rawget(o, "_icon") then tabsWithIcons = tabsWithIcons + 1 end
end
check("every tab has an icon", tabsWithIcons == 4)
for _, key in ipairs({ "FR_NAV_ALL", "FR_NAV_HIDDEN", "UI_FAVORITES", "FR_NAV_RECENT", "FR_NAV_CUSTOM" }) do
    check("frame list sidebar entry: " .. key, nav(L[key]) ~= nil)
end
check("a sidebar entry per category", nav("Unit Frames") ~= nil and nav("Chat") ~= nil)
local framesSidebar = nav(L["FR_NAV_ALL"])._parent._parent._parent    -- item > list child > scroll > sidebar
check("the frame list sidebar is shown with its tab", visible(nav(L["FR_NAV_ALL"])))
HA:SelectTab(2)
check("and hidden with another tab", nav(L["FR_NAV_ALL"]) == nil)
HA:SelectTab(1)
HA:DoRefreshFrameList()
check("show all and reset sit in the sidebar", fsWith(L["UI_BTN_SHOW_ALL"], true) ~= nil and fsWith(L["UI_BTN_RESET"], true) ~= nil)

-- 2) the "all frames" view: one card per category, rows inside the cards
check("all frames is the first view", HA.db.ui.framesView == nil and nav(L["FR_NAV_ALL"])._active == true)
check("page title", fsWith(L["FR_NAV_ALL"], true) ~= nil)
local pf = row("Player Frame")
check("the Player Frame row is listed", pf ~= nil)
check("rows sit inside their card (drawn above it)", pf and pf._parent and pf._parent._kind == "Frame" and rawget(pf._parent, "_head") ~= nil)
check("the category card is titled", shown("Unit Frames"))
check("a row shows the technical name under the label", pf and pf._techName._text:find("PlayerFrame", 1, true) ~= nil)

-- 3) hiding marks the row, the category and the Hidden entry
pf._toggleBg._scripts.OnClick(pf._toggleBg)
check("the switch hides the frame", HA.db.hiddenFrames.PlayerFrame == true)
HA:DoRefreshFrameList()
pf = row("Player Frame")
check("hidden rows get the orange marker", pf._stateBar._shown == true)
-- groups whose members are all hidden count as hidden entries too
check("the Hidden entry counts it", tonumber(nav(L["FR_NAV_HIDDEN"])._badge._text or "") ~= nil)
check("the category counts it", nav("Unit Frames")._badge._text == "1")
check("the card title says how many are hidden", shown(L["FR_HIDDEN_N"]:format(1)))
check("the status bar counts it", shown(L["STATUS_HIDDEN_COUNT"]:format(1)))

-- 4) folding a category in the all view
local unitCard = pf._parent
unitCard._head._scripts.OnClick(unitCard._head)
HA:DoRefreshFrameList()
check("a folded category hides its rows", row("Player Frame") == nil)
for _, c in ipairs(allObjs) do
    if c._kind == "Frame" and rawget(c, "_head") and visible(c) and c._title._text:find("Unit Frames", 1, true) then unitCard = c end
end
unitCard._head._scripts.OnClick(unitCard._head)
HA:DoRefreshFrameList()
check("and unfolds again", row("Player Frame") ~= nil)

-- 5) a category view
open("Unit Frames")
check("category view is remembered", HA.db.ui.framesView == "sec:Unit Frames")
check("it shows that category", row("Player Frame") ~= nil and row("Target Frame") ~= nil)
check("and nothing else", row("Chat") == nil)
check("its entry is lit", nav("Unit Frames")._active == true and nav(L["FR_NAV_ALL"])._active == false)
check("page header names it", fsWith("Unit Frames", true) ~= nil)

-- 6) hidden view
open(L["FR_NAV_HIDDEN"])
check("hidden view lists hidden frames", row("Player Frame") ~= nil)
check("and only those", row("Target Frame") == nil)
HA.db.hiddenFrames.SomeAddonFrame = true
HA:DoRefreshFrameList()
check("frames hidden by name get their own card", shown(L["CFG_HEADER_CUSTOM_HIDDEN"]) and shown("SomeAddonFrame"))
local showBtn
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text == L["UI_BTN_SHOW"] and visible(o) then showBtn = o._owner end
end
check("with a Show button", showBtn ~= nil)
showBtn._scripts.OnClick(showBtn)
check("Show brings it back", HA.db.hiddenFrames.SomeAddonFrame == nil)

-- 7) search: every category; inside the Hidden view only hidden entries
local search = byName("HideAnythingSearchBox")
check("the search box keeps its global name (Ctrl+F)", search ~= nil)
local function typeSearch(text)
    search._text = text
    search._scripts.OnTextChanged(search)
    HA:DoRefreshFrameList()
end
open(L["FR_NAV_ALL"])
typeSearch("target")
check("search finds rows", row("Target Frame") ~= nil)
check("search hides the rest", row("Player Frame") == nil)
check("search header", fsWith(L["CFG_SEARCH_RESULTS"], true) ~= nil)
open(L["FR_NAV_HIDDEN"])
check("picking a view ends the search", search._text == "" and row("Player Frame") ~= nil)
typeSearch("frame")
check("in the Hidden view the search only finds hidden entries", row("Player Frame") ~= nil and row("Target Frame") == nil)
check("the Hidden entry stays lit while searching", nav(L["FR_NAV_HIDDEN"])._active == true)
typeSearch("zzzqqq")
check("no match message", shown(L["FR_NO_MATCH"]))
typeSearch("")

-- 8) favorites view
HA.db.favorites = {}
open(L["UI_FAVORITES"])
check("empty favorites explain how to add one", shown(L["FR_FAV_EMPTY"]))
HA:SetFavorite("TargetFrame", true)
HA:DoRefreshFrameList()
local tf = row("Target Frame")
check("favorites view lists the favorite", tf ~= nil)
check("with a star", tf and tf._label._text:find("|cffffd100*|r", 1, true) ~= nil)
check("the entry counts favorites", nav(L["UI_FAVORITES"])._badge._text == "1")

-- 9) recently hidden
HA:HideFrame("FocusFrame")
open(L["FR_NAV_RECENT"])
check("recent view lists what was just hidden", row("Focus Frame") ~= nil)

-- 10) own frames: add by name
open(L["FR_NAV_CUSTOM"])
check("own frames: the add-by-name card", shown(L["CFG_HEADER_CUSTOM"]) and shown(L["FR_CUSTOM_HINT"]))
local input = byName("HideAnythingCustomInput")
check("the name field", input ~= nil)
input._text = "TomTomCrazyArrow"
local addBtn
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text == L["UI_BTN_ADD"] and visible(o) then addBtn = o._owner end
end
addBtn._scripts.OnClick(addBtn)
check("Add puts the frame in the list", HA.db.customFrames.TomTomCrazyArrow == true)
HA:DoRefreshFrameList()
check("own frames view shows it", row("TomTomCrazyArrow") ~= nil)
check("the custom category gets no second sidebar entry", nav("Custom Frames") == nil and nav(L["FR_NAV_CUSTOM"]) ~= nil)
check("the input is inside a card", input._parent._parent._parent and rawget(input._parent._parent._parent, "_head") ~= nil)

-- 11) context menu, highlight switch, picker button
open("Unit Frames")
pf = row("Player Frame")
pf._scripts.OnMouseDown(pf, "RightButton")
local menu
for _, o in ipairs(allObjs) do if o._name == "HideAnythingContextMenu" then menu = o end end
check("right-click still opens the menu", menu and menu._shown == true)
local hl
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text == "@" and rawget(o, "_owner") and o._owner._kind == "Button" and visible(o) and rawget(o._owner, "_text") == o and o._owner._height == 22 and o._owner._parent and not rawget(o._owner._parent, "_toggleBg") then hl = o._owner end
end
check("highlight switch in the page header", hl ~= nil)
local before = HA.db.settings.highlightEnabled
hl._scripts.OnClick(hl)
check("it switches frame highlighting", HA.db.settings.highlightEnabled == not before)
hl._scripts.OnClick(hl)
check("a picker button in the page header", fsWith(L["CFG_OV_PICKER"], true) ~= nil)

-- 12) show all from the sidebar
local showAll = fsWith(L["UI_BTN_SHOW_ALL"], true)._owner
showAll._scripts.OnClick(showAll)
check("Show All in the sidebar shows everything", next(HA.db.hiddenFrames) == nil)
local resetAll = fsWith(L["UI_BTN_RESET"], true)._owner
resetAll._scripts.OnClick(resetAll)
check("Reset All asks first", popups[#popups] == "HIDEANYTHING_CONFIRM_RESET")

-- 13) status bar: profile, focus, lock
HA.db.activeProfile = "P"
HA.db.settings.locked = true
HA:DoRefreshFrameList()
check("status bar shows the active profile", shown(L["CFG_OV_PROFILE"] .. ": |cffffffffP|r"))
check("status bar shows lock mode", shown("|cffff6644" .. L["CFG_LOCK_MODE"] .. "|r"))
HA.db.settings.locked = false
HA:RefreshSettingsRows()
check("and drops it when unlocked", not shown("|cffff6644" .. L["CFG_LOCK_MODE"] .. "|r"))

-- 14) profiles tab
HA.db.profiles = { P = { hiddenFrames = { PlayerFrame = true, ChatFrame1 = true }, combatHideFrames = { TargetFrame = true }, savedTime = 0 } }
HA:SelectTab(2)
HA:RefreshProfileList()
check("profiles page header", fsWith(L["UI_PROFILES"], true) ~= nil and shown(L["PROF_PAGE_DESC"]))
check("list card counts the profiles", shown(L["PROF_SEC_LIST"]:format(1)))
local prow
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text:find("P|r", 1, true) and rawget(o, "_owner") and rawget(o._owner, "_loadBtn") and visible(o) then prow = o._owner end
end
check("one row per profile", prow ~= nil)
check("the row says what is in it", prow and prow._info._text:find("2 ", 1, true) ~= nil and prow._info._text:find("C1", 1, true) ~= nil)
check("the active profile is tagged", prow and prow._nameLabel._text:find(L["PROF_ACTIVE"], 1, true) ~= nil and prow._activeBar._shown == true)
check("load, copy, export and delete on the row", prow._loadBtn and prow._copyBtn and prow._exportBtn and prow._delBtn)
prow._scripts.OnMouseDown(prow, "LeftButton")
check("a click on the row fills the name field", byName("HideAnythingProfileInput")._text == "P")
local exported
local realExport = HA.ExportProfile
HA.ExportProfile = function(_, name) exported = name end
prow._exportBtn._scripts.OnClick(prow._exportBtn)
HA.ExportProfile = realExport
check("export from the row", exported == "P")
prow._delBtn._scripts.OnClick(prow._delBtn)
check("delete from the row asks first", popups[#popups] == "HIDEANYTHING_CONFIRM_DELETE_PROFILE" and HA._pendingDeleteProfile == "P")
byName("HideAnythingProfileInput")._text = "Second"
local saveBtn = fsWith(L["UI_BTN_SAVE_PROFILE"], true)._owner
saveBtn._scripts.OnClick(saveBtn)
check("save from the card", HA.db.profiles.Second ~= nil and shown(L["PROF_SEC_LIST"]:format(2)))
local presetButtons = 0
for _, o in ipairs(allObjs) do
    if o._kind == "Button" and rawget(o, "_pid") and o._shown then presetButtons = presetButtons + 1 end
end
check("presets card has a button per preset", presetButtons == #HA:GetAllPresets())
check("preset hint", shown(L["PRESET_HINT"]))
-- cards are stacked: save & load, profiles, presets
local manageTop, listTop
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text == "|cff00c761" .. L["PROF_SEC_MANAGE"] .. "|r" then manageTop = o._owner end
    if o._kind == "fs" and o._text:find(L["PROF_SEC_LIST"]:format(2), 1, true) then listTop = o._owner end
end
check("profile cards exist", manageTop ~= nil and listTop ~= nil)

-- 15) about tab: tiles follow the state when the tab is shown
HA.db.hiddenFrames = { PlayerFrame = true, ChatFrame1 = true, MinimapCluster = true }
HA:SelectTab(4)
check("about header", shown("Hide Anything " .. L["ABOUT_DESC"]))
check("hidden tile counts on show", fsWith("3", true) ~= nil)
check("profiles tile", fsWith("2", true) ~= nil)
check("commands come from the help texts", shown("/hide focus") and shown("/hide peek"))
check("info card", shown(L["ABOUT_SEC_INFO"]) and shown("JugoBetrugoTV"))
check("info card shows Wago and GitHub", shown("addons.wago.io/addons/hide-anything") and shown("github.com/JugoBetrugoTV/HideAnything"))
do
    local bugBtn
    for _, o in ipairs(allObjs) do
        local owner = o._kind == "fs" and rawget(o, "_owner")
        if owner and o._text == L["ABOUT_BTN_BUG"] and visible(owner) then bugBtn = owner end
    end
    local called = false
    local realBug = HA.ShowBugReport
    HA.ShowBugReport = function() called = true end
    if bugBtn and bugBtn._scripts.OnClick then bugBtn._scripts.OnClick(bugBtn, "LeftButton") end
    HA.ShowBugReport = realBug
    check("about tab has a report-a-bug button that opens the report", bugBtn ~= nil and called)
end
HA.db.hiddenFrames = {}
HA:SelectTab(4)
check("tiles refresh", fsWith("0", true) ~= nil)

print(("DONE: %d passed, %d failed"):format(passes, failures))
