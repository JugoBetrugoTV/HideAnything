--[[
    HideAnything - FrameSelector.lua
    Frame picker: hover over any UI element to identify and hide it.
    Toggle with /hide picker or right-click the floating button.
]]

local AddonName, HA = ...

---------------------------------------------------------------------------
-- Picker overlay frame
---------------------------------------------------------------------------
local picker = CreateFrame("Frame", "HideAnythingFramePicker", UIParent)
picker:SetFrameStrata("FULLSCREEN_DIALOG")
picker:SetFrameLevel(500)
picker:SetAllPoints()
picker:EnableMouse(true)
-- The overlay must catch CLICKS but not hover. If it takes hover too it is the
-- topmost mouse focus everywhere, and GetMouseFoci() can never report the
-- frame the user is actually pointing at.
if picker.SetMouseMotionEnabled then
    picker:SetMouseMotionEnabled(false)
end
picker:Hide()

-- Highlight box around hovered frame
local highlight = CreateFrame("Frame", nil, picker, "BackdropTemplate")
highlight:SetBackdrop({
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
highlight:SetBackdropBorderColor(0, 0.78, 0.38, 0.9)
highlight:Hide()

local highlightGlow = highlight:CreateTexture(nil, "BACKGROUND")
highlightGlow:SetAllPoints()
highlightGlow:SetTexture("Interface\\Buttons\\WHITE8X8")
highlightGlow:SetColorTexture(0, 0.78, 0.38, 0.12)

-- Name label
local nameLabel = picker:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
nameLabel:SetPoint("TOP", picker, "TOP", 0, -20)

-- Instruction label
local instructionLabel = picker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
instructionLabel:SetPoint("TOP", nameLabel, "BOTTOM", 0, -6)
instructionLabel:SetTextColor(0.7, 0.7, 0.7)

-- Semi-transparent background to indicate picker mode
local bg = picker:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetTexture("Interface\\Buttons\\WHITE8X8")
bg:SetColorTexture(0, 0, 0, 0.15)

-- A plain clickable way out. Right-click and ESC both depend on the client
-- delivering that button / key to this overlay; a left click on a button is
-- the one input that is guaranteed to work, so there is always an exit.
local cancelBtn = CreateFrame("Button", "HideAnythingPickerCancel", picker, "BackdropTemplate")
cancelBtn:SetSize(120, 24)
cancelBtn:SetPoint("TOP", instructionLabel, "BOTTOM", 89, -10)
cancelBtn:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 10,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
})
cancelBtn:SetBackdropColor(0.25, 0.06, 0.06, 0.9)
cancelBtn:SetBackdropBorderColor(0.8, 0.2, 0.2, 0.9)
local cancelLabel = cancelBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
cancelLabel:SetPoint("CENTER")
cancelBtn:SetScript("OnEnter", function(self) self:SetBackdropColor(0.45, 0.1, 0.1, 1) end)
cancelBtn:SetScript("OnLeave", function(self) self:SetBackdropColor(0.25, 0.06, 0.06, 0.9) end)
cancelBtn:SetScript("OnClick", function() HA:DeactivateFramePicker() end)

-- Switch between the grid (every frame at once) and plain hover picking
local modeBtn = CreateFrame("Button", "HideAnythingPickerMode", picker, "BackdropTemplate")
modeBtn:SetSize(170, 24)
modeBtn:SetPoint("TOPRIGHT", cancelBtn, "TOPLEFT", -8, 0)
modeBtn:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 10,
    insets   = { left = 2, right = 2, top = 2, bottom = 2 },
})
modeBtn:SetBackdropColor(0.05, 0.20, 0.12, 0.9)
modeBtn:SetBackdropBorderColor(0, 0.78, 0.38, 0.9)
local modeLabel = modeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
modeLabel:SetPoint("CENTER")
modeBtn:SetScript("OnEnter", function(self) self:SetBackdropColor(0.08, 0.32, 0.20, 1) end)
modeBtn:SetScript("OnLeave", function(self) self:SetBackdropColor(0.05, 0.20, 0.12, 0.9) end)
modeBtn:SetScript("OnClick", function() HA:SetPickerGridMode(not HA:IsPickerGridMode()) end)

-- keep both buttons above the grid boxes
cancelBtn:SetFrameLevel(900)
modeBtn:SetFrameLevel(900)

