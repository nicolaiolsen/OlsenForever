-- Run from AddOns with Lua 5.1. No game data or account files are read.
-- Loads the real recorder (Storage, Core and WoWProfiler) with a mocked game profiler and
-- checks the first seconds in the world: read only while profiling, added to the login
-- record, cut short by a reload, "Off" without the game's profiler, and readable offline.
local frames, tickers = {}, {}
local function noop() end
local clock = 100
function GetTimePreciseSec() return clock end
function GetTime() return clock end
function GetServerTime() return 1767000000 end
function wipe(a) for k in pairs(a) do a[k] = nil end return a end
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
C_Timer = { After = noop, NewTicker = function(interval, fn, iterations)
    local t = { fn = fn, iterations = iterations }
    function t:Cancel() self.cancelled = true end
    tickers[#tickers + 1] = t
    return t
end }

-- Addons as the game lists them. "!BugGrabber" cannot be stored; "Off" is not loaded.
local ADDONS = { "OlsenForever", "OlsenForeverSnackBar", "!BugGrabber", "Questie", "Quiet", "Off" }
for i = 1, 11 do ADDONS[#ADDONS + 1] = "Busy" .. i end
C_AddOns = { GetAddOnMetadata = function() return "1.0.0" end, GetNumAddOns = function() return #ADDONS end,
    GetAddOnInfo = function(i) return ADDONS[i] end,
    IsAddOnLoaded = function(x) return x ~= "Off" and x ~= 6 end }

local NAMES = { "SessionAverageTime", "RecentAverageTime", "EncounterAverageTime", "LastTime", "PeakTime",
    "CountTimeOver1Ms", "CountTimeOver5Ms", "CountTimeOver10Ms", "CountTimeOver50Ms",
    "CountTimeOver100Ms", "CountTimeOver500Ms", "CountTimeOver1000Ms" }
Enum = { AddOnProfilerMetric = {} }
local M = Enum.AddOnProfilerMetric
for i, name in ipairs(NAMES) do M[name] = i end
local metrics, enabled = {}, true
local function get(name, metric) return metrics[name] and metrics[name][metric] or 0 end
local function add(name, metric, n)
    metrics[name] = metrics[name] or {}
    metrics[name][metric] = get(name, metric) + n
end
C_AddOnProfiler = { IsEnabled = function() return enabled end,
    GetAddOnMetric = function(name, metric) return get(name, metric) end,
    GetOverallMetric = function(metric) return get("AllAddOns", metric) end,
    GetApplicationMetric = function(metric) return get("WholeGame", metric) end }

local function split(r)
    local f = {}
    for x in (r .. "|"):gmatch("([^|]*)|") do f[#f + 1] = x end
    return f
end
-- The window's rows in the latest login record, by record type.
local function saved()
    local boots = OlsenForeverDiagnosticsDB.boots
    local rows = { A = {}, P = {}, T = {} }
    for _, row in ipairs(boots[#boots]) do
        -- The offline reader accepts only these characters and lengths.
        assert(#row <= 516 and row:match("^OF1|[%w_.|+-]+$"), "readable offline: " .. row)
        local f = split(row)
        if rows[f[2]] then rows[f[2]][#rows[f[2]] + 1] = f end
    end
    return rows
end
local function byName(rows)
    local map = {}
    for _, f in ipairs(rows.P) do map[f[5]] = f end
    return map
end
local function window()
    for i = #tickers, 1, -1 do if tickers[i].iterations == 10 then return tickers[i] end end
end

-- A login or reload with the recorder's saved settings. Each load is a new UI session.
local function boot(profiling, db)
    frames, tickers, OlsenForever = {}, {}, nil
    OlsenForeverDB = { devMode = true, logLevel = "warning", diagnostics = { profiling = profiling } }
    OlsenForeverDiagnosticsDB = db
    local ns = {}
    for _, file in ipairs({ "Storage", "Core", "WoWProfiler" }) do
        assert(loadfile("OlsenForever/Diagnostics/" .. file .. ".lua"))("OlsenForever", ns)
    end
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", false, true)
end

-- 1. A full window while profiling.
metrics = {}
add("Questie", M.PeakTime, 400)
add("WholeGame", M.PeakTime, 900)
boot(true)
local t = window()
assert(t, "the window starts at the first PLAYER_ENTERING_WORLD while profiling")
for second = 1, 10 do
    clock = clock + 1
    if second <= 2 then
        add("Questie", M.CountTimeOver50Ms, 2); add("Questie", M.CountTimeOver10Ms, 2)
        add("Questie", M.CountTimeOver5Ms, 2); add("Questie", M.CountTimeOver1Ms, 2)
        add("AllAddOns", M.CountTimeOver50Ms, 2); add("AllAddOns", M.CountTimeOver10Ms, 2)
        add("WholeGame", M.CountTimeOver50Ms, 3); add("WholeGame", M.CountTimeOver10Ms, 3)
    end
    if second == 2 then add("Questie", M.PeakTime, 200) end -- worst frame 600 ms, in the window
    add("OlsenForeverSnackBar", M.CountTimeOver1Ms, 1)
    for i = 1, 11 do add("Busy" .. i, M.CountTimeOver5Ms, i) end
    t.fn()
end
local rows = saved()
assert(#rows.A == 1, "one window record")
local a = rows.A[1]
assert(a[4] == "Done" and a[5] == "10", "a full window is Done after ten seconds")
assert(tonumber(a[6]) >= 0 and a[7] == "1", "its reading cost and the one addon left out by name")
assert(#rows.T == 10, "one timeline row a second")
local first, third = rows.T[1], rows.T[3]
assert(first[4] == "1" and first[5] == "3" and first[6] == "3" and first[7] == "0", "game: over 10 and 50 ms in second 1")
assert(first[8] == "2" and first[9] == "2", "all addons in second 1")
assert(third[5] == "0" and third[9] == "0", "nothing slow in second 3")
local p = byName(rows)
assert(p.WholeGame and p.WholeGame[4] == "total" and p.WholeGame[11] == "6", "whole game: 6 frames over 50 ms")
assert(p.AllAddOns and p.AllAddOns[11] == "4", "all addons: 4 frames over 50 ms")
assert(p.OlsenForever and p.OlsenForever[4] == "own", "our addons are always kept, even when quiet")
assert(p.OlsenForeverSnackBar and p.OlsenForeverSnackBar[8] == "10", "own frames over 1 ms")
local q = p.Questie
assert(q and q[4] == "other" and q[11] == "4" and q[6] == "400.000" and q[7] == "600.000", "Questie: slow frames and its peak rose")
assert(not p.Quiet and not p.Off and not p["!BugGrabber"], "quiet, unloaded and unstorable addons are left out")
local others = {}
for _, f in ipairs(rows.P) do if f[4] == "other" then others[#others + 1] = f[5] end end
assert(#others == 10, "ten other addons at most")
assert(others[1] == "Questie" and others[2] == "Busy11" and others[10] == "Busy3", "the slowest first")
assert(not p.Busy1 and not p.Busy2, "the quietest are dropped")

-- 2. A reload three seconds in cuts the window short, and the record still saves.
boot(true)
t = window()
for _ = 1, 3 do clock = clock + 1; t.fn() end
fire("PLAYER_LOGOUT")
rows = saved()
assert(#rows.A == 1 and rows.A[1][4] == "Cut" and rows.A[1][5] == "3", "cut short after three seconds")
assert(#rows.T == 3 and #rows.P > 0, "what was read is kept")
assert(t.cancelled, "the timer stops")

-- 3. Stopping profiling cuts it too. Later ticks change nothing.
boot(true)
t = window()
clock = clock + 1; t.fn()
OlsenForever.Diagnostics.Stop()
t.fn()
rows = saved()
assert(rows.A[1][4] == "Cut" and rows.A[1][5] == "1", "stopping profiling ends the window")

-- 4. Without profiling nothing is read or added.
boot(nil)
assert(not window(), "no window without profiling")
rows = saved()
assert(#rows.A == 0 and #rows.P == 0 and #rows.T == 0, "the login record has no window")

-- 5. With the game's profiler off the record says so.
enabled = false
boot(true)
assert(not window(), "nothing to read")
rows = saved()
assert(#rows.A == 1 and rows.A[1][4] == "Off" and rows.A[1][5] == "0", "Off, with no figures")
enabled = true

-- 6. Clearing the history during the window stops it and saves nothing.
boot(true)
t = window()
OlsenForever.Diagnostics.Clear()
assert(t.cancelled, "the timer stops")
t.fn()
fire("PLAYER_LOGOUT")
assert(#OlsenForeverDiagnosticsDB.boots == 0, "the cleared history stays empty")

return "Reload window checks passed"
