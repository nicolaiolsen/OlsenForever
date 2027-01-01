-- Shared instrumentation. Names are fixed developer labels, never player input.
-- Synchronous spans nest on the current stack. Requests retain an explicit span
-- across frames and do not charge server latency to the submitting function.
local _, ns = ...
local Store = ns.DiagnosticStore
local D = { levels = { "off", "error", "warning", "info", "debug", "trace" },
    -- Module filter choices. A filter is "All" or these codes joined by "+".
    modules = { "Auction", "Mail", "Consumables", "Enchants", "SnackBar", "BuffBack", "WorldBuffs", "EditMode", "BagButtons", "Mage", "Enchanter" } }
-- The recorder loads first, so startup timing begins before the rest of the suite.
OlsenForever = OlsenForever or {}
OlsenForever.Diagnostics = D
local rank = {}
for i, level in ipairs(D.levels) do rank[level] = i end

local clock, clockName, origin, opened, active, run, nextID, current, generation
local window -- the first seconds in the world, read while profiling (see StartWindow)
local threshold, tracing, filter, chosen = 0, false, "All", {}

clockName, clock = "GetTimePreciseSec", GetTimePreciseSec
if not clock then
    if debugprofilestop then
        clockName = "debugprofilestop"
        -- Another addon may reset the shared stopwatch between reads.
        local last, offset = 0, 0
        clock = function()
            local sample = debugprofilestop()
            if sample < last then offset = offset + last end
            last = sample
            return (offset + sample) / 1000
        end
    else
        clockName, clock = "GetTime", GetTime
    end
end
origin = clock()

-- Startup is recorded on every login and reload, whatever the log level. Module
-- names are short codes: OlsenForeverSnackBar is SnackBar, OlsenForever is Core.
-- files: first file to ADDON_LOADED. startup: the module's PLAYER_LOGIN work.
local boot = { modules = {}, order = {} }
local function Code(addon)
    local code = type(addon) == "string" and addon:match("^OlsenForever(%w*)$")
    if code then return code == "" and "Core" or code end
