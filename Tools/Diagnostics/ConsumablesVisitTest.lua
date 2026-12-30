-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- What lasts for one auction visit on the Consumables page: rank and amount overrides, and the
-- fallback from sold out ranks, with the real planner, page and auction queue. Also the one-time
-- migration of saved amounts.
local function noop() end
local clock, sent, bought, events, counts = 0, {}, {}, {}, {}
local stock, empty, bags, mail = {}, {}, {}, {}
local buttons, hooks, onEvent, buyButton = {}, {}, nil, nil

local function widget()
    return setmetatable({
        SetShown = function(self, on) self.shown = on end,
        IsShown = function(self) return self.shown end,
        IsVisible = function() return true end,
        GetWidth = function() return 400 end,
        SetText = function(self, text) self.text = text end,
        CreateTexture = function() return widget() end,
        HookScript = function(_, event, fn) hooks[event] = fn end,
        SetScript = function(_, event, fn) if event == "OnEvent" then onEvent = fn end end,
    }, { __index = function() return noop end })
end
CreateFrame, tinsert, tremove = widget, table.insert, table.remove
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function Mixin(t, mix) for k, v in pairs(mix) do t[k] = v end return t end
function GetTime() return clock end
function GetMoney() return 100000 end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitLevel() return 22 end
function UnitXP() return 0 end
function UnitXPMax() return 100 end
GetInventoryItemID = noop
C_SpellBook = { IsSpellKnown = function() return false end }
C_Item = {
    GetItemMaxStackSizeByID = function() return 20 end,
    GetItemIconByID = noop,
    GetItemCount = function(id) return bags[id] or 0 end,
}
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) tinsert(sent, key.itemID) end,
    GetNumCommoditySearchResults = function(id) return empty[id] and 0 or 1 end,
    GetCommoditySearchResultInfo = function(id) return { quantity = stock[id] or 100, unitPrice = 2 } end,
    HasFullCommoditySearchResults = function() return true end,
    StartCommoditiesPurchase = function(id, n) tinsert(bought, id .. ":" .. n) end,
    ConfirmCommoditiesPurchase = noop,
    CancelCommoditiesPurchase = noop,
}
-- 929, Healing Potion, was never seen for sale.
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) if id ~= 929 then return 10 end end } } }

local core = { itemNames = {}, Coins = tostring }
OlsenForever = {
    Diagnostics = {
        Load = noop, Begin = noop, Finish = noop, Startup = noop, Ready = noop,
        Event = function(level, module, name, _, value)
            if level == "info" and module == "Consumables" then tinsert(events, name .. ":" .. tostring(value)) end
        end,
        Count = function(_, name) counts[name] = (counts[name] or 0) + 1 end,
    },
    TrackItems = function(names) core.itemNames = names end,
    Mail = {
        Amount = function(id) return mail[id] or 0 end,
        Add = function(id, n) mail[id] = (mail[id] or 0) + n end,
    },
    RegisterModule = noop,
    UI = {
        TEXT = {}, SOFT = {}, ACCENT = {}, Text = widget, HoverWash = noop, SetLit = noop, Coins = tostring,
        CreateButton = function(_, width, label, click)
            local button = widget()
            button.label = widget()
            buttons[label] = click
            if width == 380 then buyButton, buttons.buy = button, click end
            return button
        end,
        CreatePriceButton = widget,
        CreateScroller = function() local c = widget() c.sheet = widget() return c end,
    },
}

-- Only attack power food and healing potions are on the list.
local ns = { char = { picks = {}, hours = 3, lists = { all = { force = false, strength = false, fortitude = false,
    defense = false, trollsBlood = false, stone = false } } } }
local function load(path, target) assert(loadfile(path .. ".lua"))("Test", target) end
load("OlsenForeverConsumables/Items", ns)
load("OlsenForever/Auction", core)
load("OlsenForeverConsumables/Plan", ns)
load("OlsenForeverConsumables/Tab", ns)

local function Row(item)
    for _, row in ipairs((ns.Lists("coming", {})).items) do
        if row.item == item then return row end
    end
