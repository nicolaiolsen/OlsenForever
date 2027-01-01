-- The offline reader accepts only these versioned records. Never serialize event
-- arguments, messages, player identifiers, stack frames or arbitrary Lua tables.
local addon, ns = ...
local Store = {}
ns.DiagnosticStore = Store

local MAX_EVENTS, MAX_RUNS, MAX_SESSIONS, MAX_BOOTS = 20000, 5, 10, 10
local history, boots, session, events, sequence, runID
local latest -- this session's login record, which SaveWindow adds to
local useful -- the session holds an event other than a settings change
local function Line(...)
    return table.concat({ "OF1", ... }, "|")
end
local function Ms(n)
    return ("%.3f"):format(n)
end

function Store.Open(clockName)
    local db = OlsenForeverDiagnosticsDB
    if type(db) ~= "table" or db.schema ~= 1 then
        db = { schema = 1, serial = 0, sessions = {} }
        OlsenForeverDiagnosticsDB = db
    end
    db.serial = db.serial + 1
    history = db.sessions
    if type(db.boots) ~= "table" then db.boots = {} end
    boots = db.boots
    session = {
        id = db.serial, started = GetServerTime(), clock = clockName,
        version = C_AddOns.GetAddOnMetadata(addon, "Version") or "unknown",
        runs = {}, dropped = 0,
    }
    events, sequence, runID, useful = {}, 0, 0, false
end

