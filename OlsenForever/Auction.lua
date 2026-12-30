-- Buys what a module's list is short of. The game wants a click for each purchase. What stacks
-- is bought by amount: the game quotes a price, which is confirmed only if it is not above what
-- was shown. What does not stack is bought one auction per click, at the price shown.
-- A price far above your last scan's, or one with no scan price to hold it against, takes a second
-- press.
--
-- Only one purchase can run at a time, so the modules share this. Each passes a `client`,
-- { name, onBought(key, item, amount), buyText }, and a `key` for the list, which keeps what was
-- skipped. A list holds { item, short, vendor, extra, one } in the order to buy. Vendor items are
-- left alone; extra ones are bought only by their own button, never by the one that goes down the
-- list. An entry with `one` can also be bought one at a time, even when nothing is short.
--
-- Gear comes in versions ("of the Gorilla") that share an item number, so a module that buys gear
-- names each version with Auction.AddGear and uses that key, a string, where others use a number.
local _, ns = ...
local D = OlsenForever.Diagnostics

local Auction = {}
OlsenForever.Auction = Auction

local FRESH = 180 -- seconds a price stays good
local PATIENCE = 8 -- seconds to wait for the auction house
local PRICEY = 1.5 -- times the last scan's price
local BY_PRICE = { { sortOrder = 0, reverseSort = false } } -- for what stacks
local BY_BUYOUT = { { sortOrder = 4, reverseSort = false } } -- for the rest
local NO_SCAN = "No scan price. Press again to buy."

local names = ns.itemNames
local isOpen = false
local holder -- the client that has the auction house to itself
local wants = {} -- wants[item] = how many the list on screen is short of; 0 = only the price of one
local current -- the first item of that list to buy
local quotes = {} -- quotes[item] = { wanted, amount, total, at, auction, one = { amount, total, at, auction } }
local loading = {} -- last item data request, independent of price throttling
local asked = {} -- asked[item] = when its price was last looked up
local lookup -- { item, at }, the price being looked up; one at a time
local agreed = {} -- agreed[item]: the quote or offer of one pressed once at a high or unknown price
local asking, askingKey, askingCurrent -- only one displayed offer may await confirmation
local buying -- { client, key, item, amount, total, at, single, auction, confirmed }
local uncertain = {} -- keyed by the same item/version as wants, across auction visits
local pendingCommodity -- commodity receipts carry no ID, do not overlap unresolved orders
local GRACE = 120 -- give the mailbox time to catch up after an unanswered purchase
local gone = {} -- auctions already bought, which old results may still show
local refused = {} -- refused[auction] = { order, untilTime }: bids the game refused, in case one still went through
local kinds = {} -- kinds[item] = true when the auction house sells it one auction at a time; it never changes
local message
local skipped, usual = {}, {} -- skipped[key][item], until the next visit
local gear = {} -- gear[key] = { item, base, name }, for this visit
local versions = {} -- versions[key] = the auction house's own key for that gear, once found
local throttled = false -- a lookup or bid waited for the game's throttle since it was last ready
local outdated = false -- listeners were told of a change that no page has drawn yet
local unseen = false -- the same, for a change other than a price, such as bags, mail or a purchase
local drawn = {} -- drawn[item] = the quote the page on screen shows, as of its last Update

function Auction.IsSkipped(key, id)
    return skipped[key] ~= nil and skipped[key][id] == true
end

local function Name(id)
    return gear[id] and gear[id].name or names[id]
end

-- Drops an item's price, so that it is looked up again.
local function Forget(id)
    quotes[id], asked[id], agreed[id] = nil, nil, nil
end

local function EndLookup(reason)
    if not lookup then return end
    local span = lookup.span
    if reason == "Timeout" then D.Event("warning", "Auction", "SearchTimeout", span) end
    D.Finish(span, reason)
    lookup = nil
    return span
end

-- Drops also clear the retry delay. A completed quote keeps it.
local function DropLookup(reason)
    if lookup then asked[lookup.item] = nil end
    return EndLookup(reason or "Dropped")
end

-- A submitted bid or a locally assumed purchase isn't a receipt from the server.
local function EndPurchase(outcome, level, value)
    local span = buying.span
    D.Event(level or "warning", "Auction", outcome, span, value)
    D.Finish(span, outcome)
    return span
end

local function Credit(done)
    if done.auction then gone[done.auction] = true end
    if not done.gear then OlsenForever.Mail.Add(done.item, done.amount) end -- gear keeps its own count
    Forget(done.item)
    if done.client.onBought then done.client.onBought(done.key, done.item, done.amount) end
end

local function Bought(outcome, level)
    local span = EndPurchase(outcome, level)
    local done = buying
    buying = nil
    Credit(done)
    return span
end

local function CancelPurchase(why, outcome, value)
    local span = EndPurchase(outcome, nil, value)
    if not buying.single then C_AuctionHouse.CancelCommoditiesPurchase() end
    Forget(buying.item)
    buying, message = nil, why
    return span
end

-- The server may have accepted the purchase. Keep the retry guard separate
-- from ownership, even if the player switches pages or reopens the auction house.
local function Pending(id)
    local order = uncertain[id]
    if order and GetTime() >= order.untilTime then
        uncertain[id] = nil
        if pendingCommodity == id then pendingCommodity = nil end
        D.Event("debug", "Auction", "UncertainExpired", nil, order.auction)
        order = nil
    end
    -- Keep refused bids keyed only by auction ID. Several may be for the same item.
    if not order and next(refused) then
        for auction, entry in pairs(refused) do
            if GetTime() >= entry.untilTime then
                refused[auction] = nil
            elseif entry.ambiguous and entry.order.item == id then
                return entry.order
            end
        end
    end
    return order