---------------------------------------------------------------------------
-- Frame identifier (hover mode): a small list next to the cursor naming
-- EVERY named frame under it, innermost first - also frames that ignore the
-- mouse and frames that are not in the catalog, which the plain hover pick
-- cannot reach. One entry is marked; the mouse wheel or Up/Down marks
-- another, a click hides it, Shift-click adds it to the Own frames list.
-- The list takes no mouse input, so it never gets in the way of the pick.
---------------------------------------------------------------------------
local ID_ROWS  = 10
local ID_ROW_H = 16

local idPanel = CreateFrame("Frame", nil, picker, "BackdropTemplate")
idPanel:SetSize(450, 40)
idPanel:SetFrameLevel(950)
idPanel:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets   = { left = 3, right = 3, top = 3, bottom = 3 },
})
idPanel:SetBackdropColor(0.04, 0.04, 0.06, 0.94)
idPanel:SetBackdropBorderColor(0, 0.78, 0.38, 0.8)
idPanel:EnableMouse(false)
idPanel:Hide()

local idTitle = idPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
idTitle:SetPoint("TOPLEFT", idPanel, "TOPLEFT", 10, -8)
idTitle:SetTextColor(0, 0.78, 0.38)

local idEmpty = idPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
idEmpty:SetPoint("TOPLEFT", idPanel, "TOPLEFT", 10, -26)
idEmpty:SetWidth(430)
idEmpty:SetJustifyH("LEFT")
idEmpty:SetTextColor(0.6, 0.6, 0.65)
idEmpty:Hide()

local idRows = {}
for i = 1, ID_ROWS do
    local y = -8 - ID_ROW_H * i
    local nameFs = idPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFs:SetPoint("TOPLEFT", idPanel, "TOPLEFT", 10, y)
    nameFs:SetWidth(262)
    nameFs:SetJustifyH("LEFT")
    nameFs:SetWordWrap(false)
    local infoFs = idPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    infoFs:SetPoint("TOPRIGHT", idPanel, "TOPRIGHT", -10, y)
    infoFs:SetWidth(166)
    infoFs:SetJustifyH("RIGHT")
    infoFs:SetWordWrap(false)
    idRows[i] = { name = nameFs, info = infoFs }
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local currentFrameName = nil
local currentFrame = nil
local isProtected = false
local rightWasDown = false   -- edge detection for the right mouse button
local gridMode = false       -- true: every frame outlined at once, false: hover picking
local gridTick = 0           -- counts 100ms steps between grid refreshes
local idStack = {}           -- identifier: { name, frame, area, w, h } innermost first
local idSel = 1              -- the marked entry of idStack
local snapshot = nil         -- every named frame (rebuilt every few seconds)
local snapTick = 0           -- counts 100ms steps between snapshot rebuilds
local SNAP_EVERY = 30        -- 3 seconds

---------------------------------------------------------------------------
-- Find the top-level named frame under cursor
---------------------------------------------------------------------------
-- GetMouseFocus() was deprecated in 11.0 and removed in 12.0; GetMouseFoci()
-- returns an array of focused frames. Use whichever the running client provides.
-- The picker itself is a full-screen mouse-enabled overlay, so it is always
-- the topmost focus. Taking foci[1] would therefore always return the picker
-- and never the frame the user is actually pointing at - walk the list and
-- return the first entry that is not one of our own overlays.
local OWN_FRAMES = {
    ["HideAnythingFramePicker"]  = true,
    ["HideAnythingHighlighter"]  = true,
    ["HideAnythingOptionsFrame"] = true,
    ["HideAnythingAlphaPopup"]   = true,
    ["HideAnythingPickerCancel"] = true,
    ["HideAnythingPickerMode"]   = true,
}

local function IsOwnOverlay(f)
    if not f or not f.GetName then return false end
    local n = f:GetName()
    return n ~= nil and OWN_FRAMES[n] == true
end

local function GetCursorFocus()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        if foci then
            for _, f in ipairs(foci) do
                if not IsOwnOverlay(f) then return f end
            end
        end
        return nil
    elseif GetMouseFocus then
        local f = GetMouseFocus()
        if IsOwnOverlay(f) then return nil end
        return f
    end
    return nil
end

