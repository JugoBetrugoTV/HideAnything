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
methods.SetWidth = function(o, w) o._width = w end
methods.SetScale = function(o, s) o._scale = s end
methods.HookScript = function(o, name, fn)
    local prev = o._scripts[name]
    o._scripts[name] = prev and function(...) prev(...) fn(...) end or fn
end
env.CreateFrame = function(kind, name, parent) return NewObj(kind, parent, name) end
env.UIParent = NewObj("Frame", nil, "UIParent")
env.EditModeManagerFrame = NewObj("Frame", nil, "EditModeManagerFrame")
for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Highlight.lua",
                     "FrameSelector.lua", "Tooltips.lua", "Minimap.lua", "FloatingButton.lua",
                     "UI.lua", "SlashCommands.lua", "Profiles.lua", "Backups.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) failures = failures + 1 end
end


env.HideAnythingDB = nil
HA:InitDB()
HA.db.profiles["P"] = { hiddenFrames = {} }
HA.L = HA.L or {}
local L = HA.L

HA:ToggleOptionsPanel()
HA:SelectTab(3)

-- find the row that owns a label text
local function rowFor(labelText)
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text == labelText and o._owner and o._owner._kind == "Button"
           and type(rawget(o._owner, "_search")) == "string" then return o._owner end
    end
end
local function hasText(text)
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text == text then return true end
    end
    return false
end
local function shownText(text)
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text == text and visible(o) then return true end
    end
    return false
end

-- 1) nothing lost: every option of the old page still has a row (plus frame highlighting)
local expected = {
    "CFG_MINIMAP_BTN", "CFG_FLOATING_BTN", "CFG_LOCK_MODE", "CFG_CHAT_FEEDBACK", "CFG_SHOW_LOAD_MSG", "CFG_PICKER_GRID",
    "CFG_HIGHLIGHT_ENABLED",
    "CFG_FADE_ANIM", "CFG_MOUSEOVER_REVEAL", "CFG_MOUSEOVER_ALPHA", "CFG_EDITMODE_REVEAL",
    "CFG_KEY_UNDO", "CFG_KEY_REDO", "CFG_KEY_PICKER",
    "CFG_AUTO_PER_CHAR", "AUTO_CTX_WORLD", "AUTO_CTX_PARTY", "AUTO_CTX_RAID", "AUTO_CTX_PVP", "AUTO_CTX_ARENA",
    "CFG_HIDE_RAID_TOOLTIP", "CFG_HIDE_LOGIN_MSG", "CFG_HIDE_HELPTIPS", "CFG_HIDE_NAMEPLATE_AURAS",
    "CFG_PEEK", "CFG_FOCUS", "CFG_BACKUP_NOW", "CFG_ROLLBACK",
}
local rows = {}
for _, key in ipairs(expected) do
    rows[key] = rowFor(L[key])
    check("row exists: " .. key, rows[key] ~= nil)
end
local function vis(key) return rows[key] and visible(rows[key]) end

-- the sidebar: one entry per page, shown only with the settings tab
local navItems = {}
for _, o in ipairs(allObjs) do
    local owner = o._kind == "fs" and rawget(o, "_owner")
    if owner and owner._kind == "Button" and type(rawget(owner, "id")) == "string" then
        navItems[o._text] = o._owner
    end
end
local function nav(key) return navItems[L[key]] end
for _, key in ipairs({ "CFG_CAT_OVERVIEW", "CFG_CAT_GENERAL", "CFG_CAT_LOOK", "CFG_CAT_KEYS", "CFG_NAV_AUTO", "CFG_CAT_CLUTTER", "CFG_CAT_SAFETY" }) do
    check("sidebar entry: " .. key, nav(key) ~= nil)
end
local sidebar = nav("CFG_CAT_GENERAL")._parent
check("sidebar is shown with the settings tab", sidebar._shown == true)
HA:SelectTab(1)
check("sidebar hides with another tab", sidebar._shown == false)
HA:SelectTab(3)
check("and comes back", sidebar._shown == true)

local function open(key) local b = nav(key) b._scripts.OnClick(b) end

-- 2) pages
check("first visit opens the overview", HA.db.ui.settingsCat == nil and not vis("CFG_MINIMAP_BTN") and not vis("CFG_FADE_ANIM"))
check("overview shows the status tiles", shownText(L["CFG_OV_HIDDEN"]) and shownText(L["CFG_OV_PROFILE"]) and shownText(L["CFG_OV_FOCUS"]) and shownText(L["CFG_OV_COPIES"]))
check("overview page title", shownText(L["CFG_CAT_OVERVIEW"]))
check("the active entry is marked", nav("CFG_CAT_OVERVIEW")._active == true and nav("CFG_CAT_GENERAL")._active == false)

open("CFG_CAT_GENERAL")
check("General shows its rows", vis("CFG_MINIMAP_BTN") and vis("CFG_LOCK_MODE") and vis("CFG_PICKER_GRID") and vis("CFG_HIGHLIGHT_ENABLED"))
check("General hides the rows of other pages", not vis("CFG_FADE_ANIM") and not vis("CFG_KEY_UNDO") and not vis("CFG_PEEK"))
check("page is remembered", HA.db.ui.settingsCat == "general")
check("page header follows", shownText(L["CFG_GROUP_GENERAL"]) and shownText(L["CFG_PAGE_GENERAL_DESC"]))
check("overview tiles are gone", not shownText(L["CFG_OV_HIDDEN"]))
check("scroll goes back to the top", (function() for _, o in ipairs(allObjs) do if o._name == "HideAnythingTabScroll3" then return o._scroll == 0 end end end)())