end

-- Is the item sold one auction at a time (true), or as a commodity (false)? nil while unknown.
-- The auction house's own item key info knows. Without it (not loaded yet), the stack size is the guess.
local function IsSingle(id)
    if gear[id] then return true end
    if kinds[id] ~= nil then return kinds[id] end
    local size = C_Item.GetItemMaxStackSizeByID(id)
    if C_AuctionHouse and C_AuctionHouse.MakeItemKey and C_AuctionHouse.GetItemKeyInfo then
        local info = C_AuctionHouse.GetItemKeyInfo(C_AuctionHouse.MakeItemKey(id))
        if info and type(info.isCommodity) == "boolean" then
            kinds[id] = not info.isCommodity
            -- A stacking item sold one auction at a time would be priced per auction. Worth seeing.
            if kinds[id] and size and size > 1 then D.Event("debug", "Auction", "StackingSingleItem", nil, id) end
        end
    end
    if kinds[id] ~= nil then return kinds[id] end
    if not size or size < 1 then return nil end
    return size == 1
end

local function Blocked(id)
    if Pending(id) then return id end
    if pendingCommodity and Pending(pendingCommodity) and IsSingle(id) ~= true then return pendingCommodity end
end

local function Unanswered(outcome)
    local order = buying
    EndPurchase(outcome)
    order.span, order.untilTime = nil, GetTime() + GRACE
    uncertain[order.item], buying = order, nil
    if not order.single then pendingCommodity = order.item end
    Forget(order.item)
    local reason = outcome == "AmbiguousCommodity" and "Overlapping orders for " or "No answer for "
    print("Olsen Forever: " .. reason .. Name(order.item) .. ". Check your mail before trying again.")
end

---------------------------------------------------------------- Purchases made elsewhere

-- ExternalPurchases.lua watches them. These tell it what is ours, and keep the two apart.

local function OwnCall(fn, ...)
    ns.ownCall = true
    local ok, err = pcall(fn, ...)
    ns.ownCall = nil
    if not ok then error(err, 0) end
end

function ns.OverlapCommodity()
    if buying and buying.confirmed and not buying.single then
        Unanswered("AmbiguousCommodity")
    end
end

-- The game has one commodity quote, and another purchase has just taken it. Ours is dropped
-- without cancelling, which would cancel theirs.
function ns.OnOtherQuote()
    if not buying or buying.single then return end
    if buying.confirmed then
        buying.otherQuote = true
        return
    end
    EndPurchase("QuoteReplaced")
    Forget(buying.item)
    buying, message = nil, "Another purchase replaced this one. Nothing was bought."
    return true
end

-- Could a commodity response still be for a purchase of ours?
function ns.CommodityUnresolved()
    if buying and not buying.single then return true end
    return pendingCommodity ~= nil and Pending(pendingCommodity) ~= nil
end

function ns.IsOwnAuction(auction)
    if gone[auction] or refused[auction] or buying and buying.auction == auction then return true end
    for _, order in pairs(uncertain) do
        if order.auction == auction then return true end
    end
    return false
end

function ns.SetAuctionOpen(open)
    if ns.ExternalReset then ns.ExternalReset() end
    if buying then
        if buying.confirmed then Unanswered("UncertainOnReset") else CancelPurchase(nil, "CancelledOnReset") end
    end
    EndLookup("Reset")
    isOpen, message, current = open, nil, nil
    wipe(wants)
    wipe(quotes)
    wipe(asked)
    wipe(agreed)
    wipe(gear)
    wipe(versions)
    if open then
        for id in pairs(uncertain) do Pending(id) end -- discard expired guards
        for id, entry in pairs(refused) do
            if GetTime() >= entry.untilTime then refused[id] = nil end
        end
        wipe(skipped)
        wipe(usual)
        -- before our own searches can change them
        for id in pairs(names) do usual[id] = Auction.ScanPrice(id) end
    end
end

function Auction.IsOpen()
    return isOpen
end

-- Makes one version of a piece of gear known for this visit: its item number, the item's name, the
-- name with the suffix, and the price of your last scan.
function Auction.AddGear(key, item, base, name, price)
    if not isOpen then return end
    gear[key] = gear[key] or { item = item, base = base, name = name }
    usual[key] = price
end

---------------------------------------------------------------- Whose turn

-- A client that is on screen can keep the others from buying until it lets go.
function Auction.Claim(client)
    if holder == client then return end
    holder = client
    message, current = nil, nil
    wipe(agreed)
    DropLookup()
end

function Auction.Release(client)
    if holder == client then Auction.Claim(nil) end
end

local function MayBuy(client)
    return holder == nil or holder == client
end

---------------------------------------------------------------- Prices

-- Auctionator's price from your last scan, if you use it.
function Auction.ScanPrice(id)
    if not (Auctionator and Auctionator.API and Auctionator.API.v1) then return end
    D.Count("Auction", "HistoricalPrices")
    return Auctionator.API.v1.GetAuctionPriceByItemID("Olsen Forever", id)
end

-- Gear that was not named with AddGear could be any version, so that is left to you.
local function IsYours(id)
    return not gear[id] and IsSingle(id) and C_Item.IsEquippableItem(id)
end

local function HasQuote(id)
    return quotes[id] ~= nil and quotes[id].wanted == wants[id]
end

