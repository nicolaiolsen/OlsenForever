-- Works out what to have now, what comes up in your bracket (1-9, 10-19, 20-29, ...), and what
-- is left for Luxury and Other.
local _, ns = ...

local MAX_LEVEL = 60
local TITLES = { food = "FOOD", elixir = "ELIXIRS", stone = "WEAPON", oil = "WEAPON", scroll = "STAFF",
    healing = "POTIONS", mana = "POTIONS" }

-- Axes, swords, polearms, warglaives and daggers. Everything else takes weightstones.
local SHARP = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [9] = true, [15] = true }

local class = select(2, UnitClass("player"))
local hasMana = class ~= "WARRIOR" and class ~= "ROGUE"

function ns.HasList()
    return ns.CLASSES[class] ~= nil
end

local function Chain(name)
    if name == "stone" or name == "heavyStone" then
        local weapon = GetInventoryItemID("player", INVSLOT_MAINHAND or 16)
        local sharp = SHARP[weapon and select(7, C_Item.GetItemInfoInstant(weapon))]
        if name == "stone" then
            name = sharp and "sharpStone" or "bluntStone"
        else
            name = sharp and "heavySharpStone" or "heavyBluntStone"
        end
    end
    return ns.CHAINS[name]
end

-- Whether you know a spell that does the chain's job.
local function Covered(name)
    for _, spell in ipairs(ns.COVERED[class] and ns.COVERED[class][name] or {}) do
        if C_SpellBook.IsSpellKnown(spell) then return true end
    end
    return false
end

---------------------------------------------------------------- Your choices

-- The focuses your class can choose from; one means there is no choice.
function ns.Focuses()
    return ns.CLASSES[class] or {}
end

function ns.Focus()
    local focuses = ns.Focuses()
    for _, focus in ipairs(focuses) do
        if focus.key and focus.key == ns.char.focus then return focus end
    end
    return focuses[1]
end

-- Your own changes to the focus's list: chain name = true (promoted) or false (demoted).
local function Choices()
    local key = ns.Focus().key or "all"
    ns.char.lists[key] = ns.char.lists[key] or {}
    return ns.char.lists[key]
end

-- How the focus lists a chain, or nil.
local function Listed(name)
    for _, use in ipairs(ns.Focus().list) do
        if use == name then return { name } end
        if type(use) == "table" and use[1] == name then return use end
    end
end

-- Whether a chain is on the list without your changes.
local function IsDefault(name, level)
    local use = Listed(name)
    return use ~= nil and level >= (use.from or 1) and level <= (use.to or MAX_LEVEL) and not Covered(name)
end

local function IsOnList(name, level)
    local choice = Choices()[name]
    if choice ~= nil then return choice end
    return IsDefault(name, level)
end

-- Promotes a chain to your list, or demotes it to Other.
function ns.Move(name, onList)
    if onList == IsDefault(name, UnitLevel("player")) then onList = nil end
    Choices()[name] = onList
end

---------------------------------------------------------------- Amounts

-- How many hours of play are left before a level. Of your own level only the rest counts.
local function HoursUntil(from, target)
    local hours = 0
    for level = from, math.min(target, MAX_LEVEL) - 1 do
        local part = 1
        if level == UnitLevel("player") and (UnitXPMax("player") or 0) > 0 then
            part = 1 - UnitXP("player") / UnitXPMax("player")
        end
        hours = hours + ns.HOURS[math.floor(level / 10) + 1] * part
    end
    return hours
end

local function Stack(item)
    return C_Item.GetItemMaxStackSizeByID(item) or ns.KINDS[ns.KIND_OF[item]].stack
end

-- Enough until the next version takes over, at most a full stack.
local function Estimate(item, level, untilLevel)
    local amount = ns.AT_60
    if level < MAX_LEVEL then
        local hours = HoursUntil(math.max(level, ns.LEVEL_OF[item]), untilLevel or MAX_LEVEL)
        amount = math.max(math.ceil(hours * ns.KINDS[ns.KIND_OF[item]].perHour - 0.001), 1)
    end
    return math.min(amount, Stack(item))
end

-- Changes how many of a row's item to keep, or in Luxury how many one click buys.
function ns.ChangeAmount(row, change)
    local store, least = ns.char.amounts, 0
    if row.batch then store, least = ns.char.batch, 1 end
    local amount = math.min(math.max(row.need + change, least), Stack(row.item))
    store[row.item] = amount ~= row.auto and amount or nil
end

---------------------------------------------------------------- The lists

-- What a chain has to offer at a level: best (for your list), regular (the best that is no
-- luxury), luxury, and coming (rows for the rest of the bracket). untilLevel is when the next
-- version takes over.
local function Look(name, level, last)
    local chain, use, choice = Chain(name), Listed(name) or {}, Choices()[name]
    local onList, from, to = choice, 1, chain.to or MAX_LEVEL
    if choice == nil then
        onList, from = use[1] ~= nil and not Covered(name), use.from or 1
        if level > (use.to or MAX_LEVEL) then onList = false else to = math.min(to, use.to or MAX_LEVEL) end
    end
    local look = { chain = chain, suits = use[1] ~= nil, coming = {} }
    if level > (chain.to or MAX_LEVEL) then return look end
    local previous -- the row the next version ends
    for _, entry in ipairs(chain) do
        local item, needs, luxury = entry[1], entry[2], entry[4]
        if use.luxury and use.luxury[item] then luxury = true end
        if use.on and use.on[item] then luxury = false end
        if luxury then
            if needs <= level then look.luxury = item end
        else
            if previous then previous.untilLevel = math.min(previous.untilLevel, needs) end
            previous = { item = item, untilLevel = to < MAX_LEVEL and to + 1 or MAX_LEVEL }
            if needs <= level then
                look.current, look.luxury = previous, nil
                if onList and needs >= from then look.best = previous end
            elseif onList and needs >= from and needs <= math.min(last, to) then
                previous.level = needs
                tinsert(look.coming, previous)
            end
        end
    end
    if look.current then look.regular, look.untilLevel = look.current.item, look.current.untilLevel end
    return look
