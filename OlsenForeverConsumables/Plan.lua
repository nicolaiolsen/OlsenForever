-- Works out what to have now, what comes up in the next levels, how much is left after those,
-- and what goes under Endgame and Other.
local _, ns = ...
local D = OlsenForever.Diagnostics

local MAX_LEVEL = 60
local AHEAD = 4 -- levels whose items "Coming up" lists; the later ones are summed up
local TITLES = { food = "FOOD", elixir = "ELIXIRS", stone = "WEAPON", oil = "WEAPON", scroll = "WEAPON",
    healing = "POTIONS", mana = "POTIONS", utility = "UTILITY" }
local ORDER = { "FOOD", "ELIXIRS", "WEAPON", "POTIONS", "UTILITY" }

-- Axes, swords, polearms, warglaives and daggers. Everything else takes weightstones.
local SHARP = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [9] = true, [15] = true }

local class = select(2, UnitClass("player"))
local hasMana = class ~= "WARRIOR" and class ~= "ROGUE"

function ns.HasList()
    return ns.CLASSES[class] ~= nil
end

local function StoneFor(weapon)
    return SHARP[weapon and select(7, C_Item.GetItemInfoInstant(weapon))] and "sharpStone" or "bluntStone"
end

-- The weapons you hold: the main hand, and the off-hand if it holds a weapon (not a shield or
-- a held-in-off-hand item).
local function Weapons()
    local weapons, staff = {}, false
    for _, slot in ipairs({ INVSLOT_MAINHAND or 16, INVSLOT_OFFHAND or 17 }) do
        local item = GetInventoryItemID("player", slot)
        if item then
            local classID, subclass = select(6, C_Item.GetItemInfoInstant(item))
            if classID == 2 then -- weapon
                tinsert(weapons, subclass or -1)
                if subclass == 10 then staff = true end
            end
        end
    end
    return weapons, staff
end

-- The weapon stone chains your weapons take, with how many weapons each: { name, weapons }.
-- Without a weapon it is weightstones for one.
local function StoneChains(weapons)
    local chains, byName = {}, {}
    for _, subclass in ipairs(weapons) do
        local name = SHARP[subclass] and "sharpStone" or "bluntStone"
        if byName[name] then
            byName[name][2] = byName[name][2] + 1
        else
            byName[name] = { name, 1 }
            tinsert(chains, byName[name])
        end
    end
    if #chains == 0 then chains[1] = { "bluntStone", 1 } end
    return chains
end

-- The stone chain follows the main hand; the lists add the off-hand's with StoneChains.
local function Chain(name)
    if name == "stone" then
        name = StoneFor(GetInventoryItemID("player", INVSLOT_MAINHAND or 16))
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

---------------------------------------------------------------- This visit

-- What lasts until you close the auction house, not only until you leave the page:
--   picks[type] = the rank for this visit, false = the best one
--   amounts[item], batch[item] = your own numbers
--   soldOut[item] = a finished lookup found none, so the automatic choice moves down
--   reported[item] = what was last recorded about its row
local visit

local function NewVisit()
    visit = { picks = {}, amounts = {}, batch = {}, soldOut = {}, exhausted = {}, reported = {} }
end
NewVisit()

function ns.ClearVisit()
    local cleared = 0
    for _, store in ipairs({ visit.picks, visit.amounts, visit.batch }) do
        for _ in pairs(store) do cleared = cleared + 1 end
    end
    NewVisit()
    if cleared > 0 then D.Event("info", "Consumables", "TemporaryOverridesCleared", nil, cleared) end
end

function ns.ResetAmounts()
    wipe(visit.amounts)
    wipe(visit.batch)
end

function ns.ResetPicks()
    wipe(ns.char.picks)
    wipe(visit.picks)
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

function ns.IsOnList(name)
    local choice = Choices()[name]
    if choice ~= nil then return choice end
    return IsDefault(name, UnitLevel("player"))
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

local gourmandTree -- the Legacy tree with the Gourmand node, once found
local retryGourmandAt = 0
local gourmandRank -- the last rank recorded
local foodPerHour -- by your rank, nil while it can't be read