-- Looks up one missing price. Returns whether there was one to look up.
local function LookUp(id)
    if Pending(id) or IsYours(id) or HasQuote(id) or (asked[id] and GetTime() - asked[id] <= PATIENCE) then return false end
    local single = IsSingle(id)
    if single == nil then
        if loading[id] and GetTime() - loading[id] < PATIENCE then return false end
        loading[id] = GetTime()
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        D.Event("debug", "Auction", "AwaitingItemData", nil, id)
        return false
    end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then
        D.Count("Auction", "ThrottledAttempts")
        D.Event("trace", "Auction", "SearchThrottled")
        throttled = true
        return true -- next look tries again
    end
    asked[id] = GetTime()
    lookup = { item = id, at = asked[id] }
    if gear[id] and not versions[id] then -- first find out which versions there are
        local span = D.Begin("Auction", "Browse", nil, "request")
        lookup.span = span
        D.Count("Auction", "BrowseAttempts")
        D.Event("debug", "Auction", "BrowseAttempt", span, gear[id].item)
        C_AuctionHouse.SendBrowseQuery({ searchString = gear[id].base, sorts = {}, filters = {}, itemClassFilters = {} })
        D.Count("Auction", "BrowseReturns")
        D.Event("debug", "Auction", "BrowseReturned", span)
        return true
    end
    local itemKey = versions[id] or C_AuctionHouse.MakeItemKey(id)
    local sort = single and BY_BUYOUT or BY_PRICE
    local span = D.Begin("Auction", "Search", nil, "request")
    lookup.span = span
    D.Count("Auction", "SearchAttempts")
    D.Event("debug", "Auction", "SearchAttempt", span, gear[id] and gear[id].item or id)
    C_AuctionHouse.SendSearchQuery(itemKey, sort, false)
    D.Count("Auction", "SearchReturns")
    D.Event("debug", "Auction", "SearchReturned", span)
    return true
end

-- Picks the next item and keeps its price coming, or with `all` the price of each item the list
-- is short of. Call it whenever the window refreshes.
function Auction.Update(client, key, list, all)
    -- The page calling this draws what it gets next. Its prices are the ones a click may buy.
    outdated, unseen = false, false
    wipe(drawn)
    for id, quote in pairs(quotes) do drawn[id] = quote end
    if not isOpen then return end
    if buying then
        if GetTime() - buying.at < PATIENCE then return end
        if buying.confirmed then
            Unanswered("UncertainOnTimeout")
        else
            CancelPurchase("The auction house did not answer. Try again.", "QuoteTimeout")
        end
    end
    if not MayBuy(client) then return end
    current = nil
    wipe(wants)
    for _, entry in ipairs(list) do
        if entry.one and not entry.vendor then wants[entry.item] = 0 end
        if entry.short > 0 and not entry.vendor then
            wants[entry.item] = entry.short
            if not current and not entry.extra and not Auction.IsSkipped(key, entry.item) then current = entry.item end
        end
    end

    if asking and agreed[asking] and (key ~= askingKey or current ~= askingCurrent
        or wants[asking] == nil or quotes[asking].wanted ~= wants[asking]) then
        agreed[asking] = nil
    end
    if client.manual then return end -- Gear advances its own finite queue, only after Search.
    -- Consumables can change views mid-search. Stop waiting for a hidden
    -- row without cancelling any purchase or bypassing the game's throttle.
    if client.visibleOrder and lookup and not wants[lookup.item] then DropLookup("Hidden") end
    if lookup and GetTime() - lookup.at <= PATIENCE then return end
    if lookup then EndLookup("Timeout") end
    if current and LookUp(current) or not all then return end
    if client.visibleOrder then
        -- Now first, including its Buy 1 buttons, then the displayed side.
        for _, entry in ipairs(list) do
            if entry.item ~= current and wants[entry.item] and LookUp(entry.item) then return end
        end
        return
    end
    for _, entry in ipairs(list) do
        if entry.short > 0 and wants[entry.item] and LookUp(entry.item) then return end
    end
    for _, entry in ipairs(list) do
        if wants[entry.item] == 0 and LookUp(entry.item) then return end
    end
end

-- Is this still what was agreed to?
local function SameOffer(a, b)
    return a.amount == b.amount and a.total == b.total and a.auction == b.auction
end

-- `each` is the price of the cheapest one, nil if there is none. `empty` is only for a complete,
-- timely search that found nothing to buy.
local function SetQuote(id, amount, total, each, auction, itemKey, empty)
    local span
    if lookup and lookup.item == id then
        span = EndLookup(each and "Priced" or "NoOffer")
    end
    local now, old = GetTime(), quotes[id]
    local quote = { wanted = wants[id], amount = amount, total = total, at = now, auction = auction, itemKey = itemKey,
        empty = empty }
    if each then quote.one = { amount = 1, total = each, at = now, auction = auction, itemKey = itemKey } end
    if old and agreed[id] then -- still agreed if price, amount and listing are the same
        if agreed[id] == old and SameOffer(old, quote) then
            agreed[id] = quote
        elseif agreed[id] == old.one and quote.one and SameOffer(old.one, quote.one) then
            agreed[id] = quote.one
        else
            agreed[id] = nil
        end
    end
    quotes[id] = quote
    return span
end

