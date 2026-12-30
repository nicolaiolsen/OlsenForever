-- Counts what you buy outside the Olsen Forever pages, such as in the game's own auction window,
-- as waiting in the mail. It only watches: hooks on the purchase calls, and the responses that
-- Auction.lua already gets. A commodity's success names neither item nor amount, so it counts only
-- when nothing else could have been answering. A single buyout counts only by its own auction ID.
-- Anything in doubt is left out, for the mailbox to count.
local _, ns = ...
local D = OlsenForever.Diagnostics

local PATIENCE = 8 -- seconds a response stays believable
local GRACE = 120 -- seconds a commodity response that was given up on may still arrive

local names = ns.itemNames
local commodity -- { item, amount, at, tracked, mailVisited, span }, the last commodity confirmation
local bids = {} -- bids[auction] = { item, at, mailVisited, span }
local quietUntil = 0 -- until then, a commodity response could belong to an earlier confirmation
local bidUntil = 0 -- even an untracked bid could receive an anonymous response
local quoteUntil = 0

function ns.ExternalBidPossible()
    return GetTime() < bidUntil
end

function ns.ExternalCommodityPending()
    if not commodity and quietUntil == 0 and quoteUntil == 0 then return end
    local remaining = math.max(quietUntil, quoteUntil, commodity and commodity.at + GRACE or 0) - GetTime()
    if remaining > 0 then return math.ceil(remaining) end
    quietUntil, quoteUntil = 0, 0
end

function ns.ExternalQuoteAnswered()
    quoteUntil = 0
end

local function Ignore(order, outcome)
    D.Event("debug", "Auction", "ExternalPurchaseIgnored", order.span, order.item)
    D.Finish(order.span, outcome)
end

local function IsLate(order)
    if GetTime() - order.at <= PATIENCE then return false end
    D.Event("warning", "Auction", "ExternalPurchaseTimeout", order.span, order.item)
    return true
end

-- Counts an answered purchase, unless it is late or the mailbox may have counted it already.
local function Match(order, amount)
    if IsLate(order) then return Ignore(order, "Timeout") end
    if order.mailVisited then return Ignore(order, "MailVisited") end
    OlsenForever.Mail.Add(order.item, amount)
    D.Event("info", "Auction", "ExternalPurchaseMatched", order.span, order.item)
    D.Finish(order.span, "Matched")
    return order.item, order.span
end

local function DropCommodity(outcome)
    if commodity and commodity.tracked then
        if IsLate(commodity) then outcome = "Timeout" end
        Ignore(commodity, outcome)
    end
    commodity = nil
end

---------------------------------------------------------------- The calls

local function OnStart()
    if ns.ownCall then return end
    quoteUntil = GetTime() + PATIENCE
    ns.OnOtherQuote()
end

local function OnConfirm(item, amount)
    local now = GetTime()
    if ns.ownCall then
        -- Ours, sent while another one was unanswered: the next response could be either.
        if ns.ExternalCommodityPending() then
            ns.OverlapCommodity()
            quietUntil = now + GRACE
        end
        DropCommodity("Overlap")
        return
    end
    quoteUntil = 0
    local ambiguous = ns.OnOtherQuote() or ns.CommodityUnresolved() or now < quietUntil
        or commodity ~= nil and now - commodity.at < GRACE
    DropCommodity("Overlap")
    local order = { item = item, amount = amount, at = now }
    if ambiguous then
        ns.OverlapCommodity()
        quietUntil = now + GRACE
        return Ignore(order, "Ambiguous")
    end
    -- One that is not counted is still remembered: its response must not count for the next.
    commodity = order
    order.tracked = names[item] ~= nil and type(amount) == "number" and amount >= 1
    if order.tracked then
        order.span = D.Begin("Auction", "ExternalPurchase", nil, true)
    else
        D.Event("debug", "Auction", "ExternalPurchaseIgnored", nil, item)
    end
end

-- A single auction's ID names what was bought. The auction house is asked once, here at the click,
-- whether this was its buyout. It does not say how many the auction holds, so only items that do
-- not stack are taken: their auctions hold one.
local function OnBid(auction, paid)
    if type(auction) ~= "number" then return end
    local old = bids[auction]
    if old then
        bids[auction] = nil
        Ignore(old, "Replaced")
    end
    if ns.ownCall then return end
    bidUntil = GetTime() + GRACE
    if ns.IsOwnAuction(auction) then return end
    local ah = C_AuctionHouse
    local info = ah.GetAuctionInfoByID and ah.GetAuctionInfoByID(auction)
    local item = info and info.itemKey and info.itemKey.itemID
    if not item or not names[item] or not paid or paid <= 0 or info.buyoutAmount ~= paid
        or C_Item.GetItemMaxStackSizeByID(item) ~= 1 or (info.quantity or 1) ~= 1 then
        D.Event("debug", "Auction", "ExternalPurchaseIgnored", nil, item)
        return
    end
    bids[auction] = { item = item, at = GetTime(), span = D.Begin("Auction", "ExternalBid", nil, true) }
end

---------------------------------------------------------------- The responses, from Auction.lua

-- A commodity purchase succeeded and was not one of ours. Returns the item that was counted.
function ns.ExternalBought()
    local order = commodity
    commodity = nil
    if order and order.tracked then return Match(order, order.amount) end
end

function ns.ExternalFailed()
    DropCommodity("Failed")
end

-- Returns the item that was counted for this auction.
function ns.ExternalBidBought(auction)
    local order = bids[auction]
    if not order then return end
    bids[auction] = nil
    return Match(order, 1)
end

function ns.ExternalMailVisited()
    if commodity then commodity.mailVisited = true end
    for _, order in pairs(bids) do order.mailVisited = true end
end

-- The auction house opened or closed: nothing still waiting is trusted.
function ns.ExternalReset()
    if commodity and GetTime() - commodity.at < GRACE then quietUntil = GetTime() + GRACE end
    DropCommodity("Reset")
    for _, order in pairs(bids) do
        IsLate(order)
        Ignore(order, "Reset")
    end
    wipe(bids)
end

---------------------------------------------------------------- Hooks

-- Only after the game's own call, which these never change or replace.
local function Hook(name, fn)
    if C_AuctionHouse and C_AuctionHouse[name] then hooksecurefunc(C_AuctionHouse, name, fn) end
end

Hook("StartCommoditiesPurchase", OnStart)
Hook("ConfirmCommoditiesPurchase", OnConfirm)
Hook("PlaceBid", OnBid)
