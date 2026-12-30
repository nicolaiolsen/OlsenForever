-- Run from AddOns with Lua 5.1. No game files or network calls.
local now, stack, requests, loads, more, bids, confirms, mail, gear = 0, nil, 0, 0, 0, 0, 0, 0, 0
local full, offers, browse, events, notify = false, {}, {}, {}
local function noop() end
GetTime = function() return now end
GetMoney = function() return 100000 end
wipe = function(t) for k in pairs(t) do t[k] = nil end end
CreateFrame = function() return { RegisterEvent = noop, SetScript = function(_, _, fn) notify = fn end } end
OlsenForever = {
    Diagnostics = { Begin = noop, Finish = noop, Count = noop, Event = function(_, _, event) events[event] = true end },
    Mail = { Add = function(_, count) mail = mail + count end },
}
C_Item = {
    GetItemMaxStackSizeByID = function() return stack end,
    IsEquippableItem = function() return false end,
    RequestLoadItemDataByID = function() loads = loads + 1 end,
}
local itemKey = { itemID = 30, itemSuffix = 1 }
local auctionID = 987
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(_, sort) requests = requests + 1 assert(sort[1].sortOrder == (stack == 1 and 4 or 0)) end,
    GetNumCommoditySearchResults = function() return #offers end,
    GetCommoditySearchResultInfo = function(_, i) return offers[i] end,
    HasFullCommoditySearchResults = function() return full end,
    RequestMoreCommoditySearchResults = function() more = more + 1 end,
    StartCommoditiesPurchase = noop, CancelCommoditiesPurchase = noop,
    ConfirmCommoditiesPurchase = function() confirms = confirms + 1 end,
    SendBrowseQuery = noop, HasFullBrowseResults = function() return true end,
    GetBrowseResults = function() return browse end,
    GetItemKeyInfo = function() return { itemName = "Ring" } end,
    GetNumItemSearchResults = function() return 1 end,
    GetItemSearchResultInfo = function() return { auctionID = auctionID, buyoutAmount = 100 } end,
    PlaceBid = function() bids = bids + 1 end,
}
local ns = { itemNames = { [10] = "Food", [20] = "Drink" }, SetMailOpen = noop, Coins = tostring }
assert(loadfile("OlsenForever/Auction.lua"))("OlsenForever", ns)
local A = OlsenForever.Auction
local client = { name = "Test" }
local function update(id) A.Update(client, "test", { { item = id, short = 5, one = true } }, true) end
ns.SetAuctionOpen(true)
A.Claim(client)
update(10)
assert(requests == 0 and loads == 1)
stack = 20
update(10)
assert(requests == 1)
offers = { { quantity = 2, unitPrice = 10 } }
ns.OnAuctionResults(20)
ns.OnAuctionResults(10)
ns.OnAuctionResults(10)
assert(more == 1 and not select(2, A.ItemState(client, 10)))
offers[2] = { quantity = 4, unitPrice = 20 }
notify(nil, "COMMODITY_SEARCH_RESULTS_ADDED", 10)
assert(select(5, A.ItemState(client, 10)) == 80)
A.Press(client, "test", 10)
ns.OnAuctionQuote(81)
assert(confirms == 0 and not A.Busy())
update(10)
ns.OnAuctionResults(10)
A.Press(client, "test", 10)
ns.OnAuctionQuote(80)
now = 9
update(10)
assert(mail == 0 and events.UncertainOnTimeout and not A.Busy())
A.Press(client, "test", 10, true)
assert(events.UncertainRetryBlocked and not A.Busy())
update(20)
full = true
ns.OnAuctionResults(20)
assert(not select(2, A.ItemState(client, 20)))
ns.OnAuctionBought()
assert(mail == 0 and events.PossibleLateCommoditySuccess)
A.Press(client, "test", 20)
ns.OnAuctionQuote(80)
ns.OnAuctionBought()
assert(mail == 5 and confirms == 2)
now = now + 121
update(10)
ns.OnAuctionResults(10)
assert(select(2, A.ItemState(client, 10)))
A.Press(client, "test", 10)
ns.OnAuctionQuote(80)
ns.SetAuctionOpen(false)
assert(mail == 5 and events.UncertainOnReset)
client.manual = true
client.onBought = function(_, key) assert(key == "30:1") gear = gear + 1 end
stack = 1
local function bid()
    ns.SetAuctionOpen(true)
    A.AddGear("30:1", 30, "Ring", "Ring", 100)
    update("30:1")
    A.CheckGear(client, "30:1")
    browse = { { itemKey = { itemID = 999 } } }
    ns.OnBrowseResults()
    assert(events.UnverifiedBrowse and not A.CheckGear(client, "30:1"))
    browse = { { itemKey = itemKey } }
    ns.OnBrowseResults()
    A.CheckGear(client, "30:1")
    ns.OnSingleResults(itemKey)
    assert(A.CheckGear(client, "30:1") == "found")
    A.Press(client, "test", "30:1")
    assert(A.Busy())