-- The answer to a search by name. Remembers the version that was asked for, whose auctions are
-- looked up next, or that there is none.
local function ReadBrowse()
    local id = lookup and lookup.item
    if not isOpen or not gear[id] or versions[id] or not lookup.answered then return end
    local waiting, related = false, false
    for _, result in ipairs(C_AuctionHouse.GetBrowseResults()) do
        if result.itemKey.itemID == gear[id].item then
            related = true
            local info = C_AuctionHouse.GetItemKeyInfo(result.itemKey)
            if not info or not info.itemName then
                waiting = true -- the game asks for its name and tells when it comes
            elseif info.itemName == gear[id].name then
                versions[id] = result.itemKey
                return DropLookup("VersionFound")
            end
        end
    end
    if waiting then return end
    if C_AuctionHouse.HasFullBrowseResults() then
        -- A complete list with no matching base item may belong to another
        -- query. Let the manual queue report "No reply" if nothing matches.
        if not related then
            D.Event("debug", "Auction", "UnverifiedBrowse", lookup.span)
            return
        end
        return SetQuote(id, 0, 0)
    else
        local span = lookup.span
        D.Count("Auction", "MoreBrowseAttempts")
        D.Event("debug", "Auction", "MoreBrowseAttempt", span)
        C_AuctionHouse.RequestMoreBrowseResults()
        D.Count("Auction", "MoreBrowseReturns")
        D.Event("debug", "Auction", "MoreBrowseReturned", span)
    end
end

function ns.OnBrowseResults()
    -- Browse events carry no request ID. Only a matching name identifies a version.
    local candidate = lookup and gear[lookup.item] and not versions[lookup.item]
    if candidate then lookup.answered = true end
    local request = ReadBrowse()
    D.Event("trace", "Auction", candidate and "BrowseCandidate" or "UnmatchedBrowseResults", request)
    return request
end
ns.OnItemName = ReadBrowse

-- Gear never starts a search from a redraw or an expired Buy button.
function Auction.ResetGear(client)
    if holder ~= client then return end
    DropLookup()
    for id in pairs(gear) do
        Forget(id)
        versions[id] = nil
    end
    message = nil
end

function Auction.Busy()
    return buying ~= nil
end

-- One price of an item that stacks, for a manual client's own button: looks it up again each
-- press. The item must be in the client's list with `one`.
function Auction.CheckItem(client, id)
    if holder ~= client or buying or not isOpen or gear[id] or not wants[id] then return end
    if lookup then
        if GetTime() - lookup.at <= PATIENCE then return end
        DropLookup("Timeout")
    end
    Forget(id)
    LookUp(id)
end

-- Whether this item's price is being looked up now.
function Auction.IsLookingUp(id)
    return lookup ~= nil and lookup.item == id and GetTime() - lookup.at <= PATIENCE
end

function Auction.CheckGear(client, id, pause)
    if holder ~= client or buying or not isOpen then return end
    -- Without a piece to check, only a gear lookup is dropped: CheckItem's may still be coming.
    if lookup and lookup.item ~= id and (id or gear[lookup.item]) then DropLookup() end
    if not id or not gear[id] or not wants[id] then return end
    if Pending(id) then return "pending" end
    if HasQuote(id) then return quotes[id].amount > 0 and "found" or "missing" end
    if lookup then
        if GetTime() - lookup.at <= PATIENCE then return end
        DropLookup("Timeout")
        return "timeout"
    end
    if not pause then LookUp(id) end
end

function ns.OnAuctionResults(id)
    if not lookup or lookup.item ~= id then
        D.Event("trace", "Auction", "UnmatchedCommodityResults")
        return
    end
    local wanted = wants[id]
    if not isOpen or not wanted or IsSingle(id) ~= false or buying and buying.item == id then return end
    local amount, total, each = 0, 0, nil
    local rows = C_AuctionHouse.GetNumCommoditySearchResults(id)
    for i = 1, rows do
        if each and amount >= wanted then break end
        local offer = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
        if not offer or not offer.quantity or not offer.unitPrice then return end
        local others = offer.quantity - (offer.numOwnerItems or 0)
        if others > 0 then
            local take = math.min(others, wanted - amount)
            each = each or offer.unitPrice
            amount, total = amount + take, total + take * offer.unitPrice
        end
    end
    -- An incomplete page can still cover the whole requested amount.
    local ah = C_AuctionHouse
    if (not each or amount < wanted) and ah.HasFullCommoditySearchResults
        and not ah.HasFullCommoditySearchResults(id) then
        D.Event("debug", "Auction", "PartialCommodityResults", lookup.span, rows)
        if ah.RequestMoreCommoditySearchResults and lookup.more ~= rows then
            lookup.more = rows
            ah.RequestMoreCommoditySearchResults(id)
        end
        return
    end
    local empty = not each and ah.HasFullCommoditySearchResults ~= nil and ah.HasFullCommoditySearchResults(id)
        and GetTime() - lookup.at <= PATIENCE
    return SetQuote(id, amount, total, each, nil, nil, empty)
end

-- The item or gear key that search results are for.
local function KeyOf(itemKey)
    if not itemKey then return end
    for id, version in pairs(versions) do
        if version.itemID == itemKey.itemID and version.itemLevel == itemKey.itemLevel and version.itemSuffix == itemKey.itemSuffix then
            return id
        end
    end
    return itemKey.itemID
end

-- Is this auction really the version that was asked for?
local function IsVersion(id, offer)
    local name = gear[id] and offer.itemLink and C_Item.GetItemNameByID(offer.itemLink)
    return not name or name == gear[id].name
end