open("CFG_CAT_KEYS")
check("Keys shows only keybind rows", vis("CFG_KEY_UNDO") and vis("CFG_KEY_REDO") and vis("CFG_KEY_PICKER") and not vis("CFG_MINIMAP_BTN"))
check("category is remembered", HA.db.ui.settingsCat == "keys")
open("CFG_CAT_LOOK")
check("Look shows its rows", vis("CFG_FADE_ANIM") and vis("CFG_MOUSEOVER_REVEAL") and vis("CFG_MOUSEOVER_ALPHA") and vis("CFG_EDITMODE_REVEAL"))
check("the opacity slider is indented under mouseover reveal", rows["CFG_MOUSEOVER_ALPHA"]._indent == 16 and rows["CFG_MOUSEOVER_REVEAL"]._indent == 0)
open("CFG_CAT_SAFETY")
check("Safety shows peek, focus, copies", vis("CFG_PEEK") and vis("CFG_FOCUS") and vis("CFG_BACKUP_NOW") and vis("CFG_ROLLBACK"))
open("CFG_NAV_AUTO")
check("Auto profiles shows situations and the per-character switch", vis("AUTO_CTX_WORLD") and vis("AUTO_CTX_ARENA") and vis("CFG_AUTO_PER_CHAR"))
open("CFG_CAT_CLUTTER")
check("Clutter shows its rows", vis("CFG_HIDE_RAID_TOOLTIP") and vis("CFG_HIDE_LOGIN_MSG") and vis("CFG_HIDE_HELPTIPS") and vis("CFG_HIDE_NAMEPLATE_AURAS"))

-- search box (in the sidebar)
local searchBg
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text == "|cff555560" .. L["CFG_SEARCH_PH"] .. "|r" then searchBg = o._owner end
end
check("search box built", searchBg ~= nil and searchBg._parent == sidebar)
local edit
for _, c in ipairs(searchBg._children) do if c._kind == "EditBox" then edit = c end end
local function typeSearch(text)
    edit._text = text
    edit._scripts.OnTextChanged(edit)
end

-- 3) search looks through every page
open("CFG_CAT_GENERAL")
typeSearch("fade")
check("search finds a row of another page", vis("CFG_FADE_ANIM"))
check("search hides the rest", not vis("CFG_MINIMAP_BTN") and not vis("CFG_KEY_UNDO"))
check("search header", shownText(L["CFG_SEARCH_RESULTS"]))
check("no sidebar entry is active while searching", nav("CFG_CAT_GENERAL")._active == false)
check("the card title names the page", (function()
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and visible(o) and o._text:find(L["CFG_CAT_LOOK"] .. "  /  ", 1, true) then return true end
    end
end)())
typeSearch("zzzzqq")
check("empty state shown", shownText(L["CFG_NO_MATCH"]))
typeSearch("")
check("clearing the search returns to the page", vis("CFG_MINIMAP_BTN") and not vis("CFG_FADE_ANIM") and nav("CFG_CAT_GENERAL")._active == true)
-- a page title matches all of its options
typeSearch(string.lower(L["CFG_GROUP_KEYBINDS"]))
check("page title search shows all its rows", vis("CFG_KEY_UNDO") and vis("CFG_KEY_REDO") and vis("CFG_KEY_PICKER") and not vis("CFG_FADE_ANIM"))
typeSearch(string.lower(L["CFG_OV_HIDDEN"]))
check("the overview is not part of the search", not shownText(L["CFG_OV_HIDDEN"]))
typeSearch("restore")
check("search finds the roll back list", vis("CFG_ROLLBACK"))
typeSearch("fade")
open("CFG_CAT_KEYS")
check("picking a page ends the search", vis("CFG_KEY_UNDO") and not vis("CFG_FADE_ANIM") and edit._text == "")

-- 4) changed marker + counters + right-click reset + reset page
open("CFG_CAT_LOOK")
local fade = rows["CFG_FADE_ANIM"]
local lookNav = nav("CFG_CAT_LOOK")
check("fade starts at its default", HA.db.settings.fadeEnabled == false and fade._dot._shown == false and lookNav._badge._text == "")
fade._scripts.OnClick(fade, "LeftButton")
check("left-click toggles the option", HA.db.settings.fadeEnabled == true)
check("changed dot appears", fade._dot._shown == true)
local hintText
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text:find(L["CFG_HINT"], 1, true) then hintText = o._text end
end
check("footer counts changes", hintText and hintText:find("1 changed", 1, true) ~= nil)
check("the sidebar counts changes per page", lookNav._badge._text == "1" and nav("CFG_CAT_GENERAL")._badge._text == "")
local resetPage
for _, o in ipairs(allObjs) do if o._kind == "fs" and o._text == L["CFG_RESET_PAGE"] then resetPage = o._owner end end
check("reset page button appears", resetPage and resetPage._shown == true)
fade._scripts.OnClick(fade, "RightButton")
check("right-click resets to default", HA.db.settings.fadeEnabled == false and fade._dot._shown == false)
check("badge and reset button go away", lookNav._badge._text == "" and resetPage._shown == false)

-- reset page puts every option of this page back (and only this page)
fade._scripts.OnClick(fade, "LeftButton")
local mo = rows["CFG_MOUSEOVER_REVEAL"]
mo._scripts.OnClick(mo, "LeftButton")
HA.db.settings.chatEnabled = false                       -- a change on another page
HA:RefreshSettingsRows()
check("two changes on this page", lookNav._badge._text == "2" and nav("CFG_CAT_GENERAL")._badge._text == "1")
resetPage._scripts.OnClick(resetPage)
check("reset page restores this page", HA.db.settings.fadeEnabled == false and HA.db.settings.mouseoverReveal == false)
check("other pages keep their changes", HA.db.settings.chatEnabled == false and nav("CFG_CAT_GENERAL")._badge._text == "1")
HA.db.settings.chatEnabled = true
HA:RefreshSettingsRows()