-- The rank of the Gourmand perk in force, or nil.
local function ReadGourmand()
    local perk = ns.GOURMAND
    if not (C_Traits and C_Traits.GetTreeNodes and C_Traits.GetConfigIDByTreeID and C_Traits.GetNodeInfo) then return end
    if gourmandTree then
        D.Count("Consumables", "GourmandTreeReuses")
    else
        -- A missing tree should not turn every auction refresh into another search.
        local now = GetTime()
        if now < retryGourmandAt then return end
        retryGourmandAt = now + 5
        D.Count("Consumables", "GourmandTreeScans")
        for _, tree in ipairs(perk.trees) do
            for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
                if node == perk.node then gourmandTree = tree break end
            end
            if gourmandTree then break end
        end
    end
    local config = gourmandTree and C_Traits.GetConfigIDByTreeID(gourmandTree)
    local info = config and C_Traits.GetNodeInfo(config, perk.node)
    local rank = info and info.maxRanks == 3 and info.activeRank
    if rank and perk.perHour[rank] then return rank end
end

local function CheckGourmand()
    local ok, rank = pcall(ReadGourmand)
    if not ok then rank = nil end
    foodPerHour = rank and ns.GOURMAND.perHour[rank]
    if rank and rank ~= gourmandRank then
        gourmandRank = rank
        D.Event("info", "Consumables", "GourmandDetected", nil, rank)
    end
end

-- The highest target: a stack, or the fixed amount if that is more.
local function Most(item)
    return math.max(Stack(item), ns.KEEP_OF[item] or 0)
end

-- Enough until the next version takes over, for at most the hours you set and at most a
-- full stack. Weapon items count once per weapon they go on. Some have a fixed amount instead.
local function Estimate(item, level, untilLevel, weapons)
    if ns.KEEP_OF[item] then return ns.KEEP_OF[item] end
    local hours = ns.char.hours
    if level < MAX_LEVEL then
        hours = math.min(hours, HoursUntil(math.max(level, ns.LEVEL_OF[item]), untilLevel or MAX_LEVEL))
    end
    local kind = ns.KIND_OF[item]
    local perHour = (kind == "food" and foodPerHour or ns.KINDS[kind].perHour) * (weapons or 1)
    local amount = math.max(math.ceil(hours * perHour - 0.001), 1)
    return math.min(amount, Stack(item))
end

-- Changes how many of a row's item to keep, or in Endgame how many one click buys.
function ns.ChangeAmount(row, change)
    local store, least = visit.amounts, 0
    if row.batch then store, least = visit.batch, 1 end
    local amount = math.min(math.max(row.need + change, least), Most(row.item))
    -- A fallback row keeps even the estimate, or it would take the sold out rank's number again.
    store[row.item] = (amount ~= row.auto or row.fallback) and amount or nil
end

---------------------------------------------------------------- The lists

-- One snapshot per plan or rank menu. Cache misses too, since an unseen
-- rank can be checked repeatedly while working out when other ranks end.
local function Prices()
    local cache = {}
    return function(item)
        if cache[item] == nil then cache[item] = OlsenForever.Auction.ScanPrice(item) or false end
        return cache[item] or nil
    end
end

-- Where a picked item is in a chain, or nil for the best one. Both kinds of weapon stones share
-- the pick, by level.
local function PickIndex(name, chain, pick)
    for i, entry in ipairs(pick and chain or {}) do
        if entry[1] == pick or entry[2] == ns.LEVEL_OF[pick] and name == "stone" then return i end
    end
end

-- The pick in use: this visit's if you made one, else your setting.
local function PickFor(name)
    local pick = visit.picks[name]
    if pick == nil then pick = ns.char.picks[name] end
    return pick or nil
end

-- Your setting for a type, nil for the best one. It also replaces this visit's pick.
function ns.Pick(name, item)
    ns.char.picks[name] = item
    visit.picks[name] = nil
end

-- A rank until you close the auction house: an item, false for the best one, or nil to go back
-- to your setting.
function ns.PickForVisit(name, item)
    visit.picks[name] = item
end