local function Cheapest(id, itemKey, search)
    -- Non-stackable items can group multiple auctions at the same buyout.
    -- The auction ID buys one. Keep Gear's version-specific filter unchanged.
    local best, rejected
    local rows = C_AuctionHouse.GetNumItemSearchResults(itemKey)
    for i = 1, rows do
        local offer = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        local reason
        if not offer then reason = "MissingRow"
        elseif not offer.auctionID or offer.auctionID <= 0 then reason = "MissingAuctionID"
        elseif (offer.buyoutAmount or 0) <= 0 then reason = "NoBuyout"
        elseif offer.containsOwnerItem or offer.containsAccountItem then reason = "OwnAuction"
        elseif gone[offer.auctionID] then reason = "ListingGone"
        elseif (offer.quantity or 1) < 1 then reason = "EmptyListing"
        elseif gear[id] and (offer.quantity or 1) ~= 1 then reason = "GroupedGear"
        elseif not IsVersion(id, offer) then reason = "WrongVersion"
        elseif not best or offer.buyoutAmount < best.buyoutAmount then best = offer end
        if reason and search then
            rejected = rejected or {}
            rejected[reason] = (rejected[reason] or 0) + 1
        end
    end
    if search then
        -- SearchAttempt carries the item ID on this same span. A click only
        -- validates the displayed auction and should not repeat these counts.
        if rejected then
            for reason, count in pairs(rejected) do D.Event("debug", "Auction", reason, search.span, count) end
        end
        if rows == 0 then D.Event("debug", "Auction", "EmptySearch", search.span, itemKey.itemID) end
        if best and (best.quantity or 1) > 1 then
            D.Event("debug", "Auction", "GroupedOffer", search.span, best.quantity)
        end
    end
    -- A row that is old or unreadable leaves open whether there is really nothing to buy.
    local doubtful = rejected ~= nil
        and (rejected.ListingGone or rejected.MissingRow or rejected.MissingAuctionID or rejected.EmptyListing) ~= nil
    return best, rejected and rejected.ListingGone == rows, doubtful
end

-- The same for what does not stack: the cheapest auction.
function ns.OnSingleResults(itemKey)
    local id = KeyOf(itemKey)
    if not lookup or lookup.item ~= id then
        D.Event("trace", "Auction", "UnmatchedItemResults")
        return
    end
    if not isOpen or not wants[id] or not IsSingle(id) or buying and buying.item == id then return end
    local best, stale, doubtful = Cheapest(id, itemKey, lookup)
    if stale and not gear[id] then
        -- The server can echo the just-bought auction. Keep the retry delay
        -- but leave the price unknown so the queue can check again.
        D.Event("debug", "Auction", "StaleListingResults", lookup.span, itemKey.itemID)
        return EndLookup("Stale")
    end
    local price = best and best.buyoutAmount
    local ah = C_AuctionHouse
    local empty = not best and not doubtful and not gear[id] and ah.HasFullItemSearchResults ~= nil
        and ah.HasFullItemSearchResults(itemKey) and GetTime() - lookup.at <= PATIENCE
    return SetQuote(id, best and 1 or 0, price or 0, price, best and best.auctionID, itemKey, empty)
end

-- True only when a complete live search found nothing this client could buy: never for an old,
-- partial, unreadable, unanswered or pending one. It does not start a search.
function Auction.ConfirmedEmpty(client, id)
    local quote = quotes[id]
    if not (isOpen and MayBuy(client) and quote and quote.empty) then return false end
    if GetTime() - quote.at > FRESH or lookup and lookup.item == id then return false end
    return not (buying and buying.item == id) and not Pending(id)
end

local function HasScanPrice(id)
    return (usual[id] or 0) > 0
end

-- How many times the last scan's price a quote or offer is.
local function Times(id, quote)
    local each = usual[id]
    return each and each > 0 and quote.total / quote.amount / each or 1
end

-- How many items are left to buy, without the skipped ones, and about what they cost.
function Auction.Left(key, list, plannedPrices)
    local count, cost = 0, 0
    for _, entry in ipairs(list) do
        if entry.short > 0 and not entry.vendor and not entry.extra and not Auction.IsSkipped(key, entry.item) then
            local quote = quotes[entry.item]
            local each = quote and quote.amount > 0 and quote.total / quote.amount or nil
            if not each then
                if plannedPrices then each = entry.estimatePrice else each = Auction.ScanPrice(entry.item) end
            end
            count, cost = count + 1, cost + (each or 0) * entry.short
        end
    end
    return count, math.floor(cost)
end

---------------------------------------------------------------- Buying

local function ExternalWait(id)
    if not ns.ExternalCommodityPending then return end
    local seconds = ns.ExternalCommodityPending()
    if seconds and IsSingle(id) == false then return "Wait " .. seconds .. "s" end
end

-- The main button's text, whether it can be pressed, a remark and whether Skip makes sense.
function Auction.State(client, key)
    if buying then return "Buying " .. Name(buying.item), false end
    if not MayBuy(client) then return "Busy with " .. holder.name, false end
    local remark = message
    if remark == NO_SCAN and not agreed[asking] then remark = nil end -- what was asked about changed
    if not current then
        if skipped[key] then return "Back to what you skipped", true, remark end
        return nil, false, remark
    end
    local name = Name(current)
    local wait = ExternalWait(current)
    if wait then return wait, false, "Waiting for another auction order to clear.", true end
    local pending = Blocked(current)
    if pending then
        return "Check mail for " .. Name(pending), false, "Awaiting confirmation. You can skip this item.", true
    end
    if IsYours(current) then
        return ("Buy %d %s yourself"):format(wants[current], name), false, "The button can't buy gear. Skip it when you have it.", true
    end
    if not HasQuote(current) then return "Checking the price of " .. name, false, remark, true end
    local quote = quotes[current]
    if quote.amount == 0 then return "No " .. name .. " for sale. Look again", true, remark, true end
    local price = ns.Coins(quote.total)
    if quote.total > GetMoney() then return ("%s: not enough gold (%s)"):format(name, price), false, remark, true end
    local label = (client.buyText or "Buy %d %s: %s"):format(quote.amount, name, price)
    if Times(current, quote) >= PRICEY then
        if agreed[current] ~= quote then label = "High price. " .. label end
        if remark ~= NO_SCAN then
            remark = ("%.1f times your last scan's price.%s"):format(Times(current, quote),
                agreed[current] == quote and " Press again to buy." or "")
        end
    end
    return label, true, remark, true
