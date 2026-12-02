--[[
    HideAnything - UI.lua
    Config UI with frame catalog toggles, search/filter,
    alpha/opacity popup, frame highlighting (per-row button),
    profile management, and settings.
    3 tabs: Frames, Profiles, About

    PERFORMANCE: Uses frame pooling - rows are recycled, never destroyed.
]]

local AddonName, HA = ...

---------------------------------------------------------------------------
-- Layout constants
---------------------------------------------------------------------------
local PANEL_WIDTH   = 640   -- room for the settings sidebar
local PANEL_HEIGHT  = 600
local TAB_HEIGHT    = 30
local INSET         = 12
local ROW_HEIGHT    = 30
local TOGGLE_W      = 44
local TOGGLE_H      = 22
local NAV_W         = 138   -- settings tab: sidebar width
local ACCENT_R, ACCENT_G, ACCENT_B = 0, 0.78, 0.38  -- #00c761
local ACCENT_DIM_R, ACCENT_DIM_G, ACCENT_DIM_B = 0, 0.55, 0.27

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local tabContents = {}
local activeTab = nil
local searchFilter = ""  -- current search text
local showHiddenOnly = false  -- filter to show only hidden items
local collapsedSections = {} -- collapsed section state (by label)

-- Debounce timer for RefreshFrameList
local refreshPending = false
local REFRESH_THROTTLE = 0.05

-- Defined further down (WIDGET: Button); declared here so the row pool can use it
local CreateStyledButton, FitButtonText

---------------------------------------------------------------------------
-- Reusable backdrop tables (avoid garbage)
---------------------------------------------------------------------------
local BD_PANEL = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile     = false, edgeSize = 14,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
}
local BD_ROW_ALT = { bgFile = "Interface\\Buttons\\WHITE8X8" }
local BD_TOGGLE = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 8,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
}
local BD_ALPHA_BTN = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 8,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
}
local BD_POPUP = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile     = false, edgeSize = 14,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
}
local BD_SEARCH = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 10,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
}
local BD_SECTION = { bgFile = "Interface\\Buttons\\WHITE8X8" }
local BD_CARD = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 10,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
}

---------------------------------------------------------------------------
-- Gradient helper (Retail 10.0+ and Classic compatible)
---------------------------------------------------------------------------
local function ApplyGradient(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if tex.SetGradient then
        local ok = pcall(function()
            tex:SetGradient(orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
        end)
        if ok then return end
    end
    if tex.SetGradientAlpha then
        pcall(tex.SetGradientAlpha, tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    end
end

-- Helper: create a horizontal gradient bar texture
local function CreateGradientBar(parent, layer, height, anchor, r, g, b, alphaFrom, alphaTo, orientation)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    tex:SetHeight(height or 2)
    if anchor == "TOP" then
        tex:SetPoint("TOPLEFT", parent, "TOPLEFT", 3, -3)
        tex:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -3, -3)
    elseif anchor == "BOTTOM" then
        tex:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 3, 3)
        tex:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -3, 3)
    end
    tex:SetColorTexture(1, 1, 1, 1)
    ApplyGradient(tex, orientation or "VERTICAL", r, g, b, alphaFrom or 0.15, r, g, b, alphaTo or 0)
    return tex
end

---------------------------------------------------------------------------
-- Text truncation helper
---------------------------------------------------------------------------
local MAX_LABEL_CHARS = 32

local function TruncateText(text, maxLen)
    maxLen = maxLen or MAX_LABEL_CHARS
    if not text then return "" end
    -- Strip color codes for length check
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if #plain <= maxLen then return text end
    -- Improvement #18: handle edge case where name < 3 chars
    local cutLen = math.max(1, maxLen - 2)
    local truncated = strsub(plain, 1, cutLen) .. ".."
    return truncated
end

---------------------------------------------------------------------------
-- Search highlighting helper
---------------------------------------------------------------------------
local function HighlightSearch(text, filter)
    if not filter or filter == "" then return text end
    local lower = strlower(text)
    local start, stop = strfind(lower, filter, 1, true)
    if not start then return text end
    local before = strsub(text, 1, start - 1)
    local match  = strsub(text, start, stop)
    local after  = strsub(text, stop + 1)
    return before .. "|cffFFFF00" .. match .. "|r" .. after
end

---------------------------------------------------------------------------
-- Right-click context menu
---------------------------------------------------------------------------
local contextMenu = CreateFrame("Frame", "HideAnythingContextMenu", UIParent, "BackdropTemplate")
contextMenu:SetSize(180, 10)
contextMenu:SetFrameStrata("FULLSCREEN_DIALOG")
contextMenu:SetFrameLevel(300)
contextMenu:SetBackdrop(BD_POPUP)
contextMenu:SetBackdropColor(0.08, 0.08, 0.10, 0.97)
contextMenu:SetBackdropBorderColor(0.30, 0.30, 0.33, 1)
contextMenu:EnableMouse(true)
contextMenu:Hide()
contextMenu._items = {}

-- Menu items are pooled: the menu is rebuilt on every open (and on every step
-- of the conditions sub-menu), so creating frames each time would leak them.
contextMenu._pool = {}

local function ClearContextMenu()
    for i = #contextMenu._items, 1, -1 do
        local item = contextMenu._items[i]
        item:Hide()
        item:SetScript("OnClick", nil)
        contextMenu._pool[#contextMenu._pool + 1] = item
        contextMenu._items[i] = nil
    end
    contextMenu:Hide()
end

local function AddContextItem(text, onClick)
    local idx = #contextMenu._items + 1
    local item = table.remove(contextMenu._pool)
    if not item then
        item = CreateFrame("Button", nil, contextMenu)
        item:SetSize(170, 22)

        local lbl = item:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("LEFT", 6, 0)
        lbl:SetTextColor(0.85, 0.85, 0.88)
        item._label = lbl

        local hover = item:CreateTexture(nil, "BACKGROUND")
        hover:SetAllPoints()
        hover:SetTexture("Interface\\Buttons\\WHITE8X8")
        hover:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0)
        item._hover = hover

        item:SetScript("OnEnter", function(self) self._hover:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.15) end)
        item:SetScript("OnLeave", function(self) self._hover:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0) end)
    end

    item:ClearAllPoints()
    item:SetPoint("TOPLEFT", contextMenu, "TOPLEFT", 5, -5 - (idx - 1) * 22)
    item._label:SetText(text)
    item._hover:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0)
    item:SetScript("OnClick", function()
        ClearContextMenu()
        if onClick then onClick() end
    end)
    item:Show()

    contextMenu._items[idx] = item
    contextMenu:SetHeight(10 + idx * 22)
end

local ShowConditionsMenu      -- the conditions sub-menu, defined below ShowContextMenu

local function PlaceContextMenu(anchor)
    contextMenu:ClearAllPoints()
    if anchor then
        contextMenu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, 0)
    else
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        contextMenu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    end
    contextMenu:Show()
end

local function ShowContextMenu(frameName, anchor)
    ClearContextMenu()

    local L = HA.L
    local isHidden = HA.db.hiddenFrames[frameName]
    local isCombat = HA.db.combatHideFrames[frameName]
    local isOOC = HA.db.oocHideFrames and HA.db.oocHideFrames[frameName]

    if isHidden then
        AddContextItem("|cff00ff00" .. (L["UI_BTN_SHOW"] or "Show") .. "|r", function()
            HA:ShowFrame(frameName)
        end)
    else
        AddContextItem("|cffff4444" .. (L["UI_BTN_HIDE"] or "Hide") .. "|r", function()
            HA:HideFrame(frameName)
        end)
    end

    local isFav = HA:IsFavorite(frameName)
    AddContextItem((isFav and "|cffffd100*|r " or "|cff555560*|r ") .. (L["UI_FAVORITE"] or "Favorite"), function()
        HA:SetFavorite(frameName, not isFav)
        HA:RefreshFrameList()
    end)

    -- Reveal this frame when the mouse is over it (when it is hidden). The
    -- general option does this for every hidden frame; this does it for one.
    local isMouseover = HA.db.mouseoverFrames and HA.db.mouseoverFrames[frameName]
    AddContextItem((isMouseover and "|cff44ccff@|r " or "|cff555560@|r ") .. (L["UI_MOUSEOVER_FRAME"] or "Reveal on mouseover"), function()
        HA:SetMouseoverFrame(frameName, not isMouseover)
        HA:RefreshFrameList()
    end)

    AddContextItem((isCombat and "|cff00ff00@|r " or "|cff555560@|r ") .. (L["CFG_COMBAT_HIDE"] or "Combat Auto-Hide"), function()
        if InCombatLockdown() then HA:FeedbackCombatError(); return end
        if isCombat then
            HA.db.combatHideFrames[frameName] = nil
            HA:UnregisterCombatStateDriver(frameName)
        else
            if HA.db.oocHideFrames and HA.db.oocHideFrames[frameName] then
                HA.db.oocHideFrames[frameName] = nil
                HA:UnregisterOOCStateDriver(frameName)
            end
            HA.db.combatHideFrames[frameName] = true
            HA:RegisterCombatStateDriver(frameName)
        end
        HA:RefreshFrameList()
    end)

    AddContextItem((isOOC and "|cff44ccff@|r " or "|cff555560@|r ") .. (L["CFG_OOC_HIDE"] or "Out-of-Combat Auto-Hide"), function()
        if InCombatLockdown() then HA:FeedbackCombatError(); return end
        if isOOC then
            HA.db.oocHideFrames[frameName] = nil
            HA:UnregisterOOCStateDriver(frameName)
        else
            if not HA.db.oocHideFrames then HA.db.oocHideFrames = {} end
            if HA.db.combatHideFrames[frameName] then
                HA.db.combatHideFrames[frameName] = nil
                HA:UnregisterCombatStateDriver(frameName)
            end
            HA.db.oocHideFrames[frameName] = true
            HA:RegisterOOCStateDriver(frameName)
            if not InCombatLockdown() then HA:ApplyOOCHides() end
        end
        HA:RefreshFrameList()
    end)

    -- Conditional hides (mounted, in a group, target, pet ...) live in their own
    -- sub-menu - there are too many for one list. Edition-gated. OOC excludes
    -- them (single driver, "[combat] show; hide" wins outright).
    if not isOOC then
        local activeCount = 0
        for _, def in ipairs(HA.COND_HIDE_KEYS) do
            local editions = HA.COND_HIDE_EDITIONS[def.key]
            if (not editions or editions[HA.edition]) and HA:GetCondHide(frameName, def.key) then
                activeCount = activeCount + 1
            end
        end
        AddContextItem((activeCount > 0 and "|cffffcc00@|r " or "|cff555560@|r ")
            .. (L["UI_CONDITIONS"] or "Conditions") .. "..."
            .. (activeCount > 0 and (" |cffffcc00(" .. activeCount .. ")|r") or ""), function()
            ShowConditionsMenu(frameName, anchor)
        end)
    end

    AddContextItem((L["ALPHA_TITLE"] or "Opacity") .. "...", function()
        HA:ShowAlphaPopup(frameName, anchor)
    end)

    if HA.db.customFrames and HA.db.customFrames[frameName] then
        AddContextItem("|cffff8888" .. (L["UI_REMOVE_CUSTOM"] or "Remove from list") .. "|r", function()
            HA:RemoveCustomFrame(frameName)
        end)
    end

    AddContextItem("|cffff8888" .. (L["UI_RESET_ALPHA"] or "Reset Alpha") .. "|r", function()
        HA:SetFrameAlpha(frameName, 1.0)
        HA:RefreshFrameList()
    end)

    PlaceContextMenu(anchor)
end

-- Sub-menu: every hide condition, toggled one by one (it stays open)
ShowConditionsMenu = function(frameName, anchor)
    ClearContextMenu()
    local L = HA.L

    AddContextItem("|cff888890< " .. (L["UI_BACK"] or "Back") .. "|r", function()
        ShowContextMenu(frameName, anchor)
    end)

    for _, def in ipairs(HA.COND_HIDE_KEYS) do
        local editions = HA.COND_HIDE_EDITIONS[def.key]
        if not editions or editions[HA.edition] then
            local active = HA:GetCondHide(frameName, def.key)
            AddContextItem((active and "|cffffcc00@|r " or "|cff555560@|r ") .. (L[def.label] or def.key), function()
                HA:SetCondHide(frameName, def.key, not active)
                ShowConditionsMenu(frameName, anchor)
                HA:RefreshFrameList()
            end)
        end
    end

    PlaceContextMenu(anchor)
end

-- Hide context menu when clicking elsewhere
contextMenu:SetScript("OnLeave", function(self)
    C_Timer.After(0.3, function()
        if not self:IsMouseOver() then
            ClearContextMenu()
        end
    end)
end)

---------------------------------------------------------------------------
-- Frame pool for catalog rows
--
-- A row has two lines: the readable name (a star marks favorites) and,
-- under it, the technical name with edition / type tags. An orange bar on
-- the left marks hidden entries. Controls sit on the right:
--   [O] [C] [eye] [opacity] [switch]   frames
--   [switch]                           CVars, groups, textures
--   [Show]                             hidden frames that are not in the list
---------------------------------------------------------------------------
local FRAME_ROW_H = 36
local frameRowPool = {}
local frameRowPoolSize = 0
local activeRows = {}

local function AcquireRow(parent)
    local row
    if frameRowPoolSize > 0 then
        row = frameRowPool[frameRowPoolSize]
        frameRowPool[frameRowPoolSize] = nil
        frameRowPoolSize = frameRowPoolSize - 1
        row:SetParent(parent)
        row:ClearAllPoints()
        row:Show()
    else
        row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        row:SetSize(parent:GetWidth(), FRAME_ROW_H)

        -- Pre-create all child widgets once
        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -5)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        row._label = lbl

        local tech = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tech:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -2)
        tech:SetJustifyH("LEFT")
        tech:SetWordWrap(false)
        row._techName = tech

        -- hidden marker on the left, line to the row above
        local state = row:CreateTexture(nil, "ARTWORK")
        state:SetWidth(3)
        state:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -5)
        state:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 5)
        state:SetColorTexture(1, 0.55, 0.1, 0.9)
        state:Hide()
        row._stateBar = state

        local sep = row:CreateTexture(nil, "ARTWORK")
        sep:SetHeight(1)
        sep:SetPoint("TOPLEFT", row, "TOPLEFT", 8, 0)
        sep:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, 0)
        sep:SetColorTexture(0.19, 0.19, 0.22, 0.6)
        row._sep = sep

        -- Out-of-combat auto-hide button (inverse of combat hide)
        local oocBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
        oocBtn:SetSize(22, 20)
        oocBtn:SetPoint("RIGHT", row, "RIGHT", -152, 0)
        oocBtn:SetBackdrop(BD_ALPHA_BTN)
        local oocText = oocBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        oocText:SetPoint("CENTER")
        oocBtn._text = oocText
        row._oocBtn = oocBtn

        -- Combat auto-hide button
        local combatBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
        combatBtn:SetSize(22, 20)
        combatBtn:SetPoint("RIGHT", row, "RIGHT", -126, 0)
        combatBtn:SetBackdrop(BD_ALPHA_BTN)
        local combatText = combatBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        combatText:SetPoint("CENTER")
        combatBtn._text = combatText
        row._combatBtn = combatBtn

        -- Eye button for highlight
        local eyeBtn = CreateFrame("Button", nil, row)
        eyeBtn:SetSize(22, 22)
        eyeBtn:SetPoint("RIGHT", row, "RIGHT", -100, 0)
        local eyeText = eyeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        eyeText:SetPoint("CENTER")
        eyeBtn._text = eyeText
        row._eyeBtn = eyeBtn

        -- Alpha button
        local alphaBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
        alphaBtn:SetSize(40, 20)
        alphaBtn:SetPoint("RIGHT", row, "RIGHT", -56, 0)
        alphaBtn:SetBackdrop(BD_ALPHA_BTN)
        local alphaText = alphaBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        alphaText:SetPoint("CENTER")
        alphaBtn._text = alphaText
        row._alphaBtn = alphaBtn

        -- Toggle button (switch)
        local toggleBg = CreateFrame("Button", nil, row, "BackdropTemplate")
        toggleBg:SetSize(TOGGLE_W, TOGGLE_H)
        toggleBg:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        toggleBg:SetBackdrop(BD_TOGGLE)
        local knob = toggleBg:CreateTexture(nil, "OVERLAY")
        knob:SetSize(TOGGLE_H - 6, TOGGLE_H - 6)
        knob:SetTexture("Interface\\Buttons\\WHITE8X8")
        toggleBg._knob = knob
        row._toggleBg = toggleBg

        -- Show button (hidden frames that are not in the list)
        local showBtn = CreateStyledButton(row, 84, 22, "", nil)
        showBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row._showBtn = showBtn

        -- Hover highlight
        local hoverTex = row:CreateTexture(nil, "BACKGROUND")
        hoverTex:SetAllPoints()
        hoverTex:SetTexture("Interface\\Buttons\\WHITE8X8")
        hoverTex:SetVertexColor(ACCENT_R, ACCENT_G, ACCENT_B, 0)
        row._hoverTex = hoverTex

        row:EnableMouse(true)
    end
    table.insert(activeRows, row)
    return row
end

local function ReleaseAllRows()
    for i = #activeRows, 1, -1 do
        local row = activeRows[i]
        row:Hide()
        row:SetScript("OnEnter", nil)
        row:SetScript("OnLeave", nil)
        row:SetScript("OnMouseDown", nil)
        row._label:SetText("")
        row._label:SetTextColor(0.92, 0.92, 0.95)
        row._techName:SetText("")
        row._stateBar:Hide()
        row._sep:Show()
        row._combatBtn:SetScript("OnClick", nil)
        row._combatBtn:SetScript("OnEnter", nil)
        row._combatBtn:SetScript("OnLeave", nil)
        row._combatBtn:Hide()
        row._oocBtn:SetScript("OnClick", nil)
        row._oocBtn:SetScript("OnEnter", nil)
        row._oocBtn:SetScript("OnLeave", nil)
        row._oocBtn:Hide()
        row._eyeBtn:SetScript("OnClick", nil)
        row._eyeBtn:SetScript("OnEnter", nil)
        row._eyeBtn:SetScript("OnLeave", nil)
        row._eyeBtn:Hide()
        row._alphaBtn:SetScript("OnClick", nil)
        row._alphaBtn:SetScript("OnEnter", nil)
        row._alphaBtn:SetScript("OnLeave", nil)
        row._alphaBtn:Hide()
        row._toggleBg:SetScript("OnClick", nil)
        row._toggleBg:Hide()
        row._showBtn:SetScript("OnClick", nil)
        row._showBtn:Hide()
        row._hoverTex:SetVertexColor(ACCENT_R, ACCENT_G, ACCENT_B, 0)
        row:SetBackdrop(nil)
        frameRowPoolSize = frameRowPoolSize + 1
        frameRowPool[frameRowPoolSize] = row
        activeRows[i] = nil
    end
end

---------------------------------------------------------------------------
-- Card pool for the frame list (one card per category / block). Rows and
-- other pooled widgets are parented to their card, so they always draw
-- above it.
---------------------------------------------------------------------------
local cardPool = {}
local activeCards = {}

local function AcquireCard(parent)
    local card = table.remove(cardPool)
    if card then
        card:SetParent(parent)
        card:ClearAllPoints()
        card:Show()
    else
        card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        card:SetBackdrop(BD_CARD)
        card:SetBackdropColor(0.085, 0.09, 0.105, 0.85)
        card:SetBackdropBorderColor(0.19, 0.20, 0.23, 0.7)

        local icon = card:CreateTexture(nil, "OVERLAY")
        icon:SetSize(14, 14)
        icon:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -7)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        card._icon = icon

        local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        card._title = title

        local right = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        right:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -9)
        card._right = right

        -- the title strip; a click folds the card (when the card allows it)
        local head = CreateFrame("Button", nil, card)
        head:SetHeight(26)
        head:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
        head:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
        card._head = head
    end
    table.insert(activeCards, card)
    return card
end

local function ReleaseAllCards()
    for i = #activeCards, 1, -1 do
        local card = activeCards[i]
        card:Hide()
        card._head:SetScript("OnClick", nil)
        card._head:SetScript("OnEnter", nil)
        card._head:SetScript("OnLeave", nil)
        card._head:Hide()
        card._title:SetText("")
        card._right:SetText("")
        cardPool[#cardPool + 1] = card
        activeCards[i] = nil
    end
end

---------------------------------------------------------------------------
-- Simple frame pool for section headers / misc
---------------------------------------------------------------------------
local miscPool = {}
local miscPoolSize = 0
local activeMisc = {}

local function AcquireMiscFrame(parent)
    local f
    if miscPoolSize > 0 then
        f = miscPool[miscPoolSize]
        miscPool[miscPoolSize] = nil
        miscPoolSize = miscPoolSize - 1
        f:SetParent(parent)
        f:ClearAllPoints()
        f:Show()
    else
        f = CreateFrame("Frame", nil, parent)
    end
    table.insert(activeMisc, f)
    return f
end

local function ReleaseAllMisc()
    for i = #activeMisc, 1, -1 do
        local f = activeMisc[i]
        f:Hide()
        -- a pooled frame can come back as a different kind of row; its old
        -- click handlers must not follow it there
        f:SetScript("OnMouseDown", nil)
        f:SetScript("OnEnter", nil)
        f:SetScript("OnLeave", nil)
        miscPoolSize = miscPoolSize + 1
        miscPool[miscPoolSize] = f
        activeMisc[i] = nil
    end
end

---------------------------------------------------------------------------
-- Font string pool for section headers
---------------------------------------------------------------------------
local fontPool = {}
local fontPoolSize = 0
local activeFonts = {}

local function AcquireFont(parent, template)
    local fs
    if fontPoolSize > 0 then
        fs = fontPool[fontPoolSize]
        fontPool[fontPoolSize] = nil
        fontPoolSize = fontPoolSize - 1
        fs:SetParent(parent)
        fs:ClearAllPoints()
        fs:Show()
    else
        fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    end
    table.insert(activeFonts, fs)
    return fs
end

local function ReleaseAllFonts()
    for i = #activeFonts, 1, -1 do
        local fs = activeFonts[i]
        fs:Hide()
        fs:SetText("")
        fontPoolSize = fontPoolSize + 1
        fontPool[fontPoolSize] = fs
        activeFonts[i] = nil
    end
end

---------------------------------------------------------------------------
-- Texture pool for lines
---------------------------------------------------------------------------
local texPool = {}
local texPoolSize = 0
local activeTextures = {}

local function AcquireTexture(parent)
    local tex
    if texPoolSize > 0 then
        tex = texPool[texPoolSize]
        texPool[texPoolSize] = nil
        texPoolSize = texPoolSize - 1
        tex:SetParent(parent)
        tex:ClearAllPoints()
        tex:Show()
    else
        tex = parent:CreateTexture(nil, "ARTWORK")
    end
    table.insert(activeTextures, tex)
    return tex
end

local function ReleaseAllTextures()
    for i = #activeTextures, 1, -1 do
        local tex = activeTextures[i]
        tex:Hide()
        -- Normalise pooled state so a texture reused as a line is never
        -- left cropped/tinted from a previous use as a section icon
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetVertexColor(1, 1, 1, 1)
        texPoolSize = texPoolSize + 1
        texPool[texPoolSize] = tex
        activeTextures[i] = nil
    end
end

---------------------------------------------------------------------------
-- Main panel
---------------------------------------------------------------------------
local panel = CreateFrame("Frame", "HideAnythingOptionsFrame", UIParent, "BackdropTemplate")
panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
panel:SetPoint("CENTER")
panel:SetMovable(true)
panel:EnableMouse(true)
panel:SetClampedToScreen(true)
panel:SetFrameStrata("DIALOG")
panel:SetFrameLevel(100)
panel:Hide()

panel:SetBackdrop(BD_PANEL)
panel:SetBackdropColor(0.055, 0.06, 0.075, 0.98)         -- deeper bg for better row contrast
panel:SetBackdropBorderColor(0.22, 0.30, 0.25, 1)        -- faint accent-green tint

-- Top accent stripe
local accentStripe = panel:CreateTexture(nil, "OVERLAY")
accentStripe:SetHeight(3)
accentStripe:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
accentStripe:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -4)
accentStripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)

-- Inner top glow (accent color fading down)
local topGlow = panel:CreateTexture(nil, "BORDER")
topGlow:SetHeight(35)
topGlow:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
topGlow:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -4)
topGlow:SetColorTexture(1, 1, 1, 1)
ApplyGradient(topGlow, "VERTICAL", ACCENT_R, ACCENT_G, ACCENT_B, 0.07, 0, 0, 0, 0)

-- Inner bottom glow
local botGlow = panel:CreateTexture(nil, "BORDER")
botGlow:SetHeight(18)
botGlow:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 4)
botGlow:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 4)
botGlow:SetColorTexture(1, 1, 1, 1)
ApplyGradient(botGlow, "VERTICAL", 0, 0, 0, 0, ACCENT_R, ACCENT_G, ACCENT_B, 0.05)

-- Side accent lines
local leftAccent = panel:CreateTexture(nil, "BORDER")
leftAccent:SetWidth(1)
leftAccent:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -40)
leftAccent:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 28)
leftAccent:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.1)

local rightAccent = panel:CreateTexture(nil, "BORDER")
rightAccent:SetWidth(1)
rightAccent:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -40)
rightAccent:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 28)
rightAccent:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.1)

-- Draggable title bar
local titleBar = CreateFrame("Frame", nil, panel)
titleBar:SetHeight(40)
titleBar:SetPoint("TOPLEFT", 0, 0)
titleBar:SetPoint("TOPRIGHT", 0, 0)
titleBar:EnableMouse(true)
titleBar:RegisterForDrag("LeftButton")
titleBar:SetScript("OnDragStart", function() panel:StartMoving() end)
titleBar:SetScript("OnDragStop",  function() panel:StopMovingOrSizing() end)

-- Title area background gradient
local titleBg = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
titleBg:SetHeight(40)
titleBg:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
titleBg:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -4)
titleBg:SetColorTexture(1, 1, 1, 1)
ApplyGradient(titleBg, "HORIZONTAL", ACCENT_R * 0.3, ACCENT_G * 0.3, ACCENT_B * 0.3, 0.12, 0, 0, 0, 0)

-- Title icon (the addon eye) - INV_Misc_Eye_02 ships with every client
local titleIcon = panel:CreateTexture(nil, "OVERLAY")
titleIcon:SetSize(18, 18)
titleIcon:SetPoint("TOPLEFT", 14, -12)
titleIcon:SetTexture("Interface\\Icons\\INV_Misc_Eye_02")
titleIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

-- Title with colored addon name
local titleText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
titleText:SetPoint("TOPLEFT", 38, -14)

