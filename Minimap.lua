--[[
    HideAnything - Minimap.lua
    Minimap button using LibDBIcon-1.0
    Falls back to direct LDB data object if LibDBIcon is unavailable
]]

local AddonName, HA = ...

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function HA:InitMinimap()
    -- LDB must be initialized first (called from Core.lua OnInitialize)
    if not self.ldbObject then
        self:InitLDB()
    end

    local LDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)

    if LDBIcon and self.ldbObject then
        -- Register with LibDBIcon (uses self.db.minimap for saved position)
        if not LDBIcon:IsRegistered("HideAnything") then
            LDBIcon:Register("HideAnything", self.ldbObject, self.db.minimap)
        end

        if self.db.minimap.hide then
            LDBIcon:Hide("HideAnything")
        else
            LDBIcon:Show("HideAnything")
        end
    end
end

function HA:ToggleMinimapButton()
    local L = self.L
    if not self.db or not self.db.minimap then return end

    self.db.minimap.hide = not self.db.minimap.hide

    -- Keep settings.showMinimap in sync (used by UI toggle)
    self:SetSetting("showMinimap", not self.db.minimap.hide)

    local LDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if LDBIcon and LDBIcon:IsRegistered("HideAnything") then
        if self.db.minimap.hide then
            LDBIcon:Hide("HideAnything")
        else
            LDBIcon:Show("HideAnything")
        end
    end

    if self.db.minimap.hide then
        self:Print(L["MINIMAP_HIDDEN"])
    else
        self:Print(L["MINIMAP_SHOWN"])
    end
end

function HA:ShowMinimapButton()
    if self.db and self.db.minimap then
        self.db.minimap.hide = false
    end
    local LDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if LDBIcon and LDBIcon:IsRegistered("HideAnything") then
        LDBIcon:Show("HideAnything")
    end
end

function HA:HideMinimapButton()
    if self.db and self.db.minimap then
        self.db.minimap.hide = true
    end
    local LDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if LDBIcon and LDBIcon:IsRegistered("HideAnything") then
        LDBIcon:Hide("HideAnything")
    end
end

---------------------------------------------------------------------------
-- Quick menu (right-click on minimap button)
-- Own lightweight frame instead of UIDropDownMenu: taint-free and works
-- identically on all editions.
---------------------------------------------------------------------------
local quickMenu  -- created lazily

local function QM_ClearItems()
    if not quickMenu then return end
    for _, item in ipairs(quickMenu._items) do
        item:Hide()
    end
    quickMenu._used = 0
end

-- Acquire (or create) the next pooled menu item button
local function QM_AddItem(text, onClick, isHeader)
    local idx = quickMenu._used + 1
    quickMenu._used = idx

    local item = quickMenu._items[idx]
    if not item then
        item = CreateFrame("Button", nil, quickMenu)
        item:SetSize(150, 20)

        local lbl = item:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("LEFT", 8, 0)
        lbl:SetJustifyH("LEFT")
        item._label = lbl

        local hover = item:CreateTexture(nil, "BACKGROUND")
        hover:SetAllPoints()
        hover:SetColorTexture(0, 0.78, 0.38, 0)
        item._hover = hover

        item:SetScript("OnEnter", function(self)
            if not self._isHeader then self._hover:SetColorTexture(0, 0.78, 0.38, 0.15) end
        end)
        item:SetScript("OnLeave", function(self)
            self._hover:SetColorTexture(0, 0.78, 0.38, 0)
        end)

        quickMenu._items[idx] = item
    end

    item:SetPoint("TOPLEFT", quickMenu, "TOPLEFT", 5, -5 - (idx - 1) * 20)
    item._label:SetText(text)
    item._isHeader = isHeader
    item:SetScript("OnClick", function()
        quickMenu:Hide()
        if onClick then onClick() end
    end)
    item:Show()

    quickMenu:SetHeight(10 + idx * 20)
end