end
local function Module(code)
    local m = boot.modules[code]
    if not m then
        m = { startup = 0 }
        boot.modules[code] = m
        boot.order[#boot.order + 1] = code
    end
    return m
end
local function Now()
    return (clock() - origin) * 1000
end
Module("Core").start = 0

-- Call as OlsenForever.Diagnostics.Load(...) on the first line of a module's first file.
function D.Load(addon)
    local code = Code(addon)
    if code and not boot.saved then pcall(function() Module(code).start = Now() end) end
end
-- Wrap a module's PLAYER_LOGIN work: local t = D.Startup("SnackBar") ... D.Ready("SnackBar", t)
-- A module whose login code errors before Ready is saved with no startup time.
function D.Startup(code)
    if boot.saved then return end
    pcall(function()
        local m = Module(code)
        m.pending = (m.pending or 0) + 1
    end)
    return Now()
end
function D.Ready(code, started)
    if started and not boot.saved then
        pcall(function()
            local m = Module(code)
            m.startup = m.startup + math.max(0, Now() - started)
            m.pending = (m.pending or 1) - 1
        end)
    end
end
local function Selected(module)
    return filter == "All" or chosen[module] == true
end

-- Keeps known module codes, in menu order. Nothing chosen means All.
function D.Filter(text)
    local picked, list = {}, {}
    for code in tostring(text or ""):gmatch("[^+]+") do picked[code] = true end
    for _, code in ipairs(D.modules) do
        if picked[code] then list[#list + 1] = code end
    end
    return #list > 0 and table.concat(list, "+") or "All"
end

-- A Lua error can interrupt a synchronous scope. Never inherit it next frame.
local function Current()
    if current and current.frame ~= GetTime() then current = nil end
    return current
end

-- The game profiler reader is optional. If its file failed to load, carry on without it.
local function WoW(name, ...)
    local W = ns.WoWProfiler
    if W and W[name] then return pcall(W[name], ...) end
    return false
end

local function Stop(status)
    local finished = run
    run = nil
    local elapsed = Now() - finished.start
    -- The game's profiler is read last. A fault there leaves only its figures out.
    if finished.wow then
        local ok, rows, samples = WoW("Finish", finished.wow)
        if ok then finished.wowRows, finished.wowSamples = rows, samples
        else finished.wowState = "failed" end
    end
    return Store.SaveRun(finished, elapsed, status)
end

-- A recorder fault must never prevent an auction action or swallow an addon error.
-- Protect only the instrumentation, never the game or module calls being measured.
local function Safe(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
    active, tracing, current, threshold = false, false, nil, 0
    WoW("Cancel")
    if window and window.ticker then pcall(window.ticker.Cancel, window.ticker) end
    window = nil
    if run then pcall(Stop, "Failed") end
    if not D.failed then
        D.failed = true
        pcall(print, "Olsen Forever: Diagnostics stopped after a recorder error. Some data may be missing.")
    end
end

-- While profiling, the first WINDOW seconds after a login or reload: which addons slow
-- that moment down. It starts once the login record is saved and is added to it. A reload,
-- logout or the end of profiling cuts it short. A fault leaves only these figures out.
local WINDOW = 10
local function EndWindow(state)
    local open = window
    window = nil
    if not open then return end
    if open.ticker then pcall(open.ticker.Cancel, open.ticker) end
    local at = Now()
    local ok, rows = WoW("WindowFinish", open.w)
    open.cost = open.cost + Now() - at
    if not ok then state, rows = "Failed", nil end
    Store.SaveWindow(state, #open.w.seconds, open.cost, open.w.skipped, rows, open.w.seconds)
end
local function TickWindow(w)
    if not window or window.w ~= w then return end
    local at = Now()
    local ok = WoW("WindowTick", w)
    window.cost = window.cost + Now() - at
    window.ticks = window.ticks + 1
    if not ok then EndWindow("Failed")
    elseif window.ticks >= WINDOW then EndWindow("Done") end
end
local function StartWindow()
    local at = Now()
    local ok, w, reason = WoW("WindowStart")
    if not (ok and w) then
        Store.SaveWindow(ok and reason or "Failed", 0, Now() - at, 0)
        return
    end
    window = { w = w, cost = Now() - at, ticks = 0 }
    window.ticker = C_Timer.NewTicker(1, function() Safe(TickWindow, w) end, WINDOW)
end

local function Configure()
    local level = OlsenForeverDB.logLevel
    threshold = rank[level] or rank.warning
    -- The trace level is the one that records timed steps.
    tracing = threshold >= rank.trace
    filter = D.Filter(D.options.module)
    D.options.module = filter
    chosen = {}
    for code in filter:gmatch("[^+]+") do chosen[code] = true end
    D.level = D.levels[threshold]
end
function D.Configure()
    if not active then return end
    if run then
        if OlsenForeverDB.logLevel ~= run.level or D.Filter(D.options.module) ~= run.filter then
            print("Olsen Forever: Stop profiling before changing recording settings.")
        end
        OlsenForeverDB.logLevel, D.options.module = run.level, run.filter
        return
    end
    local level, module = D.level, filter
    Configure()
    if D.level ~= level then D.Setting("LogLevel", D.level) end
    if filter ~= module then D.Setting("ModuleFilter", filter) end
end

-- Recording changes are kept whatever the level or filter, so a capture
-- shows which settings were in effect for each part of it.
local function Note(name, outcome, value)
    Store.Append(Now(), "info", "Diagnostics", name, nil, nil, value, outcome)
end
function D.Setting(name, outcome, value)
    if active then Safe(Note, name, outcome, value) end
end

local function Record(level, module, name, span, value)
    if span and span.generation ~= generation then return end
    if (issecretvalue and issecretvalue(value)) or type(value) ~= "number" then value = nil end
    span = span or Current()
    -- Inside a tick, link to the tick: its children leave no trace records.
    if span and span.quiet then span = span.quiet end
    Store.Append(Now(), level, module, name, span, nil, value)
end
-- Warnings and errors are kept whatever the module filter; the rest follows it.
function D.Event(level, module, name, span, value)
    local at = rank[level]
    if active and at and at > rank.off and at <= threshold and (at <= rank.warning or Selected(module)) then
        Safe(Record, level, module, name, span, value)
    end
end

local function Begin(module, name, parent, mode)
    local at = Now()
    local previous = Current()
    parent = parent or previous
    if parent and parent.generation ~= generation then parent = nil end
    -- A timer's "tick" span is traced alone. Its children are still profiled,
    -- but a refresh twice a second must not fill the history with its tree.
    -- Requests and waits begun inside one are still traced, linked to the tick.
    local quiet = parent and parent.quiet
    if quiet and (mode == true or mode == "request") then parent, quiet = quiet, nil end
    nextID = nextID + 1
    local span = {
        module = module, name = name, start = at, id = nextID,
        -- A new request can be triggered by an earlier one's refresh. Keep the
        -- cause as a link without merging the entire price queue into one trace.
        trace = mode ~= "request" and parent and parent.trace or nextID,
        parent = parent and parent.id or 0,
        async = mode == true or mode == "request", response = mode == "response",
        children = 0, generation = generation,
        record = tracing and Selected(module) and not quiet, run = run,
        quiet = quiet,
    }
    if mode == "tick" then span.quiet = span end
    if not span.async then
        span.previous, span.frame = previous, GetTime()
        current = span
    end
    -- Response handlers discover their request while reading the result. Emit one
    -- completed interval with the resolved parent instead of a speculative start.
    if span.record and not span.response then Store.Append(at, "trace", module, name, span, nil, nil, "Start") end
    return span
end
function D.Begin(module, name, parent, mode)
    if tracing or run then return Safe(Begin, module, name, parent, mode) end
end

local function Bucket(map, module)
    if not map[module] then map[module] = {} end
    return map[module]
end
local function Count(module, name, amount)
    local counts = Bucket(run.counters, module)
    counts[name] = (counts[name] or 0) + (amount or 1)
end
function D.Count(module, name, amount)
    if run and Selected(module) then Safe(Count, module, name, amount) end
end

local function Finish(span, outcome, request)
    local at = Now()
    if span.response and type(request) == "table" and request.generation == generation then
        span.trace, span.parent = request.trace, request.id
    end
    -- If a handler resolves a pending request, the wait stopped on entry.
    -- Its local result scan is timed separately, even for an empty result.
    if span.async and Current() and current.response and current.start >= span.start then
        at = current.start
    end
    local elapsed = math.max(0, at - span.start)
    span.done = true
    if span == current then
        current = span.previous
        span.previous = nil
        if current then current.children = current.children + elapsed end
    end
    if span.record and tracing and Selected(span.module) then
        Store.Append(at, "trace", span.module, span.name, span, elapsed, nil, outcome or "Done")
    end
    if run and span.run == run and Selected(span.module) then
        local metrics = Bucket(run.metrics, span.async and span.module .. "Wait" or span.module)
        local m = metrics[span.name]
        if not m then
            m = { calls = 0, total = 0, self = 0, min = elapsed, max = 0, slow = 0 }
            metrics[span.name] = m
        end
        m.calls, m.total = m.calls + 1, m.total + elapsed
        m.self = m.self + math.max(0, elapsed - span.children)
        m.min, m.max = math.min(m.min, elapsed), math.max(m.max, elapsed)
        if elapsed >= 5 then m.slow = m.slow + 1 end
    end
    span.run = nil
end
function D.Finish(span, outcome, request)
    if active and span and not span.done and span.generation == generation then Safe(Finish, span, outcome, request) end
end

function D.Profiling() return run ~= nil end
local function Start()
    run = { start = Now(), counters = {}, metrics = {}, filter = filter, level = D.level, tracing = tracing }
    local ok, wow, reason = WoW("Start")
    if ok and wow then
        run.wow, run.wowState = wow, "on"
    else
        run.wowState = ok and reason or "failed"
        pcall(print, "Olsen Forever: The game's addon profiler is " .. (ok and reason or "unreadable")
            .. ", so this run records only Olsen Forever's own figures.")
    end
    return true
end
function D.Start()
    if active and not run and Safe(Start) then
        D.options.profiling = true -- stays on through reloads, one run per session
        D.Setting("Profiling", "Started")
        return true
    end
end
function D.Stop()
    if not run then return end
    D.options.profiling = nil
    if window then Safe(EndWindow, "Cut") end
    local id = Safe(Stop, "Stopped")
    if id then D.Setting("Profiling", "Stopped", id) end
    return id
end
local function Clear()
    WoW("Cancel")
    if window and window.ticker then window.ticker:Cancel() end
    window = nil
    run, current, generation = nil, nil, generation + 1
    D.options.profiling = nil
    Store.Clear()
    return true
end
function D.Clear()
    if opened and generation and Safe(Clear) then
        D.Setting("Cleared", "Done")
        return true
    end
end
-- For the Dev mode panel: this session, how full the saved history is, seconds profiled.
function D.Summary()
    if not active then return end
    local fill = Store.Fill(run ~= nil)
    fill.session, fill.size, fill.dropped = Store.Status()
    fill.profiled = run and (Now() - run.start) / 1000
    return fill
end
function D.Status()
    if not active then return "Diagnostics unavailable." end
    local id, size, dropped = Store.Status()
    local native = "unavailable"
    if C_AddOnProfiler and C_AddOnProfiler.IsEnabled then
        local ok, enabled = pcall(C_AddOnProfiler.IsEnabled)
        if ok then native = enabled and "on" or "off" end
    end
    return ("Session %d, %s, log %s, tracing %s, profiler %s. %d events, %d overwritten. Clock %s, WoW profiler %s."):format(
        id, filter, D.level, tracing and "on" or "off", run and "on" or "off", size, dropped, clockName, native)
end

local function Open()
    nextID, generation = 0, 1
    Store.Open(clockName)
    opened = true
    OlsenForeverDB = OlsenForeverDB or {}
    -- Without Dev mode the recorder always runs in regular mode.
    if not OlsenForeverDB.devMode then OlsenForeverDB.logLevel = "warning" end
    -- In Dev mode the level, module filter and profiling switch persist.
    OlsenForeverDB.diagnostics = OlsenForeverDB.diagnostics or {}
    D.options = OlsenForeverDB.diagnostics
    if not OlsenForeverDB.devMode then D.options.module, D.options.profiling = "All", nil end
    Configure()
    active = true
    boot.login = Now()
    -- Record what the session starts with, and carry on profiling.
    if OlsenForeverDB.devMode then
        Note("LogLevel", D.level)
        if filter ~= "All" then Note("ModuleFilter", filter) end
        if D.options.profiling and not D.Start() then D.options.profiling = nil end
    end
end
-- The first PLAYER_ENTERING_WORLD follows every module's PLAYER_LOGIN work.
local function SaveBoot(initial, reloading)
    boot.world = Now()
    boot.kind = initial and "Login" or reloading and "Reload" or "Other"
    boot.saved = true
    Store.SaveBoot(boot)
    if run then StartWindow() end
end
local function Close()
    -- Saving completed runs and the ring must not depend on a working clock,
    -- a successful final profile, or the recorder still accepting events.
    -- With the switch still on, the next session starts a new run.
    if window then Safe(EndWindow, "Cut") end
    if run then Safe(Stop, D.options and D.options.profiling and "Continued" or "Interrupted") end
    if opened then Safe(Store.Close) end
    opened = false
    active, tracing, current, threshold = false, false, nil, 0
end
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local m = boot.modules[Code(...)]
        if m and m.start and not m.files then m.files = Now() - m.start end
    elseif event == "PLAYER_LOGIN" then
        Safe(Open)
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent("ADDON_LOADED")
        self:UnregisterEvent(event)
        if active then Safe(SaveBoot, ...) end
    else
        Close()
    end
end)