-- Version badge with accent background
local verBadge = CreateFrame("Frame", nil, panel, "BackdropTemplate")
verBadge:SetSize(52, 16)
verBadge:SetPoint("LEFT", titleText, "RIGHT", 8, 0)
verBadge:SetBackdrop(BD_TOGGLE)
verBadge:SetBackdropColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.15)
verBadge:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.3)

local versionText = verBadge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
versionText:SetPoint("CENTER")
versionText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)

-- Close button
local closeBtn = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
closeBtn:SetPoint("TOPRIGHT", -2, -2)
closeBtn:SetScript("OnClick", function()
    panel:Hide()
    HA:UnhighlightFrame()
end)

panel:SetScript("OnHide", function()
    HA:UnhighlightFrame()
end)

-- Resize grip (bottom-right corner)
panel:SetResizable(true)

-- SetResizeBounds is 10.0+; older clients use SetMinResize/SetMaxResize.
-- This runs at file scope, so an unguarded call to a missing method would
-- abort the rest of UI.lua and leave the addon without an options panel.
-- Never narrower than the layout: the sidebar tabs' pages are built for
-- PANEL_WIDTH, so a narrower window would cut off the switches on the right.
if panel.SetResizeBounds then
    panel:SetResizeBounds(PANEL_WIDTH, 400, 1000, 900)
elseif panel.SetMinResize then
    panel:SetMinResize(PANEL_WIDTH, 400)
    if panel.SetMaxResize then panel:SetMaxResize(1000, 900) end
end

local resizeGrip = CreateFrame("Button", nil, panel)
resizeGrip:SetSize(16, 16)
resizeGrip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 4)
resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
resizeGrip:SetScript("OnMouseDown", function()
    panel:StartSizing("BOTTOMRIGHT")
end)
resizeGrip:SetScript("OnMouseUp", function()
    panel:StopMovingOrSizing()
    -- Refresh layout after resize
    if panel.initialized then
        HA:RefreshFrameList()
    end
end)

-- Size of the whole window ("Window size" on the Look page). Kept in a
-- range where the window still fits a 768 px high screen.
local WINDOW_SCALE_MIN, WINDOW_SCALE_MAX = 0.7, 1.25
function HA:GetWindowScale()
    local s = self:GetSetting("windowScale")
    if type(s) ~= "number" or s ~= s then return 1 end
    if s < WINDOW_SCALE_MIN then return WINDOW_SCALE_MIN end
    if s > WINDOW_SCALE_MAX then return WINDOW_SCALE_MAX end
    return s
end

function HA:ApplyWindowScale()
    local new = self:GetWindowScale()
    local old = panel:GetScale()
    if type(old) ~= "number" or old <= 0 then old = 1 end
    local left, top = panel:GetLeft(), panel:GetTop()
    panel:SetScale(new)
    -- The anchor offsets count in the window's own scale, so a new scale
    -- would move the window (bigger: right and down). Keep its top-left
    -- corner where it was on screen.
    if math.abs(new - old) > 0.001 and type(left) == "number" and type(top) == "number" then
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / new, top * old / new)
    end
end

-- Back to the middle of the screen at the normal size and scale (for a
-- window dragged half off screen or sized too big)
function HA:ResetWindow()
    self:SetSetting("windowScale", 1)
    panel:SetScale(1)
    panel:StopMovingOrSizing()
    panel:ClearAllPoints()
    panel:SetPoint("CENTER")
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    if panel.initialized then self:RefreshFrameList() end
end

---------------------------------------------------------------------------
-- Status bar (bottom)
---------------------------------------------------------------------------
local statusBar = CreateFrame("Frame", nil, panel, "BackdropTemplate")
statusBar:SetHeight(24)
statusBar:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 4)
statusBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 4)
statusBar:SetBackdrop(BD_SECTION)
statusBar:SetBackdropColor(0.06, 0.06, 0.08, 0.8)

-- Status bar top accent line
local statusLine = statusBar:CreateTexture(nil, "OVERLAY")
statusLine:SetHeight(1)
statusLine:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
statusLine:SetPoint("TOPRIGHT", statusBar, "TOPRIGHT", 0, 0)
statusLine:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.25)

-- Status bar gradient glow above
local statusGlow = statusBar:CreateTexture(nil, "ARTWORK")
statusGlow:SetHeight(6)
statusGlow:SetPoint("BOTTOMLEFT", statusBar, "TOPLEFT", 0, 0)
statusGlow:SetPoint("BOTTOMRIGHT", statusBar, "TOPRIGHT", 0, 0)
statusGlow:SetColorTexture(1, 1, 1, 1)
ApplyGradient(statusGlow, "VERTICAL", ACCENT_R, ACCENT_G, ACCENT_B, 0, ACCENT_R, ACCENT_G, ACCENT_B, 0.06)

-- Status bar accent dot
local statusDot = statusBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
statusDot:SetPoint("LEFT", statusBar, "LEFT", 8, 0)
statusDot:SetText("|cff00c761>|r")

local statusText = statusBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
statusText:SetPoint("LEFT", statusDot, "RIGHT", 4, 0)
statusText:SetPoint("RIGHT", statusBar, "RIGHT", -24, 0)   -- clear of the resize grip; long lines are cut
statusText:SetJustifyH("LEFT")
statusText:SetWordWrap(false)
statusText:SetTextColor(0.5, 0.5, 0.55)

local function UpdateStatusBar()
    local L = HA.L
    if not HA.db then return end
    local parts = { L["STATUS_HIDDEN_COUNT"]:format(HA:GetHiddenCount()) }
    local prof = HA.db.activeProfile
    if prof then
        parts[#parts + 1] = (L["CFG_OV_PROFILE"] or "Profile") .. ": |cffffffff" .. prof .. "|r"
    end
    if HA.FocusActive and HA:FocusActive() then
        parts[#parts + 1] = "|cff00c761" .. (L["CFG_OV_FOCUS"] or "Focus mode") .. "|r"
    end
    if HA:GetSetting("locked") then
        parts[#parts + 1] = "|cffff6644" .. (L["CFG_LOCK_MODE"] or "Lock Mode") .. "|r"
    end
    statusText:SetText(table.concat(parts, "    |cff44444c/|r    "))
end

---------------------------------------------------------------------------
-- Tab system (underline style)
---------------------------------------------------------------------------
local tabs = {}

local function CreateTab(index, text, iconPath)
    local tab = CreateFrame("Button", "HideAnythingTab" .. index, panel)
    tab:SetSize(PANEL_WIDTH / 3 - 10, TAB_HEIGHT)

    local label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER", iconPath and 9 or 0, 0)
    label:SetText(text)
    tab.label = label

    if iconPath then
        local icon = tab:CreateTexture(nil, "OVERLAY")
        icon:SetSize(14, 14)
        icon:SetPoint("RIGHT", label, "LEFT", -5, 0)
        icon:SetTexture(iconPath)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tab._icon = icon
    end

    -- Underline indicator
    local underline = tab:CreateTexture(nil, "OVERLAY")
    underline:SetHeight(2)
    underline:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 8, 0)
    underline:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -8, 0)
    underline:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    underline:Hide()
    tab._underline = underline

    -- Glow behind underline (soft diffused light)
    local underGlow = tab:CreateTexture(nil, "ARTWORK")
    underGlow:SetHeight(10)
    underGlow:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 4, -2)
    underGlow:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, -2)
    underGlow:SetColorTexture(1, 1, 1, 1)
    ApplyGradient(underGlow, "VERTICAL", 0, 0, 0, 0, ACCENT_R, ACCENT_G, ACCENT_B, 0.18)
    underGlow:Hide()
    tab._underGlow = underGlow

    -- Active tab background pill (accent-tinted, docked look)
    local activeBg = tab:CreateTexture(nil, "BACKGROUND")
    activeBg:SetPoint("TOPLEFT", tab, "TOPLEFT", 4, -3)
    activeBg:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, 0)
    activeBg:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.10)
    activeBg:Hide()
    tab._activeBg = activeBg

    -- Hover highlight background
    local hoverBg = tab:CreateTexture(nil, "BACKGROUND")
    hoverBg:SetAllPoints(tab)
    hoverBg:SetColorTexture(1, 1, 1, 0.04)
    hoverBg:Hide()
    tab._hoverBg = hoverBg

    -- Hover effect
    tab:SetScript("OnEnter", function(self)
        if activeTab ~= index then
            self.label:SetTextColor(0.85, 0.85, 0.85)
            self._hoverBg:Show()
        end
    end)
    tab:SetScript("OnLeave", function(self)
        if activeTab ~= index then
            self.label:SetTextColor(0.5, 0.5, 0.55)
        end
        self._hoverBg:Hide()
    end)

    tab:SetScript("OnClick", function() HA:SelectTab(index) end)
    tabs[index] = tab
    return tab
end

local function CreateTabContent(index)
    local c = CreateFrame("ScrollFrame", "HideAnythingTabScroll" .. index, panel, "UIPanelScrollFrameTemplate")
    c:SetPoint("TOPLEFT", INSET, -80)
    c:SetPoint("BOTTOMRIGHT", -INSET - 22, INSET + 28)
    c:Hide()

    local child = CreateFrame("Frame", "HideAnythingTabChild" .. index, c)
    child:SetWidth(PANEL_WIDTH - INSET * 2 - 30)
    child:SetHeight(1)
    c:SetScrollChild(child)

    tabContents[index] = { scroll = c, child = child }
    return child
end

-- Tab separator line
local tabSeparator = panel:CreateTexture(nil, "ARTWORK")
tabSeparator:SetHeight(1)
tabSeparator:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -74)
tabSeparator:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -74)
tabSeparator:SetColorTexture(0.2, 0.2, 0.22, 0.8)

-- Tab separator glow (subtle gradient below the separator)
local tabSepGlow = panel:CreateTexture(nil, "BORDER")
tabSepGlow:SetHeight(8)
tabSepGlow:SetPoint("TOPLEFT", tabSeparator, "BOTTOMLEFT", 0, 0)
tabSepGlow:SetPoint("TOPRIGHT", tabSeparator, "BOTTOMRIGHT", 0, 0)
tabSepGlow:SetColorTexture(1, 1, 1, 1)
ApplyGradient(tabSepGlow, "VERTICAL", ACCENT_R, ACCENT_G, ACCENT_B, 0.05, 0, 0, 0, 0)

function HA:SelectTab(index)
    for i, tab in pairs(tabs) do
        if i == index then
            tab.label:SetTextColor(1, 1, 1)
            if tab._icon then tab._icon:SetDesaturated(false); tab._icon:SetAlpha(1) end
            tab._underline:Show()
            if tab._underGlow then tab._underGlow:Show() end
            if tab._activeBg then tab._activeBg:Show() end
            tabContents[i].scroll:Show()
            if tabContents[i].nav then tabContents[i].nav:Show() end
        else
            tab.label:SetTextColor(0.5, 0.5, 0.55)
            if tab._icon then tab._icon:SetDesaturated(true); tab._icon:SetAlpha(0.7) end
            tab._underline:Hide()
            if tab._underGlow then tab._underGlow:Hide() end
            if tab._activeBg then tab._activeBg:Hide() end
            tabContents[i].scroll:Hide()
            if tabContents[i].nav then tabContents[i].nav:Hide() end
        end
    end
    activeTab = index
    if index == 1 then self:RefreshFrameList() end
    if index == 2 then self:RefreshProfileList() end
    if index == 3 and self.RefreshSettingsRows then self:RefreshSettingsRows() end
    if index == 4 and tabContents[4].refresh then tabContents[4].refresh() end
    UpdateStatusBar()
end

---------------------------------------------------------------------------
-- WIDGET: Button (styled)
---------------------------------------------------------------------------
-- WoW never clips a button's text: a label wider than its button runs over
-- the edges. Long translations (FR, ES, RU, IT) step the font down a little
-- until the text fits; 8 is the floor, so it always stays readable.
function FitButtonText(btn)
    local label = btn and btn._label
    if not label then return end
    local maxW = btn:GetWidth()
    if type(maxW) ~= "number" or maxW <= 12 then return end
    maxW = maxW - 10
    local font, size, flags = label:GetFont()
    if type(font) ~= "string" or type(size) ~= "number" then return end
    local w = label:GetStringWidth()
    while type(w) == "number" and w > maxW and size > 8 do
        size = size - 0.5
        label:SetFont(font, size, flags)
        w = label:GetStringWidth()
    end
end

function CreateStyledButton(parent, width, height, text, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height or 26)
    btn:SetBackdrop(BD_TOGGLE)
    btn:SetBackdropColor(0.13, 0.13, 0.16, 1)
    btn:SetBackdropBorderColor(0.28, 0.28, 0.32, 1)

    -- Left accent stripe
    local stripe = btn:CreateTexture(nil, "ARTWORK")
    stripe:SetWidth(2)
    stripe:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    stripe:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 2)
    stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.35)
    btn._stripe = stripe

    -- Top highlight shimmer
    local shimmer = btn:CreateTexture(nil, "ARTWORK")
    shimmer:SetHeight(1)
    shimmer:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -2)
    shimmer:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -3, -2)
    shimmer:SetColorTexture(1, 1, 1, 0.04)
    btn._shimmer = shimmer

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER", 2, 0)
    label:SetText(text)
    label:SetTextColor(0.88, 0.88, 0.92)
    btn._label = label

    btn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(ACCENT_DIM_R, ACCENT_DIM_G, ACCENT_DIM_B, 0.5)
        self:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.7)
        self._stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
        self._shimmer:SetColorTexture(1, 1, 1, 0.08)
        self._label:SetTextColor(1, 1, 1)
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.13, 0.13, 0.16, 1)
        self:SetBackdropBorderColor(0.28, 0.28, 0.32, 1)
        self._stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.35)
        self._shimmer:SetColorTexture(1, 1, 1, 0.04)
        self._label:SetTextColor(0.88, 0.88, 0.92)
    end)
    btn:SetScript("OnMouseDown", function(self)
        self:SetBackdropColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.3)
        self._stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    end)
    btn:SetScript("OnMouseUp", function(self)
        self:SetBackdropColor(ACCENT_DIM_R, ACCENT_DIM_G, ACCENT_DIM_B, 0.5)
        self._stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
    end)
    btn:SetScript("OnClick", onClick)
    FitButtonText(btn)
    return btn
end

---------------------------------------------------------------------------
-- Shared building blocks of the window: every tab uses the same page
-- header, cards, sidebar entries and tiles, so the tabs look like one app.
---------------------------------------------------------------------------

-- Red look for buttons that throw something away (delete, reset)
local function StyleDanger(btn)
    btn:SetBackdropBorderColor(0.45, 0.2, 0.2, 1)
    btn._label:SetTextColor(1, 0.6, 0.6)
    btn._stripe:SetColorTexture(0.6, 0.15, 0.15, 0.5)
    btn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.35, 0.08, 0.08, 0.8)
        self:SetBackdropBorderColor(0.6, 0.15, 0.15, 1)
        self._stripe:SetColorTexture(0.8, 0.15, 0.15, 0.9)
        self._shimmer:SetColorTexture(1, 0.3, 0.3, 0.08)
        self._label:SetTextColor(1, 0.7, 0.7)
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.13, 0.13, 0.16, 1)
        self:SetBackdropBorderColor(0.45, 0.2, 0.2, 1)
        self._stripe:SetColorTexture(0.6, 0.15, 0.15, 0.5)
        self._shimmer:SetColorTexture(1, 1, 1, 0.04)
        self._label:SetTextColor(1, 0.6, 0.6)
    end)
    return btn
end

-- Page header: icon, title, one line (or more) on what the page shows.
-- rightReserve keeps the title clear of controls placed at the top right.
-- header:_Set(icon, title, desc) fills it and returns its height.
local function CreatePageHeader(parent, width, rightReserve)
    local header = CreateFrame("Frame", nil, parent)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    header:SetHeight(50)

    local iconBg = header:CreateTexture(nil, "BACKGROUND")
    iconBg:SetSize(36, 36)
    iconBg:SetPoint("TOPLEFT", header, "TOPLEFT", 2, -2)
    iconBg:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.30)

    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("CENTER", iconBg, "CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", iconBg, "TOPRIGHT", 10, -1)
    title:SetWidth(width - 48 - (rightReserve or 0))
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetTextColor(1, 1, 1)

    local sub = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(width - 56)
    sub:SetJustifyH("LEFT")
    sub:SetJustifyV("TOP")
    sub:SetTextColor(0.56, 0.56, 0.62)

    local line = header:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    line:SetColorTexture(1, 1, 1, 1)
    ApplyGradient(line, "HORIZONTAL", ACCENT_R, ACCENT_G, ACCENT_B, 0.7, ACCENT_R, ACCENT_G, ACCENT_B, 0)

    header._icon, header._title, header._sub = icon, title, sub
    header._Set = function(self, iconPath, titleText, descText)
        self._icon:SetTexture(iconPath)
        self._title:SetText(titleText or "")
        self._sub:SetText(descText or "")
        local sh = self._sub:GetStringHeight()
        if not sh or sh < 10 then sh = 12 end
        local h = math.max(46, 2 + 18 + 4 + sh + 10)
        self:SetHeight(h)
        return h
    end
    return header
end

-- A card that is built once (profiles, about). Its title sits in accent
-- colour at the top left; content starts 26 px down.
local function CreateStaticCard(parent, titleText)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetBackdrop(BD_CARD)
    card:SetBackdropColor(0.085, 0.09, 0.105, 0.85)
    card:SetBackdropBorderColor(0.19, 0.20, 0.23, 0.7)
    card:SetHeight(40)
    local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -9)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    t:SetText("|cff00c761" .. (titleText or "") .. "|r")
    card._title = t
    return card
end

-- Sidebar entry: icon, name, a small count on the right
local function CreateNavItem(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(24)

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    bg:SetColorTexture(1, 1, 1, 0)

    local bar = b:CreateTexture(nil, "OVERLAY")
    bar:SetWidth(3)
    bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -3)
    bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 3)
    bar:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    bar:Hide()

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", b, "LEFT", 9, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local badge = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge:SetPoint("RIGHT", b, "RIGHT", -6, 0)

    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    label:SetPoint("RIGHT", b, "RIGHT", -26, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)

    b._bg, b._bar, b._icon, b._label, b._badge, b._active = bg, bar, icon, label, badge, false
    b._SetActive = function(self, on)
        self._active = on and true or false
        if on then
            self._bar:Show()
            self._bg:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.14)
            self._label:SetTextColor(1, 1, 1)
            self._icon:SetDesaturated(false)
            self._icon:SetAlpha(1)
        else
            self._bar:Hide()
            self._bg:SetColorTexture(1, 1, 1, 0)
            self._label:SetTextColor(0.68, 0.68, 0.73)
            self._icon:SetDesaturated(true)
            self._icon:SetAlpha(0.8)
        end
    end
    b:SetScript("OnEnter", function(self)
        if not self._active then
            self._bg:SetColorTexture(1, 1, 1, 0.05)
            self._label:SetTextColor(1, 1, 1)
        end
    end)
    b:SetScript("OnLeave", function(self) self:_SetActive(self._active) end)
    b:_SetActive(false)
    return b
end

-- Tile: a big value, a small caption, a click that goes somewhere
local function CreateTile(parent, w, h, captionText, tipText, onClick)
    local tile = CreateFrame("Button", nil, parent, "BackdropTemplate")
    tile:SetSize(w, h)
    tile:SetBackdrop(BD_TOGGLE)
    tile:SetBackdropColor(0.11, 0.115, 0.135, 1)
    tile:SetBackdropBorderColor(0.25, 0.26, 0.30, 0.9)

    local stripe = tile:CreateTexture(nil, "ARTWORK")
    stripe:SetWidth(3)
    stripe:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
    stripe:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 3, 3)
    stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)

    local value = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    value:SetPoint("TOPLEFT", tile, "TOPLEFT", 14, -9)
    value:SetPoint("RIGHT", tile, "RIGHT", -10, 0)
    value:SetJustifyH("LEFT")
    value:SetWordWrap(false)

    local caption = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    caption:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 14, 8)
    caption:SetPoint("RIGHT", tile, "RIGHT", -22, 0)
    caption:SetJustifyH("LEFT")
    caption:SetWordWrap(false)
    caption:SetTextColor(0.55, 0.55, 0.6)
    caption:SetText(captionText)

    local arrow = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    arrow:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -10, 8)
    arrow:SetText(">")
    arrow:SetTextColor(0.4, 0.4, 0.45)

    tile:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
        arrow:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(captionText, ACCENT_R, ACCENT_G, ACCENT_B)
        if tipText then GameTooltip:AddLine(tipText, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    tile:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(0.25, 0.26, 0.30, 0.9)
        arrow:SetTextColor(0.4, 0.4, 0.45)
        GameTooltip:Hide()
    end)
    tile:SetScript("OnClick", onClick)
    tile._value = value
    return tile
end

-- Sidebar shell shared by the Frames and Settings tabs' look: a panel
-- left of the page that stays put while the page scrolls.
local function CreateSidebar()
    local nav = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    nav:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, -80)
    nav:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", INSET, INSET + 30)
    nav:SetWidth(NAV_W)
    nav:SetBackdrop(BD_CARD)
    nav:SetBackdropColor(0.065, 0.07, 0.085, 0.92)
    nav:SetBackdropBorderColor(0.20, 0.20, 0.23, 0.6)
    nav:Hide()
    return nav
end

-- Put a tab's scrolling page right of its sidebar
local function MakeRoomForSidebar(index)
    local tc = tabContents[index]
    tc.scroll:ClearAllPoints()
    tc.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET + NAV_W + 10, -80)
    tc.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -INSET - 22, INSET + 28)
    tc.child:SetWidth(PANEL_WIDTH - INSET * 2 - NAV_W - 40)
end

---------------------------------------------------------------------------
-- WIDGET: Opacity slider popup (reusable singleton)
---------------------------------------------------------------------------
local alphaPopup = CreateFrame("Frame", "HideAnythingAlphaPopup", UIParent, "BackdropTemplate")
alphaPopup:SetSize(230, 105)
alphaPopup:SetFrameStrata("FULLSCREEN_DIALOG")
alphaPopup:SetFrameLevel(200)
alphaPopup:SetBackdrop(BD_POPUP)
alphaPopup:SetBackdropColor(0.08, 0.08, 0.10, 0.97)
alphaPopup:SetBackdropBorderColor(0.25, 0.25, 0.28, 1)
alphaPopup:SetMovable(true)
alphaPopup:EnableMouse(true)
alphaPopup:SetClampedToScreen(true)
alphaPopup:Hide()

-- Accent stripe on popup
local popupStripe = alphaPopup:CreateTexture(nil, "OVERLAY")
popupStripe:SetHeight(2)
popupStripe:SetPoint("TOPLEFT", alphaPopup, "TOPLEFT", 4, -4)
popupStripe:SetPoint("TOPRIGHT", alphaPopup, "TOPRIGHT", -4, -4)
popupStripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.7)

local alphaTitle = alphaPopup:CreateFontString(nil, "OVERLAY", "GameFontNormal")
alphaTitle:SetPoint("TOP", 0, -12)

local alphaLabel = alphaPopup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
alphaLabel:SetPoint("TOP", 0, -32)

local alphaSlider = CreateFrame("Slider", "HideAnythingAlphaSlider", alphaPopup, "OptionsSliderTemplate")
alphaSlider:SetSize(190, 16)
alphaSlider:SetPoint("TOP", 0, -54)
alphaSlider:SetMinMaxValues(0, 100)
alphaSlider:SetValueStep(5)
alphaSlider:SetObeyStepOnDrag(true)
alphaSlider.Low:SetText("0%")
alphaSlider.High:SetText("100%")

local alphaCloseBtn = CreateFrame("Button", nil, alphaPopup, "UIPanelCloseButton")
alphaCloseBtn:SetPoint("TOPRIGHT", -1, -1)
alphaCloseBtn:SetSize(24, 24)
alphaCloseBtn:SetScript("OnClick", function() alphaPopup:Hide() end)

alphaPopup.currentFrame = nil

alphaSlider:SetScript("OnValueChanged", function(self, value)
    local L = HA.L
    value = math.floor(value + 0.5)
    alphaLabel:SetText(L["ALPHA_LABEL"]:format(value))
    if alphaPopup.currentFrame then
        HA:SetFrameAlpha(alphaPopup.currentFrame, value / 100)
    end
end)

function HA:ShowAlphaPopup(frameName, anchorFrame)
    local L = self.L
    alphaPopup.currentFrame = frameName
    alphaTitle:SetText("|cff00c761" .. frameName .. "|r")

    local currentAlpha = self:GetFrameAlpha(frameName)
    local pct = math.floor(currentAlpha * 100 + 0.5)
    alphaSlider:SetValue(pct)
    alphaLabel:SetText(L["ALPHA_LABEL"]:format(pct))

    alphaPopup:ClearAllPoints()
    if anchorFrame then
        alphaPopup:SetPoint("TOPLEFT", anchorFrame, "TOPRIGHT", 4, 0)
    else
        alphaPopup:SetPoint("CENTER")
    end
    alphaPopup:Show()
end

---------------------------------------------------------------------------
-- Search filter matching
---------------------------------------------------------------------------
-- Cache the lowercased filter across a whole refresh pass (same filter is
-- tested against every catalog entry, so lower it once, not 400+ times).
local _mfLastFilter, _mfLastFilterLower
local function MatchesFilter(entry, filter)
    if filter == "" then return true end
    if filter ~= _mfLastFilter then
        _mfLastFilter = filter
        _mfLastFilterLower = strlower(filter)
    end
    -- Precompute a single lowercased haystack per entry once; entry fields
    -- are constant, so this is built lazily and reused on every keystroke.
    local hay = entry._lsearch
    if not hay then
        hay = strlower(table.concat({
            entry.label or "", entry.labelDE or "", entry.name or "",
            entry.cvar or "", entry.texture or "", entry.group or "", entry.alias or "",
            entry.frames and table.concat(entry.frames, " ") or "",
        }, "\30"))
        entry._lsearch = hay
    end
    return strfind(hay, _mfLastFilterLower, 1, true) ~= nil
end

local function IsEntryHidden(entry)
    if entry.group then
        -- A group counts as hidden once every existing member is hidden
        local state = HA:GetGroupState(entry)
        return state == "hidden"
    elseif entry.name then
        return HA.db and HA.db.hiddenFrames and HA.db.hiddenFrames[entry.name] == true
    elseif entry.cvar then
        return HA.db and HA.db.hiddenCVars and HA.db.hiddenCVars[entry.cvar] == true
    elseif entry.texture then
        return HA.db and HA.db.hiddenTextures and HA.db.hiddenTextures[entry.texture] == true
    end
    return false
