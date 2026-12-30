-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- Loads the real Enchants page, the shared auction engine and the trade code, then checks:
--   1. What was handed over is not bought again: at the weapon step nothing is short, a partial
--      handover counts what is in the bags, and the tip's prices are still asked for.
--   2. Only an enchanted weapon the enchant fits ends the tracking, not a bracer, not an item
--      that cannot be read.
local function noop() end
local clock, frames = 0, {}
local sent, starts, buttons, prices = {}, 0, {}, {}
local buyAll
local bags, trade, seen, values, secret = {}, {}, {}, {}, {}
local lastNeeds

local Widget = {}
Widget.__index = function(_, key) return Widget[key] or noop end
function Widget:SetShown(on) self.shown = on end
function Widget:IsShown() return self.shown ~= false end
function Widget:IsVisible() return self.visible end
function Widget:GetWidth() return 400 end
function Widget:GetText() return "" end
function Widget:CreateTexture() return setmetatable({}, Widget) end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:SetScript(kind, fn) self.scripts[kind] = fn end
function Widget:HookScript(kind, fn)
    local old = self.scripts[kind]
    self.scripts[kind] = old and function(...) old(...) fn(...) end or fn
end
local function widget()
    local w = setmetatable({ events = {}, scripts = {}, visible = true }, Widget)
    tinsert(frames, w)
    return w
end
CreateFrame, tinsert = widget, table.insert
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function GetTime() return clock end
function GetMoney() return 10000000 end
print, issecretvalue, ERR_TRADE_COMPLETE = noop, function(v) return secret[v] == true end, "Trade complete."
bit = bit or { -- the game has it, plain Lua 5.1 does not
    lshift = function(a, n) return a * 2 ^ n end,
    band = function(a, b)
        local result, bitValue = 0, 1
        while a > 0 and b > 0 do
            if a % 2 == 1 and b % 2 == 1 then result = result + bitValue end
            a, b, bitValue = math.floor(a / 2), math.floor(b / 2), bitValue * 2
        end
        return result
    end,
}
C_Timer = { After = noop }
C_Spell = { GetSpellTexture = noop, GetSpellDescription = noop }
-- Items: class 2 is a weapon, and its subclass says which kind. A one-hand sword fits Crusader,
-- a bow does not, a bracer is armor.
local SWORD, BOW, BRACER = 100, 400, 200
local kinds = { [SWORD] = { 2, 7 }, [BOW] = { 2, 2 }, [BRACER] = { 4, 0 } }
C_Item = {
    GetItemCount = function(id) return bags[id] or 0 end,
    GetItemIconByID = noop,
    IsEquippableItem = function() return false end,
    GetItemMaxStackSizeByID = function() return 20 end,
    GetItemInfoInstant = function(id)
        local kind = kinds[id]
        if kind then return id, nil, nil, nil, nil, kind[1], kind[2] end
    end,
}
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) tinsert(sent, key.itemID) end,
    GetNumCommoditySearchResults = function() return 1 end,
    GetCommoditySearchResultInfo = function() return { quantity = 100, unitPrice = 2 } end,
    HasFullCommoditySearchResults = function() return true end,
    StartCommoditiesPurchase = function() starts = starts + 1 end,
    ConfirmCommoditiesPurchase = noop,
    CancelCommoditiesPurchase = noop,
}
GetTradePlayerItemLink = function(slot) return trade[slot] and trade[slot].link end
GetTradePlayerItemInfo = function(slot)
    local item = trade[slot]
    if item then return nil, nil, item.count or 1, nil, item.enchantment end
end

local core = { itemNames = {}, Coins = tostring, SetMailOpen = noop, ScanMail = noop, MailToBags = noop }
OlsenForever = {
    Diagnostics = setmetatable({
        Startup = function() return 0 end,
        Event = function(_, _, name, _, value) seen[name], values[name] = (seen[name] or 0) + 1, value end,
    }, { __index = function() return noop end }),
    TrackItems = function(names) for id, name in pairs(names) do core.itemNames[id] = name end end,
    Mail = { Amount = function() return 0 end, Add = noop },
    RegisterModule = function() return noop end,
    AddAuctionPage = noop,
    UI = {
        TEXT = {}, SOFT = {}, ACCENT = {}, Text = widget, HoverWash = noop, SetLit = noop, Coins = tostring, Box = noop,
        CreateButton = function(_, width, label, click)
            if width == 380 and label == "" then buyAll = click end -- the page's Buy all button
            buttons[label] = buttons[label] or {}
            tinsert(buttons[label], click)
            local b = widget()
            b.label = widget()
            return b
        end,
        CreatePriceButton = function(_, _, _, click) tinsert(prices, click) return widget() end,
        CreateScroller = function() local c = widget() c.sheet = widget() return c end,
    },
}
local E = {}
load = load -- the game's own loader is not needed
assert(loadfile("OlsenForeverEnchants/Enchants.lua"))("Test", E)
assert(loadfile("OlsenForever/Auction.lua"))("Test", core)
-- What the page tells the buying code it is short of.
local update = OlsenForever.Auction.Update
OlsenForever.Auction.Update = function(client, key, needs, ...)
    lastNeeds = needs
    return update(client, key, needs, ...)
