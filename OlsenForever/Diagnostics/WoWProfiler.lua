-- The game's own addon profiler (C_AddOnProfiler), read only during a profiling run.
-- It shows how much CPU each addon takes next to the others, where our own
-- profiler shows where the time goes inside Olsen Forever. Nothing runs between runs.
--
-- At start and stop: the slow-frame counts and the peak of each tracked addon.
-- Every second: each tracked addon's recent average, and the busiest other addons.
-- A run under way at login or reload also reads every loaded addon for the first
-- seconds in the world (Window* below), to show which of them slow that moment down.
-- Every call is protected. A missing or switched-off profiler leaves the run without
-- these figures and never stops our own recording.
local _, ns = ...
local W = {}
ns.WoWProfiler = W

local INTERVAL, TOP, CANDIDATES = 1, 5, 10
local ALL, GAME = "AllAddOns", "WholeGame" -- labels for the overall and application totals
local COUNTS = { "CountTimeOver1Ms", "CountTimeOver5Ms", "CountTimeOver10Ms", "CountTimeOver50Ms",
    "CountTimeOver100Ms", "CountTimeOver500Ms", "CountTimeOver1000Ms" }

local ticker, sampling

local function API()
    local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (P and M and P.GetAddOnMetric and P.IsEnabled) then return end
    local ok, enabled = pcall(P.IsEnabled)
    if ok and enabled then return P, M end
end

local function Read(P, name, metric)
    local ok, value
    if name == ALL then ok, value = pcall(P.GetOverallMetric, metric)
    elseif name == GAME then ok, value = pcall(P.GetApplicationMetric, metric)
    else ok, value = pcall(P.GetAddOnMetric, name, metric) end
    if ok and type(value) == "number" and not (issecretvalue and issecretvalue(value)) then return value end
end

local function Snapshot(P, M, name)
    local s = { peak = Read(P, name, M.PeakTime) }
    for i, key in ipairs(COUNTS) do s[i] = M[key] and Read(P, name, M[key]) end
    return s
end

-- Addon names must fit the offline reader's records: letters, digits, _ . + -
local function Usable(name)
    return type(name) == "string" and name:match("^[%w_.+-]+$") ~= nil
end

