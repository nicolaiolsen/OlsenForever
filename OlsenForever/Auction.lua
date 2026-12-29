-- Buys what a module's list is short of. The game wants a click for each purchase. What stacks
-- is bought by amount: the game quotes a price, which is confirmed only if it is not above what
-- was shown. What does not stack is bought one auction per click, at the price shown.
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

local Auction = {}
OlsenForever.Auction = Auction

local FRESH = 180 -- seconds a price stays good
local PATIENCE = 8 -- seconds to wait for the auction house
local PRICEY = 1.5 -- times the last scan's price
local BY_PRICE = { { sortOrder = 0, reverseSort = false } } -- for what stacks
local BY_BUYOUT = { { sortOrder = 4, reverseSort = false } } -- for the rest

local names = ns.itemNames
local isOpen = false
local holder -- the client that has the auction house to itself
local wants = {} -- wants[item] = how many the list on screen is short of; 0 = only the price of one
local current -- the first item of that list to buy
local quotes = {} -- quotes[item] = { wanted, amount, total, at, auction, one = { amount, total, at, auction } }
local asked = {} -- asked[item] = when its price was last looked up
local lookup -- { item, at }, the price being looked up; one at a time
local agreed = {} -- agreed[item]: the quote or offer of one that was pressed once at a high price
local buying -- { client, key, item, amount, total, at, single, auction, confirmed }
local gone = {} -- auctions already bought, which old results may still show
local message
local skipped, usual = {}, {} -- skipped[key][item], until the next visit
local gear = {} -- gear[key] = { item, base, name }, for this visit
local versions = {} -- versions[key] = the auction house's own key for that gear, once found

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

-- Stops waiting for a price, so that it cannot hold up what comes next.
local function DropLookup()
    if lookup then asked[lookup.item] = nil end
    lookup = nil
end

-- The purchase went through, or probably did: better to look in the mail than to buy twice.
local function Bought()
    local done = buying
    buying = nil
    if done.auction then gone[done.auction] = true end
    if not gear[done.item] then OlsenForever.Mail.Add(done.item, done.amount) end -- gear keeps its own count
    Forget(done.item)
    if done.client.onBought then done.client.onBought(done.key, done.item, done.amount) end
end

local function CancelPurchase(why)
    if not buying.single then C_AuctionHouse.CancelCommoditiesPurchase() end
    Forget(buying.item)
    buying, message = nil, why
end

-- A submitted gear bid is not proof of delivery. Never create a saved purchase on silence.
local function GearUnanswered()
    local why = "No answer for " .. Name(buying.item) .. ". Check your mail before trying again."
    print("Olsen Forever: " .. why)
    CancelPurchase(why)
end

function ns.SetAuctionOpen(open)
    if buying then
        if gear[buying.item] then GearUnanswered()
        elseif buying.confirmed then Bought() else CancelPurchase() end
    end
    isOpen, message, current, lookup = open, nil, nil, nil
    wipe(wants)
    wipe(quotes)
    wipe(asked)
    wipe(agreed)
    wipe(gear)
    wipe(versions)
    if open then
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
    return Auctionator.API.v1.GetAuctionPriceByItemID("Olsen Forever", id)
end

local function IsSingle(id)
    return gear[id] ~= nil or C_Item.GetItemMaxStackSizeByID(id) == 1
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
    if IsYours(id) or HasQuote(id) or (asked[id] and GetTime() - asked[id] <= PATIENCE) then return false end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then return true end -- next look tries again
    asked[id] = GetTime()
    lookup = { item = id, at = asked[id] }
    if gear[id] and not versions[id] then -- first find out which versions there are
        C_AuctionHouse.SendBrowseQuery({ searchString = gear[id].base, sorts = {}, filters = {}, itemClassFilters = {} })
        return true
    end
    C_AuctionHouse.SendSearchQuery(versions[id] or C_AuctionHouse.MakeItemKey(id), IsSingle(id) and BY_BUYOUT or BY_PRICE, false)
    return true
end

