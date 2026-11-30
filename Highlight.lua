--[[
    HideAnything - Highlight.lua
    Frame highlight system: shows a glowing border around
    the actual game frame. Activated per-row via eye button.
    Does NOT intercept mouse events.
]]

local AddonName, HA = ...

---------------------------------------------------------------------------
-- Highlight overlay frame (reusable singleton)
---------------------------------------------------------------------------
local highlighter = CreateFrame("Frame", "HideAnythingHighlighter", UIParent, "BackdropTemplate")
highlighter:SetFrameStrata("TOOLTIP")
highlighter:SetFrameLevel(999)
highlighter:EnableMouse(false)       -- NEVER block clicks
-- SetMouseClickEnabled is 9.0+; guard it so this file still loads on older
-- clients (EnableMouse(false) above already prevents click interception).
if highlighter.SetMouseClickEnabled then
    highlighter:SetMouseClickEnabled(false)
end
highlighter:SetBackdrop({
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 16,
    insets   = { left = 4, right = 4, top = 4, bottom = 4 },
})
highlighter:SetBackdropBorderColor(0, 1, 0.5, 0.9)
highlighter:Hide()

-- Inner glow texture
local glow = highlighter:CreateTexture(nil, "BACKGROUND")
glow:SetAllPoints()
glow:SetTexture("Interface\\Buttons\\WHITE8X8")
glow:SetColorTexture(0, 0.8, 0.4, 0.15)

-- Label showing the frame name
local nameLabel = highlighter:CreateFontString(nil, "OVERLAY", "GameFontNormal")
nameLabel:SetPoint("TOP", highlighter, "BOTTOM", 0, -2)
nameLabel:SetTextColor(0, 0.8, 0.4, 1)

-- Track which frame name is currently highlighted (nil = none)
HA._highlightedFrame = nil

---------------------------------------------------------------------------
-- Show highlight around a game frame
---------------------------------------------------------------------------
function HA:HighlightFrame(frameName)
    if not frameName or frameName == "" then
        self:UnhighlightFrame()
        return
    end

    -- Respect the global highlight setting
    if not self:GetSetting("highlightEnabled") then
        self:UnhighlightFrame()
        return
    end

    local frame = self:GetFrameByName(frameName)
    if not frame or not frame.GetCenter or not frame:IsShown() then
        -- If frame is hidden, show a faint outline at its position if possible
        if frame and frame.GetRect then
            local left, bottom, width, height = frame:GetRect()
            if not left or not bottom or not width or not height then return end
            if width > 0 and height > 0 then
                highlighter:ClearAllPoints()
                -- GetRect is in the frame's own scale, the outline lives on UIParent
                local fs = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
                highlighter:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * fs - 4, bottom * fs - 4)
                highlighter:SetSize(width * fs + 8, height * fs + 8)
                highlighter:SetBackdropBorderColor(1, 0.4, 0.2, 0.7)
                glow:SetColorTexture(1, 0.3, 0.1, 0.1)
                nameLabel:SetText("|cffff6633" .. frameName .. " (hidden)|r")
                highlighter:Show()
                self._highlightedFrame = frameName
                return
            end
        end
        self:UnhighlightFrame()
        return
    end

    local left, bottom, width, height = frame:GetRect()
    if not left or not bottom or not width or not height then
        self:UnhighlightFrame()
        return
    end
    if width == 0 or height == 0 then
        self:UnhighlightFrame()
        return
    end

    highlighter:ClearAllPoints()
    local fs = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    highlighter:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * fs - 4, bottom * fs - 4)
    highlighter:SetSize(width * fs + 8, height * fs + 8)
    highlighter:SetBackdropBorderColor(0, 1, 0.5, 0.9)
    glow:SetColorTexture(0, 0.8, 0.4, 0.15)
    nameLabel:SetText("|cff00cc66" .. frameName .. "|r")
    highlighter:Show()
    self._highlightedFrame = frameName
end

---------------------------------------------------------------------------
-- Hide highlight
---------------------------------------------------------------------------
function HA:UnhighlightFrame()
    highlighter:Hide()
    self._highlightedFrame = nil
end
