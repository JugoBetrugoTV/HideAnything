--[[
    HideAnything - Backups.lua
    Safety net and "peek":

    * Backups: before anything that throws the current hide set away (Show all,
      reset, loading a profile or preset, an automatic profile switch) the set
      is stored in db.backups (newest first, the last 5 distinct states).
      /hide backups lists them, /hide rollback [n] brings one back. A rollback
      is itself backed up, so it can be undone the same way.

    * Peek: /hide peek [seconds] shows everything for a few seconds and then
      hides it again. The real set is written to db.peekBackup first, so a
      /reload, crash or logout during a peek cannot lose it - it is put back
      at the next login.
]]

local AddonName, HA = ...

local MAX_BACKUPS = 5
HA.MAX_BACKUPS = MAX_BACKUPS               -- the settings page lists this many slots
local TEMP_NAME   = "~restore"          -- never shown: removed right after use
local PEEK_MIN, PEEK_MAX, PEEK_DEFAULT = 2, 60, 8

local STATE_KEYS = {
    "hiddenFrames", "hiddenCVars", "hiddenTextures", "frameAlphas",
    "combatHideFrames", "oocHideFrames", "condHides", "mouseoverFrames",
}

local function DeepEqual(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not DeepEqual(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

local function SameState(a, b)
    for _, key in ipairs(STATE_KEYS) do
        if not DeepEqual(a[key] or {}, b[key] or {}) then return false end
    end
    return true
end

local function HasContent(snap)
    for _, key in ipairs(STATE_KEYS) do
        if snap[key] and next(snap[key]) then return true end
    end
    return false
end

local function EmptyState()
    local s = {}
    for _, key in ipairs(STATE_KEYS) do s[key] = {} end
    return s
end

---------------------------------------------------------------------------
-- Saved data sanity (called from InitDB)
---------------------------------------------------------------------------
function HA:SanitizeBackups(db)
    if type(db.backups) ~= "table" then db.backups = {} end
    for i = #db.backups, 1, -1 do
        local b = db.backups[i]
        if type(b) ~= "table" or type(b.data) ~= "table" then
            table.remove(db.backups, i)
        end
    end
    while #db.backups > MAX_BACKUPS do table.remove(db.backups) end
    if db.peekBackup ~= nil and type(db.peekBackup) ~= "table" then db.peekBackup = nil end
end

---------------------------------------------------------------------------
-- Backups
---------------------------------------------------------------------------

-- label: manual / showall / profile / auto / restore. detail: free text (profile name).
-- Returns false only when there is nothing worth keeping.
function HA:CreateBackup(label, detail)
    local db = self.db
    if not db or self._peeking then return false end

    local snap = self:SnapshotProfile()
    snap.settings = nil                 -- a rollback must not touch options
    if not HasContent(snap) then return false end

    db.backups = db.backups or {}
    local newest = db.backups[1]
    if newest and SameState(newest.data, snap) then
        return true                     -- identical to the last one, keep that
    end

    table.insert(db.backups, 1, { time = time(), label = label, detail = detail, data = snap })
    while #db.backups > MAX_BACKUPS do table.remove(db.backups) end
    return true
end

-- Put a snapshot in place using the profile loader (which tears down and
-- rebuilds drivers, alphas, CVars and textures), without any chat noise,
-- undo entry or lasting profile.
local function ApplySnapshot(self, data)
    self.db.profiles[TEMP_NAME] = data
    local ok, err = pcall(self.LoadProfile, self, TEMP_NAME, nil, true)
    self.db.profiles[TEMP_NAME] = nil
    self.db.activeProfile = nil
    if not ok then self:DebugLog("ApplySnapshot failed: " .. tostring(err)) end
    if self.RefreshProfileList then self:RefreshProfileList() end
    if self.RefreshFrameList then self:RefreshFrameList() end
    return ok
end

-- for undo / redo of a profile load
function HA:ApplySnapshot(data)
    return ApplySnapshot(self, self:DeepCopy(data))
end

local function BackupLabel(self, b)
    local text = self.L["BACKUP_LBL_" .. strupper(tostring(b.label))] or tostring(b.label)
    if b.detail and b.detail ~= "" then text = text .. ": " .. b.detail end
    return text
end

function HA:RestoreBackup(index)
    local L = self.L
    local b = self.db.backups and self.db.backups[index]
    if not b then
        self:Print(L["BACKUP_BAD_INDEX"]:format(index))
        return false
    end
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        return false
    end
    if self._peeking then
        self:Print(L["PEEK_BUSY"])
        return false
    end
    if self:GetSetting("locked") then
        self:Print(L["FRAMES_LOCKED"])
        return false
    end

    local data = self:DeepCopy(b.data)
    local text = BackupLabel(self, b)
    self:CreateBackup("restore")        -- the state we are leaving stays recoverable
    if ApplySnapshot(self, data) then
        self:Print(L["BACKUP_RESTORED"]:format(text, self:GetHiddenCount()))
        return true
    end
    return false
end

-- One plain-text line for the settings page: "#1 Before Show all - 12.11. 10:21 (14)"
function HA:DescribeBackup(index)
    local b = self.db.backups and self.db.backups[index]
    if not b then return nil end
    local count = 0
    for _ in pairs(b.data.hiddenFrames or {}) do count = count + 1 end
    for _ in pairs(b.data.hiddenTextures or {}) do count = count + 1 end
    return ("#%d %s - %s (%d)"):format(index, BackupLabel(self, b), date("%d.%m. %H:%M", b.time or 0), count)
end

function HA:ListBackups()
    local L = self.L
    local list = self.db.backups
    if not list or #list == 0 then
        self:Print(L["BACKUP_NONE"])
        return
    end
    self:Print("|cff00cc66" .. L["BACKUP_LIST_HEADER"] .. "|r")
    for i, b in ipairs(list) do
        local count = 0
        for _ in pairs(b.data.hiddenFrames or {}) do count = count + 1 end
        for _ in pairs(b.data.hiddenTextures or {}) do count = count + 1 end
        self:Print(("  |cffff8800%d.|r %s |cff888888- %s (%d)|r"):format(
            i, BackupLabel(self, b), date("%d.%m. %H:%M", b.time or 0), count))
    end
    self:Print("|cff888888" .. L["HELP_ROLLBACK"] .. "|r")
end

---------------------------------------------------------------------------
-- Peek
---------------------------------------------------------------------------
function HA:Peek(seconds)
    local L = self.L
    if self._peeking then
        self:EndPeek()
        return
    end
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        return
    end
    if self:GetSetting("locked") then
        self:Print(L["FRAMES_LOCKED"])
        return
    end

    local snap = self:SnapshotProfile()
    snap.settings = nil
    if not HasContent(snap) then
        self:FeedbackNoFramesHidden()
        return
    end

    seconds = math.max(PEEK_MIN, math.min(PEEK_MAX, math.floor(tonumber(seconds) or PEEK_DEFAULT)))

    self.db.peekBackup = snap           -- survives /reload, crash and logout
    self._peeking = true
    self._peekToken = (self._peekToken or 0) + 1
    local token = self._peekToken

    ApplySnapshot(self, EmptyState())
    self:Print(L["PEEK_START"]:format(seconds))

    C_Timer.After(seconds, function()
        if HA._peeking and HA._peekToken == token then HA:EndPeek() end
    end)
end

-- fromRecovery: restoring after a reload / login instead of a timed end
function HA:EndPeek(fromRecovery)
    local L = self.L
    local snap = self.db and self.db.peekBackup
    if not snap then
        self._peeking = false
        return
    end
    if self.inCombat or InCombatLockdown() then
        self._peeking = true
        self._peekEndPending = true     -- continued by PLAYER_REGEN_ENABLED
        return
    end

    self._peekEndPending = false
    if ApplySnapshot(self, snap) then
        self.db.peekBackup = nil
        self._peeking = false
        self:Print(fromRecovery and L["PEEK_RECOVERED"] or L["PEEK_END"])
        -- a zone change while peeking was skipped; catch up now
        self:ApplyAutoProfile()
    else
        -- the real set stays in db.peekBackup; the next login tries again
        self._peeking = false
        self:Print(L["PEEK_FAILED"])
    end
end

-- Login / reload: a peek that never finished gives the real set back
function HA:RecoverPeek()
    if self.db and self.db.peekBackup and not self._peeking then
        self._peeking = true
        self:EndPeek(true)
    end
end

---------------------------------------------------------------------------
-- Focus mode
--
-- /hide focus hides every frame in the list except your favorites, and a
-- second /hide focus puts back exactly what was hidden before. The previous
-- state is kept in db.focusBackup, so it survives a /reload or logout (the mode
-- stays on until you switch it off). Showing everything or loading a profile
-- is a deliberate new state and ends the mode (a safety copy was made first).
-- Only frames are touched: CVars, textures, opacity and auto-hide rules stay
-- as they are.
---------------------------------------------------------------------------

-- never hidden by focus mode, whatever the catalog says
local FOCUS_NEVER = {
    EditModeManagerFrame = true,
}

function HA:FocusActive()
    return self.db ~= nil and type(self.db.focusBackup) == "table"
end

-- The frames focus mode would hide right now (names), and how many favorites stay
function HA:CollectFocusFrames()
    local favorites = self.db.favorites or {}
    local names, seen = {}, {}
    local function consider(name)
        if seen[name] or favorites[name] or FOCUS_NEVER[name] then return end
        if self:IsProtectedFrame(name) or name:find("^HideAnything") then return end
        if not self:GetFrameByName(name) then return end
        seen[name] = true
        names[#names + 1] = name
    end

    for _, entry in ipairs(self.FRAME_CATALOG) do
        if not entry.section and self:IsEntryAvailable(entry) then
            if entry.name then
                consider(entry.name)
            elseif entry.group and entry.frames then
                for _, member in ipairs(entry.frames) do consider(member) end
            end
        end
    end
    local kept = 0
    for name in pairs(favorites) do if self:GetFrameByName(name) then kept = kept + 1 end end
    return names, kept
end

function HA:StartFocus()
    local L = self.L
    if self:FocusActive() then return false end
    if self.inCombat or InCombatLockdown() then self:FeedbackCombatError() return false end
    if self._peeking then self:Print(L["PEEK_BUSY"]) return false end
    if self:GetSetting("locked") then self:Print(L["FRAMES_LOCKED"]) return false end

    local names, kept = self:CollectFocusFrames()
    if kept == 0 then
        self:Print(L["FOCUS_NO_FAVORITES"])
        return false
    end

    local previous = self:SnapshotProfile()
    previous.settings = nil
    local target = self:DeepCopy(previous)
    for _, name in ipairs(names) do target.hiddenFrames[name] = true end

    self:CreateBackup("focus")                   -- a plain safety copy as well
    local active = self.db.activeProfile
    self.db.focusBackup = previous
    ApplySnapshot(self, target)
    self.db.activeProfile = active               -- loading is not a profile switch
    self:Print(L["FOCUS_ON"]:format(#names, kept))
    return true
end

function HA:EndFocus()
    local L = self.L
    local previous = self.db and self.db.focusBackup
    if type(previous) ~= "table" then return false end
    if self.inCombat or InCombatLockdown() then self:FeedbackCombatError() return false end

    local active = self.db.activeProfile
    if ApplySnapshot(self, self:DeepCopy(previous)) then
        self.db.focusBackup = nil
        self.db.activeProfile = active
        self:Print(L["FOCUS_OFF"])
        return true
    end
    self:Print(L["PEEK_FAILED"])
    return false
end

function HA:ToggleFocus()
    if self:FocusActive() then return self:EndFocus() end
    return self:StartFocus()
end

-- A deliberate new state (Show all, loading a profile) ends the mode without
-- restoring anything: the player chose what to see.
function HA:LeaveFocusModeQuietly()
    if self.db and self.db.focusBackup then self.db.focusBackup = nil end
end
