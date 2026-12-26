-- Picks the best food and the best drink in the bags:
--   1. usable now (level and any other requirement met) and not buff food
--   2. restores the most
--   3. conjured over regular when they restore the same
local _, ns = ...

local CONSUMABLE, FOOD_AND_DRINK = 0, 5 -- item class and subclass
local FOOD_SPELL, DRINK_SPELL, WELL_FED_SPELL = 433, 430, 19705

-- Any of these in a tooltip means the item gives a buff.
local BUFF_PHRASES = { "well fed", "if you spend at least", "experience gained" }

-- Buff items whose tooltip has none of the phrases above.
local NEVER_USE = {
    [12217] = true, -- Dragonbreath Chili
}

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

local function SpellName(id)
    return C_Spell.GetSpellName(id)
end

local function IsUnmetRequirement(line)
    local c = line.leftColor
    return c and c.r > 0.9 and c.g < 0.2 and c.b < 0.2
end

-- Returns { id, food = amount, drink = amount, conjured }, or nil if the item is not
-- eligible. The second value is true when the game has not loaded the item yet.
local function Inspect(id)
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(id)
    if classID ~= CONSUMABLE or subClassID ~= FOOD_AND_DRINK or NEVER_USE[id] then return nil end

    local name, _, _, _, minLevel = C_Item.GetItemInfo(id)
    local data = C_TooltipInfo.GetItemByID(id)
    if not name or not data or not data.lines then
        C_Item.RequestLoadItemDataByID(id)
        return nil, true
    end
    if (minLevel or 0) > UnitLevel("player") then return nil end

    local wellFed = SpellName(WELL_FED_SPELL)
    wellFed = wellFed and wellFed:lower()
    local item = { id = id, conjured = false }
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if text and text ~= "" then
            local lower = text:lower()
            for _, phrase in ipairs(BUFF_PHRASES) do
                if lower:find(phrase, 1, true) then return nil end
            end
            if wellFed and lower:find(wellFed, 1, true) then return nil end
            if IsUnmetRequirement(line) then return nil end
            if text == ITEM_CONJURED then item.conjured = true end
            local health, mana = ns.ParseAmounts(text, UnitHealthMax("player"), UnitPowerMax("player", 0))
            item.food = item.food or health
            item.drink = item.drink or mana
        end
    end

    if not item.food and not item.drink then
        -- No readable amount: rank it last, and look again in case the text was still loading.
        local spell = C_Item.GetItemSpell(id)
        if spell and spell == SpellName(FOOD_SPELL) then
            item.food = 0
        elseif spell and spell == SpellName(DRINK_SPELL) then
            item.drink = 0
        else
            return nil, spell == nil
        end
        return item, true
    end
    return item
end

local function Better(a, b, kind)
    if not b then return true end
    if a[kind] ~= b[kind] then return a[kind] > b[kind] end
    if a.conjured ~= b.conjured then return a.conjured end
    return a.id > b.id -- same in every way: keep the choice steady
end

-- Returns the food's item ID, the drink's item ID, and whether some item was still loading.
function ns.PickBest()
    local food, drink
    local loading = false
    local seen = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not seen[id] then
                seen[id] = true
                local item, wait = Inspect(id)
                loading = loading or wait or false
                if item then
                    if item.food and Better(item, food, "food") then food = item end
                    if item.drink and Better(item, drink, "drink") then drink = item end
                end
            end
        end
    end
    return food and food.id, drink and drink.id, loading
end
