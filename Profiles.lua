--[[
    HideAnything - Profiles.lua
    Profile management: save, load, delete, list, export (HA2 format), import
    HA2 format includes: version, frames, cvars, alphas
    Still supports importing legacy HA1 format
]]

local AddonName, HA = ...

---------------------------------------------------------------------------
-- Profile name validation
---------------------------------------------------------------------------
local function ValidateProfileName(name)
    if not name or name == "" then return false, "PROFILE_NAME_REQUIRED" end
    name = strtrim(name)
    if name == "" then return false, "PROFILE_NAME_REQUIRED" end
    if #name > 30 then return false, "PROFILE_NAME_TOO_LONG" end
    if strfind(name, "|") or strfind(name, "\n") or strfind(name, "\r") then
        return false, "PROFILE_NAME_INVALID"
    end
    return true, name
end

---------------------------------------------------------------------------
-- Export delimiter encoding/decoding
---------------------------------------------------------------------------
-- The parentheses matter: gsub returns (text, count). Without them these
-- functions return two values, and table.insert(list, Encode(x)) then receives
-- a third argument and throws - which made every profile export fail.
local function EncodeDelimiters(s)
    return (s:gsub("%%", "%%25"):gsub("|", "%%7C"):gsub(",", "%%2C"))
end
local function DecodeDelimiters(s)
    return (s:gsub("%%2C", ","):gsub("%%7C", "|"):gsub("%%25", "%%"))
end

---------------------------------------------------------------------------
-- Import hardening
--
-- Profile strings are pasted in from forums and chat, so they are untrusted
-- input: they get a validated name, size limits, and values are forced into
-- their legal range before anything reaches the saved database.
---------------------------------------------------------------------------
local MAX_IMPORT_LENGTH  = 100000   -- real profiles are a few KB
local MAX_IMPORT_ENTRIES = 3000     -- per list
local MAX_NAME_LENGTH    = 100      -- no frame / CVar / texture name is longer