-- a toggle whose default is ON
local msg = rows["CFG_SHOW_LOAD_MSG"]
msg._scripts.OnClick(msg, "LeftButton")
check("default-on option can be switched off", HA.db.settings.showLoadMessage == false and msg._dot._shown == true)
msg._scripts.OnClick(msg, "RightButton")
check("and reset to on", HA.db.settings.showLoadMessage == true and msg._dot._shown == false)

-- reset on an unchanged row does nothing
fade._scripts.OnClick(fade, "RightButton")
check("reset of an unchanged row is a no-op", HA.db.settings.fadeEnabled == false)

-- frame highlighting row (also on the frame list)
local hl = rows["CFG_HIGHLIGHT_ENABLED"]
hl._scripts.OnClick(hl, "LeftButton")
check("highlight switch off", HA.db.settings.highlightEnabled == false and hl._dot._shown == true)
hl._scripts.OnClick(hl, "RightButton")
check("highlight switch reset", HA.db.settings.highlightEnabled == true)

-- slider: dimmed while mouseover reveal is off, right-click puts the default back
check("slider dimmed while its option is off", rows["CFG_MOUSEOVER_ALPHA"]._alpha == 0.4)
HA.db.settings.mouseoverAlpha = 0.4
HA:RefreshSettingsRows()
local sl = rows["CFG_MOUSEOVER_ALPHA"]
check("changed slider is marked", sl._dot._shown == true)
sl._scripts.OnClick(sl, "RightButton")
check("slider reset to default", math.abs(HA.db.settings.mouseoverAlpha - 1.0) < 0.001 and sl._dot._shown == false)

-- per-character toggle (not a normal setting) can be reset too
local pc = rows["CFG_AUTO_PER_CHAR"]
pc._scripts.OnClick(pc, "LeftButton")
check("per-character switch on", HA.db.autoPerCharacter == true and pc._dot._shown == true)
pc._scripts.OnClick(pc, "RightButton")
check("per-character switch reset", HA.db.autoPerCharacter == false)

-- 5) the reset-options button and refreshers still work together with the new page
HA.db.settings.fadeEnabled = true
HA:ResetSettings()
HA:RefreshSettingsRows()
check("reset options clears the markers", fade._dot._shown == false and HA.db.settings.fadeEnabled == false)
local resetButtons = 0
for _, o in ipairs(allObjs) do if o._kind == "fs" and o._text == L["CFG_RESET_SETTINGS"] and o._owner._scripts.OnClick then resetButtons = resetButtons + 1 end end
check("reset options sits in the sidebar and on the overview", resetButtons == 2)

-- 6) auto profile cycle row still works; the hint shows only without profiles
open("CFG_NAV_AUTO")
local worldRow = rows["AUTO_CTX_WORLD"]
worldRow._scripts.OnClick(worldRow, "LeftButton")
check("cycle row assigns a profile", HA:GetAutoProfile("world") == "P")
worldRow._scripts.OnClick(worldRow, "LeftButton")
check("cycle row wraps to none", HA:GetAutoProfile("world") == nil)
check("no hint while profiles exist", not shownText("|cffffcc66" .. L["CFG_AUTO_NO_PROFILES"] .. "|r"))
local savedProfiles = HA.db.profiles
HA.db.profiles = {}
HA:RefreshSettingsRows()
check("hint without profiles", shownText("|cffffcc66" .. L["CFG_AUTO_NO_PROFILES"] .. "|r"))
HA.db.profiles = savedProfiles
HA:RefreshSettingsRows()

print(("DONE6: %d passed, %d failed"):format(passes, failures))

-- 7) safety page: peek, backup, the list of copies
local function btnFor(text, height)
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text == text and o._owner and o._owner._kind == "Button" and o._owner._scripts.OnClick and o._owner._height == (height or 24) then return o._owner end
    end
end
open("CFG_CAT_SAFETY")
check("peek button exists", btnFor(L["CFG_PEEK_BTN"]) ~= nil)
check("save-now button exists", btnFor(L["CFG_BACKUP_BTN"]) ~= nil)

-- one line per copy: find the description texts by the "#n " they start with
local function slot(n)
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text:find("^#" .. n .. " ") and o._owner and o._owner._kind == "Button" then return o._owner, o end
    end
