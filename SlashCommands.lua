--[[
    HideAnything - SlashCommands.lua
    All slash commands: /hide, /hideanything

    Commands live in one dispatch table (COMMANDS) with an alias table, so a
    new command is one function plus one help line.
]]

local AddonName, HA = ...

SLASH_HIDEANYTHING1 = "/hide"
SLASH_HIDEANYTHING2 = "/hideanything"

local GREEN = "|cff00cc66"

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

-- Split "first rest of the line" -> "first", "rest of the line"
local function SplitFirst(args)
    local first, rest = strsplit(" ", args, 2)
    return strlower(first or ""), rest and strtrim(rest) or ""
end

-- Split "A > B" -> "A", "B" (profile names may contain spaces)
local function SplitArrow(args)
    local a, b = args:match("^(.-)%s*>%s*(.-)$")
    if a then return strtrim(a), strtrim(b) end
    return strtrim(args), ""
end

-- Frames of the catalog that match a search text, best matches first.
-- Matches the technical name or the localized label, case-insensitive.
-- An exact name / label match wins outright.
function HA:FindFrames(query)
    query = strlower(strtrim(query or ""))
    if query == "" then return {} end

    local exact, partial = {}, {}
    for _, entry in ipairs(self.FRAME_CATALOG) do
        if entry.name and not entry.section and self:IsEntryAvailable(entry) then
            local name  = strlower(entry.name)
            local label = strlower(self:GetCatalogLabel(entry) or "")
            if name == query or label == query then
                exact[#exact + 1] = entry
            elseif name:find(query, 1, true) or label:find(query, 1, true)
                or (entry.alias and entry.alias:find(query, 1, true)) then
                partial[#partial + 1] = entry
            end
        end
    end
    if #exact > 0 then return exact end
    table.sort(partial, function(a, b) return a.name < b.name end)
    return partial
end

local function PrintMatches(matches, limit)
    for i = 1, math.min(#matches, limit) do
        local entry = matches[i]
        local hidden = HA.db.hiddenFrames[entry.name]
        HA:Print(("  %s %s |cff777780(%s)|r"):format(
            hidden and "|cffff6644x|r" or "|cff44dd77o|r",
            HA:GetCatalogLabel(entry), entry.name))
    end
    if #matches > limit then
        HA:Print(HA.L["LIST_TRUNCATED"]:format(#matches - limit))
    end
end

-- /hide toggle <frame>: hide it if shown, show it if hidden. Macro friendly.
local function ToggleByQuery(query)
    local L = HA.L
    local matches = HA:FindFrames(query)

    local target
    if #matches == 1 then
        target = matches[1].name
    elseif #matches > 1 then
        HA:Print(L["FIND_AMBIGUOUS"]:format(#matches, query))
        PrintMatches(matches, 8)
        return
    elseif HA:GetFrameByName(query) then
        target = query          -- not in the catalog, but a real frame
    else
        HA:FeedbackFrameNotFound(query)
        return
    end

    if HA.db.hiddenFrames[target] then
        HA:ShowFrame(target)
    else
        HA:HideFrame(target)
    end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
local COMMANDS = {}
local ALIASES = {
    help = "help",
    options = "options", opt = "options", config = "options",
    ["show-all"] = "showall", restore = "showall",
    ls = "list",
    info = "status",
    float = "button",
    client = "forever",
    z = "undo", y = "redo",
    pick = "picker", select = "picker",
    hidepattern = "hideall",
    opacity = "alpha",
    search = "find", f = "find",
    identify = "id", fstack = "id",
    report = "bug", bugreport = "bug", issue = "bug",
}

COMMANDS[""]        = function() HA:PrintHelp() end
COMMANDS.help       = function() HA:PrintHelp() end
COMMANDS.options    = function() HA:ToggleOptionsPanel() end

COMMANDS.toggle = function(args)
    if args == "" then HA:ToggleOptionsPanel() else ToggleByQuery(args) end
end

COMMANDS.hide = function(args)
    if args == "" then HA:Print(HA.L["HELP_HIDE"]) else HA:HideFrame(args) end
end

COMMANDS.show = function(args)
    if args == "" then HA:Print(HA.L["HELP_SHOW"]) else HA:ShowFrame(args) end
end

COMMANDS.showall = function() HA:ShowAllFrames() end
COMMANDS.list    = function() HA:ListHiddenFrames() end
COMMANDS.lock    = function() HA:LockFrames() end
COMMANDS.unlock  = function() HA:UnlockFrames() end

COMMANDS.reset = function(args)
    if args == "confirm" then HA:ConfirmReset() else HA:RequestReset() end
end

COMMANDS.find = function(args)
    local L = HA.L
    if args == "" then HA:Print(L["HELP_FIND"]); return end
    local matches = HA:FindFrames(args)
    if #matches == 0 then
        HA:Print(L["FIND_NONE"]:format(args))
        return
    end
    HA:Print(L["FIND_HEADER"]:format(#matches, args))
    PrintMatches(matches, 15)
end

-- /hide fav            list favorites
-- /hide fav <frame>    star or un-star a frame (partial names work)
COMMANDS.fav = function(args)
    local L = HA.L
    if args == "" then
        local list = HA:GetFavorites()
        if #list == 0 then HA:Print(L["FAV_NONE"]); return end
        HA:Print("|cffffd100" .. L["UI_FAVORITES"] .. "|r")
        for _, name in ipairs(list) do
            local entry = HA._catalogIndex[name]
            HA:Print(("  %s %s"):format(
                HA.db.hiddenFrames[name] and "|cffff6644x|r" or "|cff44dd77o|r",
                entry and HA:GetCatalogLabel(entry) or name))
        end
        return
    end

    local matches = HA:FindFrames(args)
    local target
    if #matches == 1 then
        target = matches[1].name
    elseif #matches > 1 then
        HA:Print(L["FIND_AMBIGUOUS"]:format(#matches, args))
        PrintMatches(matches, 8)
        return
    elseif HA:GetFrameByName(args) then
        target = args
    else
        HA:FeedbackFrameNotFound(args)
        return
    end

    local entry = HA._catalogIndex[target]
    local label = entry and HA:GetCatalogLabel(entry) or target
    local on = not HA:IsFavorite(target)
    HA:SetFavorite(target, on)
    HA:Print((on and L["FAV_ADDED"] or L["FAV_REMOVED"]):format(label))
    if HA.RefreshFrameList then HA:RefreshFrameList() end
end

-- /hide mouseover <frame>   reveal that hidden frame when the mouse is over it (toggle)
-- /hide mouseover           list the frames set this way
COMMANDS.mouseover = function(args)
    local L = HA.L
    if args == "" then
        local names = {}
        for name in pairs(HA.db.mouseoverFrames or {}) do names[#names + 1] = name end
        table.sort(names)
        if #names == 0 then HA:Print(L["MOUSEOVER_NONE"]); return end
        HA:Print("|cff44ccff" .. L["MOUSEOVER_HEADER"] .. "|r")
        for _, name in ipairs(names) do
            local entry = HA._catalogIndex[name]
            HA:Print("  " .. (entry and HA:GetCatalogLabel(entry) or name))
        end
        return
    end

    local matches = HA:FindFrames(args)
    local target
    if #matches == 1 then
        target = matches[1].name
    elseif #matches > 1 then
        HA:Print(L["FIND_AMBIGUOUS"]:format(#matches, args))
        PrintMatches(matches, 8)
        return
    elseif HA:GetFrameByName(args) then
        target = args
    else
        HA:FeedbackFrameNotFound(args)
        return
    end

    local entry = HA._catalogIndex[target]
    local label = entry and HA:GetCatalogLabel(entry) or target
    local on = not (HA.db.mouseoverFrames and HA.db.mouseoverFrames[target])
    if HA:SetMouseoverFrame(target, on) then
        HA:Print((on and L["MOUSEOVER_ON"] or L["MOUSEOVER_OFF"]):format(label))
        if HA.RefreshFrameList then HA:RefreshFrameList() end
    end
end

-- /hide track <frame>    add any frame by its global name to the Custom Frames list
-- /hide untrack <frame>  take it out again (shows it, clears its rules)
COMMANDS.track = function(args)
    if args == "" then HA:Print(HA.L["HELP_TRACK"]) else HA:AddCustomFrame(args) end
end
COMMANDS.untrack = function(args)
    if args == "" then HA:Print(HA.L["HELP_TRACK"]); return end
    if not HA:RemoveCustomFrame(args) and not HA.db.customFrames[args] then
        HA:Print(HA.L["CUSTOM_NOT_TRACKED"]:format(args))
    end
end

COMMANDS.profile = function(args)
    local L = HA.L
    if args == "" then HA:Print(L["HELP_PROFILE"]); return end

    local sub, name = SplitFirst(args)
    local needName = function(fn)
        if name ~= "" then fn() else HA:Print(L["PROFILE_NAME_REQUIRED"]) end
    end

    if sub == "save" then
        needName(function() HA:SaveProfile(name) end)
    elseif sub == "load" then
        needName(function() HA:LoadProfile(name) end)
    elseif sub == "delete" or sub == "del" or sub == "remove" then
        needName(function() HA:DeleteProfile(name) end)
    elseif sub == "overwrite" then
        needName(function() HA:SaveProfile(name, true) end)
    elseif sub == "export" then
        needName(function() HA:ExportProfile(name) end)
    elseif sub == "copy" or sub == "duplicate" then
        needName(function() HA:CopyProfile(SplitArrow(name)) end)
    elseif sub == "rename" then
        local old, new = SplitArrow(name)
        if old == "" or new == "" then HA:Print(L["HELP_PROFILE_RENAME"])
        else HA:RenameProfile(old, new) end
    else
        HA:LoadProfile(args)
    end
end

COMMANDS.profiles = function() HA:ListProfiles() end
COMMANDS.status   = function() HA:PrintStatus() end

COMMANDS.alpha = function(args)
    local L = HA.L
    if args == "" then HA:Print(L["HELP_ALPHA"]); return end
    local frameName, pctStr = strsplit(" ", args, 2)
    local pct = tonumber(strtrim(pctStr or ""))
    frameName = strtrim(frameName or "")
    if frameName ~= "" and pct then
        HA:SetFrameAlpha(frameName, math.max(0, math.min(100, pct)) / 100)
    else
        HA:Print(L["HELP_ALPHA"])
    end
end

COMMANDS.minimap = function() HA:ToggleMinimapButton() end
COMMANDS.button  = function() HA:ToggleFloatingButton() end
COMMANDS.hooks   = function() HA:PrintHookReport() end
COMMANDS.forever = function(args) HA:PrintClientReport(strlower(args) == "all") end
COMMANDS.undo    = function() HA:Undo() end
COMMANDS.peek    = function(args) HA:Peek(tonumber(args)) end
COMMANDS.focus   = function() HA:ToggleFocus() end

-- /hide doctor [copy]: diagnostic report for bug reports
COMMANDS.doctor  = function(args)
    if strlower(args) == "copy" then HA:ShowDoctorReport() else HA:PrintDoctorReport() end
end
COMMANDS.bug     = function() HA:ShowBugReport() end

COMMANDS.backup = function()
    if HA:CreateBackup("manual") then
        HA:Print(HA.L["BACKUP_CREATED"])
    else
        HA:FeedbackNoFramesHidden()
    end
end
COMMANDS.backups  = function() HA:ListBackups() end
COMMANDS.rollback = function(args) HA:RestoreBackup(tonumber(args) or 1) end
COMMANDS.redo    = function() HA:Redo() end
COMMANDS.picker  = function() HA:ToggleFramePicker() end
-- the picker straight in identifier mode: names every frame under the mouse
COMMANDS.id = function()
    if HA:IsFramePickerActive() then HA:DeactivateFramePicker() else HA:ActivateFramePicker(true) end
end
COMMANDS.debug   = function() HA:ToggleDebug() end

COMMANDS.preset = function(args)
    local L = HA.L
    if args == "" then
        HA:Print(GREEN .. (L["PRESETS_HEADER"] or "Presets") .. ":|r")
        for _, preset in ipairs(HA.PRESET_PROFILES) do
            HA:Print("  " .. GREEN .. "/hide preset " .. preset.id .. "|r - " .. HA:GetPresetLabel(preset))
        end
    elseif not HA:ApplyPreset(args) then
        HA:Print(L["ERROR_UNKNOWN_CMD"]:format("preset " .. args))
    end
end

COMMANDS.hideall = function(args)
    if args == "" then HA:Print(HA.L["HELP_HIDEALL"]) else HA:HideByPattern(args) end
end

-- Names accepted for the automatic-profile situations
local AUTO_CTX_ALIASES = {
    world = "world", outdoor = "world", open = "world",
    party = "party", dungeon = "party", dg = "party", instance = "party",
    raid = "raid",
    pvp = "pvp", bg = "pvp", battleground = "pvp",
    arena = "arena",
}

COMMANDS.auto = function(args)
    local L = HA.L
    if args == "" then
        HA:Print(GREEN .. L["AUTOPROFILE_HEADER"] .. "|r")
        for _, ctx in ipairs(HA.AUTO_PROFILE_CONTEXTS) do
            local name = HA:GetAutoProfile(ctx)
            HA:Print(("  %-14s %s"):format(L["AUTO_CTX_" .. strupper(ctx)] or ctx,
                name and ("|cffffffff" .. name .. "|r") or "|cff666670-|r"))
        end
        for _, spec in ipairs(HA:GetSpecList()) do
            local name = HA:GetSpecAutoProfile(spec.id)
            HA:Print(("  %-14s %s"):format(spec.name,
                name and ("|cffffffff" .. name .. "|r") or "|cff666670-|r"))
        end
        HA:Print("|cff888888" .. L["HELP_AUTO"] .. "|r")
        if HA:GetCurrentSpec() then HA:Print("|cff888888" .. L["HELP_AUTO_SPEC"] .. "|r") end
        return
    end

    local ctxWord, name = SplitFirst(args)

    -- /hide auto spec <profile|none>: the current specialization
    if ctxWord == "spec" then
        local specID, specName = HA:GetCurrentSpec()
        if not specID then HA:Print(L["AUTOPROFILE_NO_SPEC"]); return end
        local lowered = strlower(name)
        if name == "" or lowered == "none" or lowered == "off" or lowered == "-" then
            HA:SetSpecAutoProfile(specID, nil)
            HA:Print(L["AUTOPROFILE_CLEARED"]:format(specName))
        elseif HA:SetSpecAutoProfile(specID, name) then
            HA:Print(L["AUTOPROFILE_SET"]:format(specName, name))
            HA._lastAutoContext = nil
            HA:ApplyAutoProfile()
        end
        if HA.RefreshSettingsRows then HA:RefreshSettingsRows() end
        return
    end
    local ctx = AUTO_CTX_ALIASES[ctxWord]
    if not ctx then HA:Print(L["HELP_AUTO"]); return end

    local lowered = strlower(name)
    if name == "" or lowered == "none" or lowered == "off" or lowered == "-" then
        HA:SetAutoProfile(ctx, nil)
        HA:Print(L["AUTOPROFILE_CLEARED"]:format(L["AUTO_CTX_" .. strupper(ctx)] or ctx))
    elseif HA:SetAutoProfile(ctx, name) then
        HA:Print(L["AUTOPROFILE_SET"]:format(L["AUTO_CTX_" .. strupper(ctx)] or ctx, name))
        HA._lastAutoContext = nil              -- re-evaluate the current situation
        HA:ApplyAutoProfile()
    end
    if HA.RefreshSettingsRows then HA:RefreshSettingsRows() end
end

---------------------------------------------------------------------------
-- Dispatcher
---------------------------------------------------------------------------
SlashCmdList["HIDEANYTHING"] = function(msg)
    msg = msg and strtrim(msg) or ""
    local cmd, args = SplitFirst(msg)
    cmd = ALIASES[cmd] or cmd

    local handler = COMMANDS[cmd]
    if handler then
        handler(args)
    else
        HA:Print(HA.L["ERROR_UNKNOWN_CMD"]:format(cmd))
    end
end

---------------------------------------------------------------------------
-- Client report (/hide forever)
--
-- One place to see what this addon thinks it is running on, and whether the
-- client keeps saved variables across sessions (the WoW Forever beta writes
-- them but has been seen not to read them back). The login counter only goes
-- up when the previous session's file was actually loaded.
---------------------------------------------------------------------------
local REPORT_MISSING_LIMIT = 15

function HA:PrintClientReport(showAll)
    local L = self.L
    local version, _, _, toc = GetBuildInfo()
    local edName = self.EDITION_NAMES[self.edition] or tostring(self.edition)

    self:Print("|cff00cc66" .. L["CLIENT_REPORT_HEADER"] .. "|r")
    self:Print(L["CLIENT_REPORT_CLIENT"]:format(
        edName, tostring(version or "?"), tonumber(toc) or 0, tostring(WOW_PROJECT_ID or "?")))

    local sessions = (self.db and tonumber(self.db.sessions)) or 1
    self:Print(L["CLIENT_REPORT_SESSION"]:format(sessions))
    if sessions <= 1 then
        self:Print("|cffffcc00" .. L["CLIENT_REPORT_SESSION_HINT"] .. "|r")
    end

    local total, offered, missing = 0, 0, {}
    for _, entry in ipairs(self.FRAME_CATALOG) do
        if not entry.section then
            total = total + 1
            if self:IsEntryAvailable(entry) then
                offered = offered + 1
                -- only plain frames can be missing; CVars and textures have no global
                if entry.name and not self.EntryExistsInClient(entry) then
                    missing[#missing + 1] = entry.name
                end
            end
        end
    end
    self:Print(L["CLIENT_REPORT_CATALOG"]:format(offered, total))

    if #missing == 0 then
        self:Print(L["CLIENT_REPORT_NONE"])
        return
    end
    table.sort(missing)
    local shown = missing
    if not showAll and #missing > REPORT_MISSING_LIMIT then
        shown = {}
        for i = 1, REPORT_MISSING_LIMIT do shown[i] = missing[i] end
    end
    self:Print(L["CLIENT_REPORT_MISSING"]:format(#missing, table.concat(shown, ", ")))
    if #shown < #missing then
        self:Print(L["CLIENT_REPORT_MORE"]:format(#missing - #shown))
    end
end

---------------------------------------------------------------------------
-- Print help (grouped)
---------------------------------------------------------------------------
local HELP_GROUPS = {
    { "HELP_GROUP_BASIC",    { "HELP_TOGGLE", "HELP_HIDE", "HELP_SHOW", "HELP_TOGGLE_FRAME", "HELP_FIND",
                               "HELP_LIST", "HELP_SHOW_ALL", "HELP_PEEK", "HELP_FOCUS", "HELP_FAV", "HELP_TRACK", "HELP_MOUSEOVER", "HELP_UNDO", "HELP_REDO" } },
    { "HELP_GROUP_PICK",     { "HELP_PICKER", "HELP_ID", "HELP_HIDEALL", "HELP_ALPHA", "HELP_PRESET" } },
    { "HELP_GROUP_PROFILES", { "HELP_PROFILE", "HELP_PROFILE_MORE", "HELP_PROFILES", "HELP_AUTO",
                               "HELP_BACKUP", "HELP_ROLLBACK" } },
    { "HELP_GROUP_OTHER",    { "HELP_LOCK", "HELP_UNLOCK", "HELP_STATUS", "HELP_MINIMAP", "HELP_BUTTON",
                               "HELP_RESET", "HELP_FOREVER", "HELP_DOCTOR", "HELP_BUG", "HELP_DEBUG" } },
}

function HA:PrintHelp()
    local L = self.L
    self:Print(L["HELP_HEADER"])
    for _, group in ipairs(HELP_GROUPS) do
        self:Print("|cffffd100" .. (L[group[1]] or group[1]) .. "|r")
        for _, key in ipairs(group[2]) do
            if L[key] then self:Print("  " .. L[key]) end
        end
    end
end

---------------------------------------------------------------------------
-- Print status
---------------------------------------------------------------------------
local function CountKeys(t)
    local n = 0
    if t then for _ in pairs(t) do n = n + 1 end end
    return n
end

function HA:PrintStatus()
    local L = self.L
    local db = self.db
    self:Print(L["STATUS_HEADER"])
    self:Print(L["STATUS_HIDDEN_COUNT"]:format(self:GetHiddenCount()))

    -- Per-kind breakdown, only the kinds that are actually in use
    local parts = {}
    local function add(key, n) if n > 0 then parts[#parts + 1] = (L[key]):format(n) end end
    add("STATUS_KIND_COMBAT", CountKeys(db.combatHideFrames))
    add("STATUS_KIND_OOC",    CountKeys(db.oocHideFrames))
    add("STATUS_KIND_COND",   CountKeys(db.condHides))
    add("STATUS_KIND_ALPHA",  CountKeys(db.frameAlphas))
    add("STATUS_KIND_CVAR",   CountKeys(db.hiddenCVars))
    add("STATUS_KIND_TEX",    CountKeys(db.hiddenTextures))
    if #parts > 0 then
        self:Print("  |cff888888" .. table.concat(parts, "  |  ") .. "|r")
    end

    self:Print(self:GetSetting("locked") and L["STATUS_LOCKED"] or L["STATUS_UNLOCKED"])
    self:Print(L["STATUS_PROFILE"]:format(db.activeProfile or "none"))

    local autoCount = CountKeys(self:GetAutoMap())
    if autoCount > 0 then
        self:Print(L["STATUS_AUTO"]:format(autoCount, L["AUTO_CTX_" .. strupper(self:GetAutoProfileContext())] or ""))
    end

    local minimapOn = db.minimap and not db.minimap.hide
    self:Print(L["STATUS_MINIMAP"]:format(minimapOn and L["STATUS_ON"] or L["STATUS_OFF"]))

    if HA._debugMode then
        self:Print("|cffffcc00Debug mode|r: |cff00ff00ON|r")
    end
end

---------------------------------------------------------------------------
-- Keyboard shortcut handler (improvement #3)
-- Keybinds are fully customisable via settings (format "MOD-KEY")
-- Only active when not typing in an edit box
---------------------------------------------------------------------------

-- A shortcut is stored like a WoW key binding: "CTRL-Z", "ALT-CTRL-P",
-- "SHIFT-F1", "CTRL--" (the minus key) or a bare key ("F7").
-- Every modifier counts, and only the exact set fires it: Ctrl+Z does not
-- go off on Ctrl+Shift+Z, so the game keeps its own Shift binding.
-- (Before, only one modifier was understood: "CTRL-SHIFT-Z" was saved by
-- the settings page but never fired.)
-- Results are cached: this runs for every key press in the game.
local parsedKeybinds = {}
local MODIFIERS = { ALT = true, CTRL = true, SHIFT = true }

local function ParseKeybind(str)
    if type(str) ~= "string" or str == "" then return nil end
    local cached = parsedKeybinds[str]
    if cached == nil then
        local rest = str:upper()
        local mods = { ALT = false, CTRL = false, SHIFT = false }
        while true do
            local mod, tail = rest:match("^(%a+)%-(.+)$")
            if mod and MODIFIERS[mod] then
                mods[mod] = true
                rest = tail
            else
                break
            end
        end
        if rest == "" or MODIFIERS[rest] then
            cached = false                         -- a modifier alone is no shortcut
        else
            cached = { alt = mods.ALT, ctrl = mods.CTRL, shift = mods.SHIFT, key = rest }
        end
        parsedKeybinds[str] = cached
    end
    return cached or nil
end

-- The same shortcut written the way the game writes bindings
-- (ALT-CTRL-SHIFT-KEY), or "" for none / a modifier alone.
function HA:NormalizeKeybind(str)
    local b = ParseKeybind(str)
    if not b then return "" end
    return (b.alt and "ALT-" or "") .. (b.ctrl and "CTRL-" or "")
        .. (b.shift and "SHIFT-" or "") .. b.key
end

-- How a shortcut reads on screen: the game's own wording where it has one
-- ("Strg-Z" on a German client), else "CTRL+Z".
function HA:KeybindText(str)
    local norm = self:NormalizeKeybind(str)
    if norm == "" then return "" end
    if type(GetBindingText) == "function" then
        local ok, text = pcall(GetBindingText, norm)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    return (norm:gsub("(%u)%-", "%1+"))
end

-- Built once; the old handler rebuilt this table (with three closures) on
-- every single key press.
local KEYBINDS = {
    { setting = "keybindUndo",   method = "Undo",              label = "CFG_KEY_UNDO" },
    { setting = "keybindRedo",   method = "Redo",              label = "CFG_KEY_REDO" },
    { setting = "keybindPicker", method = "ToggleFramePicker", label = "CFG_KEY_PICKER" },
}
HA.KEYBINDS = KEYBINDS

-- What else the shortcut of one setting would take over, or nil:
--   "self", <name of our other shortcut on the same key> (only the first fires)
--   "game", <name of the WoW key binding it covers>     (ours takes the key)
function HA:GetKeybindConflict(settingKey)
    local norm = self:NormalizeKeybind(self:GetSetting(settingKey))
    if norm == "" then return nil end
    local L = self.L or {}
    for i = 1, #KEYBINDS do
        local other = KEYBINDS[i]
        if other.setting ~= settingKey
           and self:NormalizeKeybind(self:GetSetting(other.setting)) == norm then
            return "self", L[other.label] or other.label
        end
    end
    if type(GetBindingAction) == "function" then
        local ok, action = pcall(GetBindingAction, norm, true)
        if ok and type(action) == "string" and action ~= "" then
            local name = _G["BINDING_NAME_" .. action]
            return "game", (type(name) == "string" and name ~= "") and name or action
        end
    end
    return nil
end

local shortcutFrame = CreateFrame("Frame", "HideAnythingShortcuts", UIParent)
shortcutFrame:EnableKeyboard(true)
shortcutFrame:SetPropagateKeyboardInput(true)

-- Disable keyboard capture during combat to avoid protected-function taint
shortcutFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
shortcutFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
shortcutFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_DISABLED" then
        self:EnableKeyboard(false)
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:EnableKeyboard(true)
        self:SetPropagateKeyboardInput(true)
    end
end)

shortcutFrame:SetScript("OnKeyDown", function(self, key)
    -- Don't steal input from edit boxes / chat
    if GetCurrentKeyBoardFocus() then
        self:SetPropagateKeyboardInput(true)
        return
    end

    local upperKey = key:upper()
    local ctrl, shift, alt = IsControlKeyDown() and true or false,
                             IsShiftKeyDown() and true or false,
                             IsAltKeyDown() and true or false

    for i = 1, #KEYBINDS do
        local bind = KEYBINDS[i]
        local b = ParseKeybind(HA:GetSetting(bind.setting))
        if b and b.key == upperKey and b.ctrl == ctrl and b.shift == shift and b.alt == alt then
            self:SetPropagateKeyboardInput(false)
            HA[bind.method](HA)
            return
        end
    end

    self:SetPropagateKeyboardInput(true)
end)
