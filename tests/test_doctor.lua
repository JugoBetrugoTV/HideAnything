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

-- A frame that records every call made on it
local function MakeFrame(name, isBar)
    local f = { _name = name, _alpha = 1, _shown = true, _mouse = true, calls = {} }
    local function rec(what) f.calls[#f.calls + 1] = what end
    local mt = {}
    function f.Show(self) rec("Show") self._shown = true end
    function f.Hide(self) rec("Hide") self._shown = false end
    function f.SetShown(self, v) rec("SetShown") self._shown = v end
    function f.IsShown(self) return self._shown end
    function f.SetAlpha(self, a) rec("SetAlpha:" .. a) self._alpha = a end
    function f.GetAlpha(self) return self._alpha end
    function f.EnableMouse(self, v) rec("EnableMouse:" .. tostring(v)) self._mouse = v end
    function f.IsMouseEnabled(self) return self._mouse end
    function f.IsObjectType() return true end
    function f.GetName(self) return self._name end
    function f.IsForbidden() return false end
    function f.IsProtected() return true end
    function f.HookScript(self) rec("HookScript") end
    if isBar then function f.SetShownBase() end end
    return f
end
local function count(f, what) local n = 0 for _, c in ipairs(f.calls) do if c == what or c:find("^" .. what) then n = n + 1 end end return n end

env.StanceBar = MakeFrame("StanceBar", true)
local b1, b2 = MakeFrame("StanceButton1", false), MakeFrame("StanceButton2", false)
env.StanceBar.actionButtons = { b1, b2 }
env.PlainFrame = MakeFrame("PlainFrame", false)

env.CreateFrame = function()
    local o = { _scripts = {} }
    function o.SetScript(self, n, fn) self._scripts[n] = fn end
    return setmetatable(o, { __index = function() return function() return o end end })
end
local function keeper() return HA._alphaDriver and HA._alphaDriver._scripts.OnUpdate end

for _, f in ipairs({ "Locales.lua", "Config.lua", "CatalogExtra.lua", "Feedback.lua", "Core.lua", "Profiles.lua", "Backups.lua", "SlashCommands.lua", "Doctor.lua" }) do
    local ok, err = load(f, HA)
    if not ok then print("LOAD ERROR " .. f .. ": " .. tostring(err)) end
end
env.HideAnythingDB = nil
HA:InitDB()
HA.RefreshFrameList = nil
HA.db.settings.chatEnabled = false

local function ReportText(lines) return table.concat(lines, "\n") end
env.IsAddOnLoaded = function(name) return name == "ElvUI" or name == "Bartender4" end
env.GetCVar = function(name) if name == "taintLog" then return "0" end return "1" end
HA.RefreshFrameList = nil
HA.db.settings.chatEnabled = false
for _, e in ipairs(HA.FRAME_CATALOG) do
    local k = e.name or e.cvar or e.texture or e.group
    if k then HA._catalogIndex[k] = e end
end

-- a bar (alpha only), an ordinary frame, and a name that does not exist
env.StanceBar = MakeFrame("StanceBar", true)
env.StanceBar.actionButtons = {}
env.PlainFrame = MakeFrame("PlainFrame", false)
HA:HideFrame("StanceBar")
HA:HideFrame("PlainFrame")
HA.db.hiddenFrames.GhostFrameThatIsNotThere = true

local report = HA:BuildDoctorReport()
local text = ReportText(report)
check("report has a header", report[1] == "== Hide Anything doctor ==")
check("report names the addon version and client", text:find("Addon " .. tostring(HA.version), 1, true) and text:find("client", 1, true) and text:find("toc 16001", 1, true))
check("report counts hidden things", text:find("Hidden: 3 frames", 1, true))
check("bar is described as alpha only", text:find("StanceBar - alpha only", 1, true))
check("alpha-hidden bar shows its mouse state", text:find("mouse off", 1, true))
check("ordinary frame is described with its hook", text:find("PlainFrame - ", 1, true) and not text:find("PlainFrame - alpha only", 1, true))
check("missing frame is flagged", text:find("GhostFrameThatIsNotThere - ", 1, true) and text:find("NOT FOUND", 1, true))
check("missing frames get a note", text:find("do not exist in this client", 1, true))
check("other frame managers are listed", text:find("ElvUI", 1, true) and text:find("Bartender4", 1, true))
check("conflict note shown", text:find("Another addon that manages frames is loaded", 1, true))
check("taint log hint when off", text:find("Taint log: off", 1, true))

-- a hidden frame that is visible anyway is called out
env.PlainFrame._shown = true
env.PlainFrame._alpha = 1
text = ReportText(HA:BuildDoctorReport())
check("visible-but-hidden frame is reported", text:find("visible right now: PlainFrame", 1, true))

-- mouseover mode explains itself and does not raise the visible alarm
HA.db.settings.mouseoverReveal = true
text = ReportText(HA:BuildDoctorReport())
check("mouseover mode note", text:find("Mouseover reveal is ON", 1, true))
check("no visible alarm in mouseover mode", not text:find("visible right now", 1, true))
HA.db.settings.mouseoverReveal = false

-- taint log on
env.GetCVar = function(name) if name == "taintLog" then return "2" end return "1" end
text = ReportText(HA:BuildDoctorReport())
check("taint log level shown when on", text:find("Taint log: on (level 2)", 1, true))

-- long lists are cut
for i = 1, 50 do HA.db.hiddenFrames["BulkFrame" .. i] = true end
report = HA:BuildDoctorReport()
text = ReportText(report)
check("long frame lists are truncated", text:find("... and 13 more", 1, true))
check("report stays a reasonable size", #report < 70)
for i = 1, 50 do HA.db.hiddenFrames["BulkFrame" .. i] = nil end

-- no saved data: still a report, never an error
local saved = HA.db
HA.db = nil
local okNoDb, linesNoDb = pcall(function() return HA:BuildDoctorReport() end)
check("works without saved data", okNoDb and ReportText(linesNoDb):find("NOT LOADED", 1, true))
HA.db = saved

-- state flags
HA._peeking = true
text = ReportText(HA:BuildDoctorReport())
check("peek shows in state and notes", text:find("peeking yes", 1, true) and text:find("A peek is running", 1, true))
HA._peeking = false

-- slash commands
local chat = {}
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
local function sl(msg) for i = #chat, 1, -1 do chat[i] = nil end env.SlashCmdList["HIDEANYTHING"](msg) return table.concat(chat, "\n") end
local out = sl("doctor")
check("/hide doctor prints the report", out:find("Hide Anything doctor", 1, true) and out:find("Hidden frames:", 1, true))
local shownText, shownTitle
HA.ShowExportDialog = function(self, data, title) shownText, shownTitle = data, title end
sl("doctor copy")
check("/hide doctor copy opens the copy window with a title", shownText and shownText:find("== Hide Anything doctor ==", 1, true) and shownTitle == "Hide Anything doctor")
check("copy text is plain (no colour codes)", not shownText:find("|c", 1, true))
check("help lists the command", sl("help"):find("hide doctor", 1, true))
print(("DONE12: %d passed, %d failed"):format(passes, failures))

-- /hide bug: where to report, then the doctor report
for key, url in pairs(HA.LINKS) do
    check("link " .. key .. " is https", type(url) == "string" and url:find("^https://") ~= nil)
end
local bugText = HA:BuildBugReportText()
check("bug text has the issue link", bugText:find(HA.LINKS.issues, 1, true) ~= nil)
check("bug text has the Wago link", bugText:find(HA.LINKS.wago, 1, true) ~= nil)
check("bug text ends with the doctor report", bugText:find("== Hide Anything doctor ==", 1, true) ~= nil
    and bugText:find(HA.LINKS.issues, 1, true) < bugText:find("== Hide Anything doctor ==", 1, true))
shownText, shownTitle = nil, nil
sl("bug")
check("/hide bug opens the copy window", shownText == bugText and shownTitle == HA.L["BUG_TITLE"])
shownText = nil
sl("report")
check("/hide report does the same", shownText == bugText)
check("help lists /hide bug", sl("help"):find("hide bug", 1, true) ~= nil)

-- spec line only where a spec is active
check("no spec line without the API", not ReportText(HA:BuildDoctorReport()):find("Spec:", 1, true))
env.GetSpecialization = function() return 1 end
env.GetSpecializationInfo = function() return 62, "Arcane", "", 1 end
check("spec line with the active spec", ReportText(HA:BuildDoctorReport()):find("Spec: Arcane (62) | spec profile: none", 1, true) ~= nil)
env.GetSpecialization, env.GetSpecializationInfo = nil, nil
print(("DONE13: %d passed, %d failed"):format(passes, failures))