-- One small record per login or reload, kept apart from the event sessions so
-- quiet reloads stay visible without pushing out a useful recording.
-- B: session, server time, version, kind, clock, ms to PLAYER_LOGIN, ms to world.
-- L: session, module, ms from first file to ADDON_LOADED, ms of PLAYER_LOGIN work.
function Store.SaveBoot(boot)
    local function Opt(n) return n and Ms(n) or "" end
    local rows = { Line("B", session.id, session.started, session.version, boot.kind,
        session.clock, Opt(boot.login), Opt(boot.world)) }
    for _, code in ipairs(boot.order) do
        local m = boot.modules[code]
        local startup = (m.pending or 0) > 0 and "" or Ms(m.startup)
        rows[#rows + 1] = Line("L", session.id, code, Opt(m.files), startup)
    end
    boots[#boots + 1] = rows
    while #boots > MAX_BOOTS do table.remove(boots, 1) end
    latest = rows
end

local function Opt(n) return n and Ms(n) or "" end
local function Count(n) return n and ("%.0f"):format(n) or "" end

-- While profiling, the first seconds in the world, added to this session's login record.
-- A: state (Done, Cut, Off, Unavailable, Failed), seconds read, ms spent reading the
-- game's profiler, loaded addons left out because the reader cannot hold their names.
-- P: kind (total, own, other), addon, peak ms at start and end, then frames over
-- 1, 5, 10, 50, 100, 500 and 1000 ms in the window. Missing figures are empty.
-- T: second, then frames over 10, 50 and 100 ms for the whole game, then for all addons.
function Store.SaveWindow(state, seconds, cost, skipped, rows, timeline)
    if not latest or boots[#boots] ~= latest then return end -- cleared since login
    latest[#latest + 1] = Line("A", session.id, state, seconds, Ms(cost), skipped)
    for _, w in ipairs(rows or {}) do
        local c = w.counts
        latest[#latest + 1] = Line("P", session.id, w.kind, w.name, Opt(w.peakStart), Opt(w.peakStop),
            Count(c[1]), Count(c[2]), Count(c[3]), Count(c[4]), Count(c[5]), Count(c[6]), Count(c[7]))
    end
    for i, s in ipairs(timeline or {}) do
        latest[#latest + 1] = Line("T", session.id, i, Count(s[1]), Count(s[2]), Count(s[3]),
            Count(s[4]), Count(s[5]), Count(s[6]))
    end
end

function Store.Clear()
    wipe(boots)
    wipe(history)
    wipe(session.runs)
    wipe(events)
    sequence, session.dropped, useful = 0, 0, false
end

function Store.Status()
    return session.id, #events, math.max(0, sequence - MAX_EVENTS)
end

-- Preview Close without copying any events. An active profile is saved before Close.
-- A settings-only session with no run leaves all previous sessions intact.
function Store.Fill(profiling)
    local pending = profiling and 1 or 0
    local save = useful or #session.runs + pending > 0
    local current = save and #events or 0
    local kept, keptRuns = current, math.min(MAX_RUNS, #session.runs + pending)
    local saved, runs, lostSessions = 0, #session.runs, 0
    for i = #history, 1, -1 do
        local s = history[i]
        saved, runs = saved + #s.events, runs + #s.runs
        local before, beforeRuns = kept, keptRuns
        if #history - i + (save and 1 or 0) < MAX_SESSIONS then
            kept = math.min(MAX_EVENTS, kept + #s.events)
            keptRuns = math.min(MAX_RUNS, keptRuns + #s.runs)
        end
        if before == kept and beforeRuns == keptRuns then lostSessions = lostSessions + 1 end
    end
    return { saved = saved, sessions = #history, current = #events, runs = runs,
        retained = kept, incoming = current, lost = saved + current - kept,
        lostRuns = runs + pending - keptRuns, lostSessions = lostSessions,
        maxEvents = MAX_EVENTS, maxRuns = MAX_RUNS, maxSessions = MAX_SESSIONS }
end

function Store.Append(at, level, module, name, span, duration, value, outcome)
    if span and span.async and (duration or outcome == "Start") then module = module .. "Wait" end
    -- Lua's default number conversion can round large integer auction IDs.
    if value and value % 1 == 0 then value = ("%.0f"):format(value) end
    -- If formatting fails, the last good ring and its cursor still agree.
    events[sequence % MAX_EVENTS + 1] = Line("E", session.id, sequence + 1, Ms(at),
        level, module, name, span and span.trace or 0, span and span.id or 0,
        span and span.parent or 0, duration and Ms(duration) or "", value or "", outcome or "")
    sequence = sequence + 1
    if module ~= "Diagnostics" then useful = true end
end

function Store.SaveRun(run, elapsed, status)
    local id = runID + 1
    local rows = { Line("R", session.id, id, Ms(run.start), Ms(elapsed), status,
        run.filter, run.level, run.tracing and 1 or 0) }
    for module, metrics in pairs(run.metrics) do
        for name, m in pairs(metrics) do
            rows[#rows + 1] = Line("M", session.id, id, module, name, m.calls,
                Ms(m.total), Ms(m.min), Ms(m.max), Ms(m.self), m.slow)
        end
    end
    for module, counters in pairs(run.counters) do
        for name, count in pairs(counters) do
            rows[#rows + 1] = Line("C", session.id, id, module, name, count)
        end
    end
    -- The game's profiler. V: state (on, off, unavailable, failed) and seconds sampled.
    -- W: kind (own, total, other), addon, samples, mean and max recent average ms per
    -- frame, peak ms at start and stop, then frames over 1, 5, 10, 50, 100, 500 and
    -- 1000 ms during the run. Missing figures are empty.
    if run.wowState then
        rows[#rows + 1] = Line("V", session.id, id, run.wowState, run.wowSamples or 0)
    end
    local function Opt(n) return n and Ms(n) or "" end
    local function Count(n) return n and ("%.0f"):format(n) or "" end
    for _, w in ipairs(run.wowRows or {}) do
        local c = w.counts
        rows[#rows + 1] = Line("W", session.id, id, w.kind, w.name, w.samples, Opt(w.mean), Opt(w.max),
            Opt(w.peakStart), Opt(w.peakStop), Count(c[1]), Count(c[2]), Count(c[3]), Count(c[4]),
            Count(c[5]), Count(c[6]), Count(c[7]))
    end
    local runs = session.runs
    runs[#runs + 1] = rows
    if #runs > MAX_RUNS then table.remove(runs, 1) end
    runID = id
    return runID
end

-- Compact the ring once on logout/reload. Keep the newest records across sessions.
-- A session with only settings changes is not kept, so it cannot push out a capture.
function Store.Close()
    if not session or (not useful and #session.runs == 0) then return end
    session.events = {}
    session.dropped = sequence - #events
    for i = session.dropped + 1, sequence do
        session.events[#session.events + 1] = events[(i - 1) % MAX_EVENTS + 1]
    end
    session.header = Line("S", session.id, session.started, session.version, session.clock, session.dropped)
    table.insert(history, session)
    while #history > MAX_SESSIONS do table.remove(history, 1) end
    local left, runs = MAX_EVENTS, MAX_RUNS
    for i = #history, 1, -1 do
        local s = history[i]
        if #s.events > left then
            local tail = {}
            for j = #s.events - left + 1, #s.events do tail[#tail + 1] = s.events[j] end
            local dropped = s.dropped + #s.events - left
            s.header = Line("S", s.id, s.started, s.version, s.clock, dropped)
            s.events, s.dropped = tail, dropped
        end
        left = left - #s.events
        while #s.runs > runs do table.remove(s.runs, 1) end
        runs = runs - #s.runs
        if #s.events == 0 and #s.runs == 0 then table.remove(history, i) end
    end
end