-- Picks the next item and keeps its price coming, or with `all` the price of each item the list
-- is short of. Call it whenever the window refreshes.
function Auction.Update(client, key, list, all)
    if not isOpen then return end
    if buying then
        if GetTime() - buying.at < PATIENCE then return end
        if gear[buying.item] then
            GearUnanswered()
            return
        end
        if buying.confirmed then
            print("Olsen Forever: no answer for the last purchase. Check your mail before buying more " .. Name(buying.item) .. ".")
            Bought()
            return -- the list still counts it as missing
        end
        CancelPurchase("The auction house did not answer. Try again.")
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

    if client.manual then return end -- Gear advances its own finite queue, only after Search.
    if lookup and GetTime() - lookup.at <= PATIENCE then return end
    lookup = nil
    if current and LookUp(current) or not all then return end
    for _, entry in ipairs(list) do
        if entry.short > 0 and wants[entry.item] and LookUp(entry.item) then return end
    end
    for _, entry in ipairs(list) do
        if wants[entry.item] == 0 and LookUp(entry.item) then return end
    end
end

-- `each` is the price of the cheapest one, nil if there is none.
local function SetQuote(id, amount, total, each, auction)
    if lookup and lookup.item == id then lookup = nil end
    local now, old = GetTime(), quotes[id]
    local quote = { wanted = wants[id], amount = amount, total = total, at = now, auction = auction }
    if each then quote.one = { amount = 1, total = each, at = now, auction = auction } end
    if old and agreed[id] then -- still agreed if the price is the same
        if agreed[id] == old and old.total == total then
            agreed[id] = quote
        elseif agreed[id] == old.one and old.one.total == each then
            agreed[id] = quote.one
        else
            agreed[id] = nil
        end
    end
    quotes[id] = quote
end

-- The answer to a search by name. Remembers the version that was asked for, whose auctions are
-- looked up next, or that there is none.
local function ReadBrowse()
    local id = lookup and lookup.item
    if not isOpen or not gear[id] or versions[id] or not lookup.answered then return end
    local waiting = false
    for _, result in ipairs(C_AuctionHouse.GetBrowseResults()) do
        if result.itemKey.itemID == gear[id].item then
            local info = C_AuctionHouse.GetItemKeyInfo(result.itemKey)
            if not info then
                waiting = true -- the game asks for its name and tells when it comes
            elseif info.itemName == gear[id].name then
                versions[id] = result.itemKey
                DropLookup()
                return
            end
        end
    end
    if waiting then return end
    if C_AuctionHouse.HasFullBrowseResults() then
        SetQuote(id, 0, 0)
    else
        C_AuctionHouse.RequestMoreBrowseResults()
    end
end

function ns.OnBrowseResults()
    if lookup then lookup.answered = true end
    ReadBrowse()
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
        DropLookup()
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
    if HasQuote(id) then return quotes[id].amount > 0 and "found" or "missing" end
    if lookup then
        if GetTime() - lookup.at <= PATIENCE then return end
        DropLookup()
        return "timeout"
    end
    if not pause then LookUp(id) end
end

function ns.OnAuctionResults(id)
    local wanted = wants[id]
    if not isOpen or not wanted or IsSingle(id) or buying and buying.item == id then return end
    local amount, total, each = 0, 0, nil
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
        local offer = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
        if not offer or each and amount >= wanted then break end
        local others = offer.quantity - (offer.numOwnerItems or 0)
        if others > 0 then
            local take = math.min(others, wanted - amount)
            each = each or offer.unitPrice
            amount, total = amount + take, total + take * offer.unitPrice
        end
    end
    SetQuote(id, amount, total, each)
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

local function Cheapest(id, itemKey)
    local best
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local offer = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        local price = offer and offer.buyoutAmount or 0
        if price > 0 and (not gear[id] or offer.auctionID) and (offer.quantity or 1) == 1
            and not offer.containsOwnerItem and not gone[offer.auctionID] and IsVersion(id, offer)
            and (not best or price < best.buyoutAmount) then
            best = offer
        end
    end
    return best
end