end

local function SectionHasVisibleChildren(catalog, sectionIndex, filter)
    for i = sectionIndex + 1, #catalog do
        local entry = catalog[i]
        if entry.section then break end
        if not HA:IsEntryAvailable(entry) then
            -- skip entries not for this edition
        elseif showHiddenOnly and not IsEntryHidden(entry) then
            -- skip non-hidden when filter active
        elseif filter == "" or MatchesFilter(entry, filter) then
            return true
        end
    end
    return false
end

-- Count children of a section that are visible under the current filter/edition
local function CountSectionVisibleChildren(catalog, sectionIndex, filter)
    local n = 0
    for i = sectionIndex + 1, #catalog do
        local entry = catalog[i]
        if entry.section then break end
        if not HA:IsEntryAvailable(entry) then
            -- skip
        elseif showHiddenOnly and not IsEntryHidden(entry) then
            -- skip
        elseif filter == "" or MatchesFilter(entry, filter) then
            n = n + 1
        end
    end
    return n
end

-- Per-category section icons (keyed by the stable English section label).
-- All paths are stock icons shipped with every WoW client; unknown sections
-- fall back to the addon eye icon so a typo can never show a missing texture.
local SECTION_ICON_FALLBACK = "Interface\\Icons\\INV_Misc_Eye_02"
local SECTION_ICONS = {
    ["Unit Frames"]          = "Interface\\Icons\\INV_Misc_GroupLooking",
    ["Action Bars"]          = "Interface\\Icons\\Ability_Warrior_Charge",
    ["Bars & Menus"]         = "Interface\\Icons\\INV_Misc_Gear_01",
    ["Chat"]                 = "Interface\\Icons\\INV_Scroll_03",
    ["Buffs & Auras"]        = "Interface\\Icons\\Spell_Holy_PowerWordShield",
    ["Combat Text"]          = "Interface\\Icons\\Spell_Fire_Fireball",
    ["Nameplates"]           = "Interface\\Icons\\INV_Misc_Eye_02",
    ["Names & Titles"]       = "Interface\\Icons\\INV_Scroll_03",
    ["Sound"]                = "Interface\\Icons\\INV_Misc_Bell_01",
    ["Gameplay Options"]     = "Interface\\Icons\\INV_Misc_Gear_01",
    ["Raid & Party"]         = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",
    ["Social & Chat Options"]= "Interface\\Icons\\INV_Scroll_03",
    ["Map & Navigation"]     = "Interface\\Icons\\INV_Misc_Map02",
    ["Alerts & Info"]        = "Interface\\Icons\\INV_Misc_Bell_01",
    ["Widgets & Misc"]       = "Interface\\Icons\\INV_Misc_Gear_01",
    ["PvP"]                  = "Interface\\Icons\\INV_Sword_04",
    ["Tutorials"]            = "Interface\\Icons\\INV_Misc_QuestionMark",
    ["HUD Options"]          = "Interface\\Icons\\INV_Misc_Eye_02",
    ["Visual Effects"]       = "Interface\\Icons\\Spell_Fire_Fireball",
    ["Accessibility"]        = "Interface\\Icons\\INV_Misc_Eye_02",
    ["Decorations"]          = "Interface\\Icons\\INV_Misc_Gem_Variety_01",
    ["Custom Frames"]        = "Interface\\Icons\\INV_Misc_Note_01",
    ["Cooldown Manager"]     = "Interface\\Icons\\Spell_Nature_TimeStop",
    ["Class Resources"]      = "Interface\\Icons\\Spell_Nature_Lightning",
    ["Micro Menu Buttons"]   = "Interface\\Icons\\INV_Misc_Gear_01",
    ["Objective Tracker Parts"] = "Interface\\Icons\\INV_Misc_Book_09",
    ["Tooltips"]             = "Interface\\Icons\\INV_Scroll_03",
}

---------------------------------------------------------------------------
-- Helper: configure a toggle knob
---------------------------------------------------------------------------
local function SetToggleState(toggleBg, knob, isOn)
    if isOn then
        toggleBg:SetBackdropColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)
        toggleBg:SetBackdropBorderColor(ACCENT_R, ACCENT_G + 0.15, ACCENT_B + 0.1, 0.8)
        knob:ClearAllPoints()
        knob:SetPoint("RIGHT", toggleBg, "RIGHT", -3, 0)
        knob:SetColorTexture(1, 1, 1, 0.95)
    else
        toggleBg:SetBackdropColor(0.16, 0.17, 0.19, 1.0)
        toggleBg:SetBackdropBorderColor(0.30, 0.31, 0.34, 0.85)
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", toggleBg, "LEFT", 3, 0)
        knob:SetColorTexture(0.62, 0.63, 0.66, 0.95)
    end
end

---------------------------------------------------------------------------
-- Helper: row hover handlers
---------------------------------------------------------------------------
local function RowOnEnter(self)
    if self._hoverTex then
        self._hoverTex:SetVertexColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.10)
    end
end

local function RowOnLeave(self)
    if self._hoverTex then
        self._hoverTex:SetVertexColor(ACCENT_R, ACCENT_G, ACCENT_B, 0)
    end
    GameTooltip:Hide()
end

---------------------------------------------------------------------------
-- Settings rows (created once, never pooled)
---------------------------------------------------------------------------
local searchBox = nil
local searchIcon = nil

---------------------------------------------------------------------------
-- Settings tab
--
-- A fixed sidebar on the left (search, one entry per page, reset button)
-- and the selected page on the right. A page has a header (icon, title,
-- what the page is for) and one or more cards of option rows; the
-- Overview page shows the current state and the most used actions.
-- The sidebar search looks through every page at once.
--
-- Every row is one big click target (not just the little switch);
-- right-click puts it back to its default, a yellow dot marks options that
-- differ from the default (the sidebar counts them per page), and rows
-- that only matter while another option is on sit indented under it and
-- are dimmed while it is off.
--
-- Optional fields on frames are set to false, never left nil, so a read
-- of an unset field can never hit a frame method of the same name.
---------------------------------------------------------------------------
local settingsRefreshers = {}

-- Re-read every row from the saved settings (tab shown, options reset, a
-- slash command changed something, ...)
function HA:RefreshSettingsRows()
    for i = 1, #settingsRefreshers do
        settingsRefreshers[i]()
    end
    UpdateStatusBar()
end

-- Stock icons that ship with every client (the same set the frame list uses)
local PAGE_ICONS = {
    overview = "Interface\\Icons\\INV_Misc_Eye_02",
    general  = "Interface\\Icons\\INV_Misc_Gear_01",
    look     = "Interface\\Icons\\INV_Misc_Gem_Variety_01",
    keys     = "Interface\\Icons\\INV_Misc_Key_03",
    auto     = "Interface\\Icons\\INV_Scroll_03",
    clutter  = "Interface\\Icons\\INV_Misc_Bell_01",
    safety   = "Interface\\Icons\\Spell_Holy_PowerWordShield",
}
local SEARCH_PAGE_ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"
local SEARCH_BOX_ICON  = "Interface\\Common\\UI-Searchbox-Icon"
local ACCENT_HEX = "|cff00c761"