end

-- For a button of one item: its text, whether it can be pressed, whether the price is high, how
-- many it buys and what they cost.
function Auction.ItemState(client, id)
    if (wants[id] or 0) == 0 or IsYours(id) or not MayBuy(client) then return end
    local wait = ExternalWait(id)
    if wait then return wait, false end
    if Blocked(id) then return "Check mail", false end
    if buying and buying.item == id then return "Buying", false end
    if not HasQuote(id) then return "...", false end
    local quote = quotes[id]
    if quote.amount == 0 then return "None", not buying end
    local high = Times(id, quote) >= PRICEY
    local text = ns.Coins(quote.total)
    if agreed[id] == quote then text = "Sure?" end
    return text, not buying and quote.total <= GetMoney(), high, quote.amount, quote.total
end

-- For a button that buys one more: whether it can be pressed, the price if known, whether that is
-- high, whether it was pressed once at a high price, whether there is none for sale,
-- whether a previous purchase is pending, and an optional countdown for an outside order.
function Auction.OneState(client, id)
    local wait = ExternalWait(id)
    if wait then return false, nil, nil, nil, false, true, wait end
    if Blocked(id) then return false, nil, nil, nil, false, true end
    local offer = wants[id] and not IsYours(id) and MayBuy(client) and HasQuote(id) and quotes[id].one
    if not offer then return false, nil, nil, nil, HasQuote(id) end
    return not buying and offer.total <= GetMoney(), offer.total, Times(id, offer) >= PRICEY, agreed[id] == offer
end

-- Buys `id`, or the next item on the list without it. With `one` a single one, whatever is short.
function Auction.Press(client, key, id, one)
    if buying then D.Event("debug", "Auction", "PurchasePending") return end
    if not isOpen then D.Event("debug", "Auction", "AuctionClosed") return end
    if not MayBuy(client) then D.Event("debug", "Auction", "OtherClientActive") return end
    if not id and not current then
        D.Event("debug", "Auction", "NoCurrentItem")
        skipped[key] = nil
        return
    end
    id = id or current
    if asking and asking ~= id then agreed[asking] = nil end
    -- Pages redraw on the frame after a change. A click before that saw an old price or amount
    -- for this item; the page's own refresh after the click shows the new one for the next press.
    -- Prices that came in for other items do not hold it up.
    if outdated and (unseen or quotes[id] ~= drawn[id]) then
        D.Count("Auction", "OutdatedClicks")
        D.Event("debug", "Auction", "DisplayOutdated")
        return
    end
    if Blocked(id) then D.Event("debug", "Auction", "UncertainRetryBlocked") return end
    if not wants[id] then D.Event("debug", "Auction", "ItemNotListed") return end
    if not HasQuote(id) then D.Event("debug", "Auction", "NoCurrentQuote") return end
    local quote = quotes[id]
    if one then quote = quote.one end
    if not quote then D.Event("debug", "Auction", "NoSingleQuote") return end
    if not one and quote.wanted == 0 then D.Event("debug", "Auction", "NothingNeeded") return end
    message = nil
    if quote.amount == 0 or GetTime() - quote.at > FRESH then
        D.Event("debug", "Auction", quote.amount == 0 and "NoStock" or "QuoteExpired")
        message = gear[id] and "That price expired. Refresh prices." or quote.amount > 0 and "That price was old. Checking again." or nil
        Forget(id)
        return
    end
    if quote.total > GetMoney() then D.Event("debug", "Auction", "InsufficientMoney") return end
    if quote.auction then
        if not C_AuctionHouse.IsThrottledMessageSystemReady() then
            D.Event("debug", "Auction", "BidThrottled")
            throttled = true
            message = "Auction house busy. Press Buy again when ready."
            return
        end
        local keyToCheck = quote.itemKey
        if gear[id] then keyToCheck = versions[id] end
        local offer = keyToCheck and IsSingle(id) and Cheapest(id, keyToCheck)
        if not offer or offer.auctionID ~= quote.auction or offer.buyoutAmount ~= quote.total then
            D.Event("info", "Auction", "ListingChanged")
            Forget(id)
            message = gear[id] and "The listing changed. Refresh prices before buying."
                or "The listing changed. Check the new price before buying."
            return
        end
    end
    if not quote.auction and ns.ExternalCommodityPending and ns.ExternalCommodityPending() then
        agreed[id] = nil
        return
    end
    local unpriced = not HasScanPrice(id)
    if (unpriced or Times(id, quote) >= PRICEY) and agreed[id] ~= quote then
        if unpriced then
            D.Event("info", "Auction", "MissingPriceConfirmation", nil, gear[id] and gear[id].item or id)
            message = NO_SCAN
        else
            D.Event("info", "Auction", "AwaitingSecondClick")
        end
        asking, askingKey, askingCurrent = id, key, current
        agreed[id] = quote
        return
    end
    DropLookup()
    buying = {
        client = client, key = key, item = id, amount = quote.amount, total = quote.total, at = GetTime(),
        auction = quote.auction, single = quote.auction ~= nil, gear = gear[id] ~= nil,
        span = D.Begin("Auction", "Purchase", nil, true),
    }
    -- A normal API return does not confirm the purchase. Only response events can do that.
    local span = buying.span
    D.Event("info", "Auction", buying.single and "BidAttempt" or "QuoteAttempt", span,
        gear[id] and gear[id].item or id)
    D.Event("debug", "Auction", "Quantity", span, buying.amount)
    if buying.single then
        buying.confirmed = true -- there is no second step: it costs exactly this
        D.Count("Auction", "BidAttempts")
        D.Event("debug", "Auction", "BidAttemptID", span, buying.auction)
        OwnCall(C_AuctionHouse.PlaceBid, buying.auction, buying.total)
        D.Count("Auction", "BidReturns")
        D.Event("debug", "Auction", "BidReturned", span)
    else
        D.Count("Auction", "QuoteAttempts")
        OwnCall(C_AuctionHouse.StartCommoditiesPurchase, id, buying.amount)
        D.Count("Auction", "QuoteReturns")
        D.Event("debug", "Auction", "QuoteReturned", span)
    end