end
HA.db.hiddenFrames = { SafetyA = true, SafetyB = true }
HA.db.backups = {}
HA:RefreshSettingsRows()
check("no copies: the empty line shows", shownText("|cff666670" .. L["CFG_ROLLBACK_NONE"] .. "|r"))
local saveBtn = btnFor(L["CFG_BACKUP_BTN"])
saveBtn._scripts.OnClick(saveBtn)
check("save now creates a copy", #HA.db.backups == 1 and HA.db.backups[1].label == "manual")
local slot1 = slot(1)
check("the list shows the copy", slot1 ~= nil and visible(slot1))
check("the empty line is gone", not shownText("|cff666670" .. L["CFG_ROLLBACK_NONE"] .. "|r"))
local slotRows = 0
for _, o in ipairs(allObjs) do
    if o._kind == "Button" and rawget(o, "_visibleFn") and o._visibleFn ~= false and o._h == 30 then slotRows = slotRows + 1 end
end
check("there is a line for every possible copy", slotRows == (HA.MAX_BACKUPS or 5))
local shownSlots = 0
for _, o in ipairs(allObjs) do
    if o._kind == "Button" and rawget(o, "_visibleFn") and o._visibleFn ~= false and o._h == 30 and visible(o) then shownSlots = shownSlots + 1 end
end
check("only the existing copies are shown", shownSlots == 1)

HA.db.hiddenFrames = { Different = true }
local restoreBtn
for _, c in ipairs(slot1._children) do if c._kind == "Button" then restoreBtn = c end end
check("the line has a Restore button", restoreBtn ~= nil and restoreBtn._label._text == L["CFG_ROLLBACK_BTN"])
restoreBtn._scripts.OnClick(restoreBtn)
check("restore brings the copy back", HA.db.hiddenFrames.SafetyA == true and HA.db.hiddenFrames.Different == nil)
check("restore kept the state it left", (function() for _, b in ipairs(HA.db.backups) do if b.data.hiddenFrames.Different then return true end end end)())
check("both copies are listed now", visible(slot(1)) and slot(2) and visible(slot(2)))

local peekBtn = btnFor(L["CFG_PEEK_BTN"])
peekBtn._scripts.OnClick(peekBtn)
check("peek button starts a peek", HA._peeking == true and next(HA.db.hiddenFrames) == nil)
HA:EndPeek()
check("peek ends and restores", HA._peeking == false and HA.db.hiddenFrames.SafetyA == true)

check("description line", HA:DescribeBackup(1) and HA:DescribeBackup(1):find("^#1 "))

-- 8) overview: tiles follow the state, quick actions work, lock note
open("CFG_CAT_OVERVIEW")
check("hidden tile counts", shownText(tostring(HA:GetHiddenCount())))
check("copies tile counts", (function()
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and visible(o) and o._text:find("^" .. #HA.db.backups .. " |cff707078/ ") then return true end
    end
end)())
check("focus tile reads off", shownText("|cff707078" .. L["CFG_OV_OFF"] .. "|r"))
local ovFocus = btnFor(L["CFG_FOCUS"], 26)
check("quick action: focus mode", ovFocus ~= nil)
local ovSave = btnFor(L["CFG_BACKUP_NOW"], 26)
local before = #HA.db.backups
ovSave._scripts.OnClick(ovSave)
check("quick action: save a copy", #HA.db.backups == math.min(before + 1, HA.MAX_BACKUPS or 5) or #HA.db.backups == before)
check("quick action: picker and peek exist", btnFor(L["CFG_OV_PICKER"], 26) ~= nil and btnFor(L["CFG_PEEK"], 26) ~= nil)
check("options summary at defaults", shownText(L["CFG_OV_DEFAULTS"]))
HA.db.settings.fadeEnabled = true
HA:RefreshSettingsRows()
check("options summary counts changes", shownText("|cffffcc00" .. L["CFG_OV_CHANGED"]:format(1) .. "|r"))
HA.db.settings.fadeEnabled = false
check("no lock note while unlocked", not shownText("|cffff9955" .. L["CFG_OV_LOCKED"] .. "|r"))
HA.db.settings.locked = true
HA:RefreshSettingsRows()
check("lock note while locked", shownText("|cffff9955" .. L["CFG_OV_LOCKED"] .. "|r"))
local unlock = btnFor(L["CFG_OV_UNLOCK"], 22)
unlock._scripts.OnClick(unlock)
check("unlock button unlocks", HA.db.settings.locked == false and not shownText("|cffff9955" .. L["CFG_OV_LOCKED"] .. "|r"))
local tileSafety
for _, o in ipairs(allObjs) do if o._kind == "fs" and o._text == L["CFG_OV_COPIES"] and o._owner._kind == "Button" then tileSafety = o._owner end end
tileSafety._scripts.OnClick(tileSafety)
check("the copies tile opens the Safety page", HA.db.ui.settingsCat == "safety" and vis("CFG_ROLLBACK"))
print(("DONE6b: %d passed, %d failed"):format(passes, failures))

-- 9) favorites
HA.db.hiddenFrames = {}
HA.db.favorites = {}
check("no favorites at first", #HA:GetFavorites() == 0)
HA:SetFavorite("PlayerFrame", true)
HA:SetFavorite("TargetFrame", true)
check("favorites stored", HA:IsFavorite("PlayerFrame") and HA:IsFavorite("TargetFrame"))
check("favorites sorted by label", HA:GetFavorites()[1] == "PlayerFrame")
HA:SetFavorite("PlayerFrame", false)
check("favorite removed", not HA:IsFavorite("PlayerFrame") and #HA:GetFavorites() == 1)

-- the frame list has a Favorites view in its sidebar (test_window_ui.lua covers it in depth)
local okFL, errFL = pcall(function() HA:SelectTab(1) HA:RefreshFrameList() HA:DoRefreshFrameList() end)
check("frame list with favorites builds: " .. tostring(errFL), okFL)
local favEntry = false
for _, o in ipairs(allObjs) do
    if o._kind == "fs" and o._text == L["UI_FAVORITES"] and rawget(o, "_owner") and type(rawget(o._owner, "id")) == "string" then favEntry = true end
end
check("favorites entry in the frame list sidebar", favEntry)

-- slash command
env.PlayerFrame = nil
local function sl(msg) for i = #chat, 1, -1 do chat[i] = nil end env.SlashCmdList["HIDEANYTHING"](msg) return table.concat(chat, "\n") end
local out = sl("fav")
check("fav lists", out:find("TargetFrame") or out:find("Target"))
env.PlayerFrame = allObjs[1]
out = sl("fav player frame")
check("fav toggles on by label", HA:IsFavorite("PlayerFrame"))
out = sl("fav player frame")
check("fav toggles off again", not HA:IsFavorite("PlayerFrame"))
out = sl("fav zzzqqq")
check("fav unknown reports", out:find("zzzqqq"))

-- sanitising on load
HA.db.favorites = { Good = true, Bad = "yes", [5] = true }
HA:InitDB()
check("bad favorites dropped", HA.db.favorites.Good == true and HA.db.favorites.Bad == nil and HA.db.favorites[5] == nil)
print(("DONE6c: %d passed, %d failed"):format(passes, failures))

-- 10) custom frames in the real frame list
env.TomTomCrazyArrow = allObjs[1]
HA:MigrateCustomFrames()
check("add a custom frame", HA:AddCustomFrame("TomTomCrazyArrow") == true)
local okCF, errCF = pcall(function() HA:SelectTab(1) HA:DoRefreshFrameList() end)
check("frame list builds with a custom frame: " .. tostring(errCF), okCF)
local sawSection, sawRow, sawAdd = false, false, false
for _, o in ipairs(allObjs) do
    if o._kind == "fs" then
        if o._text:find("Custom Frames", 1, true) then sawSection = true end
        if o._text:find("TomTomCrazyArrow", 1, true) then sawRow = true end
        if o._text == (HA.L["UI_BTN_ADD"] or "Add") then sawAdd = true end
    end
end
check("section header drawn", sawSection)
check("row drawn", sawRow)
check("Add button exists", sawAdd)
-- hide through the list row path and it stays listed
HA:HideFrame("TomTomCrazyArrow")
check("hidden custom frame is still a row (not a legacy hidden-only row)", HA.db.customFrames.TomTomCrazyArrow == true)
okCF, errCF = pcall(function() HA:DoRefreshFrameList() end)
check("refresh with it hidden: " .. tostring(errCF), okCF)

-- 11) minimap quick menu: peek and rollback entries
local function hasText(text)
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text == text then return true end
    end
    return false
end
HA.db.backups = {}
HA:ToggleQuickMenu(nil)
check("quick menu has the Peek entry", hasText(HA.L["QUICKMENU_PEEK"]))
check("quick menu hides Roll Back while there is no safety copy", not hasText(HA.L["QUICKMENU_ROLLBACK"]))
HA.db.hiddenFrames = { SomethingToKeep = true }
HA:CreateBackup("manual")
HA:ToggleQuickMenu(nil)      -- the menu is open from the call above: this closes it
HA:ToggleQuickMenu(nil)      -- and this opens it again, rebuilt
check("quick menu shows Roll Back once a copy exists", hasText(HA.L["QUICKMENU_ROLLBACK"]))

-- 12) what's new
local saved = { version = HA.version, seen = HA.db.seenVersion, sessions = HA.db.sessions }
local chat3 = {}
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat3[#chat3 + 1] = m end }
local function whatsNew(version, seen, sessions)
    HA.version, HA.db.seenVersion, HA.db.sessions = version, seen, sessions
    for i = #chat3, 1, -1 do chat3[i] = nil end
    local shown = HA:ShowWhatsNew()
    return shown, table.concat(chat3, "\n")
end
local shown, text = whatsNew("1.10.0", nil, 1)
check("first install: no notice, version remembered", shown == false and text == "" and HA.db.seenVersion == "1.10.0")
shown, text = whatsNew("1.10.0", nil, 9)
check("update from before the feature existed: notice", shown == true and text:find("What's new in Hide Anything 1.10.0", 1, true) and text:find("Automatic profiles", 1, true))
check("notice lists all five lines", select(2, text:gsub("\n", "\n")) == 5)
shown = whatsNew("1.10.0", "1.10.0", 10)
check("same version: not again", shown == false)
shown = whatsNew("1.10.1", "1.10.0", 11)
check("patch update inside the same line: no repeat", shown == false and HA.db.seenVersion == "1.10.1")
shown = whatsNew("1.10.0", "1.9.2", 12)
check("update from 1.9.2: notice", shown == true)
shown = whatsNew("1.11.0", "1.10.1", 13)
check("update to 1.11: its own notice", shown == true and HA.db.seenVersion == "1.11.0")
shown = whatsNew("1.99.0", "1.11.0", 14)
check("a line without a notice stays quiet", shown == false and HA.db.seenVersion == "1.99.0")
shown = whatsNew("1.10.0", 5, 14)
check("a corrupt remembered value counts as unknown, not a crash", shown == true or shown == false)
HA.version, HA.db.seenVersion, HA.db.sessions = saved.version, saved.seen, saved.sessions

-- 13) context menu: conditions sub-menu, pooled items
env.PlayerFrame = allObjs[1]
HA.db.hiddenFrames = {}
HA.db.condHides = {}
HA:SelectTab(1)
HA:DoRefreshFrameList()
local menu
for _, o in ipairs(allObjs) do if o._name == "HideAnythingContextMenu" then menu = o end end
check("context menu frame exists", menu ~= nil)