local function BuildSettingsTab(parent)
    local L = HA.L
    local D = HA.DEFAULTS.settings          -- default value of every option
    local DESC_COLOR = "|cff8a8a96"
    local tc = tabContents[3]

    -- The page scrolls; the sidebar to its left stays put
    tc.scroll:ClearAllPoints()
    tc.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET + NAV_W + 10, -80)
    tc.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -INSET - 22, INSET + 28)
    parent:SetWidth(PANEL_WIDTH - INSET * 2 - NAV_W - 40)
    local pw = parent:GetWidth()
    local RW = pw - 20                      -- row width inside a card
    -- pw and RW change when the window gets wider or narrower: every row
    -- has a _fit() that sizes it (and its texts) to the current RW.

    ---------------------------------------------------------------------
    -- State
    ---------------------------------------------------------------------
    local pages, pageById = {}, {}
    local cards = {}
    local modifiedRows = {}                 -- rows that know their default value
    local pageModified = {}                 -- page id -> rows that differ from default
    local navItems = {}
    local activePage = "overview"
    local searchText = ""
    local ovSummary = false                 -- overview: "N options differ" line
    local Layout, SelectPage, UpdateModifiedCount, RestyleNav   -- assigned below

    -- Per-user view state (last page). It sits next to the settings, not
    -- in them, so profiles never carry or overwrite it.
    local function UIState()
        local db = HA.db
        if type(db.ui) ~= "table" then db.ui = {} end
        if type(db.ui.collapsed) ~= "table" then db.ui.collapsed = {} end
        return db.ui
    end

    local function ConfirmResetOptions()
        local dlg = StaticPopupDialogs["HIDEANYTHING_CONFIRM_RESET_SETTINGS"]
        dlg.text    = L["CFG_RESET_SETTINGS_CONFIRM"]
        dlg.button1 = L["UI_CONFIRM_YES"]
        dlg.button2 = L["UI_CONFIRM_NO"]
        StaticPopup_Show("HIDEANYTHING_CONFIRM_RESET_SETTINGS")
    end

    -- Put every changed option of one page back to its default
    local function ResetPage(id)
        for _, row in ipairs(modifiedRows) do
            if row._page == id and row._isModified() and row._reset then row._reset() end
        end
        HA:RefreshSettingsRows()
        if HA.RefreshFrameList then HA:RefreshFrameList() end
    end

    local function NewPage(id, navLabel, title, desc)
        local page = { id = id, nav = navLabel, title = title, desc = desc,
                       icon = PAGE_ICONS[id], noSearch = false,
                       _ltitle = strlower(title .. " " .. navLabel) }
        pages[#pages + 1] = page
        pageById[id] = page
        return page
    end

    ---------------------------------------------------------------------
    -- Sidebar
    ---------------------------------------------------------------------
    local nav = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    nav:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, -80)
    nav:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", INSET, INSET + 30)
    nav:SetWidth(NAV_W)
    nav:SetBackdrop(BD_CARD)
    nav:SetBackdropColor(0.065, 0.07, 0.085, 0.92)
    nav:SetBackdropBorderColor(0.20, 0.20, 0.23, 0.6)
    nav:Hide()
    tc.nav = nav

    -- search box
    local searchBg = CreateFrame("Frame", nil, nav, "BackdropTemplate")
    searchBg:SetHeight(24)
    searchBg:SetPoint("TOPLEFT", nav, "TOPLEFT", 6, -6)
    searchBg:SetPoint("TOPRIGHT", nav, "TOPRIGHT", -6, -6)
    searchBg:SetBackdrop(BD_SEARCH)
    searchBg:SetBackdropColor(0.035, 0.035, 0.05, 0.95)
    searchBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)

    local sIcon = searchBg:CreateTexture(nil, "OVERLAY")
    sIcon:SetSize(12, 12)
    sIcon:SetPoint("LEFT", searchBg, "LEFT", 7, 0)
    sIcon:SetTexture(SEARCH_BOX_ICON)
    sIcon:SetVertexColor(0.6, 0.6, 0.65)

    local clearBtn = CreateFrame("Button", nil, searchBg)
    clearBtn:SetSize(16, 16)
    clearBtn:SetPoint("RIGHT", searchBg, "RIGHT", -4, 0)
    local clearFs = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    clearFs:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    clearFs:SetText("x")
    clearFs:SetTextColor(0.6, 0.6, 0.65)
    clearBtn:SetScript("OnEnter", function() clearFs:SetTextColor(1, 1, 1) end)
    clearBtn:SetScript("OnLeave", function() clearFs:SetTextColor(0.6, 0.6, 0.65) end)
    clearBtn:Hide()

    local searchHint = searchBg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    searchHint:SetPoint("LEFT", sIcon, "RIGHT", 4, 0)
    searchHint:SetPoint("RIGHT", searchBg, "RIGHT", -6, 0)
    searchHint:SetJustifyH("LEFT")
    searchHint:SetWordWrap(false)
    searchHint:SetText("|cff555560" .. L["CFG_SEARCH_PH"] .. "|r")

    local searchEdit = CreateFrame("EditBox", nil, searchBg)
    searchEdit:SetHeight(20)
    searchEdit:SetPoint("LEFT", sIcon, "RIGHT", 4, 0)
    searchEdit:SetPoint("RIGHT", clearBtn, "LEFT", -2, 0)
    searchEdit:SetFontObject(GameFontHighlightSmall)
    searchEdit:SetAutoFocus(false)
    searchEdit:SetMaxLetters(40)
    searchEdit:SetTextColor(0.92, 0.92, 0.96)

    local function OnSearchChanged(text)
        searchText = strtrim(text or "")
        if searchText ~= "" then
            searchHint:Hide()
            clearBtn:Show()
        else
            searchHint:Show()
            clearBtn:Hide()
        end
        RestyleNav()
        UpdateModifiedCount()
        Layout()
        tc.scroll:SetVerticalScroll(0)
    end
    local function ClearSearch()
        searchEdit:SetText("")
        searchEdit:ClearFocus()
        OnSearchChanged("")
    end
    searchEdit:SetScript("OnTextChanged", function(self) OnSearchChanged(self:GetText()) end)
    searchEdit:SetScript("OnEscapePressed", ClearSearch)
    searchEdit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    searchEdit:SetScript("OnEditFocusGained", function()
        searchBg:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.7)
    end)
    searchEdit:SetScript("OnEditFocusLost", function()
        searchBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)
    end)
    clearBtn:SetScript("OnClick", ClearSearch)

    -- one entry per page: icon, name, count of changed options
    local function AddNavItem(page, y)
        local b = CreateFrame("Button", nil, nav)
        b:SetHeight(26)
        b:SetPoint("TOPLEFT", nav, "TOPLEFT", 4, y)
        b:SetPoint("TOPRIGHT", nav, "TOPRIGHT", -4, y)

        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(b)
        bg:SetColorTexture(1, 1, 1, 0)

        local bar = b:CreateTexture(nil, "OVERLAY")
        bar:SetWidth(3)
        bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -3)
        bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 3)
        bar:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
        bar:Hide()

        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", b, "LEFT", 9, 0)
        icon:SetTexture(page.icon)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        local badge = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badge:SetPoint("RIGHT", b, "RIGHT", -7, 0)
        badge:SetTextColor(1, 0.8, 0.2)

        local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("LEFT", icon, "RIGHT", 7, 0)
        label:SetPoint("RIGHT", b, "RIGHT", -20, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetText(page.nav)

        b.id, b._active = page.id, false
        b._bg, b._bar, b._icon, b._label, b._badge = bg, bar, icon, label, badge
        b:SetScript("OnEnter", function(self)
            if not self._active then
                self._bg:SetColorTexture(1, 1, 1, 0.05)
                self._label:SetTextColor(1, 1, 1)
            end
        end)
        b:SetScript("OnLeave", function() RestyleNav() end)
        b:SetScript("OnClick", function() SelectPage(page.id) end)
        navItems[#navItems + 1] = b
        return b
    end

    RestyleNav = function()
        local searching = searchText ~= ""
        for _, item in ipairs(navItems) do
            local on = (not searching) and item.id == activePage
            item._active = on
            if on then
                item._bar:Show()
                item._bg:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.14)
                item._label:SetTextColor(1, 1, 1)
                item._icon:SetDesaturated(false)
                item._icon:SetAlpha(1)
            else
                item._bar:Hide()
                item._bg:SetColorTexture(1, 1, 1, 0)
                item._label:SetTextColor(0.68, 0.68, 0.73)
                item._icon:SetDesaturated(true)
                item._icon:SetAlpha(0.8)
            end
        end
    end

    -- bottom of the sidebar: client and the reset button
    local navReset = CreateStyledButton(nav, NAV_W - 12, 22, L["CFG_RESET_SETTINGS"], ConfirmResetOptions)
    navReset:SetPoint("BOTTOM", nav, "BOTTOM", 0, 6)

    local edName  = HA.EDITION_NAMES[HA.edition] or "Unknown"
    local edColor = HA.EDITION_COLORS[HA.edition] or "888888"
    local clientVersion = GetBuildInfo()
    local edFs = nav:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    edFs:SetPoint("BOTTOM", navReset, "TOP", 0, 6)
    edFs:SetWidth(NAV_W - 12)
    edFs:SetText("|cff" .. edColor .. edName .. "|r"
        .. (clientVersion and ("\n|cff606068" .. clientVersion .. "|r") or ""))

    ---------------------------------------------------------------------
    -- Page header (right side, top)
    ---------------------------------------------------------------------
    local header = CreateFrame("Frame", nil, parent)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    header:SetHeight(50)

    local hIconBg = header:CreateTexture(nil, "BACKGROUND")
    hIconBg:SetSize(36, 36)
    hIconBg:SetPoint("TOPLEFT", header, "TOPLEFT", 2, -2)
    hIconBg:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.30)

    local hIcon = header:CreateTexture(nil, "ARTWORK")
    hIcon:SetSize(32, 32)
    hIcon:SetPoint("CENTER", hIconBg, "CENTER", 0, 0)
    hIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local hTitle = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    hTitle:SetPoint("TOPLEFT", hIconBg, "TOPRIGHT", 10, -1)
    hTitle:SetWidth(pw - 48 - 120)      -- leaves room for the "Reset page" button
    hTitle:SetJustifyH("LEFT")
    hTitle:SetWordWrap(false)
    hTitle:SetTextColor(1, 1, 1)

    local hSub = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hSub:SetPoint("TOPLEFT", hTitle, "BOTTOMLEFT", 0, -4)
    hSub:SetWidth(pw - 48 - 8)
    hSub:SetJustifyH("LEFT")
    hSub:SetJustifyV("TOP")
    hSub:SetTextColor(0.56, 0.56, 0.62)

    local pageReset = CreateStyledButton(header, 112, 20, L["CFG_RESET_PAGE"], function() ResetPage(activePage) end)
    pageReset:SetPoint("TOPRIGHT", header, "TOPRIGHT", -2, -3)
    pageReset:Hide()

    local hLine = header:CreateTexture(nil, "ARTWORK")
    hLine:SetHeight(1)
    hLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    hLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    hLine:SetColorTexture(1, 1, 1, 1)
    ApplyGradient(hLine, "HORIZONTAL", ACCENT_R, ACCENT_G, ACCENT_B, 0.7, ACCENT_R, ACCENT_G, ACCENT_B, 0)

    -- footer: how to use the page, plus how many options differ from default
    local footer = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footer:SetWidth(pw - 8)
    footer:SetJustifyH("LEFT")
    footer:SetTextColor(0.45, 0.45, 0.5)

    local noMatch = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    noMatch:SetTextColor(0.45, 0.45, 0.5)
    noMatch:SetText(L["CFG_NO_MATCH"])
    noMatch:Hide()

    ---------------------------------------------------------------------
    -- Card + row builders
    ---------------------------------------------------------------------
    local function NewCard(page, title)
        local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        card:SetBackdrop(BD_CARD)
        card:SetBackdropColor(0.085, 0.09, 0.105, 0.85)
        card:SetBackdropBorderColor(0.19, 0.20, 0.23, 0.7)
        card.page, card._title, card._rows, card._matches = page, title, {}, {}
        -- searching for a page or card name lists all of its options
        card._lsearch = strlower(title .. " " .. page._ltitle)

        local t = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -9)
        t:SetPoint("RIGHT", card, "RIGHT", -14, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        card._titleFs = t

        cards[#cards + 1] = card
        return card
    end

    -- Bare row: the fields Layout() reads, nothing drawn yet
    local function BaseRow(card, kind, height, indent)
        indent = indent or 0
        local row = CreateFrame(kind, nil, card)
        row:SetWidth(RW - indent)
        row:SetHeight(height)
        row._h, row._indent, row._page = height, indent, card.page.id
        row._search, row._visibleFn, row._sep, row._dot = false, false, false, false
        row._reset, row._isModified = false, false
        row._fit = function() row:SetWidth(RW - row._indent) end
        card._rows[#card._rows + 1] = row
        return row
    end

    local function AddHover(row)
        local hover = row:CreateTexture(nil, "BACKGROUND")
        hover:SetAllPoints(row)
        hover:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.07)
        hover:Hide()
        row:SetScript("OnEnter", function() hover:Show() end)
        row:SetScript("OnLeave", function() hover:Hide() end)
    end

    local function AddSeparator(row)
        local sep = row:CreateTexture(nil, "ARTWORK")
        sep:SetHeight(1)
        sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 0)
        sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 0)
        sep:SetColorTexture(0.19, 0.19, 0.22, 0.6)
        row._sep = sep
    end

    -- Row skeleton shared by every option: hover tint, label, wrapped
    -- description, separator, "changed" dot. The row is as tall as its text
    -- needs plus `below` (room for a control under the text, e.g. a slider).
    -- indent > 0: the row belongs to the option above it.
    local function NewRow(card, labelText, descText, rightReserve, minHeight, indent, below)
        local row = BaseRow(card, "Button", 1, indent)
        AddHover(row)

        if row._indent > 0 then
            local guide = row:CreateTexture(nil, "ARTWORK")
            guide:SetWidth(2)
            guide:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -6)
            guide:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 6)
            guide:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.35)
        end

        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -8)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetTextColor(0.94, 0.94, 0.97)
        lbl:SetText(labelText)
        row._lbl = lbl

        local desc = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        desc:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -3)
        desc:SetJustifyH("LEFT")
        desc:SetJustifyV("TOP")
        desc:SetText(DESC_COLOR .. (descText or "") .. "|r")
        row._desc = desc

        -- _extra: room under the text for something shown only sometimes
        -- (the warning of a shortcut row); _onFit: re-place what sits
        -- below the text once its height is known (a slider).
        row._extra, row._onFit = 0, false
        row._fit = function()
            local width = RW - row._indent
            row:SetWidth(width)
            lbl:SetWidth(width - 12 - rightReserve)
            desc:SetWidth(width - 12 - rightReserve)
            local dh = desc:GetStringHeight()
            if type(dh) ~= "number" or dh < 10 then dh = 12 end
            row._descBottom = 8 + 15 + 3 + dh
            local height = math.max(minHeight or 44, row._descBottom + 9 + (below or 0) + row._extra)
            row:SetHeight(height)
            row._h = height
            if row._onFit then row._onFit() end
        end
        row._fit()

        AddSeparator(row)

        local dot = row:CreateTexture(nil, "OVERLAY")
        dot:SetSize(5, 5)
        dot:SetPoint("TOPLEFT", row, "TOPLEFT", row._indent > 0 and 5 or 3, -14)
        dot:SetColorTexture(1, 0.8, 0.2, 1)
        dot:Hide()
        row._dot = dot

        row._search = strlower((labelText or "") .. " " .. (descText or ""))
        return row
    end

    -- Registers a row whose value can be compared with its default
    -- (isModifiedFn) and put back (resetFn). Right-click resets it.
    local function MakeResettable(row, isModifiedFn, resetFn)
        row._isModified = isModifiedFn
        row._reset = resetFn
        modifiedRows[#modifiedRows + 1] = row
    end

    -- On/off switch; the whole row is the click target
    -- defaultOn: the factory value (true/false); nil = no reset / no marker
    local function AddToggle(card, labelText, descText, getFn, toggleFn, defaultOn, indent)
        local row = NewRow(card, labelText, descText, TOGGLE_W + 24, nil, indent)

        local sw = CreateFrame("Frame", nil, row, "BackdropTemplate")
        sw:SetSize(TOGGLE_W, TOGGLE_H)
        sw:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        sw:SetBackdrop(BD_TOGGLE)
        local knob = sw:CreateTexture(nil, "OVERLAY")
        knob:SetSize(TOGGLE_H - 6, TOGGLE_H - 6)
        knob:SetTexture("Interface\\Buttons\\WHITE8X8")

        local function Refresh()
            SetToggleState(sw, knob, getFn() and true or false)
        end
        Refresh()

        if defaultOn ~= nil then
            MakeResettable(row,
                function() return (getFn() and true or false) ~= (defaultOn and true or false) end,
                function()
                    -- a toggle's own function flips it, with all its side effects
                    if (getFn() and true or false) ~= (defaultOn and true or false) then toggleFn() end
                end)
        end

        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(_, mouseButton)
            if mouseButton == "RightButton" then
                if row._reset then row._reset() end      -- right-click: back to default
            else
                toggleFn()
            end
            -- other rows may depend on this one (mouseover opacity)
            HA:RefreshSettingsRows()
            if HA.RefreshFrameList then HA:RefreshFrameList() end
        end)

        settingsRefreshers[#settingsRefreshers + 1] = Refresh
        return row
    end

    -- Slider under the text, running the full row width. o:
    --   key        the setting
    --   min, max, step   in shown units (a percentage, tenths of a second)
    --   toShown(stored) / toStored(shown)   unit conversion
    --   fmt(shown)       the value text at the top right
    --   isActive()       optional: false dims the row and locks the slider
    --   indent           optional: the row belongs to the option above it
    --   onChange(stored) optional: runs on every new value while dragging
    --   onRelease()      optional: runs once the mouse lets go (and on a
    --                    reset), for things too heavy, or too jumpy, to
    --                    redo on every step (the window size)
    -- Right-click puts the default back.
    local function AddSlider(card, labelText, descText, o)
        local settingKey = o.key
        local row = NewRow(card, labelText, descText, 70, nil, o.indent, 28)
        local default = type(D[settingKey]) == "number" and D[settingKey] or o.toStored(o.max)

        local valText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        valText:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -8)
        valText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)

        local slider = CreateFrame("Slider", "HideAnythingSlider_" .. settingKey, row, "OptionsSliderTemplate")
        slider:SetHeight(16)
        row._onFit = function()
            slider:ClearAllPoints()
            slider:SetPoint("TOPLEFT", row, "TOPLEFT", 14, -(row._descBottom + 8))
            slider:SetPoint("TOPRIGHT", row, "TOPRIGHT", -14, -(row._descBottom + 8))
        end
        row._onFit()
        slider:SetMinMaxValues(o.min, o.max)
        slider:SetValueStep(o.step)
        slider:SetObeyStepOnDrag(true)
        if slider.Low  then slider.Low:SetText("")  end
        if slider.High then slider.High:SetText("") end
        if slider.Text then slider.Text:SetText("") end
        row._slider = slider

        local function Stored()
            local s = HA:GetSetting(settingKey)
            if type(s) ~= "number" or s ~= s then s = default end
            return s
        end
        local function Shown(stored)
            local v = math.floor(o.toShown(stored) + 0.5)
            if v < o.min then v = o.min elseif v > o.max then v = o.max end
            return v
        end

        local refreshing = false
        local function Refresh()
            local v = Shown(Stored())
            refreshing = true
            slider:SetValue(v)
            refreshing = false
            valText:SetText(o.fmt(v))

            local active = (not o.isActive) or o.isActive()
            row:SetAlpha(active and 1 or 0.4)
            slider:EnableMouse(active)
        end
        Refresh()

        MakeResettable(row,
            function() return Shown(Stored()) ~= Shown(default) end,
            function()
                HA:SetSetting(settingKey, default)
                if o.onChange then o.onChange(default) end
                if o.onRelease then o.onRelease() end
            end)
        row:RegisterForClicks("RightButtonUp")           -- right-click: back to default
        row:SetScript("OnClick", function()
            row._reset()
            HA:RefreshSettingsRows()
        end)

        slider:SetScript("OnValueChanged", function(_, value)
            if refreshing then return end
            local v = math.floor(value + 0.5)
            valText:SetText(o.fmt(v))
            local stored = o.toStored(v)
            HA:SetSetting(settingKey, stored)
            if o.onChange then o.onChange(stored) end
            UpdateModifiedCount()
        end)
        if o.onRelease then
            slider:HookScript("OnMouseUp", function() o.onRelease() end)
        end

        settingsRefreshers[#settingsRefreshers + 1] = Refresh
        return row
    end

    -- A setting stored as 0..1, shown as a percentage in steps of 5
    local function AddPercentSlider(card, labelText, descText, settingKey, isActiveFn, indent, onChange)
        return AddSlider(card, labelText, descText, {
            key = settingKey, min = 0, max = 100, step = 5, indent = indent,
            isActive = isActiveFn, onChange = onChange,
            toShown = function(s) return s * 100 end,
            toStored = function(v) return v / 100 end,
            fmt = function(v) return v .. "%" end,
        })
    end

    -- Keybind capture. Only one capture may be active at a time.
    local activeKeybindCapture = nil

    local IGNORED_KEYS = {
        LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
        LALT = true, RALT = true, UNKNOWN = true,
    }

    local function AddKeybind(card, labelText, descText, settingKey)
        local row = NewRow(card, labelText, descText, 126, 44)

        -- Orange line under the text while the key is also used elsewhere
        -- (another of our shortcuts, or a WoW key binding it covers)
        local warn = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        warn:SetPoint("TOPLEFT", row._desc, "BOTTOMLEFT", 0, -3)
        warn:SetJustifyH("LEFT")
        warn:SetJustifyV("TOP")
        warn:SetText("")
        warn:Hide()
        row._warn = warn
        local baseFit = row._fit
        row._fit = function()
            warn:SetWidth(RW - row._indent - 12 - 126)
            -- the warning re-wraps at a new width, so its room is measured here
            local extra = 0
            if warn:IsShown() then
                local h = warn:GetStringHeight()
                if type(h) ~= "number" or h < 10 then h = 12 end
                extra = h + 3
            end
            row._extra = extra
            baseFit()
        end
        row._fit()

        local kbBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
        kbBtn:SetSize(104, 24)
        kbBtn:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        kbBtn:SetBackdrop(BD_TOGGLE)
        kbBtn:SetBackdropColor(0.05, 0.05, 0.065, 0.95)
        kbBtn:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8)
        kbBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        local kbText = kbBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        kbText:SetPoint("CENTER", 0, 0)
        kbText:SetWidth(96)                 -- "Alt-Strg-Umschalt-F1" is cut, not spilled over the edge
        kbText:SetWordWrap(false)

        local function RefreshLabel()
            local text = HA:KeybindText(HA:GetSetting(settingKey))
            if text == "" then
                kbText:SetText("|cff666666" .. (L["CFG_KEY_NONE"] or "None") .. "|r")
            else
                kbText:SetText("|cff00cc66" .. text .. "|r")
            end

            local kind, other = HA:GetKeybindConflict(settingKey)
            local msg = kind == "self" and L["CFG_KEY_CONFLICT_SELF"]
                     or kind == "game" and L["CFG_KEY_CONFLICT_GAME"] or nil
            if msg then
                warn:SetText("|cffff9955" .. msg:format(other) .. "|r")
                warn:Show()
            else
                warn:SetText("")
                warn:Hide()
            end
            row._fit()                          -- Layout() runs after the row refreshers
        end
        RefreshLabel()
        settingsRefreshers[#settingsRefreshers + 1] = RefreshLabel
        MakeResettable(row,
            function() return HA:NormalizeKeybind(HA:GetSetting(settingKey)) ~= HA:NormalizeKeybind(D[settingKey]) end,
            function() HA:SetSetting(settingKey, D[settingKey] or ""); RefreshLabel() end)

        -- Hidden frame that only exists to receive the key press
        local captureFrame = CreateFrame("Frame", nil, kbBtn)
        captureFrame:SetAllPoints()
        captureFrame:EnableKeyboard(false)
        captureFrame:Hide()

        local capturing = false

        local function StopCapture()
            capturing = false
            captureFrame:Hide()
            captureFrame:EnableKeyboard(false)
            kbBtn:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8)
            activeKeybindCapture = nil
            -- every shortcut row: a new key can start or end a clash with another one
            HA:RefreshSettingsRows()
        end

        captureFrame:SetScript("OnKeyDown", function(self, key)
            if InCombatLockdown() then return end
            self:SetPropagateKeyboardInput(false)
            if key == "ESCAPE" then
                StopCapture()
                return
            end
            if IGNORED_KEYS[key] then return end

            -- written the way the game writes key bindings: ALT-CTRL-SHIFT-KEY
            local parts = {}
            if IsAltKeyDown()     then parts[#parts + 1] = "ALT" end
            if IsControlKeyDown() then parts[#parts + 1] = "CTRL" end
            if IsShiftKeyDown()   then parts[#parts + 1] = "SHIFT" end
            parts[#parts + 1] = key:upper()

            HA:SetSetting(settingKey, table.concat(parts, "-"))
            StopCapture()
        end)

        local function OnActivate(_, button)
            if button == "RightButton" then
                -- Right-click clears the keybind
                if capturing then StopCapture() end
                HA:SetSetting(settingKey, "")
                HA:RefreshSettingsRows()
                return
            end
            if capturing then
                StopCapture()
                return
            end
            -- Cannot capture keybinds during combat
            if InCombatLockdown() then return end
            if activeKeybindCapture then activeKeybindCapture() end
            capturing = true
            activeKeybindCapture = StopCapture
            kbBtn:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 1)
            kbText:SetText("|cffffcc00" .. (L["CFG_KEY_PRESS"] or "Press a key...") .. "|r")
            captureFrame:EnableKeyboard(true)
            captureFrame:SetPropagateKeyboardInput(false)
            captureFrame:Show()
        end
        kbBtn:SetScript("OnClick", OnActivate)
        -- the row itself starts a capture too, a bigger target than the button
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", OnActivate)

        return row
    end

    -- Pick a profile for a situation: click = next, right-click = previous.
    -- Slot 0 is "none" (automatic switching off for that situation).
    -- getFn / setFn: read and write the slot; default is the situation slot
    -- `context` (a spec row passes its own pair)
    local function AddProfileCycle(card, labelText, descText, context, getFn, setFn)
        local row = NewRow(card, labelText, descText, 162, 44)
        getFn = getFn or function() return HA:GetAutoProfile(context) end
        setFn = setFn or function(name) HA:SetAutoProfile(context, name) end

        local btn
        local function Refresh()
            local assigned = getFn()
            if assigned then
                btn._label:SetText("|cff666670<|r  " .. TruncateText(assigned, 16) .. "  |cff666670>|r")
                btn._label:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
            else
                btn._label:SetText("|cff444450<|r  " .. L["CFG_AUTO_NONE"] .. "  |cff444450>|r")
                btn._label:SetTextColor(0.5, 0.5, 0.55)
            end
        end

        local function Cycle(dir)
            local names = {}
            for n in pairs(HA.db.profiles) do names[#names + 1] = n end
            table.sort(names, function(a, b) return strlower(a) < strlower(b) end)

            local idx = 0
            local current = getFn()
            for i, n in ipairs(names) do
                if n == current then idx = i break end
            end
            idx = (idx + dir) % (#names + 1)         -- 0 = none, 1..#names = profiles
            setFn(idx > 0 and names[idx] or nil)
            HA:RefreshSettingsRows()
        end

        btn = CreateStyledButton(row, 144, 24, "", function() end)
        btn:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        btn:SetScript("OnClick", function(_, mouseButton)
            Cycle(mouseButton == "RightButton" and -1 or 1)
        end)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(_, mouseButton)
            Cycle(mouseButton == "RightButton" and -1 or 1)
        end)

        Refresh()
        settingsRefreshers[#settingsRefreshers + 1] = Refresh
        return row
    end

    -- Row with action buttons on the right (specs: left to right,
    -- each { text, width, onClick }). Returns the row and its buttons.
    local function AddActionRow(card, labelText, descText, specs, indent)
        local used = 0
        for _, spec in ipairs(specs) do used = used + spec.width + 6 end
        local row = NewRow(card, labelText, descText, used + 18, 44, indent)

        local buttons = {}
        local x = -10
        for i = #specs, 1, -1 do
            local spec = specs[i]
            local btn = CreateStyledButton(row, spec.width, 24, spec.text, spec.onClick)
            btn:SetPoint("RIGHT", row, "RIGHT", x, 0)
            x = x - spec.width - 6
            buttons[i] = btn
        end
        return row, buttons
    end

    -- A coloured note (not searchable), shown only while visibleFn says so,
    -- optionally with one button on the right.
    local function AddNote(card, text, visibleFn, btnText, btnFn)
        local row = BaseRow(card, "Frame", 1)
        local reserve = btnText and 130 or 0
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -8)
        fs:SetJustifyH("LEFT")
        fs:SetText(text)
        row._fit = function()
            row:SetWidth(RW - row._indent)
            fs:SetWidth(RW - 24 - reserve)
            local h = fs:GetStringHeight()
            if type(h) ~= "number" or h < 10 then h = 12 end
            h = math.max(34, h + 16)
            row:SetHeight(h)
            row._h = h
        end
        row._fit()
        row._visibleFn = visibleFn
        if btnText then
            local b = CreateStyledButton(row, 118, 22, btnText, btnFn)
            b:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        end
        AddSeparator(row)
        return row
    end

    -- Overview tile: big value, small caption, click goes somewhere
    local function NewTile(row, x, y, w, h, captionText, tipText, onClick)
        local tile = CreateFrame("Button", nil, row, "BackdropTemplate")
        tile:SetSize(w, h)
        tile:SetPoint("TOPLEFT", row, "TOPLEFT", x, y)
        tile:SetBackdrop(BD_TOGGLE)
        tile:SetBackdropColor(0.11, 0.115, 0.135, 1)
        tile:SetBackdropBorderColor(0.25, 0.26, 0.30, 0.9)

        local stripe = tile:CreateTexture(nil, "ARTWORK")
        stripe:SetWidth(3)
        stripe:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
        stripe:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 3, 3)
        stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)

        local value = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        value:SetPoint("TOPLEFT", tile, "TOPLEFT", 14, -9)
        value:SetPoint("RIGHT", tile, "RIGHT", -10, 0)
        value:SetJustifyH("LEFT")
        value:SetWordWrap(false)

        local caption = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        caption:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 14, 8)
        caption:SetTextColor(0.55, 0.55, 0.6)
        caption:SetText(captionText)

        local arrow = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        arrow:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -10, 8)
        arrow:SetText(">")
        arrow:SetTextColor(0.4, 0.4, 0.45)

        tile:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
            arrow:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(captionText, ACCENT_R, ACCENT_G, ACCENT_B)
            GameTooltip:AddLine(tipText, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        tile:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(0.25, 0.26, 0.30, 0.9)
            arrow:SetTextColor(0.4, 0.4, 0.45)
            GameTooltip:Hide()
        end)
        tile:SetScript("OnClick", onClick)
        tile._value = value
        return tile
    end

    ---------------------------------------------------------------------
    -- Pages
    ---------------------------------------------------------------------
    local pOverview = NewPage("overview", L["CFG_CAT_OVERVIEW"], L["CFG_CAT_OVERVIEW"], L["CFG_PAGE_OVERVIEW_DESC"])
    pOverview.noSearch = true                -- shortcuts only; the options live on their own pages
    local pGeneral  = NewPage("general", L["CFG_CAT_GENERAL"], L["CFG_GROUP_GENERAL"],    L["CFG_PAGE_GENERAL_DESC"])
    local pLook     = NewPage("look",    L["CFG_CAT_LOOK"],    L["CFG_GROUP_APPEARANCE"], L["CFG_PAGE_LOOK_DESC"])
    local pKeys     = NewPage("keys",    L["CFG_CAT_KEYS"],    L["CFG_GROUP_KEYBINDS"],   L["CFG_PAGE_KEYS_DESC"])
    local pAuto     = NewPage("auto",    L["CFG_NAV_AUTO"],    L["CFG_GROUP_AUTO"],       L["CFG_PAGE_AUTO_DESC"])
    local pClutter  = NewPage("clutter", L["CFG_CAT_CLUTTER"], L["CFG_GROUP_SUPPRESS"],   L["CFG_PAGE_CLUTTER_DESC"])
    local pSafety   = NewPage("safety",  L["CFG_CAT_SAFETY"],  L["CFG_GROUP_SAFETY"],     L["CFG_PAGE_SAFETY_DESC"])

    local c

    ---------------------------------------------------------------------
    -- Overview: state at a glance, quick actions, options summary
    ---------------------------------------------------------------------
    c = NewCard(pOverview, L["CFG_OV_STATUS"])
    do
        local row = BaseRow(c, "Frame", 2 * 50 + 8 + 4)
        local w = (RW - 8) / 2
        local tHidden  = NewTile(row, 0,     -2,  w, 50, L["CFG_OV_HIDDEN"],  L["CFG_OV_GOTO_FRAMES"],   function() HA:SelectTab(1) end)
        local tProfile = NewTile(row, w + 8, -2,  w, 50, L["CFG_OV_PROFILE"], L["CFG_OV_GOTO_PROFILES"], function() HA:SelectTab(2) end)
        local tFocus   = NewTile(row, 0,     -60, w, 50, L["CFG_OV_FOCUS"],   L["CFG_OV_GOTO_SAFETY"],   function() SelectPage("safety") end)
        local tCopies  = NewTile(row, w + 8, -60, w, 50, L["CFG_OV_COPIES"],  L["CFG_OV_GOTO_SAFETY"],   function() SelectPage("safety") end)
        row._fit = function()
            row:SetWidth(RW)
            local tw = (RW - 8) / 2
            for i, t in ipairs({ tHidden, tProfile, tFocus, tCopies }) do
                t:SetWidth(tw)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", row, "TOPLEFT", ((i - 1) % 2) * (tw + 8), i > 2 and -60 or -2)
            end
        end

        settingsRefreshers[#settingsRefreshers + 1] = function()
            tHidden._value:SetText(tostring(HA:GetHiddenCount()))
            local prof = HA.db.activeProfile
            tProfile._value:SetText(prof and TruncateText(prof, 18) or ("|cff707078" .. L["CFG_OV_NONE"] .. "|r"))
            if HA:FocusActive() then
                tFocus._value:SetText(ACCENT_HEX .. L["CFG_OV_ON"] .. "|r")
            else
                tFocus._value:SetText("|cff707078" .. L["CFG_OV_OFF"] .. "|r")
            end
            tCopies._value:SetText(#(HA.db.backups or {}) .. " |cff707078/ " .. (HA.MAX_BACKUPS or 5) .. "|r")
        end
    end
    AddNote(c, "|cffff9955" .. L["CFG_OV_LOCKED"] .. "|r",
        function() return HA:GetSetting("locked") and true or false end,
        L["CFG_OV_UNLOCK"], function()
            HA:SetSetting("locked", false)
            HA:RefreshSettingsRows()
        end)

    c = NewCard(pOverview, L["CFG_OV_ACTIONS"])
    do
        local row = BaseRow(c, "Frame", 2 * 26 + 6 + 8)
        local w = (RW - 8) / 2
        local bPicker = CreateStyledButton(row, w, 26, L["CFG_OV_PICKER"], function()
            -- the picker needs the screen; in combat it refuses, so keep the window then
            if not InCombatLockdown() then panel:Hide() end
            HA:ToggleFramePicker()
        end)
        bPicker:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        local bPeek = CreateStyledButton(row, w, 26, L["CFG_PEEK"], function() HA:Peek() end)
        bPeek:SetPoint("TOPLEFT", row, "TOPLEFT", w + 8, -2)
        local bFocus = CreateStyledButton(row, w, 26, L["CFG_FOCUS"], function()
            HA:ToggleFocus()
            HA:RefreshSettingsRows()
        end)
        bFocus:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -34)
        local bSave = CreateStyledButton(row, w, 26, L["CFG_BACKUP_NOW"], function()
            if HA:CreateBackup("manual") then
                HA:Print(L["BACKUP_CREATED"])
            else
                HA:FeedbackNoFramesHidden()
            end
            HA:RefreshSettingsRows()
        end)
        bSave:SetPoint("TOPLEFT", row, "TOPLEFT", w + 8, -34)
        row._fit = function()
            row:SetWidth(RW)
            local bw = (RW - 8) / 2
            for i, b in ipairs({ bPicker, bPeek, bFocus, bSave }) do
                b:SetWidth(bw)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", row, "TOPLEFT", ((i - 1) % 2) * (bw + 8), i > 2 and -34 or -2)
            end
        end
        settingsRefreshers[#settingsRefreshers + 1] = function()
            bFocus._label:SetText(HA:FocusActive() and L["QUICKMENU_FOCUS_OFF"] or L["CFG_FOCUS"])
        end
    end

    c = NewCard(pOverview, L["CFG_OV_OPTIONS"])
    do
        local row = BaseRow(c, "Frame", 38)
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", row, "LEFT", 12, 0)
        fs:SetWidth(RW - 24 - 140)
        fs:SetJustifyH("LEFT")
        ovSummary = fs
        local b = CreateStyledButton(row, 130, 24, L["CFG_RESET_SETTINGS"], ConfirmResetOptions)
        b:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row._fit = function()
            row:SetWidth(RW)
            fs:SetWidth(RW - 24 - 140)
        end

        local row2 = BaseRow(c, "Frame", 22)
        local cl = row2:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cl:SetPoint("LEFT", row2, "LEFT", 12, 0)
        cl:SetWidth(RW - 24)
        cl:SetJustifyH("LEFT")
        cl:SetTextColor(0.45, 0.45, 0.5)
        cl:SetText(L["CFG_OV_CLIENT"]:format("|cff" .. edColor .. edName .. "|r",
            tostring(clientVersion or "?"), tostring(HA.version or "?")))
        row2._fit = function()
            row2:SetWidth(RW)
            cl:SetWidth(RW - 24)
        end
    end

    ---------------------------------------------------------------------
    -- General
    ---------------------------------------------------------------------
    c = NewCard(pGeneral, L["CFG_SEC_BUTTONS"])
    AddToggle(c, L["CFG_MINIMAP_BTN"], L["CFG_MINIMAP_BTN_TT"],
        function() return HA:GetSetting("showMinimap") end,
        function()
            local val = not HA:GetSetting("showMinimap")
            HA:SetSetting("showMinimap", val)
            if val then HA:ShowMinimapButton() else HA:HideMinimapButton() end
        end, D.showMinimap)

    AddToggle(c, L["CFG_FLOATING_BTN"], L["CFG_FLOATING_BTN_TT"],
        function() return HA:GetSetting("showFloatingBtn") ~= false end,
        function()
            local val = not (HA:GetSetting("showFloatingBtn") ~= false)
            HA:SetSetting("showFloatingBtn", val)
            if val then HA:ShowFloatingButton() else HA:HideFloatingButton() end
        end, D.showFloatingBtn)

    c = NewCard(pGeneral, L["CFG_SEC_BEHAVIOR"])
    AddToggle(c, L["CFG_LOCK_MODE"], L["CFG_LOCK_MODE_TT"],
        function() return HA:GetSetting("locked") end,
        function() HA:SetSetting("locked", not HA:GetSetting("locked")) end, D.locked)

    AddToggle(c, L["CFG_CHAT_FEEDBACK"], L["CFG_CHAT_FEEDBACK_TT"],
        function() return HA:GetSetting("chatEnabled") end,
        function() HA:SetSetting("chatEnabled", not HA:GetSetting("chatEnabled")) end, D.chatEnabled)

    AddToggle(c, L["CFG_SHOW_LOAD_MSG"], L["CFG_SHOW_LOAD_MSG_TT"],
        function() return HA:GetSetting("showLoadMessage") ~= false end,
        function() HA:SetSetting("showLoadMessage", not (HA:GetSetting("showLoadMessage") ~= false)) end, D.showLoadMessage)

    c = NewCard(pGeneral, L["CFG_SEC_PICKER"])
    -- Same switch as the mode button inside the picker; default is the grid
    AddToggle(c, L["CFG_PICKER_GRID"], L["CFG_PICKER_GRID_TT"],
        function() return HA:GetSetting("pickerGrid") ~= false end,
        function() HA:SetSetting("pickerGrid", not (HA:GetSetting("pickerGrid") ~= false)) end, D.pickerGrid)

    -- Same switch as the one above the frame list
    AddToggle(c, L["CFG_HIGHLIGHT_ENABLED"], L["CFG_HIGHLIGHT_ENABLED_TT"],
        function() return HA:GetSetting("highlightEnabled") ~= false end,
        function()
            local val = not (HA:GetSetting("highlightEnabled") ~= false)
            HA:SetSetting("highlightEnabled", val)
            if not val then HA:UnhighlightFrame() end
        end, D.highlightEnabled)

    ---------------------------------------------------------------------
    -- Look & feel
    ---------------------------------------------------------------------
    c = NewCard(pLook, L["CFG_SEC_ANIMATION"])
    AddToggle(c, L["CFG_FADE_ANIM"], L["CFG_FADE_ANIM_TT"],
        function() return HA:GetSetting("fadeEnabled") end,
        function() HA:SetSetting("fadeEnabled", not HA:GetSetting("fadeEnabled")) end, D.fadeEnabled)

    -- Only means something while the fade is on; shown in tenths of a second
    AddSlider(c, L["CFG_FADE_TIME"], L["CFG_FADE_TIME_TT"], {
        key = "fadeDuration", min = 1, max = 15, step = 1, indent = 16,
        isActive = function() return HA:GetSetting("fadeEnabled") end,
        toShown = function(s) return s * 10 end,
        toStored = function(v) return v / 10 end,
        fmt = function(v) return L["CFG_SECONDS"]:format(v / 10) end,
    })

    c = NewCard(pLook, L["CFG_SEC_MOUSEOVER"])
    AddToggle(c, L["CFG_MOUSEOVER_REVEAL"], L["CFG_MOUSEOVER_REVEAL_TT"],
        function() return HA:GetSetting("mouseoverReveal") end,
        function()
            HA:SetSetting("mouseoverReveal", not HA:GetSetting("mouseoverReveal"))
            HA:ApplyMouseoverRevealMode()
        end, D.mouseoverReveal)

    -- Only means something while mouseover reveal is on
    AddPercentSlider(c, L["CFG_MOUSEOVER_ALPHA"], L["CFG_MOUSEOVER_ALPHA_TT"], "mouseoverAlpha",
        function() return HA:GetSetting("mouseoverReveal") end, 16,
        function()
            -- Drop the hover cache so the next tick applies the new value
            if HA._mouseoverHovered then wipe(HA._mouseoverHovered) end
        end)

    -- Only clients that ship Edit Mode (Retail, WoW Forever) have anything to reveal
    if EditModeManagerFrame then
        c = NewCard(pLook, L["CFG_SEC_EDITMODE"])
        AddToggle(c, L["CFG_EDITMODE_REVEAL"], L["CFG_EDITMODE_REVEAL_TT"],
            function() return HA:GetSetting("editModeReveal") end,
            function() HA:SetSetting("editModeReveal", not HA:GetSetting("editModeReveal")) end, D.editModeReveal)
    end

    -- This window: its size, and a way back when it got lost or too big
    c = NewCard(pLook, L["CFG_SEC_WINDOW"])
    AddSlider(c, L["CFG_WINDOW_SCALE"], L["CFG_WINDOW_SCALE_TT"], {
        key = "windowScale", min = 70, max = 125, step = 5,
        toShown = function(s) return s * 100 end,
        toStored = function(v) return v / 100 end,
        fmt = function(v) return v .. "%" end,
        -- applied when the mouse lets go: rescaling the window under a
        -- dragged slider would move the slider away from the cursor
        onRelease = function() HA:ApplyWindowScale() end,
    })
    AddActionRow(c, L["CFG_WINDOW_RESET"], L["CFG_WINDOW_RESET_TT"], {
        { text = L["CFG_WINDOW_RESET_BTN"], width = 100, onClick = function()
            HA:ResetWindow()
            HA:RefreshSettingsRows()
        end },
    })

    ---------------------------------------------------------------------
    -- Keys
    ---------------------------------------------------------------------
    c = NewCard(pKeys, L["CFG_SEC_SHORTCUTS"])
    AddKeybind(c, L["CFG_KEY_UNDO"],   L["CFG_KEY_UNDO_TT"],   "keybindUndo")
    AddKeybind(c, L["CFG_KEY_REDO"],   L["CFG_KEY_REDO_TT"],   "keybindRedo")
    AddKeybind(c, L["CFG_KEY_PICKER"], L["CFG_KEY_PICKER_TT"], "keybindPicker")

    ---------------------------------------------------------------------
    -- Automatic profiles (one profile per situation)
    ---------------------------------------------------------------------
    c = NewCard(pAuto, L["CFG_SEC_SITUATIONS"])
    AddNote(c, "|cffffcc66" .. L["CFG_AUTO_NO_PROFILES"] .. "|r",
        function() return next(HA.db.profiles or {}) == nil end,
        L["CFG_OPEN_PROFILES"], function() HA:SelectTab(2) end)
    for _, ctx in ipairs(HA.AUTO_PROFILE_CONTEXTS) do
        local key = strupper(ctx)
        AddProfileCycle(c, L["AUTO_CTX_" .. key], L["AUTO_CTX_" .. key .. "_TT"], ctx)
    end

    -- one profile per specialization (only on clients that have them)
    local specs = HA:GetSpecList()
    if #specs > 0 then
        c = NewCard(pAuto, L["CFG_SEC_SPECS"])
        for _, spec in ipairs(specs) do
            local id = spec.id
            local label = (spec.icon and ("|T" .. tostring(spec.icon) .. ":16:16:0:0|t ") or "") .. spec.name
            AddProfileCycle(c, label, L["CFG_AUTO_SPEC_TT"], nil,
                function() return HA:GetSpecAutoProfile(id) end,
                -- like the situation rows: takes effect at the next spec
                -- change or zone change, not while clicking through profiles
                function(name) HA:SetSpecAutoProfile(id, name) end)
        end
    end

    c = NewCard(pAuto, L["CFG_SEC_CHARACTERS"])
    AddToggle(c, L["CFG_AUTO_PER_CHAR"], L["CFG_AUTO_PER_CHAR_TT"],
        function() return HA.db.autoPerCharacter == true end,
        function()
            HA.db.autoPerCharacter = not HA.db.autoPerCharacter
            HA._lastAutoContext = nil      -- the new set decides for the current situation
        end, false)

    ---------------------------------------------------------------------
    -- Reduce clutter
    ---------------------------------------------------------------------
    c = NewCard(pClutter, L["CFG_SEC_POPUPS"])
    AddToggle(c, L["CFG_HIDE_RAID_TOOLTIP"], L["CFG_HIDE_RAID_TOOLTIP_TT"],
        function() return HA:GetSetting("hideRaidTooltip") end,
        function() HA:SetSetting("hideRaidTooltip", not HA:GetSetting("hideRaidTooltip")) end, D.hideRaidTooltip)

    AddToggle(c, L["CFG_HIDE_HELPTIPS"], L["CFG_HIDE_HELPTIPS_TT"],
        function() return HA:GetSetting("hideHelpTips") end,
        function()
            local on = not HA:GetSetting("hideHelpTips")
            HA:SetSetting("hideHelpTips", on)
            if on then HA:HideAllHelpTips() end
        end, D.hideHelpTips)

    c = NewCard(pClutter, L["CFG_SEC_CHAT"])
    AddToggle(c, L["CFG_HIDE_LOGIN_MSG"], L["CFG_HIDE_LOGIN_MSG_TT"],
        function() return HA:GetSetting("hideLoginMsg") end,
        function() HA:SetSetting("hideLoginMsg", not HA:GetSetting("hideLoginMsg")) end, D.hideLoginMsg)

    c = NewCard(pClutter, L["CFG_SEC_NAMEPLATES"])
    AddToggle(c, L["CFG_HIDE_NAMEPLATE_AURAS"], L["CFG_HIDE_NAMEPLATE_AURAS_TT"],
        function() return HA:GetSetting("hideNameplateAuras") end,
        function()
            HA:SetSetting("hideNameplateAuras", not HA:GetSetting("hideNameplateAuras"))
            HA:RefreshNameplateAuras()   -- apply to nameplates already on screen
        end, D.hideNameplateAuras)

    ---------------------------------------------------------------------
    -- Safety: peek, focus mode, safety copies (the same things /hide peek,
    -- /hide focus, /hide backup and /hide rollback do)
    ---------------------------------------------------------------------
    c = NewCard(pSafety, L["CFG_SEC_TRY"])
    AddActionRow(c, L["CFG_PEEK"], L["CFG_PEEK_TT"], {
        { text = L["CFG_PEEK_BTN"], width = 100, onClick = function() HA:Peek() end },
    })

    -- Focus mode: hide everything except the favorites; the same button restores it
    do
        local _, focusButtons = AddActionRow(c, L["CFG_FOCUS"], L["CFG_FOCUS_TT"], {
            { text = "", width = 100, onClick = function()
                HA:ToggleFocus()
                HA:RefreshSettingsRows()
            end },
        })
        local function RefreshFocus()
            focusButtons[1]._label:SetText(HA:FocusActive() and L["CFG_FOCUS_BTN_OFF"] or L["CFG_FOCUS_BTN_ON"])
        end
        RefreshFocus()
        settingsRefreshers[#settingsRefreshers + 1] = RefreshFocus
    end

    c = NewCard(pSafety, L["CFG_SEC_COPIES"])
    AddActionRow(c, L["CFG_BACKUP_NOW"], L["CFG_BACKUP_NOW_TT"], {
        { text = L["CFG_BACKUP_BTN"], width = 100, onClick = function()
            if HA:CreateBackup("manual") then
                HA:Print(L["BACKUP_CREATED"])
            else
                HA:FeedbackNoFramesHidden()
            end
            HA:RefreshSettingsRows()
        end },
    })

    -- Roll back: every stored copy is its own line with a Restore button
    do
        local function count() return #(HA.db.backups or {}) end
        local listSearch = strlower(L["CFG_ROLLBACK"] .. " " .. L["CFG_ROLLBACK_BTN"] .. " " .. L["CFG_ROLLBACK_LIST_TT"])

        local head = NewRow(c, L["CFG_ROLLBACK"], L["CFG_ROLLBACK_LIST_TT"], 10, 40)
        head._sep:Hide()
        head._sep = false

        local empty = BaseRow(c, "Frame", 30, 16)
        local emptyFs = empty:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        emptyFs:SetPoint("LEFT", empty, "LEFT", 12, 0)
        emptyFs:SetText("|cff666670" .. L["CFG_ROLLBACK_NONE"] .. "|r")
        empty._visibleFn = function() return count() == 0 end
        empty._search = listSearch

        for i = 1, (HA.MAX_BACKUPS or 5) do
            local row = BaseRow(c, "Button", 30, 16)
            AddHover(row)
            local guide = row:CreateTexture(nil, "ARTWORK")
            guide:SetWidth(2)
            guide:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -4)
            guide:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 4)
            guide:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, i == 1 and 0.8 or 0.3)

            local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", row, "LEFT", 12, 0)
            fs:SetWidth(RW - 16 - 24 - 96)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            row._fit = function()
                row:SetWidth(RW - row._indent)
                fs:SetWidth(RW - 16 - 24 - 96)
            end

            local b = CreateStyledButton(row, 86, 22, L["CFG_ROLLBACK_BTN"], function()
                HA:RestoreBackup(i)
                HA:RefreshSettingsRows()
            end)
            b:SetPoint("RIGHT", row, "RIGHT", -10, 0)

            row._visibleFn = function() return i <= count() end
            row._search = listSearch
            settingsRefreshers[#settingsRefreshers + 1] = function()
                fs:SetText(HA:DescribeBackup(i) or "")
            end
        end
    end

    ---------------------------------------------------------------------
    -- Sidebar entries (a line between the overview and the option pages)
    ---------------------------------------------------------------------
    for i, page in ipairs(pages) do
        AddNavItem(page, -36 - (i - 1) * 27 - (i > 1 and 7 or 0))
    end
    do
        local sepLine = nav:CreateTexture(nil, "ARTWORK")
        sepLine:SetHeight(1)
        sepLine:SetPoint("TOPLEFT", nav, "TOPLEFT", 10, -36 - 27 - 3)
        sepLine:SetPoint("TOPRIGHT", nav, "TOPRIGHT", -10, -36 - 27 - 3)
        sepLine:SetColorTexture(0.22, 0.22, 0.26, 0.8)
    end

    ---------------------------------------------------------------------
    -- Changed-from-default bookkeeping
    ---------------------------------------------------------------------
    UpdateModifiedCount = function()
        wipe(pageModified)
        local n = 0
        for _, row in ipairs(modifiedRows) do
            local isMod = row._isModified() and true or false
            if row._dot then
                if isMod then row._dot:Show() else row._dot:Hide() end
            end
            if isMod then
                n = n + 1
                pageModified[row._page] = (pageModified[row._page] or 0) + 1
            end
        end
        footer:SetText(L["CFG_HINT"]
            .. (n > 0 and ("   |cffffcc00" .. L["CFG_CHANGED"]:format(n) .. "|r") or ""))
        for _, item in ipairs(navItems) do
            local k = pageModified[item.id] or 0
            item._badge:SetText(k > 0 and tostring(k) or "")
        end
        if ovSummary then
            ovSummary:SetText(n > 0 and ("|cffffcc00" .. L["CFG_OV_CHANGED"]:format(n) .. "|r")
                or L["CFG_OV_DEFAULTS"])
        end
        if searchText == "" and (pageModified[activePage] or 0) > 0 then
            pageReset:Show()
        else
            pageReset:Hide()
        end
    end

    ---------------------------------------------------------------------
    -- Layout: the selected page, or every match while searching
    ---------------------------------------------------------------------
    Layout = function()
        local needle = strlower(searchText)
        local searching = needle ~= ""
        local page = pageById[activePage] or pages[1]

        -- which rows go where
        local found = 0
        for _, card in ipairs(cards) do
            local list = card._matches
            wipe(list)
            for _, row in ipairs(card._rows) do row:Hide() end
            if searching then
                if not card.page.noSearch then
                    local cardHit = strfind(card._lsearch, needle, 1, true) ~= nil
                    for _, row in ipairs(card._rows) do
                        if row._search and (not row._visibleFn or row._visibleFn())
                           and (cardHit or strfind(row._search, needle, 1, true)) then
                            list[#list + 1] = row
                            found = found + 1
                        end
                    end
                end
            elseif card.page == page then
                for _, row in ipairs(card._rows) do
                    if not row._visibleFn or row._visibleFn() then list[#list + 1] = row end
                end
            end
        end

        -- header
        if searching then
            hIcon:SetTexture(SEARCH_PAGE_ICON)
            hTitle:SetText(L["CFG_SEARCH_RESULTS"])
            hSub:SetText(L["CFG_SEARCH_COUNT"]:format(found, searchText))
        else
            hIcon:SetTexture(page.icon)
            hTitle:SetText(page.title)
            hSub:SetText(page.desc)
        end
        local sh = hSub:GetStringHeight()
        if not sh or sh < 10 then sh = 12 end
        local headH = math.max(46, 2 + 18 + 4 + sh + 10)
        header:SetHeight(headH)
        local top = -(headH + 10)

        -- cards
        for _, card in ipairs(cards) do
            local list = card._matches
            if #list == 0 then
                card:Hide()
            else
                if searching then
                    card._titleFs:SetText("|cff8a8a96" .. card.page.nav .. "  /  |r" .. ACCENT_HEX .. card._title .. "|r")
                else
                    card._titleFs:SetText(ACCENT_HEX .. card._title .. "|r")
                end
                local inner = 26
                for i, row in ipairs(list) do
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", card, "TOPLEFT", 10 + row._indent, -inner)
                    row:Show()
                    if row._sep then
                        if i < #list then row._sep:Show() else row._sep:Hide() end
                    end
                    inner = inner + row._h
                end
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, top)
                card:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, top)
                card:SetHeight(inner + 6)
                card:Show()
                top = top - (inner + 6) - 10
            end
        end

        if searching and found == 0 then
            noMatch:ClearAllPoints()
            noMatch:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, top - 4)
            noMatch:Show()
            top = top - 34
        else
            noMatch:Hide()
        end

        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, top + 2)
        top = top - 22
        parent:SetHeight(math.abs(top) + 6)
    end

    SelectPage = function(id)
        if not pageById[id] then id = pages[1].id end
        activePage = id
        UIState().settingsCat = id
        if searchText ~= "" then
            searchText = ""
            searchEdit:SetText("")
            searchEdit:ClearFocus()
            searchHint:Show()
            clearBtn:Hide()
        end
        RestyleNav()
        UpdateModifiedCount()
        Layout()
        tc.scroll:SetVerticalScroll(0)
    end

    -- A wider (or narrower again) window: the page, its header and every
    -- row follow, texts re-wrap, then the page is laid out again.
    local function Resize(newPw)
        if type(newPw) ~= "number" or newPw < 200 or math.abs(newPw - pw) < 1 then return end
        pw = newPw
        RW = pw - 20
        parent:SetWidth(pw)
        hTitle:SetWidth(pw - 48 - 120)
        hSub:SetWidth(pw - 48 - 8)
        footer:SetWidth(pw - 8)
        for _, card in ipairs(cards) do
            for _, row in ipairs(card._rows) do row._fit() end
        end
        Layout()
    end
    HA._ResizeSettingsPage = Resize         -- for the tests
    tc.scroll:HookScript("OnSizeChanged", function(_, w)
        if type(w) == "number" then Resize(w - 8) end
    end)

    -- come back to the page used last time (if it still exists; the old
    -- "all" category of the previous layout opens the overview)
    local saved = UIState().settingsCat
    if type(saved) == "string" and pageById[saved] then activePage = saved end

    settingsRefreshers[#settingsRefreshers + 1] = UpdateModifiedCount
    settingsRefreshers[#settingsRefreshers + 1] = Layout
    RestyleNav()
    UpdateModifiedCount()
    Layout()
end

---------------------------------------------------------------------------
-- BUILD: Tab 1 - Frames
--
-- Sidebar on the left: search, the views (all frames, hidden, favorites,
-- recently hidden, own frames) and one entry per category, each with a
-- count of what is hidden in it; "Show All" and "Reset All" at the bottom.
-- The page on the right shows the chosen view as cards of rows. A search
-- looks through every category (only through hidden entries while the
-- "Hidden" view is selected).
---------------------------------------------------------------------------
local framesView = "all"   -- "all" | "hidden" | "fav" | "recent" | "custom" | "sec:<English label>"
local framesNav = { fixed = {}, sections = {} }

local FRAMES_VIEW_ICONS = {
    all    = "Interface\\Icons\\INV_Misc_Eye_02",
    hidden = "Interface\\Icons\\Spell_Nature_Invisibilty",
    fav    = "Interface\\Icons\\Spell_Holy_HolyBolt",
    recent = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    custom = "Interface\\Icons\\INV_Misc_Note_01",
}

local function FramesUIState()
    local db = HA.db
    if type(db.ui) ~= "table" then db.ui = {} end
    return db.ui
end

local function SetFramesView(view)
    framesView = view
    FramesUIState().framesView = view
    -- picking a view ends a search
    if searchFilter ~= "" and searchBox then
        searchFilter = ""
        searchBox:SetText("")
        searchBox:ClearFocus()
        if searchIcon then searchIcon:Show() end
        if framesNav.clear then framesNav.clear:Hide() end
    end
    local tc = tabContents[1]
    if tc and tc.scroll then tc.scroll:SetVerticalScroll(0) end
    HA:DoRefreshFrameList()
end

local function UpdateFramesNavThumb()
    local list, child, thumb = framesNav.list, framesNav.child, framesNav.thumb
    if not list then return end
    local viewH, fullH = list:GetHeight() or 0, child:GetHeight() or 0
    if fullH <= viewH + 1 or viewH <= 0 then
        thumb:Hide()
        return
    end
    local h = math.max(16, viewH * viewH / fullH)
    local maxScroll = fullH - viewH
    -- the list can get shorter (fewer categories) while scrolled down
    local cur = list:GetVerticalScroll() or 0
    if cur > maxScroll then
        cur = maxScroll
        list:SetVerticalScroll(cur)
    end
    local pos = cur / maxScroll
    thumb:ClearAllPoints()
    thumb:SetHeight(h)
    thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", 3, -pos * (viewH - h))
    thumb:Show()
end

local function BuildFramesTab(parent)
    local L = HA.L
    local tc = tabContents[1]
    MakeRoomForSidebar(1)
    tc.listParent = parent
    local pw = parent:GetWidth()
    -- a wider window gives the list more room: the cards stretch at once,
    -- the rows follow when the resize ends (the grip refreshes the list)
    tc.scroll:HookScript("OnSizeChanged", function(_, w)
        if type(w) == "number" and w > 200 then parent:SetWidth(w - 8) end
    end)

    local saved = FramesUIState().framesView
    if type(saved) == "string" then framesView = saved end

    ---------------------------------------------------------------------
    -- Sidebar
    ---------------------------------------------------------------------
    local nav = CreateSidebar()
    tc.nav = nav

    local searchBg = CreateFrame("Frame", nil, nav, "BackdropTemplate")
    searchBg:SetHeight(24)
    searchBg:SetPoint("TOPLEFT", nav, "TOPLEFT", 6, -6)
    searchBg:SetPoint("TOPRIGHT", nav, "TOPRIGHT", -6, -6)
    searchBg:SetBackdrop(BD_SEARCH)
    searchBg:SetBackdropColor(0.035, 0.035, 0.05, 0.95)
    searchBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)

    local sIcon = searchBg:CreateTexture(nil, "OVERLAY")
    sIcon:SetSize(12, 12)
    sIcon:SetPoint("LEFT", searchBg, "LEFT", 7, 0)
    sIcon:SetTexture(SEARCH_BOX_ICON)
    sIcon:SetVertexColor(0.6, 0.6, 0.65)

    local clearBtn = CreateFrame("Button", nil, searchBg)
    clearBtn:SetSize(16, 16)
    clearBtn:SetPoint("RIGHT", searchBg, "RIGHT", -4, 0)
    local clearFs = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    clearFs:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    clearFs:SetText("x")
    clearFs:SetTextColor(0.6, 0.6, 0.65)
    clearBtn:SetScript("OnEnter", function() clearFs:SetTextColor(1, 1, 1) end)
    clearBtn:SetScript("OnLeave", function() clearFs:SetTextColor(0.6, 0.6, 0.65) end)
    clearBtn:Hide()
    framesNav.clear = clearBtn

    -- the placeholder; kept in the old upvalue so other code can find it
    searchIcon = searchBg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    searchIcon:SetPoint("LEFT", sIcon, "RIGHT", 4, 0)
    searchIcon:SetPoint("RIGHT", searchBg, "RIGHT", -6, 0)
    searchIcon:SetJustifyH("LEFT")
    searchIcon:SetWordWrap(false)
    searchIcon:SetText("|cff555560" .. L["SEARCH_PLACEHOLDER"] .. "|r")

    -- named: Ctrl+F in the window focuses it
    searchBox = CreateFrame("EditBox", "HideAnythingSearchBox", searchBg)
    searchBox:SetHeight(20)
    searchBox:SetPoint("LEFT", sIcon, "RIGHT", 4, 0)
    searchBox:SetPoint("RIGHT", clearBtn, "LEFT", -2, 0)
    searchBox:SetFontObject(GameFontHighlightSmall)
    searchBox:SetAutoFocus(false)
    searchBox:SetMaxLetters(50)
    searchBox:SetTextColor(0.92, 0.92, 0.96)

    searchBox:SetScript("OnTextChanged", function(self)
        searchFilter = strtrim(self:GetText() or "")
        if searchFilter ~= "" then
            searchIcon:Hide()
            clearBtn:Show()
        else
            searchIcon:Show()
            clearBtn:Hide()
        end
        if self.refreshTimer then self.refreshTimer:Cancel() end
        self.refreshTimer = C_Timer.NewTimer(0.2, function()
            if tc.scroll then tc.scroll:SetVerticalScroll(0) end
            HA:RefreshFrameList()
        end)
    end)
    local function ClearSearch()
        searchBox:SetText("")
        searchBox:ClearFocus()
        searchFilter = ""
        searchIcon:Show()
        clearBtn:Hide()
        HA:RefreshFrameList()
    end
    searchBox:SetScript("OnEscapePressed", ClearSearch)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    searchBox:SetScript("OnEditFocusGained", function()
        searchBg:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.7)
    end)
    searchBox:SetScript("OnEditFocusLost", function()
        searchBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)
    end)
    clearBtn:SetScript("OnClick", ClearSearch)

    -- scrolling list of views and categories (mouse wheel; thin bar shows where)
    local list = CreateFrame("ScrollFrame", nil, nav)
    list:SetPoint("TOPLEFT", nav, "TOPLEFT", 4, -36)
    list:SetPoint("BOTTOMRIGHT", nav, "BOTTOMRIGHT", -6, 64)
    local child = CreateFrame("Frame", nil, list)
    child:SetWidth(NAV_W - 10)
    child:SetHeight(1)
    list:SetScrollChild(child)
    local thumb = nav:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(2)
    thumb:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.5)
    thumb:Hide()
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, (child:GetHeight() or 0) - (self:GetHeight() or 0))
        local v = (self:GetVerticalScroll() or 0) - delta * 50
        if v < 0 then v = 0 elseif v > maxScroll then v = maxScroll end
        self:SetVerticalScroll(v)
        UpdateFramesNavThumb()
    end)
    framesNav.list, framesNav.child, framesNav.thumb = list, child, thumb

    local fixed = {
        { "all",    L["FR_NAV_ALL"] },
        { "hidden", L["FR_NAV_HIDDEN"] },
        { "fav",    L["UI_FAVORITES"] },
        { "recent", L["FR_NAV_RECENT"] },
        { "custom", L["FR_NAV_CUSTOM"] },
    }
    for _, def in ipairs(fixed) do
        local item = CreateNavItem(child)
        item.id = def[1]
        item._icon:SetTexture(FRAMES_VIEW_ICONS[def[1]])
        item._label:SetText(def[2])
        item:SetScript("OnClick", function(self) SetFramesView(self.id) end)
        framesNav.fixed[#framesNav.fixed + 1] = item
    end
    local sepLine = child:CreateTexture(nil, "ARTWORK")
    sepLine:SetHeight(1)
    sepLine:SetColorTexture(0.22, 0.22, 0.26, 0.8)
    framesNav.sep = sepLine

    -- bottom: the two actions on everything
    local resetBtn = CreateStyledButton(nav, NAV_W - 12, 22, L["UI_BTN_RESET"], function()
        StaticPopup_Show("HIDEANYTHING_CONFIRM_RESET")
    end)
    resetBtn:SetPoint("BOTTOM", nav, "BOTTOM", 0, 6)
    StyleDanger(resetBtn)
    local showAllBtn = CreateStyledButton(nav, NAV_W - 12, 22, L["UI_BTN_SHOW_ALL"], function()
        HA:ShowAllFrames(true)   -- the panel may restore frames even when locked
    end)
    showAllBtn:SetPoint("BOTTOM", resetBtn, "TOP", 0, 6)

    ---------------------------------------------------------------------
    -- Page header with the frame picker and the highlight switch
    ---------------------------------------------------------------------
    local header = CreatePageHeader(parent, pw, 160)
    tc.header = header

    local hlBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
    hlBtn:SetSize(26, 22)
    hlBtn:SetPoint("TOPRIGHT", header, "TOPRIGHT", -2, -2)
    hlBtn:SetBackdrop(BD_TOGGLE)
    local hlText = hlBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hlText:SetPoint("CENTER", 0, 0)
    hlText:SetText("@")
    hlBtn._text = hlText
    hlBtn:SetScript("OnClick", function()
        HA:SetSetting("highlightEnabled", not HA:GetSetting("highlightEnabled"))
        if not HA:GetSetting("highlightEnabled") then HA:UnhighlightFrame() end
        HA:RefreshFrameList()
        HA:RefreshSettingsRows()
    end)
    hlBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L["CFG_HIGHLIGHT_ENABLED"], ACCENT_R, ACCENT_G, ACCENT_B)
        GameTooltip:AddLine(L["CFG_HIGHLIGHT_ENABLED_TT"], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hlBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tc.hlBtn = hlBtn

    local pickBtn = CreateStyledButton(header, 94, 22, "", function()
        -- the picker needs the screen; in combat it refuses, so keep the window then
        if not InCombatLockdown() then panel:Hide() end
        HA:ToggleFramePicker()
    end)
    -- grows with its text ("Sélecteur de cadre" needs more than 94 px)
    pickBtn._label:SetText(L["CFG_OV_PICKER"])
    local need = pickBtn._label:GetStringWidth()
    if type(need) == "number" and need + 22 > 94 then pickBtn:SetWidth(math.ceil(need + 22)) end
    pickBtn:SetPoint("RIGHT", hlBtn, "LEFT", -6, 0)
end

-- Sidebar: fixed views, then one entry per category; counts on the right
local function SyncFramesNav(sections, counts)
    local child = framesNav.child
    if not child then return end
    local searching = searchFilter ~= ""
    local y = 0
    local function place(item)
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", child, "TOPLEFT", 0, y)
        item:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, y)
        item:Show()
        y = y - 25
    end
    local function badge(item, n, orange)
        if n and n > 0 then
            item._badge:SetText(tostring(n))
            if orange then item._badge:SetTextColor(1, 0.55, 0.1) else item._badge:SetTextColor(0.5, 0.5, 0.56) end
        else
            item._badge:SetText("")
        end
    end

    for _, item in ipairs(framesNav.fixed) do
        place(item)
        if item.id == "hidden" then badge(item, counts.hidden, true)
        elseif item.id == "fav" then badge(item, counts.fav)
        elseif item.id == "recent" then badge(item, counts.recent)
        elseif item.id == "custom" then badge(item, counts.custom)
        else badge(item, counts.all) end
        -- while searching, only the "Hidden" view stays lit (it narrows the search)
        item:_SetActive(item.id == framesView and (not searching or item.id == "hidden"))
    end

    y = y - 4
    framesNav.sep:ClearAllPoints()
    framesNav.sep:SetPoint("TOPLEFT", child, "TOPLEFT", 6, y)
    framesNav.sep:SetPoint("TOPRIGHT", child, "TOPRIGHT", -6, y)
    y = y - 5

    for i, sec in ipairs(sections) do
        local item = framesNav.sections[i]
        if not item then
            item = CreateNavItem(child)
            item:SetScript("OnClick", function(self) SetFramesView(self.id) end)
            framesNav.sections[i] = item
        end
        item.id = "sec:" .. sec.key
        item._icon:SetTexture(sec.icon)
        item._label:SetText(sec.label)
        place(item)
        badge(item, sec.hidden, true)
        item:_SetActive(not searching and item.id == framesView)
    end
    for i = #sections + 1, #framesNav.sections do framesNav.sections[i]:Hide() end

    child:SetHeight(-y + 4)
    UpdateFramesNavThumb()
