-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- Purchases made outside the Olsen Forever pages, against the real mailbox and buying engine:
-- which are counted in the mail, which are left out, and that ours are never counted twice.
local now, frames, log = 100, {}, {}
local function noop() end
GetTime = function() return now end
GetServerTime = function() return now end
GetMoney = function() return 100000 end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
print = noop
CreateFrame = function()
    local f = { events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetScript(_, fn) self.handler = fn end
    frames[#frames + 1] = f
    return f
end
local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] and f.handler then f.handler(f, event, ...) end
    end
end
-- As in the game: the original runs first, then the hook with the same arguments.
hooksecurefunc = function(t, name, fn)
    local old = t[name]
    t[name] = function(...) old(...) fn(...) end
end

OlsenForever = { Diagnostics = setmetatable({
    Begin = function(_, name) return { name = name } end,
    Finish = function(span, outcome)
        if span and span.name:find("^External") then log[#log + 1] = span.name .. ":" .. outcome end
    end,
    Event = function(_, _, name, _, value)
        if name:find("^External") then log[#log + 1] = name .. "=" .. tostring(value) end
    end,
    Startup = function() return 0 end,
}, { __index = function() return noop end }) }

local HERB, DUST, OIL, ARROW, OTHER = 71, 72, 73, 74, 99
local stacks = { [HERB] = 20, [DUST] = 20, [OIL] = 1, [ARROW] = 200, [OTHER] = 20 }
C_Item = {
    GetItemMaxStackSizeByID = function(id) return stacks[id] end,
    IsEquippableItem = function() return false end,
    GetItemCount = function() return 0 end,
    RequestLoadItemDataByID = noop,
}
local confirms, cancels, lookups, auctions = 0, 0, 0, {}
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    GetItemKeyInfo = function(key) return { isCommodity = key.itemID == HERB or key.itemID == DUST } end,
    SendSearchQuery = noop,
    GetNumCommoditySearchResults = function() return 1 end,
    GetCommoditySearchResultInfo = function() return { quantity = 100, unitPrice = 5 } end,
    HasFullCommoditySearchResults = function() return true end,
    GetNumItemSearchResults = function() return 1 end,
    GetItemSearchResultInfo = function() return { auctionID = 600, quantity = 1, buyoutAmount = 300 } end,
    StartCommoditiesPurchase = noop,
    ConfirmCommoditiesPurchase = function() confirms = confirms + 1 end,
    CancelCommoditiesPurchase = function() cancels = cancels + 1 end,
    PlaceBid = noop,
    GetAuctionInfoByID = function(id) lookups = lookups + 1 return auctions[id] end,
}
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 1000 end } } }

local ns = { Coins = tostring }
assert(loadfile("OlsenForever/Mail.lua"))("OlsenForever", ns)
assert(loadfile("OlsenForever/Auction.lua"))("OlsenForever", ns)
assert(loadfile("OlsenForever/ExternalPurchases.lua"))("OlsenForever", ns)
OlsenForever.TrackItems({ [HERB] = "Herb", [DUST] = "Dust", [OIL] = "Oil", [ARROW] = "Arrow" })
local A, Mail = OlsenForever.Auction, OlsenForever.Mail
local heard
OlsenForever.OnTrade(function(event)
    if event == "COMMODITY_PURCHASE_SUCCEEDED" then heard = Mail.Amount(HERB) end
end)
fire("PLAYER_LOGIN")
fire("AUCTION_HOUSE_SHOW")

local function expect(records, what)
    local got = table.concat(log, " ")
    assert(got == records, what .. ": " .. got)
    wipe(log)
end
-- What the game's own auction window does.
local function outside(item, amount)
    C_AuctionHouse.StartCommoditiesPurchase(item, amount)
    C_AuctionHouse.ConfirmCommoditiesPurchase(item, amount)
end
local function succeed() fire("COMMODITY_PURCHASE_SUCCEEDED") end
local function mail() return Mail.Amount(HERB), Mail.Amount(DUST), Mail.Amount(OIL) end
local function unchanged(herb, dust, oil, what)
    local h, d, o = mail()
    assert(h == herb and d == dust and o == oil, what .. ": " .. h .. " " .. d .. " " .. o)
end

-------------------------------------------------------------------- One outside purchase
outside(HERB, 4)
assert(confirms == 1, "the game's call still runs")
expect("", "nothing is counted before the answer")
unchanged(0, 0, 0, "confirmed only")
succeed()
unchanged(4, 0, 0, "matched")
assert(heard == 4, "the listeners are told after the mail is counted")
expect("ExternalPurchaseMatched=71 ExternalPurchase:Matched", "matched")
succeed()
unchanged(4, 0, 0, "a second answer counts nothing")