end

function Auction.Skip(client, key)
    if buying or not current or not MayBuy(client) then return end
    skipped[key] = skipped[key] or {}
    skipped[key][current] = true
    message = nil
    agreed[current] = nil
end

function ns.OnAuctionQuote(total)
    if ns.ExternalQuoteAnswered then ns.ExternalQuoteAnswered() end
    if not buying or buying.confirmed then
        D.Event("debug", "Auction", "UnmatchedQuote")
        return
    end
    if not total or total > buying.total then
        return CancelPurchase("The price went up, so nothing was bought. Checking again.",
            total and "PriceIncreased" or "QuoteMissing")
    end
    local span = buying.span
    D.Event("info", "Auction", "ConfirmationAttempt", span)
    D.Count("Auction", "ConfirmationAttempts")
    buying.confirmed, buying.at = true, GetTime()
    OwnCall(C_AuctionHouse.ConfirmCommoditiesPurchase, buying.item, buying.amount)
    D.Count("Auction", "ConfirmationReturns")
    D.Event("debug", "Auction", "ConfirmationReturned", span)
    return span
end

function ns.OnAuctionUnavailable()
    if ns.ExternalQuoteAnswered then ns.ExternalQuoteAnswered() end
    if buying and not buying.single and not buying.otherQuote then
        return CancelPurchase("Those auctions are gone. Checking again.", "QuoteUnavailable")
    end
    D.Event("debug", "Auction", "UnmatchedUnavailable")
end

function ns.OnAuctionBought()
    if buying and buying.confirmed and not buying.single then return Bought("CommoditySuccess", "info") end
    -- No item or request ID accompanies this event. Do not assign it to an old order.
    if pendingCommodity and Pending(pendingCommodity) then
        pendingCommodity = nil
        D.Event("info", "Auction", "PossibleLateCommoditySuccess")
        return
    end
    if ns.ExternalBought then
        local item, span = ns.ExternalBought()
        if item then
            Forget(item) -- what is for sale has changed
            return span
        end
    end
    D.Event("debug", "Auction", "UnmatchedCommoditySuccess")
end

function ns.OnAuctionFailed()
    if ns.ExternalFailed then ns.ExternalFailed() end
    if not buying or buying.single then
        pendingCommodity = nil
        D.Event("debug", "Auction", "UnmatchedCommodityFailure")
        return
    end
    local span = EndPurchase("CommodityFailed")
    Forget(buying.item)
    buying, message = nil, "The purchase failed, so nothing was bought."
    return span
end

function ns.OnSingleBought(auction)
    if auction and ns.ExternalBidBought then
        local item, span = ns.ExternalBidBought(auction)
        if item then
            gone[auction] = true
            Forget(item)
            return span
        end
    end
    if not auction then
        -- An anonymous response cannot distinguish a current bid from a late one.
        local ambiguous = false
        for _, entry in pairs(refused) do
            if GetTime() < entry.untilTime then
                if not entry.ambiguous then
                    entry.ambiguous = true
                    entry.untilTime = GetTime() + GRACE
                end
                ambiguous = true
            end
        end
        if ambiguous then
            D.Event("debug", "Auction", "AmbiguousBidSuccess")
            return
        end
    end
    if not auction and buying and buying.single then
        if ns.ExternalBidPossible and ns.ExternalBidPossible() then
            D.Event("debug", "Auction", "AmbiguousBidSuccess")
            return
        end
        for id, order in pairs(uncertain) do
            if order.auction and Pending(id) then
                D.Event("debug", "Auction", "AmbiguousBidSuccess")
                return
            end
        end
    end
    if buying and buying.single and (not auction or auction == buying.auction) then
        return Bought(auction and "BidMatched" or "BidSuccessWithoutID", "info")
    end
    -- A commodity purchase is followed by this event with auction ID 0. It confirms
    -- nothing on its own, so it is not an unmatched bid.
    if not auction or auction == 0 then
        D.Event("debug", "Auction", "PurchaseCompletedWithoutID")
        return
    end
    -- Only an exact auction ID can resolve a late bid. After a mailbox visit,
    -- let the inbox own reconciliation: the item might already have been counted.
    for id, order in pairs(uncertain) do
        if order.auction == auction and Pending(id) == order then
            uncertain[id] = nil
            gone[auction] = true
            D.Event("info", "Auction", "LateBidConfirmed", nil, auction)
            if not order.mailVisited then
                Credit(order)
            else
                -- A partial inbox may still hide this auction. Keep the retry guard.
                uncertain[id] = order
                order.auction = nil
            end
            return
        end
    end
    -- A bid the game refused can still have gone through. Same rules as a late bid above.
    local late = refused[auction]
    if late then
        refused[auction] = nil
        if GetTime() < late.untilTime then
            local order = late.order
            gone[auction] = true
            D.Event("info", "Auction", "LateBidAfterError", nil, auction)
            if not order.mailVisited then
                Credit(order)
            elseif not Pending(order.item) then
                order.auction, order.span, order.untilTime = nil, nil, GetTime() + GRACE
                uncertain[order.item] = order
            end
            return
        end
    end
    D.Event("debug", "Auction", "UnmatchedBidSuccess", nil, auction)
