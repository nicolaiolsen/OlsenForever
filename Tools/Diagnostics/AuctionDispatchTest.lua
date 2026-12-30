-- Run from AddOns with Lua 5.1. No game files, account data or network calls.
-- Drives OlsenForever/Auction.lua through its real event frame with mock timers and
-- listeners, counting listener notifications and searches per scenario. Simulation
-- only: it cannot measure frame time, server latency or what the live client sends.
--
-- Always checked: handler effects (open/close, quotes, purchase safety, mail credit,
-- mailbox calls) happen inside the event itself; trade and mail events reach every
-- listener inside the event; listeners see MAIL_INBOX_UPDATE; the next search is sent
-- by the end of the frame; no item is searched twice. From 1.18.0 on, also: irrelevant
-- events notify nobody, a burst notifies each listener at most once per frame, and a click
-- between a new or changed price and the page's next-frame redraw buys nothing.
local now, frameNo, inEvent = 0, 0, false
local frames, timers = {}, {}
local function noop() end

-------------------------------------------------------------------- Mock frames and timers
local Frame = {} -- unknown keys are nil, as on a real frame, so code may keep its own fields there
Frame.__index = Frame
for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetParent", "EnableMouse", "SetFrameStrata",
    "RegisterUnitEvent", "SetAllPoints", "SetAlpha" }) do Frame[name] = noop end
function Frame:RegisterEvent(e) self.events[e] = true end
function Frame:UnregisterEvent(e) self.events[e] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:IsEventRegistered(e) return self.events[e] == true end
function Frame:SetScript(kind, fn) self.scripts[kind] = fn end
function Frame:GetScript(kind) return self.scripts[kind] end
function Frame:HookScript(kind, fn)
    local old = self.scripts[kind]
    self.scripts[kind] = old and function(...) old(...) fn(...) end or fn