end
bid()
now = now + 9
update("30:1")
ns.OnSingleBought(999)
assert(gear == 0 and A.CheckGear(client, "30:1") == "pending")
ns.OnSingleBought(987)
ns.OnSingleBought(987)
assert(gear == 1 and bids == 1 and events.LateBidConfirmed and mail == 5)
auctionID = 988
bid()
ns.SetAuctionOpen(false)
ns.OnSingleBought(988)
assert(gear == 2 and mail == 5)
auctionID = 989
bid()
ns.SetAuctionOpen(false)
notify(nil, "MAIL_SHOW")
ns.OnSingleBought(989)
assert(gear == 2 and mail == 5)
-- Minor Wizard Oil: the player has one in mail. Buy 1 must still offer
-- a single auction at 3s 91c even when the result groups 80 at that price.
local oil, oilKey = 20744, { itemID = 20744 }
ns.itemNames[oil] = "Minor Wizard Oil"
client.manual, client.onBought = false, nil
ns.SetAuctionOpen(true)
local listings = {
    { auctionID = 1001, quantity = 80, buyoutAmount = 391 },
    { auctionID = 1002, quantity = 27, buyoutAmount = 392 },
    { auctionID = 1003, quantity = 17, buyoutAmount = 394 },
    { auctionID = 1004, quantity = 1, buyoutAmount = 300, containsOwnerItem = true },
    { auctionID = 1005, quantity = 2, buyoutAmount = 301, containsAccountItem = true },
    { quantity = 5, buyoutAmount = 302 },
    { auctionID = 1006, quantity = 0, buyoutAmount = 303 },
    { auctionID = 1007, quantity = 1 },
}
C_AuctionHouse.GetNumItemSearchResults = function(key) assert(key.itemID == oil) return #listings end
C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return listings[i] end
C_AuctionHouse.StartCommoditiesPurchase = function() error("oil used commodity purchase") end
local placed = {}
C_AuctionHouse.PlaceBid = function(id, price) table.insert(placed, { id, price }) end
local function oilSearch(short)
    A.Update(client, "test", { { item = oil, short = short, one = true } }, true)
    ns.OnSingleResults(oilKey)
