-- Works out what to have now and what comes up in your bracket (1-9, 10-19, 20-29, ...).
local _, ns = ...

local MAX_LEVEL = 60
local MOST = 50 -- of one item

-- Axes, swords, polearms, warglaives and daggers. Everything else takes weightstones.
local SHARP = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [9] = true, [15] = true }

local class = select(2, UnitClass("player"))

function ns.HasList()
    return ns.CLASSES[class] ~= nil
end

local function StoneChain()
    local weapon = GetInventoryItemID("player", INVSLOT_MAINHAND or 16)
    local kind = weapon and select(7, C_Item.GetItemInfoInstant(weapon))
    return SHARP[kind] and "sharpStone" or "bluntStone"
end

local function Chain(name)
    return ns.CHAINS[name == "stone" and StoneChain() or name]
end

-- Whether you know a spell that does the chain's job.
local function Covered(name)
    for _, spell in ipairs(ns.COVERED[class] and ns.COVERED[class][name] or {}) do
        if C_SpellBook.IsSpellKnown(spell) then return true end
    end
    return false
end

---------------------------------------------------------------- Your choices

function ns.Amount(item)
    return ns.char.amounts[item] or ns.DEFAULTS[item]
end

function ns.ChangeAmount(item, change)
    local amount = math.min(math.max(ns.Amount(item) + change, 0), MOST)
    ns.char.amounts[item] = amount ~= ns.DEFAULTS[item] and amount or nil
end

-- The pricey items your class could use: { item, level, name }.
function ns.PriceyItems()
    local list = {}
    for _, name in ipairs(ns.CLASSES[class] or {}) do
        for _, entry in ipairs(Chain(name)) do
            if entry[4] then tinsert(list, entry) end
        end
    end
    table.sort(list, function(a, b)
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    return list
end

---------------------------------------------------------------- The list

-- The items by level: { items } for now, then { level, items } for each level left in the
-- bracket that brings something new.
function ns.Groups(level)
    local last = math.min(level - level % 10 + 9, MAX_LEVEL)
    local now, byLevel = { items = {} }, {}
    for _, name in ipairs(ns.CLASSES[class] or {}) do
        local best
        local covered = Covered(name)
        for _, entry in ipairs(Chain(name)) do
            local item, needs = entry[1], entry[2]
            if ns.char.pricey[item] or not (entry[4] or covered) then
                if needs <= level then
                    best = item
                elseif needs <= last then
                    byLevel[needs] = byLevel[needs] or { level = needs, items = {} }
                    tinsert(byLevel[needs].items, item)
                end
            end
        end
        if best then tinsert(now.items, best) end
    end
    local groups = { now }
    for needs = level + 1, last do
        if byLevel[needs] then tinsert(groups, byLevel[needs]) end
    end
    return groups
end

-- One item's row: { item, need, bags, mail, short }.
local function Entry(item)
    local need, bags, mail = ns.Amount(item), C_Item.GetItemCount(item) or 0, OlsenForever.Mail.Amount(item)
    return { item = item, need = need, bags = bags, mail = mail, short = math.max(need - bags - mail, 0) }
end

-- The groups with a row for each item, and all rows in the order to buy them.
function ns.Lists()
    local groups, all = ns.Groups(UnitLevel("player")), {}
    for _, group in ipairs(groups) do
        group.rows = {}
        for _, item in ipairs(group.items) do
            local entry = Entry(item)
            tinsert(group.rows, entry)
            tinsert(all, entry)
        end
    end
    return groups, all
end