outside(HERB, 1)
fire("COMMODITY_PURCHASE_FAILED")
succeed()
unchanged(4, 0, 0, "failed")
expect("ExternalPurchaseIgnored=71 ExternalPurchase:Failed", "failed")

outside(OTHER, 2)
succeed()
assert(Mail.Amount(OTHER) == 0)
expect("ExternalPurchaseIgnored=99", "untracked")

-------------------------------------------------------------------- Doubtful answers
outside(HERB, 1)
outside(DUST, 2)
succeed()
succeed()
unchanged(4, 0, 0, "overlapping")
expect("ExternalPurchaseIgnored=71 ExternalPurchase:Overlap ExternalPurchaseIgnored=72", "overlapping")
now = now + 60
outside(HERB, 1)
succeed()
unchanged(4, 0, 0, "an older answer may still be coming")
expect("ExternalPurchaseIgnored=71", "quiet")
now = now + 121
outside(HERB, 1)
succeed()
unchanged(5, 0, 0, "counting again")
expect("ExternalPurchaseMatched=71 ExternalPurchase:Matched", "counting again")

outside(HERB, 1)
now = now + 9
succeed()
unchanged(5, 0, 0, "late")
expect("ExternalPurchaseTimeout=71 ExternalPurchaseIgnored=71 ExternalPurchase:Timeout", "late")

outside(HERB, 1)
fire("MAIL_SHOW")
succeed()
fire("MAIL_CLOSED")
unchanged(5, 0, 0, "the mailbox counts it")
expect("ExternalPurchaseIgnored=71 ExternalPurchase:MailVisited", "mail visit")

outside(HERB, 1)
fire("AUCTION_HOUSE_CLOSED")
fire("AUCTION_HOUSE_SHOW")
succeed()
unchanged(5, 0, 0, "reset")
expect("ExternalPurchaseIgnored=71 ExternalPurchase:Reset", "reset")
now = now + 121

-------------------------------------------------------------------- Beside our own purchases
local client = { name = "Test" }
A.Claim(client)
local function press(item, short, blocked)
    local list = { { item = item, short = short } }
    A.Update(client, "test", list, true)
    if item == OIL then
        fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = item })
    else
        fire("COMMODITY_SEARCH_RESULTS_UPDATED", item)
    end
    A.Update(client, "test", list, true) -- the page draws the price
    A.Press(client, "test")
    assert(A.Busy() == not blocked, "purchase starts only when safe")
end
local function quote() fire("COMMODITY_PRICE_UPDATED", 5, 15) end

C_AuctionHouse.StartCommoditiesPurchase(DUST, 1)
press(HERB, 3, true)
assert(A.State(client, "test") == "Wait 8s" and A.ItemState(client, HERB) == "Wait 8s")
assert(select(7, A.OneState(client, HERB)) == "Wait 8s")
local initial = confirms
quote()
assert(confirms == initial, "a delayed external quote never authorizes our purchase")

press(HERB, 3)
quote()
succeed()
unchanged(8, 0, 0, "ours counts once")
expect("", "ours is not an outside purchase")

-- The same item and amount as ours is still somebody else's.
press(HERB, 3)
local before = confirms
C_AuctionHouse.StartCommoditiesPurchase(HERB, 3)
assert(not A.Busy() and cancels == 0, "ours is dropped and theirs is not cancelled")
quote()
assert(confirms == before, "their price is not confirmed by us")
C_AuctionHouse.ConfirmCommoditiesPurchase(HERB, 3)
succeed()
unchanged(11, 0, 0, "theirs counts once")
expect("ExternalPurchaseMatched=71 ExternalPurchase:Matched", "replaced quote")

press(HERB, 3)
C_AuctionHouse.ConfirmCommoditiesPurchase(DUST, 1) -- confirmed over our quote
assert(not A.Busy() and cancels == 0)
succeed()
unchanged(11, 0, 0, "unclear whose quote was confirmed")
expect("ExternalPurchaseIgnored=72", "confirmed over ours")
now = now + 121

press(HERB, 3)
quote()
outside(DUST, 1)
fire("COMMODITY_PRICE_UNAVAILABLE")
assert(not A.Busy() and cancels == 0, "leave both to the mailbox without cancelling theirs")
succeed()
fire("COMMODITY_PURCHASE_FAILED")
unchanged(11, 0, 0, "cannot tell which succeeded")
expect("ExternalPurchaseIgnored=72", "while ours is unanswered")
now = now + 121