local function playerRow()
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text:find("Player Frame", 1, true) and o._owner and o._owner._scripts.OnMouseDown then return o._owner end
    end
end
local function menuTexts()
    local list = {}
    for _, item in ipairs(menu._items) do list[#list + 1] = item._label._text end
    return list, table.concat(list, "\n")
end
local function clickItem(fragment)
    for _, item in ipairs(menu._items) do
        if item._label._text:find(fragment, 1, true) then item._scripts.OnClick(item) return true end
    end
    return false
end
local function buttonsCreated()
    local n = 0
    for _, o in ipairs(allObjs) do if o._kind == "Button" and o._parent == menu then n = n + 1 end end
    return n
end

local row = playerRow()
check("the Player Frame row has a right-click handler", row ~= nil)
row._scripts.OnMouseDown(row, "RightButton")
local items, joined = menuTexts()
check("main menu offers a Conditions entry", joined:find("Conditions...", 1, true))
check("main menu no longer lists every condition", not joined:find("Hide when mounted", 1, true) and not joined:find("Hide without a target", 1, true))
check("main menu is short again", #items <= 12)
local mainCount = buttonsCreated()

check("open the Conditions sub-menu", clickItem("Conditions..."))
items, joined = menuTexts()
check("sub-menu has a Back entry first", items[1]:find("Back", 1, true) ~= nil)
check("sub-menu lists the old conditions", joined:find("Hide when mounted", 1, true) ~= nil and joined:find("Hide while stealthed", 1, true) ~= nil)
check("sub-menu lists the new conditions", joined:find("Hide without a target", 1, true) and joined:find("Hide with a hostile target", 1, true) and joined:find("Hide while I have a pet", 1, true) and joined:find("Hide indoors", 1, true))

check("toggle a condition", clickItem("Hide without a target"))
check("the condition is stored", HA.db.condHides.PlayerFrame and HA.db.condHides.PlayerFrame.notarget == true)
items, joined = menuTexts()
check("the sub-menu stays open after a toggle", items[1]:find("Back", 1, true) ~= nil and joined:find("Hide without a target", 1, true))
check("the active condition is marked", (function() for _, item in ipairs(menu._items) do if item._label._text:find("Hide without a target", 1, true) and item._label._text:find("ffcc00", 1, true) then return true end end end)())

check("go back to the main menu", clickItem("Back"))
items, joined = menuTexts()
check("main menu counts the active conditions", joined:find("Conditions...", 1, true) and joined:find("(1)", 1, true))

-- opening and closing again does not create new menu buttons
local before = buttonsCreated()
for i = 1, 5 do
    row._scripts.OnMouseDown(row, "RightButton")
    clickItem("Conditions...")
    clickItem("Back")
end
check("menu items are pooled, not re-created", buttonsCreated() == before and before >= mainCount)

-- OOC frames get no conditions entry
HA.db.oocHideFrames.PlayerFrame = true
row._scripts.OnMouseDown(row, "RightButton")
items, joined = menuTexts()
check("out-of-combat frames show no Conditions entry", not joined:find("Conditions...", 1, true))
HA.db.oocHideFrames.PlayerFrame = nil
-- 14) focus mode controls
check("settings page has a Focus mode row with its button", hasText(HA.L["CFG_FOCUS"]) and hasText(HA.L["CFG_FOCUS_BTN_ON"]))
HA.db.focusBackup = { hiddenFrames = {} }
HA:RefreshSettingsRows()
check("the button reads Turn off while focus mode is on", hasText(HA.L["CFG_FOCUS_BTN_OFF"]))
HA:ToggleQuickMenu(nil)
HA:ToggleQuickMenu(nil)
check("minimap menu offers to turn focus mode off", hasText(HA.L["QUICKMENU_FOCUS_OFF"]))
HA.db.focusBackup = nil
HA:RefreshSettingsRows()
HA:ToggleQuickMenu(nil)
HA:ToggleQuickMenu(nil)
check("minimap menu offers focus mode when it is off", hasText(HA.L["QUICKMENU_FOCUS"]))
print(("DONE6d: %d passed, %d failed"):format(passes, failures))

-- 15) keyboard shortcuts: every modifier counts, exact match, clashes are shown
HA:SelectTab(3)                             -- section 13 left the frame list open
env.UIParent._shown = true                  -- earlier sections used it as a stand-in game frame and hid it
check("normalize: two modifiers", HA:NormalizeKeybind("CTRL-SHIFT-Z") == "CTRL-SHIFT-Z")
check("normalize: game order, upper case", HA:NormalizeKeybind("shift-ctrl-z") == "CTRL-SHIFT-Z")
check("normalize: all three", HA:NormalizeKeybind("SHIFT-ALT-CTRL-F1") == "ALT-CTRL-SHIFT-F1")
check("normalize: the minus key", HA:NormalizeKeybind("CTRL--") == "CTRL--")
check("normalize: a bare key", HA:NormalizeKeybind("F7") == "F7")
check("normalize: a modifier alone is no shortcut", HA:NormalizeKeybind("CTRL") == "" and HA:NormalizeKeybind("ALT-SHIFT") == "")
check("normalize: empty / junk", HA:NormalizeKeybind("") == "" and HA:NormalizeKeybind(nil) == "" and HA:NormalizeKeybind(5) == "")
check("shown text without the game's wording", HA:KeybindText("CTRL-SHIFT-Z") == "CTRL+SHIFT+Z" and HA:KeybindText("") == "")
check("shown text of the minus key", HA:KeybindText("CTRL--") == "CTRL+-")
env.GetBindingText = function(k) return (k:gsub("CTRL", "Strg")) end
check("shown text uses the game's wording", HA:KeybindText("CTRL-Z") == "Strg-Z")
env.GetBindingText = nil