end

function HA:RefreshFrameList()
    -- Debounce: coalesce rapid calls
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(REFRESH_THROTTLE, function()
        refreshPending = false
        HA:DoRefreshFrameList()
    end)
end

function HA:DoRefreshFrameList()
    local L = self.L
    local tc = tabContents[1]
    if not tc or not tc.listParent then return end

    local parent = tc.listParent
    local pw = parent:GetWidth()            -- constant within a pass
    local RW = pw - 20                      -- row width inside a card
    local W_FRAME = RW - 12 - 184           -- label width next to the frame controls
    local W_SWITCH = RW - 12 - 64           -- label width next to a switch only

    -- Release pooled objects
    ReleaseAllRows()
    ReleaseAllMisc()
    ReleaseAllFonts()
    ReleaseAllTextures()
    ReleaseAllCards()
    if tc.customInputRow then tc.customInputRow:Hide() end

    local catalog = self.FRAME_CATALOG
    local needle = strlower(searchFilter or "")
    local searching = needle ~= ""
    showHiddenOnly = (framesView == "hidden")
    local hlEnabled = self:GetSetting("highlightEnabled")

    ---------------------------------------------------------------------
    -- 1) Categories: what each one holds here, and what of it is hidden
    ---------------------------------------------------------------------
    local sections, byKey = {}, {}
    local byId = {}                         -- frame / cvar / texture / group -> entry
    local totalEntries, totalHidden = 0, 0
    local cur
    for _, entry in ipairs(catalog) do
        if entry.section then
            local key = entry.label or "?"
            cur = byKey[key]
            if not cur then
                cur = { key = key, label = self:GetCatalogLabel(entry) or key,
                        icon = SECTION_ICONS[key] or SECTION_ICON_FALLBACK, entries = {}, hidden = 0 }
                sections[#sections + 1] = cur
                byKey[key] = cur
            end
        elseif cur and self:IsEntryAvailable(entry) then
            cur.entries[#cur.entries + 1] = entry
            totalEntries = totalEntries + 1
            local id = entry.name or entry.cvar or entry.texture or entry.group
            if id and not byId[id] then byId[id] = entry end
            if IsEntryHidden(entry) then
                cur.hidden = cur.hidden + 1
                totalHidden = totalHidden + 1
            end
        end
    end
    local shown = {}
    for _, sec in ipairs(sections) do
        if #sec.entries > 0 then shown[#shown + 1] = sec end
    end

    -- hidden things that are not in the list (hidden by name, other addons)
    local others = {}
    local catalogNames, catalogTextures = {}, {}
    for _, entry in ipairs(catalog) do
        if entry.name then catalogNames[entry.name] = true end
        if entry.texture then catalogTextures[entry.texture] = true end
    end
    for name in pairs(self.db.hiddenFrames) do
        if not catalogNames[name] then others[#others + 1] = { name = name } end
    end
    if self.db.hiddenTextures then
        for name in pairs(self.db.hiddenTextures) do
            if not catalogTextures[name] then others[#others + 1] = { name = name, texture = true } end
        end
    end
    table.sort(others, function(a, b) return strlower(a.name) < strlower(b.name) end)

    local favNames = self:GetFavorites()
    local recent = self.GetRecentlyHidden and self:GetRecentlyHidden() or {}
    local customCount = 0
    for _ in pairs(self.db.customFrames or {}) do customCount = customCount + 1 end

    -- a category view whose category is gone falls back to all frames
    local view = framesView
    if view:sub(1, 4) == "sec:" and not (byKey[view:sub(5)] and #byKey[view:sub(5)].entries > 0) then
        view = "all"
    end

    -- "Custom Frames" has its own view ("Own frames"), so no second entry for it
    local navSections = {}
    for _, sec in ipairs(shown) do
        if sec.key ~= "Custom Frames" then navSections[#navSections + 1] = sec end
    end
    SyncFramesNav(navSections, {
        all = totalEntries, hidden = totalHidden + #others, fav = #favNames,
        recent = #recent, custom = customCount,
    })

    ---------------------------------------------------------------------
    -- 2) What the page shows: a list of blocks
    ---------------------------------------------------------------------
    local blocks = {}
    local function sectionBlock(sec, list, foldable, noTitle)
        blocks[#blocks + 1] = { kind = "entries", sec = sec, list = list, foldable = foldable, noTitle = noTitle }
    end
    local iconPath, titleText, descText

    if searching then
        local found = 0
        for _, sec in ipairs(shown) do
            local list = {}
            for _, entry in ipairs(sec.entries) do
                if MatchesFilter(entry, searchFilter) and (not showHiddenOnly or IsEntryHidden(entry)) then
                    list[#list + 1] = entry
                end
            end
            if #list > 0 then
                found = found + #list
                sectionBlock(sec, list, false)
            end
        end
        if found == 0 then blocks[#blocks + 1] = { kind = "empty", text = L["FR_NO_MATCH"] } end
        iconPath = SEARCH_PAGE_ICON
        titleText = L["CFG_SEARCH_RESULTS"]
        descText = (showHiddenOnly and L["FR_SEARCH_HIDDEN_DESC"] or L["FR_SEARCH_DESC"]):format(found, searchFilter)

    elseif view == "hidden" then
        for _, sec in ipairs(shown) do
            local list = {}
            for _, entry in ipairs(sec.entries) do
                if IsEntryHidden(entry) then list[#list + 1] = entry end
            end
            if #list > 0 then sectionBlock(sec, list, false) end
        end
        if #others > 0 then blocks[#blocks + 1] = { kind = "others" } end
        if #blocks == 0 then blocks[#blocks + 1] = { kind = "empty", text = L["FR_HIDDEN_EMPTY"] } end
        iconPath, titleText = FRAMES_VIEW_ICONS.hidden, L["FR_NAV_HIDDEN"]
        descText = L["FR_PAGE_HIDDEN_DESC"]:format(totalHidden + #others)

    elseif view == "fav" then
        local list = {}
        for _, name in ipairs(favNames) do
            if byId[name] then list[#list + 1] = byId[name] end
        end
        if #list > 0 then
            sectionBlock({ label = L["UI_FAVORITES"], icon = FRAMES_VIEW_ICONS.fav, hidden = 0 }, list, false, true)
        else
            blocks[#blocks + 1] = { kind = "empty", text = L["FR_FAV_EMPTY"] }
        end
        iconPath, titleText = FRAMES_VIEW_ICONS.fav, L["UI_FAVORITES"]
        descText = L["FR_PAGE_FAV_DESC"]:format(#list)

    elseif view == "recent" then
        if #recent > 0 then
            blocks[#blocks + 1] = { kind = "recent" }
        else
            blocks[#blocks + 1] = { kind = "empty", text = L["FR_RECENT_EMPTY"] }
        end
        iconPath, titleText = FRAMES_VIEW_ICONS.recent, L["UI_RECENTLY_HIDDEN"]
        descText = L["FR_PAGE_RECENT_DESC"]

    elseif view == "custom" then
        blocks[#blocks + 1] = { kind = "input" }
        for _, sec in ipairs(shown) do
            if sec.key == "Custom Frames" then sectionBlock(sec, sec.entries, false) end
        end
        if #others > 0 then blocks[#blocks + 1] = { kind = "others" } end
        iconPath, titleText = FRAMES_VIEW_ICONS.custom, L["FR_NAV_CUSTOM"]
        descText = L["FR_PAGE_CUSTOM_DESC"]

    elseif view:sub(1, 4) == "sec:" then
        local sec = byKey[view:sub(5)]
        sectionBlock(sec, sec.entries, false, true)
        iconPath, titleText = sec.icon, sec.label
        descText = L["FR_PAGE_SEC_DESC"]:format(#sec.entries, sec.hidden)

    else -- all
        for _, sec in ipairs(shown) do sectionBlock(sec, sec.entries, true) end
        if #others > 0 then blocks[#blocks + 1] = { kind = "others" } end
        blocks[#blocks + 1] = { kind = "input" }
        iconPath, titleText = FRAMES_VIEW_ICONS.all, L["FR_NAV_ALL"]
        descText = L["FR_PAGE_ALL_DESC"]:format(totalEntries, #shown, totalHidden + #others)
    end

    ---------------------------------------------------------------------
    -- 3) Header
    ---------------------------------------------------------------------
    local y = -(tc.header:_Set(iconPath, titleText, descText) + 10)
    if tc.hlBtn then
        if hlEnabled then
            tc.hlBtn:SetBackdropColor(ACCENT_DIM_R, ACCENT_DIM_G, ACCENT_DIM_B, 0.6)
            tc.hlBtn:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)
            tc.hlBtn._text:SetTextColor(1, 1, 1)
        else
            tc.hlBtn:SetBackdropColor(0.13, 0.13, 0.16, 1)
            tc.hlBtn:SetBackdropBorderColor(0.28, 0.28, 0.32, 1)
            tc.hlBtn._text:SetTextColor(0.45, 0.45, 0.5)
        end
    end

    ---------------------------------------------------------------------
    -- 4) Cards and rows
    ---------------------------------------------------------------------
    local function BeginCard(cardTitle, cardIcon, rightText, onHead)
        local card = AcquireCard(parent)
        card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
        card:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y)
        if not cardTitle then
            card._icon:Hide()
            return card, 6
        end
        card._title:ClearAllPoints()
        if cardIcon then
            card._icon:SetTexture(cardIcon)
            card._icon:Show()
            card._title:SetPoint("TOPLEFT", card, "TOPLEFT", 32, -9)
        else
            card._icon:Hide()
            card._title:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -9)
        end
        card._title:SetWidth(pw - 140)
        card._title:SetText(ACCENT_HEX .. cardTitle .. "|r")
        card._right:SetText(rightText or "")
        if onHead then
            card._head:Show()
            card._head:SetScript("OnClick", onHead)
            card._head:SetScript("OnEnter", function() card._title:SetText("|cffffffff" .. cardTitle .. "|r") end)
            card._head:SetScript("OnLeave", function() card._title:SetText(ACCENT_HEX .. cardTitle .. "|r") end)
        end
        return card, 26
    end
    local function EndCard(card, inner)
        card:SetHeight(inner + 6)
        y = y - (inner + 6) - 10
    end
    local function PlaceRow(card, inner, first)
        local row = AcquireRow(card)
        row:SetSize(RW, FRAME_ROW_H)
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -inner)
        if first then row._sep:Hide() else row._sep:Show() end
        return row
    end
    local function Label(row, text, exists, width, key)
        local star = (key and HA:IsFavorite(key)) and "|cffffd100*|r " or ""
        if exists then
            row._label:SetText(star .. HighlightSearch(text, needle))
            row._label:SetTextColor(0.92, 0.92, 0.95)
        else
            row._label:SetText(star .. "|cff555560" .. text .. "|r")
        end
        row._label:SetWidth(width)
        row._techName:SetWidth(width)
    end
    local function DisabledToggle(t)
        t:SetBackdropColor(0.15, 0.15, 0.17, 0.5)
        t:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.5)
        t._knob:ClearAllPoints()
        t._knob:SetPoint("LEFT", t, "LEFT", 3, 0)
        t._knob:SetColorTexture(0.35, 0.35, 0.38, 0.5)
        t:SetScript("OnClick", nil)
    end

    -- One catalog entry: CVar, frame, group or texture
    local function FillEntryRow(row, entry)
        local displayLabel = self:GetCatalogLabel(entry)
        local edTag, edColor = self:GetEditionTag(entry)
        local edPrefix = edTag and ("|cff" .. edColor .. edTag .. "|r  ") or ""

        if entry.cvar then
            local cvarName = entry.cvar
            local isHidden = self.db.hiddenCVars[cvarName] == true
            Label(row, displayLabel, true, W_SWITCH)
            row._techName:SetText(edPrefix .. "|cff555560CVar  " .. cvarName .. "|r")
            if isHidden then row._stateBar:Show() end
            row._toggleBg:Show()
            SetToggleState(row._toggleBg, row._toggleBg._knob, not isHidden)
            row._toggleBg:SetScript("OnClick", function()
                if isHidden then HA:ShowCVar(cvarName) else HA:HideCVar(cvarName) end
            end)
            row:SetScript("OnEnter", function(rowSelf)
                RowOnEnter(rowSelf)
                GameTooltip:SetOwner(rowSelf, "ANCHOR_RIGHT")
                GameTooltip:AddLine(displayLabel, ACCENT_R, ACCENT_G, ACCENT_B)
                GameTooltip:AddLine("CVar: " .. cvarName, 0.5, 0.5, 0.5)
                if edTag then GameTooltip:AddLine(edTag, 0.5, 0.5, 0.5) end
                if isHidden then
                    GameTooltip:AddLine(L["FRAME_STATE_HIDDEN"], 1, 0.3, 0.3)
                else
                    GameTooltip:AddLine(L["FRAME_STATE_VISIBLE"], 0.3, 1, 0.3)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", RowOnLeave)

        elseif entry.name then
            local frameName = entry.name
            local isHidden = self.db.hiddenFrames[frameName] == true
            local frameExists = self:GetFrameByName(frameName) ~= nil
            local frameAlpha = self:GetFrameAlpha(frameName)
            local alphaPct = math.floor(frameAlpha * 100 + 0.5)
            Label(row, displayLabel, frameExists, W_FRAME, frameName)
            local extra = ""
            if alphaPct < 100 then extra = extra .. "  |cff88bbee" .. alphaPct .. "%|r" end
            if self.db.mouseoverFrames and self.db.mouseoverFrames[frameName] then extra = extra .. "  |cff44ccff@|r" end
            row._techName:SetText(edPrefix .. "|cff555560" .. frameName .. "|r" .. extra)
            if isHidden then row._stateBar:Show() end

            -- Right-click context menu
            row:SetScript("OnMouseDown", function(rowSelf, button)
                if button == "RightButton" and frameExists then
                    ShowContextMenu(frameName, rowSelf)
                end
            end)

            -- Combat auto-hide button
            local isCombatHide = self.db.combatHideFrames and self.db.combatHideFrames[frameName]
            row._combatBtn:Show()
            if isCombatHide then
                row._combatBtn:SetBackdropColor(0.35, 0.15, 0.08, 0.8)
                row._combatBtn:SetBackdropBorderColor(0.6, 0.25, 0.1, 0.8)
                row._combatBtn._text:SetText("|cfffe4422C|r")
            else
                row._combatBtn:SetBackdropColor(0.10, 0.10, 0.12, 0.5)
                row._combatBtn:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.5)
                row._combatBtn._text:SetText("|cff555560C|r")
            end
            row._combatBtn:SetScript("OnClick", function()
                if InCombatLockdown() then HA:FeedbackCombatError(); return end
                if not HA.db.combatHideFrames then HA.db.combatHideFrames = {} end
                if HA.db.combatHideFrames[frameName] then
                    HA.db.combatHideFrames[frameName] = nil
                    HA:UnregisterCombatStateDriver(frameName)
                else
                    -- Mutually exclusive with out-of-combat hide
                    if HA.db.oocHideFrames and HA.db.oocHideFrames[frameName] then
                        HA.db.oocHideFrames[frameName] = nil
                        HA:UnregisterOOCStateDriver(frameName)
                    end
                    HA.db.combatHideFrames[frameName] = true
                    HA:RegisterCombatStateDriver(frameName)
                end
                HA:RefreshFrameList()
            end)
            row._combatBtn:SetScript("OnEnter", function(btnSelf)
                GameTooltip:SetOwner(btnSelf, "ANCHOR_RIGHT")
                GameTooltip:AddLine(L["CFG_COMBAT_HIDE"], ACCENT_R, ACCENT_G, ACCENT_B)
                GameTooltip:AddLine(L["CFG_COMBAT_HIDE_TT"], 1, 1, 1, true)
                GameTooltip:Show()
            end)
            row._combatBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            -- Out-of-combat auto-hide button (inverse of combat hide)
            local isOOCHide = self.db.oocHideFrames and self.db.oocHideFrames[frameName]
            row._oocBtn:Show()
            if isOOCHide then
                row._oocBtn:SetBackdropColor(0.08, 0.20, 0.30, 0.8)
                row._oocBtn:SetBackdropBorderColor(0.20, 0.55, 0.80, 0.8)
                row._oocBtn._text:SetText("|cff44ccffO|r")
            else
                row._oocBtn:SetBackdropColor(0.10, 0.10, 0.12, 0.5)
                row._oocBtn:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.5)
                row._oocBtn._text:SetText("|cff555560O|r")
            end
            row._oocBtn:SetScript("OnClick", function()
                if InCombatLockdown() then HA:FeedbackCombatError(); return end
                if not HA.db.oocHideFrames then HA.db.oocHideFrames = {} end
                if HA.db.oocHideFrames[frameName] then
                    HA.db.oocHideFrames[frameName] = nil
                    HA:UnregisterOOCStateDriver(frameName)
                else
                    -- Mutually exclusive with combat hide
                    if HA.db.combatHideFrames and HA.db.combatHideFrames[frameName] then
                        HA.db.combatHideFrames[frameName] = nil
                        HA:UnregisterCombatStateDriver(frameName)
                    end
                    HA.db.oocHideFrames[frameName] = true
                    HA:RegisterOOCStateDriver(frameName)
                    -- Apply immediately if already out of combat
                    if not InCombatLockdown() then HA:ApplyOOCHides() end
                end
                HA:RefreshFrameList()
            end)
            row._oocBtn:SetScript("OnEnter", function(btnSelf)
                GameTooltip:SetOwner(btnSelf, "ANCHOR_RIGHT")
                GameTooltip:AddLine(L["CFG_OOC_HIDE"], ACCENT_R, ACCENT_G, ACCENT_B)
                GameTooltip:AddLine(L["CFG_OOC_HIDE_TT"], 1, 1, 1, true)
                GameTooltip:Show()
            end)
            row._oocBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            -- Eye button (highlight) while highlighting is on
            if hlEnabled then
                row._eyeBtn:Show()
                if HA._highlightedFrame == frameName then
                    row._eyeBtn._text:SetText("|cff00ff66@|r")
                else
                    row._eyeBtn._text:SetText("|cff555560@|r")
                end
                row._eyeBtn:SetScript("OnClick", function()
                    if HA._highlightedFrame == frameName then
                        HA:UnhighlightFrame()
                    else
                        HA:HighlightFrame(frameName)
                    end
                    HA:RefreshFrameList()
                end)
                row._eyeBtn:SetScript("OnEnter", function(btnSelf)
                    GameTooltip:SetOwner(btnSelf, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(L["CFG_HIGHLIGHT"], ACCENT_R, ACCENT_G, ACCENT_B)
                    GameTooltip:AddLine(L["CFG_HIGHLIGHT_TT"], 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                row._eyeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end

            -- Opacity button
            row._alphaBtn:Show()
            local function AlphaLook(btnSelf)
                if alphaPct < 100 then
                    btnSelf:SetBackdropColor(0.12, 0.28, 0.45, 0.9)
                    btnSelf:SetBackdropBorderColor(0.2, 0.5, 0.75, 0.9)
                    btnSelf._text:SetText("|cff88bbee" .. alphaPct .. "%|r")
                else
                    btnSelf:SetBackdropColor(0.14, 0.14, 0.16, 0.8)
                    btnSelf:SetBackdropBorderColor(0.30, 0.30, 0.34, 0.8)
                    btnSelf._text:SetText("|cff999999" .. alphaPct .. "%|r")
                end
            end
            AlphaLook(row._alphaBtn)
            if frameExists then
                row._alphaBtn:SetScript("OnClick", function(btnSelf)
                    HA:ShowAlphaPopup(frameName, btnSelf)
                end)
                row._alphaBtn:SetScript("OnEnter", function(btnSelf)
                    btnSelf:SetBackdropColor(ACCENT_DIM_R, ACCENT_DIM_G, ACCENT_DIM_B, 0.5)
                    btnSelf:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.7)
                    GameTooltip:SetOwner(btnSelf, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(L["ALPHA_TITLE"], ACCENT_R, ACCENT_G, ACCENT_B)
                    GameTooltip:AddLine(L["ALPHA_TOOLTIP"], 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                row._alphaBtn:SetScript("OnLeave", function(btnSelf)
                    AlphaLook(btnSelf)
                    GameTooltip:Hide()
                end)
            end

            -- Switch
            row._toggleBg:Show()
            if frameExists then
                SetToggleState(row._toggleBg, row._toggleBg._knob, not isHidden)
                row._toggleBg:SetScript("OnClick", function()
                    if isHidden then HA:ShowFrame(frameName) else HA:HideFrame(frameName) end
                end)
            else
                DisabledToggle(row._toggleBg)
                row._alphaBtn:SetBackdropColor(0.10, 0.10, 0.12, 0.4)
                row._alphaBtn:SetBackdropBorderColor(0.20, 0.20, 0.23, 0.4)
                row._alphaBtn._text:SetText("|cff666666" .. alphaPct .. "%|r")
            end

            row:SetScript("OnEnter", function(rowSelf)
                RowOnEnter(rowSelf)
                GameTooltip:SetOwner(rowSelf, "ANCHOR_RIGHT")
                GameTooltip:AddLine(displayLabel, ACCENT_R, ACCENT_G, ACCENT_B)
                GameTooltip:AddLine(frameName, 0.5, 0.5, 0.5)
                if edTag then GameTooltip:AddLine(edTag, 0.5, 0.5, 0.5) end
                if not frameExists then
                    GameTooltip:AddLine(L["FRAME_NOT_LOADED"], 1, 0.5, 0)
                elseif isHidden then
                    GameTooltip:AddLine(L["FRAME_STATE_HIDDEN"], 1, 0.3, 0.3)
                else
                    GameTooltip:AddLine(L["FRAME_STATE_VISIBLE"], 0.3, 1, 0.3)
                end
                if frameAlpha < 1.0 then
                    GameTooltip:AddLine(L["FRAME_STATE_ALPHA"]:format(math.floor(frameAlpha * 100)), 0.4, 0.6, 0.85)
                end
                if frameExists then
                    GameTooltip:AddLine(L["FR_ROW_RIGHTCLICK"], 0.55, 0.55, 0.6, true)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", RowOnLeave)

        elseif entry.group then
            local state, hiddenCount, totalCount = self:GetGroupState(entry)
            local groupExists = (state ~= "empty")
            Label(row, displayLabel, groupExists, W_SWITCH)
            local groupBadge = "|cff7a5fb0Group|r"
            if state == "partial" then
                groupBadge = groupBadge .. "  |cffffcc00" .. hiddenCount .. "/" .. totalCount .. "|r"
                row._stateBar:Show()
            elseif groupExists then
                groupBadge = groupBadge .. "  |cff555560" .. totalCount .. "|r"
            end
            if state == "hidden" then row._stateBar:Show() end
            row._techName:SetText(edPrefix .. groupBadge)

            row._toggleBg:Show()
            if groupExists then
                -- "on" unless every member is hidden, so a partly hidden
                -- group hides the rest on click
                SetToggleState(row._toggleBg, row._toggleBg._knob, state ~= "hidden")
                row._toggleBg:SetScript("OnClick", function()
                    if state == "hidden" then HA:ShowFrameGroup(entry) else HA:HideFrameGroup(entry) end
                end)
            else
                DisabledToggle(row._toggleBg)
            end

            row:SetScript("OnEnter", function(rowSelf)
                RowOnEnter(rowSelf)
                GameTooltip:SetOwner(rowSelf, "ANCHOR_RIGHT")
                GameTooltip:AddLine(displayLabel, ACCENT_R, ACCENT_G, ACCENT_B)
                GameTooltip:AddLine(L["UI_GROUP_TT"] or "Toggles several frames at once.", 1, 1, 1, true)
                if edTag then GameTooltip:AddLine(edTag, 0.5, 0.5, 0.5) end
                if not groupExists then
                    GameTooltip:AddLine(L["FRAME_STATE_MISSING"] or "Not available in this version", 1, 0.3, 0.3)
                elseif state == "hidden" then
                    GameTooltip:AddLine(L["FRAME_STATE_HIDDEN"], 1, 0.3, 0.3)
                elseif state == "partial" then
                    GameTooltip:AddLine((L["UI_GROUP_PARTIAL"] or "Partially hidden (%d/%d)"):format(hiddenCount, totalCount), 1, 0.8, 0.2)
                else
                    GameTooltip:AddLine(L["FRAME_STATE_VISIBLE"], 0.3, 1, 0.3)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", RowOnLeave)

        elseif entry.texture then
            local textureName = entry.texture
            local isHidden = self.db.hiddenTextures and self.db.hiddenTextures[textureName] == true
            local regionExists = self:GetRegionByName(textureName) ~= nil
            Label(row, displayLabel, regionExists, W_SWITCH)
            row._techName:SetText(edPrefix .. "|cff886644Texture|r  |cff555560" .. textureName .. "|r")
            if isHidden then row._stateBar:Show() end

            row._toggleBg:Show()
            if regionExists then
                SetToggleState(row._toggleBg, row._toggleBg._knob, not isHidden)
                row._toggleBg:SetScript("OnClick", function()
                    if isHidden then HA:ShowTexture(textureName) else HA:HideTexture(textureName) end
                end)
            else
                DisabledToggle(row._toggleBg)
            end

            row:SetScript("OnEnter", function(rowSelf)
                RowOnEnter(rowSelf)
                GameTooltip:SetOwner(rowSelf, "ANCHOR_RIGHT")
                GameTooltip:AddLine(displayLabel, ACCENT_R, ACCENT_G, ACCENT_B)
                GameTooltip:AddLine("Texture: " .. textureName, 0.5, 0.5, 0.5)
                if edTag then GameTooltip:AddLine(edTag, 0.5, 0.5, 0.5) end
                if not regionExists then
                    GameTooltip:AddLine(L["FRAME_NOT_LOADED"], 1, 0.5, 0)
                elseif isHidden then
                    GameTooltip:AddLine(L["FRAME_STATE_HIDDEN"], 1, 0.3, 0.3)
                else
                    GameTooltip:AddLine(L["FRAME_STATE_VISIBLE"], 0.3, 1, 0.3)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", RowOnLeave)
        end
    end

    -- A plain row with a name and an optional Show button (things that are
    -- not catalog entries: hidden by name, recently hidden CVars ...)
    local function SimpleRow(card, inner, first, name, techText, stillHidden, onShow)
        local row = PlaceRow(card, inner, first)
        local shownName = TruncateText(name, 44)
        row._label:SetText((stillHidden and "|cffffa040" or "|cff666670") .. shownName .. "|r")
        row._label:SetWidth(RW - 12 - 100)
        row._techName:SetWidth(RW - 12 - 100)
        row._techName:SetText(techText or "")
        if stillHidden then row._stateBar:Show() end
        if onShow then
            row._showBtn:Show()
            row._showBtn._label:SetText(L["UI_BTN_SHOW"])
            row._showBtn:SetScript("OnClick", onShow)
        end
        row:SetScript("OnEnter", function(rowSelf)
            RowOnEnter(rowSelf)
            if shownName ~= name then
                GameTooltip:SetOwner(rowSelf, "ANCHOR_RIGHT")
                GameTooltip:AddLine(name, 0.8, 0.53, 0)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", RowOnLeave)
        return inner + FRAME_ROW_H
    end

    local function DrawEntries(block)
        local sec, list = block.sec, block.list
        local folded = block.foldable and collapsedSections[sec.key]
        local hiddenHere = 0
        for _, entry in ipairs(list) do if IsEntryHidden(entry) then hiddenHere = hiddenHere + 1 end end
        local right = (hiddenHere > 0 and ("|cffff8c1a" .. L["FR_HIDDEN_N"]:format(hiddenHere) .. "|r   ") or "")
            .. "|cff5c6f64" .. #list .. "|r"
            .. (block.foldable and ("   |cff70a890" .. (folded and "+" or "-") .. "|r") or "")
        local card, inner
        if block.noTitle then
            card, inner = BeginCard(nil)
        else
            card, inner = BeginCard(sec.label, sec.icon, right, block.foldable and function()
                collapsedSections[sec.key] = (not collapsedSections[sec.key]) or nil
                HA:RefreshFrameList()
            end or nil)
        end
        if folded then
            inner = inner - 4
        else
            for i, entry in ipairs(list) do
                local row = PlaceRow(card, inner, i == 1)
                FillEntryRow(row, entry)
                inner = inner + FRAME_ROW_H
            end
        end
        EndCard(card, inner)
    end

    local function DrawOthers()
        local card, inner = BeginCard(L["CFG_HEADER_CUSTOM_HIDDEN"], nil, "|cff5c6f64" .. #others .. "|r")
        for i, o in ipairs(others) do
            local name = o.name
            inner = SimpleRow(card, inner, i == 1, name, o.texture and "|cff886644Texture|r" or "|cff555560Frame|r", true,
                function()
                    if o.texture then HA:ShowTexture(name) else HA:ShowFrame(name) end
                end)
        end
        EndCard(card, inner)
    end

    local function DrawRecent()
        local card, inner = BeginCard(nil)
        for i = 1, math.min(10, #recent) do
            local name = recent[i]
            local entry = byId[name]
            if entry then
                local row = PlaceRow(card, inner, i == 1)
                FillEntryRow(row, entry)
                inner = inner + FRAME_ROW_H
            else
                local isFrame = self.db.hiddenFrames[name] == true
                local isCVar = self.db.hiddenCVars and self.db.hiddenCVars[name] == true
                local isTex = self.db.hiddenTextures and self.db.hiddenTextures[name] == true
                local still = isFrame or isCVar or isTex
                inner = SimpleRow(card, inner, i == 1, name, nil, still, still and function()
                    if HA.db.hiddenFrames[name] then
                        HA:ShowFrame(name)
                    elseif HA.db.hiddenCVars and HA.db.hiddenCVars[name] then
                        HA:ShowCVar(name)
                    elseif HA.db.hiddenTextures and HA.db.hiddenTextures[name] then
                        HA:ShowTexture(name)
                    end
                end or nil)
            end
        end
        EndCard(card, inner)
    end

    local function DrawEmpty(text)
        local card, inner = BeginCard(nil)
        local fs = AcquireFont(card, "GameFontNormal")
        fs:SetFontObject(GameFontNormal)
        fs:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -14)
        fs:SetWidth(RW - 12)
        fs:SetJustifyH("LEFT")
        fs:SetText("|cff80808c" .. text .. "|r")
        local h = fs:GetStringHeight()
        if not h or h < 12 then h = 14 end
        EndCard(card, inner + h + 18)
    end

    -- Add a frame by its name (and hide it right away, or only list it)
    local function DrawInput()
        local card, inner = BeginCard(L["CFG_HEADER_CUSTOM"], FRAMES_VIEW_ICONS.custom, nil)
        local hint = AcquireFont(card, "GameFontNormalSmall")
        hint:SetFontObject(GameFontNormalSmall)
        hint:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -inner)
        hint:SetWidth(RW - 12)
        hint:SetJustifyH("LEFT")
        hint:SetText("|cff8a8a96" .. L["FR_CUSTOM_HINT"] .. "|r")
        local hh = hint:GetStringHeight()
        if not hh or hh < 10 then hh = 12 end
        inner = inner + hh + 8

        if not tc.customInputRow then
            local inputRow = CreateFrame("Frame", nil, card)
            inputRow:SetSize(RW, 30)

            local inputBg = CreateFrame("Frame", nil, inputRow, "BackdropTemplate")
            inputBg:SetHeight(26)
            inputBg:SetPoint("LEFT", inputRow, "LEFT", 0, 0)
            inputBg:SetPoint("RIGHT", inputRow, "RIGHT", -176, 0)
            inputBg:SetBackdrop(BD_SEARCH)
            inputBg:SetBackdropColor(0.035, 0.035, 0.05, 0.95)
            inputBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)

            local inputBox = CreateFrame("EditBox", "HideAnythingCustomInput", inputBg)
            inputBox:SetHeight(20)
            inputBox:SetPoint("LEFT", inputBg, "LEFT", 8, 0)
            inputBox:SetPoint("RIGHT", inputBg, "RIGHT", -8, 0)
            inputBox:SetFontObject(GameFontHighlight)
            inputBox:SetAutoFocus(false)
            inputBox:SetMaxLetters(100)
            inputBox:SetTextColor(0.9, 0.9, 0.95)
            inputBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
            inputBox:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
            inputBox:SetScript("OnEditFocusGained", function()
                inputBg:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.7)
            end)
            inputBox:SetScript("OnEditFocusLost", function()
                inputBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)
            end)

            local hideBtn = CreateStyledButton(inputRow, 82, 26, L["UI_BTN_HIDE"], function()
                local name = strtrim(inputBox:GetText() or "")
                if name ~= "" then
                    HA:HideFrame(name)
                    inputBox:SetText("")
                end
            end)
            hideBtn:SetPoint("RIGHT", inputRow, "RIGHT", 0, 0)

            -- Add: put the frame in the "Custom Frames" list without hiding it, so
            -- its auto-hide options (combat, out of combat, conditions) can be set
            local addBtn = CreateStyledButton(inputRow, 82, 26, L["UI_BTN_ADD"] or "Add", function()
                local name = strtrim(inputBox:GetText() or "")
                if name ~= "" and HA:AddCustomFrame(name) then
                    inputBox:SetText("")
                end
            end)
            addBtn:SetPoint("RIGHT", hideBtn, "LEFT", -6, 0)

            tc.customInputRow = inputRow
        end
        local inputRow = tc.customInputRow
        inputRow:SetWidth(RW)
        inputRow:SetParent(card)
        inputRow:ClearAllPoints()
        inputRow:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -inner)
        inputRow:Show()
        EndCard(card, inner + 30 + 6)
    end

    for _, block in ipairs(blocks) do
        if block.kind == "entries" then DrawEntries(block)
        elseif block.kind == "others" then DrawOthers()
        elseif block.kind == "recent" then DrawRecent()
        elseif block.kind == "input" then DrawInput()
        elseif block.kind == "empty" then DrawEmpty(block.text)
        end
    end

    parent:SetHeight(math.abs(y) + 10)

    -- Update status bar
    UpdateStatusBar()

    -- Improvement #25: update floating button badge
    if HA.UpdateFloatingBadge then HA:UpdateFloatingBadge() end
end

---------------------------------------------------------------------------
-- BUILD: Tab 2 - Profiles
--
-- One page of cards: "Save & load" (a name field and the actions on it),
-- the saved profiles (one row each: load / copy / export / delete; a click
-- on the row puts its name into the field) and the presets.
---------------------------------------------------------------------------
local function LayoutProfilesTab()
    local tc = tabContents[2]
    if not tc or not tc.manageCard then return end
    local parent = tc.listParent
    local y = -(tc.headerH + 10)
    for _, card in ipairs({ tc.manageCard, tc.listCard, tc.presetCard }) do
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
        card:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y)
        y = y - (card:GetHeight() or 0) - 10
    end
    parent:SetHeight(math.abs(y) + 6)
end

local function BuildProfilesTab(parent)
    local L = HA.L
    local tc = tabContents[2]
    local pw = parent:GetWidth()
    local RW = pw - 20
    tc.listParent = parent
    tc.rows = {}

    local header = CreatePageHeader(parent, pw, 0)
    tc.headerH = header:_Set(PAGE_ICONS.auto, L["UI_PROFILES"], L["PROF_PAGE_DESC"])

    local function NeedName()
        local name = strtrim(tc.inputBox:GetText() or "")
        if name == "" then
            HA:Print(L["PROFILE_NAME_REQUIRED"])
            return nil
        end
        return name
    end

    ---------------------------------------------------------------------
    -- Card: save & load
    ---------------------------------------------------------------------
    local manage = CreateStaticCard(parent, L["PROF_SEC_MANAGE"])
    tc.manageCard = manage

    local nameLbl = manage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameLbl:SetPoint("TOPLEFT", manage, "TOPLEFT", 16, -38)
    nameLbl:SetWidth(100)
    nameLbl:SetJustifyH("LEFT")
    nameLbl:SetTextColor(0.7, 0.7, 0.76)
    nameLbl:SetText(L["UI_PROFILE_NAME"] or "Profile Name:")

    local inputBg = CreateFrame("Frame", nil, manage, "BackdropTemplate")
    inputBg:SetHeight(26)
    inputBg:SetPoint("TOPLEFT", manage, "TOPLEFT", 122, -31)
    inputBg:SetPoint("TOPRIGHT", manage, "TOPRIGHT", -10, -31)
    inputBg:SetBackdrop(BD_SEARCH)
    inputBg:SetBackdropColor(0.035, 0.035, 0.05, 0.95)
    inputBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)

    local inputBox = CreateFrame("EditBox", "HideAnythingProfileInput", inputBg)
    inputBox:SetHeight(20)
    inputBox:SetPoint("LEFT", inputBg, "LEFT", 8, 0)
    inputBox:SetPoint("RIGHT", inputBg, "RIGHT", -8, 0)
    inputBox:SetFontObject(GameFontHighlight)
    inputBox:SetAutoFocus(false)
    inputBox:SetMaxLetters(30)
    inputBox:SetTextColor(0.9, 0.9, 0.95)
    inputBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    inputBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    inputBox:SetScript("OnEditFocusGained", function()
        inputBg:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.7)
    end)
    inputBox:SetScript("OnEditFocusLost", function()
        inputBg:SetBackdropBorderColor(0.22, 0.22, 0.25, 0.8)
    end)
    tc.inputBox = inputBox

    -- one row of actions, all the same width
    local specs = {
        { L["UI_BTN_SAVE_PROFILE"], function()
            local name = NeedName()
            if name then HA:SaveProfile(name); HA:RefreshProfileList() end
        end },
        { L["UI_BTN_LOAD_PROFILE"], function()
            local name = NeedName()
            if name then HA:LoadProfile(name) end
        end },
        { L["UI_BTN_DELETE_PROFILE"], function()
            local name = NeedName()
            if name then
                HA._pendingDeleteProfile = name
                StaticPopupDialogs["HIDEANYTHING_CONFIRM_DELETE_PROFILE"].text = (L["UI_CONFIRM_DELETE_PROFILE"] or "Delete profile |cffff4444%s|r?"):format(name)
                StaticPopupDialogs["HIDEANYTHING_CONFIRM_DELETE_PROFILE"].button1 = L["UI_CONFIRM_YES"]
                StaticPopupDialogs["HIDEANYTHING_CONFIRM_DELETE_PROFILE"].button2 = L["UI_CONFIRM_NO"]
                StaticPopup_Show("HIDEANYTHING_CONFIRM_DELETE_PROFILE")
            end
        end, true },
        { L["UI_BTN_EXPORT"], function()
            local name = NeedName()
            if name then HA:ExportProfile(name) end
        end },
        { L["UI_BTN_IMPORT"], function() HA:ShowImportDialog() end },
    }
    local gap = 6
    local bw = math.floor((RW - gap * (#specs - 1)) / #specs)
    for i, spec in ipairs(specs) do
        local b = CreateStyledButton(manage, bw, 26, spec[1], spec[2])
        b:SetPoint("TOPLEFT", manage, "TOPLEFT", 10 + (i - 1) * (bw + gap), -66)
        if spec[3] then StyleDanger(b) end
    end

    local hint = manage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", manage, "TOPLEFT", 16, -100)
    hint:SetWidth(RW - 12)
    hint:SetJustifyH("LEFT")
    hint:SetText("|cff73737f" .. L["PROF_HINT"] .. "|r")
    manage:SetHeight(122)

    ---------------------------------------------------------------------
    -- Card: saved profiles (rows built in RefreshProfileList)
    ---------------------------------------------------------------------
    local listCard = CreateStaticCard(parent, "")
    tc.listCard = listCard
    tc.emptyLabel = listCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tc.emptyLabel:SetPoint("TOPLEFT", listCard, "TOPLEFT", 16, -32)
    tc.emptyLabel:SetTextColor(0.5, 0.5, 0.56)
    tc.emptyLabel:Hide()
    -- the old header fontstring is kept for code that still sets it
    tc.profileListHeader = listCard._title

    ---------------------------------------------------------------------
    -- Card: presets (buttons built in RefreshPresetButtons)
    ---------------------------------------------------------------------
    local presetCard = CreateStaticCard(parent, L["PRESETS_HEADER"] or "Presets")
    tc.presetCard = presetCard

    local savePresetBtn = CreateStyledButton(presetCard, 190, 20, L["PRESET_SAVE_CURRENT"] or "Save current as Preset", function()
        local name = NeedName()
        if name then
            HA:SaveCustomPreset(name)
            HA:RefreshPresetButtons()
        end
    end)
    savePresetBtn:SetPoint("TOPRIGHT", presetCard, "TOPRIGHT", -10, -5)

    local presetHint = presetCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    presetHint:SetPoint("TOPLEFT", presetCard, "TOPLEFT", 16, -30)
    presetHint:SetWidth(RW - 12)
    presetHint:SetJustifyH("LEFT")
    presetHint:SetText("|cff73737f" .. L["PRESET_HINT"] .. "|r")

    local presetContainer = CreateFrame("Frame", nil, presetCard)
    presetContainer:SetSize(pw, 1)
    presetContainer:SetPoint("TOPLEFT", presetCard, "TOPLEFT", 0, -50)
    tc.presetContainer = presetContainer
    tc.presetWidgets = {}

    LayoutProfilesTab()
end

---------------------------------------------------------------------------
-- Refresh preset buttons (dynamic, supports custom presets)
---------------------------------------------------------------------------
function HA:RefreshPresetButtons()
    local tc = tabContents[2]
    if not tc or not tc.presetContainer then return end

    local container = tc.presetContainer

    -- Pooled widgets: buttons are created once per slot and reused across
    -- refreshes (previously every refresh leaked a full set of buttons)
    tc.presetBtnPool = tc.presetBtnPool or {}
    tc.presetDelPool = tc.presetDelPool or {}
    for _, w in ipairs(tc.presetBtnPool) do w:Hide() end
    for _, w in ipairs(tc.presetDelPool) do w:Hide() end

    -- Default / custom-preset OnLeave styling. Custom presets keep their
    -- amber tint after hover (the shared default handler reset them to green)
    local function LeaveDefault(self)
        self:SetBackdropColor(0.13, 0.13, 0.16, 1)
        self:SetBackdropBorderColor(0.28, 0.28, 0.32, 1)
        self._stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.35)
        self._shimmer:SetColorTexture(1, 1, 1, 0.04)
        self._label:SetTextColor(0.88, 0.88, 0.92)
    end
    local function LeaveCustom(self)
        self:SetBackdropColor(0.13, 0.13, 0.16, 1)
        self:SetBackdropBorderColor(0.28, 0.28, 0.32, 1)
        self._stripe:SetColorTexture(0.9, 0.65, 0.1, 0.5)
        self._shimmer:SetColorTexture(1, 1, 1, 0.04)
        self._label:SetTextColor(1, 0.9, 0.6)
    end

    local allPresets = self:GetAllPresets()
    local y = 0
    local x = 10
    local maxW = (container:GetWidth() or 500) - 10
    local rowH = 24
    local btnW = 128
    local delUsed = 0

    for i, preset in ipairs(allPresets) do
        local label = self:GetPresetLabel(preset)
        local pid = preset.id

        -- Wrap to next row if needed
        if x + btnW + (preset.custom and 26 or 0) > maxW then
            x = 10
            y = y - (rowH + 6)
        end

        -- Acquire pooled preset button (left-click = apply, right-click = edit)
        local presetBtn = tc.presetBtnPool[i]
        if not presetBtn then
            presetBtn = CreateStyledButton(container, btnW, rowH, "", nil)
            presetBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            presetBtn:SetScript("OnClick", function(self, button)
                if button == "RightButton" then
                    HA:ShowPresetEditDialog(self._pid)
                else
                    HA:ApplyPreset(self._pid, true)
                end
            end)
            local modIcon = presetBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            modIcon:SetPoint("TOPRIGHT", presetBtn, "TOPRIGHT", -3, -2)
            modIcon:SetText("|cffffcc00*|r")
            presetBtn._modIcon = modIcon
            tc.presetBtnPool[i] = presetBtn
        end

        presetBtn._pid = pid
        presetBtn._label:SetText(TruncateText(label, 18))
        presetBtn:ClearAllPoints()
        presetBtn:SetPoint("TOPLEFT", container, "TOPLEFT", x, y)

        -- Customized indicator for built-in presets with overrides
        presetBtn._modIcon:SetShown(not preset.custom and HA:IsPresetCustomized(pid))

        if preset.custom then
            presetBtn:SetScript("OnLeave", LeaveCustom)
            LeaveCustom(presetBtn)
        else
            presetBtn:SetScript("OnLeave", LeaveDefault)
            LeaveDefault(presetBtn)
        end
        presetBtn:Show()

        -- Custom preset: add pooled delete "x" button
        if preset.custom then
            delUsed = delUsed + 1
            local delX = tc.presetDelPool[delUsed]
            if not delX then
                delX = CreateFrame("Button", nil, container)
                delX:SetSize(22, rowH)
                local delLabel = delX:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                delLabel:SetPoint("CENTER")
                delLabel:SetText("|cffff4444x|r")
                delX._label = delLabel
                delX:SetScript("OnEnter", function(self) self._label:SetText("|cffff6666x|r") end)
                delX:SetScript("OnLeave", function(self) self._label:SetText("|cffff4444x|r") end)
                delX:SetScript("OnClick", function(self)
                    HA:DeleteCustomPreset(self._pid)
                    HA:RefreshPresetButtons()
                end)
                tc.presetDelPool[delUsed] = delX
            end
            delX._pid = pid
            delX:ClearAllPoints()
            delX:SetPoint("LEFT", presetBtn, "RIGHT", 2, 0)
            delX:Show()

            x = x + btnW + 28
        else
            x = x + btnW + 6
        end
    end

    -- Card height follows the number of button rows
    local containerHeight = math.abs(y) + rowH
    container:SetHeight(containerHeight)
    if tc.presetCard then tc.presetCard:SetHeight(50 + containerHeight + 10) end
    LayoutProfilesTab()
end

---------------------------------------------------------------------------
-- Preset Edit Dialog (right-click a preset to configure its frames)
---------------------------------------------------------------------------
local presetEditDialog = nil

function HA:ShowPresetEditDialog(presetId)
    local L = self.L

    -- Find preset info
    local presetLabel, isBuiltIn
    for _, p in ipairs(self.PRESET_PROFILES) do
        if p.id == presetId then
            presetLabel = self:GetPresetLabel(p)
            isBuiltIn = true
            break
        end
    end
    if not presetLabel and self.db.customPresets[presetId] then
        presetLabel = self.db.customPresets[presetId].label or presetId
        isBuiltIn = false
    end
    if not presetLabel then return end

    -- Get effective frames for this preset
    local presetFrames = self:GetPresetFrames(presetId)
    local frameSet = {}
    for _, f in ipairs(presetFrames) do
        frameSet[f] = true
    end

    -- Destroy previous dialog to prevent memory leak
    if presetEditDialog then
        presetEditDialog:Hide()
        presetEditDialog:SetParent(nil)
    end

    local dialog = CreateFrame("Frame", "HideAnythingPresetEditFrame", UIParent, "BackdropTemplate")
    dialog:SetSize(420, 460)
    dialog:SetPoint("CENTER")
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:SetBackdrop(BD_POPUP)
    dialog:SetBackdropColor(0.08, 0.08, 0.10, 0.97)
    dialog:SetBackdropBorderColor(0.25, 0.25, 0.28, 1)
    dialog:SetMovable(true)
    dialog:EnableMouse(true)
    dialog:SetClampedToScreen(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetScript("OnDragStart", dialog.StartMoving)
    dialog:SetScript("OnDragStop", dialog.StopMovingOrSizing)
    presetEditDialog = dialog

    -- Accent stripe
    local stripe = dialog:CreateTexture(nil, "OVERLAY")
    stripe:SetHeight(2)
    stripe:SetPoint("TOPLEFT", dialog, "TOPLEFT", 4, -4)
    stripe:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -4, -4)
    stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)

    -- Title
    local title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("|cff00c761" .. (L["PRESET_EDIT_TITLE"] or "Edit Preset") .. "|r")

    -- Subtitle: preset name
    local subtitle = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    subtitle:SetPoint("TOP", title, "BOTTOM", 0, -4)
    subtitle:SetText("|cffffffff" .. presetLabel .. "|r")

    -- Hint text
    local hint = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOP", subtitle, "BOTTOM", 0, -4)
    hint:SetText("|cff888888" .. (L["PRESET_EDIT_HINT"] or "Check frames to include in this preset") .. "|r")

    -- Scrollframe for checkbox list
    local sf = CreateFrame("ScrollFrame", nil, dialog, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 12, -62)
    sf:SetPoint("BOTTOMRIGHT", -30, 48)

    local content = CreateFrame("Frame", nil, sf)
    content:SetWidth(sf:GetWidth())
    sf:SetScrollChild(content)

    -- Build checkbox list from FRAME_CATALOG (only frame entries)
    local checkboxes = {}
    local y = 0
    for _, entry in ipairs(self.FRAME_CATALOG) do
        if entry.section then
            -- Section header
            local header = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            header:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
            header:SetText("|cff00c761" .. (self:GetCatalogLabel(entry) or entry.label or "") .. "|r")
            y = y - 18
        elseif entry.name then
            local frameName = entry.name
            local displayLabel = self:GetCatalogLabel(entry) or frameName

            local cb = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
            cb:SetSize(24, 24)
            cb:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
            cb:SetChecked(frameSet[frameName] == true)

            local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            lbl:SetPoint("LEFT", cb, "RIGHT", 2, 0)
            lbl:SetText(displayLabel)
            lbl:SetTextColor(0.88, 0.88, 0.92)

            local tech = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            tech:SetPoint("LEFT", lbl, "RIGHT", 6, 0)
            tech:SetText("|cff666666" .. frameName .. "|r")

            cb:SetScript("OnClick", function(self)
                if self:GetChecked() then
                    frameSet[frameName] = true
                else
                    frameSet[frameName] = nil
                end
            end)

            table.insert(checkboxes, { cb = cb, name = frameName })
            y = y - 24
        end
    end
    content:SetHeight(math.abs(y) + 10)

    -- Bottom buttons
    local btnSave = CreateStyledButton(dialog, 100, 26, L["UI_BTN_SAVE"] or "Save", function()
        local newFrames = {}
        for name, _ in pairs(frameSet) do
            table.insert(newFrames, name)
        end
        table.sort(newFrames)
        HA:UpdatePresetFrames(presetId, newFrames)
        HA:ChatMsg((L["PRESET_SAVED"] or "Preset |cff00cc66%s|r saved with %d frames."):format(presetLabel, #newFrames))
        HA:RefreshPresetButtons()
        dialog:Hide()
    end)
    btnSave:SetPoint("BOTTOMLEFT", dialog, "BOTTOMLEFT", 12, 12)

    local btnClose = CreateStyledButton(dialog, 80, 26, L["UI_BTN_CLOSE"] or "Close", function()
        dialog:Hide()
    end)
    btnClose:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -12, 12)

    -- Reset to Default button (only for built-in presets that have been customized)
    if isBuiltIn and self:IsPresetCustomized(presetId) then
        local btnReset = CreateStyledButton(dialog, 130, 26, L["PRESET_RESET_BTN"] or "Reset to Default", function()
            HA:ResetPresetToDefault(presetId)
            HA:RefreshPresetButtons()
            dialog:Hide()
        end)
        btnReset:SetPoint("BOTTOM", dialog, "BOTTOM", 0, 12)
        btnReset._stripe:SetColorTexture(0.9, 0.5, 0.1, 0.5)
    end

    dialog:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)

    dialog:Show()
end

function HA:RefreshProfileList()
    local L = self.L
    local tc = tabContents[2]
    if not tc or not tc.listCard then return end

    local card = tc.listCard
    local RW = (tc.listParent:GetWidth() or 500) - 20

    -- Sorted profile names: pairs() order is random, which made the list
    -- jump around on every refresh
    local names = {}
    if self.db and self.db.profiles then
        for n in pairs(self.db.profiles) do table.insert(names, n) end
    end
    table.sort(names, function(a, b) return strlower(a) < strlower(b) end)
    local profileCount = #names

    card._title:SetText(ACCENT_HEX .. L["PROF_SEC_LIST"]:format(profileCount) .. "|r")

    -- Row pool: rows are created once and reused across refreshes
    tc.profileRowPool = tc.profileRowPool or {}
    for _, row in ipairs(tc.profileRowPool) do row:Hide() end

    if profileCount == 0 then
        tc.emptyLabel:SetText(L["PROFILE_NO_PROFILES"])
        tc.emptyLabel:Show()
        card:SetHeight(64)
        self:RefreshPresetButtons()          -- also lays the page out
        return
    end
    tc.emptyLabel:Hide()

    local function countKeys(t)
        local n = 0
        if t then for _ in pairs(t) do n = n + 1 end end
        return n
    end

    local ROW_H = 40
    local inner = 26
    for i, profileName in ipairs(names) do
        local profileData = self.db.profiles[profileName]
        local frameCount  = countKeys(profileData.hiddenFrames)
        local cvarCount   = countKeys(profileData.hiddenCVars)
        local texCount    = countKeys(profileData.hiddenTextures)
        local alphaCount  = countKeys(profileData.frameAlphas)
        local combatCount = countKeys(profileData.combatHideFrames)
        local oocCount    = countKeys(profileData.oocHideFrames)
        local condCount   = countKeys(profileData.condHides)

        local row = tc.profileRowPool[i]
        if not row then
            row = CreateFrame("Frame", nil, card)
            row:EnableMouse(true)

            local hoverTex = row:CreateTexture(nil, "BACKGROUND")
            hoverTex:SetAllPoints()
            hoverTex:SetTexture("Interface\\Buttons\\WHITE8X8")
            hoverTex:SetVertexColor(ACCENT_R, ACCENT_G, ACCENT_B, 0)
            row._hoverTex = hoverTex

            local sep = row:CreateTexture(nil, "ARTWORK")
            sep:SetHeight(1)
            sep:SetPoint("TOPLEFT", row, "TOPLEFT", 8, 0)
            sep:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, 0)
            sep:SetColorTexture(0.19, 0.19, 0.22, 0.6)
            row._sep = sep

            local activeBar = row:CreateTexture(nil, "ARTWORK")
            activeBar:SetWidth(3)
            activeBar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -6)
            activeBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 6)
            activeBar:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)
            row._activeBar = activeBar

            local nameLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            nameLabel:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
            nameLabel:SetJustifyH("LEFT")
            nameLabel:SetWordWrap(false)
            row._nameLabel = nameLabel

            local info = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            info:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -3)
            info:SetJustifyH("LEFT")
            info:SetWordWrap(false)
            row._info = info

            -- Buttons call through row._onX so the pooled buttons keep one
            -- stable OnClick trampoline
            local delBtn = CreateStyledButton(row, 64, 22, L["UI_BTN_DEL"] or "Delete", function()
                if row._onDelete then row._onDelete() end
            end)
            delBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            StyleDanger(delBtn)
            row._delBtn = delBtn

            local exportBtn = CreateStyledButton(row, 76, 22, L["UI_BTN_EXPORT"] or "Export", function()
                if row._onExport then row._onExport() end
            end)
            exportBtn:SetPoint("RIGHT", delBtn, "LEFT", -6, 0)
            row._exportBtn = exportBtn

            local copyBtn = CreateStyledButton(row, 72, 22, L["UI_BTN_COPY"] or "Copy", function()
                if row._onCopy then row._onCopy() end
            end)
            copyBtn:SetPoint("RIGHT", exportBtn, "LEFT", -6, 0)
            row._copyBtn = copyBtn

            local loadBtn = CreateStyledButton(row, 62, 22, L["UI_BTN_LOAD"] or "Load", function()
                if row._onLoad then row._onLoad() end
            end)
            loadBtn:SetPoint("RIGHT", copyBtn, "LEFT", -6, 0)
            row._loadBtn = loadBtn

            tc.profileRowPool[i] = row
        end

        row:SetSize(RW, ROW_H)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -inner)
        if i == 1 then row._sep:Hide() else row._sep:Show() end
        row._nameLabel:SetWidth(RW - 12 - 306)      -- clear of the four buttons
        row._info:SetWidth(RW - 12 - 306)

        local isActive = (self.db.activeProfile == profileName)
        if isActive then row._activeBar:Show() else row._activeBar:Hide() end

        row:SetScript("OnEnter", function(rowSelf)
            rowSelf._hoverTex:SetVertexColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.07)
            -- Content breakdown tooltip
            GameTooltip:SetOwner(rowSelf, "ANCHOR_RIGHT")
            GameTooltip:AddLine(profileName, ACCENT_R, ACCENT_G, ACCENT_B)
            GameTooltip:AddLine((L["UI_FRAMES_LOWER"] or "frames") .. ": " .. frameCount, 1, 1, 1)
            if cvarCount > 0 then GameTooltip:AddLine("CVars: " .. cvarCount, 1, 1, 1) end
            if texCount > 0 then GameTooltip:AddLine((L["UI_TEXTURES_LOWER"] or "textures") .. ": " .. texCount, 1, 1, 1) end
            if alphaCount > 0 then GameTooltip:AddLine("Alpha: " .. alphaCount, 1, 1, 1) end
            if combatCount > 0 then GameTooltip:AddLine((L["CFG_COMBAT_HIDE"] or "Combat Auto-Hide") .. ": " .. combatCount, 1, 0.4, 0.3) end
            if oocCount > 0 then GameTooltip:AddLine((L["CFG_OOC_HIDE"] or "Out-of-Combat Auto-Hide") .. ": " .. oocCount, 0.3, 0.8, 1) end
            if condCount > 0 then GameTooltip:AddLine((L["UI_COND_HIDES"] or "Conditional hides") .. ": " .. condCount, 1, 0.8, 0.2) end
            if profileData.savedTime then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(date("%Y-%m-%d %H:%M", profileData.savedTime), 0.5, 0.5, 0.5)
            end
            GameTooltip:AddLine(L["PROF_HINT"], 0.55, 0.55, 0.6, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(rowSelf)
            rowSelf._hoverTex:SetVertexColor(ACCENT_R, ACCENT_G, ACCENT_B, 0)
            GameTooltip:Hide()
        end)
        -- a click on the row puts its name into the field above
        row:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" and tc.inputBox then tc.inputBox:SetText(profileName) end
        end)

        -- name line: name, "active", the situations it switches in for
        local tags = isActive and ("  |cff00ff66" .. L["PROF_ACTIVE"] .. "|r") or ""
        for _, ctx in ipairs(self.AUTO_PROFILE_CONTEXTS) do
            if self:GetAutoProfile(ctx) == profileName then
                tags = tags .. "  |cff66aaff[" .. (L["AUTO_CTX_" .. strupper(ctx)] or ctx) .. "]|r"
            end
        end
        for _, spec in ipairs(self:GetSpecList()) do
            if self:GetSpecAutoProfile(spec.id) == profileName then
                tags = tags .. "  |cff66aaff[" .. spec.name .. "]|r"
            end
        end
        row._nameLabel:SetText(ACCENT_HEX .. profileName .. "|r" .. tags)

        -- info line: what is in it
        local info = "|cff8a8a96" .. frameCount .. " " .. (L["UI_FRAMES_LOWER"] or "frames") .. "|r"
        if cvarCount > 0 then info = info .. "  |cff8a8a96CVars " .. cvarCount .. "|r" end
        if combatCount > 0 then info = info .. "  |cfffe4422C" .. combatCount .. "|r" end
        if oocCount > 0 then info = info .. "  |cff44ccffO" .. oocCount .. "|r" end
        if condCount > 0 then info = info .. "  |cffffcc00+" .. condCount .. "|r" end
        if profileData.savedTime then
            info = info .. "  |cff5c5c66" .. date("%d.%m.%Y %H:%M", profileData.savedTime) .. "|r"
        end
        row._info:SetText(info)

        row._onLoad = function()
            HA:LoadProfile(profileName)
            if tc.inputBox then tc.inputBox:SetText(profileName) end
            HA:RefreshProfileList()
        end
        row._onCopy = function() HA:CopyProfile(profileName) end
        row._onExport = function() HA:ExportProfile(profileName) end
        row._onDelete = function()
            HA._pendingDeleteProfile = profileName
            StaticPopupDialogs["HIDEANYTHING_CONFIRM_DELETE_PROFILE"].text = (L["UI_CONFIRM_DELETE_PROFILE"] or "Delete profile |cffff4444%s|r?"):format(profileName)
            StaticPopupDialogs["HIDEANYTHING_CONFIRM_DELETE_PROFILE"].button1 = L["UI_CONFIRM_YES"]
            StaticPopupDialogs["HIDEANYTHING_CONFIRM_DELETE_PROFILE"].button2 = L["UI_CONFIRM_NO"]
            StaticPopup_Show("HIDEANYTHING_CONFIRM_DELETE_PROFILE")
        end

        row:Show()
        inner = inner + ROW_H
    end

    card:SetHeight(inner + 6)
    self:RefreshPresetButtons()              -- also lays the page out
end

---------------------------------------------------------------------------
-- BUILD: Tab 4 - About
--
-- Header, four tiles (hidden frames, profiles, catalog size, lock mode;
-- refreshed whenever the tab is shown), then cards: info & community,
-- features, commands, actions.
---------------------------------------------------------------------------
local function BuildAboutTab(parent)
    local L = HA.L
    local tc = tabContents[4]
    local pw = parent:GetWidth()
    local RW = pw - 20

    local header = CreatePageHeader(parent, pw, 0)
    local y = -(header:_Set("Interface\\Icons\\INV_Misc_Eye_02",
        "|cff00c761Hide|r|cffffffffAnything|r  |cff707078v" .. tostring(HA.version) .. "|r",
        "Hide Anything " .. (L["ABOUT_DESC"] or "")) + 10)

    local function plain(text) return (tostring(text or ""):gsub(":%s*$", "")) end

    ---------------------------------------------------------------------
    -- Tiles
    ---------------------------------------------------------------------
    local gap = 8
    local tw = math.floor((pw - gap * 3) / 4)
    local tHidden = CreateTile(parent, tw, 50, L["CFG_OV_HIDDEN"], L["CFG_OV_GOTO_FRAMES"], function() HA:SelectTab(1) end)
    local tProfiles = CreateTile(parent, tw, 50, L["UI_PROFILES"], L["CFG_OV_GOTO_PROFILES"], function() HA:SelectTab(2) end)
    local tCatalog = CreateTile(parent, tw, 50, L["ABOUT_TILE_CATALOG"], L["CFG_OV_GOTO_FRAMES"], function() HA:SelectTab(1) end)
    local tLock = CreateTile(parent, tw, 50, L["CFG_LOCK_MODE"], L["ABOUT_TILE_LOCK_TT"], function() HA:SelectTab(3) end)
    for i, t in ipairs({ tHidden, tProfiles, tCatalog, tLock }) do
        t:SetPoint("TOPLEFT", parent, "TOPLEFT", (i - 1) * (tw + gap), y)
    end
    y = y - 50 - 10

    tc.refresh = function()
        tHidden._value:SetText(tostring(HA:GetHiddenCount()))
        local profileCount = 0
        for _ in pairs(HA.db and HA.db.profiles or {}) do profileCount = profileCount + 1 end
        tProfiles._value:SetText(tostring(profileCount))
        local catalogCount = 0
        for _, entry in ipairs(HA.FRAME_CATALOG) do
            if not entry.section and HA:IsEntryAvailable(entry) then catalogCount = catalogCount + 1 end
        end
        tCatalog._value:SetText(tostring(catalogCount))
        if HA:GetSetting("locked") then
            tLock._value:SetText("|cffff6644" .. L["CFG_OV_ON"] .. "|r")
        else
            tLock._value:SetText("|cff707078" .. L["CFG_OV_OFF"] .. "|r")
        end
    end
    tc.refresh()

    local function Card(title, height)
        local card = CreateStaticCard(parent, title)
        card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
        card:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y)
        card:SetHeight(height)
        y = y - height - 10
        return card
    end

    ---------------------------------------------------------------------
    -- Info & community
    ---------------------------------------------------------------------
    local edName = HA.EDITION_NAMES[HA.edition] or "Unknown"
    local edColor = HA.EDITION_COLORS[HA.edition] or "888888"
    local clientVer = GetBuildInfo()
    local infoLines = {
        { plain(L["ABOUT_AUTHOR"] or "Author"), "|cffffffffJugoBetrugoTV|r" },
        { plain(L["CFG_EDITION_LABEL"] or "Edition"), "|cff" .. edColor .. edName .. "|r"
            .. (clientVer and ("  |cff707078" .. clientVer .. "  (" .. tostring(HA.tocVersion or 0) .. ")|r") or "") },
        -- third field: the link a click puts into a copy window (the game
        -- cannot open a browser)
        { "|cffff8a00Wago|r", "|cffccccccaddons.wago.io/addons/hide-anything|r", HA.LINKS.wago },
        { "|cffeeeeeeGitHub|r", "|cffccccccgithub.com/JugoBetrugoTV/HideAnything|r", HA.LINKS.github },
        { "|cff9146ffTwitch|r", "|cffcccccctwitch.tv/JugoBetrugoTV|r", "https://twitch.tv/JugoBetrugoTV" },
        { "|cff5865f2Discord|r", "|cffccccccdiscord.gg/rv2BsbE|r", "https://discord.gg/rv2BsbE" },
    }
    local info = Card(L["ABOUT_SEC_INFO"], 26 + #infoLines * 18 + 8)
    for i, line in ipairs(infoLines) do
        local k = info:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        k:SetPoint("TOPLEFT", info, "TOPLEFT", 16, -26 - (i - 1) * 18)
        k:SetWidth(110)
        k:SetJustifyH("LEFT")
        k:SetTextColor(0.55, 0.55, 0.6)
        k:SetText(line[1])
        local v = info:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        v:SetPoint("TOPLEFT", info, "TOPLEFT", 130, -26 - (i - 1) * 18)
        v:SetWidth(RW - 130)
        v:SetJustifyH("LEFT")
        v:SetWordWrap(false)
        v:SetText(line[2])
        if line[3] then
            local url, title = line[3], line[1]
            local hit = CreateFrame("Button", nil, info)
            hit:SetPoint("TOPLEFT", info, "TOPLEFT", 12, -24 - (i - 1) * 18)
            hit:SetPoint("TOPRIGHT", info, "TOPRIGHT", -12, -24 - (i - 1) * 18)
            hit:SetHeight(18)
            hit:SetScript("OnClick", function() HA:ShowExportDialog(url, title) end)
            hit:SetScript("OnEnter", function(selfBtn)
                GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
                GameTooltip:AddLine(url, 1, 1, 1)
                GameTooltip:AddLine(L["ABOUT_LINK_COPY_TT"], 0.55, 0.55, 0.6, true)
                GameTooltip:Show()
            end)
            hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end

    ---------------------------------------------------------------------
    -- Features (two columns)
    ---------------------------------------------------------------------
    local features = {}
    for i = 1, 20 do
        local f = L["ABOUT_F" .. i]
        if f and f ~= "ABOUT_F" .. i then features[#features + 1] = f end
    end
    local rows = math.ceil(#features / 2)
    local feat = Card(plain(L["ABOUT_FEATURES"]), 26 + rows * 18 + 8)
    local colW = math.floor((RW - 10) / 2)
    for i, f in ipairs(features) do
        local col = (i - 1) % 2
        local r = math.floor((i - 1) / 2)
        local fl = feat:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fl:SetPoint("TOPLEFT", feat, "TOPLEFT", 16 + col * (colW + 10), -26 - r * 18)
        fl:SetWidth(colW - 10)
        fl:SetJustifyH("LEFT")
        fl:SetWordWrap(false)
        fl:SetText("|cff00c761>|r  |cffcccccc" .. f .. "|r")
    end

    ---------------------------------------------------------------------
    -- Commands: taken from the /hide help texts
    ---------------------------------------------------------------------
    local cmdKeys = { "HELP_TOGGLE", "HELP_HIDE", "HELP_SHOW", "HELP_SHOW_ALL", "HELP_LIST", "HELP_PROFILE",
                      "HELP_ALPHA", "HELP_PEEK", "HELP_FOCUS", "HELP_FAV", "HELP_ID", "HELP_ROLLBACK", "HELP_DOCTOR", "HELP_STATUS" }
    local cmds = {}
    for _, key in ipairs(cmdKeys) do
        local s = L[key]
        if type(s) == "string" and s ~= key then
            local cmd = s:match("^|c%x%x%x%x%x%x%x%x(.-)|r")
            local desc = s:gsub("^|c%x%x%x%x%x%x%x%x.-|r%s*%-%s*", "")
            if cmd then cmds[#cmds + 1] = { cmd, desc } end
        end
    end
    local cmdCard = Card(plain(L["ABOUT_COMMANDS_LABEL"]), 26 + #cmds * 16 + 8)
    for i, c in ipairs(cmds) do
        local cl = cmdCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cl:SetPoint("TOPLEFT", cmdCard, "TOPLEFT", 16, -26 - (i - 1) * 16)
        cl:SetWidth(170)
        cl:SetJustifyH("LEFT")
        cl:SetWordWrap(false)
        cl:SetText(ACCENT_HEX .. c[1] .. "|r")
        local cd = cmdCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cd:SetPoint("TOPLEFT", cmdCard, "TOPLEFT", 192, -26 - (i - 1) * 16)
        cd:SetWidth(RW - 186)
        cd:SetJustifyH("LEFT")
        cd:SetWordWrap(false)
        cd:SetText("|cff8a8a96" .. c[2] .. "|r")
    end

    ---------------------------------------------------------------------
    -- Actions
    ---------------------------------------------------------------------
    local acts = Card(L["CFG_OV_ACTIONS"], 26 + 26 + 10)
    local specs = {
        { L["UI_FRAMES"] or "Frames", function() HA:SelectTab(1) end },
        { L["UI_BTN_SHOW_ALL"], function()
            HA:ShowAllFrames(true)   -- the panel may restore frames even when locked
            panel:Hide()
        end },
        { L["UI_BTN_STATUS"] or "Status", function()
            HA:PrintStatus()
            panel:Hide()
        end },
    }
    if HA.ShowBugReport then
        specs[#specs + 1] = { L["ABOUT_BTN_BUG"], function() HA:ShowBugReport() end }
    end
    local bw = math.floor((RW - 6 * (#specs - 1)) / #specs)
    for i, spec in ipairs(specs) do
        local b = CreateStyledButton(acts, bw, 26, spec[1], spec[2])
        b:SetPoint("TOPLEFT", acts, "TOPLEFT", 10 + (i - 1) * (bw + 6), -28)
    end

    parent:SetHeight(math.abs(y) + 6)
end

---------------------------------------------------------------------------
-- Build everything
---------------------------------------------------------------------------
local function BuildPanel()
    local L = HA.L

    titleText:SetText("|cff00c761Hide|r|cffffffffAnything|r")
    versionText:SetText("v" .. HA.version)

    local tabNames = { L["UI_FRAMES"], L["UI_PROFILES"], L["CFG_HEADER_SETTINGS"], L["UI_ABOUT"] }
    local tabIcons = {
        "Interface\\Icons\\INV_Misc_Eye_02",
        "Interface\\Icons\\INV_Scroll_03",
        "Interface\\Icons\\INV_Misc_Gear_01",
        "Interface\\Icons\\INV_Misc_QuestionMark",
    }
    local tabWidth = (PANEL_WIDTH - INSET * 2) / #tabNames
    for i, name in ipairs(tabNames) do
        local tab = CreateTab(i, name, tabIcons[i])
        tab:SetSize(tabWidth, TAB_HEIGHT)
        tab:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET + (i - 1) * tabWidth, -42)
        CreateTabContent(i)
    end

    BuildFramesTab(tabContents[1].child)
    BuildProfilesTab(tabContents[2].child)
    BuildSettingsTab(tabContents[3].child)
    BuildAboutTab(tabContents[4].child)

    HA:SelectTab(1)
end

---------------------------------------------------------------------------
-- Static popup for reset confirmation
---------------------------------------------------------------------------
StaticPopupDialogs["HIDEANYTHING_CONFIRM_DELETE_PROFILE"] = {
    text    = "",
    button1 = "",
    button2 = "",
    OnAccept = function()
        if HA._pendingDeleteProfile then
            HA:DeleteProfile(HA._pendingDeleteProfile, true)
            HA:RefreshProfileList()
            HA._pendingDeleteProfile = nil
        end
    end,
    timeout        = 0,
    whileDead      = true,
    hideOnEscape   = true,
    preferredIndex = 3,
}

-- Resets the options only; hidden frames, profiles and presets stay as they are
StaticPopupDialogs["HIDEANYTHING_CONFIRM_RESET_SETTINGS"] = {
    text    = "",
    button1 = "",
    button2 = "",
    OnAccept = function()
        HA:ResetSettings()
        HA:RefreshSettingsRows()
        HA:RefreshFrameList()
        HA:Print(HA.L["CFG_RESET_SETTINGS_DONE"])
    end,
    timeout        = 0,
    whileDead      = true,
    hideOnEscape   = true,
    preferredIndex = 3,
}

StaticPopupDialogs["HIDEANYTHING_CONFIRM_RESET"] = {
    text    = "",
    button1 = "",
    button2 = "",
    OnAccept = function()
        HA:ConfirmReset()
        HA:RefreshFrameList()
        HA:RefreshProfileList()
    end,
    timeout        = 0,
    whileDead      = true,
    hideOnEscape   = true,
    preferredIndex = 3,
}

---------------------------------------------------------------------------
-- Toggle options panel
---------------------------------------------------------------------------
function HA:ToggleOptionsPanel()
    if not panel.initialized then
        BuildPanel()
        panel.initialized = true
    end

    if panel:IsShown() then
        panel:Hide()
    else
        local L = self.L
        StaticPopupDialogs["HIDEANYTHING_CONFIRM_RESET"].text    = L["UI_CONFIRM_RESET"]
        StaticPopupDialogs["HIDEANYTHING_CONFIRM_RESET"].button1 = L["UI_CONFIRM_YES"]
        StaticPopupDialogs["HIDEANYTHING_CONFIRM_RESET"].button2 = L["UI_CONFIRM_NO"]

        self:ApplyWindowScale()
        self:RefreshFrameList()
        self:RefreshProfileList()
        panel:Show()
    end
end

---------------------------------------------------------------------------
-- Register a category under ESC > Options > AddOns (all editions)
-- Gives the addon a visible entry there (a frequent point of confusion -
-- the main config is a custom movable window) with a button that opens it.
---------------------------------------------------------------------------
function HA:RegisterSettingsCategory()
    if self._settingsRegistered then return end
    local L = self.L

    local p = CreateFrame("Frame", "HideAnythingSettingsPanel", UIParent)
    p.name = "Hide Anything"  -- used as the label by the Classic options API

    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cff00cc66Hide|r |cffffffffAnything|r")

    local desc = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText(L["SETTINGS_PANEL_DESC"] or "Hide Anything uses its own movable configuration window. Click below or type /hide to open it.")

    local openBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    openBtn:SetSize(220, 26)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18)
    openBtn:SetText(L["SETTINGS_PANEL_OPEN"] or "Open Configuration")
    openBtn:SetScript("OnClick", function()
        -- Close the settings frame first so the DIALOG-strata panel is visible
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        if not panel:IsShown() then HA:ToggleOptionsPanel() end
    end)

    local hint = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", openBtn, "BOTTOMLEFT", 2, -14)
    hint:SetText("|cff808080/hide  -  /hideanything|r")

    -- Retail (Settings API, 10.0+) or Classic (InterfaceOptions) registration
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, p, "Hide Anything")
        if ok and category then
            category.ID = "HideAnything"
            pcall(Settings.RegisterAddOnCategory, category)
            self._settingsCategory = category
        end
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, p)
    end

    self._settingsRegistered = true
end

---------------------------------------------------------------------------
-- Export dialog
---------------------------------------------------------------------------
function HA:ShowExportDialog(data, titleText)
    local L = self.L   -- was missing: the dialog title read a nil global and threw

    -- Destroy previous export dialog to prevent memory leak
    local old = _G["HideAnythingExportFrame"]
    if old then old:Hide(); old:SetParent(nil) end
    local dialog = CreateFrame("Frame", "HideAnythingExportFrame", UIParent, "BackdropTemplate")
    dialog:SetSize(440, 280)
    dialog:SetPoint("CENTER")
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:SetBackdrop(BD_POPUP)
    dialog:SetBackdropColor(0.08, 0.08, 0.10, 0.97)
    dialog:SetBackdropBorderColor(0.25, 0.25, 0.28, 1)

    -- Accent stripe
    local stripe = dialog:CreateTexture(nil, "OVERLAY")
    stripe:SetHeight(2)
    stripe:SetPoint("TOPLEFT", dialog, "TOPLEFT", 4, -4)
    stripe:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -4, -4)
    stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)

    local title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16)
    title:SetText("|cff00c761" .. (titleText or L["UI_EXPORT_TITLE"] or "Export Profile") .. "|r")

    local sf = CreateFrame("ScrollFrame", nil, dialog, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 16, -44)
    sf:SetPoint("BOTTOMRIGHT", -32, 48)

    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(380)
    eb:SetText(data)
    eb:HighlightText()
    eb:SetAutoFocus(true)
    sf:SetScrollChild(eb)

    -- Re-select all text whenever user clicks into the editbox
    eb:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)

    -- Hint label
    local hint = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 46)
    hint:SetText("|cff555560Ctrl+C " .. (HA.L["UI_EXPORT_HINT"] or "to copy") .. "|r")

    local btn = CreateStyledButton(dialog, 90, 26, HA.L["UI_BTN_CLOSE"], function()
        dialog:Hide()
    end)
    btn:SetPoint("BOTTOM", 0, 14)

    eb:SetScript("OnEscapePressed", function() dialog:Hide() end)
end

---------------------------------------------------------------------------
-- Import dialog
---------------------------------------------------------------------------
function HA:ShowImportDialog()
    -- Destroy previous import dialog to prevent memory leak
    local old = _G["HideAnythingImportFrame"]
    if old then old:Hide(); old:SetParent(nil) end
    local dialog = CreateFrame("Frame", "HideAnythingImportFrame", UIParent, "BackdropTemplate")
    dialog:SetSize(440, 280)
    dialog:SetPoint("CENTER")
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:SetBackdrop(BD_POPUP)
    dialog:SetBackdropColor(0.08, 0.08, 0.10, 0.97)
    dialog:SetBackdropBorderColor(0.25, 0.25, 0.28, 1)

    -- Accent stripe
    local stripe = dialog:CreateTexture(nil, "OVERLAY")
    stripe:SetHeight(2)
    stripe:SetPoint("TOPLEFT", dialog, "TOPLEFT", 4, -4)
    stripe:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -4, -4)
    stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)

    local title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16)
    title:SetText("|cff00c761" .. (HA.L["UI_IMPORT_TITLE"] or "Import Profile") .. "|r")

    local sf = CreateFrame("ScrollFrame", nil, dialog, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 16, -44)
    sf:SetPoint("BOTTOMRIGHT", -32, 48)

    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(380)
    eb:SetAutoFocus(true)
    sf:SetScrollChild(eb)

    local importBtn = CreateStyledButton(dialog, 90, 26, HA.L["UI_BTN_IMPORT"], function()
        HA:ImportProfile(eb:GetText())
        dialog:Hide()
        HA:RefreshProfileList()
    end)
    importBtn:SetPoint("BOTTOMLEFT", 70, 14)

    local closeBtn = CreateStyledButton(dialog, 90, 26, HA.L["UI_BTN_CLOSE"], function()
        dialog:Hide()
    end)
    closeBtn:SetPoint("BOTTOMRIGHT", -70, 14)

    eb:SetScript("OnEscapePressed", function() dialog:Hide() end)
end

---------------------------------------------------------------------------
-- ESC to close
---------------------------------------------------------------------------
tinsert(UISpecialFrames, "HideAnythingOptionsFrame")

---------------------------------------------------------------------------
-- Keyboard navigation
---------------------------------------------------------------------------
panel:EnableKeyboard(true)
if not InCombatLockdown() then
    panel:SetPropagateKeyboardInput(true)
end

panel:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then return end
    -- Only handle when panel is shown and no editbox is focused
    if not self:IsShown() then return end
    local focus = GetCurrentKeyBoardFocus()
    if focus then
        self:SetPropagateKeyboardInput(true)
        return
    end

    if key == "TAB" then
        -- Cycle tabs
        self:SetPropagateKeyboardInput(false)
        local nextTab = (activeTab or 1) % #tabs + 1
        HA:SelectTab(nextTab)
    elseif key == "F" and IsControlKeyDown() then
        -- Focus search box
        self:SetPropagateKeyboardInput(false)
        local searchBox = _G["HideAnythingSearchBox"]
        if searchBox then searchBox:SetFocus() end
    elseif key == "Z" and IsControlKeyDown() then
        self:SetPropagateKeyboardInput(false)
        HA:Undo()
    elseif key == "Y" and IsControlKeyDown() then
        self:SetPropagateKeyboardInput(false)
        HA:Redo()
    elseif key == "P" and IsControlKeyDown() then
        self:SetPropagateKeyboardInput(false)
        HA:ToggleFramePicker()
    else
        self:SetPropagateKeyboardInput(true)
    end
end)
