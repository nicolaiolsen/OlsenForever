-- Run from AddOns with Lua 5.1. Exercise the real page, planner and auction queue.
local function noop() end
local clock, scans, steps, reads, paints, sent = 0, 0, 0, 0, 0, {}
local invalidations = 0
local dbChanged, buttons, hooks, changes = nil, {}, {}, nil
local function widget()
    return setmetatable({
        SetShown = function(self, on) self.shown = on end,
        IsShown = function(self) return self.shown end,
        IsVisible = function() return true end,
        GetWidth = function() return 400 end,
        CreateTexture = function() return widget() end,
        HookScript = function(_, event, fn) hooks[event] = fn end,
        SetScript = function(_, event, fn) if event == "OnEvent" then changes = fn end end,
        Fill = function() paints = paints + 1 end,
    }, { __index = function() return noop end })
end
CreateFrame, tinsert, tremove = widget, table.insert, table.remove
function wipe(t) for k in pairs(t) do t[k] = nil end end
function Mixin(t, mix) for k,v in pairs(mix) do t[k] = v end return t end
function GetTime() return clock end
function GetMoney() return 100000 end
function UnitClass() return "Mage", "MAGE" end
function UnitLevel() return 22 end
function UnitXP() return 0 end
function UnitXPMax() return 100 end
GetInventoryItemID = noop
C_SpellBook = { IsSpellKnown = function() return false end }
C_Item = {
    GetItemMaxStackSizeByID = function() return 20 end,
    GetItemIconByID = noop,
    GetItemCount = function() reads = reads + 1 return 0 end,
}
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) table.insert(sent, key.itemID) end,
    GetNumCommoditySearchResults = function() return 1 end,
    GetCommoditySearchResultInfo = function() return { quantity = 100, unitPrice = 2 } end,
}
local perItem = {}
Auctionator = { API = { v1 = {
    RegisterForDBUpdate = function(_, fn) dbChanged = fn end,
    GetAuctionPriceByItemID = function(_, id)
        scans = scans + 1
        perItem[id] = (perItem[id] or 0) + 1
        if id % 3 ~= 0 then return 10 end
    end,
} } }
local core = { itemNames = {}, Coins = tostring }
OlsenForever = {
    Diagnostics = { Load = noop, Begin = noop, Finish = noop, Event = noop,
        Count = function(_, name)
            if name == "SelectionPasses" then steps = steps + 1 end
            if name == "ScanInvalidations" then invalidations = invalidations + 1 end
        end },
    TrackItems = function(names) core.itemNames = names end,
    Mail = { Amount = function() return 0 end },
    UI = {
        TEXT = {}, SOFT = {}, ACCENT = {}, Text = widget, HoverWash = noop, SetLit = noop, Coins = tostring,
        CreateButton = function(_, _, label, click)
            buttons[label] = click
            local b = widget()
            b.label = widget()
            return b
        end,
        CreatePriceButton = widget,
        CreateScroller = function() local c = widget() c.sheet = widget() return c end,
    },
}
local ns = { char = { lists = {}, picks = {}, amounts = {}, batch = {}, hours = 3 } }
local function loadModule(path, target) assert(loadfile(path .. ".lua"))("Test", target) end
loadModule("OlsenForeverConsumables/Items", ns)
loadModule("OlsenForever/Auction", core)
loadModule("OlsenForeverConsumables/Plan", ns)
loadModule("OlsenForeverConsumables/Tab", ns)
local A = OlsenForever.Auction
-- Only displayed rows may enter the queue, in display order. Cache misses count too.
for _, view in ipairs({ "coming", "other", "endgame" }) do
    for _, unfold in ipairs({ false, true }) do
        perItem, steps = {}, 0
        local now, side, all = ns.Lists(view, setmetatable({}, { __index = function() return unfold end }))
        local index = 0
        local function check(rows)
            for _, row in ipairs(rows) do index = index + 1 assert(all[index] == row) end
        end
        check(now.items)
        for _, group in ipairs(side) do
            check(group.items)
            for _, sum in ipairs(group.sums or {}) do if unfold then check(sum.rows) end end
        end
        assert(steps == 1 and index == #all)
        for _, n in pairs(perItem) do assert(n == 1) end
    end
end
local shared = { { best = { item = 1, chain = "stone", weapons = 1 } },
    { best = { item = 1, chain = "stone", weapons = 1 } } }
for i = 1, 2 do
    local group = ns.Groups(22, shared, true)[1]
    assert(#group.items == 1 and group.items[1].weapons == 2 and shared[1].best.weapons == 1)
end
core.SetAuctionOpen(true)
local frame = widget()
ns.BuildPage(frame)
steps, scans, reads = 0, 0, 0
hooks.OnShow()
assert(steps == 1 and #sent == 1 and scans > 0 and reads > 0)
local before, counts, painted = scans, reads, paints
core.OnAuctionResults(sent[1])
ns.Refresh("COMMODITY_SEARCH_RESULTS_UPDATED")
hooks.OnUpdate(frame, 0.6)
assert(steps == 1 and reads == counts and scans == before and paints > painted and #sent == 2)
buttons.Endgame()
buttons.Other()
assert(steps == 3)
dbChanged()
dbChanged()
assert(invalidations == 1)
ns.Refresh("Timer")
assert(steps == 4)
clock = 11
ns.Refresh("Timer")
assert(steps == 5)
changes(nil, "GET_ITEM_INFO_RECEIVED", 900009, true)
ns.Refresh("Timer")
assert(steps == 5)
changes(nil, "GET_ITEM_INFO_RECEIVED", sent[1], true)
changes(nil, "GET_ITEM_INFO_RECEIVED", sent[2], true)
assert(steps == 5)
ns.Refresh("Timer")
assert(steps == 6)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "MAIL_INBOX_UPDATE", "COMMODITY_PURCHASE_SUCCEEDED",
    "AUCTION_HOUSE_PURCHASE_COMPLETED", "AmountChanged", "RankChanged", "BracketToggled", "PLAYER_EQUIPMENT_CHANGED" }) do
    local old = steps
    ns.Refresh(event)
    assert(steps == old + 1, event)
end
hooks.OnHide()
-- Switching views drops a hidden wait, and late results cannot displace the new lookup.
local client = { visibleOrder = true }
A.Claim(client)
local now = { item = 900001, short = 0, one = true }
local function change(id)
    A.Update(client, "test", { now, { item = id, short = 2, one = true, extra = true } }, true)
end
change(900002)
assert(sent[#sent] == now.item)
core.OnAuctionResults(now.item)
change(900002)
assert(sent[#sent] == 900002)
change(900003)
assert(sent[#sent] == 900003)
core.OnAuctionResults(900002)
assert(A.IsLookingUp(900003))
core.OnAuctionResults(900003)
local paid
C_AuctionHouse.StartCommoditiesPurchase = function(id, n) assert(id == 900003 and n == 2) end
C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, n) paid = id assert(n == 2) end
OlsenForever.Mail.Add = function(id, n) assert(id == paid and n == 2) end
A.Press(client, "test", 900003)
assert(not A.Busy(), "without a scan price the first press only asks")
A.Press(client, "test", 900003)
change(900004)
assert(A.Busy() and sent[#sent] == 900003)
core.OnAuctionQuote(4)
core.OnAuctionBought()
assert(paid == 900003 and not A.Busy())
change(900004)
assert(sent[#sent] == 900004)
-- The old behavior for non-Consumables clients still favors shortages.
A.Release(client)
local other = {}
A.Claim(other)
A.Update(other, "other", { { item = 900005, short = 0, one = true },
    { item = 900006, short = 1, extra = true } }, true)
assert(sent[#sent] == 900006)
return "Consumables checks passed"