function HA:ToggleQuickMenu(anchor)
    local L = self.L

    if quickMenu and quickMenu:IsShown() then
        quickMenu:Hide()
        return
    end

    if not quickMenu then
        quickMenu = CreateFrame("Frame", "HideAnythingQuickMenu", UIParent, "BackdropTemplate")
        quickMenu:SetWidth(160)
        quickMenu:SetClampedToScreen(true)
        quickMenu:SetFrameStrata("TOOLTIP")
        quickMenu:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = false, edgeSize = 12,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        quickMenu:SetBackdropColor(0.055, 0.06, 0.075, 0.97)
        quickMenu:SetBackdropBorderColor(0.22, 0.30, 0.25, 1)
        quickMenu._items = {}
        quickMenu._used = 0

        -- Auto-close when the mouse leaves the menu area
        quickMenu:SetScript("OnLeave", function(self)
            C_Timer.After(0.4, function()
                if quickMenu:IsShown() and not quickMenu:IsMouseOver() then
                    quickMenu:Hide()
                end
            end)
        end)
    end

    QM_ClearItems()

    -- Title (non-clickable)
    QM_AddItem("|cff00cc66Hide|r |cffffffffAnything|r", nil, true)

    QM_AddItem(L["QUICKMENU_OPTIONS"] or "Open Configuration", function()
        HA:ToggleOptionsPanel()
    end)

    QM_AddItem(L["QUICKMENU_PICKER"] or "Frame Picker", function()
        HA:ToggleFramePicker()
    end)

    QM_AddItem(L["QUICKMENU_SHOWALL"] or "Show All Frames", function()
        HA:ShowAllFrames()
    end)

    -- Peek: look at the UI without the hiding for a few seconds
    QM_AddItem(L["QUICKMENU_PEEK"] or "Peek (show everything briefly)", function()
        HA:Peek()
    end)

    QM_AddItem((HA:FocusActive() and (L["QUICKMENU_FOCUS_OFF"] or "Focus Mode: turn off"))
        or (L["QUICKMENU_FOCUS"] or "Focus Mode (only favorites)"), function()
        HA:ToggleFocus()
    end)

    -- Roll back to the newest safety copy (only when there is one)
    if self.db and self.db.backups and #self.db.backups > 0 then
        QM_AddItem(L["QUICKMENU_ROLLBACK"] or "Roll Back (newest safety copy)", function()
            HA:RestoreBackup(1)
        end)
    end

    if self:GetSetting("locked") then
        QM_AddItem(L["QUICKMENU_UNLOCK"] or "Unlock Frames", function() HA:UnlockFrames() end)
    else
        QM_AddItem(L["QUICKMENU_LOCK"] or "Lock Frames", function() HA:LockFrames() end)
    end

    -- Profiles (sorted, skip internal autosave, cap at 8)
    local profileNames = {}
    if self.db and self.db.profiles then
        for pName in pairs(self.db.profiles) do
            if pName ~= "_AutoSave" then
                table.insert(profileNames, pName)
            end
        end
    end
    if #profileNames > 0 then
        table.sort(profileNames)
        QM_AddItem("|cff70a890" .. (L["QUICKMENU_PROFILES"] or "Profiles") .. "|r", nil, true)
        for i = 1, math.min(8, #profileNames) do
            local pName = profileNames[i]
            local marker = (self.db.activeProfile == pName) and "|cff00ff66> |r" or "  "
            QM_AddItem(marker .. pName, function()
                HA:LoadProfile(pName)
            end)
        end
    end

    quickMenu:ClearAllPoints()
    if anchor and type(anchor) == "table" and anchor.GetObjectType then
        quickMenu:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    else
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        quickMenu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    end
    quickMenu:Show()
end

---------------------------------------------------------------------------
-- Addon Compartment (WoW 11.x minimap dropdown list)
-- Global functions referenced by ## AddonCompartmentFunc in TOC
---------------------------------------------------------------------------
-- Improvement #10: nil safety guards for addon compartment
function HideAnything_OnAddonCompartmentClick(addonName, button)
    if not HA or not HA.db then return end
    HA:ToggleOptionsPanel()
end

function HideAnything_OnAddonCompartmentEnter(addonName, menuButton)
    if not HA or not HA.L then return end
    if menuButton and type(menuButton) == "table" and menuButton.GetObjectType then
        GameTooltip:SetOwner(menuButton, "ANCHOR_RIGHT")
    else
        GameTooltip:SetOwner(Minimap, "ANCHOR_BOTTOMLEFT")
    end
    GameTooltip:ClearLines()
    GameTooltip:AddLine(HA.L["MINIMAP_TOOLTIP_TITLE"])
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(HA.L["MINIMAP_TOOLTIP_LEFT"], 1, 1, 1)
    local count = HA:GetHiddenCount()
    if count > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(HA.L["STATUS_HIDDEN_COUNT"]:format(count), 1, 0.82, 0)
    end
    GameTooltip:Show()
end

function HideAnything_OnAddonCompartmentLeave(addonName, menuButton)
    GameTooltip:Hide()
end