end

function ns.OnAuctionError(code)
    if not (buying and buying.single) then
        D.Event("debug", "Auction", "UnmatchedAuctionError")
        return
    end
    -- Gone for the next search, but the bid may still succeed: a late success is credited.
    gone[buying.auction] = true
    refused[buying.auction] = { order = buying, untilTime = GetTime() + GRACE }
    return CancelPurchase(gear[buying.item] and "The auction house refused. Refresh prices before buying."
        or "The auction house refused, so nothing was bought. Checking for another.", "AuctionErrorDuringBid",
        type(code) == "number" and code or nil)
end

---------------------------------------------------------------- Events, for the mailbox too

local listeners = {}

-- fn(event) runs after the auction house, mailbox or bags changed and this is up to date.
-- Results that change nothing here are not passed on, and later results in the same frame are
-- left out until a page has drawn. A listener should draw on its next frame, which sees them all.
function OlsenForever.OnTrade(fn)
    tinsert(listeners, fn)
end

local handlers = {
    AUCTION_HOUSE_SHOW = function() ns.SetAuctionOpen(true) end,
    AUCTION_HOUSE_CLOSED = function() ns.SetAuctionOpen(false) end,
    COMMODITY_SEARCH_RESULTS_UPDATED = ns.OnAuctionResults,
    COMMODITY_SEARCH_RESULTS_ADDED = ns.OnAuctionResults,
    ITEM_SEARCH_RESULTS_UPDATED = ns.OnSingleResults,
    AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = ns.OnBrowseResults,
    AUCTION_HOUSE_BROWSE_RESULTS_ADDED = ns.OnBrowseResults,
    ITEM_KEY_ITEM_INFO_RECEIVED = ns.OnItemName,
    COMMODITY_PRICE_UPDATED = function(_, total) return ns.OnAuctionQuote(total) end,
    COMMODITY_PRICE_UNAVAILABLE = ns.OnAuctionUnavailable,
    COMMODITY_PURCHASE_SUCCEEDED = ns.OnAuctionBought,
    COMMODITY_PURCHASE_FAILED = ns.OnAuctionFailed,
    AUCTION_HOUSE_PURCHASE_COMPLETED = ns.OnSingleBought,
    AUCTION_HOUSE_SHOW_ERROR = ns.OnAuctionError,
    AUCTION_HOUSE_THROTTLED_SYSTEM_READY = function() throttled = false end, -- the listeners go on with the next price
    MAIL_SHOW = function()
        for _, order in pairs(uncertain) do order.mailVisited = true end
        for _, entry in pairs(refused) do entry.order.mailVisited = true end
        if ns.ExternalMailVisited then ns.ExternalMailVisited() end
        ns.SetMailOpen(true)
    end,
    MAIL_INBOX_UPDATE = function() ns.ScanMail() end,
    MAIL_CLOSED = function() ns.SetMailOpen(false) end,
    BAG_UPDATE_DELAYED = function() ns.MailToBags() end,
}

-- Results also answer the game's and other addons' searches, and come in bursts. Checked before
-- the handler runs: true when it cannot change anything here, so the listeners are not told.
-- Each mirrors its handler's first test. Every other event reaches the listeners after its handler.
local function Ours(id) return lookup ~= nil and lookup.item == id end
local function Browsing() return lookup ~= nil and gear[lookup.item] ~= nil and not versions[lookup.item] end
local results = {
    COMMODITY_SEARCH_RESULTS_UPDATED = function(id) return not Ours(id) end,
    COMMODITY_SEARCH_RESULTS_ADDED = function(id) return not Ours(id) end,
    ITEM_SEARCH_RESULTS_UPDATED = function(itemKey) return not Ours(KeyOf(itemKey)) end,
    AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = function() return not Browsing() end,
    AUCTION_HOUSE_BROWSE_RESULTS_ADDED = function() return not Browsing() end,
    ITEM_KEY_ITEM_INFO_RECEIVED = function() return not (Browsing() and lookup.answered) end,
    AUCTION_HOUSE_THROTTLED_SYSTEM_READY = function() return not throttled end,
}

local toldAt -- GetTime() when the listeners were last told; the game keeps it for a whole frame

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        local started = D.Startup("Core")
        for name in pairs(handlers) do pcall(self.RegisterEvent, self, name) end -- in case Forever lacks one
        D.Ready("Core", started)
        return
    end
    -- Only registered names are recorded. Event arguments can contain private values.
    -- The handler is the single authority on which request a response resolves.
    -- Time its local work separately from the request wait and listener refreshes.
    D.Count("Auction", "EventsReceived")
    local dispatch = D.Begin("Auction", event, nil, "response")
    local quiet = results[event] ~= nil and results[event](...)
    local request = handlers[event](...)
    D.Finish(dispatch, "Done", request)
    if quiet then
        D.Count("Auction", "NotificationsSkipped")
        D.Event("trace", "Auction", "NotificationSkipped", dispatch)
        return
    end
    -- A result in the same frame as the last notice, with no page drawn since, is already
    -- covered: the pages draw on the next frame and see it then.
    if results[event] and outdated and toldAt == GetTime() then
        D.Count("Auction", "NotificationsMerged")
        D.Event("trace", "Auction", "NotificationMerged", dispatch)
        return
    end
    outdated, toldAt = true, GetTime()
    if not results[event] then unseen = true end
    D.Count("Auction", "Notifications")
    local notify = D.Begin("Auction", "Notify", dispatch)
    for _, fn in ipairs(listeners) do fn(event) end
    D.Finish(notify, "Done")
end)