press(HERB, 3)
quote()
outside(DUST, 1)
fire("COMMODITY_PURCHASE_FAILED")
succeed()
unchanged(11, 0, 0, "failure before success is also ambiguous")
expect("ExternalPurchaseIgnored=72", "mixed results in reverse order")
press(HERB, 3, true)
now = now + 121

outside(DUST, 1)
press(HERB, 3, true)
succeed()
unchanged(11, 1, 0, "wait for the outside order")
expect("ExternalPurchaseMatched=72 ExternalPurchase:Matched", "outside purchase resolved")
press(HERB, 3)
quote()
succeed()
unchanged(14, 1, 0, "safe to buy again")
now = now + 121

press(HERB, 3)
quote()
now = now + 9
A.Update(client, "test", {}, true) -- ours goes unanswered
outside(DUST, 1)
succeed()
unchanged(14, 1, 0, "that could be our late answer")
expect("ExternalPurchaseIgnored=72", "after an unanswered purchase")
now = now + 121

-------------------------------------------------------------------- Single buyouts
local function auction(id, item, quantity)
    auctions[id] = { itemKey = { itemID = item }, buyoutAmount = 300, quantity = quantity }
end
local function completed(id) fire("AUCTION_HOUSE_PURCHASE_COMPLETED", id) end

auction(501, OIL)
C_AuctionHouse.PlaceBid(501, 300)
assert(lookups == 1)
completed(0)
completed(999)
unchanged(14, 1, 0, "only its own ID counts")
completed(501)
completed(501)
unchanged(14, 1, 1, "matched buyout")
assert(lookups == 1, "nothing is read in the responses")
expect("ExternalPurchaseMatched=73 ExternalBid:Matched", "matched buyout")

auction(502, OIL)
auction(503, ARROW)
auction(504, OTHER)
auction(506, OIL, 2)
C_AuctionHouse.PlaceBid(502, 200) -- a bid, not the buyout
C_AuctionHouse.PlaceBid(503, 300) -- stacks, so the amount is unknown
C_AuctionHouse.PlaceBid(504, 300)
C_AuctionHouse.PlaceBid(505, 300) -- the auction house knows nothing of it
C_AuctionHouse.PlaceBid(506, 300)
for id = 502, 506 do completed(id) end
unchanged(14, 1, 1, "unproven buyouts")
assert(Mail.Amount(ARROW) == 0 and Mail.Amount(OTHER) == 0)
expect("ExternalPurchaseIgnored=73 ExternalPurchaseIgnored=74 ExternalPurchaseIgnored=99 "
    .. "ExternalPurchaseIgnored=nil ExternalPurchaseIgnored=73", "unproven buyouts")

auction(507, OIL)
C_AuctionHouse.PlaceBid(507, 300)
now = now + 9
completed(507)
expect("ExternalPurchaseTimeout=73 ExternalPurchaseIgnored=73 ExternalBid:Timeout", "late buyout")

auction(508, OIL)
C_AuctionHouse.PlaceBid(508, 300)
fire("MAIL_SHOW")
completed(508)
fire("MAIL_CLOSED")
expect("ExternalPurchaseIgnored=73 ExternalBid:MailVisited", "buyout and the mailbox")

auction(509, OIL)
C_AuctionHouse.PlaceBid(509, 300)
fire("AUCTION_HOUSE_CLOSED")
fire("AUCTION_HOUSE_SHOW")
completed(509)
expect("ExternalPurchaseIgnored=73 ExternalBid:Reset", "buyout and a new visit")
unchanged(14, 1, 1, "late, mailed or reset buyouts")

-- Our own buyout is never an outside one, then or later.
A.Claim(client)
local asked = lookups
press(OIL, 1)
auction(510, OTHER)
C_AuctionHouse.PlaceBid(510, 300)
completed(nil)
assert(A.Busy(), "anonymous response might belong to the outside bid")
expect("ExternalPurchaseIgnored=99", "untracked bid")
asked = asked + 1
completed(600)
unchanged(14, 1, 2, "ours counts once")
auction(600, OIL)
C_AuctionHouse.PlaceBid(600, 300)
completed(600)
unchanged(14, 1, 2, "an auction of ours is not counted again")
assert(lookups == asked)
expect("", "ours")
local original = C_AuctionHouse.StartCommoditiesPurchase
C_AuctionHouse.StartCommoditiesPurchase = function() error("simulated failure") end
assert(not pcall(press, HERB, 3) and not ns.ownCall, "API errors clear the ownership marker")
C_AuctionHouse.StartCommoditiesPurchase = original
return "External purchase checks passed"
