--[[
    HideAnything - Core.lua
    Main addon engine: initialization, frame hiding/showing, event handling,
    combat lockdown protection, secure hooks, re-hide on show, alpha system,
    LibDataBroker data object
]]

local AddonName, HA = ...

---------------------------------------------------------------------------
-- Addon version (read from TOC at load, safe for all WoW versions)
---------------------------------------------------------------------------
local function SafeGetVersion()
    local ok, ver
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        ok, ver = pcall(C_AddOns.GetAddOnMetadata, AddonName, "Version")
    end
    if not ok or not ver then
        if GetAddOnMetadata then
            ok, ver = pcall(GetAddOnMetadata, AddonName, "Version")
        end
    end
    return (ok and ver) or "1.1.0"
end
HA.version = SafeGetVersion()

---------------------------------------------------------------------------
-- Event frame
---------------------------------------------------------------------------
HA.eventFrame = CreateFrame("Frame", "HideAnythingEventFrame", UIParent)
HA.eventFrame:RegisterEvent("ADDON_LOADED")
HA.eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
HA.eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
HA.eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
-- spec change (specialization profiles); the event does not exist on clients
-- without specializations, and registering an unknown event throws
if type(GetSpecialization) == "function"
   or (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) then
    pcall(HA.eventFrame.RegisterEvent, HA.eventFrame, "PLAYER_SPECIALIZATION_CHANGED")
end

local pendingQueue = {} -- frames to hide/show after combat ends
HA.inCombat = false
HA._debugMode = false  -- verbose debug logging
HA._frameRetries = {}  -- retry count per frame for ReapplyHiddenFrames

---------------------------------------------------------------------------
-- Undo / Redo stack
---------------------------------------------------------------------------
HA._undoStack = {}
HA._redoStack = {}
local UNDO_MAX = 30

function HA:PushUndo(action)
    table.insert(HA._undoStack, action)
    if #HA._undoStack > UNDO_MAX then
        table.remove(HA._undoStack, 1)
    end
    wipe(HA._redoStack) -- clear redo on new action
end
local function PushUndo(action) HA:PushUndo(action) end

---------------------------------------------------------------------------
-- Recently Hidden tracking (most recent first, max 10)
---------------------------------------------------------------------------
HA._recentlyHidden = {}
local RECENT_MAX = 10

local function PushRecent(itemName)
    -- Remove if already in list
    for i = #HA._recentlyHidden, 1, -1 do
        if HA._recentlyHidden[i] == itemName then
            table.remove(HA._recentlyHidden, i)
        end
    end
    table.insert(HA._recentlyHidden, 1, itemName)
    if #HA._recentlyHidden > RECENT_MAX then
        table.remove(HA._recentlyHidden)
    end
end

---------------------------------------------------------------------------
-- Action bars are hidden by alpha only
--
-- The action bars (main bar, MultiBars, StanceBar, PetActionBar, PossessBar)
-- keep their own visibility bookkeeping: their SetShown / Show / Hide are
-- overridden (ActionBarMixin: ShowOverride -> UpdateVisibility -> SetShownBase).
-- When insecure code calls Hide() or Show() on such a bar, that bookkeeping is
-- written from tainted code. Nothing complains out of combat - but the next
-- time Blizzard's own code runs it in combat (a rogue entering stealth, a
-- warrior changing stance: StanceBar:Update) it reads the tainted values, the
-- whole call is treated as ours, and the game reports
--   ADDON_ACTION_BLOCKED  AddOn 'HideAnything' tried to call the protected
--   function 'StanceBar:SetShownBase()'
-- So these bars are never shown or hidden by this addon: they are kept at
-- alpha 0 (SetAlpha is not protected and writes no bookkeeping) and, while
-- hidden, their mouse input is switched off so they cannot swallow clicks.
-- A small per-frame check puts the alpha back if Blizzard's layout code resets it.
-- It runs from our own OnUpdate, never inside Blizzard's call chain.
---------------------------------------------------------------------------
-- Whether a frame was visible when we first hid it. A frame Blizzard keeps closed
-- on purpose (a bag window, the party frame while solo) must not be forced open
-- when it is "shown" again or revealed by the mouseover mode - that opens it
-- without the setup Blizzard's own opening does, and Blizzard's code then runs
-- on a half-built frame (e.g. "attempt to index local 'itemButton'" in
-- ContainerFrame.lua). Not saved: it describes this session's hide.
HA._wasShown = {}

function HA:RememberShown(frame, frameName)
    if self._wasShown[frameName] ~= nil then return end     -- first time only
    local ok, shown = pcall(frame.IsShown, frame)
    self._wasShown[frameName] = (ok and shown) and true or false
end

function HA:ShouldForceShow(frameName, force)
    -- bag windows only ever open through Blizzard's own flow
    if frameName:find("^ContainerFrame") then return false end
    if force then return true end
    return self._wasShown[frameName] ~= false
end

HA._alphaHidden = {}      -- frameName -> true while kept at alpha 0
HA._alphaMouse  = {}      -- frameName -> { [widget] = mouse input it had before }

-- Real action bars only: they have SetShownBase AND a list of action buttons.
-- (Other Edit Mode frames - micro menu, bags - keep the normal handling.)
function HA.IsAlphaOnly(frame)
    return type(frame) == "table" and type(frame.SetShownBase) == "function"
       and type(frame.actionButtons) == "table"
end

-- The frame itself (unless skipSelf), its action buttons, and its children two
-- levels deep (micro buttons, bag slots ... are children, not action buttons)
local function ForEachBarWidget(frame, fn, skipSelf)
    local seen = {}
    local function visit(widget)
        if type(widget) ~= "table" or seen[widget] or not widget.EnableMouse then return end
        if HA.IsForbiddenObject and HA.IsForbiddenObject(widget) then return end
        seen[widget] = true
        fn(widget)
    end
    seen[frame] = skipSelf or nil
    if not skipSelf then visit(frame) end
    local buttons = frame.actionButtons
    if type(buttons) == "table" then
        for _, button in ipairs(buttons) do visit(button) end
    end
    if frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            visit(child)
            if type(child) == "table" and child.GetChildren then
                for _, grandChild in ipairs({ child:GetChildren() }) do visit(grandChild) end
            end
        end
    end
end

-- off = true: switch mouse input off (remembering it); false: give it back.
-- EnableMouse is protected, so this only ever runs out of combat.
function HA:SetBarMouse(frame, frameName, off, skipSelf)
    if InCombatLockdown() then return end
    if off then
        if self._alphaMouse[frameName] then return end
        local saved = {}
        ForEachBarWidget(frame, function(widget)
            local ok, enabled = pcall(widget.IsMouseEnabled, widget)
            saved[widget] = (not ok) or enabled and true or false
            pcall(widget.EnableMouse, widget, false)
        end, skipSelf)
        self._alphaMouse[frameName] = saved
    else
        local saved = self._alphaMouse[frameName]
        if not saved then return end
        for widget, previous in pairs(saved) do pcall(widget.EnableMouse, widget, previous) end
        self._alphaMouse[frameName] = nil
    end
end

function HA:KeepAlphaHidden()
    for frameName in pairs(self._alphaHidden) do
        local hidden = self.db and self.db.hiddenFrames and self.db.hiddenFrames[frameName]
        if not hidden then
            self._alphaHidden[frameName] = nil          -- unhidden some other way
        elseif not self._editModeRevealed[frameName] and not self:IsFading(frameName)
               and not (self._mouseoverHovered and self._mouseoverHovered[frameName]) then
            local frame = self:GetFrameByName(frameName)
            if frame then
                local ok, alpha = pcall(frame.GetAlpha, frame)
                if ok and alpha and alpha > 0 then pcall(frame.SetAlpha, frame, 0) end
            end
        end
    end
    if not next(self._alphaHidden) and self._alphaDriver then
        self._alphaDriver:SetScript("OnUpdate", nil)
        self._alphaRunning = false
    end
end

-- Runs on every rendered frame while a bar is alpha-hidden (a handful of
-- GetAlpha calls), so Blizzard resetting the alpha is corrected before it is
-- ever drawn - no visible flash. From our own OnUpdate, never inside Blizzard's
-- call chain.
function HA:StartAlphaKeeper()
    if self._alphaRunning then return end
    self._alphaDriver = self._alphaDriver or CreateFrame("Frame")
    self._alphaDriver:SetScript("OnUpdate", function() HA:KeepAlphaHidden() end)
    self._alphaRunning = true
end

---------------------------------------------------------------------------
-- Catalog index (O(1) lookup by name/cvar/texture)
---------------------------------------------------------------------------
HA._catalogIndex = {} -- built once after FRAME_CATALOG is available

---------------------------------------------------------------------------
-- Event handler
---------------------------------------------------------------------------
HA.eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local loadedAddon = ...
        if loadedAddon == AddonName then
            -- registered again only while a saved frame does not exist yet
            -- (see TrackMissingFrames)
            self:UnregisterEvent("ADDON_LOADED")
            HA:OnInitialize()
        elseif HA.db and not HA._lateCheckQueued then
            HA._lateCheckQueued = true
            C_Timer.After(0, function()
                HA._lateCheckQueued = false
                HA:ApplyLateFrames()
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Always reapply hidden frames and CVars on login/reload
        C_Timer.After(0.5, function()
            if not HA.db then return end
            HA:RecoverPeek()        -- a peek cut short by /reload or a crash
            HA:RunLoginReapply()
            HA:ApplyAutoProfile()   -- profile for the zone type we just entered
        end)
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        local unit = ...
        if unit and unit ~= "player" then return end
        -- the new spec is readable a moment after the event
        C_Timer.After(0.5, function()
            if HA.db then HA:ApplyAutoProfile() end
        end)
    elseif event == "PLAYER_REGEN_DISABLED" then
        HA.inCombat = true
        HA:DebugLog("Entered combat")
        HA:ApplyCombatHides()
        HA:RevertOOCHides()  -- entering combat: reveal out-of-combat-hidden frames
    elseif event == "PLAYER_REGEN_ENABLED" then
        HA.inCombat = false
        HA:DebugLog("Left combat")
        HA:RevertCombatHides()
        -- A login/reload that happened mid-combat postponed its whole reapply
        -- pass; run it now before the individual catch-up steps.
        if HA._loginReapplyPending then
            HA:RunLoginReapply()
        else
            HA:ApplyOOCHides()  -- leaving combat: hide out-of-combat frames again
        end
        if HA._mouseoverModePending then
            HA:ApplyMouseoverRevealMode()  -- mode toggled during combat
        end
        HA:FinishPendingFades()   -- fade-outs that ended in combat
        HA:ApplyLateFrames()      -- frames that were created in combat
        HA:ResweepHiddenFrames()  -- re-hide anything that slipped through in combat
        HA:ProcessPendingCVars()  -- apply CVar writes that were blocked in combat
        HA:ProcessPendingQueue()
        if HA._peekEndPending then
            HA:EndPeek()           -- peek timer ran out during combat
        end
        if HA._autoProfilePending then
            HA:ApplyAutoProfile()  -- zone change that happened mid-combat
        end
    end
end)