-- The same for what does not stack: the cheapest auction.
function ns.OnSingleResults(itemKey)
    local id = KeyOf(itemKey)
    if gear[id] and (not lookup or lookup.item ~= id) then return end
    if not isOpen or not wants[id] or not IsSingle(id) or buying and buying.item == id then return end
    local best = Cheapest(id, itemKey)
    local price = best and best.buyoutAmount
    SetQuote(id, best and 1 or 0, price or 0, price, best and best.auctionID)
end

-- How many times the last scan's price a quote or offer is.
local function Times(id, quote)
    local each = usual[id]
    return each and each > 0 and quote.total / quote.amount / each or 1
end

-- How many items are left to buy, without the skipped ones, and about what they cost.
function Auction.Left(key, list)
    local count, cost = 0, 0
    for _, entry in ipairs(list) do
        if entry.short > 0 and not entry.vendor and not entry.extra and not Auction.IsSkipped(key, entry.item) then
            local quote = quotes[entry.item]
            local each = quote and quote.amount > 0 and quote.total / quote.amount or Auction.ScanPrice(entry.item) or 0
            count, cost = count + 1, cost + each * entry.short
        end
    end
    return count, math.floor(cost)
end

---------------------------------------------------------------- Buying

-- For the button that goes down the list: its text, whether it can be pressed, a remark, and
-- whether Skip makes sense.
function Auction.State(client, key)
    if buying then return "Buying " .. Name(buying.item), false end
    if not MayBuy(client) then return "Busy with " .. holder.name, false end
    if not current then
        if skipped[key] then return "Back to what you skipped", true, message end
        return nil, false, message
    end
    local name = Name(current)
    if IsYours(current) then
        return ("Buy %d %s yourself"):format(wants[current], name), false, "The button can't buy gear. Skip it when you have it.", true
    end
    if not HasQuote(current) then return "Checking the price of " .. name, false, message, true end
    local quote = quotes[current]
    if quote.amount == 0 then return "No " .. name .. " for sale. Look again", true, message, true end
    local price = ns.Coins(quote.total)
    if quote.total > GetMoney() then return ("%s: not enough gold (%s)"):format(name, price), false, message, true end
    local label = (client.buyText or "Buy %d %s: %s"):format(quote.amount, name, price)
    if Times(current, quote) >= PRICEY then
        if agreed[current] ~= quote then label = "High price. " .. label end
        return label, true, ("%.1f times your last scan's price.%s"):format(Times(current, quote), agreed[current] == quote and " Press again to buy." or ""), true
    end
    return label, true, message, true
end

-- For a button of one item: its text, whether it can be pressed, whether the price is high, how
-- many it buys and what they cost.
function Auction.ItemState(client, id)
    if (wants[id] or 0) == 0 or IsYours(id) or not MayBuy(client) then return end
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
-- high, whether it was pressed once at a high price, and whether there is none for sale.
function Auction.OneState(client, id)
    local offer = wants[id] and not IsYours(id) and MayBuy(client) and HasQuote(id) and quotes[id].one
    if not offer then return false, nil, nil, nil, HasQuote(id) end
    return not buying and offer.total <= GetMoney(), offer.total, Times(id, offer) >= PRICEY, agreed[id] == offer
end

