-- Finds the food and drink in the bags that the bar may use, and picks the best of each:
--   1. usable now (level and any other requirement met) and plain food or drink
--   2. restores the most
--   3. conjured over regular when they restore the same
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local _, ns = ...
local D = OlsenForever.Diagnostics

local CONSUMABLE, FOOD_AND_DRINK = 0, 5 -- item class and subclass

-- Plain food says only this in its "Use:" text, with # for every number. Anything more
-- means it also does something else (a buff, alcohol, ...), so it is never picked.
local PLAIN = {
    ["restores # health over # sec."] = true,
    ["restores # mana over # sec."] = true,
    ["restores # health and # mana over # sec."] = true,
    ["restores #% health and #% mana over # sec."] = true,
    ["restores #% of your health per second for # sec."] = true,
    ["restores #% of your health and mana per second for # sec."] = true,
}

-- Plain food with an extra line that does not matter.
local ALSO_PLAIN = {
    [13724] = true, -- Enriched Manna Biscuit: "Tastes even better inside of Naxxramas"
}

local USE = (ITEM_SPELL_TRIGGER_ONUSE or "Use:"):lower()

local function IsUseLine(text)
    return text:lower():sub(1, #USE) == USE
end

-- "Use: Restores 294 health over 21 sec.  Must remain seated while eating." -> true
local function IsPlain(text)
    local t = text:lower():sub(#USE + 1)
    t = t:gsub("%d[%d,]*%.?%d*", "#"):gsub("%s+", " ")
    local restores = t:match("^ ?(.-) must remain seated while eating%. ?$")
        or t:match("^ ?(.-) must remain seated while drinking%. ?$")
    return restores ~= nil and PLAIN[restores] == true
end

-- The amount restored, read from a tooltip line. Percentages use the given maximums.
-- "Restores 2585 health and 5302 mana over 30 sec." -> 2585, 5302
function ns.ParseAmounts(text, maxHealth, maxMana)
    local t = text:lower():gsub("(%d),(%d%d%d)", "%1%2")
    local _, start = t:find("restores ", 1, true)
    if not start then return nil end
    t = t:sub(start) -- keeps the space in front of the first number

    local cut, word
    for _, w in ipairs({ "over", "per", "every" }) do
        local at = t:find(" " .. w .. " ", 1, true)
        if at and (not cut or at < cut) then cut, word = at, w end
    end
    if not cut then return nil end
    local body, rest = t:sub(1, cut), t:sub(cut + 1)

    local ticks = 1
    if word ~= "over" then
        local duration = rest:match("for (%d+) sec")
        if not duration then return nil end
        ticks = tonumber(duration) / math.max(1, tonumber(rest:match("^%a+ (%d+) sec")) or 1)
    end

    local function Amount(resource, maximum)
        local at = body:find(resource, 1, true)
        if not at then return nil end
        local number, percent = body:sub(1, at - 1):match(".*[^%d%.]([%d%.]+)(%%?)")
        number = tonumber(number)
        if not number then return nil end
        if percent == "%" then number = number / 100 * maximum end
        return number * ticks
    end
    return Amount("health", maxHealth), Amount("mana", maxMana)
end

local function IsUnmetRequirement(line)
    local c = line.leftColor
    return c and c.r > 0.9 and c.g < 0.2 and c.b < 0.2
end

function ns.IsFoodOrDrink(id)
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(id)
    return classID == CONSUMABLE and subClassID == FOOD_AND_DRINK
end

-- What the item and its tooltip say, kept per item ID: { minLevel, ok, conjured, uses }.
-- Amounts are not kept, as percentages follow the current maximums. Only a settled answer is
-- kept, never one that is still loading, and never a red requirement the level does not
-- explain. Cleared on level-up, when level requirement lines change color.
local inspected = {}

-- Reads the tooltip lines. Returns nil while the use line has not loaded.
local function ReadLines(id, lines)
    local entry = { ok = true, conjured = false, uses = {} }
    D.Count("SnackBar", "TooltipLines", #lines)
    for _, line in ipairs(lines) do
        local text = line.leftText
        if text and text ~= "" then
            if IsUnmetRequirement(line) then entry.ok, entry.unmet = false, true return entry end
            if text == ITEM_CONJURED then entry.conjured = true end
            if IsUseLine(text) then
                if not IsPlain(text) and not ALSO_PLAIN[id] then entry.ok = false return entry end
                entry.uses[#entry.uses + 1] = text
            end
        end
    end
    if #entry.uses == 0 then return nil end -- the text can load after the item does
    return entry
end

-- Returns { id, food = amount, drink = amount, conjured }, or nil if the item is not
-- eligible. The second value is true when the game has not loaded the item yet. The third
-- is true when a red requirement other than level (reputation, skill) was not kept, as it
-- can turn white without a level-up.
-- Every call returns a new table, so callers cannot change the cache.
function ns.Inspect(id)
    if not ns.IsFoodOrDrink(id) then return nil end
    D.Count("SnackBar", "ItemInspect")

    local entry = inspected[id]
    if entry then
        D.Count("SnackBar", "TooltipCacheHits")
    else
        D.Count("SnackBar", "ItemInfo")
        local name, _, _, _, minLevel = C_Item.GetItemInfo(id)
        D.Count("SnackBar", "TooltipReads")
        local data = C_TooltipInfo.GetItemByID(id)
        if not name or not data or not data.lines then
            D.Count("SnackBar", "ItemLoadRequests")
            C_Item.RequestLoadItemDataByID(id)
            return nil, true
        end
        entry = ReadLines(id, data.lines)
        if entry then
            entry.minLevel = minLevel or 0
            if entry.unmet and entry.minLevel <= UnitLevel("player") then
                D.Count("SnackBar", "TooltipRechecks")
                return nil, false, true
            end
            inspected[id] = entry
        elseif (minLevel or 0) > UnitLevel("player") then
            return nil
        else
            return nil, true
        end
    end
    if entry.minLevel > UnitLevel("player") or not entry.ok then return nil end -- level stays live

    local item = { id = id, conjured = entry.conjured }
    local maxHealth, maxMana = UnitHealthMax("player"), UnitPowerMax("player", 0)
    for _, text in ipairs(entry.uses) do
        local health, mana = ns.ParseAmounts(text, maxHealth, maxMana)
        item.food = item.food or health
        item.drink = item.drink or mana
    end
    if not item.food and not item.drink then return nil end
    return item
end

local function Better(a, b, kind)
    if a[kind] ~= b[kind] then return a[kind] > b[kind] end
    if a.conjured ~= b.conjured then return a.conjured end
    return a.id > b.id -- same in every way: keep the choice steady
end

-- The last bag scan, reused until the bags, level or maximums change. Never kept while
-- something was loading, an item has a red non-level requirement, or the bags looked
-- empty (not loaded yet).
local scanned

-- Returns every usable plain food and drink, all item IDs in the bags, and whether some
-- item was still loading. A reused result is shared: callers only read it.
function ns.FindItems()
    local level, health, mana = UnitLevel("player"), UnitHealthMax("player"), UnitPowerMax("player", 0)
    local last = scanned
    if last and last.level == level and last.health == health and last.mana == mana then
        D.Count("SnackBar", "BagScanReuses")
        return last.items, last.seen, false
    end
    local scan = D.Begin("SnackBar", "BagScan")
    local items, seen = {}, {}
    local loading, recheck, slots = false, false, 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            slots = slots + 1
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not seen[id] then
                seen[id] = true
                local item, wait, again = ns.Inspect(id)
                loading = loading or wait or false
                recheck = recheck or again or false
                items[#items + 1] = item
            end
        end
    end
    D.Count("SnackBar", "BagSlots", slots)
    scanned = nil
    if not loading and not recheck and next(seen) then
        scanned = { items = items, seen = seen, level = level, health = health, mana = mana }
    end
    D.Finish(scan, "Done")
    return items, seen, loading
end

local invalidate = CreateFrame("Frame")
for _, name in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" }) do
    invalidate:RegisterEvent(name)
end
invalidate:SetScript("OnEvent", function(_, event)
    scanned = nil
    if event == "PLAYER_LEVEL_UP" then wipe(inspected) end
end)

-- The items that restore health ("food") or mana ("drink"), best first.
function ns.Choices(items, kind)
    local choices = {}
    for _, item in ipairs(items) do
        if item[kind] then choices[#choices + 1] = item end
    end
    table.sort(choices, function(a, b) return Better(a, b, kind) end)
    return choices
end

-- The item for a button: the player's own pick while there is any left, or else the best.
-- The second value is true when it is the player's pick.
function ns.PickItem(items, seen, kind)
    local choices, picked = ns.Choices(items, kind), ns.picked[kind]
    for _, item in ipairs(choices) do
        if item.id == picked then return picked, true end
    end
    -- Ran out. Bags with nothing in them at all have not been loaded yet.
    if picked and not seen[picked] and next(seen) then
        ns.picked[kind] = nil
        D.Event("debug", "SnackBar", "PickRanOut")
    end
    return choices[1] and choices[1].id, false
end
