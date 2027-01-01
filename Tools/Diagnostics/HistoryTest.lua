-- Run from AddOns with Lua 5.1. No game data or account files are read.
local ns = {}
OlsenForeverDiagnosticsDB = nil
C_AddOns = { GetAddOnMetadata = function() return "test" end }
function GetServerTime() return 1 end
assert(loadfile("OlsenForever/Diagnostics/Storage.lua"))("OlsenForever", ns)
local store = ns.DiagnosticStore
local run = { start = 0, filter = "All", level = "warning", metrics = {}, counters = {} }

local function capture(n, module)
    store.Open("test")
    for i = 1, n do store.Append(i, "info", module or "Enchants", "test") end
end

local function check(retained, lost, incoming, profiling)
    local f = store.Fill(profiling)
    assert(f.retained == retained and f.lost == lost and f.incoming == incoming)
    if profiling then store.SaveRun(run, 1, "Continued") end
    store.Close()
    local events, runs = 0, 0
    for _, s in ipairs(OlsenForeverDiagnosticsDB.sessions) do
        events, runs = events + #s.events, runs + #s.runs
    end
    assert(events == retained and runs == f.runs + (profiling and 1 or 0) - f.lostRuns)
end

capture(15000)
check(15000, 0, 15000)
for i = 1, 9 do
    capture(100)
    check(15000 + i * 100, 0, 100)
end
assert(#OlsenForeverDiagnosticsDB.sessions == 10)
capture(2, "Diagnostics")
assert(store.Fill().lostSessions == 0)
check(15900, 0, 0)
capture(100)
assert(store.Fill().lostSessions == 1)
check(1000, 15000, 100)
assert(#OlsenForeverDiagnosticsDB.sessions == 10 and OlsenForeverDiagnosticsDB.sessions[1].id == 2)
capture(2, "Diagnostics")
check(902, 100, 2, true)
capture(19950)
check(20000, 852, 19950)
capture(20001)
local _, _, overwritten = store.Status()
assert(overwritten == 1)
check(20000, 20000, 20000)
capture(0)
for i = 1, 5 do store.SaveRun(run, i, "Stopped") end
-- One older run and the first of this session's five runs will be lost.
assert(store.Fill(true).lostRuns == 2)
check(20000, 0, 0, true)
return "History forecast checks passed"
