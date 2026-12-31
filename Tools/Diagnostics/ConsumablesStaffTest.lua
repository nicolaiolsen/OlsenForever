-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- Staff scrolls without a staff: left out of every list, estimate, price lookup, search and
-- purchase, while the settings keep them. Real planner, page and auction queue.
local function noop() end
local sent, bought, priced, counted, mail = {}, {}, {}, {}, {}
local hooks, onEvent, buyAll = {}, nil, nil
local equipped -- the item in the main hand

local function widget()
    return setmetatable({
        SetShown = function(self, on) self.shown = on end,
        IsShown = function(self) return self.shown end,
        IsVisible = function() return true end,
        GetWidth = function() return 400 end,
        CreateTexture = function() return widget() end,
        HookScript = function(_, event, fn) hooks[event] = fn end,
        SetScript = function(_, event, fn) if event == "OnEvent" then onEvent = fn end end,
    }, { __index = function() return noop end })
end
CreateFrame, tinsert, tremove = widget, table.insert, table.remove
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function Mixin(t, mix) for k, v in pairs(mix) do t[k] = v end return t end
function GetTime() return 0 end
function GetMoney() return 100000 end
function UnitClass() return "Mage", "MAGE" end
function UnitLevel() return 30 end
function UnitXP() return 0 end
function UnitXPMax() return 100 end
function GetInventoryItemID(_, slot) if slot == 16 then return equipped end end
C_SpellBook = { IsSpellKnown = function() return false end }
local STAFF, SWORD = 900001, 900002
C_Item = {
    -- class 2 is Weapon; subclass 10 is Staff and 7 a one-handed sword.
    GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 2, id == STAFF and 10 or 7 end,
    GetItemMaxStackSizeByID = function() return 20 end,
    GetItemIconByID = noop,
    GetItemCount = function() return 0 end,
}
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) tinsert(sent, key.itemID) end,
    GetNumCommoditySearchResults = function() return 1 end,
    GetCommoditySearchResultInfo = function() return { quantity = 100, unitPrice = 2 } end,
    HasFullCommoditySearchResults = function() return true end,
    StartCommoditiesPurchase = function(id, n) tinsert(bought, { item = id, amount = n }) end,
    ConfirmCommoditiesPurchase = noop,
    CancelCommoditiesPurchase = noop,
}
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) priced[id] = true return 10 end } } }

local core = { itemNames = {}, Coins = tostring }
OlsenForever = {
    Diagnostics = {
        Load = noop, Begin = noop, Finish = noop, Event = noop,
        Count = function(_, name, amount) counted[name] = (counted[name] or 0) + (amount or 1) end,
    },
    TrackItems = function(names) core.itemNames = names end,
    Mail = {
        Amount = function(id) return mail[id] or 0 end,
        Add = function(id, n) mail[id] = (mail[id] or 0) + n end,
    },
    UI = {
        TEXT = {}, SOFT = {}, ACCENT = {}, Text = widget, HoverWash = noop, SetLit = noop, Coins = tostring,
        CreateButton = function(_, width, _, click)
            local button = widget()
            button.label = widget()
            if width == 380 then buyAll = click end
            return button
        end,
        CreatePriceButton = widget,
        CreateScroller = function() local c = widget() c.sheet = widget() return c end,
    },
}

local ns = { char = { lists = {}, picks = {}, hours = 3 } }
local function load(path, target) assert(loadfile(path .. ".lua"))("Test", target) end
load("OlsenForeverConsumables/Items", ns)
load("OlsenForever/Auction", core)
load("OlsenForeverConsumables/Plan", ns)
load("OlsenForeverConsumables/Tab", ns)

-- Promote every scroll chain, so settings alone would list and buy all of them.
local chains, scroll, total = {}, {}, 0
ns.char.lists.frost = {}
for name, chain in pairs(ns.CHAINS) do
    if chain.kind == "scroll" then
        tinsert(chains, name)
        ns.char.lists.frost[name] = true
        for _, entry in ipairs(chain) do scroll[entry[1]] = true end
    end
end
total = #chains
assert(total == 8)