end

local function CanUse(chain)
    return (hasMana or not chain.mana) and (not chain.only or chain.only == class)
end

-- The names of the chains you can use, those the focus lists first.
local function Names()
    local names, seen = {}, {}
    for _, use in ipairs(ns.Focus().list) do
        local name = type(use) == "table" and use[1] or use
        seen[name] = true
        tinsert(names, name)
    end
    for _, name in ipairs(ns.ORDER) do
        if not seen[name] and CanUse(Chain(name)) then tinsert(names, name) end
    end
    return names
end

local function LookAtAll(level)
    local last = math.min(level - level % 10 + 9, MAX_LEVEL)
    local looks = {}
    for _, name in ipairs(Names()) do tinsert(looks, Look(name, level, last)) end
    return looks, last
end

-- For the settings page: the types on your list and the others, as { name, label, item }.
-- `item` is the version for your level. Types with only luxuries can't be moved.
function ns.Types()
    local level, mine, others = UnitLevel("player"), {}, {}
    for _, name in ipairs(Names()) do
        local chain, item = Chain(name), nil
        for _, entry in ipairs(chain) do
            if not entry[4] and (not item or entry[2] <= level) then item = entry[1] end
        end
        if item and level <= (chain.to or MAX_LEVEL) then
            tinsert(IsOnList(name, level) and mine or others, { name = name, label = chain.label, item = item })
        end
    end
    return mine, others
end

-- Adds a row to the group with that title.
local function Add(groups, byTitle, title, row)
    if not byTitle[title] then
        byTitle[title] = { title = title, items = {} }
        tinsert(groups, byTitle[title])
    end
    tinsert(byTitle[title].items, row)
end

-- Your list by level: what to have now, then a group for each level left in the bracket that
-- brings something new.
function ns.Groups(level)
    local looks, last = LookAtAll(level)
    local now, byLevel = { title = "NOW", items = {} }, {}
    local seen = {} -- two chains can share an item
    for _, look in ipairs(looks) do
        if look.best and not seen[look.best.item] then
            seen[look.best.item] = true
            tinsert(now.items, look.best)
        end
        for _, row in ipairs(look.coming) do
            if not seen[row.item] then
                seen[row.item] = true
                byLevel[row.level] = byLevel[row.level] or { title = "LEVEL " .. row.level, level = row.level, items = {} }
                tinsert(byLevel[row.level].items, row)
            end
        end
    end
    local groups = { now }
    for needs = level + 1, last do
        if byLevel[needs] then tinsert(groups, byLevel[needs]) end
    end
    return groups
end

-- The luxuries you can use, those that suit your focus first.
function ns.Luxury(level)
    local groups, titles, side = {}, {}, ns.Focus().side
    local looks = LookAtAll(level)
    for pass = 1, 2 do
        for _, look in ipairs(looks) do
            local fits = look.suits or not look.chain.side or look.chain.side == side
            if look.luxury and fits == (pass == 1) then
                Add(groups, titles, pass == 1 and "FOR YOUR BUILD" or "FOR OTHER BUILDS",
                    { item = look.luxury, batch = true })
            end
        end
    end
    return groups
end

-- The best version of everything that is not on your list, by kind.
function ns.Other(level)
    local groups, titles = {}, {}
    for _, look in ipairs((LookAtAll(level))) do
        if look.regular and not look.best then
            Add(groups, titles, TITLES[look.chain.kind], { item = look.regular, untilLevel = look.untilLevel })
        end
    end
    -- An item two chains share is shown once.
    local shown = {}
    for _, group in ipairs(ns.Groups(level)[1].items) do shown[group.item] = true end
    for g = #groups, 1, -1 do
        local items = groups[g].items
        local kept = {}
        for _, row in ipairs(items) do
            if not shown[row.item] then
                shown[row.item] = true
                tinsert(kept, row)
            end
        end
        groups[g].items = kept
        if #kept == 0 then tremove(groups, g) end
    end
    return groups
end

-- Fills in a row: auto (the estimate), need, bags, mail, short. Buy all leaves extra rows
-- (Luxury, Other) alone. A batch row (Luxury) buys its amount whatever you have.
local function Count(row, level, extra)
    local item = row.item
    row.extra = extra
    row.auto = row.batch and 1 or Estimate(item, level, row.untilLevel)
    row.need = math.min((row.batch and ns.char.batch or ns.char.amounts)[item] or row.auto, Stack(item))
    row.bags, row.mail = C_Item.GetItemCount(item) or 0, OlsenForever.Mail.Amount(item)
    row.short = row.batch and row.need or math.max(row.need - row.bags - row.mail, 0)
end

-- What to have now, the groups for the right side, and all rows in the order to buy and price
-- them. `view` is "coming", "luxury" or "other".
function ns.Lists(view)
    local level = UnitLevel("player")
    local mine, all = ns.Groups(level), {}
    local now, side = tremove(mine, 1), mine
    for _, row in ipairs(now.items) do Count(row, level) tinsert(all, row) end
    for _, group in ipairs(mine) do
        for _, row in ipairs(group.items) do Count(row, level) tinsert(all, row) end
    end
    if view == "luxury" or view == "other" then
        side = view == "luxury" and ns.Luxury(level) or ns.Other(level)
        for _, group in ipairs(side) do
            for _, row in ipairs(group.items) do Count(row, level, true) tinsert(all, row) end
        end
    end
    return now, side, all
end