---------------------------------------------------------------------------
-- Position-based lookup (safety net)
--
-- GetMouseFoci() returns only the TOPMOST region under the cursor (plus
-- frames that propagate mouse input). This overlay covers the whole screen,
-- so unless it lets hover through, the list holds nothing but the overlay and
-- no frame can ever be found. Whenever the game's own hit test comes back
-- empty, look the catalog frames up by position instead and take the
-- smallest visible one under the cursor.
---------------------------------------------------------------------------
local candidateNames = nil

local function GetCandidateNames()
    if candidateNames then return candidateNames end
    candidateNames = {}
    for _, entry in ipairs(HA.FRAME_CATALOG or {}) do
        local n = entry.name
        if n and not OWN_FRAMES[n] and n ~= "UIParent" and n ~= "WorldFrame" then
            candidateNames[#candidateNames + 1] = n
        end
    end
    return candidateNames
end

local function FindCatalogFrameUnderCursor()
    local cx, cy = GetCursorPosition()
    local names = GetCandidateNames()
    local bestName, bestFrame, bestArea
    for i = 1, #names do
        local frame = HA:GetFrameByName(names[i])
        if frame and frame.IsShown and frame:IsShown() then
            local left, bottom, width, height = frame:GetRect()
            if left and width and width > 0 and height > 0 then
                local s = frame:GetEffectiveScale()
                local x, y = cx / s, cy / s
                if x >= left and x <= left + width and y >= bottom and y <= bottom + height then
                    local area = width * height * s * s   -- screen pixels, so scales compare
                    if not bestArea or area < bestArea then
                        bestName, bestFrame, bestArea = names[i], frame, area
                    end
                end
            end
        end
    end
    return bestName, bestFrame
end

local function GetNamedFrameUnderCursor()
    local frame = GetCursorFocus()
    if not frame or frame == WorldFrame or frame == UIParent then
        return FindCatalogFrameUnderCursor()
    end

    -- Walk up parent chain to find a named frame
    local f = frame
    local maxDepth = 20
    while f and maxDepth > 0 do
        local name = f:GetName()
        if name and name ~= "" and name ~= "UIParent" and name ~= "WorldFrame" then
            -- Skip our own frames
            if OWN_FRAMES[name] then return nil, nil end
            return name, f
        end
        f = f:GetParent()
        maxDepth = maxDepth - 1
    end
    -- unnamed all the way up: try by position
    return FindCatalogFrameUnderCursor()
end

---------------------------------------------------------------------------
-- Identifier: every named frame under the cursor
--
-- The game's own hit test (GetMouseFoci) only knows frames that take mouse
-- input, so a frame like an arrow or a text display that ignores the mouse
-- can never be picked by hovering. Instead, keep a list of every named frame
-- (EnumerateFrames, rebuilt every few seconds while the identifier is open)
-- and test their rectangles against the cursor. Everything runs in pcall:
-- forbidden frames and odd rectangles must never break the picker.
---------------------------------------------------------------------------
local function SafeName(f) return f:GetName() end

local function BuildSnapshot()
    local list = {}
    if not EnumerateFrames then return list end
    local okFirst, f = pcall(EnumerateFrames)
    if not okFirst then return list end
    local guard = 0
    while f and guard < 250000 do
        guard = guard + 1
        local ok, name = pcall(SafeName, f)
        if ok and type(name) == "string" and name ~= "" and name ~= "UIParent" and name ~= "WorldFrame"
           and not OWN_FRAMES[name] and not name:find("^HideAnything") then
            list[#list + 1] = f
        end
        local okNext, nextFrame = pcall(EnumerateFrames, f)
        if not okNext then break end
        f = nextFrame
    end
    return list
end

-- area in screen pixels (so frames of different scales compare) and the
-- size in UIParent units, or nil when the cursor is not on the frame
local function HitTest(f, cx, cy, uiScale)
    if not f:IsVisible() then return nil end
    local left, bottom, w, h = f:GetRect()
    if not left or not w or not h or w < 1 or h < 1 then return nil end
    local s = f:GetEffectiveScale()
    local x, y = cx / s, cy / s
    if x < left or x > left + w or y < bottom or y > bottom + h then return nil end
    return w * h * s * s, w * s / uiScale, h * s / uiScale
end

local function CollectStack()
    local cx, cy = GetCursorPosition()
    local uiScale = UIParent:GetEffectiveScale()
    snapshot = snapshot or BuildSnapshot()
    local out, seen = {}, {}
    for i = 1, #snapshot do
        local f = snapshot[i]
        local ok, area, w, h = pcall(HitTest, f, cx, cy, uiScale)
        if ok and area then
            local okN, name = pcall(SafeName, f)
            if okN and name and not seen[name] then
                seen[name] = true
                out[#out + 1] = { name = name, frame = f, area = area, w = w, h = h }
            end
        end
    end
    -- what the game itself reports under the mouse (the classic hover pick):
    -- it is the marked entry by default, and it joins the list even if the
    -- snapshot is a few seconds old
    local focusName, focusFrame = GetNamedFrameUnderCursor()
    if focusName and focusFrame and not seen[focusName] then
        local ok, area, w, h = pcall(HitTest, focusFrame, cx, cy, uiScale)
        if not (ok and area) then area, w, h = math.huge, 0, 0 end
        out[#out + 1] = { name = focusName, frame = focusFrame, area = area, w = w, h = h }
    end
    table.sort(out, function(a, b)
        if a.area ~= b.area then return a.area < b.area end
        return a.name < b.name
    end)
    return out, focusName
end

local function SameStack(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i].name ~= b[i].name then return false end
    end
    return true
end

local function IsProtectedName(name)
    if HA.IsProtectedFrame then return HA:IsProtectedFrame(name) and true or false end
    return HA.PROTECTED_FRAMES and HA.PROTECTED_FRAMES[name] and true or false
end

local function RenderIdPanel()
    local L = HA.L
    local n = #idStack
    idTitle:SetText((L["PICKER_ID_TITLE"] or "Frames under the cursor (%d)"):format(n))

    local height
    if n == 0 then
        for i = 1, ID_ROWS do idRows[i].name:Hide(); idRows[i].info:Hide() end
        idEmpty:SetText(L["PICKER_ID_EMPTY"] or "No named frame here.")
        idEmpty:Show()
        local eh = idEmpty:GetStringHeight()
        if type(eh) ~= "number" or eh < 12 then eh = 12 end
        height = 26 + eh + 10
    else
        idEmpty:Hide()
        local hidden = (HA.db and HA.db.hiddenFrames) or {}
        local catalog = HA._catalogIndex or {}
        -- scroll the visible window so the marked entry is always in it
        local first = 1
        if idSel > ID_ROWS then first = idSel - ID_ROWS + 1 end
        local shown = math.min(ID_ROWS, n)
        for i = 1, ID_ROWS do
            local row, k = idRows[i], first + i - 1
            local e = (i <= shown) and idStack[k] or nil
            if e then
                local color, tag = "b0b0b8", ""
                if IsProtectedName(e.name) then
                    color, tag = "ff6666", "|cffff6666" .. (L["PICKER_TAG_PROTECTED"] or "protected") .. "|r"
                elseif hidden[e.name] then
                    color, tag = "ffcc44", "|cffffcc44" .. (L["PICKER_TAG_HIDDEN"] or "hidden") .. "|r"
                elseif catalog[e.name] then
                    tag = "|cff66aaff" .. (L["PICKER_TAG_LISTED"] or "in list") .. "|r"
                end
                if k == idSel then
                    row.name:SetText("|cff00ff66>|r |cffffffff" .. e.name .. "|r")
                else
                    row.name:SetText("   |cff" .. color .. e.name .. "|r")
                end
                local size = ""
                if e.w and e.w > 0 then
                    size = "|cff707078" .. math.floor(e.w + 0.5) .. "x" .. math.floor(e.h + 0.5) .. "|r"
                end
                row.info:SetText(tag ~= "" and (tag .. "  " .. size) or size)
                row.name:Show(); row.info:Show()
            else
                row.name:Hide(); row.info:Hide()
            end
        end
        height = 26 + shown * ID_ROW_H + 8
    end
    idPanel:SetHeight(height)

    -- next to the cursor, flipped so it stays on screen
    local cx, cy = GetCursorPosition()
    local ui = UIParent:GetEffectiveScale()
    cx, cy = cx / ui, cy / ui
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local pw = idPanel:GetWidth()
    local x, y = cx + 26, cy - 26
    if x + pw > sw then x = cx - 26 - pw end
    if x < 0 then x = 0 end
    if y - height < 0 then y = cy + 26 + height end
    if y > sh then y = sh end
    idPanel:ClearAllPoints()
    idPanel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    idPanel:Show()
end

---------------------------------------------------------------------------
-- Mark one frame: the box around it and its name at the top
---------------------------------------------------------------------------
local function MarkFrame(name, frame)
    if name and frame then
        currentFrameName = name
        currentFrame = frame

        local left, bottom, width, height = frame:GetRect()
        if left and width and width > 0 and height > 0 then
            -- GetRect is in the frame's own scale; the box is parented to UIParent
            local fs = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
            highlight:ClearAllPoints()
            highlight:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * fs - 3, bottom * fs - 3)
            highlight:SetSize(width * fs + 6, height * fs + 6)

            -- Check if protected
            isProtected = HA.PROTECTED_FRAMES[name] or false

            if isProtected then
                highlight:SetBackdropBorderColor(1, 0.2, 0.1, 0.9)
                highlightGlow:SetColorTexture(1, 0.1, 0, 0.1)
                nameLabel:SetText("|cffff4444" .. name .. "|r  |cffff6666(protected)|r")
            elseif HA.db and HA.db.hiddenFrames[name] then
                highlight:SetBackdropBorderColor(1, 0.6, 0, 0.9)
                highlightGlow:SetColorTexture(1, 0.5, 0, 0.1)
                nameLabel:SetText("|cffffaa00" .. name .. "|r  |cffffcc44(already hidden)|r")
            else
                highlight:SetBackdropBorderColor(0, 0.78, 0.38, 0.9)
                highlightGlow:SetColorTexture(0, 0.78, 0.38, 0.12)
                nameLabel:SetText("|cff00c761" .. name .. "|r")
            end
            highlight:Show()
        else
            highlight:Hide()
            currentFrameName = nil
            currentFrame = nil
        end
    else
        highlight:Hide()
        nameLabel:SetText("|cff888888" .. (HA.L["PICKER_HOVER_HINT"] or "Hover over a UI element...") .. "|r")
        currentFrameName = nil
        currentFrame = nil
        isProtected = false
    end
end

-- Mark the selected entry and redraw the list
local function ShowSelection()
    local e = idStack[idSel]
    if e then MarkFrame(e.name, e.frame) else MarkFrame(nil, nil) end
    RenderIdPanel()
end

local function UpdateHighlight()
    local stack, focusName = CollectStack()
    if not SameStack(idStack, stack) then
        -- a different set of frames: mark what the game reports under the
        -- mouse (the frame the old hover pick took), else the innermost
        idSel = 1
        if focusName then
            for i, e in ipairs(stack) do
                if e.name == focusName then idSel = i; break end
            end
        end
    end
    idStack = stack
    if idSel > #idStack then idSel = 1 end
    ShowSelection()
end

local function MoveSelection(step)
    if gridMode or #idStack == 0 then return end
    idSel = idSel + step
    if idSel < 1 then idSel = #idStack elseif idSel > #idStack then idSel = 1 end
    ShowSelection()
end

---------------------------------------------------------------------------
-- OnUpdate (throttled)
---------------------------------------------------------------------------
local elapsed = 0
local lastMouseX, lastMouseY = 0, 0
picker:SetScript("OnUpdate", function(self, dt)
    -- Watch the right button itself, every frame, independent of whether the
    -- client routes OnMouseDown to this overlay. Only a NEW press cancels, so
    -- a button still held from whatever opened the picker does not.
    local rightDown = IsMouseButtonDown and IsMouseButtonDown("RightButton") or false
    if rightDown and not rightWasDown then
        rightWasDown = true
        HA:DeactivateFramePicker()
        return
    end
    rightWasDown = rightDown

    elapsed = elapsed + dt
    if elapsed < 0.1 then return end  -- Improvement #16: 100ms throttle (was 50ms)
    elapsed = 0

    -- Combat check - auto-deactivate if combat starts
    if InCombatLockdown() then
        HA:DeactivateFramePicker()
        return
    end

    if gridMode then
        gridTick = gridTick + 1
        if gridTick >= 5 then
            gridTick = 0
            HA:RefreshPickerGrid()   -- frames move, appear and vanish
        end
        return
    end

    -- frames appear and vanish: rebuild the list of named frames now and then
    -- (and look again even when the mouse stands still)
    snapTick = snapTick + 1
    local force = false
    if snapTick >= SNAP_EVERY then
        snapTick = 0
        snapshot = nil
        force = true
    end

    -- Only run expensive highlight logic when the mouse actually moved
    local cx, cy = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    if not force and cx == lastMouseX and cy == lastMouseY then return end
    lastMouseX, lastMouseY = cx, cy

    UpdateHighlight()
end)

---------------------------------------------------------------------------
-- Grid mode: every hideable frame that exists, outlined at once
--
-- Hovering to find frames one at a time is guesswork. Here every catalog
-- frame the client actually has is drawn as a box with its name; click one to
-- hide it, click an orange one to bring it back. The window stays open so
-- several frames can be dealt with in one go.
---------------------------------------------------------------------------
local gridBoxes = {}
local gridShown = 0
local GRID_BASE_LEVEL = 510       -- picker is 500, buttons are 900
local MIN_BOX = 6                 -- smaller than this is not worth a box
local MAX_SCREEN_SHARE = 0.85     -- bigger than this would just be a backdrop

local BOX_BACKDROP = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

local STATE_COLORS = {
    free      = { 0.00, 0.78, 0.38 },   -- can be hidden
    hidden    = { 1.00, 0.60, 0.00 },   -- hidden by Hide Anything, click to show
    protected = { 1.00, 0.20, 0.10 },   -- cannot be touched
}

local function PaintBox(box)
    local c = STATE_COLORS[box.state] or STATE_COLORS.free
    local hot = box._hover
    box:SetBackdropColor(c[1], c[2], c[3], hot and 0.35 or 0.10)
    box:SetBackdropBorderColor(c[1], c[2], c[3], hot and 1.0 or 0.85)
end

local function GridSummary()
    local L = HA.L
    return "|cff888888" .. (L["PICKER_GRID_COUNT"] or "%d frames can be hidden here"):format(gridShown) .. "|r"
end

local function BoxOnEnter(self)
    self._hover = true
    PaintBox(self)
    local L = HA.L
    local c = STATE_COLORS[self.state] or STATE_COLORS.free
    local hex = string.format("%02x%02x%02x",
        math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
    local tag = ""
    if self.state == "hidden" then
        tag = "  |cffffcc44(" .. (L["PICKER_TAG_HIDDEN"] or "hidden") .. ")|r"
    elseif self.state == "protected" then
        tag = "  |cffff6666(" .. (L["PICKER_TAG_PROTECTED"] or "protected") .. ")|r"
    end
    nameLabel:SetText("|cff" .. hex .. (self.title or self.frameName or "") .. "|r  |cff888888"
        .. (self.frameName or "") .. "|r" .. tag)
end

local function BoxOnLeave(self)
    self._hover = false
    PaintBox(self)
    nameLabel:SetText(GridSummary())
end

local function BoxOnClick(self)
    local name = self.frameName
    if not name then return end

    if self.state == "protected" then
        HA:FeedbackProtected(name)
        return
    end

    if self.state == "hidden" then
        HA:ShowFrame(name)
    else
        HA:HideFrame(name)
    end

    if HA.RefreshFrameList then HA:RefreshFrameList() end
    HA:RefreshPickerGrid()
    if self.frameName == name then BoxOnEnter(self) end   -- keep the label in step
end

local function AcquireBox(i)
    local box = gridBoxes[i]
    if box then return box end

    box = CreateFrame("Button", nil, picker, "BackdropTemplate")
    box:SetBackdrop(BOX_BACKDROP)
    box:RegisterForClicks("LeftButtonUp")

    local label = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -2)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    box.label = label

    box:SetScript("OnEnter", BoxOnEnter)
    box:SetScript("OnLeave", BoxOnLeave)
    box:SetScript("OnClick", BoxOnClick)

    gridBoxes[i] = box
    return box
end

-- Every catalog frame that exists, is on screen (or is hidden by us) and has
-- a usable rectangle - largest first, so smaller frames end up on top.
local function CollectGridFrames()
    local list = {}
    local hiddenDb = (HA.db and HA.db.hiddenFrames) or {}
    local screenArea = UIParent:GetWidth() * UIParent:GetHeight()
    local uiScale = UIParent:GetEffectiveScale()

    for _, entry in ipairs(HA.FRAME_CATALOG or {}) do
        local n = entry.name
        if n and not OWN_FRAMES[n] and n ~= "UIParent" and n ~= "WorldFrame"
           and HA:IsEntryAvailable(entry) then
            local frame = HA:GetFrameByName(n)
            if frame and frame.GetRect then
                local byUs = hiddenDb[n] and true or false
                local visible = byUs or (frame.IsVisible and frame:IsVisible())
                if visible then
                    local left, bottom, w, h = frame:GetRect()
                    if left and w and h and w >= MIN_BOX and h >= MIN_BOX then
                        local fs = frame:GetEffectiveScale() / uiScale
                        w, h = w * fs, h * fs
                        if w * h <= screenArea * MAX_SCREEN_SHARE then
                            local state = "free"
                            if HA.PROTECTED_FRAMES[n] then state = "protected"
                            elseif byUs then state = "hidden" end
                            list[#list + 1] = {
                                name = n, state = state,
                                title = HA:GetCatalogLabel(entry) or n,
                                x = left * fs, y = bottom * fs, w = w, h = h,
                            }
                        end
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b) return a.w * a.h > b.w * b.h end)
    return list
end

function HA:RefreshPickerGrid()
    if not picker:IsShown() then return end
    local list = CollectGridFrames()
    gridShown = #list

    for i = 1, #list do
        local item = list[i]
        local box = AcquireBox(i)
        box.frameName, box.state, box.title = item.name, item.state, item.title
        box:ClearAllPoints()
        box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", item.x, item.y)
        box:SetSize(item.w, item.h)
        box:SetFrameLevel(GRID_BASE_LEVEL + i)
        PaintBox(box)
        if item.w >= 56 and item.h >= 16 then
            box.label:SetWidth(item.w - 6)
            box.label:SetText("|cffffffff" .. item.title .. "|r")
            box.label:Show()
        else
            box.label:Hide()
        end
        box:Show()
    end
    for i = #list + 1, #gridBoxes do
        gridBoxes[i]:Hide()
        gridBoxes[i].frameName = nil
        gridBoxes[i]._hover = false
    end
end

function HA:IsPickerGridMode()
    return gridMode
end

function HA:SetPickerGridMode(on, dontSave)
    local L = self.L
    gridMode = on and true or false
    if not dontSave then self:SetSetting("pickerGrid", gridMode) end

    currentFrameName, currentFrame, isProtected = nil, nil, false
    highlight:Hide()
    idPanel:Hide()
    idStack, idSel = {}, 1
    snapshot, snapTick = nil, 0

    if gridMode then
        instructionLabel:SetText(L["PICKER_GRID_INSTRUCTIONS"]
            or "|cff00c761Click|r a frame to hide it  |  |cffffaa00Click an orange one|r to show it again  |  |cffff4444Right-Click|r or |cffff4444ESC|r to close")
        modeLabel:SetText("|cff7fffbf" .. (L["PICKER_BTN_HOVER"] or "Hover mode") .. "|r")
        self:RefreshPickerGrid()
        nameLabel:SetText(GridSummary())
    else
        for i = 1, #gridBoxes do
            gridBoxes[i]:Hide()
            gridBoxes[i]._hover = false
        end
        instructionLabel:SetText(L["PICKER_ID_INSTRUCTIONS"] or L["PICKER_INSTRUCTIONS"]
            or "|cff00c761Left-Click|r to hide  ||  |cffff4444Right-Click|r or |cffff4444ESC|r to cancel")
        modeLabel:SetText("|cff7fffbf" .. (L["PICKER_BTN_GRID"] or "Show all frames") .. "|r")
        nameLabel:SetText("|cff888888" .. (L["PICKER_HOVER_HINT"] or "Hover over a UI element...") .. "|r")
        lastMouseX, lastMouseY = 0, 0
    end
end

---------------------------------------------------------------------------
-- Click handlers
---------------------------------------------------------------------------
picker:SetScript("OnMouseDown", function(self, button)
    if button == "RightButton" then
        HA:DeactivateFramePicker()
        return
    end

    if button == "LeftButton" and currentFrameName then
        -- Shift-click: put the marked frame in the Own frames list (its
        -- auto-hide options then work) without hiding it; the picker stays
        if not gridMode and IsShiftKeyDown and IsShiftKeyDown() then
            HA:AddCustomFrame(currentFrameName)   -- says why when it cannot
            ShowSelection()
            return
        end
        if isProtected then
            HA:FeedbackProtected(currentFrameName)
            return
        end
        if HA.db and HA.db.hiddenFrames[currentFrameName] then
            HA:FeedbackAlreadyHidden(currentFrameName)
            return
        end

        -- Hide the frame. The name has to be taken BEFORE deactivating:
        -- DeactivateFramePicker clears currentFrameName, so reading it
        -- afterwards used to hand HideFrame a nil and nothing was hidden.
        local nameToHide = currentFrameName
        HA:DeactivateFramePicker()
        HA:HideFrame(nameToHide)

        -- Refresh UI if open
        if HA.RefreshFrameList then
            HA:RefreshFrameList()
        end
    end
end)

---------------------------------------------------------------------------
-- Cancelling: right button (down, up, or polled), ESC (key handler and the
-- standard special-frame mechanism), and the cancel button
---------------------------------------------------------------------------
picker:SetScript("OnKeyDown", function(self, key)
    if key == "ESCAPE" then
        self:SetPropagateKeyboardInput(false)
        HA:DeactivateFramePicker()
    elseif not gridMode and (key == "UP" or key == "DOWN") then
        -- identifier: mark the next frame out / in
        self:SetPropagateKeyboardInput(false)
        MoveSelection(key == "UP" and -1 or 1)
    else
        self:SetPropagateKeyboardInput(true)
    end
end)

-- Mouse wheel: the same as Up/Down (the keys work even if a client does not
-- route the wheel to this overlay)
if picker.EnableMouseWheel then picker:EnableMouseWheel(true) end
picker:SetScript("OnMouseWheel", function(_, delta)
    MoveSelection(delta > 0 and -1 or 1)
end)

picker:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" then
        HA:DeactivateFramePicker()
    end
end)