-- Whether the best rank can be this one: basic, and seen for sale (if any rank ever was).
local function Suggests(chain, price)
    local scanned = false
    for _, entry in ipairs(chain) do scanned = scanned or price(entry[1]) ~= nil end
    return function(entry) return not entry[4] and (not scanned or price(entry[1]) ~= nil) end
end

-- What a chain has to offer at a level: current (the row in use: your pick, or the best basic
-- rank for sale), best (the same if it is on your list), and coming (rows for the later levels).
-- untilLevel is when the next rank takes over. Coming rows with a tag are not going to be used
-- by themselves: endgame ranks, those never for sale, and those above the one you picked.
-- `stone` is the stone chain to use for "stone", and weapons how many weapons the rows are for.
-- An automatic choice on your list that is sold out this visit moves down to the next basic
-- rank, seen for sale or not (row.fallback is the rank it replaces). With none left the row
-- stays and says so (row.soldOut). A rank you picked is never replaced.
local function Look(name, level, price, coming, stone, weapons)
    local chain, use, choice = stone and ns.CHAINS[stone] or Chain(name), Listed(name) or {}, Choices()[name]
    local onList, from, to = choice, 1, MAX_LEVEL
    if choice == nil then
        onList, from = use[1] ~= nil and not Covered(name), use.from or 1
        if level > (use.to or MAX_LEVEL) then onList = false else to = use.to or MAX_LEVEL end
    end
    local suggested, pick = Suggests(chain, price), PickIndex(name, chain, PickFor(name))
    local last = pick or #chain -- ranks after it are not used
    local index, fallback
    for i = 1, last do
        if chain[i][2] <= level then
            if i == pick or suggested(chain[i]) then index = i end
            if not chain[i][4] then fallback = i end
        end
    end
    index = index or fallback

    local preferred, covers, soldOut
    if index and index ~= pick and onList and chain[index][2] >= from and visit.soldOut[chain[index][1]] then
        local lower
        for i = index - 1, 1, -1 do
            local entry = chain[i]
            if not entry[4] and entry[2] <= level and entry[2] >= from and not visit.soldOut[entry[1]] then
                lower = i
                break
            end
        end
        if lower then
            preferred, covers = chain[index][1], {}
            for i = index, lower + 1, -1 do
                if visit.soldOut[chain[i][1]] then tinsert(covers, chain[i][1]) end
            end
            index = lower
        else
            soldOut = true
            visit.exhausted[chain[index][1]] = true
        end
    end
    -- When the top rank comes back, keep counting partially bought substitutes this visit.
    if index and index ~= pick and not preferred and visit.exhausted[chain[index][1]] then
        covers = {}
        for i = index - 1, 1, -1 do
            local entry = chain[i]
            if not entry[4] and entry[2] >= from and visit.soldOut[entry[1]] then
                tinsert(covers, entry[1])
            end
        end
    end

    local function Row(i)
        local ends = to < MAX_LEVEL and to + 1 or MAX_LEVEL
        for j = i + 1, last do
            -- A sold out rank does not cut short what stands in for it.
            if (j == pick or suggested(chain[j])) and not (preferred and visit.soldOut[chain[j][1]]) then
                ends = math.min(ends, math.max(chain[j][2], chain[i][2]))
            end
        end
        return { item = chain[i][1], untilLevel = ends, chain = name, picked = i == pick, weapons = weapons }
    end
    -- A cheaper rank that comes no earlier than a better one is only worth picking.
    local function IsStep(i)
        if i == pick then return true end
        for j = i + 1, #chain do
            if suggested(chain[j]) and chain[j][2] <= chain[i][2] then return false end
        end
        return true
    end

    local look = { name = name, chain = chain, suits = use[1] ~= nil, coming = {} }
    if index then
        look.current = Row(index)
        look.current.automatic = index ~= pick
        look.current.fallback, look.current.covers, look.current.soldOut = preferred, covers, soldOut
        if onList and (index == pick and level or chain[index][2]) >= from then look.best = look.current end
    end
    if not coming or not onList then return look end
    for i, entry in ipairs(chain) do
        local needs = entry[2]
        if needs > level and needs >= from and needs <= to and IsStep(i) then
            local row = Row(i)
            row.level = needs
            if i ~= pick then
                row.tag = entry[4] and "endgame" or i > last and "not picked" or not suggested(entry) and "none for sale" or nil
            end
            row.batch = row.tag ~= nil
            tinsert(look.coming, row)
        end
    end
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
        -- Both stone chains are usable by every class. LookAtAll already read both hands.
        if not seen[name] and (name == "stone" or CanUse(Chain(name))) then tinsert(names, name) end
    end
    return names
