-- Run from AddOns with Lua 5.1. No game data or account files are read.
-- Loads the real recorder (Storage and Core) and checks what the module filter keeps: warnings
-- and errors are recorded whatever the filter, everything else only for the chosen modules, and
-- the logging level still sets how much is kept.
local frames = {}
local function noop() end
function GetTimePreciseSec() return 100 end
function GetTime() return 100 end
function GetServerTime() return 1767000000 end
function wipe(a) for k in pairs(a) do a[k] = nil end return a end
function tContains(a, x) for _, v in ipairs(a) do if v == x then return true end end end
print = noop
function CreateFrame()
    local f = { events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:SetScript(_, h) self.handler = h end
    frames[#frames + 1] = f
    return f
end
local function fire(event, ...)
    for _, f in ipairs(frames) do if f.events[event] and f.handler then f.handler(f, event, ...) end end
end
C_Timer = { NewTicker = function() return { Cancel = noop } end, After = noop }
C_AddOns = { GetAddOnMetadata = function() return "1.0.0" end, GetNumAddOns = function() return 0 end,
    IsAddOnLoaded = function() return false end }

local D
local function boot()
    frames, OlsenForever = {}, nil
    OlsenForeverDB, OlsenForeverDiagnosticsDB = {}, nil
    local ns = {}
    for _, file in ipairs({ "Storage", "Core" }) do
        assert(loadfile("OlsenForever/Diagnostics/" .. file .. ".lua"))("OlsenForever", ns)
    end
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", false, true)
    OlsenForeverDB.devMode = true
    D = OlsenForever.Diagnostics
end

local function split(r)
    local f = {}
    for x in (r .. "|"):gmatch("([^|]*)|") do f[#f + 1] = x end
    return f
end
-- The names recorded in this session, apart from the recorder's own settings notes.
local function recorded()
    local session = OlsenForeverDiagnosticsDB.sessions[#OlsenForeverDiagnosticsDB.sessions]
    local seen = {}
    for _, row in ipairs(session.events) do
        local f = split(row)
        if f[7] ~= "Diagnostics" then seen[f[8]] = true end
    end
    return seen
end
local function emit()
    D.Event("error", "Mail", "ErrorFromMail")
    D.Event("warning", "Auction", "WarningFromAuction")
    D.Event("warning", "Enchants", "WarningFromEnchants")
    D.Event("info", "Auction", "InfoFromAuction")
    D.Event("info", "Enchants", "InfoFromEnchants")
    D.Event("debug", "Enchants", "DebugFromEnchants")
end

-- A fresh recorder at a level and filter, with the same events emitted, then saved as at logout.
local function capture(level, filter)
    boot()
    OlsenForeverDB.logLevel = level
    D.options.module = filter
    D.Configure()
    emit()
    fire("PLAYER_LOGOUT")
    return recorded()
end

-- Info level, filtered to Enchants.
local seen = capture("info", "Enchants")
assert(seen.WarningFromAuction and seen.ErrorFromMail, "warnings and errors ignore the filter")
assert(seen.WarningFromEnchants and seen.InfoFromEnchants, "the chosen module is recorded")
assert(not seen.InfoFromAuction, "info from another module stays out")
assert(not seen.DebugFromEnchants, "the level still applies")

-- Error level, filtered to Enchants: errors only.
seen = capture("error", "Enchants")
assert(seen.ErrorFromMail and not seen.WarningFromAuction and not seen.WarningFromEnchants, "the level still sets how much is kept")

-- No filter: everything up to the level.
seen = capture("info", "")
assert(seen.InfoFromAuction and seen.InfoFromEnchants and seen.WarningFromAuction and not seen.DebugFromEnchants)
return "Diagnostics filter checks passed"