end
assert(loadfile("OlsenForeverEnchants/Tab.lua"))("Test", E)
assert(loadfile("OlsenForeverEnchants/Trade.lua"))("Test", E)
E.Changed = function() E.Refresh() end -- as in Menu.lua, without the settings page and windows
E.UpdateTracker = noop
local CRUSADER = E.CATEGORIES[2].enchants[1]
local SHARDS, ORBS = 14344, 12811 -- 4 and 2 of them
E.char = { view = "crusader", progress = {}, prices = {}, panel = true, tracker = true }

local function Fire(event, ...)
    for _, f in ipairs({ unpack(frames) }) do
        local fn = f.events[event] and f.scripts.OnEvent
        if fn then fn(f, event, ...) end
    end
end
local function EndFrame(dt)
    clock = clock + (dt or 1 / 60)
    for _, f in ipairs({ unpack(frames) }) do
        local fn = f.visible and f.scripts.OnUpdate
        if fn then fn(f, dt or 1 / 60) end
    end
end
local page = widget()
page.visible = false
E.BuildPage(page)
Fire("PLAYER_LOGIN")
Fire("AUCTION_HOUSE_SHOW")
page.visible = true
page.scripts.OnShow()

local function short(item)
    for _, entry in ipairs(lastNeeds) do
        if entry.item == item then return entry.short, entry.one end
    end
end
-- Lets the prices come in, then presses every Buy button on the page.
local function PressBuy()
    for _ = 1, 4 do
        if #sent > 0 then Fire("COMMODITY_SEARCH_RESULTS_UPDATED", sent[#sent]) end
        EndFrame(0.6)
    end
    EndFrame()
    for _, click in ipairs(prices) do click() end
    buyAll()
    assert(starts == 0, "changing materials does not carry over a no-scan confirmation")
    buyAll()
end
local function Tracked(step, given)
    E.char.pin, E.char.view = "crusader", "crusader"
    E.char.progress.crusader = { given = given or {}, step = step }
    E.Refresh()
end

-------------------------------------------------------------------- Before the handover
Tracked(1)
assert(short(SHARDS) == 4 and short(ORBS) == 2, "nothing handed over: everything is short")
PressBuy()
assert(starts == 1, "the page buys what is short")
starts = 0

-------------------------------------------------------------------- After a full handover
-- A new visit, so that no price is known yet.
page.visible = false
page.scripts.OnHide()
Fire("AUCTION_HOUSE_CLOSED")
Fire("AUCTION_HOUSE_SHOW")
wipe(sent)
page.visible = true
page.scripts.OnShow()
Tracked(3, { [SHARDS] = 4, [ORBS] = 2 })
local shards, one = short(SHARDS)
assert(shards == 0 and short(ORBS) == 0 and one, "at the weapon step nothing is short")
PressBuy()
assert(starts == 0, "nothing is bought again")
local asked = {}
for _, id in ipairs(sent) do asked[id] = true end
assert(asked[SHARDS] and asked[ORBS], "the tip's prices are still asked for")
assert(E.char.prices[SHARDS] == 2 and E.Tip(CRUSADER), "and saved, so the tip is known")

-------------------------------------------------------------------- Part of it handed over
Tracked(2, { [SHARDS] = 2, [ORBS] = 2 })
bags[SHARDS] = 2
E.Refresh()
assert(short(SHARDS) == 0 and short(ORBS) == 0, "2 of 4 given and 2 in the bags: nothing is short")
bags[SHARDS] = 1
E.Refresh()
assert(short(SHARDS) == 1, "one short of what is still to give")
bags[SHARDS] = nil
E.Refresh()
assert(short(SHARDS) == 2 and short(ORBS) == 0, "none in the bags: what is still to give is short")

-------------------------------------------------------------------- What ends the tracking
local function Completed(slot7)
    E.char.pin, E.char.progress.crusader = nil, nil
    E.Pin(CRUSADER)
    trade = { [7] = slot7 }
    Fire("TRADE_ACCEPT_UPDATE", 1, 0)
    Fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE)
    return E.Pinned() == nil
end
local function Item(id, enchantment) return { link = "|Hitem:" .. id .. ":2564:0|h[Item]|h", enchantment = enchantment } end
assert(Completed(Item(SWORD, "Crusader")), "an enchanted weapon that fits ends the tracking")
assert(not Completed(Item(SWORD)), "a weapon with nothing on it does not")
assert(not Completed(Item(SWORD, "")), "an empty enchantment does not")
assert(not Completed(Item(BRACER, "Greater Stats")) and seen.EnchantedOtherItem == 1 and values.EnchantedOtherItem == BRACER,
    "a bracer enchant does not, and is recorded")
assert(not Completed(Item(BOW, "Crusader")) and seen.EnchantedOtherItem == 2, "a weapon the enchant does not fit does not")
local hidden = {}
secret[hidden] = true
assert(not Completed({ link = hidden, enchantment = "Crusader" }) and seen.EnchantedItemUnreadable == 1,
    "an item that cannot be read does not")
assert(Completed({ link = Item(SWORD).link, enchantment = hidden }), "an enchantment that cannot be read still counts on a weapon that fits")
assert(not Completed(nil), "an empty slot does not")
return "Enchants checks passed"