end

-- Weapon stones get a look per kind of stone your weapons take, attack oils count each weapon.
-- Spell oils stay at one, for the main hand. Without a staff, staff scrolls are left out of
-- every list, whatever your settings say.
local function LookAtAll(level, price, coming)
    D.Count("Consumables", "SelectionPasses")
    price = price or Prices()
    local weapons, staff = Weapons()
    local looks, scrolls, skipped = {}, 0, 0
    for _, name in ipairs(Names()) do
        local chain = ns.CHAINS[name]
        if name == "stone" then
            for _, stone in ipairs(StoneChains(weapons)) do tinsert(looks, Look(name, level, price, coming, stone[1], stone[2])) end
        elseif chain.kind == "scroll" and not staff then
            skipped = skipped + 1
        elseif chain.kind == "oil" and chain.side == "attack" then
            tinsert(looks, Look(name, level, price, coming, nil, math.max(#weapons, 1)))
        else
            if chain.kind == "scroll" then scrolls = scrolls + 1 end
            tinsert(looks, Look(name, level, price, coming))
        end
    end
    if scrolls > 0 then D.Count("Consumables", "StaffScrollLooks", scrolls) end
    if skipped > 0 then D.Count("Consumables", "StaffScrollSkips", skipped) end
    return looks
end

-- Adds a row to the group with that title.
local function Add(groups, byTitle, title, row)
    if not byTitle[title] then
        byTitle[title] = { title = title, items = {} }
        tinsert(groups, byTitle[title])
    end
    tinsert(byTitle[title].items, row)
end

-- For the settings page: every type you can use, grouped by kind and always in the same order.
-- A row is { name, label, item }, with the version for your level. Types with only endgame
-- items are left out, as they can't be on the list.
function ns.Types()
    local level, groups, byTitle = UnitLevel("player"), {}, {}
    for _, title in ipairs(ORDER) do
        for _, name in ipairs(ns.ORDER) do
            local chain, item = Chain(name), nil
            for _, entry in ipairs(chain) do
                if not entry[4] and (not item or entry[2] <= level) then item = entry[1] end
            end
            if item and TITLES[chain.kind] == title and CanUse(chain) then
                Add(groups, byTitle, title, { name = name, label = chain.label, item = item })
            end
        end
    end
    return groups
end

-- Whether a type has more than one rank to choose from.
function ns.HasRanks(name)
    return #Chain(name) > 1
end

-- All ranks of a type: { item, level, endgame, price, current, picked, saved }. `current` is the
-- one in use at your level, `picked` the pick in use and `saved` the one in your settings.
function ns.Ranks(name)
    local chain, price = Chain(name), Prices()
    local ranks = { label = chain.label }
    local current = Look(name, UnitLevel("player"), price).current
    local pick, saved = PickIndex(name, chain, PickFor(name)), PickIndex(name, chain, ns.char.picks[name])
    for i, entry in ipairs(chain) do
        tinsert(ranks, { item = entry[1], level = entry[2], endgame = entry[4] == true, price = price(entry[1]),
            current = current ~= nil and current.item == entry[1], picked = i == pick, saved = i == saved })
    end
    return ranks
end

-- Your list: what to have now, what the next levels bring, and the levels after those as sums
-- per bracket ({ bracket, first, last, rows }).
function ns.Groups(level, looks, nowOnly)
    local now = { title = "NOW", items = {} }
    -- Two chains can share an item, such as Elemental Sharpening Stone for a sword and a mace:
    -- it is shown once, for the weapons of both.
    local seen = {}
    local function Take(list, row)
        local shown = seen[row.item]
        if shown then
            if shown.weapons and row.weapons and shown.chain == row.chain then
                shown.weapons = shown.weapons + row.weapons
            end
            return
        end
        -- Combine weapon counts on a private row so regrouping the same
        -- selections cannot add a second weapon twice.
        if row.weapons then
            local copy = {}
            for key, value in pairs(row) do copy[key] = value end
            row = copy
        end
        seen[row.item] = row
        tinsert(list, row)
    end
    looks = looks or LookAtAll(level, nil, not nowOnly)
    for _, look in ipairs(looks) do
        if look.best then Take(now.items, look.best) end
    end
    if nowOnly or level >= MAX_LEVEL then return { now } end

    -- Keep chains in focus order within each level, without scanning every
    -- chain again for every remaining level.
    local byLevel, coming = {}, {}
    for _, look in ipairs(looks) do
        for _, row in ipairs(look.coming) do
            local rows = byLevel[row.level]
            if not rows then rows = {} byLevel[row.level] = rows end
            tinsert(rows, row)
        end
    end
    for needs = level + 1, MAX_LEVEL do
        if byLevel[needs] then
            for _, row in ipairs(byLevel[needs]) do Take(coming, row) end
        end
    end
    local soon, later = { items = {} }, { items = {}, sums = {} }
    local count, byBracket = 0, {}
    for _, row in ipairs(coming) do
        if row.level <= level + AHEAD then
            tinsert(soon.items, row)
        else
            local bracket = math.floor(row.level / 10)
            if not byBracket[bracket] then
                byBracket[bracket] = { bracket = bracket, first = row.level, rows = {} }
                tinsert(later.sums, byBracket[bracket])
            end
            byBracket[bracket].last = row.level
            tinsert(byBracket[bracket].rows, row)
            count = count + 1
        end
    end
    soon.title = ("NEXT %d LEVELS (%d)"):format(AHEAD, #soon.items)
    later.title = ("LATER LEVELS (%d)"):format(count)
    local groups = { now }
    tinsert(groups, soon)
    if count > 0 then tinsert(groups, later) end
    return groups
end

-- The endgame items your class can use, those that suit your focus first. The ones above your
-- level have it in front. What you picked for your list is left out.
function ns.Endgame(level, looks)
    local groups, titles, side, shown = {}, {}, ns.Focus().side, {}
    looks = looks or LookAtAll(level)
    for pass = 1, 2 do
        for _, look in ipairs(looks) do
            local fits = look.suits or not look.chain.side or look.chain.side == side
            for _, entry in ipairs(fits == (pass == 1) and look.chain or {}) do
                if entry[4] and not shown[entry[1]] and not (look.current and look.current.item == entry[1]) then
                    shown[entry[1]] = true
                    Add(groups, titles, pass == 1 and "FOR YOUR BUILD" or "FOR OTHER BUILDS",
                        { item = entry[1], level = entry[2] > level and entry[2] or nil, batch = true })
                end
            end
        end
    end
    return groups
end

-- The best version of everything that is not on your list, by kind.
function ns.Other(level, looks, now)
    local groups, titles = {}, {}
    looks = looks or LookAtAll(level)
    now = now or ns.Groups(level, looks, true)[1]
    for _, look in ipairs(looks) do
        if look.current and not look.best then
            Add(groups, titles, TITLES[look.chain.kind], look.current)
        end
    end
    -- An item two chains share is shown once.
    local shown = {}
    for _, row in ipairs(now.items) do shown[row.item] = true end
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
-- (everything but Now) alone. A batch row (Endgame and tagged ones) buys its amount whatever you have.
local function Count(row, level, extra)
    local item = row.item
    row.extra, row.one = extra, true
    row.auto = row.batch and 1 or Estimate(item, level, row.untilLevel, row.weapons)
    local store = row.batch and visit.batch or visit.amounts
    local own = store[item]
    D.Count("Consumables", "ItemCountCalls")
    row.bags, row.mail = C_Item.GetItemCount(item) or 0, OlsenForever.Mail.Amount(item)
    -- What you already have of the sold out ranks counts, so only the rest is bought.
    for i = row.covers and #row.covers or 0, 1, -1 do
        local higher = row.covers[i]
        -- Carry the nearest substitute's target through successive empty searches.
        own = own or store[higher]
        D.Count("Consumables", "ItemCountCalls")
        row.bags = row.bags + (C_Item.GetItemCount(higher) or 0)
        row.mail = row.mail + OlsenForever.Mail.Amount(higher)
    end
    row.need = math.min(own or row.auto, Most(item))
    row.short = row.batch and row.need or math.max(row.need - row.bags - row.mail, 0)
end

-- What the missing items of a later bracket cost by the last scan, without the tagged ones and
-- those never seen.
local function SumUp(sum, level, price)
    sum.cost = 0
    for _, row in ipairs(sum.rows) do
        Count(row, level, true)
        if not row.tag then sum.cost = sum.cost + row.short * (price(row.item) or 0) end
    end
end

---------------------------------------------------------------- Sold out

-- Marks what the auction house turned out to have none of, and unmarks a given up rank that a
-- new lookup found. market.empty(item) and market.stocked(item) answer from finished lookups.
-- Returns whether anything changed, so that the plan has to be made again.
function ns.Recheck(now, market)
    local changed = false
    for _, item in ipairs(now.watch) do
        if not visit.soldOut[item] and market.empty(item) then
            visit.soldOut[item], changed = true, true
        end
    end
    for _, item in ipairs(now.gaveUp) do
        if visit.soldOut[item] and market.stocked(item) then
            visit.soldOut[item], visit.reported[item], changed = nil, nil, true
        end
    end
    return changed
end

-- Notes on `now` what Recheck looks at: the automatic choices you are short of, which can move
-- down, and the rows with nothing left to move down to.
local function Watch(looks, now)
    local short = {}
    now.watch, now.gaveUp = {}, {}
    for _, row in ipairs(now.items) do
        if row.short > 0 then short[row.item] = true end
        if row.soldOut then tinsert(now.gaveUp, row.item) end
    end
    for _, look in ipairs(looks) do
        local best = look.best
        if best and best.automatic and not best.soldOut and short[best.item] then tinsert(now.watch, best.item) end
    end
end

-- Records each replaced or given up row once, not on every plan.
local function Report(now)
    for _, row in ipairs(now.items) do
        local state = row.soldOut and "RanksExhausted" or row.fallback and "RankFallback"
        if state and visit.reported[row.item] ~= state then
            visit.reported[row.item] = state
            D.Event("info", "Consumables", state, nil, row.item)
        end
    end
end

---------------------------------------------------------------- The page's lists

-- What to have now, the groups for the right side, and all rows in the order to buy and price
-- them. `view` is "coming", "endgame" or "other". `open` has the later brackets that are
-- unfolded; only their items need a price. With `market` (see ns.Recheck), sold out ranks are
-- replaced before the lists are returned.
function ns.Lists(view, open, market)
    local level, price = UnitLevel("player"), Prices()
    local coming = view == "coming"
    local looks, side, now
    CheckGourmand()
    repeat
        looks = LookAtAll(level, price, coming)
        side = ns.Groups(level, looks, not coming)
        now = tremove(side, 1)
        for _, row in ipairs(now.items) do
            Count(row, level)
            if row.soldOut then row.extra = true end -- Buy all passes a row with nothing to buy
        end
        Watch(looks, now)
    until not (market and ns.Recheck(now, market))
    Report(now)
    local all = {}
    if view == "endgame" then side = ns.Endgame(level, looks)
    elseif view == "other" then side = ns.Other(level, looks, now) end
    for _, row in ipairs(now.items) do
        if row.short > 0 then row.estimatePrice = price(row.item) end
        tinsert(all, row)
    end
    for _, group in ipairs(side) do
        for _, row in ipairs(group.items) do Count(row, level, true) tinsert(all, row) end
        for _, sum in ipairs(group.sums or {}) do
            SumUp(sum, level, price)
            sum.open = open ~= nil and open[sum.bracket] == true
            for _, row in ipairs(sum.open and sum.rows or {}) do tinsert(all, row) end
        end
    end
    return now, side, all
end
