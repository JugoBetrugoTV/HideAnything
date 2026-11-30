--[[
    HideAnything - Doctor.lua
    /hide doctor        print a diagnostic report to chat
    /hide doctor copy   show the same report in a window, ready to copy into a bug report

    The report is plain English on purpose: it is meant to be pasted into a
    GitHub issue or a Wago comment, whatever language the game runs in. It says
    what this addon thinks it is running on, what it has hidden and how, what
    state each hidden frame is really in, and which other addons are loaded that
    are known to manage the same frames - the things that were missing from
    almost every bug report so far.
]]

local AddonName, HA = ...

local MAX_FRAME_LINES = 40

-- Addons that move, skin or hide the same Blizzard frames. Not a verdict, just
-- the first suspects when a frame flickers or comes back.
local FRAME_MANAGERS = {
    "Bartender4", "Dominos", "ElvUI", "Tukui", "ConsolePort", "MoveAnything",
    "SexyMap", "Leatrix_Plus", "KkthnxUI", "SpartanUI", "RealUI", "AzeriteUI", "NDui",
    "BlizzMove", "Clique",
}

-- resolved when needed: the namespace function exists on newer clients only
local function IsLoadedFunction() return (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded end

local function yesno(v) return v and "yes" or "no" end
local function onoff(v) return v and "ON" or "off" end

local function Count(t)
    local n = 0
    if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
    return n
end

-- State of one hidden frame, as a short text. Everything is pcall'd: a frame
-- that errors on a plain query is itself worth reporting.
local function DescribeFrame(self, frameName)
    local mode = self.hookedFrames and self.hookedFrames[frameName]
    local how = (mode == "alpha") and "alpha only"
             or (mode == "light") and "OnShow hook"
             or (mode == "full")  and "Show/SetShown/SetAlpha hooks"
             or "no hook yet"

    local frame = self:GetFrameByName(frameName)
    if not frame then return how .. "; NOT FOUND in this client", false end

    local parts = { how }
    local okShown, shown = pcall(frame.IsShown, frame)
    parts[#parts + 1] = (okShown and shown) and "shown" or "hidden"
    local okAlpha, alpha = pcall(frame.GetAlpha, frame)
    if okAlpha and alpha then parts[#parts + 1] = ("alpha %.2f"):format(alpha) end
    local okProt, protected = pcall(frame.IsProtected, frame)
    if okProt and protected then parts[#parts + 1] = "protected" end
    if self._alphaMouse and self._alphaMouse[frameName] then parts[#parts + 1] = "mouse off" end
    if self._mouseoverHovered and self._mouseoverHovered[frameName] then parts[#parts + 1] = "revealed (mouseover)" end
    if self._editModeRevealed and self._editModeRevealed[frameName] then parts[#parts + 1] = "revealed (Edit Mode)" end
    if self._wasShown and self._wasShown[frameName] == false then parts[#parts + 1] = "was closed when hidden" end
    if self.db.mouseoverFrames and self.db.mouseoverFrames[frameName] then parts[#parts + 1] = "reveals on mouseover (this frame)" end

    -- visible although it should be hidden: somebody keeps showing it
    local suspicious = (okShown and shown) and (okAlpha and alpha and alpha > 0)
        and not (self._mouseoverHovered and self._mouseoverHovered[frameName])
        and not (self._editModeRevealed and self._editModeRevealed[frameName])
        and not self:IsMouseoverFrame(frameName)
    return table.concat(parts, "; "), suspicious and true or false
end

function HA:BuildDoctorReport()
    local db = self.db
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    local hints = {}

    local version, build, _, toc = GetBuildInfo()
    local edName = self.EDITION_NAMES[self.edition] or tostring(self.edition)

    add("== Hide Anything doctor ==")
    add(("Addon %s | client %s %s (build %s, toc %s, project %s) | locale %s"):format(
        tostring(self.version), edName, tostring(version or "?"), tostring(build or "?"),
        tostring(toc or "?"), tostring(WOW_PROJECT_ID or "?"), tostring(GetLocale())))

    if not db then
        add("Saved data: NOT LOADED (the addon did not finish initialising)")
        return lines
    end

    add(("Saved data: schema %s | logins %s | profiles %d | backups %d | favorites %d | custom frames %d"):format(
        tostring(db.dbVersion), tostring(db.sessions), Count(db.profiles), Count(db.backups),
        Count(db.favorites), Count(db.customFrames)))
    add(("Hidden: %d frames, %d CVars, %d textures | rules: combat %d, out-of-combat %d, conditions %d, opacity %d"):format(
        Count(db.hiddenFrames), Count(db.hiddenCVars), Count(db.hiddenTextures),
        Count(db.combatHideFrames), Count(db.oocHideFrames), Count(db.condHides), Count(db.frameAlphas)))
    add(("Profile: %s | auto-profile situation: %s | lock mode: %s"):format(
        tostring(db.activeProfile or "none"), self.GetAutoProfileContext and self:GetAutoProfileContext() or "?",
        yesno(self:GetSetting("locked"))))
    local specID, specName
    if self.GetCurrentSpec then specID, specName = self:GetCurrentSpec() end
    if specID then
        add(("Spec: %s (%d) | spec profile: %s"):format(tostring(specName), specID,
            tostring(self:GetSpecAutoProfile(specID) or "none")))
    end
    add(("Options: fade %s | mouseover reveal %s | Edit Mode reveal %s | frame highlight %s"):format(
        onoff(self:GetSetting("fadeEnabled")),
        onoff(self:GetSetting("mouseoverReveal")) .. ((Count(db.mouseoverFrames) > 0) and (" (+" .. Count(db.mouseoverFrames) .. " single frames)") or ""),
        onoff(self:GetSetting("editModeReveal")), onoff(self:GetSetting("highlightEnabled"))))
    if self.FocusActive and self:FocusActive() then
        add("Focus mode: ON (everything except favorites is hidden; /hide focus restores the previous state)")
    end
    add(("State: in combat %s | peeking %s | pending CVar writes %d | login reapply pending %s | auto-profile pending %s"):format(
        yesno(self.inCombat or InCombatLockdown()), yesno(self._peeking), Count(self._pendingCVars),
        yesno(self._loginReapplyPending), yesno(self._autoProfilePending)))

    -- hidden frames, one line each
    local names = {}
    for frameName in pairs(db.hiddenFrames or {}) do names[#names + 1] = frameName end
    table.sort(names)
    local missing, visible = 0, {}
    if #names > 0 then
        add("Hidden frames:")
        for i, frameName in ipairs(names) do
            local text, suspicious = DescribeFrame(self, frameName)
            if text:find("NOT FOUND", 1, true) then missing = missing + 1 end
            if suspicious then visible[#visible + 1] = frameName end
            if i <= MAX_FRAME_LINES then
                add(("  %s - %s"):format(frameName, text))
            end
        end
        if #names > MAX_FRAME_LINES then
            add(("  ... and %d more"):format(#names - MAX_FRAME_LINES))
        end
    end

    -- visibility drivers
    local drivers = {}
    for frameName in pairs(self._condStateDrivers or {}) do drivers[#drivers + 1] = frameName end
    if #drivers > 0 then
        table.sort(drivers)
        add(("Visibility drivers on: %s"):format(table.concat(drivers, ", ")))
    end

    -- other addons that manage the same frames
    local found = {}
    local IsLoaded = IsLoadedFunction()
    if IsLoaded then
        for _, addon in ipairs(FRAME_MANAGERS) do
            local ok, loaded = pcall(IsLoaded, addon)
            if ok and loaded then found[#found + 1] = addon end
        end
    end
    add("Other addons that manage frames: " .. (#found > 0 and table.concat(found, ", ") or "none found"))

    -- taint logging
    local okTaint, taint = pcall(GetCVar, "taintLog")
    add("Taint log: " .. ((okTaint and taint and taint ~= "0") and ("on (level " .. tostring(taint) .. ")")
        or "off (/console taintLog 2, reproduce, then Logs\\taint.log)"))

    -- hints: what the numbers above most likely mean
    if missing > 0 then
        hints[#hints + 1] = ("%d hidden frame(s) do not exist in this client - harmless, but the entry does nothing here."):format(missing)
    end
    if #visible > 0 then
        hints[#hints + 1] = ("Hidden in the list but visible right now: %s. Something keeps showing %s (another addon, or Blizzard's own code)."):format(
            table.concat(visible, ", "), #visible == 1 and "it" or "them")
    end
    if #found > 0 and Count(db.hiddenFrames) > 0 then
        hints[#hints + 1] = "Another addon that manages frames is loaded. If a hidden frame flickers or comes back, try hiding it there instead, or disable that addon's handling of the frame."
    end
    if self:GetSetting("mouseoverReveal") and Count(db.hiddenFrames) > 0 then
        hints[#hints + 1] = "Mouseover reveal is ON: hidden frames are faded out, not hidden, and appear when the mouse is over them."
    elseif Count(db.mouseoverFrames) > 0 then
        hints[#hints + 1] = ("%d frame(s) are set to reveal on mouseover: while hidden they are faded out, not hidden, and appear when the mouse is over them."):format(Count(db.mouseoverFrames))
    end
    if self._peeking then
        hints[#hints + 1] = "A peek is running - everything is shown until it ends (/hide peek ends it)."
    end
    if #hints > 0 then
        add("Notes:")
        for _, hint in ipairs(hints) do add("  - " .. hint) end
    else
        add("Notes: nothing unusual found.")
    end
    return lines
end

function HA:PrintDoctorReport()
    for _, line in ipairs(self:BuildDoctorReport()) do
        self:Print(line)
    end
end

function HA:ShowDoctorReport()
    local text = table.concat(self:BuildDoctorReport(), "\n")
    if self.ShowExportDialog then
        self:ShowExportDialog(text, "Hide Anything doctor")
    else
        self:PrintDoctorReport()
    end
end

-- /hide bug: where to report, then the doctor report to paste there. The
-- links stay in the copy window too, since the game cannot open a browser.
function HA:BuildBugReportText()
    local L = self.L
    local links = self.LINKS or {}
    local lines = {
        L["BUG_INTRO"],
        "  GitHub: " .. tostring(links.issues),
        "  Wago:   " .. tostring(links.wago),
        "",
        L["BUG_PASTE"],
        "",
    }
    for _, line in ipairs(self:BuildDoctorReport()) do lines[#lines + 1] = line end
    return table.concat(lines, "\n")
end

function HA:ShowBugReport()
    local L = self.L
    if self.ShowExportDialog then
        self:ShowExportDialog(self:BuildBugReportText(), L["BUG_TITLE"])
    else
        self:Print(L["BUG_INTRO"] .. " " .. tostring(self.LINKS and self.LINKS.issues))
        self:PrintDoctorReport()
    end
end