local shortcuts
for _, o in ipairs(allObjs) do if o._name == "HideAnythingShortcuts" then shortcuts = o end end
check("shortcut frame exists", shortcuts ~= nil and shortcuts._scripts.OnKeyDown ~= nil)
local mods = { ctrl = false, shift = false, alt = false }
env.IsControlKeyDown = function() return mods.ctrl end
env.IsShiftKeyDown = function() return mods.shift end
env.IsAltKeyDown = function() return mods.alt end
local fired = 0
local realUndo = HA.Undo
HA.Undo = function() fired = fired + 1 end
local function press(key, c, s, a)
    mods.ctrl, mods.shift, mods.alt = c or false, s or false, a or false
    shortcuts._scripts.OnKeyDown(shortcuts, key)
    mods.ctrl, mods.shift, mods.alt = false, false, false
end
HA.db.settings.keybindUndo = "CTRL-Z"
press("Z", true)
check("Ctrl+Z fires undo", fired == 1)
press("Z", true, true)
check("Ctrl+Shift+Z does not fire the Ctrl+Z shortcut", fired == 1)
press("Z")
check("Z alone does not fire it", fired == 1)
HA.db.settings.keybindUndo = "CTRL-SHIFT-Z"
press("Z", true, true)
check("a shortcut with two modifiers fires (it never did before)", fired == 2)
press("Z", true)
check("and only with both held", fired == 2)
HA.db.settings.keybindUndo = "ALT-CTRL-SHIFT-F1"
press("F1", true, true, true)
check("three modifiers", fired == 3)
HA.db.settings.keybindUndo = ""
press("Z", true)
check("an empty shortcut never fires", fired == 3)
HA.Undo = realUndo
HA.db.settings.keybindUndo = "CTRL-Z"