-- Name for an imported profile. Validated like a typed one, trimmed if it is
-- merely too long, and never silently replaces an existing profile.
local function ImportName(self, raw)
    local valid, result = ValidateProfileName(raw)
    if not valid and result == "PROFILE_NAME_TOO_LONG" then
        valid, result = ValidateProfileName(strtrim(raw):sub(1, 30))
    end
    if not valid then return nil end

    local base, name, n = result, result, 1
    while self.db.profiles[name] do
        n = n + 1
        local suffix = " (" .. n .. ")"
        name = base:sub(1, 30 - #suffix) .. suffix
    end
    return name
end

-- Keep only plausible names, and no more of them than any real profile has.
local function SanitizeSet(set)
    local out, count = {}, 0
    for name in pairs(set) do
        if type(name) == "string" and name ~= "" and #name <= MAX_NAME_LENGTH then
            count = count + 1
            if count > MAX_IMPORT_ENTRIES then break end
            out[name] = true
        end
    end
    return out
end

local function SanitizeAlphas(map)
    local out, count = {}, 0
    for name, v in pairs(map) do
        if type(name) == "string" and name ~= "" and #name <= MAX_NAME_LENGTH
           and type(v) == "number" and v == v then            -- v == v rejects NaN
            count = count + 1
            if count > MAX_IMPORT_ENTRIES then break end
            out[name] = math.max(0, math.min(1, v))
        end
    end
    return out
end

local function SanitizeConds(map)
    local known = {}
    for _, def in ipairs(HA.COND_HIDE_KEYS or {}) do known[def.key] = true end
    local out, count = {}, 0
    for name, cond in pairs(map) do
        if type(name) == "string" and name ~= "" and #name <= MAX_NAME_LENGTH and type(cond) == "table" then
            local clean = {}
            for k in pairs(cond) do
                if known[k] then clean[k] = true end        -- unknown keys are dropped
            end
            if next(clean) then
                count = count + 1
                if count > MAX_IMPORT_ENTRIES then break end
                out[name] = clean
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Snapshot of the current state, in the shape a profile is stored in
---------------------------------------------------------------------------
function HA:SnapshotProfile()
    return {
        hiddenFrames     = self:DeepCopy(self.db.hiddenFrames),
        hiddenCVars      = self:DeepCopy(self.db.hiddenCVars or {}),
        hiddenTextures   = self:DeepCopy(self.db.hiddenTextures or {}),
        frameAlphas      = self:DeepCopy(self.db.frameAlphas or {}),
        combatHideFrames = self:DeepCopy(self.db.combatHideFrames or {}),
        oocHideFrames    = self:DeepCopy(self.db.oocHideFrames or {}),
        condHides        = self:DeepCopy(self.db.condHides or {}),
        mouseoverFrames  = self:DeepCopy(self.db.mouseoverFrames or {}),
        settings         = self:DeepCopy(self.db.settings),
        savedTime        = time(),
    }
end

---------------------------------------------------------------------------
-- Save current hidden frames as a profile
---------------------------------------------------------------------------
function HA:SaveProfile(name, overwrite)
    local L = self.L

    local valid, result = ValidateProfileName(name)
    if not valid then
        self:Print(L[result] or result)
        return
    end
    name = result

    -- Check if profile already exists
    if self.db.profiles[name] and not overwrite then
        self:Print(L["PROFILE_EXISTS"]:format(name))
        return
    end

    -- during a peek everything is shown on purpose; saving now would store that
    if self._peeking then
        self:Print(L["PEEK_BUSY"])
        return
    end

    -- Save profile (improvement #12: add timestamp)
    self.db.profiles[name] = self:SnapshotProfile()

    local count = self:GetHiddenCount()
    self:Print(L["PROFILE_SAVED"]:format(name, count))

    -- Refresh UI if open
    if self.RefreshProfileList then
        self:RefreshProfileList()
    end
end

---------------------------------------------------------------------------
-- Load a profile
---------------------------------------------------------------------------
-- auto:  situation name when loaded by the automatic-profile system
-- quiet: internal use (backups / peek) - no chat line, no undo entry, no backup
function HA:LoadProfile(name, auto, quiet)
    local L = self.L

    local valid, result = ValidateProfileName(name)
    if not valid then
        self:Print(L[result] or result)
        return
    end
    name = result

    local profile = self.db.profiles[name]
    if not profile then
        self:Print(L["PROFILE_NOT_FOUND"]:format(name))
        return
    end

    -- Combat check
    if self.inCombat or InCombatLockdown() then
        self:FeedbackCombatError()
        return
    end

    -- Improvement #22: Push current state to undo stack before loading profile
    -- (an automatic switch stays out of the undo history only when the profile
    -- being left was just written back to itself - nothing unsaved can be lost)
    local leavingSavedState = auto and self._autoSynced
    if not quiet and not leavingSavedState then
        self:CreateBackup(auto and "auto" or "profile", name)
    end
    if not quiet and not auto then self:LeaveFocusModeQuietly() end   -- a chosen profile replaces focus mode
    if not quiet and not leavingSavedState then
        local state = self:SnapshotProfile()
        state.settings = nil            -- like a rollback: options are not touched
        self:PushUndo({ type = "profile", action = "load", name = name, state = state, profile = self.db.activeProfile })
    end

    -- Remove all current visibility state drivers before switching profiles
    -- (unconditional teardown; the new profile re-registers its own below)
    if self._condStateDrivers then
        for fn in pairs(self._condStateDrivers) do self:RemoveVisibilityDriver(fn) end
    end

    -- First show all currently hidden frames
    for frameName, _ in pairs(self.db.hiddenFrames) do
        local frame = self:GetFrameByName(frameName)
        if frame then
            self:SecureShowFrame(frame, frameName)
        end
    end

    -- Restore currently hidden CVars
    if self.db.hiddenCVars then
        for cvarName, _ in pairs(self.db.hiddenCVars) do
            self:SafeSetCVar(cvarName, self:CVarShowValue(cvarName))
        end
    end

    -- Restore currently hidden textures
    if self.db.hiddenTextures then
        for textureName, _ in pairs(self.db.hiddenTextures) do
            local region = self:GetRegionByName(textureName)
            if region then
                pcall(function() region:SetAlpha(1); region:Show() end)
            end
        end
    end

    -- Reset all frame alphas
    if self.db.frameAlphas then
        for frameName, _ in pairs(self.db.frameAlphas) do
            local frame = self:GetFrameByName(frameName)
            if frame then
                pcall(function() frame:SetAlpha(1) end)
            end
        end
    end

    -- Apply profile hidden frames, CVars, textures, and alphas
    self.db.hiddenFrames     = self:DeepCopy(profile.hiddenFrames or {})
    self.db.hiddenCVars      = self:DeepCopy(profile.hiddenCVars or {})
    self.db.hiddenTextures   = self:DeepCopy(profile.hiddenTextures or {})
    self.db.frameAlphas      = self:DeepCopy(profile.frameAlphas or {})
    self.db.combatHideFrames = self:DeepCopy(profile.combatHideFrames or {})
    self.db.oocHideFrames    = self:DeepCopy(profile.oocHideFrames or {})
    self.db.condHides        = self:DeepCopy(profile.condHides or {})
    self.db.mouseoverFrames  = self:DeepCopy(profile.mouseoverFrames or {})

    -- Apply profile settings (merge, don't overwrite completely)
    if profile.settings then
        for k, v in pairs(profile.settings) do
            self.db.settings[k] = v
        end
    end

    self.db.activeProfile = name

    -- Re-hide all frames, CVars, and textures from the loaded profile
    self:ReapplyHiddenFrames()
    self:ReapplyHiddenCVars()
    self:ReapplyFrameAlphas()
    self:ReapplyHiddenTextures()

    -- Re-register combat / out-of-combat / conditional auto-hide drivers
    self:ReapplyCombatStateDrivers()
    self:ReapplyOOCStateDrivers()
    self:ReapplyCondHideDrivers()
    self:ApplyOOCHides()
    self:TrackMissingFrames()

    local count = self:GetHiddenCount()
    if quiet then
        -- internal restore: the caller reports
    elseif auto then
        self:FeedbackAutoProfile(auto, name, count)
    else
        self:FeedbackProfileLoaded(name, count)
    end

    -- Improvement #2: Warn about unavailable frames in loaded profile
    local unavailable = 0
    if profile.hiddenFrames then
        for frameName, _ in pairs(profile.hiddenFrames) do
            if not self:GetFrameByName(frameName) then unavailable = unavailable + 1 end
        end
    end
    if unavailable > 0 then
        self:Print((self.L["IMPORT_UNAVAILABLE"] or "|cffff8800Warning|r: %d items may not exist in this WoW version."):format(unavailable))
    end

    -- frames in the loaded profile that no catalog entry covers join the custom list
    if self.MigrateCustomFrames then self:MigrateCustomFrames() end

    -- Refresh UI if open
    if self.RefreshFrameList then
        self:RefreshFrameList()
    end
    if self.RefreshProfileList then
        self:RefreshProfileList()
    end
end

---------------------------------------------------------------------------
-- Copy / rename a profile
---------------------------------------------------------------------------
function HA:CopyProfile(src, dst)
    local L = self.L
    local ok, srcName = ValidateProfileName(src)
    if not ok then self:Print(L[srcName] or srcName); return false end
    local profile = self.db.profiles[srcName]
    if not profile then self:Print(L["PROFILE_NOT_FOUND"]:format(srcName)); return false end

    -- No target given (UI button): "<name> (copy)", "<name> (copy 2)", ...
    if not dst or strtrim(dst) == "" then
        local base = srcName:sub(1, 20) .. " (copy"
        dst = base .. ")"
        local n = 1
        while self.db.profiles[dst] do
            n = n + 1
            dst = base .. " " .. n .. ")"
        end
    end

    local valid, dstName = ValidateProfileName(dst)
    if not valid then self:Print(L[dstName] or dstName); return false end
    if self.db.profiles[dstName] then
        self:Print(L["PROFILE_EXISTS"]:format(dstName))
        return false
    end

    self.db.profiles[dstName] = self:DeepCopy(profile)
    self.db.profiles[dstName].savedTime = time()
    self:Print(L["PROFILE_COPIED"]:format(srcName, dstName))
    if self.RefreshProfileList then self:RefreshProfileList() end
    return true
end

function HA:RenameProfile(old, new)
    local L = self.L
    local ok, oldName = ValidateProfileName(old)
    if not ok then self:Print(L[oldName] or oldName); return false end
    if not self.db.profiles[oldName] then
        self:Print(L["PROFILE_NOT_FOUND"]:format(oldName))
        return false
    end
    local valid, newName = ValidateProfileName(new)
    if not valid then self:Print(L[newName] or newName); return false end
    if newName == oldName then return false end
    if self.db.profiles[newName] then
        self:Print(L["PROFILE_EXISTS"]:format(newName))
        return false
    end

    self.db.profiles[newName] = self.db.profiles[oldName]
    self.db.profiles[oldName] = nil
    if self.db.activeProfile == oldName then self.db.activeProfile = newName end
    self:ForEachAutoMap(function(map)
        for ctx, assigned in pairs(map) do
            if assigned == oldName then map[ctx] = newName end
        end
    end)

    self:Print(L["PROFILE_RENAMED"]:format(oldName, newName))
    if self.RefreshProfileList then self:RefreshProfileList() end
    return true
end

---------------------------------------------------------------------------
-- Auto profiles: load a profile by situation (open world / dungeon / raid /
-- battleground / arena). Assignments live in db.autoProfiles, outside
-- db.settings, so loading a profile can never overwrite them.
---------------------------------------------------------------------------
HA.AUTO_PROFILE_CONTEXTS = { "world", "party", "raid", "pvp", "arena" }

function HA:GetAutoProfileContext()
    local inInstance, instanceType = IsInInstance()
    if not inInstance then return "world" end
    if instanceType == "raid"  then return "raid"  end
    if instanceType == "pvp"   then return "pvp"   end
    if instanceType == "arena" then return "arena" end
    return "party"   -- dungeons and scenarios
end

-- Assignments are account-wide by default; with db.autoPerCharacter every
-- character keeps its own set (db.charAutoProfiles["Name-Realm"]).
function HA:GetCharKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end

-- The table the current character's assignments live in (nil if it does not
-- exist yet and create is not set)
function HA:GetAutoMap(create)
    local db = self.db
    if not db then return nil end
    if db.autoPerCharacter then
        local key = self:GetCharKey()
        if not db.charAutoProfiles[key] and create then db.charAutoProfiles[key] = {} end
        return db.charAutoProfiles[key]
    end
    return db.autoProfiles
end

-- Calls fn(map) for the shared table, every character's table and every
-- character's specialization table (rename / delete keep them all in step)
function HA:ForEachAutoMap(fn)
    fn(self.db.autoProfiles)
    for _, map in pairs(self.db.charAutoProfiles or {}) do fn(map) end
    for _, map in pairs(self.db.specAutoProfiles or {}) do fn(map) end
end

---------------------------------------------------------------------------
-- Specialization profiles (clients with specializations: Retail, MoP
-- Classic). Specs belong to a character, so the assignments are always per
-- character: db.specAutoProfiles["Name-Realm"][specID] = profile name.
-- A situation that has its own profile wins; the spec profile is used
-- everywhere else.
---------------------------------------------------------------------------
--
-- GetSpecialization / GetSpecializationInfo moved to C_SpecializationInfo in
-- 11.2.0; the globals are deprecated aliases that may be missing. The namespace
-- also exists on clients without specializations, so it is only used on Retail
-- and MoP Classic.
local function SpecAPI()
    local ns = C_SpecializationInfo
    if (HA.edition == "retail" or HA.edition == "mop")
       and ns and ns.GetSpecialization and ns.GetSpecializationInfo then
        return ns.GetSpecialization, ns.GetSpecializationInfo
    end
    if type(GetSpecialization) == "function" and type(GetSpecializationInfo) == "function" then
        return GetSpecialization, GetSpecializationInfo
    end
end

-- specID, name, icon of the active specialization, or nil
function HA:GetCurrentSpec()
    local GetSpec, GetInfo = SpecAPI()
    if not GetSpec then return nil end
    local okIdx, index = pcall(GetSpec)
    if not okIdx or type(index) ~= "number" or index < 1 then return nil end
    local ok, id, name, _, icon = pcall(GetInfo, index)
    if not ok or type(id) ~= "number" or id <= 0 then return nil end
    return id, name, icon
end

-- { { id, name, icon }, ... } for the player's class; empty where the client
-- has no specializations
function HA:GetSpecList()
    local list = {}
    local _, GetInfo = SpecAPI()
    if not GetInfo or type(GetNumSpecializations) ~= "function" then return list end
    local okN, count = pcall(GetNumSpecializations)
    if not okN or type(count) ~= "number" then return list end
    for i = 1, math.min(count, 4) do
        local ok, id, name, _, icon = pcall(GetInfo, i)
        if ok and type(id) == "number" and id > 0 then
            list[#list + 1] = { id = id, name = tostring(name or id), icon = icon }
        end
    end
    return list
end

function HA:GetSpecMap(create)
    local db = self.db
    if not db then return nil end
    if type(db.specAutoProfiles) ~= "table" then db.specAutoProfiles = {} end
    local key = self:GetCharKey()
    if not db.specAutoProfiles[key] and create then db.specAutoProfiles[key] = {} end
    return db.specAutoProfiles[key]
end

-- The profile assigned to a specialization of this character, or nil
function HA:GetSpecAutoProfile(specID)
    local map = self:GetSpecMap()
    local name = map and type(specID) == "number" and map[specID]
    if name and self.db.profiles[name] then return name end
    return nil
end

-- name == nil / "" clears the slot. Returns true on success.
function HA:SetSpecAutoProfile(specID, name)
    if type(specID) ~= "number" then return false end
    local map = self:GetSpecMap(true)
    if not name or name == "" then
        map[specID] = nil
        if not next(map) then self.db.specAutoProfiles[self:GetCharKey()] = nil end
        return true
    end
    if not self.db.profiles[name] then
        self:Print(self.L["PROFILE_NOT_FOUND"]:format(name))
        return false
    end
    map[specID] = name
    return true
end

-- The profile assigned to a situation, or nil (also nil if it was deleted)
function HA:GetAutoProfile(context)
    local map = self:GetAutoMap()
    local name = map and map[context]
    if name and self.db.profiles[name] then return name end
    return nil
end

-- name == nil / "" clears the slot. Returns true on success.
function HA:SetAutoProfile(context, name)
    local L = self.L
    local known = false
    for _, c in ipairs(self.AUTO_PROFILE_CONTEXTS) do
        if c == context then known = true break end
    end
    if not known then return false end
    local map = self:GetAutoMap(true)

    if not name or name == "" then
        map[context] = nil
        return true
    end
    if not self.db.profiles[name] then
        self:Print(L["PROFILE_NOT_FOUND"]:format(name))
        return false
    end
    map[context] = name
    return true
end

local function IsAutoAssigned(self, profileName)
    for _, assigned in pairs(self:GetAutoMap() or {}) do
        if assigned == profileName then return true end
    end
    for _, assigned in pairs(self:GetSpecMap() or {}) do
        if assigned == profileName then return true end
    end
    return false
end

-- Called after login / loading screens (and when combat ends if it was
-- postponed). Does nothing when no profile is assigned for the current
-- situation, when that profile is already active, or while in combat.
function HA:ApplyAutoProfile()
    local map = self.db and self:GetAutoMap()
    local specMap = self.db and self:GetSpecMap()
    local hasAny = (map and next(map)) or (specMap and next(specMap))
    if not hasAny or self._peeking then
        self._autoProfilePending = false
        return
    end
    if self.inCombat or InCombatLockdown() then
        self._autoProfilePending = true
        return
    end
    self._autoProfilePending = false
    if self:GetSetting("locked") then return end   -- lock mode: only the player changes the set

    -- Only react to a change of situation or specialization (or the first
    -- check after login): a profile loaded by hand stays until the player
    -- actually moves between open world, dungeon, raid, battleground or
    -- arena, or switches spec.
    local context = self:GetAutoProfileContext()
    local specID, specName = self:GetCurrentSpec()
    if self._lastAutoContext == context and self._lastAutoSpec == specID then return end
    self._lastAutoContext = context
    self._lastAutoSpec = specID

    -- the situation's own profile first, otherwise the spec's
    local target, reason = self:GetAutoProfile(context), context
    if not target and specID then
        target, reason = self:GetSpecAutoProfile(specID), specName or context
    end
    if not target or self.db.activeProfile == target then return end

    -- Edits made while a profile was active would be lost the moment another
    -- one is loaded over them. For profiles that take part in automatic
    -- switching, the current state is therefore written back first.
    local current = self.db.activeProfile
    self._autoSynced = false
    if current and self.db.profiles[current] and IsAutoAssigned(self, current) then
        self.db.profiles[current] = self:SnapshotProfile()
        self._autoSynced = true
    end

    self:LoadProfile(target, reason)
    self._autoSynced = nil
end

---------------------------------------------------------------------------
-- Delete a profile
---------------------------------------------------------------------------
function HA:DeleteProfile(name, confirmed)
    local L = self.L

    local valid, result = ValidateProfileName(name)
    if not valid then
        self:Print(L[result] or result)
        return
    end
    name = result

    if not self.db.profiles[name] then
        self:Print(L["PROFILE_NOT_FOUND"]:format(name))
        return
    end

    -- Confirmation step
    if not confirmed then
        if self._pendingDeleteName == name then
            -- Second call for same name = confirmed
            self._pendingDeleteName = nil
        else
            self._pendingDeleteName = name
            self:Print((L["PROFILE_DELETE_CONFIRM"] or "Delete profile |cffff4444%s|r? Repeat to confirm."):format(name))
            C_Timer.After(10, function()
                if HA._pendingDeleteName == name then
                    HA._pendingDeleteName = nil
                end
            end)
            return
        end
    end

    self.db.profiles[name] = nil

    if self.db.activeProfile == name then
        self.db.activeProfile = nil
    end
    -- an auto-profile slot must not point at a profile that no longer exists
    self:ForEachAutoMap(function(map)
        for ctx, assigned in pairs(map) do
            if assigned == name then map[ctx] = nil end
        end
    end)

    self:Print(L["PROFILE_DELETED"]:format(name))

    -- Refresh UI if open
    if self.RefreshProfileList then
        self:RefreshProfileList()
    end
end

---------------------------------------------------------------------------
-- List all profiles
---------------------------------------------------------------------------
function HA:ListProfiles()
    local L = self.L

    local count = 0
    for _ in pairs(self.db.profiles) do
        count = count + 1
    end

    if count == 0 then
        self:Print(L["PROFILE_NO_PROFILES"])
        return
    end

    self:Print(L["PROFILE_LIST_HEADER"]:format(count))

    local sorted = {}
    for name in pairs(self.db.profiles) do sorted[#sorted + 1] = name end
    table.sort(sorted, function(a, b) return strlower(a) < strlower(b) end)

    local i = 1
    for _, name in ipairs(sorted) do
        local data = self.db.profiles[name]
        local frameCount = 0
        if data.hiddenFrames then
            for _ in pairs(data.hiddenFrames) do
                frameCount = frameCount + 1
            end
        end

        local active = (self.db.activeProfile == name) and " |cff00ff00<active>|r" or ""
        -- Improvement #12: Show saved time
        local timeStr = ""
        if data.savedTime then
            local ago = time() - data.savedTime
            if ago < 60 then timeStr = " |cff888888(just now)|r"
            elseif ago < 3600 then timeStr = (" |cff888888(%dm ago)|r"):format(math.floor(ago / 60))
            elseif ago < 86400 then timeStr = (" |cff888888(%dh ago)|r"):format(math.floor(ago / 3600))
            else timeStr = (" |cff888888(%dd ago)|r"):format(math.floor(ago / 86400))
            end
        end
        self:Print(L["PROFILE_LIST_ENTRY"]:format(i, name .. active .. timeStr, frameCount))
        i = i + 1
    end
end

---------------------------------------------------------------------------
-- Export a profile (HA2 format with frames, cvars, alphas, version)
-- Format: HA2:name|F:frame1,frame2|C:cvar1,cvar2|A:frame1=50,frame2=75|V:1.1.0
-- Still produces HA1 if no CVars/Alphas for backwards compat
---------------------------------------------------------------------------
function HA:ExportProfile(name)
    local L = self.L

    local valid, result = ValidateProfileName(name)
    if not valid then
        self:Print(L[result] or result)
        return
    end
    name = result

    local profile = self.db.profiles[name]
    if not profile then
        self:Print(L["PROFILE_NOT_FOUND"]:format(name))
        return
    end

    -- Collect frames
    local frames = {}
    if profile.hiddenFrames then
        for frameName, _ in pairs(profile.hiddenFrames) do
            table.insert(frames, EncodeDelimiters(frameName))
        end
    end

    -- Collect CVars
    local cvars = {}
    if profile.hiddenCVars then
        for cvarName, _ in pairs(profile.hiddenCVars) do
            table.insert(cvars, EncodeDelimiters(cvarName))
        end
    end

    -- Collect textures
    local textures = {}
    if profile.hiddenTextures then
        for textureName, _ in pairs(profile.hiddenTextures) do
            table.insert(textures, EncodeDelimiters(textureName))
        end
    end

    -- Collect alphas (stored as frameName=percentage)
    local alphas = {}
    if profile.frameAlphas then
        for frameName, alpha in pairs(profile.frameAlphas) do
            table.insert(alphas, EncodeDelimiters(frameName) .. "=" .. math.floor(alpha * 100))
        end
    end

    -- Collect combat / out-of-combat auto-hide frames
    local combatFrames = {}
    if profile.combatHideFrames then
        for frameName, _ in pairs(profile.combatHideFrames) do
            table.insert(combatFrames, EncodeDelimiters(frameName))
        end
    end
    local oocFrames = {}
    if profile.oocHideFrames then
        for frameName, _ in pairs(profile.oocHideFrames) do
            table.insert(oocFrames, EncodeDelimiters(frameName))
        end
    end

    -- Collect conditional hides (format: frameName=key1+key2)
    local condEntries = {}
    if profile.condHides then
        for frameName, cond in pairs(profile.condHides) do
            local keys = {}
            for k in pairs(cond) do table.insert(keys, k) end
            if #keys > 0 then
                table.sort(keys)
                table.insert(condEntries, EncodeDelimiters(frameName) .. "=" .. table.concat(keys, "+"))
            end
        end
    end

    -- Build HA2 export string
    local parts = { "HA2:" .. name }

    if #frames > 0 then
        table.insert(parts, "F:" .. table.concat(frames, ","))
    end

    if #cvars > 0 then
        table.insert(parts, "C:" .. table.concat(cvars, ","))
    end

    if #textures > 0 then
        table.insert(parts, "T:" .. table.concat(textures, ","))
    end

    if #alphas > 0 then
        table.insert(parts, "A:" .. table.concat(alphas, ","))
    end

    if #combatFrames > 0 then
        table.insert(parts, "X:" .. table.concat(combatFrames, ","))
    end

    if #oocFrames > 0 then
        table.insert(parts, "O:" .. table.concat(oocFrames, ","))
    end

    if #condEntries > 0 then
        table.insert(parts, "D:" .. table.concat(condEntries, ","))
    end

    table.insert(parts, "V:" .. self.version)

    local data = table.concat(parts, "|")

    self:ShowExportDialog(data)
    self:Print(L["PROFILE_EXPORTED"]:format(name))
    return data
end

---------------------------------------------------------------------------
-- Import a profile from a string (supports HA1 and HA2 formats)
---------------------------------------------------------------------------
function HA:ImportProfile(data)
    local L = self.L

    if not data or data == "" then
        self:Print(L["PROFILE_IMPORT_ERROR"])
        return
    end

    data = strtrim(data)

    if #data > MAX_IMPORT_LENGTH then
        self:Print(L["ERROR_IMPORT_PARSE"])
        return
    end

    -- Detect format
    if strfind(data, "^HA2:") then
        self:ImportProfileHA2(data)
    elseif strfind(data, "^HA1:") then
        self:ImportProfileHA1(data)
    else
        self:Print(L["ERROR_IMPORT_PARSE"])
    end
end

---------------------------------------------------------------------------
-- Import HA1 format (legacy): HA1:name|frame1,frame2,frame3,...
---------------------------------------------------------------------------
function HA:ImportProfileHA1(data)
    local L = self.L

    local prefix, rest = strsplit(":", data, 2)
    if prefix ~= "HA1" or not rest then
        self:Print(L["ERROR_IMPORT_PARSE"])
        return
    end

    local rawName, frameList = strsplit("|", rest, 2)
    local name = rawName and ImportName(self, rawName)
    if not name then
        self:Print(L["ERROR_IMPORT_PARSE"])
        return
    end

    local hiddenFrames = {}
    if frameList and frameList ~= "" then
        local frameNames = { strsplit(",", frameList) }
        for _, frameName in ipairs(frameNames) do
            frameName = DecodeDelimiters(strtrim(frameName))
            if frameName ~= "" then
                hiddenFrames[frameName] = true
            end
        end
    end

    hiddenFrames = SanitizeSet(hiddenFrames)

    local frameCount = 0
    for _ in pairs(hiddenFrames) do
        frameCount = frameCount + 1
    end

    -- Save as a new profile
    self.db.profiles[name] = {
        hiddenFrames = hiddenFrames,
        hiddenCVars  = {},
        frameAlphas  = {},
        settings     = self:DeepCopy(self.db.settings),
    }

    self:Print(L["PROFILE_IMPORTED"]:format(name, frameCount))

    -- Warn about unavailable items
    local unavailable = 0
    for frameName, _ in pairs(hiddenFrames) do
        if not HA:GetFrameByName(frameName) then unavailable = unavailable + 1 end
    end
    if unavailable > 0 then
        self:Print((L["IMPORT_UNAVAILABLE"] or "|cffff8800Warning|r: %d items may not exist in this WoW version."):format(unavailable))
    end

    if self.RefreshProfileList then
        self:RefreshProfileList()
    end
end

---------------------------------------------------------------------------
-- Import HA2 format: HA2:name|F:frames|C:cvars|A:alphas|V:version
---------------------------------------------------------------------------
function HA:ImportProfileHA2(data)
    local L = self.L

    -- Remove prefix "HA2:"
    local rest = data:sub(5)
    if not rest or rest == "" then
        self:Print(L["ERROR_IMPORT_PARSE"])
        return
    end

    -- Split by pipe
    local segments = { strsplit("|", rest) }
    if #segments < 1 then
        self:Print(L["ERROR_IMPORT_PARSE"])
        return
    end

    -- First segment is the profile name
    local name = ImportName(self, segments[1])
    if not name then
        self:Print(L["ERROR_IMPORT_PARSE"])
        return
    end

    local hiddenFrames = {}
    local hiddenCVars = {}
    local hiddenTextures = {}
    local frameAlphas = {}
    local combatHideFrames = {}
    local oocHideFrames = {}
    local condHides = {}

    -- Parse remaining segments
    for i = 2, #segments do
        local seg = strtrim(segments[i])
        local segType, segData = strsplit(":", seg, 2)

        if segType == "F" and segData and segData ~= "" then
            -- Frames
            local frameNames = { strsplit(",", segData) }
            for _, frameName in ipairs(frameNames) do
                frameName = DecodeDelimiters(strtrim(frameName))
                if frameName ~= "" then
                    hiddenFrames[frameName] = true
                end
            end

        elseif segType == "C" and segData and segData ~= "" then
            -- CVars
            local cvarNames = { strsplit(",", segData) }
            for _, cvarName in ipairs(cvarNames) do
                cvarName = DecodeDelimiters(strtrim(cvarName))
                if cvarName ~= "" then
                    hiddenCVars[cvarName] = true
                end
            end

        elseif segType == "T" and segData and segData ~= "" then
            -- Textures
            local textureNames = { strsplit(",", segData) }
            for _, textureName in ipairs(textureNames) do
                textureName = DecodeDelimiters(strtrim(textureName))
                if textureName ~= "" then
                    hiddenTextures[textureName] = true
                end
            end

        elseif segType == "A" and segData and segData ~= "" then
            -- Alphas (format: frameName=percentage)
            local alphaEntries = { strsplit(",", segData) }
            for _, entry in ipairs(alphaEntries) do
                entry = strtrim(entry)
                local aName, aPct = strsplit("=", entry, 2)
                if aName and aPct then
                    aName = DecodeDelimiters(strtrim(aName))
                    aPct = tonumber(strtrim(aPct))
                    if aName ~= "" and aPct then
                        frameAlphas[aName] = aPct / 100
                    end
                end
            end

        elseif segType == "X" and segData and segData ~= "" then
            -- Combat auto-hide frames
            local names = { strsplit(",", segData) }
            for _, frameName in ipairs(names) do
                frameName = DecodeDelimiters(strtrim(frameName))
                if frameName ~= "" then
                    combatHideFrames[frameName] = true
                end
            end

        elseif segType == "O" and segData and segData ~= "" then
            -- Out-of-combat auto-hide frames
            local names = { strsplit(",", segData) }
            for _, frameName in ipairs(names) do
                frameName = DecodeDelimiters(strtrim(frameName))
                if frameName ~= "" then
                    oocHideFrames[frameName] = true
                end
            end

        elseif segType == "D" and segData and segData ~= "" then
            -- Conditional hides (frameName=key1+key2)
            local entries = { strsplit(",", segData) }
            for _, e in ipairs(entries) do
                local fName, keyStr = strsplit("=", strtrim(e), 2)
                if fName and keyStr and keyStr ~= "" then
                    fName = DecodeDelimiters(strtrim(fName))
                    if fName ~= "" then
                        local cond = {}
                        for _, k in ipairs({ strsplit("+", keyStr) }) do
                            k = strtrim(k)
                            if k ~= "" then cond[k] = true end
                        end
                        if next(cond) then condHides[fName] = cond end
                    end
                end
            end

        -- V: is version info, we just ignore it on import
        end
    end

    hiddenFrames     = SanitizeSet(hiddenFrames)
    hiddenCVars      = SanitizeSet(hiddenCVars)
    hiddenTextures   = SanitizeSet(hiddenTextures)
    combatHideFrames = SanitizeSet(combatHideFrames)
    oocHideFrames    = SanitizeSet(oocHideFrames)
    frameAlphas      = SanitizeAlphas(frameAlphas)
    condHides        = SanitizeConds(condHides)

    local frameCount = 0
    for _ in pairs(hiddenFrames) do frameCount = frameCount + 1 end
    for _ in pairs(hiddenCVars) do frameCount = frameCount + 1 end
    for _ in pairs(hiddenTextures) do frameCount = frameCount + 1 end

    -- Save as a new profile
    self.db.profiles[name] = {
        hiddenFrames     = hiddenFrames,
        hiddenCVars      = hiddenCVars,
        hiddenTextures   = hiddenTextures,
        frameAlphas      = frameAlphas,
        combatHideFrames = combatHideFrames,
        oocHideFrames    = oocHideFrames,
        condHides        = condHides,
        settings         = self:DeepCopy(self.db.settings),
    }

    self:Print(L["PROFILE_IMPORTED"]:format(name, frameCount))

    -- Warn about unavailable items
    local unavailable = 0
    for frameName, _ in pairs(hiddenFrames) do
        if not HA:GetFrameByName(frameName) then unavailable = unavailable + 1 end
    end
    if unavailable > 0 then
        self:Print((L["IMPORT_UNAVAILABLE"] or "|cffff8800Warning|r: %d items may not exist in this WoW version."):format(unavailable))
    end

    if self.RefreshProfileList then
        self:RefreshProfileList()
    end
end