local unfolded = setmetatable({}, { __index = function() return true end })
local function ScrollRows()
    local found = 0
    for _, view in ipairs({ "coming", "other", "endgame" }) do
        local now, side, all = ns.Lists(view, unfolded)
        for _, row in ipairs(all) do if scroll[row.item] then found = found + 1 end end
        for _, row in ipairs(now.items) do if scroll[row.item] then found = found + 1 end end
        for _, group in ipairs(side) do
            for _, sum in ipairs(group.sums or {}) do
                for _, row in ipairs(sum.rows) do if scroll[row.item] then found = found + 1 end end
            end
        end
    end
    return found
end

-- No weapon, then a weapon that is not a staff.
for _, item in ipairs({ false, SWORD }) do
    equipped = item or nil
    wipe(priced)
    wipe(counted)
    assert(ScrollRows() == 0, "scroll listed without a staff")
    for id in pairs(scroll) do assert(not priced[id], "scroll price looked up without a staff") end
    assert(counted.StaffScrollSkips == 3 * total and not counted.StaffScrollLooks)
end

-- The settings keep every type and its ranks.
local types = 0
for _, group in ipairs(ns.Types()) do
    for _, type in ipairs(group.items) do
        if ns.CHAINS[type.name] and ns.CHAINS[type.name].kind == "scroll" then types = types + 1 end
    end
end
assert(types == total)
for _, name in ipairs(chains) do assert(ns.IsOnList(name) and #ns.Ranks(name) == #ns.CHAINS[name]) end

equipped = STAFF
wipe(counted)
assert(ScrollRows() > 0, "scrolls listed with a staff")
assert(counted.StaffScrollLooks == 3 * total and not counted.StaffScrollSkips)

-- Answers lookups until the queue has nothing left to ask.
local function Drain()
    local answered = 0
    while #sent > answered do
        answered = #sent
        core.OnAuctionResults(sent[answered])
        ns.Refresh("COMMODITY_SEARCH_RESULTS_UPDATED")
    end
end
-- Clicks Buy all until nothing more is started.
local function BuyEverything()
    for _ = 1, 100 do
        local before = #bought
        buyAll()
        if #bought == before then
            buyAll() -- a first click can only ask
            if #bought == before then return end
        end
        local purchase = bought[#bought]
        core.OnAuctionQuote(2 * purchase.amount)
        core.OnAuctionBought()
        ns.Refresh("COMMODITY_PURCHASE_SUCCEEDED")
        Drain()
    end
    error("Buy all did not finish")
end

-- Unequipping with the page open drops the scrolls before anything else is asked or bought.
core.SetAuctionOpen(true)
ns.BuildPage(widget())
hooks.OnShow()
equipped = SWORD
local asked = #sent
onEvent(nil, "PLAYER_EQUIPMENT_CHANGED", 16)
Drain()
for i = asked + 1, #sent do assert(not scroll[sent[i]], "scroll searched without a staff") end
BuyEverything()
assert(#bought > 0, "the other items are still bought")
for _, purchase in ipairs(bought) do assert(not scroll[purchase.item], "scroll bought without a staff") end

-- Equipping a staff brings them back.
equipped = STAFF
asked = #sent
local before = #bought
onEvent(nil, "PLAYER_EQUIPMENT_CHANGED", 16)
Drain()
BuyEverything()
local searched, purchased = false, false
for i = asked + 1, #sent do searched = searched or scroll[sent[i]] == true end
for i = before + 1, #bought do purchased = purchased or scroll[bought[i].item] == true end
assert(searched and purchased, "scrolls are searched and bought with a staff")

-- The same equipment read supplies stone and oil targets.
local offhand, reads = 4, 0
GetInventoryItemID = function(_, slot) return slot end
C_Item.GetItemInfoInstant = function(slot)
    reads = reads + 1
    return slot, nil, nil, nil, nil, (slot == 17 and offhand == 6) and 4 or 2, slot == 16 and 7 or offhand
end
ns.char.lists.frost.stone, ns.char.lists.frost.shadowOil = true, true
local function targets(subclass)
    offhand, reads = subclass, 0
    local result = {}
    for _, row in ipairs(ns.Lists("coming").items) do result[row.item] = row.weapons end
    assert(reads == 2, "one weapon lookup per hand")
    return result
end
local mixed = targets(4)
assert(mixed[7964] == 1 and mixed[7965] == 1 and mixed[3824] == 2)
local blades = targets(7)
assert(blades[7964] == 2 and not blades[7965] and blades[3824] == 2)
local shield = targets(6)
assert(shield[7964] == 1 and not shield[7965] and shield[3824] == 1)
return "Consumables staff checks passed"