---------------------------------------------------------------------------
-- Debug logging (improvement #14)
---------------------------------------------------------------------------
function HA:DebugLog(msg)
    if self._debugMode and msg then
        DEFAULT_CHAT_FRAME:AddMessage("|cff888888[HA Debug]|r " .. tostring(msg))
    end
end

function HA:ToggleDebug()
    self._debugMode = not self._debugMode
    self:Print(self._debugMode and "|cff00ff00Debug mode ON|r" or "|cffff4444Debug mode OFF|r")
end

---------------------------------------------------------------------------
-- Combat flag safety timer (improvement #9)
-- Resets inCombat if stuck true for 30+ seconds outside actual combat
---------------------------------------------------------------------------
C_Timer.NewTicker(30, function()
    if HA.inCombat and not InCombatLockdown() then
        HA:DebugLog("Combat flag safety reset (was stuck true)")
        HA.inCombat = false
    end
end)

---------------------------------------------------------------------------
-- Initialize addon
---------------------------------------------------------------------------
function HA:OnInitialize()
    local ok, err = pcall(function()
        local L = self.L

        -- Initialize saved variables / database
        self:InitDB()

        -- Initialize minimap button (LibDBIcon)
        if self.InitMinimap then
            self:InitMinimap()
        end

        -- Initialize floating button
        if self.InitFloatingButton then
            self:InitFloatingButton()
        end

        -- Initialize LDB data object
        if self.InitLDB then
            self:InitLDB()
        end

        -- Build catalog index (O(1) lookup)
        for _, entry in ipairs(self.FRAME_CATALOG) do
            if entry.name then
                self._catalogIndex[entry.name] = entry
            elseif entry.cvar then
                self._catalogIndex[entry.cvar] = entry
            elseif entry.texture then
                self._catalogIndex[entry.texture] = entry
            elseif entry.group then
                self._catalogIndex[entry.group] = entry
            end
        end

        -- Custom frames (added by name) become catalog entries
        self:MigrateCustomFrames()

        -- Discover EditMode frames (Retail 10.0+)
        if self.DiscoverEditModeFrames then
            self:DiscoverEditModeFrames()
        end

        -- The optional parts run one by one: a Blizzard function that is gone in
        -- a new patch must cost that one option, not everything after it.
        for _, step in ipairs({
            "SetupEditModeReveal",       -- hidden frames stay positionable in Edit Mode
            "StartAutoSave",             -- _AutoSave profile every 5 minutes
            "SetupRaidTooltipHide",      -- raid tooltip suppression hook
            "SetupLoginMessageHide",     -- login message filter
            "SetupHelpTipHide",          -- Help Tip suppression hook (Retail only)
            "SetupNameplateAuraHide",    -- nameplate aura watcher
            "RegisterSettingsCategory",  -- entry under ESC > Options > AddOns
        }) do
            if self[step] then
                local okStep, stepErr = pcall(self[step], self)
                if not okStep then
                    self:Print("|cffff8800" .. step .. ":|r " .. tostring(stepErr))
                end
            end
        end

        -- Mark init as done (for startup diagnostic in Locales.lua)
        self._initDone = true

        -- Print loaded message
        if self:GetSetting("showLoadMessage") ~= false then
            self:Print(L["ADDON_LOADED"]:format(self.version))
            self:ShowWhatsNew()
        end
    end)
    if not ok then
        print("|cffff0000[HideAnything] INIT ERROR:|r " .. tostring(err))
    end
end

---------------------------------------------------------------------------
-- "What's new": one short notice after an update, for the release lines that
-- have one (HA.WHATS_NEW: "major.minor" -> message keys). Not for a first
-- install, not for patch updates inside the same line, and never twice.
-- It follows the login message option.
---------------------------------------------------------------------------
HA.WHATS_NEW = {
    ["1.10"] = { "WHATSNEW_110_1", "WHATSNEW_110_2", "WHATSNEW_110_3", "WHATSNEW_110_4", "WHATSNEW_110_5" },
    ["1.11"] = { "WHATSNEW_111_1", "WHATSNEW_111_2", "WHATSNEW_111_3" },
}

function HA:ShowWhatsNew()
    local db = self.db
    if not db then return false end
    local current = tostring(self.version or "")
    local previous = type(db.seenVersion) == "string" and db.seenVersion or nil
    db.seenVersion = current

    if previous == current then return false end
    -- no record yet: a first install (one login so far) gets nothing, a user
    -- who updated from a version before this feature existed gets the notice
    if not previous and (tonumber(db.sessions) or 1) <= 1 then return false end

    local minor = current:match("^(%d+%.%d+)")
    local keys = minor and self.WHATS_NEW[minor]
    if not keys then return false end
    if previous and previous:match("^(%d+%.%d+)") == minor then return false end

    local L = self.L
    self:Print(L["WHATSNEW_TITLE"]:format(current))
    for _, key in ipairs(keys) do
        if L[key] then self:Print("  - " .. L[key]) end
    end
    return true
end

---------------------------------------------------------------------------
-- Fade animation system
---------------------------------------------------------------------------
HA.FADE_DURATION = 0.3
HA._activeFades = {}

-- Seconds a fade takes: the "Fade duration" option, kept in a sane range
-- (a broken saved value falls back to the default).
function HA:GetFadeDuration()
    local d = self:GetSetting("fadeDuration")
    if type(d) ~= "number" or d ~= d then return self.FADE_DURATION end
    if d < 0.1 then return 0.1 elseif d > 1.5 then return 1.5 end
    return d
end

local fadeFrame = CreateFrame("Frame")

local function RunFadeEngine()
    fadeFrame:SetScript("OnUpdate", function(_, dt)
        local anyActive = false
        for frameName, data in pairs(HA._activeFades) do
            anyActive = true
            data.elapsed = data.elapsed + dt
            local progress = data.elapsed / data.duration
            if progress >= 1 then
                pcall(function() data.frame:SetAlpha(data.endAlpha) end)
                HA._activeFades[frameName] = nil
                if data.onFinish then data.onFinish() end
            else
                local alpha = data.startAlpha + (data.endAlpha - data.startAlpha) * progress
                pcall(function() data.frame:SetAlpha(alpha) end)
            end
        end
        if not anyActive then
            fadeFrame:SetScript("OnUpdate", nil)
        end
    end)
end

function HA:CancelFade(frameName)
    self._activeFades[frameName] = nil
end

function HA:IsFading(frameName)
    return self._activeFades[frameName] ~= nil
end

-- Frames whose fade-out ended in combat: they are at alpha 0, the real hide
-- (protected for many frames) follows when combat ends.
HA._fadeHidePending = {}

local function FinishFadeOut(frame, frameName)
    if not (HA.db and HA.db.hiddenFrames[frameName]) then return end
    if HA.IsAlphaOnly(frame) or HA.CanToggleVisibility(frame) then
        HA:SecureHideFrame(frame, frameName)
    else
        HA._fadeHidePending[frameName] = true
        HA:DebugLog("Fade ended in combat, hide deferred: " .. frameName)
    end
end

function HA:FinishPendingFades()
    if not next(self._fadeHidePending) or InCombatLockdown() then return end
    local pending = self._fadeHidePending
    self._fadeHidePending = {}
    for frameName in pairs(pending) do
        local frame = self.db and self.db.hiddenFrames[frameName] and self:GetFrameByName(frameName)
        if frame then self:SecureHideFrame(frame, frameName) end
    end
end

function HA:FadeOutAndHide(frame, frameName)
    self:CancelFade(frameName)

    -- Recorded at once, not when the fade ends: "show" during the fade, "show
    -- all" and a /reload all have to know about the frame already.
    self:RememberShown(frame, frameName)
    if self.db then self.db.hiddenFrames[frameName] = true end

    local startAlpha = frame:GetAlpha()
    if startAlpha <= 0 then
        self:SecureHideFrame(frame, frameName)
    else
        self._activeFades[frameName] = {
            frame      = frame,
            startAlpha = startAlpha,
            endAlpha   = 0,
            elapsed    = 0,
            duration   = self:GetFadeDuration(),
            onFinish   = function() FinishFadeOut(frame, frameName) end,
        }
        RunFadeEngine()
    end
    if self.RefreshFrameList then self:RefreshFrameList() end
end

function HA:FadeInAndShow(frame, frameName)
    self:CancelFade(frameName)

    local targetAlpha = self:GetFrameAlpha(frameName)

    local alphaOnly = HA.IsAlphaOnly(frame)
    local forceShow = self:ShouldForceShow(frameName)
    pcall(function()
        frame:SetAlpha(0)
        if not alphaOnly and forceShow then frame:Show() end   -- action bars are never shown / hidden by us
    end)
    self._wasShown[frameName] = nil
    self:LeaveMouseoverState(frame, frameName)
    if alphaOnly then
        self._alphaHidden[frameName] = nil
        self:SetBarMouse(frame, frameName, false)
    end

    self._activeFades[frameName] = {
        frame      = frame,
        startAlpha = 0,
        endAlpha   = targetAlpha,
        elapsed    = 0,
        duration   = self:GetFadeDuration(),
        onFinish   = function()
            pcall(function() frame:SetAlpha(targetAlpha) end)
        end,
    }
    RunFadeEngine()
end

---------------------------------------------------------------------------
-- Shared nested name resolution helper (improvement #17)
---------------------------------------------------------------------------
local function ResolveNestedName(name)
    if not name or name == "" then return nil end
    local obj = _G[name]
    if obj then return obj end
    -- Try nested names (e.g. "PlayerFrame.PlayerFrameContent")
    local parts = { strsplit(".", name) }
    obj = _G[parts[1]]
    for i = 2, #parts do
        if obj and type(obj) == "table" then
            obj = obj[parts[i]]
        else
            return nil
        end
    end
    return obj
end

---------------------------------------------------------------------------
-- Forbidden frames (Midnight 12.1.0)
-- Aura frames gained "forbidden" aspects: calling any method on them from
-- addon code raises a Lua error while auras are secret (in combat and
-- encounters). Such frames must be treated as untouchable, so every lookup
-- filters them out and the rest of the addon simply sees them as absent.
---------------------------------------------------------------------------
local function IsForbiddenObject(obj)
    if type(obj) ~= "table" or not obj.IsForbidden then return false end
    local ok, forbidden = pcall(obj.IsForbidden, obj)
    -- If even IsForbidden errors, err on the side of not touching the object
    if not ok then return true end
    return forbidden == true
end
HA.IsForbiddenObject = IsForbiddenObject

---------------------------------------------------------------------------
-- Get a frame object from its name string
---------------------------------------------------------------------------
function HA:GetFrameByName(name)
    local obj = ResolveNestedName(name)
    if type(obj) ~= "table" then return nil end
    if IsForbiddenObject(obj) then return nil end
    local ok, isFrame = pcall(function() return obj.IsObjectType and obj:IsObjectType("Frame") end)
    if ok and isFrame then
        return obj
    end
    return nil
end

---------------------------------------------------------------------------
-- Get any region (texture, fontstring, frame) by global name
---------------------------------------------------------------------------
function HA:GetRegionByName(name)
    local obj = ResolveNestedName(name)
    if type(obj) ~= "table" then return nil end
    if IsForbiddenObject(obj) then return nil end
    if obj.Hide and obj.Show then
        return obj
    end
    return nil
end

---------------------------------------------------------------------------
-- Get the display name for a frame
---------------------------------------------------------------------------
function HA:GetFrameName(frame)
    if not frame then return "nil" end
    local name = frame:GetName()
    if name and name ~= "" then
        return name
    end
    local parent = frame:GetParent()
    local parentName = parent and parent:GetName() or "UIParent"
    local objType = frame:GetObjectType() or "Frame"
    return parentName .. ".<" .. objType .. ">"
end

---------------------------------------------------------------------------
-- Check if a frame is protected and should not be hidden
---------------------------------------------------------------------------
function HA:IsProtectedFrame(frameName)
    return self.PROTECTED_FRAMES[frameName] == true
end

---------------------------------------------------------------------------
-- Hide a single frame by name
---------------------------------------------------------------------------
function HA:HideFrame(frameName)
    local L = self.L

    if not frameName or frameName == "" then
        self:FeedbackError("ERROR_FRAME_NIL")
        return false
    end

    -- Combat check
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        table.insert(pendingQueue, { action = "hide", name = frameName })
        return false
    end

    -- Protected check
    if self:IsProtectedFrame(frameName) then
        self:FeedbackProtected(frameName)
        return false
    end

    -- Already hidden?
    if self.db.hiddenFrames[frameName] then
        self:FeedbackAlreadyHidden(frameName)
        return false
    end

    -- Find the frame
    local frame = self:GetFrameByName(frameName)
    if not frame then
        self:FeedbackFrameNotFound(frameName)
        return false
    end

    -- a frame that is in no catalog entry joins the custom list, so it gets
    -- the same controls (opacity, combat / out-of-combat / conditions)
    if not self._catalogIndex[frameName] then self:AddCustomFrame(frameName, true) end

    -- Hide it
    if self:GetSetting("fadeEnabled") then
        self:FeedbackHide(frameName)
        self:FadeOutAndHide(frame, frameName)
        PushUndo({ type = "frame", action = "hide", name = frameName })
        PushRecent(frameName)
        return true
    end

    local success = self:SecureHideFrame(frame, frameName)
    if success then
        self.db.hiddenFrames[frameName] = true
        self:FeedbackHide(frameName)
        PushUndo({ type = "frame", action = "hide", name = frameName })
        PushRecent(frameName)
        if self.RefreshFrameList then
            self:RefreshFrameList()
        end
    end

    return success
end

---------------------------------------------------------------------------
-- Show a single frame by name
---------------------------------------------------------------------------
function HA:ShowFrame(frameName)
    local L = self.L

    if not frameName or frameName == "" then
        self:FeedbackError("ERROR_FRAME_NIL")
        return false
    end

    -- Combat check
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        table.insert(pendingQueue, { action = "show", name = frameName })
        return false
    end

    -- Is it even hidden?
    if not self.db.hiddenFrames[frameName] then
        self:Print(L["FRAME_NOT_HIDDEN"]:format(frameName))
        return false
    end

    -- Lock check
    if self:GetSetting("locked") then
        self:Print(L["FRAMES_LOCKED"])
        return false
    end

    -- Cancel any active fade-out for this frame
    self:CancelFade(frameName)

    -- Remove from DB FIRST (before showing, so the re-hide hook doesn't trigger)
    self.db.hiddenFrames[frameName] = nil

    -- Find the frame and show it
    local frame = self:GetFrameByName(frameName)
    if frame then
        if self:GetSetting("fadeEnabled") then
            self:FadeInAndShow(frame, frameName)
        else
            self:SecureShowFrame(frame, frameName)
        end
        self:RestoreVisibilityRules(frameName)
    end

    self:FeedbackShow(frameName)
    PushUndo({ type = "frame", action = "show", name = frameName })

    if self.RefreshFrameList then
        self:RefreshFrameList()
    end

    return true
end

---------------------------------------------------------------------------
-- Frame groups
-- A group is a catalog entry that batch-toggles several real frames at once
-- (e.g. the Classic micro bar, whose buttons have no shared container).
-- Group members are stored in db.hiddenFrames just like normal frames, so
-- profiles, export/import and the login reapply pass work unchanged.
---------------------------------------------------------------------------

-- Return the member frames of a group that actually exist in this client
function HA:GetGroupFrames(entry)
    local found = {}
    if not entry or not entry.frames then return found end
    for _, frameName in ipairs(entry.frames) do
        if self:GetFrameByName(frameName) then
            table.insert(found, frameName)
        end
    end
    return found
end

-- Group state: "hidden" (all members hidden), "shown" (none), "partial"
-- Also returns hiddenCount and totalCount.
function HA:GetGroupState(entry)
    local members = self:GetGroupFrames(entry)
    local total = #members
    if total == 0 then return "empty", 0, 0 end

    local hidden = 0
    for _, frameName in ipairs(members) do
        if self.db.hiddenFrames[frameName] then hidden = hidden + 1 end
    end

    if hidden == 0 then return "shown", 0, total end
    if hidden == total then return "hidden", hidden, total end
    return "partial", hidden, total
end

function HA:HideFrameGroup(entry)
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        return false
    end

    local members = self:GetGroupFrames(entry)
    if #members == 0 then
        self:FeedbackFrameNotFound(self:GetCatalogLabel(entry))
        return false
    end

    local count = 0
    for _, frameName in ipairs(members) do
        if not self.db.hiddenFrames[frameName] and not self:IsProtectedFrame(frameName) then
            local frame = self:GetFrameByName(frameName)
            if frame and self:SecureHideFrame(frame, frameName) then
                self.db.hiddenFrames[frameName] = true
                count = count + 1
            end
        end
    end

    if count > 0 then
        local label = self:GetCatalogLabel(entry)
        self:FeedbackHide(label)
        PushUndo({ type = "group", action = "hide", group = entry.group, frames = members })
        PushRecent(label)
        if self.RefreshFrameList then self:RefreshFrameList() end
    end
    return count > 0
end

function HA:ShowFrameGroup(entry)
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        return false
    end

    if self:GetSetting("locked") then
        self:Print(self.L["FRAMES_LOCKED"])
        return false
    end

    local members = self:GetGroupFrames(entry)
    local count = 0
    for _, frameName in ipairs(members) do
        if self.db.hiddenFrames[frameName] then
            -- Clear DB first so the re-hide hook doesn't fight the Show()
            self.db.hiddenFrames[frameName] = nil
            self:CancelFade(frameName)
            local frame = self:GetFrameByName(frameName)
            if frame then
                self:SecureShowFrame(frame, frameName)
                self:RestoreVisibilityRules(frameName)
            end
            count = count + 1
        end
    end

    if count > 0 then
        local label = self:GetCatalogLabel(entry)
        self:FeedbackShow(label)
        PushUndo({ type = "group", action = "show", group = entry.group, frames = members })
        if self.RefreshFrameList then self:RefreshFrameList() end
    end
    return count > 0
end

---------------------------------------------------------------------------
-- Safe CVar writes
--
-- Several CVars (the nameplate visibility ones in particular) are protected
-- while the player is in combat. Writing them from addon code then raises
-- ADDON_ACTION_BLOCKED - and note that pcall() does NOT suppress that: the
-- block is reported by the game engine as a taint event, not as a Lua error,
-- so wrapping SetCVar in pcall only hides genuine Lua failures. The only way
-- to avoid the error is to not perform the call while in combat.
--
-- Deferred writes are collected here and flushed on PLAYER_REGEN_ENABLED.
---------------------------------------------------------------------------
-- C_CVar is the canonical API on every current client; the bare globals are
-- compatibility aliases a client may drop (WoW Forever already removed a batch
-- of legacy globals), so prefer the namespace.
local SetCVarRaw = (C_CVar and C_CVar.SetCVar) or SetCVar
local GetCVarRaw = (C_CVar and C_CVar.GetCVar) or GetCVar

HA._pendingCVars = {}

function HA:SafeSetCVar(cvarName, value)
    if not cvarName or cvarName == "" then return false end

    if self.inCombat or InCombatLockdown() then
        -- Record intent; applied as soon as combat ends
        self._pendingCVars[cvarName] = value
        self:DebugLog("Deferred CVar until combat ends: " .. cvarName .. " = " .. tostring(value))
        return true
    end

    self._pendingCVars[cvarName] = nil
    return (pcall(SetCVarRaw, cvarName, value))
end

function HA:ProcessPendingCVars()
    if not next(self._pendingCVars) then return end
    if InCombatLockdown() then return end

    local queued = self._pendingCVars
    self._pendingCVars = {}
    for cvarName, value in pairs(queued) do
        self:DebugLog("Applying deferred CVar: " .. cvarName .. " = " .. tostring(value))
        pcall(SetCVarRaw, cvarName, value)
    end
end

---------------------------------------------------------------------------
-- Values written when a CVar is hidden / shown. Most are plain switches
-- ("0" hides, "1" shows). An entry can name other values - hideValue /
-- showValue - for settings that are not switches (a scale pushed out of
-- view, for example). For those, the value the player had is remembered
-- (db.cvarPrev) when hiding and written back when showing, so a custom
-- setting is not replaced by the default.
---------------------------------------------------------------------------
function HA:CVarHideValue(cvarName)
    local entry = self._catalogIndex[cvarName]
    return (entry and entry.hideValue) or "0"
end

function HA:CVarShowValue(cvarName)
    local prev = self.db and self.db.cvarPrev and self.db.cvarPrev[cvarName]
    if prev then return prev end
    local entry = self._catalogIndex[cvarName]
    return (entry and entry.showValue) or "1"
end

-- Remember the player's own value before it is overwritten
function HA:RememberCVar(cvarName)
    local entry = self._catalogIndex[cvarName]
    if not (entry and entry.hideValue) or not self.db then return end
    if type(self.db.cvarPrev) ~= "table" then self.db.cvarPrev = {} end
    local ok, current = pcall(GetCVarRaw, cvarName)
    if ok and current ~= nil and tostring(current) ~= entry.hideValue then
        self.db.cvarPrev[cvarName] = tostring(current)
    end
end

function HA:ForgetCVar(cvarName)
    if self.db and self.db.cvarPrev then self.db.cvarPrev[cvarName] = nil end
end

---------------------------------------------------------------------------
-- Companion CVars. A catalog entry can list `also = { ... }`: CVars the client
-- treats as separate switches for the same thing. "NPC Names" is the case that
-- needed it: on current clients UnitNameNPC alone only covers one kind of NPC,
-- while hostile, interactive and special NPC names have switches of their own,
-- so turning NPC Names off appeared to do nothing. The companions follow the
-- main CVar (hidden together, restored together) and are recorded as hidden
-- like any other CVar. Companions the running client does not have are skipped.
---------------------------------------------------------------------------
function HA:ApplyCVarCompanions(cvarName, value)
    local entry = self._catalogIndex[cvarName]
    if not entry or not entry.also then return end

    for _, sub in ipairs(entry.also) do
        local okRead, current = pcall(GetCVarRaw, sub)
        if okRead and current ~= nil then
            if value == "0" then
                if not self.db.hiddenCVars[sub] and self:SafeSetCVar(sub, "0") then
                    self.db.hiddenCVars[sub] = true
                end
            elseif self.db.hiddenCVars[sub] and self:SafeSetCVar(sub, "1") then
                self.db.hiddenCVars[sub] = nil
            end
        end
    end
end

---------------------------------------------------------------------------
-- Hide a CVar (set to 0)
---------------------------------------------------------------------------
function HA:HideCVar(cvarName)
    if not cvarName or cvarName == "" then return false end

    -- Combat check (improvement #4)
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        table.insert(pendingQueue, { action = "hidecvar", cvar = cvarName })
        return false
    end

    if self.db.hiddenCVars[cvarName] then return false end

    self:RememberCVar(cvarName)
    local ok = self:SafeSetCVar(cvarName, self:CVarHideValue(cvarName))
    if not ok then
        self:ForgetCVar(cvarName)
        self:FeedbackError("ERROR_CVAR_FAILED", cvarName)
        return false
    end

    self.db.hiddenCVars[cvarName] = true
    self:ApplyCVarCompanions(cvarName, "0")

    local entry = self._catalogIndex[cvarName]
    local displayName = entry and self:GetCatalogLabel(entry) or cvarName
    self:FeedbackHide(displayName)

    PushUndo({ type = "cvar", action = "hide", cvar = cvarName })
    PushRecent(cvarName)

    if self.RefreshFrameList then
        self:RefreshFrameList()
    end
    return true
end

---------------------------------------------------------------------------
-- Show a CVar (set to 1)
---------------------------------------------------------------------------
function HA:ShowCVar(cvarName)
    if not cvarName or cvarName == "" then return false end

    if not self.db.hiddenCVars[cvarName] then return false end

    local ok = self:SafeSetCVar(cvarName, self:CVarShowValue(cvarName))
    if not ok then
        self:FeedbackError("ERROR_CVAR_FAILED", cvarName)
        return false
    end
    self.db.hiddenCVars[cvarName] = nil
    self:ForgetCVar(cvarName)
    self:ApplyCVarCompanions(cvarName, "1")

    local entry = self._catalogIndex[cvarName]
    local displayName = entry and self:GetCatalogLabel(entry) or cvarName
    self:FeedbackShow(displayName)

    PushUndo({ type = "cvar", action = "show", cvar = cvarName })

    if self.RefreshFrameList then
        self:RefreshFrameList()
    end
    return true
end

---------------------------------------------------------------------------
-- Login / reload reapply pass
--
-- PLAYER_ENTERING_WORLD can fire while the player is in combat (zoning into
-- a battleground, /reload mid-fight, a loading screen that ends in combat).
-- This pass hides frames and writes CVars - both are protected operations,
-- and performing them in combat raises ADDON_ACTION_BLOCKED. pcall does not
-- suppress that (it is an engine taint event, not a Lua error), so the whole
-- pass is postponed until combat ends.
---------------------------------------------------------------------------
HA._loginReapplyPending = false

function HA:RunLoginReapply()
    if InCombatLockdown() then
        self._loginReapplyPending = true
        self:DebugLog("Login reapply deferred until combat ends")
        return
    end
    self._loginReapplyPending = false

    self:ReapplyHiddenFrames()
    self:ReapplyHiddenCVars()
    self:ReapplyFrameAlphas()
    self:ReapplyHiddenTextures()
    self:ReapplyCombatStateDrivers()
    self:ReapplyOOCStateDrivers()
    self:ReapplyCondHideDrivers()
    self:ApplyOOCHides()
    if self:GetSetting("hideHelpTips") then
        self:HideAllHelpTips()
    end
    if self:GetSetting("hideNameplateAuras") then
        self:RefreshNameplateAuras()
    end
    if self:UsesMouseover() then
        self:StartMouseoverWatch()
    end
    self:TrackMissingFrames()
end

---------------------------------------------------------------------------
-- Frames that do not exist yet
--
-- Windows of load-on-demand Blizzard addons and of other addons may be created
-- long after login, when the retries of ReapplyHiddenFrames are over. While
-- such a frame is missing, every ADDON_LOADED is used to look for it again.
---------------------------------------------------------------------------
HA._missingFrames = {}

function HA:TrackMissingFrames()
    local db = self.db
    if not db then return end
    local missing = {}
    for _, key in ipairs({ "hiddenFrames", "frameAlphas", "combatHideFrames", "oocHideFrames", "condHides" }) do
        for frameName in pairs(db[key] or {}) do
            if not self:GetFrameByName(frameName) then missing[frameName] = true end
        end
    end
    self._missingFrames = missing
    if next(missing) then
        self.eventFrame:RegisterEvent("ADDON_LOADED")
    else
        self.eventFrame:UnregisterEvent("ADDON_LOADED")
    end
end

function HA:ApplyLateFrames()
    if not self.db or not next(self._missingFrames) then return end
    if InCombatLockdown() then return end       -- PLAYER_REGEN_ENABLED calls again
    for frameName in pairs(self._missingFrames) do
        local frame = self:GetFrameByName(frameName)
        if frame then
            self._missingFrames[frameName] = nil
            if self.db.hiddenFrames[frameName] then
                self:SecureHideFrame(frame, frameName)
            else
                local alpha = self.db.frameAlphas and self.db.frameAlphas[frameName]
                if alpha then pcall(frame.SetAlpha, frame, alpha) end
                self:RestoreVisibilityRules(frameName)
            end
            self:DebugLog("Late frame handled: " .. frameName)
        end
    end
    if not next(self._missingFrames) then self.eventFrame:UnregisterEvent("ADDON_LOADED") end
end

---------------------------------------------------------------------------
-- Reapply hidden CVars (after login/reload)
---------------------------------------------------------------------------
function HA:ReapplyHiddenCVars()
    if not self.db or not self.db.hiddenCVars then return end
    -- Entering the world can happen mid-combat (zoning into a battleground,
    -- /reload while fighting), so every write goes through the combat guard.
    -- copy first: companions are added to the table while we walk it
    local names = {}
    for cvarName in pairs(self.db.hiddenCVars) do names[#names + 1] = cvarName end
    for _, cvarName in ipairs(names) do
        self:SafeSetCVar(cvarName, self:CVarHideValue(cvarName))
        -- also covers settings saved before a CVar had companions
        self:ApplyCVarCompanions(cvarName, "0")
    end
end

---------------------------------------------------------------------------
-- Show all hidden frames
---------------------------------------------------------------------------
-- force: skip the lock check. Only the config panel's own buttons and the
-- internal reset pass it; /hide showall, the quick menu and Shift-click do not,
-- otherwise lock mode could be undone with a single command.
function HA:ShowAllFrames(force)
    local L = self.L

    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        return
    end

    if not force and self:GetSetting("locked") then
        self:Print(L["FRAMES_LOCKED"])
        return
    end

    local count = 0

    -- keep a recoverable copy before the set is thrown away (/hide rollback)
    self:CreateBackup("showall")
    self:LeaveFocusModeQuietly()    -- showing everything is a new state, not a step back

    -- Improvement #1: Clear alphas BEFORE showing frames to avoid race condition
    -- where re-hide hooks could re-apply saved alpha during Show()
    local savedAlphas = self.db.frameAlphas
    if savedAlphas then
        for fName, _ in pairs(savedAlphas) do
            local f = self:GetFrameByName(fName)
            if f then
                pcall(function() f:SetAlpha(1) end)
            end
        end
        wipe(self.db.frameAlphas)
    end

    -- Collect frame names, then clear DB BEFORE showing frames
    -- so the re-hide hooks (which check hiddenFrames) don't re-hide them
    local framesToShow = {}
    for frameName, _ in pairs(self.db.hiddenFrames) do
        table.insert(framesToShow, frameName)
        count = count + 1
    end

    -- "Show all" also restores hidden CVars and textures, so it must not stop
    -- early just because no frame happens to be hidden
    if count == 0 and not next(self.db.hiddenCVars or {}) and not next(self.db.hiddenTextures or {}) then
        self:FeedbackNoFramesHidden()
        return
    end

    wipe(self.db.hiddenFrames)

    for _, frameName in ipairs(framesToShow) do
        local frame = self:GetFrameByName(frameName)
        if frame then
            self:SecureShowFrame(frame, frameName)
            self:RestoreVisibilityRules(frameName)
        end
    end

    -- Also restore all hidden CVars
    if self.db.hiddenCVars then
        for cvarName, _ in pairs(self.db.hiddenCVars) do
            self:SafeSetCVar(cvarName, self:CVarShowValue(cvarName))
            self:ForgetCVar(cvarName)
            count = count + 1
        end
        wipe(self.db.hiddenCVars)
    end

    -- Also restore all hidden textures (clear DB first to prevent re-hide hooks)
    if self.db.hiddenTextures then
        local texturesToShow = {}
        for textureName, _ in pairs(self.db.hiddenTextures) do
            table.insert(texturesToShow, textureName)
            count = count + 1
        end
        wipe(self.db.hiddenTextures)
        for _, textureName in ipairs(texturesToShow) do
            local region = self:GetRegionByName(textureName)
            if region then
                pcall(function() region:SetAlpha(1); region:Show() end)
            end
        end
    end

    self:FeedbackShowAll(count)

    if self.RefreshFrameList then
        self:RefreshFrameList()
    end
end

---------------------------------------------------------------------------
-- Re-assert hidden state after combat.
-- The Show/SetShown/SetAlpha hooks intentionally do nothing while
-- InCombatLockdown() is true (calling Hide() on a protected frame in combat
-- taints it), so a frame whose OnEvent shows it mid-combat stays visible
-- until combat ends. This sweep only touches frames that are actually
-- visible again, so it is cheap.
---------------------------------------------------------------------------
function HA:ResweepHiddenFrames()
    if not self.db or not self.db.hiddenFrames then return end
    for frameName in pairs(self.db.hiddenFrames) do
        -- Mouseover reveal keeps frames shown on purpose - never fight it
        if not self:IsFading(frameName) and not self._editModeRevealed[frameName]
           and not self:IsMouseoverFrame(frameName) then
            local frame = self:GetFrameByName(frameName)
            if frame and frame:IsShown() then
                self:DebugLog("Re-hiding after combat: " .. frameName)
                self:SecureHideFrame(frame, frameName)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Reapply all hidden frames (after login/reload)
---------------------------------------------------------------------------
function HA:ReapplyHiddenFrames()
    if not self.db or not self.db.hiddenFrames then return end

    local failed = {}
    for frameName, _ in pairs(self.db.hiddenFrames) do
        local frame = self:GetFrameByName(frameName)
        if frame then
            self:SecureHideFrame(frame, frameName)
        else
            table.insert(failed, frameName)
        end
    end

    -- Retry frames that did not exist yet (max 3 attempts, 2s apart).
    -- Self-rescheduling loop: waiting out combat does not consume an attempt,
    -- because hiding a protected frame in combat raises ADDON_ACTION_BLOCKED.
    if #failed > 0 then
        local function RetryPass(pending)
            C_Timer.After(2.0, function()
                if not HA.db then return end

                if InCombatLockdown() then
                    HA:DebugLog("Frame retry postponed (in combat)")
                    RetryPass(pending)   -- try again later, same attempt budget
                    return
                end

                local stillFailed = {}
                for _, frameName in ipairs(pending) do
                    local frame = HA:GetFrameByName(frameName)
                    if not HA.db.hiddenFrames[frameName] then
                        HA._frameRetries[frameName] = nil   -- shown, or another profile meanwhile
                    elseif frame then
                        HA:SecureHideFrame(frame, frameName)
                        HA._frameRetries[frameName] = nil
                    else
                        local retries = (HA._frameRetries[frameName] or 0) + 1
                        if retries < 3 then
                            HA._frameRetries[frameName] = retries
                            table.insert(stillFailed, frameName)
                            HA:DebugLog("Retry " .. retries .. "/3 for frame: " .. frameName)
                        else
                            HA:DebugLog("Giving up on frame after 3 retries: " .. frameName)
                            HA._frameRetries[frameName] = nil
                        end
                    end
                end

                if #stillFailed > 0 then
                    RetryPass(stillFailed)
                end
            end)
        end
        RetryPass(failed)
    end
end

---------------------------------------------------------------------------
-- Mouseover reveal system: show hidden frames at reduced alpha on hover
---------------------------------------------------------------------------
HA._mouseoverHovered = {}    -- frameName -> true while mouse is over it
HA._mouseoverHooked = {}     -- frameName -> true once the frame is watched
HA._mouseoverTicker = nil    -- runs while mouseover reveal is enabled

-- Whether the cursor is inside the frame's bounds.
-- IsMouseOver is a pure geometry test, so unlike OnEnter/OnLeave it stays
-- true when a mouse-enabled CHILD (an action button, for instance) holds the
-- mouse focus. That distinction is the whole point of this system: moving
-- from a bar's empty area onto one of its buttons fires the bar's OnLeave,
-- which used to hide the bar the moment the cursor touched an icon.
local function IsCursorInRect(frame)
    local ok, l = pcall(frame.GetLeft, frame)
    if not ok or not l then return false end
    local r, t, b = frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not r or not t or not b then return false end
    local scale = frame:GetEffectiveScale()
    if not scale or scale <= 0 then return false end
    local x, y = GetCursorPosition()
    if not x or not y then return false end

    -- A cursor that is outside the game window (typing on another monitor)
    -- is reported with coordinates outside - or clamped to the edge of - the
    -- screen. That must never count as hovering a bar sitting in a corner.
    local uiScale = UIParent:GetEffectiveScale()
    if uiScale and uiScale > 0 then
        local ux, uy = x / uiScale, y / uiScale
        if ux <= 1 or uy <= 1 or ux >= GetScreenWidth() - 1 or uy >= GetScreenHeight() - 1 then
            return false
        end
    end

    x, y = x / scale, y / scale
    return x >= l and x <= r and y >= b and y <= t
end

local function IsCursorOver(frame)
    if not frame then return false end
    local ok, over = pcall(frame.IsMouseOver, frame)
    if ok and over == true then return true end
    -- IsMouseOver reports false for a hidden frame, so fall back to plain
    -- rectangle math. That keeps the alpha-immune frames below - which have
    -- to be really hidden - reachable by hovering their old position.
    -- A frame that is shown (faded to alpha 0) is answered by IsMouseOver
    -- alone; the rectangle test would only add false hits.
    local okShown, shown = pcall(frame.IsShown, frame)
    if okShown and shown then return false end
    return IsCursorInRect(frame)
end

-- The Minimap widget draws its map independently of alpha: SetAlpha(0) on it
-- or on its cluster fades the border artwork but leaves the map itself fully
-- visible. Frames listed here therefore need a real Hide()/Show() alongside
-- the alpha change that mouseover reveal uses.
local ALPHA_IMMUNE = {
    ["Minimap"]        = true,
    ["MinimapCluster"] = true,
}

local function ApplyAlphaImmune(frameName, revealed)
    if not ALPHA_IMMUNE[frameName] then return end
    local mm = _G["Minimap"]
    if type(mm) ~= "table" or not mm.Show then return end
    pcall(function()
        if revealed then mm:Show() else mm:Hide() end
    end)
end

-- A frame kept shown at alpha 0 is invisible but still swallows mouse input,
-- so whatever sits underneath it - another addon's minimap button, for
-- instance - silently stops responding to clicks. Hover detection now works
-- purely from cursor geometry, so mouse input can be switched off while the
-- frame is faded out and restored when it fades back in.
HA._mouseoverPrevMouse = {}

local function SetClickPassThrough(frame, frameName, passThrough)
    if not frame or not frame.EnableMouse then return end
    -- EnableMouse is protected; never attempt it on a protected frame in combat
    if not (HA.CanToggleVisibility and HA.CanToggleVisibility(frame)) then return end

    -- Blizzard's bars (micro menu, bags, action bars) hold their clickable
    -- parts in children. Faded out, those children would still answer the
    -- mouse - hovering the invisible bag button showed its tooltip - so they
    -- are switched off with the frame and given back when it fades in.
    local barLike = HA.IsEditModeNamed and HA.IsEditModeNamed(frameName)

    if passThrough then
        if HA._mouseoverPrevMouse[frameName] == nil then
            local ok, enabled = pcall(frame.IsMouseEnabled, frame)
            HA._mouseoverPrevMouse[frameName] = (ok and enabled) and true or false
        end
        pcall(function() frame:EnableMouse(false) end)
        if barLike then HA:SetBarMouse(frame, frameName, true, true) end
    else
        local prev = HA._mouseoverPrevMouse[frameName]
        if prev ~= nil then
            pcall(function() frame:EnableMouse(prev) end)
            HA._mouseoverPrevMouse[frameName] = nil
        end
        if barLike then HA:SetBarMouse(frame, frameName, false) end
    end
end

-- A frame is shown again: undo everything mouseover mode did to it
function HA:LeaveMouseoverState(frame, frameName)
    self._mouseoverHovered[frameName] = nil
    -- Mouseover mode may have hidden the minimap separately; bring it back
    ApplyAlphaImmune(frameName, true)
    -- and restore mouse input that was switched off while it was faded out
    SetClickPassThrough(frame, frameName, false)
end

-- Polls every mouseover-hidden frame and fades it in or out purely from
-- cursor geometry. This replaces the old OnEnter/OnLeave hooks, which could
-- not work correctly on frames that have mouse-enabled children:
--   * moving from the bar onto one of its buttons fired the bar's OnLeave,
--     so every icon vanished the moment the cursor touched one
--   * entering the bar directly over a button never fired its OnEnter,
--     so the bar would not appear at all
-- Alpha is only written on a state change, so a steady hover costs nothing
-- beyond the IsMouseOver checks.
local function MouseoverTick()
    if not HA:UsesMouseover() then
        HA:StopMouseoverWatch()
        return
    end

    local db = HA.db
    if not db or not db.hiddenFrames then return end
    local alpha = HA:GetSetting("mouseoverAlpha") or 1.0

    for frameName in pairs(db.hiddenFrames) do
        local f = HA:IsMouseoverFrame(frameName) and HA:GetFrameByName(frameName)
        if f and not HA._editModeRevealed[frameName] and not HA:IsFading(frameName) then
            local over = IsCursorOver(f)
            if over and not HA._mouseoverHovered[frameName] then
                HA._mouseoverHovered[frameName] = true
                pcall(function() f:SetAlpha(alpha) end)
                ApplyAlphaImmune(frameName, true)
                SetClickPassThrough(f, frameName, false)
            elseif not over and HA._mouseoverHovered[frameName] then
                HA._mouseoverHovered[frameName] = nil
                pcall(function() f:SetAlpha(0) end)
                ApplyAlphaImmune(frameName, false)
                SetClickPassThrough(f, frameName, true)
            end
        end
    end
end

-- Mouseover reveal applies to every hidden frame when the option is on, and to
-- single frames that were marked in their right-click menu (db.mouseoverFrames)
function HA:IsMouseoverFrame(frameName)
    if self:GetSetting("mouseoverReveal") then return true end
    local marked = self.db and self.db.mouseoverFrames
    return (marked and marked[frameName]) and true or false
end

function HA:UsesMouseover()
    if self:GetSetting("mouseoverReveal") then return true end
    local marked = self.db and self.db.mouseoverFrames
    return (marked and next(marked)) and true or false
end

function HA:StartMouseoverWatch()
    if self._mouseoverTicker then return end
    if not self:UsesMouseover() then return end
    self._mouseoverTicker = C_Timer.NewTicker(0.1, MouseoverTick)
end

function HA:StopMouseoverWatch()
    if self._mouseoverTicker then
        self._mouseoverTicker:Cancel()
        self._mouseoverTicker = nil
    end
    wipe(self._mouseoverHovered)
end

-- Kept for the existing call sites in SecureHideFrame / ApplyMouseoverRevealMode.
-- No script hooks and no EnableMouse are needed any more: IsMouseOver is a
-- geometry test that works regardless of a frame's mouse-enabled state, which
-- also removes a protected call that could be blocked in combat.
function HA:SetupMouseoverReveal(frame, frameName)
    self._mouseoverHooked[frameName] = true
    self:StartMouseoverWatch()
end

-- Re-apply hiding mode for all hidden frames (called when mouseoverReveal changes)
-- onlyName: re-apply for that frame only (a single frame was marked / unmarked)
function HA:ApplyMouseoverRevealMode(onlyName)
    if not self.db or not self.db.hiddenFrames then return end
    -- Toggling the setting in combat used to be dropped silently and never
    -- caught up; remember it so combat end applies the new mode.
    if InCombatLockdown() then
        self._mouseoverModePending = true
        self:DebugLog("Mouseover reveal mode change deferred until combat ends")
        return
    end
    self._mouseoverModePending = false

    for frameName, _ in pairs(self.db.hiddenFrames) do
        local frame = (not onlyName or onlyName == frameName) and self:GetFrameByName(frameName)
        if frame then
            local reveal = self:IsMouseoverFrame(frameName)
            if reveal then
                -- Mouseover mode: keep the frame shown at alpha 0 so it can
                -- fade back in. EnableMouse is no longer needed - the watcher
                -- detects hovering from geometry, not from mouse events.
                local alphaOnly = HA.IsAlphaOnly(frame)
                if alphaOnly then
                    self:SetBarMouse(frame, frameName, false)   -- the frame's own mouse input is handled below
                end
                local forceShow = self:ShouldForceShow(frameName)
                pcall(function()
                    if not alphaOnly and forceShow then frame:Show() end
                    frame:SetAlpha(0)
                end)
                -- Alpha alone does not blank the minimap; hide it for real
                ApplyAlphaImmune(frameName, false)
                -- Invisible frames must not swallow clicks meant for others
                SetClickPassThrough(frame, frameName, true)
                self:SetupMouseoverReveal(frame, frameName)
            else
                -- Normal mode: fully hide the frame. A hidden frame cannot
                -- receive input anyway, so give its mouse setting back.
                self._mouseoverHovered[frameName] = nil
                SetClickPassThrough(frame, frameName, false)
                if HA.IsAlphaOnly(frame) then
                    pcall(function() frame:SetAlpha(0) end)
                    self._alphaHidden[frameName] = true
                    self:StartAlphaKeeper()
                    self:SetBarMouse(frame, frameName, true)
                else
                    pcall(function()
                        frame:Hide()
                        frame:SetAlpha(0)
                    end)
                end
            end
        end
    end

    -- The watcher only needs to run while some frame uses mouseover reveal
    if self:UsesMouseover() then
        self:StartMouseoverWatch()
    else
        self:StopMouseoverWatch()
    end
end

-- Mark / unmark one frame for mouseover reveal (right-click menu, /hide mouseover)
function HA:SetMouseoverFrame(frameName, on)
    if not self.db or type(frameName) ~= "string" or frameName == "" then return false end
    if InCombatLockdown() then
        self:FeedbackCombatError()
        return false
    end
    if type(self.db.mouseoverFrames) ~= "table" then self.db.mouseoverFrames = {} end
    self.db.mouseoverFrames[frameName] = on and true or nil
    if on then
        -- the frame is faded out and revealed on hover from now on
        self._mouseoverHovered[frameName] = nil
    else
        -- unmarking a frame that is faded out: it goes back to plain hidden
        self._mouseoverHovered[frameName] = nil
    end
    self:ApplyMouseoverRevealMode(frameName)
    return true
end

---------------------------------------------------------------------------
-- Edit Mode managed frames
--
-- Blizzard's Edit Mode lays out action bars, the stance / pet bars, the micro
-- menu, bags, unit frames and more, and re-runs that layout from many events
-- (a druid shapeshifting is enough). That layout code calls protected
-- functions, so if anything insecure has been mixed into the same call chain
-- the game reports ADDON_ACTION_BLOCKED against the addon - with a stack that
-- contains only Blizzard code. Hooks on those frames sit directly inside such
-- chains, so for them we keep the footprint as small as possible: see
-- UsesLightHooks and RehideAfterShow below.
---------------------------------------------------------------------------
local EDIT_MODE_FRAME_NAMES = {
    MainMenuBar = true, MainActionBar = true,
    MultiBarBottomLeft = true, MultiBarBottomRight = true, MultiBarRight = true, MultiBarLeft = true,
    MultiBar5 = true, MultiBar6 = true, MultiBar7 = true,
    StanceBar = true, PetActionBar = true, PossessActionBar = true, OverrideActionBar = true,
    ExtraAbilityContainer = true, ZoneAbilityFrame = true, EncounterBar = true,
    MicroMenuContainer = true, MicroMenu = true, MicroButtonAndBagsBar = true,
    BagsBar = true, BagBar = true,
    StatusTrackingBarManager = true, MainStatusTrackingBarContainer = true,
    SecondaryStatusTrackingBarContainer = true,
}

local function GetEditModeManagedNames()
    local names = {}
    local mgr = EditModeManagerFrame
    local systems = mgr and mgr.registeredSystemFrames
    if type(systems) ~= "table" then return names end
    for _, sysFrame in pairs(systems) do
        if type(sysFrame) == "table" and not IsForbiddenObject(sysFrame)
           and type(sysFrame.GetName) == "function" then
            local ok, name = pcall(sysFrame.GetName, sysFrame)
            if ok and name and name ~= "" then names[name] = true end
        end
    end
    return names
end

local function UsesLightHooks(frameName)
    if EDIT_MODE_FRAME_NAMES[frameName] then return true end
    return GetEditModeManagedNames()[frameName] == true
end
HA.IsEditModeNamed = UsesLightHooks

-- What to do when a hidden frame is shown again by Blizzard's code
local function RehideAfterShow(f, frameName)
    if HA:IsFading(frameName) or HA._editModeRevealed[frameName] then return end
    if HA.db and HA.db.hiddenFrames and HA.db.hiddenFrames[frameName] then
        if not InCombatLockdown() then
            if HA:IsMouseoverFrame(frameName) then
                -- Keep shown but ensure alpha stays correct
                if not HA._mouseoverHovered[frameName] then
                    f:SetAlpha(0)
                end
            else
                f:Hide()
                f:SetAlpha(0)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Securely hide a frame (with hook to prevent it from re-showing)
---------------------------------------------------------------------------
HA.hookedFrames = {}
-- frames temporarily shown by the Edit Mode reveal; the hide hooks stand down for these
HA._editModeRevealed = {}

function HA:SecureHideFrame(frame, frameName)
    if not frame then return false end
    self:CancelFade(frameName)      -- a running fade-in must not bring it back

    local reveal = self:IsMouseoverFrame(frameName)

    local alphaOnly = HA.IsAlphaOnly(frame)

    -- remember whether it was visible before we touched it (first time only)
    self:RememberShown(frame, frameName)

    local success, err = pcall(function()
        if alphaOnly then
            -- Action bars: alpha only, never Hide()/Show() (see "Action bars
            -- are hidden by alpha only" at the top of this file)
            frame:SetAlpha(0)
        elseif reveal then
            -- Mouseover mode: only set alpha to 0, keep frame shown for mouse events
            frame:SetAlpha(0)
            if self:ShouldForceShow(frameName) then frame:Show() end
        else
            frame:Hide()
            frame:SetAlpha(0)
        end
    end)

    if alphaOnly and success then
        self._alphaHidden[frameName] = true
        self:StartAlphaKeeper()
        -- an invisible bar must not swallow clicks (mouseover mode manages
        -- the frame's own mouse input itself)
        if not reveal then self:SetBarMouse(frame, frameName, true) end
    end

    -- The minimap ignores alpha, so in mouseover mode it needs a real Hide()
    if reveal then
        ApplyAlphaImmune(frameName, false)
        -- Faded out but still shown: let clicks reach whatever is underneath
        SetClickPassThrough(frame, frameName, true)
    end

    if not success then
        self:FeedbackError("ERROR_FRAME_PROTECTED", frameName)
        return false
    end

    -- NOTE: we deliberately do NOT call frame:UnregisterAllEvents() here.
    -- The WoW API offers no way to read a frame's registered events back
    -- (there is no GetRegisteredEvents; only GetFramesRegisteredForEvent,
    -- which works the other way round), so unregistering is a one-way trip:
    -- the frame would stay broken after being shown again until a /reload.
    -- Re-appearing is already prevented by the Show/SetShown/SetAlpha hooks
    -- installed below, which is the mechanism that actually keeps it hidden.

    -- Set up mouseover hooks if enabled
    if reveal then
        self:SetupMouseoverReveal(frame, frameName)
    end

    -- Keep it hidden when Blizzard's code shows or re-fades it.
    -- Action bars get no hooks at all: the alpha timer looks after them.
    if alphaOnly then
        self.hookedFrames[frameName] = "alpha"
    elseif not self.hookedFrames[frameName] then
        local light = frame.HookScript and UsesLightHooks(frameName)
        local hookSuccess = pcall(function()
            if light then
                -- Edit Mode managed frames: ONE script hook on OnShow and nothing
                -- else. OnShow fires only when visibility really changes, runs as
                -- its own script (not inline in the caller's Lua), and avoids
                -- the Show / SetShown / SetAlpha hooks that Blizzard's layout
                -- code would trip over many times per update.
                -- (Mouseover reveal keeps these frames at alpha 0; its 100ms tick
                -- puts the alpha back if Blizzard resets it.)
                frame:HookScript("OnShow", function(f) RehideAfterShow(f, frameName) end)
            else
                hooksecurefunc(frame, "Show", function(f) RehideAfterShow(f, frameName) end)
                hooksecurefunc(frame, "SetShown", function(f, shown)
                    if shown then RehideAfterShow(f, frameName) end
                end)
                -- Hook SetAlpha so Blizzard's layout system can't reset opacity
                hooksecurefunc(frame, "SetAlpha", function(f, alpha)
                    if HA:IsFading(frameName) or HA._editModeRevealed[frameName] then return end
                    if HA._mouseoverHovered and HA._mouseoverHovered[frameName] then return end
                    if alpha and alpha > 0 and HA.db and HA.db.hiddenFrames and HA.db.hiddenFrames[frameName] then
                        if not InCombatLockdown() then
                            f:SetAlpha(0)
                        end
                    end
                end)
            end
        end)

        if hookSuccess then
            self.hookedFrames[frameName] = light and "light" or "full"
            self:DebugLog("Hooked frame: " .. frameName)
        else
            self:FeedbackError("ERROR_HOOK_FAILED", frameName)
            self:DebugLog("Hook FAILED for: " .. frameName)
        end
    end

    return true
end

---------------------------------------------------------------------------
-- /hide hooks: which hidden frames run with which kind of hook. Handy in a
-- bug report when Blizzard's layout code reports a blocked action.
---------------------------------------------------------------------------
function HA:PrintHookReport()
    local names = {}
    for frameName in pairs(self.db and self.db.hiddenFrames or {}) do names[#names + 1] = frameName end
    table.sort(names)
    self:Print("Hooks on hidden frames (" .. #names .. "):")
    local managed = GetEditModeManagedNames()
    for _, n in ipairs(names) do
        local mode = self.hookedFrames[n]
        local tag = (mode == "light") and "|cff00cc66OnShow only|r"
                 or (mode == "alpha") and "|cff00cc66alpha only (action bar, no hooks)|r"
                 or (mode == "full") and "|cffffcc00Show/SetShown/SetAlpha|r"
                 or "|cff888888no hook yet|r"
        local em = (managed[n] or EDIT_MODE_FRAME_NAMES[n]) and "  |cff7fbfffEdit Mode|r" or ""
        self:Print("  " .. n .. "  -  " .. tag .. em)
    end
    self:Print("Taint log: /console taintLog 2, reproduce, then see Logs\\taint.log")
end

---------------------------------------------------------------------------
-- Securely show a frame
---------------------------------------------------------------------------
-- force: show even a frame that was closed when we hid it (Edit Mode reveal)
function HA:SecureShowFrame(frame, frameName, force)
    if not frame then return end
    self:CancelFade(frameName)      -- a running fade-out must not hide it again

    -- Restore alpha: use saved alpha if exists, otherwise 1.0
    local alpha = 1.0
    if self.db and self.db.frameAlphas and self.db.frameAlphas[frameName] then
        alpha = self.db.frameAlphas[frameName]
    end

    local alphaOnly = HA.IsAlphaOnly(frame)
    local forceShow = self:ShouldForceShow(frameName, force)
    pcall(function()
        frame:SetAlpha(alpha)
        if not alphaOnly and forceShow then frame:Show() end
    end)
    if not force then self._wasShown[frameName] = nil end
    if alphaOnly then
        self._alphaHidden[frameName] = nil
        self:SetBarMouse(frame, frameName, false)
    end

    self:LeaveMouseoverState(frame, frameName)
end

---------------------------------------------------------------------------
-- Edit Mode reveal
--
-- A frame hidden with Hide Anything also has no Edit Mode selection box, so
-- it can no longer be positioned, and Edit Mode gives no hint why. While Edit
-- Mode is open, hidden frames that Edit Mode manages are therefore shown
-- again, and hidden once more when it closes. Nothing is written to the
-- saved hide list, so a crash or /reload inside Edit Mode loses nothing.
--
-- Attached with hooksecurefunc on EditModeManagerFrame (post-hooks cannot
-- taint the caller and write nothing into Blizzard's tables). Frames hidden by
-- combat / out-of-combat / conditional state drivers belong to the driver and
-- are left alone.
---------------------------------------------------------------------------
function HA:BeginEditModeReveal()
    if self._editModeReveal then return end
    if not self:GetSetting("editModeReveal") then return end
    if InCombatLockdown() then return end
    local hidden = self.db and self.db.hiddenFrames
    if not hidden or not next(hidden) then return end

    local managed = GetEditModeManagedNames()
    local revealed = {}
    for frameName in pairs(hidden) do
        if managed[frameName] then
            local frame = self:GetFrameByName(frameName)
            if frame and HA.CanToggleVisibility(frame) then
                -- Mark first: the Show/SetAlpha hooks consult this table
                self._editModeRevealed[frameName] = true
                revealed[#revealed + 1] = frameName
                self:SecureShowFrame(frame, frameName, true)
            end
        end
    end
    self._editModeReveal = #revealed > 0
    if self._editModeReveal then
        self:DebugLog("Edit Mode open: revealed " .. #revealed .. " hidden frame(s)")
    end
end

function HA:EndEditModeReveal()
    if not self._editModeReveal then return end
    self._editModeReveal = false

    local revealed = self._editModeRevealed
    self._editModeRevealed = {}

    -- Edit Mode closes itself the moment combat starts. Hiding a bar now would
    -- run Blizzard's own hide/layout handlers inside our call, in combat, which
    -- is exactly what gets reported as ADDON_ACTION_BLOCKED. Touch nothing: the
    -- suspension is already cleared, so the hooks and the post-combat resweep
    -- (PLAYER_REGEN_ENABLED) put the frames back.
    if InCombatLockdown() then
        self:DebugLog("Edit Mode closed in combat: re-hide deferred until combat ends")
        return
    end
    local hidden = self.db and self.db.hiddenFrames
    for frameName in pairs(revealed) do
        -- Skip frames the user unhid while Edit Mode was open
        if hidden and hidden[frameName] then
            local frame = self:GetFrameByName(frameName)
            -- Edit Mode closes by itself when combat starts. A protected frame
            -- cannot be hidden then; ResweepHiddenFrames catches it as soon as
            -- combat ends.
            if frame and HA.CanToggleVisibility(frame) then
                self:SecureHideFrame(frame, frameName)
            end
        end
    end
end

function HA:SetupEditModeReveal()
    if self._editModeRevealSetup then return end
    if not EditModeManagerFrame then return end   -- clients without Edit Mode
    self._editModeRevealSetup = true

    -- hooksecurefunc post-hooks: the sanctioned way to follow a Blizzard
    -- function. They write nothing into Blizzard's own tables (registering on
    -- EventRegistry does: it inserts our function and our table as a key into
    -- its callback tables, which its secure code then reads).
    local mgr = EditModeManagerFrame
    if mgr.EnterEditMode and mgr.ExitEditMode then
        hooksecurefunc(mgr, "EnterEditMode", function() HA:BeginEditModeReveal() end)
        hooksecurefunc(mgr, "ExitEditMode",  function() HA:EndEditModeReveal()  end)
    elseif mgr.HookScript then
        mgr:HookScript("OnShow", function() HA:BeginEditModeReveal() end)
        mgr:HookScript("OnHide", function() HA:EndEditModeReveal()  end)
    end
end

---------------------------------------------------------------------------
-- Set frame alpha (opacity)
---------------------------------------------------------------------------
function HA:SetFrameAlpha(frameName, alpha)
    local L = self.L

    if not frameName or frameName == "" then
        self:FeedbackError("ERROR_FRAME_NIL")
        return false
    end

    -- Clamp alpha 0.0 - 1.0
    alpha = math.max(0, math.min(1, alpha))

    -- If alpha is 1.0, remove from frameAlphas (reset)
    if alpha >= 1.0 then
        self.db.frameAlphas[frameName] = nil
        local frame = self:GetFrameByName(frameName)
        if frame and not self.db.hiddenFrames[frameName] then
            pcall(function() frame:SetAlpha(1) end)
        end
        self:ChatMsg(L["ALPHA_RESET"]:format(frameName))
    else
        self.db.frameAlphas[frameName] = alpha
        local frame = self:GetFrameByName(frameName)
        if frame and not self.db.hiddenFrames[frameName] then
            pcall(function() frame:SetAlpha(alpha) end)
        end
        self:ChatMsg(L["ALPHA_SET"]:format(frameName, math.floor(alpha * 100)))
    end

    if self.RefreshFrameList then
        self:RefreshFrameList()
    end

    return true
end

---------------------------------------------------------------------------
-- Get frame alpha (returns 0.0-1.0, defaults to 1.0)
---------------------------------------------------------------------------
function HA:GetFrameAlpha(frameName)
    if self.db and self.db.frameAlphas and self.db.frameAlphas[frameName] then
        return self.db.frameAlphas[frameName]
    end
    return 1.0
end

---------------------------------------------------------------------------
-- Reapply frame alphas (after login/reload)
---------------------------------------------------------------------------
function HA:ReapplyFrameAlphas()
    if not self.db or not self.db.frameAlphas then return end
    for frameName, alpha in pairs(self.db.frameAlphas) do
        if not self.db.hiddenFrames[frameName] then
            local frame = self:GetFrameByName(frameName)
            if frame then
                pcall(function() frame:SetAlpha(alpha) end)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Combat auto-hide: secure state drivers (immune to taint)
---------------------------------------------------------------------------
HA._combatStateDrivers = {}  -- frameName -> true if combat condition drives visibility

---------------------------------------------------------------------------
-- Unified visibility driver builder
-- A frame can only carry ONE "visibility" state driver, so combat hide,
-- out-of-combat hide, and conditional hides (mounted / vehicle / pet battle)
-- are merged into a single macro condition string here.
-- Example results:
--   combat only            -> "[combat] hide; show"
--   combat + mounted       -> "[combat] hide; [mounted] hide; show"
--   out-of-combat          -> "[combat] show; hide"
--   mounted + vehicle      -> "[mounted] hide; [vehicleui] hide; show"
---------------------------------------------------------------------------

-- Conditional hide keys -> macro conditionals (edition-gated in the UI)
HA.COND_HIDE_KEYS = {
    { key = "mounted",   macro = "mounted",   label = "COND_MOUNTED" },
    { key = "vehicle",   macro = "vehicleui", label = "COND_VEHICLE" },
    { key = "petbattle", macro = "petbattle", label = "COND_PETBATTLE" },
    -- Available in every client's macro-conditional set
    { key = "group",     macro = "group",     label = "COND_GROUP" },
    { key = "flying",    macro = "flying",    label = "COND_FLYING" },
    { key = "swimming",  macro = "swimming",  label = "COND_SWIMMING" },
    { key = "stealth",   macro = "stealth",   label = "COND_STEALTH" },
    -- target and pet state (macro conditionals that every client knows)
    { key = "target",    macro = "exists",    label = "COND_TARGET" },
    { key = "notarget",  macro = "noexists",  label = "COND_NOTARGET" },
    { key = "harm",      macro = "harm",      label = "COND_HARM" },
    { key = "pet",       macro = "pet",       label = "COND_PET" },
    { key = "nopet",     macro = "nopet",     label = "COND_NOPET" },
    { key = "dead",      macro = "dead",      label = "COND_DEAD" },
    { key = "indoors",   macro = "indoors",   label = "COND_INDOORS" },
    { key = "outdoors",  macro = "outdoors",  label = "COND_OUTDOORS" },
}

-- Keys that only exist on some clients (the rest show everywhere)
HA.COND_HIDE_EDITIONS = {
    vehicle   = { retail = true, mop = true },
    petbattle = { retail = true, mop = true },
}

function HA:BuildVisibilityDriver(frameName)
    local db = self.db
    if not db then return nil end

    -- Out-of-combat hide overrides everything (mutually exclusive by design)
    if db.oocHideFrames and db.oocHideFrames[frameName] then
        return "[combat] show; hide"
    end

    local parts = {}
    if db.combatHideFrames and db.combatHideFrames[frameName] then
        table.insert(parts, "[combat] hide")
    end
    local cond = db.condHides and db.condHides[frameName]
    if cond then
        for _, def in ipairs(self.COND_HIDE_KEYS) do
            if cond[def.key] then
                table.insert(parts, "[" .. def.macro .. "] hide")
            end
        end
    end

    if #parts == 0 then return nil end
    return table.concat(parts, "; ") .. "; show"
end

-- (Re)apply the merged driver for one frame. Registers, updates, or removes
-- the state driver as needed. Must be called outside combat.
function HA:UpdateVisibilityDriver(frameName)
    if InCombatLockdown() then return false end

    local frame = self:GetFrameByName(frameName)
    if not frame then return false end

    local driver = self:BuildVisibilityDriver(frameName)
    local hasCombat = self.db and self.db.combatHideFrames and self.db.combatHideFrames[frameName]
    local hasOOC    = self.db and self.db.oocHideFrames and self.db.oocHideFrames[frameName]

    if driver then
        -- RegisterStateDriver replaces any previous driver for the same state
        local ok = pcall(RegisterStateDriver, frame, "visibility", driver)
        if ok then
            self._combatStateDrivers[frameName] = hasCombat and true or nil
            self._oocStateDrivers[frameName] = hasOOC and true or nil
            self._condStateDrivers[frameName] = true
            self:DebugLog("Visibility driver for " .. frameName .. ": " .. driver)
            return true
        end
        return false
    else
        -- Only a frame one of our rules may have hidden is shown again; without
        -- this a closed window opened just because it left the list.
        local ruled = self._condStateDrivers[frameName]
            or (self._combatHiddenNow and self._combatHiddenNow[frameName])
            or (self._oocHiddenNow and self._oocHiddenNow[frameName])
        pcall(UnregisterStateDriver, frame, "visibility")
        self._combatStateDrivers[frameName] = nil
        self._oocStateDrivers[frameName] = nil
        self._condStateDrivers[frameName] = nil
        -- Restore visibility if not permanently hidden
        if ruled and not (self.db and self.db.hiddenFrames and self.db.hiddenFrames[frameName]) then
            pcall(function() frame:Show() end)
        end
        self:DebugLog("Removed visibility driver for: " .. frameName)
        return true
    end
end

-- A frame that was hidden at login got no driver for its combat / out-of-combat
-- / conditional rules. Once it is shown again the rules have to work at once,
-- not only after the next /reload.
function HA:RestoreVisibilityRules(frameName)
    if self._condStateDrivers[frameName] or not self:BuildVisibilityDriver(frameName) then return end
    self:UpdateVisibilityDriver(frameName)
end

-- Unconditionally remove the visibility driver for a frame, regardless of
-- what the db still contains. Used by ResetDB / LoadProfile, which tear down
-- drivers BEFORE swapping the database (UpdateVisibilityDriver would just
-- rebuild them from the old entries).
function HA:RemoveVisibilityDriver(frameName)
    if InCombatLockdown() then return false end
    local frame = self:GetFrameByName(frameName)
    if frame then
        pcall(UnregisterStateDriver, frame, "visibility")
        if not (self.db and self.db.hiddenFrames and self.db.hiddenFrames[frameName]) then
            pcall(function() frame:Show() end)
        end
    end
    self._combatStateDrivers[frameName] = nil
    self._oocStateDrivers[frameName] = nil
    self._condStateDrivers[frameName] = nil
    return true
end

-- Register a secure state driver for combat visibility (must be called outside combat)
function HA:RegisterCombatStateDriver(frameName)
    return self:UpdateVisibilityDriver(frameName)
end

-- Unregister a combat state driver (must be called outside combat).
-- The db entry is already removed by the caller; this rebuilds the merged
-- driver from whatever conditions remain.
function HA:UnregisterCombatStateDriver(frameName)
    return self:UpdateVisibilityDriver(frameName)
end

-- Toggle a conditional hide flag (mounted / vehicle / petbattle)
function HA:SetCondHide(frameName, condKey, enabled)
    if InCombatLockdown() then
        self:FeedbackCombatError()
        return false
    end
    if not self.db.condHides then self.db.condHides = {} end
    local cond = self.db.condHides[frameName]
    if enabled then
        if not cond then cond = {}; self.db.condHides[frameName] = cond end
        cond[condKey] = true
    elseif cond then
        cond[condKey] = nil
        if not next(cond) then self.db.condHides[frameName] = nil end
    end
    return self:UpdateVisibilityDriver(frameName)
end

function HA:GetCondHide(frameName, condKey)
    local cond = self.db and self.db.condHides and self.db.condHides[frameName]
    return cond and cond[condKey] == true
end

-- Reapply all combat state drivers (after login/reload)
function HA:ReapplyCombatStateDrivers()
    if not self.db or not self.db.combatHideFrames then return end
    if InCombatLockdown() then return end

    for frameName, _ in pairs(self.db.combatHideFrames) do
        -- Only register state drivers for frames not permanently hidden
        if not self.db.hiddenFrames[frameName] then
            self:UpdateVisibilityDriver(frameName)
        end
    end
end

-- Reapply all conditional hide drivers (after login/reload)
function HA:ReapplyCondHideDrivers()
    if not self.db or not self.db.condHides then return end
    if InCombatLockdown() then return end

    for frameName, _ in pairs(self.db.condHides) do
        if not self.db.hiddenFrames[frameName] then
            self:UpdateVisibilityDriver(frameName)
        end
    end
end

---------------------------------------------------------------------------
-- Combat auto-hide: hide tagged frames on combat start
---------------------------------------------------------------------------
HA._combatHiddenNow = nil

-- Show()/Hide() on a PROTECTED frame while in combat raises
-- ADDON_ACTION_BLOCKED. pcall cannot suppress that - it is an engine taint
-- event, not a Lua error - so the call has to be avoided outright rather
-- than attempted and caught. SetAlpha is not protected and always works,
-- which is why it serves as the stand-in below.
local function CanToggleVisibility(frame)
    if not frame then return false end
    if not InCombatLockdown() then return true end
    if frame.IsProtected then
        local ok, protected = pcall(frame.IsProtected, frame)
        if ok and protected then return false end
    end
    return true
end
HA.CanToggleVisibility = CanToggleVisibility

function HA:ApplyCombatHides()
    if not self.db or not self.db.combatHideFrames then return end
    self._combatHiddenNow = {}
    for frameName, _ in pairs(self.db.combatHideFrames) do
        -- Only hide frames that are currently visible and not already hidden by the user
        if not self.db.hiddenFrames[frameName] then
            -- If a state driver is registered, it handles hiding automatically
            if self._combatStateDrivers[frameName] then
                self._combatHiddenNow[frameName] = "statedriver"
            else
                local frame = self:GetFrameByName(frameName)
                if frame and frame:IsShown() then
                    -- This runs on PLAYER_REGEN_DISABLED, i.e. always in
                    -- combat, so protected frames go straight to alpha.
                    if CanToggleVisibility(frame) then
                        pcall(function() frame:Hide() end)
                        self._combatHiddenNow[frameName] = "hide"
                    else
                        pcall(function() frame:SetAlpha(0) end)
                        self._combatHiddenNow[frameName] = "alpha"
                        self:DebugLog("Protected in combat, used alpha: " .. frameName)
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Combat auto-hide: restore frames after combat ends
---------------------------------------------------------------------------
function HA:RevertCombatHides()
    if not self._combatHiddenNow then return end
    for frameName, hideMethod in pairs(self._combatHiddenNow) do
        -- Only restore if the user didn't manually hide it during combat
        if not self.db.hiddenFrames[frameName] then
            if hideMethod == "statedriver" then
                -- State driver handles show automatically, nothing to do
            else
                local frame = self:GetFrameByName(frameName)
                if frame then
                    local alpha = self:GetFrameAlpha(frameName)
                    pcall(function()
                        frame:SetAlpha(alpha)
                        frame:Show()
                    end)
                end
            end
        end
    end
    self._combatHiddenNow = nil
end

---------------------------------------------------------------------------
-- Out-of-combat auto-hide: secure state drivers (inverse of combat-hide)
-- The frame is shown while in combat and hidden when out of / leaving combat.
-- Uses the same taint-free RegisterStateDriver mechanism, with the macro
-- condition flipped to "[combat] show; hide".
---------------------------------------------------------------------------
HA._oocStateDrivers = {}   -- frameName -> true if OOC condition drives visibility
HA._condStateDrivers = {}  -- frameName -> true if any merged visibility driver active

-- Both delegate to the unified builder (see UpdateVisibilityDriver above);
-- the db entry is added/removed by the caller before these are invoked.
function HA:RegisterOOCStateDriver(frameName)
    return self:UpdateVisibilityDriver(frameName)
end

function HA:UnregisterOOCStateDriver(frameName)
    return self:UpdateVisibilityDriver(frameName)
end

function HA:ReapplyOOCStateDrivers()
    if not self.db or not self.db.oocHideFrames then return end
    if InCombatLockdown() then return end

    for frameName, _ in pairs(self.db.oocHideFrames) do
        if not self.db.hiddenFrames[frameName] then
            self:UpdateVisibilityDriver(frameName)
        end
    end
end

-- Manual fallback for frames without a working state driver
HA._oocHiddenNow = nil

-- Hide out-of-combat frames (called when leaving combat and on login)
function HA:ApplyOOCHides()
    if not self.db or not self.db.oocHideFrames then return end
    self._oocHiddenNow = {}
    for frameName, _ in pairs(self.db.oocHideFrames) do
        if not self.db.hiddenFrames[frameName] then
            if self._oocStateDrivers[frameName] then
                self._oocHiddenNow[frameName] = "statedriver"
            else
                local frame = self:GetFrameByName(frameName)
                if frame and frame:IsShown() then
                    if CanToggleVisibility(frame) then
                        pcall(function() frame:Hide() end)
                        self._oocHiddenNow[frameName] = "hide"
                    else
                        pcall(function() frame:SetAlpha(0) end)
                        self._oocHiddenNow[frameName] = "alpha"
                        self:DebugLog("Protected in combat, used alpha: " .. frameName)
                    end
                end
            end
        end
    end
end

-- Show out-of-combat frames again (called when entering combat)
function HA:RevertOOCHides()
    if not self.db or not self.db.oocHideFrames then return end
    for frameName, _ in pairs(self.db.oocHideFrames) do
        if not self.db.hiddenFrames[frameName] then
            -- State-driver frames reveal themselves automatically
            if not self._oocStateDrivers[frameName] then
                local frame = self:GetFrameByName(frameName)
                if frame then
                    local alpha = self:GetFrameAlpha(frameName)
                    -- Alpha is never protected, so restore it unconditionally
                    pcall(function() frame:SetAlpha(alpha) end)
                    -- This runs on PLAYER_REGEN_DISABLED (in combat). Show()
                    -- on a protected frame would be blocked; such frames are
                    -- handled by their state driver instead, and a frame that
                    -- was alpha-hidden is already visible again by now.
                    if CanToggleVisibility(frame) then
                        pcall(function() frame:Show() end)
                    else
                        self:DebugLog("Protected in combat, alpha-only reveal: " .. frameName)
                    end
                end
            end
        end
    end
    self._oocHiddenNow = nil
end

---------------------------------------------------------------------------
-- Process pending queue after combat
---------------------------------------------------------------------------
function HA:ProcessPendingQueue()
    if #pendingQueue == 0 then return end

    -- Take the list over first: an action that is refused because combat started
    -- again queues itself anew and must not be picked up by this same loop.
    local queued = pendingQueue
    pendingQueue = {}
    for _, entry in ipairs(queued) do
        if entry.action == "hide" then
            self:HideFrame(entry.name)
        elseif entry.action == "show" then
            self:ShowFrame(entry.name)
        elseif entry.action == "hidecvar" then
            self:HideCVar(entry.cvar)
        end
    end
end

---------------------------------------------------------------------------
-- Get count of hidden frames
---------------------------------------------------------------------------
function HA:GetHiddenCount()
    local count = 0
    if self.db and self.db.hiddenFrames then
        for _ in pairs(self.db.hiddenFrames) do
            count = count + 1
        end
    end
    if self.db and self.db.hiddenTextures then
        for _ in pairs(self.db.hiddenTextures) do
            count = count + 1
        end
    end
    return count
end

---------------------------------------------------------------------------
-- List hidden frames
---------------------------------------------------------------------------
function HA:ListHiddenFrames()
    local L = self.L
    local count = self:GetHiddenCount()

    if count == 0 then
        self:FeedbackNoFramesHidden()
        return
    end

    self:Print(L["LIST_HEADER"]:format(count))

    -- Improvement #8: Limit to 50 entries to avoid chat flood.
    -- Sorted (pairs() order is random) and shown with the readable label,
    -- plus a short tag for combat / out-of-combat auto-hide and custom opacity.
    local MAX_DISPLAY = 50
    local rows = {}
    for frameName in pairs(self.db.hiddenFrames) do
        local entry = self._catalogIndex[frameName]
        local label = entry and self:GetCatalogLabel(entry)
        local text = (label and label ~= frameName) and (label .. " |cff777780(" .. frameName .. ")|r") or frameName
        if self.db.combatHideFrames[frameName] then text = text .. " |cffff6644[C]|r" end
        if self.db.oocHideFrames and self.db.oocHideFrames[frameName] then text = text .. " |cff44ccff[O]|r" end
        if self.db.frameAlphas[frameName] then
            text = text .. (" |cffaaaaaa[%d%%]|r"):format(math.floor(self.db.frameAlphas[frameName] * 100 + 0.5))
        end
        rows[#rows + 1] = { sort = strlower(label or frameName), text = text }
    end
    table.sort(rows, function(a, b) return a.sort < b.sort end)
    if self.db.hiddenTextures then
        local textures = {}
        for textureName in pairs(self.db.hiddenTextures) do textures[#textures + 1] = textureName end
        table.sort(textures)
        for _, textureName in ipairs(textures) do
            rows[#rows + 1] = { text = textureName .. " |cff555560(Texture)|r" }
        end
    end
    for i = 1, math.min(#rows, MAX_DISPLAY) do
        self:Print(L["LIST_ENTRY"]:format(i, rows[i].text))
    end
    if count > MAX_DISPLAY then
        self:Print((L["LIST_TRUNCATED"] or "|cff888888...and %d more. Use /hide toggle to see all.|r"):format(count - MAX_DISPLAY))
    end
end

---------------------------------------------------------------------------
-- Lock / Unlock
---------------------------------------------------------------------------
function HA:LockFrames()
    self:SetSetting("locked", true)
    self:FeedbackLock()
end

function HA:UnlockFrames()
    self:SetSetting("locked", false)
    self:FeedbackUnlock()
end

function HA:ToggleLock()
    if self:GetSetting("locked") then
        self:UnlockFrames()
    else
        self:LockFrames()
    end
end

---------------------------------------------------------------------------
-- Reset all
---------------------------------------------------------------------------
HA.resetPending = false

function HA:RequestReset()
    local L = self.L
    if self.resetPending then
        self:ShowAllFrames(true)
        self:ResetDB()
        self:FeedbackReset()
        self.resetPending = false
    else
        self:Print(L["RESET_CONFIRM"])
        self.resetPending = true
        C_Timer.After(15, function()
            if not HA then return end
            HA.resetPending = false
        end)
    end
end

function HA:ConfirmReset()
    self.resetPending = true
    self:RequestReset()
end

---------------------------------------------------------------------------
-- LibDataBroker data object (for bar addons: Titan Panel, ChocolateBar, etc.)
---------------------------------------------------------------------------
function HA:InitLDB()
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    if not LDB then return end

    self.ldbObject = LDB:NewDataObject("HideAnything", {
        type    = "launcher",
        label   = "HideAnything",
        icon    = "Interface\\Icons\\INV_Misc_Eye_02",
        OnClick = function(frame, button)
            if button == "LeftButton" then
                if IsShiftKeyDown() then
                    HA:ShowAllFrames()
                else
                    HA:ToggleOptionsPanel()
                end
            elseif button == "RightButton" then
                HA:ToggleQuickMenu(frame)
            end
        end,
        OnTooltipShow = function(tooltip)
            local L = HA.L
            tooltip:AddLine(L["MINIMAP_TOOLTIP_TITLE"])
            tooltip:AddLine(" ")
            tooltip:AddLine(L["MINIMAP_TOOLTIP_LEFT"], 1, 1, 1)
            tooltip:AddLine(L["MINIMAP_TOOLTIP_RIGHT"] or "|cff00cc66Right-Click|r: Quick menu", 1, 1, 1)
            tooltip:AddLine(L["MINIMAP_TOOLTIP_SHIFT"], 1, 1, 1)
            tooltip:AddLine(L["MINIMAP_TOOLTIP_DRAG"], 1, 1, 1)
            local count = HA:GetHiddenCount()
            if count > 0 then
                tooltip:AddLine(" ")
                tooltip:AddLine(L["STATUS_HIDDEN_COUNT"]:format(count), 1, 0.82, 0)
            end
        end,
    })
end

---------------------------------------------------------------------------
-- Texture/Region hiding system
---------------------------------------------------------------------------

-- Hook a texture/region to prevent re-showing
function HA:HookTexture(region, textureName)
    if self.hookedFrames[textureName] then return end
    local ok = pcall(function()
        hooksecurefunc(region, "Show", function(r)
            if HA.db and HA.db.hiddenTextures and HA.db.hiddenTextures[textureName] then
                pcall(function() r:Hide(); r:SetAlpha(0) end)
            end
        end)
        if region.SetShown then
            hooksecurefunc(region, "SetShown", function(r, shown)
                if shown and HA.db and HA.db.hiddenTextures and HA.db.hiddenTextures[textureName] then
                    pcall(function() r:Hide(); r:SetAlpha(0) end)
                end
            end)
        end
        hooksecurefunc(region, "SetAlpha", function(r, alpha)
            if alpha and alpha > 0 and HA.db and HA.db.hiddenTextures and HA.db.hiddenTextures[textureName] then
                pcall(function() r:SetAlpha(0) end)
            end
        end)
    end)
    if ok then self.hookedFrames[textureName] = true end
end

-- Hide a texture/region by name
-- noUndo: called by undo / redo itself, which keeps its own history
function HA:HideTexture(textureName, noUndo)
    if not textureName or textureName == "" then return false end
    if not self.db or not self.db.hiddenTextures then return false end
    if self.db.hiddenTextures[textureName] then return false end

    local region = self:GetRegionByName(textureName)
    if not region then
        self:FeedbackFrameNotFound(textureName)
        return false
    end

    local ok = pcall(function()
        region:Hide()
        region:SetAlpha(0)
    end)
    if not ok then return false end

    self.db.hiddenTextures[textureName] = true
    self:HookTexture(region, textureName)

    local entry = self._catalogIndex[textureName]
    local displayName = entry and self:GetCatalogLabel(entry) or textureName
    self:FeedbackHide(displayName)
    if not noUndo then PushUndo({ type = "texture", action = "hide", texture = textureName }) end
    PushRecent(textureName)
    if self.RefreshFrameList then self:RefreshFrameList() end
    return true
end

-- Show a texture/region by name
function HA:ShowTexture(textureName, noUndo)
    if not textureName or textureName == "" then return false end
    if not self.db or not self.db.hiddenTextures then return false end
    if not self.db.hiddenTextures[textureName] then return false end

    self.db.hiddenTextures[textureName] = nil

    local region = self:GetRegionByName(textureName)
    if region then
        pcall(function()
            region:SetAlpha(1)
            region:Show()
        end)
    end

    local entry = self._catalogIndex[textureName]
    local displayName = entry and self:GetCatalogLabel(entry) or textureName
    self:FeedbackShow(displayName)
    if not noUndo then PushUndo({ type = "texture", action = "show", texture = textureName }) end
    if self.RefreshFrameList then self:RefreshFrameList() end
    return true
end

-- Reapply hidden textures after login/reload
function HA:ReapplyHiddenTextures()
    if not self.db or not self.db.hiddenTextures then return end

    local failed = {}
    for textureName, _ in pairs(self.db.hiddenTextures) do
        local region = self:GetRegionByName(textureName)
        if region then
            pcall(function() region:Hide(); region:SetAlpha(0) end)
            self:HookTexture(region, textureName)
        else
            table.insert(failed, textureName)
        end
    end

    -- Retry failed textures after a short delay
    if #failed > 0 then
        C_Timer.After(2.0, function()
            if not HA.db then return end
            for _, textureName in ipairs(failed) do
                local region = HA.db.hiddenTextures[textureName] and HA:GetRegionByName(textureName)
                if region then
                    pcall(function() region:Hide(); region:SetAlpha(0) end)
                    HA:HookTexture(region, textureName)
                end
            end
        end)
    end
end

---------------------------------------------------------------------------
-- Undo / Redo public API
---------------------------------------------------------------------------
local function DoUndoRedo(srcStack, dstStack, isUndo)
    local L = HA.L

    -- Undo/redo shows and hides frames, which is a protected operation on
    -- protected frames. The keybind path is disabled in combat, but the
    -- slash command is not, so guard here as HideFrame/ShowFrame do.
    if HA.inCombat or InCombatLockdown() then
        HA:FeedbackCombatError()
        return false
    end

    if #srcStack == 0 then
        local emptyKey = isUndo and "UNDO_EMPTY" or "REDO_EMPTY"
        local emptyFallback = isUndo and "Nothing to undo." or "Nothing to redo."
        HA:Print(L[emptyKey] or emptyFallback)
        return false
    end

    -- For undo: reverse the action (hide->show, show->hide)
    -- For redo: re-apply the action as-is
    local action = srcStack[#srcStack]
    local effectiveAction
    if action.type == "profile" then
        effectiveAction = "load"
    elseif isUndo then
        effectiveAction = (action.action == "hide") and "show" or "hide"
    else
        effectiveAction = action.action
    end

    -- Lock mode: nothing may come back by undoing it either
    if effectiveAction ~= "hide" and HA:GetSetting("locked") then
        HA:Print(L["FRAMES_LOCKED"])
        return false
    end
    if action.type == "profile" and HA._peeking then
        HA:Print(L["PEEK_BUSY"])
        return false
    end

    table.remove(srcStack)
    table.insert(dstStack, action)

    local hiddenKey = isUndo and "UNDO_HIDDEN" or "REDO_HIDDEN"
    local shownKey  = isUndo and "UNDO_SHOWN"  or "REDO_SHOWN"
    local hiddenFallback = isUndo and "Undo: hidden |cffff8800%s|r" or "Redo: hidden |cffff8800%s|r"
    local shownFallback  = isUndo and "Undo: shown |cff00ff00%s|r"  or "Redo: shown |cff00ff00%s|r"

    if action.type == "profile" then
        -- swap: the state being left is what the opposite step brings back
        local current, currentProfile = HA:SnapshotProfile(), HA.db.activeProfile
        current.settings = nil
        if HA:ApplySnapshot(action.state) then
            HA.db.activeProfile = action.profile and HA.db.profiles[action.profile] and action.profile or nil
            action.state, action.profile = current, currentProfile
            HA:LeaveFocusModeQuietly()
            HA:ChatMsg((isUndo and L["UNDO_PROFILE"] or L["REDO_PROFILE"]):format(action.name))
            if HA.RefreshProfileList then HA:RefreshProfileList() end
        end
    elseif action.type == "frame" then
        if effectiveAction == "show" then
            HA.db.hiddenFrames[action.name] = nil
            local frame = HA:GetFrameByName(action.name)
            if frame then
                HA:SecureShowFrame(frame, action.name)
                HA:RestoreVisibilityRules(action.name)
            end
            HA:ChatMsg((L[shownKey] or shownFallback):format(action.name))
        else
            local frame = HA:GetFrameByName(action.name)
            if frame then HA:SecureHideFrame(frame, action.name) end
            HA.db.hiddenFrames[action.name] = true
            HA:ChatMsg((L[hiddenKey] or hiddenFallback):format(action.name))
        end
    elseif action.type == "cvar" then
        if effectiveAction == "show" then
            HA:SafeSetCVar(action.cvar, HA:CVarShowValue(action.cvar))
            HA.db.hiddenCVars[action.cvar] = nil
            HA:ForgetCVar(action.cvar)
            HA:ApplyCVarCompanions(action.cvar, "1")
            HA:ChatMsg((L[shownKey] or shownFallback):format(action.cvar))
        else
            HA:RememberCVar(action.cvar)
            HA:SafeSetCVar(action.cvar, HA:CVarHideValue(action.cvar))
            HA.db.hiddenCVars[action.cvar] = true
            HA:ApplyCVarCompanions(action.cvar, "0")
            HA:ChatMsg((L[hiddenKey] or hiddenFallback):format(action.cvar))
        end
    elseif action.type == "texture" then
        if effectiveAction == "show" then
            HA:ShowTexture(action.texture, true)
        else
            HA:HideTexture(action.texture, true)
        end
    elseif action.type == "group" then
        -- Apply to every member frame recorded when the group was toggled
        local n = 0
        for _, frameName in ipairs(action.frames or {}) do
            local frame = HA:GetFrameByName(frameName)
            if effectiveAction == "show" then
                HA.db.hiddenFrames[frameName] = nil
                if frame then
                    HA:SecureShowFrame(frame, frameName)
                    HA:RestoreVisibilityRules(frameName)
                end
            else
                if frame then HA:SecureHideFrame(frame, frameName) end
                HA.db.hiddenFrames[frameName] = true
            end
            n = n + 1
        end
        if n > 0 then
            local key = (effectiveAction == "show") and shownKey or hiddenKey
            local fallback = (effectiveAction == "show") and shownFallback or hiddenFallback
            HA:ChatMsg((L[key] or fallback):format(action.group or "group"))
        end
    end

    if HA.RefreshFrameList then HA:RefreshFrameList() end
    return true
end

function HA:Undo()
    return DoUndoRedo(self._undoStack, self._redoStack, true)
end

function HA:Redo()
    return DoUndoRedo(self._redoStack, self._undoStack, false)
end

function HA:GetRecentlyHidden()
    return self._recentlyHidden
end

---------------------------------------------------------------------------
-- Favorites: frames the player starred (right-click menu or /hide fav).
-- They get a quick-access block at the top of the frame list.
---------------------------------------------------------------------------
function HA:IsFavorite(name)
    return self.db and type(self.db.favorites) == "table" and self.db.favorites[name] == true
end

function HA:SetFavorite(name, on)
    if not self.db or type(name) ~= "string" or name == "" then return false end
    if type(self.db.favorites) ~= "table" then self.db.favorites = {} end
    self.db.favorites[name] = on and true or nil
    return true
end

---------------------------------------------------------------------------
-- Custom frames
--
-- Any frame (another addon's, like TomTomCrazyArrow) can be added by its
-- global name. It then gets a row in the "Custom Frames" section with the same
-- controls as every catalog frame - hide switch, opacity, combat /
-- out-of-combat auto-hide, the conditions in the right-click menu - whether or
-- not it is hidden right now. The rows are ordinary catalog entries, built at
-- runtime from db.customFrames, so every code path that works on catalog
-- frames works on them unchanged.
---------------------------------------------------------------------------
local CUSTOM_SECTION = {
    section = true, _custom = true,
    label = "Custom Frames", labelDE = "Eigene Frames", labelFR = "Cadres personnalisés",
    labelES = "Marcos personalizados", labelRU = "Свои фреймы", labelIT = "Riquadri personalizzati",
}

-- names that belong to a group entry (hidden through the group, not on their own)
function HA:IsGroupMember(name)
    if not self._groupMembers then
        local set = {}
        for _, entry in ipairs(self.FRAME_CATALOG) do
            if entry.group and entry.frames then
                for _, member in ipairs(entry.frames) do set[member] = true end
            end
        end
        self._groupMembers = set
    end
    return self._groupMembers[name] == true
end

function HA:RebuildCustomCatalog()
    local catalog = self.FRAME_CATALOG
    for i = #catalog, 1, -1 do
        local entry = catalog[i]
        if entry._custom then
            if entry.name and self._catalogIndex[entry.name] == entry then
                self._catalogIndex[entry.name] = nil
            end
            table.remove(catalog, i)
        end
    end

    local names = {}
    for name in pairs(self.db and self.db.customFrames or {}) do names[#names + 1] = name end
    if #names == 0 then return end
    table.sort(names, function(a, b) return strlower(a) < strlower(b) end)

    catalog[#catalog + 1] = CUSTOM_SECTION
    for _, name in ipairs(names) do
        local entry = {
            name = name, _custom = true,
            label = name, labelDE = name, labelFR = name, labelES = name, labelRU = name, labelIT = name,
        }
        catalog[#catalog + 1] = entry
        if not self._catalogIndex[name] then self._catalogIndex[name] = entry end
    end
end

-- quiet: no chat output (used when a hide adds the frame by itself)
function HA:AddCustomFrame(name, quiet)
    local L = self.L
    if type(name) ~= "string" then return false end
    name = strtrim(name)
    if name == "" or #name > 100 or name:find("[|%c]") then
        if not quiet then self:Print(L["CUSTOM_INVALID"]) end
        return false
    end
    if self:IsProtectedFrame(name) then
        if not quiet then self:FeedbackProtected(name) end
        return false
    end

    local existing = self._catalogIndex[name]
    if existing and not existing._custom then
        if not quiet then self:Print(L["CUSTOM_EXISTS"]:format(name)) end
        return false
    end
    if self:IsGroupMember(name) then
        if not quiet then self:Print(L["CUSTOM_EXISTS"]:format(name)) end
        return false
    end
    if self.db.customFrames[name] then return true end

    self.db.customFrames[name] = true
    self:RebuildCustomCatalog()
    if not quiet then
        self:Print((self:GetFrameByName(name) and L["CUSTOM_ADDED"] or L["CUSTOM_PENDING"]):format(name))
    end
    if self.RefreshFrameList then self:RefreshFrameList() end
    return true
end

-- Takes the frame out of the list: shows it again and clears every rule
-- (combat / out-of-combat / conditions / opacity) it carried.
function HA:RemoveCustomFrame(name)
    local L = self.L
    if not name or not self.db.customFrames[name] then return false end
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        return false
    end
    if self.db.hiddenFrames[name] then
        self:ShowFrame(name)
        if self.db.hiddenFrames[name] then return false end   -- refused (lock mode)
    end

    self.db.combatHideFrames[name] = nil
    if self.db.oocHideFrames then self.db.oocHideFrames[name] = nil end
    if self.db.condHides then self.db.condHides[name] = nil end
    if self.db.favorites then self.db.favorites[name] = nil end
    if self.db.mouseoverFrames then self.db.mouseoverFrames[name] = nil end
    if self.db.frameAlphas[name] then
        self.db.frameAlphas[name] = nil
        local frame = self:GetFrameByName(name)
        if frame then pcall(frame.SetAlpha, frame, 1) end
    end
    self:UpdateVisibilityDriver(name)      -- no rule left: drops the driver, shows the frame

    self.db.customFrames[name] = nil
    self:RebuildCustomCatalog()
    self:Print(L["CUSTOM_REMOVED"]:format(name))
    if self.RefreshFrameList then self:RefreshFrameList() end
    return true
end

-- Frames that are hidden or carry rules but are in no catalog entry (hidden
-- with /hide, the picker, an imported profile ...) join the custom list, so
-- they get the same controls. Idempotent; cheap.
function HA:MigrateCustomFrames()
    local db = self.db
    if not db then return end
    local changed = false
    local function adopt(name)
        if type(name) ~= "string" or self._catalogIndex[name] or db.customFrames[name] then return end
        if self:IsGroupMember(name) or self:IsProtectedFrame(name) then return end
        if #name > 100 or name:find("[|%c]") then return end
        db.customFrames[name] = true
        changed = true
    end
    for name in pairs(db.hiddenFrames or {}) do adopt(name) end
    for name in pairs(db.combatHideFrames or {}) do adopt(name) end
    for name in pairs(db.oocHideFrames or {}) do adopt(name) end
    for name in pairs(db.condHides or {}) do adopt(name) end
    for name in pairs(db.frameAlphas or {}) do adopt(name) end
    -- rebuild even when nothing was adopted: the first call after load builds the section
    if changed or not self._customBuilt then
        self._customBuilt = true
        self:RebuildCustomCatalog()
    end
end

-- Sorted by the name the player sees
function HA:GetFavorites()
    local list = {}
    if self.db and type(self.db.favorites) == "table" then
        for name in pairs(self.db.favorites) do
            local entry = self._catalogIndex[name]
            -- catalog frames that this client does not offer are skipped
            if not entry or self:IsEntryAvailable(entry) then
                local label = entry and self:GetCatalogLabel(entry) or name
                list[#list + 1] = { name = name, sort = strlower(label) }
            end
        end
    end
    table.sort(list, function(a, b) return a.sort < b.sort end)
    for i, item in ipairs(list) do list[i] = item.name end
    return list
end

---------------------------------------------------------------------------
-- Preset profiles
---------------------------------------------------------------------------
HA.PRESET_PROFILES = {
    {
        id = "minimalist",
        label = "Minimalist UI",
        labelDE = "Minimalistische UI",
        labelFR = "Interface minimaliste",
        labelES = "Interfaz minimalista",
        labelRU = "Минимальный интерфейс",
        labelIT = "Interfaccia minimalista",
        frames = {
            "MinimapCluster", "BuffFrame", "DebuffFrame",
            "ChatFrame1", "GeneralDockManager", "ChatFrameMenuButton",
            "DurabilityFrame", "QueueStatusButton",
            "MicroMenuContainer", "BagBar",
            "ObjectiveTrackerFrame",
        },
    },
    {
        id = "pvp_clean",
        label = "PvP Clean",
        labelDE = "PvP Aufgeräumt",
        labelFR = "JcJ épuré",
        labelES = "JcJ limpio",
        labelRU = "PvP чисто",
        labelIT = "PvP pulito",
        frames = {
            "BuffFrame", "DebuffFrame", "ObjectiveTrackerFrame",
            "ChatFrame1", "GeneralDockManager",
            "BossBanner", "AlertFrame", "ZoneTextFrame", "SubZoneTextFrame",
            "DurabilityFrame", "UIErrorsFrame",
        },
    },
    {
        id = "healer",
        label = "Healer Setup",
        labelDE = "Heiler Setup",
        labelFR = "Configuration guérisseur",
        labelES = "Configuración sanador",
        labelRU = "Настройка хилера",
        labelIT = "Configurazione guaritore",
        frames = {
            "ObjectiveTrackerFrame", "BossBanner",
            "ZoneTextFrame", "SubZoneTextFrame",
            "ChatFrame1", "GeneralDockManager",
            "DurabilityFrame", "UIErrorsFrame", "RaidWarningFrame",
        },
    },
    {
        id = "screenshot",
        label = "Screenshot Mode",
        labelDE = "Screenshot-Modus",
        labelFR = "Mode capture d'écran",
        labelES = "Modo captura de pantalla",
        labelRU = "Режим скриншота",
        labelIT = "Modalità screenshot",
        frames = {
            "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame",
            "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
            "MultiBarRight", "MultiBarLeft",
            "MinimapCluster", "BuffFrame", "DebuffFrame",
            "ChatFrame1", "GeneralDockManager", "ChatFrameMenuButton",
            "ObjectiveTrackerFrame", "MicroMenuContainer", "BagBar",
            "StanceBar", "DurabilityFrame",
        },
    },
    {
        id = "immersive",
        label = "Immersive Mode",
        labelDE = "Immersionsmodus",
        labelFR = "Mode immersif",
        labelES = "Modo inmersivo",
        labelRU = "Режим погружения",
        labelIT = "Modalità immersiva",
        -- Hides bars, micro menu, bags and minimap clutter but KEEPS unit
        -- frames and chat - for atmospheric play and world screenshots while
        -- still being able to see your health and read chat.
        frames = {
            "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
            "MultiBarRight", "MultiBarLeft", "StanceBar", "PetActionBar",
            "MicroMenuContainer", "MicroButtonAndBagsBar", "BagBar",
            "MinimapCluster", "ObjectiveTrackerFrame",
            "DurabilityFrame", "VehicleSeatIndicator", "QueueStatusButton",
        },
    },
    {
        id = "streamer",
        label = "Streamer / Privacy",
        labelDE = "Streamer / Privatsphäre",
        labelFR = "Streamer / confidentialité",
        labelES = "Streamer / privacidad",
        labelRU = "Стример / приватность",
        labelIT = "Streamer / privacy",
        -- Hides what shows other people's names, whispers and your location on
        -- a stream or a shared screen: chat windows, Battle.net and friend
        -- popups, the mail notice and the minimap (it names the zone).
        frames = {
            "ChatFrame1", "ChatFrame2", "ChatFrame3", "ChatFrame4", "ChatFrame5", "ChatFrame6", "ChatFrame7",
            "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton", "FriendsMicroButton",
            "BNToastFrame", "QuickJoinToastButton", "MiniMapMailFrame", "MinimapCluster",
            "TalkingHeadFrame",
        },
    },
    {
        id = "raid_focus",
        label = "Raid Focus",
        labelDE = "Raid-Fokus",
        labelFR = "Focus raid",
        labelES = "Enfoque de banda",
        labelRU = "Фокус на рейде",
        labelIT = "Focus raid",
        -- Keeps unit frames, bars and chat; hides what only distracts in a raid.
        frames = {
            "ObjectiveTrackerFrame", "TalkingHeadFrame", "AlertFrame",
            "ZoneTextFrame", "SubZoneTextFrame", "LevelUpDisplay", "BossBanner",
            "DurabilityFrame", "VehicleSeatIndicator", "QueueStatusButton",
            "MicroMenuContainer", "BagBar",
        },
    },
}

function HA:GetPresetLabel(preset)
    if preset.custom then return preset.label end
    local lang = self._currentLanguage or "enUS"
    if lang == "deDE" and preset.labelDE then return preset.labelDE end
    if lang == "frFR" and preset.labelFR then return preset.labelFR end
    if lang == "esES" and preset.labelES then return preset.labelES end
    if lang == "ruRU" and preset.labelRU then return preset.labelRU end
    if lang == "itIT" and preset.labelIT then return preset.labelIT end
    return preset.label
end

---------------------------------------------------------------------------
-- Get all presets (built-in + custom)
---------------------------------------------------------------------------
function HA:GetAllPresets()
    local all = {}
    for _, preset in ipairs(self.PRESET_PROFILES) do
        table.insert(all, preset)
    end
    if self.db and self.db.customPresets then
        for id, data in pairs(self.db.customPresets) do
            table.insert(all, {
                id     = id,
                label  = data.label or id,
                frames = data.frames or {},
                custom = true,
            })
        end
    end
    return all
end

---------------------------------------------------------------------------
-- Save current hidden frames as a custom preset
---------------------------------------------------------------------------
function HA:SaveCustomPreset(name)
    local L = self.L
    if not name or name == "" then
        self:Print(L["PROFILE_NAME_REQUIRED"] or "Please enter a name.")
        return false
    end
    if not self.db then return false end

    -- Collect currently hidden frame names
    local frames = {}
    if self.db.hiddenFrames then
        for frameName, _ in pairs(self.db.hiddenFrames) do
            table.insert(frames, frameName)
        end
    end
    if #frames == 0 then
        self:Print(L["PRESET_SAVE_EMPTY"] or "No hidden frames to save as preset.")
        return false
    end

    -- Generate a safe ID from the name
    local id = "custom_" .. name:gsub("[^%w]", "_"):lower()

    self.db.customPresets[id] = {
        label  = name,
        frames = frames,
    }
    self:ChatMsg((L["PRESET_SAVED"] or "Preset |cff00cc66%s|r saved with %d frames."):format(name, #frames))
    return true
end

---------------------------------------------------------------------------
-- Delete a custom preset
---------------------------------------------------------------------------
function HA:DeleteCustomPreset(presetId)
    if not self.db or not self.db.customPresets then return false end
    if not self.db.customPresets[presetId] then return false end

    local name = self.db.customPresets[presetId].label or presetId
    self.db.customPresets[presetId] = nil
    self:ChatMsg((self.L["PRESET_DELETED"] or "Preset |cffff4444%s|r deleted."):format(name))
    return true
end

---------------------------------------------------------------------------
-- Get the effective frames list for a preset (custom override or default)
---------------------------------------------------------------------------
function HA:GetPresetFrames(presetId)
    -- Custom override takes priority
    if self.db and self.db.customPresets and self.db.customPresets[presetId] then
        return self.db.customPresets[presetId].frames or {}
    end
    -- Fall back to built-in
    for _, preset in ipairs(self.PRESET_PROFILES) do
        if preset.id == presetId then
            return preset.frames
        end
    end
    return {}
end

---------------------------------------------------------------------------
-- Update frames list for a preset (creates custom override for built-ins)
---------------------------------------------------------------------------
function HA:UpdatePresetFrames(presetId, frames)
    if not self.db then return false end

    -- For built-in presets: create/update a custom override
    if not self.db.customPresets[presetId] then
        -- Find the built-in preset to get label
        local label = presetId
        for _, preset in ipairs(self.PRESET_PROFILES) do
            if preset.id == presetId then
                label = self:GetPresetLabel(preset)
                break
            end
        end
        self.db.customPresets[presetId] = { label = label, frames = {} }
    end
    self.db.customPresets[presetId].frames = frames
    return true
end

---------------------------------------------------------------------------
-- Reset a built-in preset to its default frames
---------------------------------------------------------------------------
function HA:ResetPresetToDefault(presetId)
    if not self.db or not self.db.customPresets then return false end
    -- Only makes sense for built-in presets that have a custom override
    for _, preset in ipairs(self.PRESET_PROFILES) do
        if preset.id == presetId then
            self.db.customPresets[presetId] = nil
            self:ChatMsg((self.L["PRESET_RESET"] or "Preset |cff00cc66%s|r reset to default."):format(self:GetPresetLabel(preset)))
            return true
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Check if a built-in preset has a custom override
---------------------------------------------------------------------------
function HA:IsPresetCustomized(presetId)
    return self.db and self.db.customPresets and self.db.customPresets[presetId] ~= nil
end

---------------------------------------------------------------------------
-- Apply a preset (built-in or custom)
---------------------------------------------------------------------------
function HA:ApplyPreset(presetId, confirmed)
    -- Search built-in presets
    local preset
    for _, p in ipairs(self.PRESET_PROFILES) do
        if p.id == presetId then
            preset = p
            break
        end
    end
    -- Search custom presets
    if not preset and self.db and self.db.customPresets and self.db.customPresets[presetId] then
        local data = self.db.customPresets[presetId]
        preset = { id = presetId, label = data.label or presetId, frames = data.frames or {}, custom = true }
    end

    if not preset then return false end

    -- A preset first shows every hidden frame again, which lock mode forbids
    if self:GetSetting("locked") then
        self:Print(self.L["FRAMES_LOCKED"])
        return false
    end

    -- Confirm before applying (slash command only, UI passes confirmed=true)
    if not confirmed then
        if self._pendingPreset == presetId then
            self._pendingPreset = nil
        else
            self._pendingPreset = presetId
            self:Print((self.L["PRESET_CONFIRM"] or "|cffffcc00Warning|r: This will show all currently hidden frames first. Repeat |cff00cc66/hide preset %s|r to confirm."):format(presetId))
            C_Timer.After(10, function()
                if HA._pendingPreset == presetId then
                    HA._pendingPreset = nil
                end
            end)
            return true
        end
    end

    -- Show all current hidden frames first
    self:ShowAllFrames()
    -- Apply preset frames (use GetPresetFrames for custom overrides)
    -- Frames this client does not have are skipped quietly (a preset is written
    -- for every client, so a few names never exist on any single one) instead
    -- of printing a "not found" line for each
    local frames = self:GetPresetFrames(presetId)
    local skipped = 0
    for _, frameName in ipairs(frames) do
        if self:GetFrameByName(frameName) then
            self:HideFrame(frameName)
        else
            skipped = skipped + 1
        end
    end
    self:ChatMsg((self.L["PRESET_APPLIED"] or "Preset |cff00cc66%s|r applied."):format(self:GetPresetLabel(preset)))
    if skipped > 0 then
        self:ChatMsg((self.L["PRESET_SKIPPED"] or "%d frame(s) of the preset do not exist in this client and were skipped."):format(skipped))
    end
    return true
end

---------------------------------------------------------------------------
-- Wildcard hide: /hide hide Player* (improvement #23)
---------------------------------------------------------------------------
function HA:HideByPattern(pattern)
    if not pattern or pattern == "" then return 0 end

    local count = 0
    -- Glob (* and ?) to Lua pattern. Every Lua magic character has to be
    -- escaped first: the old version only escaped '%', so "[abc" or "Foo("
    -- from the chat box threw "malformed pattern". Matching is case-insensitive.
    local escaped = pattern:lower():gsub("[%^%$%(%)%%%.%[%]%+%-]", "%%%0")
    local luaPattern = "^" .. (escaped:gsub("%*", ".*"):gsub("%?", ".")) .. "$"

    for _, entry in ipairs(self.FRAME_CATALOG) do
        local itemName = entry.name or entry.cvar or entry.texture
        if itemName and itemName:lower():match(luaPattern) then
            if entry.name and not self.db.hiddenFrames[itemName] then
                self:HideFrame(itemName)
                count = count + 1
            elseif entry.cvar and not self.db.hiddenCVars[itemName] then
                self:HideCVar(itemName)
                count = count + 1
            elseif entry.texture and not self.db.hiddenTextures[itemName] then
                self:HideTexture(itemName)
                count = count + 1
            end
        end
    end

    if count > 0 then
        self:Print((self.L["WILDCARD_HIDDEN"] or "Hidden |cff00cc66%d|r frames matching pattern |cffffffff%s|r."):format(count, pattern))
    else
        self:Print((self.L["WILDCARD_NO_MATCH"] or "No frames found matching pattern |cffffffff%s|r."):format(pattern))
    end
    return count
end

---------------------------------------------------------------------------
-- Raid Frame Tooltip hiding (suppress tooltip on compact raid/party frames)
---------------------------------------------------------------------------
HA._raidTooltipHooked = false

function HA:SetupRaidTooltipHide()
    if self._raidTooltipHooked then return end
    self._raidTooltipHooked = true

    -- Hook GameTooltip:Show to suppress it when the owner is a raid/party frame
    hooksecurefunc(GameTooltip, "Show", function(tip)
        if not HA:GetSetting("hideRaidTooltip") then return end
        local owner = tip:GetOwner()
        if not owner then return end
        -- Walk up the parent chain to see if this is a compact unit frame (raid/party)
        local frame = owner
        for i = 1, 10 do
            if not frame or IsForbiddenObject(frame) then break end
            local name = frame:GetName() or ""
            if name:match("^CompactRaidFrame")
            or name:match("^CompactPartyFrame")
            or name:match("^CompactRaidGroup")
            or name:match("^CompactPartyMember")
            or (frame.unit and (name:match("^Compact") or name:match("^Raid")))
            then
                tip:Hide()
                return
            end
            frame = frame:GetParent()
        end
    end)
end

---------------------------------------------------------------------------
-- Login / Welcome message suppression
---------------------------------------------------------------------------
HA._loginMsgHooked = false

function HA:SetupLoginMessageHide()
    if self._loginMsgHooked then return end
    self._loginMsgHooked = true

    -- newer clients keep the function in ChatFrameUtil, the global is an alias
    local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if type(AddFilter) ~= "function" then return end

    -- "%s has gone offline." -> "^.+ has gone offline%.$". The raw format string
    -- is no usable Lua pattern (there %s means a blank), so the friend messages
    -- were never matched.
    local function ToPattern(fmt)
        if type(fmt) ~= "string" or fmt == "" then return nil end
        local p = fmt:gsub("%%%d*%$?s", "\001"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\001", ".+")
        return "^" .. p .. "$"
    end
    local online, offline = ToPattern(ERR_FRIEND_ONLINE_SS), ToPattern(ERR_FRIEND_OFFLINE_S)

    -- Filter known login messages from chat
    AddFilter("CHAT_MSG_SYSTEM", function(self, event, msg, ...)
        if not HA:GetSetting("hideLoginMsg") then return false end
        -- Retail 12.x can hand out "secret" strings that must not be inspected
        if issecretvalue and issecretvalue(msg) then return false end
        -- Match common login/welcome patterns (multi-language safe)
        if msg and (
            msg:match("^Welcome back")
            or msg:match("^Willkommen zurück")
            or msg:match("^Bienvenue")
            or msg:match("^Bienvenido")
            or msg:match("^Message of the Day")
            or msg:match("^Nachricht des Tages")
            or msg:match("^Guild Message of the Day")
            or msg:match("^Gildennachricht des Tages")
            or msg:match("^You are now")
            or msg:match("^Ihr seid jetzt")
            or msg:match("^Vous êtes maintenant")
            or (online and msg:match(online))
            or (offline and msg:match(offline))
        ) then
            return true -- suppress
        end
        return false
    end)
end

---------------------------------------------------------------------------
-- Help Tip suppression (Retail, BfA 8.0+)
-- Hides the tutorial "HelpTip" pop-ups - e.g. the unspent talent-point
-- alert that appears above the micro menu. HelpTip is a Blizzard system
-- frame introduced in 8.0; on Classic/TBC/MoP it does not exist and this
-- becomes a harmless no-op.
---------------------------------------------------------------------------
HA._helpTipHooked = false

function HA:HideAllHelpTips()
    if type(HelpTip) ~= "table" then return end
    -- Enumerate the HelpTip frame pool and hide every active tip
    if HelpTip.framePool and HelpTip.framePool.EnumerateActive then
        for tip in HelpTip.framePool:EnumerateActive() do
            pcall(function() tip:Hide() end)
        end
    end
end

function HA:SetupHelpTipHide()
    if self._helpTipHooked then return end
    if type(HelpTip) ~= "table" or type(HelpTip.Show) ~= "function" then return end
    self._helpTipHooked = true

    -- HelpTip:Show is secure-hookable; after any tip is shown we hide it again
    -- on the next frame (so we don't interfere with the in-progress Show call).
    hooksecurefunc(HelpTip, "Show", function()
        if not HA:GetSetting("hideHelpTips") then return end
        C_Timer.After(0, function()
            if HA:GetSetting("hideHelpTips") then
                HA:HideAllHelpTips()
            end
        end)
    end)
end

---------------------------------------------------------------------------
-- Nameplate aura suppression
--
-- Nameplate frames are created and recycled on the fly by the game, so there
-- is no stable frame name a user could enter as a custom frame - the aura
-- container of every nameplate has to be caught as the nameplate appears.
-- These frames are plain UI frames (not secure/protected), so hiding them
-- while in combat is safe, which matters because that is exactly when
-- nameplates keep spawning.
---------------------------------------------------------------------------
HA._nameplateAuraHooked = false

-- Child of NamePlate.UnitFrame holding the auras; the name has varied
-- between editions, so probe the known candidates.
local NAMEPLATE_AURA_KEYS = { "BuffFrame", "buffFrame", "AuraFrame", "auraFrame" }

local function GetNameplateAuraFrame(namePlate)
    if HA.IsForbiddenObject and HA.IsForbiddenObject(namePlate) then return nil end
    local uf = namePlate and namePlate.UnitFrame
    if type(uf) ~= "table" then return nil end
    if HA.IsForbiddenObject and HA.IsForbiddenObject(uf) then return nil end
    for _, key in ipairs(NAMEPLATE_AURA_KEYS) do
        local f = uf[key]
        if type(f) == "table" and f.Hide and f.Show then
            -- 12.1.0: aura containers/buttons carry forbidden aspects while
            -- auras are secret; touching them from addon code errors.
            if not (HA.IsForbiddenObject and HA.IsForbiddenObject(f)) then
                return f
            end
            return nil
        end
    end
    return nil
end

-- remembered here, not as a key on Blizzard's frame
local hookedAuras = setmetatable({}, { __mode = "k" })

function HA:ApplyNameplateAuraHide(namePlate)
    local aura = GetNameplateAuraFrame(namePlate)
    if not aura then return end

    if self:GetSetting("hideNameplateAuras") then
        -- Hook once so Blizzard's aura refresh cannot bring it back
        if not hookedAuras[aura] then
            hookedAuras[aura] = true
            pcall(function()
                hooksecurefunc(aura, "Show", function(f)
                    if HA:GetSetting("hideNameplateAuras") then
                        pcall(function() f:Hide() end)
                    end
                end)
            end)
        end
        pcall(function() aura:Hide() end)
    else
        pcall(function() aura:Show() end)
    end
end

-- Apply the current setting to every nameplate on screen right now
function HA:RefreshNameplateAuras()
    if not C_NamePlate or not C_NamePlate.GetNamePlates then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    for _, np in ipairs(plates) do
        self:ApplyNameplateAuraHide(np)
    end
end

function HA:SetupNameplateAuraHide()
    if self._nameplateAuraHooked then return end
    if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then return end
    self._nameplateAuraHooked = true

    local watcher = CreateFrame("Frame", "HideAnythingNameplateWatcher")
    watcher:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    watcher:SetScript("OnEvent", function(_, _, unit)
        if not HA:GetSetting("hideNameplateAuras") then return end
        if not unit then return end
        local ok, np = pcall(C_NamePlate.GetNamePlateForUnit, unit)
        if ok and np then
            HA:ApplyNameplateAuraHide(np)
        end
    end)
    self._nameplateWatcher = watcher
end

---------------------------------------------------------------------------
-- Auto-save timer (improvement #24)
-- Saves current state to an "AutoSave" profile every 5 minutes
---------------------------------------------------------------------------
function HA:StartAutoSave()
    if self._autoSaveTimer then return end
    self._autoSaveTimer = C_Timer.NewTicker(300, function()
        if not HA.db then return end
        local count = HA:GetHiddenCount()
        if count > 0 then
            HA.db.profiles["_AutoSave"] = HA:SnapshotProfile()
            HA:DebugLog("Auto-saved current state (" .. count .. " frames)")
        end
    end)
end