end
oilSearch(0)
local usable, price = A.OneState(client, oil)
assert(usable and price == 391 and events.GroupedOffer)
assert(events.OwnAuction and events.MissingAuctionID and events.EmptyListing and events.NoBuyout)
listings[1].auctionID = 1011
A.Press(client, "test", oil, true)
assert(events.ListingChanged and #placed == 0 and not A.Busy())
oilSearch(0)
listings[1].buyoutAmount = 392
A.Press(client, "test", oil, true)
assert(#placed == 0 and not A.Busy())
listings[1].buyoutAmount = 391
oilSearch(0)
A.Press(client, "test", oil, true)
A.Press(client, "test", oil, true)
assert(#placed == 1 and placed[1][1] == 1011 and placed[1][2] == 391 and mail == 5)
ns.OnSingleBought(1011)
assert(mail == 6)
oilSearch(3)
local _, enabled, _, amount, total = A.ItemState(client, oil)
assert(events.ListingGone and enabled and amount == 1 and total == 392)
A.Press(client, "test", oil)
assert(#placed == 2 and placed[2][1] == 1002 and placed[2][2] == 392)
ns.OnSingleBought(1002)
assert(mail == 7)
-- No usable auctions, then a grouped offer above the high-price threshold.
listings[3].containsAccountItem = true
oilSearch(0)
assert(select(5, A.OneState(client, oil)))
ns.SetAuctionOpen(false)
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 200 end } } }
ns.SetAuctionOpen(true)
listings[3].containsAccountItem = false
oilSearch(0)
A.Press(client, "test", oil, true)
assert(events.AwaitingSecondClick and #placed == 2 and not A.Busy())
A.Press(client, "test", oil, true)
assert(#placed == 3 and placed[3][1] == 1003 and placed[3][2] == 394)
ns.OnSingleBought(1003)
assert(mail == 8)
-- A stale result must not make "None" permanent or trigger another bid.
local span = {}
OlsenForever.Diagnostics.Begin = function(_, name) if name == "Search" then return span end end
local grouped = 0
OlsenForever.Diagnostics.Event = function(_, _, name, parent, value)
    if name == "StaleListingResults" then assert(parent == span and value == oil) end
    if name == "GroupedOffer" then
        assert(parent == span and value == 79)
        grouped = grouped + 1
    end
    events[name] = true
end
listings = { { auctionID = 1003, quantity = 79, buyoutAmount = 394 } }
oilSearch(0)
assert(events.StaleListingResults and not select(5, A.OneState(client, oil)))
local before = requests
oilSearch(0)
assert(requests == before and not A.IsLookingUp(oil))
now = now + 9
listings[1].auctionID = 1008
oilSearch(0)
assert(requests == before + 1 and select(2, A.OneState(client, oil)) == 394 and grouped == 1)
-- A different search can evict the cached listing. Ignore its unsolicited
-- update, then refuse the click if revalidation cannot find the auction.
listings = {}
ns.OnSingleResults(oilKey)
assert(select(2, A.OneState(client, oil)) == 394)
A.Press(client, "test", oil, true)
assert(#placed == 3 and not A.Busy() and grouped == 1)
oilSearch(0)
assert(events.EmptySearch and select(5, A.OneState(client, oil)))
-- A bid the game refused can still have gone through. A second engine, so that nothing above leaks in.
Auctionator = nil
local values = {}
OlsenForever.Diagnostics.Begin = function() end
OlsenForever.Diagnostics.Event = function(_, _, name, _, value) events[name], values[name] = true, value end
local ns2 = { itemNames = { [oil] = "Minor Wizard Oil" }, SetMailOpen = noop, Coins = tostring }
assert(loadfile("OlsenForever/Auction.lua"))("OlsenForever", ns2)
local A2, client2 = OlsenForever.Auction, { name = "Second" }
local info, lastSort
local function quiet() events.AuctionErrorDuringBid, events.LateBidAfterError, events.UnmatchedBidSuccess = nil, nil, nil end
local function bidOn(auction)
    quiet()
    stack = 1
    listings = { { auctionID = auction, quantity = 1, buyoutAmount = 500 } }
    ns2.SetAuctionOpen(true)
    A2.Claim(client2)
    A2.Update(client2, "second", { { item = oil, short = 0, one = true } }, true)
    ns2.OnSingleResults(oilKey)
    A2.Press(client2, "second", oil, true)
    assert(A2.Busy(), "bid placed")
end
bidOn(2001)
notify(nil, "AUCTION_HOUSE_SHOW_ERROR", 11) -- through the event frame, with the error code
assert(not A2.Busy() and events.AuctionErrorDuringBid and values.AuctionErrorDuringBid == 11, "the code is recorded")
local before = mail
ns2.OnSingleBought(2001)
assert(mail == before + 1 and events.LateBidAfterError and values.LateBidAfterError == 2001, "a late success is credited")
quiet()
ns2.OnSingleBought(2001)
assert(mail == before + 1 and not events.LateBidAfterError and events.UnmatchedBidSuccess, "credited once")
-- Another auction ID is still unmatched.
bidOn(2002)
ns2.OnAuctionError(11)
quiet()
ns2.OnSingleBought(2003)
assert(mail == before + 1 and not events.LateBidAfterError and events.UnmatchedBidSuccess, "another ID is not ours")
-- After a mailbox visit the inbox owns it: nothing is added, and the item stays guarded.
bidOn(2004)
ns2.OnAuctionError(11)
notify(nil, "MAIL_SHOW")
ns2.OnSingleBought(2004)
assert(mail == before + 1 and events.LateBidAfterError, "the inbox counts it")
ns2.SetAuctionOpen(true)
A2.Claim(client2)
A2.Update(client2, "second", { { item = oil, short = 0, one = true } }, true)
events.UncertainRetryBlocked = nil
ns2.OnSingleResults(oilKey)
A2.Press(client2, "second", oil, true)
assert(not A2.Busy() and events.UncertainRetryBlocked, "the item waits for the mailbox")
-- A refusal that is too old no longer counts.
now = now + 121
bidOn(2005)
ns2.OnAuctionError(11)
now = now + 121
quiet()
ns2.OnSingleBought(2005)
assert(mail == before + 1 and not events.LateBidAfterError and events.UnmatchedBidSuccess, "expired")

-- A zero ID follows a commodity purchase. A missing ID can be a late bid even when idle.
bidOn(2006)
ns2.OnAuctionError(11)
ns2.OnSingleBought(0)
bidOn(2007)
ns2.OnAuctionError(11)
ns2.OnSingleBought(nil)
assert(events.AmbiguousBidSuccess and mail == before + 1, "anonymous success while idle credits neither bid")
local function checkGuard()
    events.UncertainRetryBlocked = nil
    A2.Press(client2, "second", oil, true)
    assert(events.UncertainRetryBlocked and not A2.Busy(), "each unresolved candidate blocks a retry")
end
checkGuard()
ns2.OnSingleBought(2006)
checkGuard()
ns2.OnSingleBought(2007)
assert(mail == before + 3, "both exact receipts counted")

bidOn(2008)
ns2.OnAuctionError(11)
bidOn(2009)
ns2.OnSingleBought(nil)
ns2.OnSingleBought(2008)
ns2.OnSingleBought(2008)
assert(mail == before + 4 and A2.Busy(), "repeated late receipt counted once, newer bid still pending")
ns2.OnSingleBought(2009)
assert(mail == before + 5 and not A2.Busy(), "newer bid credited independently")

-- Commodity or item: the auction house's item key info decides, the stack size only without it.
C_AuctionHouse.GetItemKeyInfo = function() return info end
C_AuctionHouse.SendSearchQuery = function(_, sort) lastSort = sort[1].sortOrder end
local function sorted(id, size, keyInfo)
    stack, info, lastSort, events.AwaitingItemData = size, keyInfo, nil, nil
    ns2.SetAuctionOpen(true)
    A2.Claim(client2)
    A2.Update(client2, "second", { { item = id, short = 5, one = true } }, true)
    return lastSort
end
assert(sorted(51, 20, nil) == 0, "no item key info: the stack size says commodity")
assert(sorted(52, 1, nil) == 4, "no item key info: the stack size says item")
assert(sorted(53, 20, { isCommodity = false }) == 4, "the item key info says item, whatever the stack")
assert(sorted(54, 1, { isCommodity = true }) == 0, "the item key info says commodity, whatever the stack")
assert(sorted(55, nil, { isCommodity = true }) == 0 and not events.AwaitingItemData, "no need to wait for the stack size")
assert(sorted(56, nil, nil) == nil and events.AwaitingItemData, "nothing known: wait for item data")
C_AuctionHouse.GetItemKeyInfo = nil
assert(sorted(57, 1, nil) == 4, "a game without the call falls back to the stack size")
return "Auction checks passed"