-- clashes
HA.db.settings.keybindRedo = "CTRL-Z"
local kind, other = HA:GetKeybindConflict("keybindRedo")
check("same key as another shortcut", kind == "self" and other == L["CFG_KEY_UNDO"])
kind, other = HA:GetKeybindConflict("keybindUndo")
check("the clash is shown on both", kind == "self" and other == L["CFG_KEY_REDO"])
HA.db.settings.keybindRedo = "ctrl-z"
check("written differently, still the same key", HA:GetKeybindConflict("keybindRedo") == "self")
HA.db.settings.keybindRedo = "CTRL-Z"
HA:RefreshSettingsRows()
open("CFG_CAT_KEYS")
local redoRow = rows["CFG_KEY_REDO"]
local plainH = rows["CFG_KEY_PICKER"]._h
check("the clash shows a warning under the row", redoRow._warn._shown == true
    and redoRow._warn._text:find(L["CFG_KEY_CONFLICT_SELF"]:format(L["CFG_KEY_UNDO"]), 1, true) ~= nil)
check("the row grows for the warning", redoRow._h > plainH)
check("a row without a clash has no warning", rows["CFG_KEY_PICKER"]._warn._shown == false)
HA.db.settings.keybindRedo = "CTRL-Y"
HA:RefreshSettingsRows()
check("warning goes away with the clash", redoRow._warn._shown == false and redoRow._h == plainH)

env.GetBindingAction = function(k) if k == "CTRL-M" then return "TOGGLEWORLDMAP" end return "" end
env.BINDING_NAME_TOGGLEWORLDMAP = "Open World Map"
HA.db.settings.keybindPicker = "CTRL-M"
kind, other = HA:GetKeybindConflict("keybindPicker")
check("a WoW key binding is found by its name", kind == "game" and other == "Open World Map")
env.BINDING_NAME_TOGGLEWORLDMAP = nil
kind, other = HA:GetKeybindConflict("keybindPicker")
check("an unnamed binding shows its action", kind == "game" and other == "TOGGLEWORLDMAP")
HA:RefreshSettingsRows()
check("the game clash is shown on the row", rows["CFG_KEY_PICKER"]._warn._shown == true)
HA.db.settings.keybindPicker = "CTRL-P"
HA:RefreshSettingsRows()
check("no clash: no warning", rows["CFG_KEY_PICKER"]._warn._shown == false and HA:GetKeybindConflict("keybindPicker") == nil)
env.GetBindingAction = function() error("broken") end
check("a failing binding lookup is no clash", HA:GetKeybindConflict("keybindPicker") == nil)
env.GetBindingAction = nil
check("no clash without the binding API", HA:GetKeybindConflict("keybindPicker") == nil)

-- capturing writes the key the way the game writes bindings
local undoRow = rows["CFG_KEY_UNDO"]
local kbBtn, capture
for _, ch in ipairs(undoRow._children) do if ch._kind == "Button" then kbBtn = ch end end
for _, ch in ipairs(kbBtn._children) do if ch._scripts.OnKeyDown then capture = ch end end
check("capture frame found", capture ~= nil)
undoRow._scripts.OnClick(undoRow, "LeftButton")
mods.ctrl, mods.alt = true, true
capture._scripts.OnKeyDown(capture, "u")
mods.ctrl, mods.alt = false, false
check("captured as ALT-CTRL-U", HA.db.settings.keybindUndo == "ALT-CTRL-U")
check("the button shows it", (function()
    for _, ch in ipairs(allObjs) do if ch._kind == "fs" and ch._owner == kbBtn and ch._text:find("ALT+CTRL+U", 1, true) then return true end end
end)())
undoRow._scripts.OnClick(undoRow, "LeftButton")
capture._scripts.OnKeyDown(capture, "ESCAPE")
check("Esc cancels and keeps the key", HA.db.settings.keybindUndo == "ALT-CTRL-U")
undoRow._scripts.OnClick(undoRow, "RightButton")
check("right-click clears", HA.db.settings.keybindUndo == "")
HA.db.settings.keybindUndo = "CTRL-Z"
HA:RefreshSettingsRows()

-- 16) fade duration
check("fade duration default", HA:GetFadeDuration() == 0.3)
HA.db.settings.fadeDuration = 0.8
check("fade duration follows the option", HA:GetFadeDuration() == 0.8)
HA.db.settings.fadeDuration = 99
check("fade duration is capped", HA:GetFadeDuration() == 1.5)
HA.db.settings.fadeDuration = "x"
check("a broken value falls back", HA:GetFadeDuration() == 0.3)
HA.db.settings.fadeDuration = 0.3
open("CFG_CAT_LOOK")
rows.CFG_FADE_TIME = rowFor(L["CFG_FADE_TIME"])
local ft = rows.CFG_FADE_TIME
check("fade duration row on the Look page", ft ~= nil and vis("CFG_FADE_TIME"))
check("indented under the fade switch", ft._indent == 16)
check("dimmed while the fade is off", ft._alpha == 0.4)
check("shows the value in seconds", shownText(L["CFG_SECONDS"]:format(0.3)))
ft._slider._scripts.OnValueChanged(ft._slider, 7)
check("the slider sets the duration", math.abs(HA.db.settings.fadeDuration - 0.7) < 0.001 and ft._dot._shown == true)
check("a fade uses it", (function()
    local f = NewObj("Frame", nil, "FadeMe")
    HA:FadeInAndShow(f, "FadeMe")
    local d = HA._activeFades.FadeMe and HA._activeFades.FadeMe.duration
    HA:CancelFade("FadeMe")
    return d and math.abs(d - 0.7) < 0.001
end)())
ft._scripts.OnClick(ft, "RightButton")
check("right-click resets the duration", HA.db.settings.fadeDuration == 0.3 and ft._dot._shown == false)