-- Whatever hides the picker (ESC through UISpecialFrames, another addon, a
-- reload of the UI) must leave our state consistent. Otherwise _pickerActive
-- stays true and the next toggle switches the picker OFF instead of on.
picker:SetScript("OnHide", function(self)
    highlight:Hide()
    idPanel:Hide()
    idStack, idSel = {}, 1
    snapshot = nil              -- holds thousands of frames; let it go
    currentFrameName = nil
    currentFrame = nil
    isProtected = false
    HA._pickerActive = false
    for i = 1, #gridBoxes do gridBoxes[i]._hover = false end
    self:EnableKeyboard(false)
end)

-- ESC also closes the picker via the game's own special-frame handling, so it
-- works even if this overlay never receives the key press itself.
tinsert(UISpecialFrames, "HideAnythingFramePicker")

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
-- identify: open straight in the identifier (hover) mode, whatever the
-- saved choice is (/hide id); the saved choice itself is left alone
function HA:ActivateFramePicker(identify)
    local L = self.L

    if InCombatLockdown() then
        self:FeedbackCombatError()
        return
    end

    instructionLabel:SetText(L["PICKER_INSTRUCTIONS"] or "|cff00c761Left-Click|r to hide  ||  |cffff4444Right-Click|r or |cffff4444ESC|r to cancel")
    nameLabel:SetText("|cff888888" .. (L["PICKER_HOVER_HINT"] or "Hover over a UI element...") .. "|r")

    -- A right button that is still down (it opened the picker) must not
    -- count as the cancelling click
    rightWasDown = IsMouseButtonDown and IsMouseButtonDown("RightButton") or false
    lastMouseX, lastMouseY = 0, 0
    candidateNames = nil
    cancelLabel:SetText("|cffff8080" .. (L["PICKER_CANCEL"] or "Cancel") .. "|r")

    picker:Show()
    picker:EnableKeyboard(true)
    self._pickerActive = true
    gridTick = 0
    self:SetPickerGridMode(not identify and self:GetSetting("pickerGrid") ~= false, true)
    self:ChatMsg(L["PICKER_ACTIVATED"] or "|cff00c761Frame Picker|r activated. Click a frame to hide it.")
end

function HA:DeactivateFramePicker()
    picker:Hide()
    picker:EnableKeyboard(false)
    highlight:Hide()
    currentFrameName = nil
    currentFrame = nil
    isProtected = false
    self._pickerActive = false
end

function HA:ToggleFramePicker()
    if self._pickerActive then
        self:DeactivateFramePicker()
    else
        self:ActivateFramePicker()
    end
end

function HA:IsFramePickerActive()
    return self._pickerActive or false
end
