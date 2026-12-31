-- Run from AddOns with Lua 5.1. Loads the real Snack Bar files (Picker, Core, List, Stock) with
-- the game API mocked: tooltip cache, shared bag scan, merchant reads, purchases.
local function noop() end
local counters, events = {}, {}
local function count(name) return counters[name] or 0 end

-- Frames: remember events and scripts, so a test can fire an event at every frame.
local frames, byName = {}, {}
local priceButtons = {}
local function widget(name)
    local w = { events = {}, scripts = {}, shown = true, text = "" }
    local methods = {
        RegisterEvent = function(self, e) self.events[e] = true end,
        RegisterUnitEvent = function(self, e) self.events[e] = true end,
        SetScript = function(self, k, fn) self.scripts[k] = fn end,
        HookScript = noop,
        SetShown = function(self, on) self.shown = on and true or false end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        IsShown = function(self) return self.shown end,
        CreateTexture = function() return widget() end,
        CreateFontString = function() return widget() end,
        CreateAnimationGroup = function() return widget() end,
        CreateAnimation = function() return widget() end,
        SetAttribute = noop,
        GetWidth = function() return 1920 end,
        GetHeight = function() return 1080 end,
        GetRight = function() return 800 end,
        GetTop = function() return 500 end,
        GetLeft = function() return 100 end,
        GetEffectiveScale = function() return 1 end,
        GetFrameLevel = function() return 1 end,
        GetFrameStrata = function() return "MEDIUM" end,
        SetText = function(self, t) self.text = t end,
        Fill = function(self, label, price, usable) self.label, self.enabled = label, usable end,
        SetEnabled = function(self, on) self.enabled = on end,
    }
    setmetatable(w, { __index = function(_, k) return methods[k] or noop end })
    if name then byName[name] = w end
    frames[#frames + 1] = w
    return w
end
local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- Timers run when the test says so, one round at a time.
local timers, clock = {}, 100
local function flush()
    local now = timers
    timers = {}
    for _, t in ipairs(now) do t() end
end
local function settle() for _ = 1, 3 do flush() end end

CreateFrame = function(_, name) return widget(name) end
UIParent = widget()
GameTooltip, UIErrorsFrame = widget(), widget()
MerchantFrame, GossipFrame = widget(), widget()
UISpecialFrames = {}
tinsert, tremove = table.insert, table.remove
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function Mixin(t, mix) for k, v in pairs(mix) do t[k] = v end return t end
function hooksecurefunc() end
function strsplit(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
    return unpack(out)
end
function GetTime() return clock end
function GetPhysicalScreenSize() return 1920, 1080 end
function InCombatLockdown() return false end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitGUID() return "Creature-0-0-0-0-1234-0" end
function IsShiftKeyDown() return false end
IsControlKeyDown, IsAltKeyDown = IsShiftKeyDown, IsShiftKeyDown
STANDARD_TEXT_FONT, ITEM_CONJURED, ITEM_SPELL_TRIGGER_ONUSE, NUM_BAG_SLOTS = "font", "Conjured Item", "Use:", 4
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
C_UnitAuras = { GetPlayerAuraBySpellID = noop }
C_Spell = { GetSpellTexture = noop, GetSpellName = function() return "Conjure" end }

-- The character
local level, maxHealth, maxMana, money = 22, 1000, 1000, 100000
function UnitLevel() return level end
function UnitHealthMax() return maxHealth end
function UnitPowerMax() return maxMana end
function GetMoney() return money end

-- Items. Each has class, minLevel, loaded and tooltip lines.
local WHITE, RED = { r = 1, g = 1, b = 1 }, { r = 1, g = 0.1, b = 0.1 }
local function line(text, color) return { leftText = text, leftColor = color or WHITE } end
local function food(id, name, use, extra)
    local lines = { line(name), line(use) }
    for _, l in ipairs(extra or {}) do lines[#lines + 1] = l end
    return { id = id, name = name, class = 0, sub = 5, minLevel = 1, loaded = true, lines = lines }
end
local EAT, DRINK = " Must remain seated while eating.", " Must remain seated while drinking."
local items = {
    [1001] = food(1001, "Conjured Water", "Use: Restores 100 mana over 30 sec." .. DRINK, { line("Conjured Item") }),
    [1002] = food(1002, "Water", "Use: Restores 100 mana over 30 sec." .. DRINK),
    [1003] = food(1003, "Bread", "Use: Restores 294 health over 21 sec." .. EAT),
    [1004] = food(1004, "Pie", "Use: Restores 2% of your health per second for 20 sec." .. EAT),
    [1005] = food(1005, "Buff Stew", "Use: Restores 500 health over 21 sec. Also increases stamina."),
    [1006] = food(1006, "Fancy Steak", "Use: Restores 900 health over 21 sec." .. EAT, { line("Requires Level 30", RED) }),
    [1008] = food(1008, "Fine Cake", "Use: Restores 700 health over 21 sec." .. EAT),
    [1009] = food(1009, "Late Roll", "Use: Restores 350 health over 21 sec." .. EAT),
    [2001] = food(2001, "Vendor Bread", "Use: Restores 600 health over 21 sec." .. EAT),
    [2002] = food(2002, "Vendor Water", "Use: Restores 500 mana over 30 sec." .. DRINK),
    [3000] = { id = 3000, name = "Sword", class = 2, sub = 7, minLevel = 1, loaded = true, lines = { line("Sword") } },
}
items[1008].minLevel = 25 -- no red line: only the level check keeps it out
items[1006].minLevel = 30
items[1009].loaded = false -- not loaded yet
items[1010] = food(1010, "Never Loaded", "Use: Restores 100 health over 21 sec." .. EAT)
items[1010].loaded = false

local reads = { tooltip = 0, info = 0, requests = 0 }
C_Item = {
    GetItemInfoInstant = function(id)
        local it = items[id]
        if not it then return end
        return id, nil, nil, nil, nil, it.class, it.sub
    end,
    GetItemInfo = function(id)
        reads.info = reads.info + 1
        local it = items[id]
        if it and it.loaded then return it.name, nil, nil, nil, it.minLevel end
    end,
    RequestLoadItemDataByID = function() reads.requests = reads.requests + 1 end,
    GetItemCount = function() return 0 end,
    GetItemCooldown = function() return 0, 0 end,
    GetItemIconByID = function() return 1 end,
}
C_TooltipInfo = { GetItemByID = function(id)
    reads.tooltip = reads.tooltip + 1
    local it = items[id]
    if it and it.loaded and not it.noTooltip then return { lines = it.lines } end
end }

-- Bags
local bags, slotCalls = {}, 0
C_Container = {
    GetContainerNumSlots = function(bag) slotCalls = slotCalls + 1 return bags[bag] and bags[bag].n or 0 end,
    GetContainerItemID = function(bag, slot) return bags[bag] and bags[bag][slot] end,
}

-- Merchant
local merch, merchantReads, bought = {}, 0, {}
function GetMerchantNumItems() merchantReads = merchantReads + 1 return #merch end
function GetMerchantItemID(i) return merch[i] and merch[i].id end
function GetMerchantItemMaxStack() return 20 end
function BuyMerchantItem(i, n) bought[#bought + 1] = { index = i, amount = n } end
C_MerchantFrame = { GetItemInfo = function(i)
    local m = merch[i]
    if not m then return nil end
    return { isPurchasable = true, hasExtendedCost = false, price = m.price, stackCount = 1, numAvailable = -1 }
end }
local selected = {}
C_GossipInfo = {
    GetOptions = function() return { { icon = 132060, gossipOptionID = 7 } } end,
    SelectOption = function(o) selected[#selected + 1] = o end,
}

OlsenForever = {
    Diagnostics = {
        Load = noop, Startup = function() return 0 end, Ready = noop,
        Begin = function(_, name) counters["Begin" .. name] = count("Begin" .. name) + 1 return {} end,
        Finish = noop,
        Event = function(_, _, name) events[name] = (events[name] or 0) + 1 end,
        Count = function(_, name, n) counters[name] = count(name) + (n or 1) end,
    },
    UI = {
        TEXT = { 1, 1, 1 }, SOFT = { 1, 1, 1 }, ACCENT = { 1, 1, 1 },
        UseAccent = noop, Text = widget, Box = noop, HoverWash = noop, Coins = tostring,
        CreateButton = function(_, _, _, click) local b = widget() b.onClick = click return b end,
        CreatePriceButton = function(_, _, _, click)
            local b = widget()
            b.onClick = click
            priceButtons[#priceButtons + 1] = b
            return b
        end,
    },
}

local ns = {}
for _, file in ipairs({ "Picker", "Core", "List", "Stock" }) do
    assert(loadfile("OlsenForeverSnackBar/" .. file .. ".lua"))("OlsenForeverSnackBar", ns)
end

-- The old Inspect, as it was before the cache, to compare with.
local PLAIN = {
    ["restores # health over # sec."] = true, ["restores # mana over # sec."] = true,
    ["restores # health and # mana over # sec."] = true,
    ["restores #% health and #% mana over # sec."] = true,
    ["restores #% of your health per second for # sec."] = true,
    ["restores #% of your health and mana per second for # sec."] = true,
}
local function RefPlain(text)
    local t = text:lower():sub(#"use:" + 1)
    t = t:gsub("%d[%d,]*%.?%d*", "#"):gsub("%s+", " ")
    local restores = t:match("^ ?(.-) must remain seated while eating%. ?$")
        or t:match("^ ?(.-) must remain seated while drinking%. ?$")
    return restores ~= nil and PLAIN[restores] == true
end
local function RefInspect(id)
    if not ns.IsFoodOrDrink(id) then return nil end
    local name, _, _, _, minLevel = C_Item.GetItemInfo(id)
    local data = C_TooltipInfo.GetItemByID(id)
    if not name or not data or not data.lines then return nil, true end
    if (minLevel or 0) > UnitLevel("player") then return nil end
    local item, has = { id = id, conjured = false }, false
    for _, l in ipairs(data.lines) do
        local text = l.leftText
        if text and text ~= "" then
            local c = l.leftColor
            if c and c.r > 0.9 and c.g < 0.2 and c.b < 0.2 then return nil end
            if text == ITEM_CONJURED then item.conjured = true end
            if text:lower():sub(1, 4) == "use:" then
                has = true
                if not RefPlain(text) then return nil end
                local h, m = ns.ParseAmounts(text, UnitHealthMax("player"), UnitPowerMax("player", 0))
                item.food = item.food or h
                item.drink = item.drink or m
            end
        end
    end
    if not has then return nil, true end
    if not item.food and not item.drink then return nil end
    return item
end
local function same(a, b, wa, wb)
    if (a == nil) ~= (b == nil) or (wa or false) ~= (wb or false) then return false end
    return a == nil or (a.id == b.id and a.food == b.food and a.drink == b.drink and a.conjured == b.conjured)
end
local function checkAll(where)
    for id in pairs(items) do
        for _ = 1, 2 do -- the second call comes from the cache
            local a, wa = ns.Inspect(id)
            local b, wb = RefInspect(id)
            assert(same(a, b, wa, wb), where .. " item " .. id)
        end
    end
end

local function Food() return byName.OlsenForeverSnackBarFood end
local function Drink() return byName.OlsenForeverSnackBarDrink end

-- Login, with bags holding food, buff food, a sword and an item that has not loaded.
bags[0] = { n = 4, 1002, 1003, 1004, 1005 }
bags[1] = { n = 4, 1001, 3000, 1006, 1008 }
fire("PLAYER_LOGIN")
OlsenForeverSnackBarDB.locked = true
ns.picked = OlsenForeverSnackBarCharDB

-- 1. Cache: same answers as before, also after the maximums and the level change.
checkAll("start")
assert(count("TooltipCacheHits") > 0)
ns.Update()
assert(Food().itemID == 1004 and Drink().itemID == 1001) -- 400 beats 294; conjured wins the tie
local hits, tooltipReads = count("TooltipCacheHits"), reads.tooltip
ns.Inspect(1004)
assert(count("TooltipCacheHits") == hits + 1 and reads.tooltip == tooltipReads)

maxHealth = 500 -- percentage food shrinks: 200 < 294, and no event fires
checkAll("max health")
ns.Update()
assert(Food().itemID == 1003 and ns.Inspect(1004).food == 0.02 * 500 * 20)
maxHealth = 1000
ns.Update()
assert(Food().itemID == 1004)

-- Callers cannot change the cache.
local a = ns.Inspect(1003)
a.food, a.id = 1, 5
assert(ns.Inspect(1003).food == 294 and ns.Inspect(1003).id == 1003)

-- The minimum level stays live: no event needed.
assert(ns.Inspect(1008) == nil)
level = 25
assert(ns.Inspect(1008).food == 700)
level = 22
assert(ns.Inspect(1008) == nil)

-- A level-up clears the cache: the requirement line turns white.
assert(ns.Inspect(1006) == nil)
level = 30
items[1006].lines[3] = line("Requires Level 30")
assert(ns.Inspect(1006) == nil) -- cached "not eligible" until the event
tooltipReads = reads.tooltip
fire("PLAYER_LEVEL_UP")
assert(ns.Inspect(1006).food == 900 and reads.tooltip > tooltipReads)
checkAll("level 30")
level = 22
items[1006].lines[3] = line("Requires Level 30", RED)
fire("PLAYER_LEVEL_UP")
checkAll("level 22 again")

-- 2. A loading item is not cached and is asked for again.
tooltipReads = reads.tooltip
for _ = 1, 3 do
    local item, wait = ns.Inspect(1009)
    assert(item == nil and wait == true)
end
assert(reads.tooltip == tooltipReads + 3 and reads.requests >= 3)
items[1009].loaded = true
items[1009].noTooltip = true -- item loaded, tooltip not yet
assert(select(2, ns.Inspect(1009)) == true)
items[1009].noTooltip = nil
local late = items[1009].lines
items[1009].lines = { line("Late Roll") } -- no use line yet
local item, wait = ns.Inspect(1009)
assert(item == nil and wait == true)
items[1009].lines = late
assert(ns.Inspect(1009).food == 350)
tooltipReads = reads.tooltip
assert(ns.Inspect(1009).food == 350 and reads.tooltip == tooltipReads)

-- Retries still stop at MAX_RETRIES, and a loading scan is never reused.
items[1010].loaded = false
bags[1][2] = 1010
fire("BAG_UPDATE_DELAYED")
settle()
local scans = slotCalls
local gaveUp = events.LoadGaveUp or 0
for _ = 1, 30 do flush() end
assert(events.LoadRetry == 10 and events.LoadGaveUp == gaveUp + 1, tostring(events.LoadRetry) .. " " .. tostring(events.LoadGaveUp) .. " " .. gaveUp)
assert(slotCalls > scans) -- every retry scanned again
items[1010].loaded = true
bags[1][2] = 3000
fire("BAG_UPDATE_DELAYED")
settle()

-- 3. Picks: the player's own pick, and running out.
ns.picked.food = 1003
ns.Update()
assert(Food().itemID == 1003)
bags[0][2] = nil
fire("BAG_UPDATE_DELAYED")
settle()
assert(ns.picked.food == nil and Food().itemID == 1004)

-- Combat: nothing refreshes.
local fn = InCombatLockdown
function InCombatLockdown() return true end
scans = slotCalls
fire("BAG_UPDATE_DELAYED")
ns.Update()
settle()
assert(slotCalls == scans)
InCombatLockdown = fn
bags[0][2] = 1003

-- 4. Layout is not redone when nothing changed.
ns.Update()
local runs, skips = count("LayoutRuns"), count("LayoutSkips")
ns.Update()
assert(count("LayoutRuns") == runs and count("LayoutSkips") == skips + 1)
OlsenForeverSnackBarDB.size = 40
ns.Update()
assert(count("LayoutRuns") == runs + 1)
OlsenForeverSnackBarDB.size = 36
ns.Update()

-- 5. One bag change, one bag scan, shared by the bar and the panel.
merch = { { id = 2001, price = 100 }, { id = 2002, price = 200 } }
fire("MERCHANT_SHOW")
settle()
assert(#priceButtons == 4 and priceButtons[2].enabled == true)
local topUp = priceButtons[2] -- the food row's first button
assert(topUp.offer.id == 2001 and topUp.amount == 20)
ns.Update()
bags[0][4] = nil
scans = slotCalls
local reuses = count("BagScanReuses")
fire("BAG_UPDATE_DELAYED")
settle()
assert(slotCalls - scans == NUM_BAG_SLOTS + 1, slotCalls - scans) -- 5 bags, once
assert(count("BagScanReuses") == reuses + 1)
bags[0][4] = 1005

-- 6. The merchant is read once for a refresh, and again after MERCHANT_UPDATE.
merchantReads = 0
fire("BAG_UPDATE_DELAYED")
settle()
assert(merchantReads == 0)
local mreuses = count("MerchantReadReuses")
fire("MERCHANT_UPDATE")
settle()
assert(merchantReads == 1)
fire("PLAYER_LEVEL_UP")
settle()
assert(merchantReads == 1 and count("MerchantReadReuses") > mreuses)

-- Money only changes the buttons.
local plans = count("BeginStockPlan")
money = 10
fire("PLAYER_MONEY")
assert(count("BeginStockPlan") == plans and topUp.enabled == false)
money = 100000
fire("PLAYER_MONEY")
assert(count("BeginStockPlan") == plans and topUp.enabled == true and count("AffordRefreshes") == 2)
settle()
assert(count("BeginStockPlan") == plans)

-- 7. Purchases still check the shop. A click reads fresh and refuses a changed price or item.
merchantReads = 0
merch[1].price = 150 -- no event: the cached read is out of date
topUp.onClick(topUp)
assert(merchantReads == 1 and #bought == 0)
settle()
merch[1].price = 100
fire("MERCHANT_UPDATE")
settle()
merch[1] = { id = 2002, price = 100 } -- another item in the slot
topUp.onClick(topUp)
assert(#bought == 0)
settle()
merch[1] = { id = 2001, price = 100 }
fire("MERCHANT_UPDATE")
settle()
topUp = priceButtons[2]
merchantReads = 0
topUp.onClick(topUp)
assert(#bought == 1 and bought[1].index == 1 and bought[1].amount == 20 and merchantReads == 1)
-- The buttons rest after a purchase.
topUp.onClick(topUp)
assert(#bought == 1)
clock = clock + 2
settle()

-- 8. A click in the dialog: the shop is read once for the order, and the order still expires.
fire("MERCHANT_CLOSED")
fire("GOSSIP_SHOW")
settle()
assert(Food() and priceButtons[2].offer.id == 2001 and priceButtons[2].enabled == true)
local buttons = priceButtons[2]
bought = {}
buttons.onClick(buttons)
assert(#selected == 1 and #bought == 0)
merchantReads = 0
reuses = count("MerchantReadReuses")
fire("MERCHANT_SHOW")
settle()
assert(#bought == 1 and bought[1].amount == 20)
assert(count("MerchantReadReuses") == reuses + 1, "order reuses its read " .. count("MerchantReadReuses") - reuses)
assert(merchantReads == 3, merchantReads) -- the order, after the purchase, and when the buttons wake up

fire("MERCHANT_CLOSED")
fire("GOSSIP_SHOW")
clock = clock + 5
settle()
bought = {}
buttons = priceButtons[2]
buttons.onClick(buttons)
clock = clock + 4 -- the shop opens too late
fire("MERCHANT_SHOW")
settle()
assert(#bought == 0)

return "ok"