-- The format of GetTopKAddOnsForMetric is not documented for Forever. Accept a list
-- of names or of tables naming an addon. Return nil when it cannot be used.
local function TopNames(P, M)
    if not P.GetTopKAddOnsForMetric then return end
    local ok, list = pcall(P.GetTopKAddOnsForMetric, M.RecentAverageTime, CANDIDATES)
    if not ok or type(list) ~= "table" then return end
    local names = {}
    for _, entry in ipairs(list) do
        local name = entry
        if type(entry) == "table" then name = entry.addOnName or entry.name or entry.addon or entry[1] end
        if Usable(name) then names[#names + 1] = name end
    end
    return names
end

-- Without the top list, look at every loaded addon instead. Still cheap once a second.
local function LoadedNames()
    local names = {}
    for i = 1, C_AddOns.GetNumAddOns() do
        local name = C_AddOns.GetAddOnInfo(i)
        if Usable(name) and C_AddOns.IsAddOnLoaded(name) then names[#names + 1] = name end
    end
    return names
end

local function Add(map, name, value)
    local s = map[name]
    if not s then
        s = { sum = 0, max = 0, n = 0 }
        map[name] = s
    end
    s.sum, s.n, s.max = s.sum + value, s.n + 1, math.max(s.max, value)
end

local function Sample()
    local wow = sampling
    local P, M = API()
    if not (wow and P) then return end
    wow.samples = wow.samples + 1
    for _, name in ipairs(wow.tracked) do
        local value = Read(P, name, M.RecentAverageTime)
        if value then Add(wow.recent, name, value) end
    end
    local names = TopNames(P, M)
    if not names then
        names = wow.loaded or LoadedNames()
        wow.loaded = names
    end
    for _, name in ipairs(names) do
        if not wow.mine[name] then
            local value = Read(P, name, M.RecentAverageTime)
            if value and value > 0 then Add(wow.others, name, value) end
        end
    end
end

function W.Cancel()
    if ticker then pcall(ticker.Cancel, ticker) end
    ticker, sampling = nil, nil
end

-- Returns the table kept on the run, or nil with the reason it is unavailable.
function W.Start()
    W.Cancel()
    local P, M = API()
    if not P then return nil, C_AddOnProfiler and "off" or "unavailable" end
    local wow = { tracked = {}, mine = {}, start = {}, recent = {}, others = {}, samples = 0 }
    for i = 1, C_AddOns.GetNumAddOns() do
        local name = C_AddOns.GetAddOnInfo(i)
        if Usable(name) and name:match("^OlsenForever%w*$") and C_AddOns.IsAddOnLoaded(name) then
            wow.tracked[#wow.tracked + 1] = name
            wow.mine[name] = true
        end
    end
    wow.tracked[#wow.tracked + 1] = ALL
    wow.tracked[#wow.tracked + 1] = GAME
    for _, name in ipairs(wow.tracked) do wow.start[name] = Snapshot(P, M, name) end
    sampling = wow
    ticker = C_Timer.NewTicker(INTERVAL, function()
        if not pcall(Sample) then W.Cancel() end -- stop sampling, keep what was gathered
    end)
    return wow
end

---------------------------------------------------------------- After entering the world

-- While profiling, the first seconds after a login or reload. Every loaded addon is read
-- once at the start and once at the end: the difference is its slow frames in the window.
-- The two totals are also read once a second, for a timeline. Core times and saves it.
local OTHERS = 10 -- other addons kept, those with the most slow frames

-- Returns the window, or nil with the reason it is unavailable.
function W.WindowStart()
    local P, M = API()
    if not P then return nil, C_AddOnProfiler and "Off" or "Unavailable" end
    local w = { names = {}, mine = {}, start = {}, seconds = {}, skipped = 0 }
    for i = 1, C_AddOns.GetNumAddOns() do
        local name = C_AddOns.GetAddOnInfo(i)
        if name and C_AddOns.IsAddOnLoaded(name) then
            if Usable(name) then
                w.names[#w.names + 1] = name
                if name:match("^OlsenForever%w*$") then w.mine[name] = true end
            else
                w.skipped = w.skipped + 1
            end
        end
    end
    w.names[#w.names + 1] = ALL
    w.names[#w.names + 1] = GAME
    for _, name in ipairs(w.names) do w.start[name] = Snapshot(P, M, name) end
    w.last = { [ALL] = w.start[ALL], [GAME] = w.start[GAME] }
    return w
end

-- Slow frames since the previous second, over 10, 50 and 100 ms, for both totals.
function W.WindowTick(w)
    local P, M = API()
    if not P then return end
    local row, k = {}, 0
    for _, name in ipairs({ GAME, ALL }) do
        local now, before = Snapshot(P, M, name), w.last[name]
        for _, i in ipairs({ 3, 4, 5 }) do
            k = k + 1
            if now[i] and before[i] then row[k] = math.max(0, now[i] - before[i]) end
        end
        w.last[name] = now
    end
    w.seconds[#w.seconds + 1] = row
end

local function Slower(a, b)
    for i = #COUNTS, 2, -1 do
        local x, y = a.counts[i] or 0, b.counts[i] or 0
        if x ~= y then return x > y end
    end
    return a.name < b.name
end

-- Rows for the totals, every Olsen Forever addon, and the other addons with slow frames.
-- counts[i] are frames over COUNTS[i] during the window. peakStop above peakStart means
-- the addon's worst frame since the game started counting came in the window.
function W.WindowFinish(w)
    local P, M = API()
    local rows, others = {}, {}
    for _, name in ipairs(w.names) do
        local finish = P and Snapshot(P, M, name) or {}
        local start = w.start[name]
        local row = { name = name, peakStart = start.peak, peakStop = finish.peak, counts = {},
            kind = (name == ALL or name == GAME) and "total" or w.mine[name] and "own" or "other" }
        local slow = false
        for i = 1, #COUNTS do
            if start[i] and finish[i] then
                row.counts[i] = math.max(0, finish[i] - start[i])
                if i > 1 and row.counts[i] > 0 then slow = true end
            end
        end
        if row.kind ~= "other" then rows[#rows + 1] = row
        elseif slow or (row.peakStop and row.peakStart and row.peakStop > row.peakStart) then
            others[#others + 1] = row
        end
    end
    table.sort(others, Slower)
    for i = 1, math.min(OTHERS, #others) do rows[#rows + 1] = others[i] end
    return rows
end

-- Turns the run's figures into rows: per tracked addon the recent average over the
-- samples, the peak at start and stop, and the slow frames during the run. Then the
-- busiest other addons by their mean recent average, counting samples they missed as zero.
function W.Finish(wow)
    if sampling == wow then W.Cancel() end
    local P, M = API()
    local rows = {}
    for _, name in ipairs(wow.tracked) do
        local finish = P and Snapshot(P, M, name) or {}
        local start, recent = wow.start[name], wow.recent[name]
        local row = {
            name = name, kind = (name == ALL or name == GAME) and "total" or "own",
            samples = recent and recent.n or 0,
            mean = recent and recent.sum / recent.n, max = recent and recent.max,
            peakStart = start.peak, peakStop = finish.peak, counts = {},
        }
        for i = 1, #COUNTS do
            if start[i] and finish[i] then row.counts[i] = math.max(0, finish[i] - start[i]) end
        end
        rows[#rows + 1] = row
    end
    local others = {}
    for name, s in pairs(wow.others) do others[#others + 1] = { name = name, s = s } end
    table.sort(others, function(a, b) return a.s.sum > b.s.sum end)
    for i = 1, math.min(TOP, #others) do
        local s = others[i].s
        rows[#rows + 1] = {
            name = others[i].name, kind = "other", samples = s.n,
            mean = wow.samples > 0 and s.sum / wow.samples, max = s.max, counts = {},
        }
    end
    return rows, wow.samples
end