-- Buys `id`, or the next item on the list without it. With `one` a single one, whatever is short.
function Auction.Press(client, key, id, one)
    if buying or not isOpen or not MayBuy(client) then return end
    if not id and not current then
        skipped[key] = nil
        return
    end
    id = id or current
    if not wants[id] or not HasQuote(id) then return end
    local quote = quotes[id]
    if one then quote = quote.one end
    if not quote or not one and quote.wanted == 0 then return end
    message = nil
    if quote.amount == 0 or GetTime() - quote.at > FRESH then
        message = gear[id] and "That price expired. Refresh prices." or quote.amount > 0 and "That price was old. Checking again." or nil
        Forget(id)
        return
    end
    if quote.total > GetMoney() then return end
    if gear[id] then
        if not C_AuctionHouse.IsThrottledMessageSystemReady() then
            message = "Auction house busy. Press Buy again when ready."
            return
        end
        local offer = versions[id] and Cheapest(id, versions[id])
        if not offer or offer.auctionID ~= quote.auction or offer.buyoutAmount ~= quote.total then
            Forget(id)
            message = "The listing changed. Refresh prices before buying."
            return
        end
    end
    if Times(id, quote) >= PRICEY and agreed[id] ~= quote then
        agreed[id] = quote
        return
    end
    DropLookup()
    buying = {
        client = client, key = key, item = id, amount = quote.amount, total = quote.total, at = GetTime(),
        auction = quote.auction, single = quote.auction ~= nil,
    }
    if buying.single then
        buying.confirmed = true -- there is no second step: it costs exactly this
        C_AuctionHouse.PlaceBid(buying.auction, buying.total)
    else
        C_AuctionHouse.StartCommoditiesPurchase(id, buying.amount)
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
    if not buying or buying.confirmed then return end
    if not total or total > buying.total then
        CancelPurchase("The price went up, so nothing was bought. Checking again.")
        return
    end
    buying.confirmed, buying.at = true, GetTime()
    C_AuctionHouse.ConfirmCommoditiesPurchase(buying.item, buying.amount)
end

function ns.OnAuctionUnavailable()
    if buying and not buying.single then CancelPurchase("Those auctions are gone. Checking again.") end
end

function ns.OnAuctionBought()
    if buying and buying.confirmed and not buying.single then Bought() end
end

function ns.OnAuctionFailed()
    if not buying or buying.single then return end
    Forget(buying.item)
    buying, message = nil, "The purchase failed, so nothing was bought."
end

function ns.OnSingleBought(auction)
    if buying and buying.single and (not auction or auction == buying.auction) then Bought() end
end

function ns.OnAuctionError()
    if not (buying and buying.single) then return end
    gone[buying.auction] = true
    CancelPurchase(gear[buying.item] and "The auction house refused. Refresh prices before buying."
        or "The auction house refused, so nothing was bought. Checking for another.")
end

---------------------------------------------------------------- Events, for the mailbox too

local listeners = {}

-- fn(event) runs after the auction house, mailbox or bags changed and this is up to date.
function OlsenForever.OnTrade(fn)
    tinsert(listeners, fn)
end

local handlers = {
    AUCTION_HOUSE_SHOW = function() ns.SetAuctionOpen(true) end,
    AUCTION_HOUSE_CLOSED = function() ns.SetAuctionOpen(false) end,
    COMMODITY_SEARCH_RESULTS_UPDATED = function(id) ns.OnAuctionResults(id) end,
    ITEM_SEARCH_RESULTS_UPDATED = function(itemKey) ns.OnSingleResults(itemKey) end,
    AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = function() ns.OnBrowseResults() end,
    AUCTION_HOUSE_BROWSE_RESULTS_ADDED = function() ns.OnBrowseResults() end,
    ITEM_KEY_ITEM_INFO_RECEIVED = function() ns.OnItemName() end,
    COMMODITY_PRICE_UPDATED = function(_, total) ns.OnAuctionQuote(total) end,
    COMMODITY_PRICE_UNAVAILABLE = function() ns.OnAuctionUnavailable() end,
    COMMODITY_PURCHASE_SUCCEEDED = function() ns.OnAuctionBought() end,
    COMMODITY_PURCHASE_FAILED = function() ns.OnAuctionFailed() end,
    AUCTION_HOUSE_PURCHASE_COMPLETED = function(auction) ns.OnSingleBought(auction) end,
    AUCTION_HOUSE_SHOW_ERROR = function() ns.OnAuctionError() end,
    AUCTION_HOUSE_THROTTLED_SYSTEM_READY = function() end, -- the listeners go on with the next price
    MAIL_SHOW = function() ns.SetMailOpen(true) end,
    MAIL_INBOX_UPDATE = function() ns.ScanMail() end,
    MAIL_CLOSED = function() ns.SetMailOpen(false) end,
    BAG_UPDATE_DELAYED = function() ns.MailToBags() end,
}

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        for name in pairs(handlers) do pcall(self.RegisterEvent, self, name) end -- in case Forever lacks one
        return
    end
    handlers[event](...)
    for _, fn in ipairs(listeners) do fn(event) end
end)
