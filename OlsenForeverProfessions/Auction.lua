-- Buys the auction part of the shopping list, one material per click. The game wants a click for each
-- purchase, then quotes a price; it is confirmed only if it is not above what was shown.
local _, ns = ...

local FRESH = 60 -- seconds a price stays good
local PATIENCE = 8 -- seconds to wait for the auction house
local PRICEY = 1.5 -- times the last scan's price
local BY_PRICE = { { sortOrder = 0, reverseSort = false } }

local isOpen = false
local item, wanted -- being looked up or bought
local quote -- { amount, total, at }
local searchedAt
local buying -- { guide, item, amount, total, at, confirmed }
local agreed -- pressed once at a high price
local message
local skipped, usual = {}, {} -- skipped[guide][item], until the next visit

function ns.IsSkipped(guide, id)
    return skipped[guide] ~= nil and skipped[guide][id] == true
end

local function Forget()
    item, wanted, quote, searchedAt, agreed = nil, nil, nil, nil, nil
end

-- The purchase went through, or probably did: better to look in the mail than to buy twice.
local function Bought()
    ns.AddToMail(buying.item, buying.amount)
    ns.char.stocked[buying.guide.key] = true
    buying = nil
    Forget()
end

local function CancelPurchase(why)
    C_AuctionHouse.CancelCommoditiesPurchase()
    buying, message = nil, why
    Forget()
end

function ns.SetAuctionOpen(open)
    if buying then
        if buying.confirmed then Bought() else CancelPurchase() end
    end
    isOpen, message = open, nil
    Forget()
    if open then
        wipe(skipped)
        -- before our own searches can change them
        for id in pairs(ns.ITEMS) do usual[id] = ns.ScanPrice(id) end
    end
end

function ns.IsAuctionOpen()
    return isOpen
end

---------------------------------------------------------------- Prices

local function Search()
    quote, agreed = nil, nil
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then return end -- next look tries again
    searchedAt = GetTime()
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(item), BY_PRICE, false)
end

-- The game sells what does not stack in another way, which takes a choice between auctions.
function ns.IsSingle(id)
    return C_Item.GetItemMaxStackSizeByID(id) == 1
end

-- Picks the next material and keeps its price coming. Runs whenever the window refreshes.
function ns.UpdateAuction(guide, list)
    if not isOpen then return end
    if buying then
        if GetTime() - buying.at < PATIENCE then return end
        if buying.confirmed then
            print("Professions: no answer for the last purchase. Check your mail before buying more " .. ns.ITEMS[buying.item] .. ".")
            Bought()
        else
            CancelPurchase("The auction house did not answer. Try again.")
        end
    end
    local nextItem, short
    for _, entry in ipairs(list) do
        if entry.short > 0 and not entry.vendor and not ns.IsSkipped(guide, entry.item) then
            nextItem, short = entry.item, entry.short
            break
        end
    end
    if nextItem ~= item or short ~= wanted then
        Forget()
        item, wanted = nextItem, short
    end
    if item and not ns.IsSingle(item) and not quote and (not searchedAt or GetTime() - searchedAt > PATIENCE) then Search() end
end

function ns.OnAuctionResults(id)
    if not isOpen or buying or id ~= item then return end
    local amount, total = 0, 0
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
        local offer = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
        if not offer or amount >= wanted then break end
        local take = math.min(offer.quantity - (offer.numOwnerItems or 0), wanted - amount)
        if take > 0 then
            amount, total = amount + take, total + take * offer.unitPrice
        end
    end
    if quote and quote.total ~= total then agreed = nil end
    quote = { amount = amount, total = total, at = GetTime() }
end

---------------------------------------------------------------- Buying

local function Times()
    local each = usual[item]
    return each and each > 0 and quote.total / quote.amount / each or 1
end

-- The button's text, whether it can be pressed, a remark, and whether Skip makes sense.
function ns.AuctionState(guide)
    if buying then return "Buying " .. ns.ITEMS[buying.item], false end
    if not item then
        if skipped[guide] then return "Back to what you skipped", true end
        return
    end
    local name = ns.ITEMS[item]
    if ns.IsSingle(item) then
        return ("Buy %d %s yourself"):format(wanted, name), false, name .. " does not stack, so the button can't buy it. Skip it when you have it.", true
    end
    if not quote then return "Checking the price of " .. name, false, message, true end
    if quote.amount == 0 then return "No " .. name .. " for sale. Look again", true, message, true end
    local price = ns.Coins(quote.total)
    if quote.total > GetMoney() then return ("%s: not enough gold (%s)"):format(name, price), false, message, true end
    local label = ("Buy %d %s: %s"):format(quote.amount, name, price)
    if Times() >= PRICEY then
        if not agreed then label = "High price. " .. label end
        return label, true, ("%.1f times your last scan's price.%s"):format(Times(), agreed and " Press again to buy." or ""), true
    end
    return label, true, message, true
end

function ns.PressAuction(guide)
    if buying then return end
    if not item then
        skipped[guide] = nil
        return
    end
    if not quote then return end
    message = nil
    if quote.amount == 0 or GetTime() - quote.at > FRESH then
        message = quote.amount > 0 and "That price was old. Checking again." or nil
        Search()
        return
    end
    if quote.total > GetMoney() then return end
    if Times() >= PRICEY and not agreed then
        agreed = true
        return
    end
    buying = { guide = guide, item = item, amount = quote.amount, total = quote.total, at = GetTime() }
    C_AuctionHouse.StartCommoditiesPurchase(buying.item, buying.amount)
end

function ns.SkipAuction(guide)
    if buying or not item then return end
    skipped[guide] = skipped[guide] or {}
    skipped[guide][item] = true
    message = nil
    Forget()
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
    if buying then CancelPurchase("Those auctions are gone. Checking again.") end
end

function ns.OnAuctionBought()
    if buying and buying.confirmed then Bought() end
end

function ns.OnAuctionFailed()
    if not buying then return end
    buying, message = nil, "The purchase failed, so nothing was bought."
    Forget()
end