end
-- The answer to the lookup that is out, and the page's redraw for it.
local function Answer(id)
    assert(sent[#sent] == id, "looking up " .. tostring(sent[#sent]) .. ", expected " .. id)
    core.OnAuctionResults(id)
    ns.Refresh("COMMODITY_SEARCH_RESULTS_UPDATED")
end

core.SetAuctionOpen(true)
ns.BuildPage(widget())
local pageEvent = onEvent
hooks.OnShow()
assert(Row(4592).need == 3 and Row(1710).need == 6 and #events == 0)

-- Sold out: the next lower rank, with the same amount, and nothing is bought by itself.
empty[4592] = true
Answer(4592)
assert(not Row(4592) and Row(787).fallback == 4592 and Row(787).need == 3)
buttons.buy()
assert(#bought == 0, "no purchase before the fallback's price is shown")

-- No rank left: the row stays, says so, and Buy all goes on to the next item.
empty[787] = true
Answer(787)
assert(not Row(787) and Row(4592).soldOut and Row(4592).extra)

-- A partial purchase, then none left: only the rest is bought from the next rank, unscanned or not.
stock[1710] = 4
local reuses = counts.PlanReuses or 0
Answer(1710)
assert(counts.PlanReuses == reuses + 1, "a price that changes no rank keeps the plan")
buttons.buy()
assert(#bought == 1 and bought[1] == "1710:4")
core.OnAuctionQuote(8)
core.OnAuctionBought()
ns.Refresh("COMMODITY_PURCHASE_SUCCEEDED")
empty[1710] = true
Answer(1710)
local potion = Row(929)
assert(potion.fallback == 1710 and potion.need == 6 and potion.mail == 4 and potion.short == 2)
Answer(929)
buttons.buy()
assert(#bought == 1, "without a scan price the first press only asks")
buttons.buy()
assert(#bought == 2 and bought[2] == "929:2")
core.OnAuctionFailed()
ns.Refresh("COMMODITY_PURCHASE_FAILED")
Answer(929)
bags[929] = 2
ns.Refresh("BAG_UPDATE_DELAYED")
assert(buyButton.label.text == "The rest is sold out")

-- A given up row that is looked up again and found comes back.
clock = 9
empty[4592] = nil
ns.ChangeAmount(Row(4592), 1)
ns.Refresh("AmountChanged")
Answer(4592)
assert(not Row(4592).soldOut and not Row(4592).extra and Row(4592).need == 4)

-- Leaving the page keeps the visit.
hooks.OnHide()
hooks.OnShow()
assert(Row(4592).need == 4 and Row(929).fallback == 1710)

-- A picked rank is never replaced, from your settings or for this visit.
ns.Pick("healing", 1710)
assert(Row(1710).picked and not Row(1710).fallback and not Row(929))
ns.PickForVisit("healing", false)
assert(Row(929).fallback == 1710 and not Row(1710))
ns.PickForVisit("healing", nil)
assert(Row(1710).picked)
ns.PickForVisit("healing", 929)
assert(Row(929).picked and not Row(929).fallback and ns.char.picks.healing == 1710)

-- Closing the auction house ends the visit. The setting stays.
hooks.OnHide()
core.SetAuctionOpen(false)
pageEvent(nil, "AUCTION_HOUSE_CLOSED")
pageEvent(nil, "AUCTION_HOUSE_CLOSED")
assert(ns.char.picks.healing == 1710 and Row(1710).picked and Row(4592).need == 3 and not Row(4592).soldOut)

-- A skipped item is left alone.
ns.Pick("healing", nil)
wipe(bags)
wipe(mail)
wipe(empty)
wipe(stock)
core.SetAuctionOpen(true)
hooks.OnShow()
buttons.Skip()
empty[4592] = true
Answer(4592)
assert(Row(4592) and not Row(787), "skipping is not undone by a lower rank")

assert(table.concat(events, ",") == "RankFallback:787,RanksExhausted:4592,RankFallback:929,TemporaryOverridesCleared:2",
    table.concat(events, ","))

-- An amount changed on a substitute survives another drop in rank.
ns.ClearVisit()
local market = { empty = function(id) return id == 1710 end, stocked = function() return false end }
ns.Lists("coming", {}, market)
ns.ChangeAmount(Row(929), -2)
market.empty = function(id) return id == 929 end
ns.Lists("coming", {}, market)
assert(Row(858).need == 4, "keep the target chosen on the first substitute")
ns.ResetAmounts()
bags[929] = 2
market.empty = function() return true end
ns.Lists("coming", {}, market)
assert(Row(1710).soldOut and Row(1710).short == 4, "sold out group keeps partial stock")
market.empty = function() return false end
market.stocked = function(id) return id == 1710 end
ns.Lists("coming", {}, market)
assert(not Row(1710).soldOut and Row(1710).short == 4, "restock only offers the remainder")

-- Saved amounts go once; the other choices stay.
local menu = { HasList = function() return false end, MOST_HOURS = 3, Notify = noop }
load("OlsenForeverConsumables/Menu", menu)
local login = onEvent
OlsenForeverConsumablesCharDB = { amounts = { [787] = 2 }, batch = { [13510] = 3 }, hours = 5, focus = "frost",
    lists = { all = { force = false } }, picks = { healing = 929 } }
wipe(events)
login()
login()
local char = OlsenForeverConsumablesCharDB
assert(char.amounts == nil and char.batch == nil and char.hours == 5 and char.focus == "frost")
assert(char.lists.all.force == false and char.picks.healing == 929)
assert(table.concat(events, ",") == "PreferenceMigration:2", table.concat(events, ","))
OlsenForeverConsumablesCharDB = nil
login()
assert(OlsenForeverConsumablesCharDB.hours == 3 and #events == 1)

-- Exercise the settings menu callbacks, including a temporary Best over a saved rank.
local settings, options = nil, {}
OlsenForever.RegisterModule = function(_, config) settings = config end
OlsenForever.AddAuctionPage = noop
OlsenForever.UI.CreateSwitch = widget
OlsenForever.UI.CreateDropdown = function(row, _, setup)
    local dropdown = widget()
    function dropdown:GenerateMenu()
        if row.name ~= "healing" then return end
        setup({ CreateRadio = function(_, text, selected, choose, item)
            options[item] = { text = text, selected = selected, choose = choose }
            return widget()
        end })
    end
    return dropdown
end
load("OlsenForeverConsumables/Menu", ns)
local page = widget()
page.height, page.refreshers, page.AddRow = 0, {}, widget
settings.build(page)
for _, refresh in ipairs(page.refreshers) do refresh() end
assert(options[929].text:find("Level 12") and options[929].text:find("No scan price"))
assert(options[1710].text:find("Level 21") and options[1710].text:find("10"))
options[929].choose(929)
ns.PickForVisit("healing", false)
assert(options[929].selected(929) and ns.char.picks.healing == 929)
ns.ClearVisit()
assert(Row(929).picked)
options[false].choose(false)
assert(not ns.char.picks.healing and options[false].selected(false))
return "Consumables visit checks passed"