-- 17) window size and reset
local panelObj
for _, o in ipairs(allObjs) do if o._name == "HideAnythingOptionsFrame" then panelObj = o end end
rows.CFG_WINDOW_SCALE = rowFor(L["CFG_WINDOW_SCALE"])
local ws = rows.CFG_WINDOW_SCALE
check("window size row on the Look page", ws ~= nil and vis("CFG_WINDOW_SCALE") and ws._alpha == 1)
check("window reset row on the Look page", rowFor(L["CFG_WINDOW_RESET"]) ~= nil and visible(rowFor(L["CFG_WINDOW_RESET"])))
panelObj._scale = nil
ws._slider._scripts.OnValueChanged(ws._slider, 110)
check("dragging stores the size", math.abs(HA.db.settings.windowScale - 1.1) < 0.001)
check("but does not rescale under the cursor yet", rawget(panelObj, "_scale") == nil)
ws._slider._scripts.OnMouseUp(ws._slider)
check("letting go applies it", panelObj._scale and math.abs(panelObj._scale - 1.1) < 0.001)
check("the changed marker shows", ws._dot._shown == true)
ws._scripts.OnClick(ws, "RightButton")
check("right-click: back to 100% and applied", HA.db.settings.windowScale == 1 and panelObj._scale == 1)
HA.db.settings.windowScale = 5
check("a too big saved value is capped", HA:GetWindowScale() == 1.25)
HA.db.settings.windowScale = "big"
check("a broken saved value counts as 100%", HA:GetWindowScale() == 1)
HA.db.settings.windowScale = 0.8
HA:ApplyWindowScale()
local resetWin = btnFor(L["CFG_WINDOW_RESET_BTN"])
check("window reset button exists", resetWin ~= nil)
resetWin._scripts.OnClick(resetWin)
check("window reset: normal size again", HA.db.settings.windowScale == 1 and panelObj._scale == 1)
HA.db.settings.windowScale = 0.9
HA:ResetSettings()
check("reset options also resets the window size", HA.db.settings.windowScale == 1 and panelObj._scale == 1)
if panelObj._shown then HA:ToggleOptionsPanel() end   -- close
HA.db.settings.windowScale = 0.75
HA:ToggleOptionsPanel()                     -- open: the saved size is applied
check("opening the window applies the saved size", math.abs(panelObj._scale - 0.75) < 0.001)
HA.db.settings.windowScale = 1
HA:ApplyWindowScale()

-- a new size keeps the window's top-left corner where it is on screen
rawset(panelObj, "GetScale", function(o) return rawget(o, "_scale") or 1 end)
rawset(panelObj, "GetLeft", function() return 200 end)
rawset(panelObj, "GetTop", function() return 900 end)
local lastPoint
rawset(panelObj, "SetPoint", function(_, ...) lastPoint = { ... } end)
panelObj._scale = 1
HA.db.settings.windowScale = 1.25
HA:ApplyWindowScale()
check("a bigger window keeps its top-left corner", lastPoint and lastPoint[1] == "TOPLEFT"
    and math.abs(lastPoint[4] - 160) < 0.01 and math.abs(lastPoint[5] - 720) < 0.01)
lastPoint = nil
HA:ApplyWindowScale()
check("the same size again does not move it", lastPoint == nil)
for _, k in ipairs({ "GetScale", "GetLeft", "GetTop", "SetPoint" }) do rawset(panelObj, k, nil) end
HA.db.settings.windowScale = 1
HA:ApplyWindowScale()

-- 18) the page follows the window width
local scroll3
for _, o in ipairs(allObjs) do if o._name == "HideAnythingTabScroll3" then scroll3 = o end end
check("the settings page listens to the window size", scroll3._scripts.OnSizeChanged ~= nil)
open("CFG_CAT_GENERAL")
scroll3._scripts.OnSizeChanged(scroll3, 808)
local mm = rows["CFG_MINIMAP_BTN"]
check("rows get wider with the window", mm._width == 800 - 20)
check("indented rows keep their indent", rows["CFG_MOUSEOVER_ALPHA"]._width == 800 - 20 - 16)
check("labels follow", mm._lbl._width == 800 - 20 - 12 - (44 + 24))
scroll3._scripts.OnSizeChanged(scroll3, 446)
check("and narrower again", mm._width == 438 - 20)
check("a page shown after a resize is still laid out", vis("CFG_MINIMAP_BTN") and not vis("CFG_FADE_ANIM"))
open("CFG_CAT_OVERVIEW")
check("overview tiles follow too", (function()
    for _, o in ipairs(allObjs) do
        if o._kind == "fs" and o._text == L["CFG_OV_HIDDEN"] and o._owner._kind == "Button" then
            return o._owner._width == (438 - 20 - 8) / 2
        end
    end
end)())
scroll3._scripts.OnSizeChanged(scroll3, 30)
check("a nonsense size is ignored", mm._width == 438 - 20)
print(("DONE6e: %d passed, %d failed"):format(passes, failures))
