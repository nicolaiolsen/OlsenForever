-- One press searches the displayed recommendations, left column first. The planner
-- can redraw or replace rows during a search, but cannot add work to this queue.
local _, ns = ...
local Auction = OlsenForever.Auction
local D = OlsenForever.Diagnostics
local client = { name = "the Gear page", onBought = ns.OnBought, manual = true }
ns.client = client

local queue, jobs, cursor = {}, {}, 1
local searched = false
local searchSpan -- diagnostics: the whole manual search, across refreshes
local OUTCOMES = { found = "Found", missing = "Missing", timeout = "Timeout", pending = "Pending" }

local function FinishSearch()
    D.Finish(searchSpan, "Done")
    searchSpan = nil
end

function ns.ResetSearch()
    if queue[cursor] then D.Event("debug", "Gear", "SearchCancelled", searchSpan) end
    for _, job in ipairs(queue) do D.Finish(job.span, "Cancelled") end
    D.Finish(searchSpan, "Cancelled")
    searchSpan = nil
    Auction.ResetGear(client)
    wipe(queue)
    wipe(jobs)
    cursor, searched = 1, false
end

function ns.StartSearch(rows)
    if queue[cursor] or Auction.Busy() or not Auction.IsOpen() or #rows == 0 then return end
    ns.ResetSearch()
    searchSpan = D.Begin("Gear", "SearchGear", nil, true)
    searched = true
    for _, row in ipairs(rows) do
        local job = { primary = row, entry = row, attempt = 1 }
        jobs[row.item] = job
        tinsert(queue, job)
    end
    D.Event("debug", "Gear", "SearchStarted", searchSpan, #queue)
end

function ns.SearchState()
    if queue[cursor] then return ("Searching %d/%d"):format(cursor, #queue), false end
    return searched and "Refresh prices" or "Search gear", not Auction.Busy() and Auction.IsOpen()
end

-- Only keep a result while the same recommendation and alternative still apply.
local function Resolve(row)
    local job = jobs[row.item]
    if not job then return row end
    if job.attempt == 1 then return row, job end
    for _, other in ipairs(row.alternatives or {}) do
        if other.item == job.entry.item then return other, job end
    end
    return row
end

function ns.Display(row)
    if not row.short then return row end
    local entry, job = Resolve(row)
    if not job then return row end
    return entry, job.state, job.attempt > 1 and job.primary.piece.name or nil
end

-- `extra` rows (the armor kits) are priced only by their own buttons, never by this queue.
function ns.UpdateSearch(rows, hovering, extra)
    local visible, active = {}, {}
    for _, row in ipairs(rows) do
        local entry, job = Resolve(row)
        tinsert(visible, entry)
        if job then active[job] = row end
    end
    for _, row in ipairs(extra or {}) do tinsert(visible, row) end
    Auction.Update(client, "gear", visible, false)
    if Auction.Busy() then return end
    local job = queue[cursor]
    while job and not active[job] do
        D.Finish(job.span, "Dropped")
        jobs[job.primary.item] = nil
        cursor = cursor + 1
        job = queue[cursor]
    end
    if not job then
        Auction.CheckGear(client, nil) -- discard a pending lookup if its row disappeared
        FinishSearch()
        return
    end
    job.span = job.span or D.Begin("Gear", "SearchRow", searchSpan, true)
    job.state = "searching"
    local result = Auction.CheckGear(client, job.entry.item, hovering)
    if not result then return end
    if result == "timeout" then D.Event("warning", "Gear", "SearchRowTimeout", job.span, job.entry.piece.item) end
    if result == "missing" and job.attempt < 3 then
        local nextRow = job.primary.alternatives and job.primary.alternatives[job.attempt]
        if nextRow then
            job.attempt = job.attempt + 1
            job.entry = nextRow
            D.Event("debug", "Gear", "AlternativeTried", job.span, job.attempt)
            return
        end
    end
    job.state = result
    D.Event("debug", "Gear", "SearchRowResult", job.span, job.entry.piece.item)
    D.Finish(job.span, OUTCOMES[result])
    cursor = cursor + 1
    if not queue[cursor] then FinishSearch() end
end