end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:SetShown(v) self.shown = not not v end
function Frame:IsShown() return self.shown end
Frame.IsVisible = Frame.IsShown
CreateFrame = function()
    local f = setmetatable({ events = {}, scripts = {}, shown = true }, Frame)
    frames[#frames + 1] = f
    return f
end

local function schedule(delay, fn, handle)
    handle = handle or {}
    handle.due, handle.fn = now + (delay or 0), fn
    handle.Cancel = function(h) h.cancelled = true end
    handle.IsCancelled = function(h) return h.cancelled == true end
    timers[#timers + 1] = handle
    return handle
end
C_Timer = {
    After = function(delay, fn) schedule(delay, fn) end,
    NewTimer = function(delay, fn) return schedule(delay, fn) end,
    NewTicker = function(delay, fn, n)
        local h = { left = n }
        local function tick()
            if h.cancelled then return end
            fn(h)
            if h.left then h.left = h.left - 1 if h.left <= 0 then return end end
            schedule(delay, tick, h)
        end
        return schedule(delay, tick, h)
    end,
}
RunNextFrame = function(fn) schedule(0, fn) end

-- Ends the current frame: OnUpdate scripts, then timers that are due. Timers made
-- during this pass wait for the next frame, as in the game.
local function EndFrame()
    local dt = 1 / 60
    now, frameNo = now + dt, frameNo + 1
    for _, f in ipairs({ unpack(frames) }) do
        local fn = f.shown and f.scripts.OnUpdate
        if fn then fn(f, dt) end
    end
    local due, keep = {}, {}
    for _, t in ipairs(timers) do
        if t.due <= now then due[#due + 1] = t else keep[#keep + 1] = t end
    end
    timers = keep
    for _, t in ipairs(due) do if not t.cancelled then t.fn(t) end end
end

local function Fire(event, ...)
    local hit = false
    inEvent = true
    for _, f in ipairs({ unpack(frames) }) do
        local fn = f.events[event] and f.scripts.OnEvent
        if fn then hit = true fn(f, event, ...) end
    end
    inEvent = false
    return hit
end

-------------------------------------------------------------------- Mock game and suite
local seen, mailLog = {}, {}
local function Has(arg, name) -- a listener may get one event name or a set or list of them
    if arg == name then return true end
    if type(arg) ~= "table" then return false end
    if arg[name] then return true end
    for _, v in ipairs(arg) do if v == name then return true end end
    return false
end

local D = setmetatable({
    Begin = function(_, name, parent) return { name = name, parent = parent } end,
    Event = function(_, _, name) seen[name] = (seen[name] or 0) + 1 end,
    Startup = function() return 0 end,
}, { __index = function() return noop end })
local mailed = {}
OlsenForever = {
    Diagnostics = D,
    Mail = { Add = function(item, amount) mailed[item] = (mailed[item] or 0) + amount end },
}
GetTime = function() return now end
GetServerTime = function() return math.floor(now) end
GetMoney = function() return 10000000 end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
print = noop

local A_, B_, C_, D_, OTHER = 10, 11, 12, 50, 999
local stacks = { [A_] = 20, [B_] = 20, [C_] = 20, [D_] = 1, [OTHER] = 20 }
C_Item = {
    GetItemMaxStackSizeByID = function(id) return stacks[id] end,
    IsEquippableItem = function() return false end,
    RequestLoadItemDataByID = noop,
    GetItemNameByID = function() return nil end,
}
local ready, searches, searchesFor, browses = true, 0, {}, 0
local offers = { [A_] = { { quantity = 10, unitPrice = 10 } }, [B_] = { { quantity = 10, unitPrice = 20 } },
    [C_] = { { quantity = 10, unitPrice = 30 } }, [OTHER] = { { quantity = 1, unitPrice = 1 } } }
local listing = { { auctionID = 777, quantity = 1, buyoutAmount = 300 } }
local starts, cancels, confirms, bids, lastStart = 0, 0, 0, {}, nil
local browseRows, browseName = {}, nil
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return ready end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key)
        searches = searches + 1
        searchesFor[key.itemID] = (searchesFor[key.itemID] or 0) + 1
    end,
    GetNumCommoditySearchResults = function(id) return #(offers[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) return offers[id][i] end,
    HasFullCommoditySearchResults = function() return true end,
    RequestMoreCommoditySearchResults = noop,
    StartCommoditiesPurchase = function(id, amount) starts, lastStart = starts + 1, { id, amount } end,
    CancelCommoditiesPurchase = function() cancels = cancels + 1 end,
    ConfirmCommoditiesPurchase = function() confirms = confirms + 1 end,
    SendBrowseQuery = function() browses = browses + 1 end,
    HasFullBrowseResults = function() return true end,
    RequestMoreBrowseResults = noop,
    GetBrowseResults = function() return browseRows end,
    GetItemKeyInfo = function() return browseName and { itemName = browseName } or nil end,
    GetNumItemSearchResults = function() return #listing end,
    GetItemSearchResultInfo = function(_, i) return listing[i] end,
    PlaceBid = function(id, price) bids[#bids + 1] = { id, price } end,
}
-- Every item has a scan price far above its offers, so one click buys.
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 100000 end } } }
local ns = {
    itemNames = { [A_] = "Food", [B_] = "Drink", [C_] = "Elixir", [D_] = "Oil" },
    Coins = tostring,
    SetMailOpen = function(open) mailLog[#mailLog + 1] = open and "Open" or "Close" end,
    ScanMail = function() mailLog[#mailLog + 1] = "Scan" end,
    MailToBags = function() mailLog[#mailLog + 1] = "Bags" end,
}
assert(loadfile("OlsenForever/Auction.lua"))("OlsenForever", ns)
local A = OlsenForever.Auction

local version = "0"
do
    local toc = io.open("OlsenForever/OlsenForever.toc")
    if toc then
        version = toc:read("*a"):match("## Version:%s*([%d.]+)") or version
        toc:close()
    end
end
local function AtLeast(v, target)
    local a, b = { v:match("(%d+)%.?(%d*)%.?(%d*)") }, { target:match("(%d+)%.(%d+)%.(%d+)") }
    for i = 1, 3 do
        local x, y = tonumber(a[i]) or 0, tonumber(b[i])
        if x ~= y then return x > y end
    end
    return true
end
local TARGET = AtLeast(version, "1.18.0")

-------------------------------------------------------------------- Listeners
-- "cons" stands in for the Consumables page: each notification re-plans the list from
-- what is still short and lets the shared engine choose the next search. "gear" stands
-- in for Gear's listener, which scans the mailbox itself on MAIL_INBOX_UPDATE.
local scenario, stats, order = "Login", {}, {}
local function Stat()
    local s = stats[scenario]
    if not s then
        s = { fired = 0, cons = 0, gear = 0, sync = 0, late = 0, searches = 0, frames = {} }
        stats[scenario], order[#order + 1] = s, scenario
    end
    return s
end
local function Note(who)
    local s = Stat()
    s[who] = s[who] + 1
    if inEvent then s.sync = s.sync + 1 else s.late = s.late + 1 end
    local key = who .. frameNo
    s.frames[key] = (s.frames[key] or 0) + 1
end
local NEED = { [A_] = 5, [B_] = 5, [C_] = 5, [D_] = 1 }
local cons, pageShown = { name = "Consumables" }, true
local function List()
    local list = {}
    for _, id in ipairs({ A_, B_, C_, D_ }) do
        list[#list + 1] = { item = id, short = math.max(NEED[id] - (mailed[id] or 0), 0), one = true }
    end
    return list
end
local function PageTimer() if pageShown then A.Update(cons, "cons", List(), true) end end
local gearSaw = {}
local draw -- only in the 1.18.0 click scenario: the page queues its redraw for the next frame
OlsenForever.OnTrade(function()
    Note("cons")
    if draw then draw.pending = draw.pending or pageShown else PageTimer() end
end)
OlsenForever.OnTrade(function(event)
    Note("gear")
    for _, name in ipairs({ "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED", "BAG_UPDATE_DELAYED" }) do
        if Has(event, name) then gearSaw[name] = (gearSaw[name] or 0) + 1 end
    end
    if Has(event, "MAIL_INBOX_UPDATE") then mailLog[#mailLog + 1] = "GearScan" end
end)

local IMMEDIATE = {
    AUCTION_HOUSE_SHOW = true, AUCTION_HOUSE_CLOSED = true, COMMODITY_PRICE_UPDATED = true,
    COMMODITY_PRICE_UNAVAILABLE = true, COMMODITY_PURCHASE_SUCCEEDED = true, COMMODITY_PURCHASE_FAILED = true,
    AUCTION_HOUSE_PURCHASE_COMPLETED = true, AUCTION_HOUSE_SHOW_ERROR = true,
    MAIL_SHOW = true, MAIL_INBOX_UPDATE = true, MAIL_CLOSED = true, BAG_UPDATE_DELAYED = true,
}
local function Send(event, ...)
    local s = Stat()
    s.fired = s.fired + 1
    local before = s.cons + s.gear
    assert(Fire(event, ...), event .. " is not registered")
    if IMMEDIATE[event] then
        assert(s.cons + s.gear - before == 2, event .. " must reach both listeners inside the event")
    end
end
local function Begin(name)
    EndFrame()
    scenario = name
    Stat().start = searches
end
local function Close()
    EndFrame() -- the frame in which the scenario's last events arrived
    local s = Stat()
    s.searches = searches - s.start
end

-------------------------------------------------------------------- Scenarios
Fire("PLAYER_LOGIN")
A.Claim(cons)

Begin("Open")
Send("AUCTION_HOUSE_SHOW")
assert(A.IsOpen(), "the auction house opens inside its event")
Close()
assert(searchesFor[A_] == 1, "the first price is searched on opening")

-- Burst of throttle-ready notifications while A's search is outstanding.
Begin("ReadyBurst")
for _ = 1, 6 do Send("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end
Close()
assert(searchesFor[A_] == 1 and searches == 1, "ready notifications must not repeat a search")
local readyBurst = stats.ReadyBurst

-- Ready after throttling must resume the queue: A's lookup times out, the retry is throttled,
-- then the system reports ready.
Begin("ThrottledResume")
now = now + 9
ready = false
PageTimer()
assert(searches == 1 and seen.SearchThrottled, "a throttled retry waits")
ready = true
Send("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
Close()
assert(searchesFor[A_] == 2, "ready resumes the waiting search by the end of the frame")

-- One result for the current lookup, then late pages for it in the same frame.
Begin("ResultsBurst")
Send("COMMODITY_SEARCH_RESULTS_UPDATED", A_)
assert(select(5, A.ItemState(cons, A_)) == 50, "a result is priced inside its event")
for _ = 1, 4 do Send("COMMODITY_SEARCH_RESULTS_ADDED", A_) end
Close()
assert(searchesFor[A_] == 2 and searchesFor[B_] == 1, "the next item is searched by the end of the frame")
local resultsBurst = stats.ResultsBurst

-- Events that change nothing here: another addon's results, item names and browse
-- results with no gear lookup.
Begin("Irrelevant")
for _ = 1, 10 do Send("COMMODITY_SEARCH_RESULTS_UPDATED", OTHER) end
for _ = 1, 5 do Send("ITEM_KEY_ITEM_INFO_RECEIVED", OTHER) end
for _ = 1, 3 do Send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
Send("ITEM_SEARCH_RESULTS_UPDATED", { itemID = OTHER })
Close()
assert(A.IsLookingUp(B_) and searchesFor[OTHER] == nil and searchesFor[B_] == 1, "irrelevant events leave the lookup alone")
local irrelevant = stats.Irrelevant

-- B, C, then the single-auction item D. Each answer moves to the next search.
Begin("Queue")
Send("COMMODITY_SEARCH_RESULTS_UPDATED", B_)
EndFrame()
Send("COMMODITY_SEARCH_RESULTS_UPDATED", C_)
EndFrame()
Send("ITEM_SEARCH_RESULTS_UPDATED", { itemID = D_ })
Close()
assert(searchesFor[B_] == 1 and searchesFor[C_] == 1 and searchesFor[D_] == 1)
assert(select(2, A.OneState(cons, D_)) == 300, "a single auction is priced inside its event")

-- Commodity purchase safety. A higher quote cancels inside the event; an equal one confirms.
Begin("PurchaseSafety")
A.Press(cons, "cons", A_)
A.Press(cons, "cons", A_)
assert(starts == 1 and A.Busy(), "a second click cannot start a second purchase")
Send("COMMODITY_PRICE_UPDATED", 12, 60)
assert(cancels == 1 and confirms == 0 and not A.Busy(), "a higher quote cancels inside its event")
EndFrame()
PageTimer() -- the page timer re-plans; A's price was forgotten
assert(searchesFor[A_] == 3, "the cancelled item is searched again")
Send("COMMODITY_SEARCH_RESULTS_UPDATED", A_)
EndFrame()
A.Press(cons, "cons", A_)
Send("COMMODITY_PRICE_UPDATED", 10, 50)
assert(confirms == 1 and A.Busy(), "an equal quote confirms inside its event")
Send("COMMODITY_PURCHASE_SUCCEEDED")
assert(mailed[A_] == 5 and not A.Busy(), "success credits the mailbox inside its event")
Send("AUCTION_HOUSE_PURCHASE_COMPLETED", 0)
Send("COMMODITY_PURCHASE_SUCCEEDED")
Close()
assert(mailed[A_] == 5 and starts == 2 and confirms == 1, "a purchase is credited once")
assert(searchesFor[A_] == 4, "after a purchase only the Buy 1 price is looked up again, once")

-- Single auction: a wrong ID confirms nothing; without an answer the order waits for the mail.
Begin("BidUnanswered")
A.Press(cons, "cons", D_, true)
assert(#bids == 1 and bids[1][1] == 777 and bids[1][2] == 300 and A.Busy())
Send("AUCTION_HOUSE_PURCHASE_COMPLETED", 778)
assert(A.Busy() and (mailed[D_] or 0) == 0, "another auction's receipt is not this bid")
now = now + 9
PageTimer()
assert(not A.Busy() and seen.UncertainOnTimeout)
A.Press(cons, "cons", D_, true)
assert(#bids == 1 and seen.UncertainRetryBlocked, "an unanswered bid blocks a retry")
Send("AUCTION_HOUSE_CLOSED")
assert(not A.IsOpen(), "the auction house closes inside its event")
Close()

-- Mailbox: each handler call runs inside its event and before the listeners.
-- A late receipt after the mailbox visit is left to the inbox.
Begin("Mailbox")
Send("MAIL_SHOW")
assert(mailLog[#mailLog] == "Open", "the mailbox opens inside its event")
Send("MAIL_INBOX_UPDATE")
assert(mailLog[#mailLog - 1] == "Scan" and mailLog[#mailLog] == "GearScan", "the core scan runs before the listeners")
Send("BAG_UPDATE_DELAYED")
assert(mailLog[#mailLog] == "Bags")
Send("MAIL_INBOX_UPDATE")
Send("AUCTION_HOUSE_PURCHASE_COMPLETED", 777)
assert((mailed[D_] or 0) == 0 and seen.LateBidConfirmed, "after a mail visit the inbox counts the late bid")
Send("MAIL_CLOSED")
Close()
assert(table.concat(mailLog, ",") == "Open,Scan,GearScan,Bags,Scan,GearScan,Close", table.concat(mailLog, ","))
assert(gearSaw.MAIL_INBOX_UPDATE == 2 and gearSaw.MAIL_SHOW == 1 and gearSaw.MAIL_CLOSED == 1)

-- Gear finds a version by browsing: a burst of browse pages, then the item name arrives.
Begin("Browse")
pageShown = false
A.Release(cons)
local gearClient = { name = "Gear", manual = true }
A.Claim(gearClient)
Send("AUCTION_HOUSE_SHOW")
local key, itemKey = "30:1", { itemID = 30, itemSuffix = 1 }
stacks[30] = 1
A.AddGear(key, 30, "Ring", "Ring of the Owl", 100)
A.Update(gearClient, "gear", { { item = key, short = 1, one = true } }, true)
A.CheckGear(gearClient, key)
assert(browses == 1)
browseRows = { { itemKey = itemKey } }
for _ = 1, 3 do Send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
Send("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
assert(A.IsLookingUp(key), "a browse result without the name keeps waiting")
browseName = "Ring of the Owl"
Send("ITEM_KEY_ITEM_INFO_RECEIVED", 30)
assert(not A.IsLookingUp(key), "the version is found inside the name event")
Send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
Close()
local before = searchesFor[30] or 0
A.CheckGear(gearClient, key)
assert(searchesFor[30] == before + 1 and browses == 1, "the version found is searched, not browsed again")
EndFrame()

-------------------------------------------------------------------- Targets for 1.18.0
local function MaxPerFrame(s)
    local most = 0
    for _, n in pairs(s.frames) do if n > most then most = n end end
    return most
end
if TARGET then
    assert(irrelevant.cons + irrelevant.gear == 0, "irrelevant events must not notify listeners")
    assert(MaxPerFrame(readyBurst) <= 1, "a ready burst notifies each listener once per frame")
    assert(MaxPerFrame(resultsBurst) <= 1, "a results burst notifies each listener once per frame")
    -- The opening is immediate; the browse pages and the item name combine into one more.
    assert(MaxPerFrame(stats.Browse) <= 2, "a browse burst notifies each listener once per frame")

    -- Kept apart from the scenarios above so their counts stay comparable with 1.17.0. Pages
    -- now draw a change on a later frame, so a click can land between a new price and its
    -- redraw. That click saw the old page and must buy nothing; the press after the redraw buys
    -- what is shown. B gets its first price, then C's shown price changes.
    Begin("InterleavedClick")
    A.Release(gearClient)
    A.Claim(cons)
    pageShown, draw = true, { pending = false, count = 0 }
    local page = CreateFrame("Frame")
    page:SetScript("OnUpdate", function()
        if draw.pending then
            draw.pending, draw.count = false, draw.count + 1
            PageTimer()
        end
    end)
    local bidsBefore = #bids
    -- Clicks both buttons on every frame until the page has drawn the change, then once more
    -- the frame after. However the redraw is deferred, no click before it may buy anything.
    local function ClickUntilDrawn(id, startsBefore, what)
        local drawn = draw.count
        for _ = 1, 5 do
            A.Press(cons, "cons", id)
            A.Press(cons, "cons")
            assert(starts == startsBefore and #bids == bidsBefore and not A.Busy(),
                "a click before the redraw buys nothing at a " .. what .. ", unseen price")
            EndFrame()
            if draw.count > drawn then return end
        end
        error("the page never drew the " .. what .. " price")
    end
    now = now + 200 -- every price shown so far has expired
    PageTimer()
    assert(A.IsLookingUp(B_), "the first item short without a price is looked up")

    local startsBefore, confirmsBefore = starts, confirms
    offers[B_] = { { quantity = 10, unitPrice = 25 } }
    Send("COMMODITY_SEARCH_RESULTS_UPDATED", B_)
    assert(select(5, A.ItemState(cons, B_)) == 125, "a new price is known inside its event")
    ClickUntilDrawn(B_, startsBefore, "new")
    A.Press(cons, "cons", B_)
    assert(starts == startsBefore + 1 and lastStart[1] == B_ and lastStart[2] == 5 and A.Busy(),
        "the press after the redraw buys what is shown")
    Send("COMMODITY_PRICE_UPDATED", 25, 125)
    assert(confirms == confirmsBefore + 1 and cancels == 1, "the price shown after the redraw is confirmed")
    Send("COMMODITY_PURCHASE_SUCCEEDED")
    assert(mailed[B_] == 5 and not A.Busy(), "the purchase after the redraw is credited")
    Send("AUCTION_HOUSE_PURCHASE_COMPLETED", 0)
    EndFrame()

    -- C is priced and drawn at 150, looked up again, and comes back at 225.
    if not A.IsLookingUp(C_) then A.CheckItem(cons, C_) end
    assert(A.IsLookingUp(C_), "C is looked up")
    Send("COMMODITY_SEARCH_RESULTS_UPDATED", C_)
    ClickUntilDrawn(C_, starts, "first")
    assert(select(5, A.ItemState(cons, C_)) == 150, "the page shows C at 150")
    now = now + 9 -- the redraw's next lookup times out; C's shown price is still fresh
    A.CheckItem(cons, C_)
    assert(A.IsLookingUp(C_), "C's price is looked up again")
    startsBefore, confirmsBefore = starts, confirms
    offers[C_] = { { quantity = 10, unitPrice = 45 } }
    Send("COMMODITY_SEARCH_RESULTS_UPDATED", C_)
    assert(select(5, A.ItemState(cons, C_)) == 225, "the changed price is known inside its event")
    ClickUntilDrawn(C_, startsBefore, "changed")
    A.Press(cons, "cons", C_)
    assert(starts == startsBefore + 1 and lastStart[1] == C_ and lastStart[2] == 5 and A.Busy(),
        "the press after the redraw buys at the changed price")
    Send("COMMODITY_PRICE_UPDATED", 45, 225)
    assert(confirms == confirmsBefore + 1 and cancels == 1, "the changed price is confirmed once shown")
    Send("COMMODITY_PURCHASE_SUCCEEDED")
    assert(mailed[C_] == 5 and not A.Busy(), "the purchase at the changed price is credited")
    Close()
end

-------------------------------------------------------------------- Report
local rows = { ("Auction dispatch checks passed (%s, %s targets)"):format(version, TARGET and "1.18" or "baseline"),
    "scenario          events  cons  gear  sync  late  maxPerFrame  searches" }
local total = { fired = 0, cons = 0, gear = 0, sync = 0, late = 0, searches = 0 }
for _, name in ipairs(order) do
    local s = stats[name]
    rows[#rows + 1] = ("%-17s %6d %5d %5d %5d %5d %12d %9d"):format(name, s.fired, s.cons, s.gear, s.sync, s.late,
        MaxPerFrame(s), s.searches)
    for k in pairs(total) do total[k] = total[k] + s[k] end
end
rows[#rows + 1] = ("%-17s %6d %5d %5d %5d %5d %12s %9d"):format("Total", total.fired, total.cons, total.gear,
    total.sync, total.late, "", searches)
return table.concat(rows, "\n")
