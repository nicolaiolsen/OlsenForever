-- Decides which gear to buy: what each stat is worth to your class, what is for sale and what is
-- better than what you have.
local _, ns = ...
local Auction = OlsenForever.Auction
local D = OlsenForever.Diagnostics

local FIRST, LAST = 10, 49 -- the levels the lists cover
local AHEAD = 4 -- levels that "Coming up" looks ahead
local BETTER, MARGIN = 1.1, 1 -- a piece must be this many times better, and by this many points
local NEARLY = 0.8 -- the cheapest piece with this part of the best one's gain is suggested
local BRIEFLY = 0.5 -- the same when something better comes at the next level or the one after
local EARLY = 5 -- levels below a quest's own level from which it can be done
local FREE_ROWS = 2 -- pieces shown for a slot under "Quests & drops"
local OUTDONE = 1.2 -- how much better a later piece must be to end this one's use
local AS_GOOD = 0.95 -- when a free piece makes buying pointless
local RECENT = 2 -- days between your last scan and when a piece was last seen for sale
local OPTIONS = 10 -- in the menu of a row
local ALTERNATIVES = 2 -- other suggestions in a buyable row

ns.SLOTS = { 1, 2, 3, 16, 5, 9, 10, 6, 7, 8, 11 }
ns.SLOT_NAMES = { [1] = "Head", [2] = "Neck", [3] = "Shoulders", [16] = "Back", [5] = "Chest", [9] = "Wrists",
    [10] = "Hands", [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Rings" }

---------------------------------------------------------------- What stats are worth

-- For levels 10-19, 20-29, 30-39 and 40-49. From RestedXP's weights, changed where gear-1-39.md says why.
-- One Intellect is one attack power for the shaman; the paladin is a shockadin.
-- "best" marks a piece whose effect beats any stats.
local BUILDS = {
    FROST = {
        sp = { 2.78, 2.82, 2.02, 1.87 }, fr = { 2.65, 2.7, 1.95, 1.82 }, fi = { 0.97, 0.99, 0.71, 0.64 },
        ar = { 0.56, 0.56, 0.4, 0.36 }, int = { 1.02, 1.01, 0.99, 0.98 }, spi = { 1.21, 1.32, 1.65, 1.46 },
        sta = { 0.75, 0.75, 0.75, 0.75 }, mp5 = { 3.71, 4.03, 3.78, 3.19 }, crit = { 3.09, 4.8, 6.1, 7.6 },
    },
    FIRE = {
        sp = { 2.78, 2.82, 2.02, 1.87 }, fi = { 2.65, 2.7, 1.95, 1.82 }, fr = { 0.69, 0.7, 0.51, 0.46 },
        ar = { 0.56, 0.56, 0.4, 0.36 }, int = { 1.02, 1.01, 0.99, 0.98 }, spi = { 1.21, 1.32, 1.65, 1.46 },
        sta = { 0.75, 0.75, 0.75, 0.75 }, mp5 = { 3.71, 4.03, 3.78, 3.19 }, crit = { 3.09, 4.8, 6.1, 7.6 },
    },
    PRIEST = {
        sp = { 2.78, 2.96, 2.22, 2.15 }, sh = { 2.65, 2.8, 2.1, 2.09 }, spi = { 1.97, 2.14, 2, 1.4 },
        int = { 0.66, 0.66, 0.66, 0.56 }, sta = { 0.75, 0.75, 0.75, 0.75 }, mp5 = { 3.71, 4.03, 3.78, 2.55 },
        crit = { 0.93, 1.51, 2.01, 3 },
    },
    WARLOCK = {
        sp = { 2.78, 2.82, 2.02, 1.87 }, sh = { 2.65, 2.7, 1.95, 1.82 }, fi = { 1.11, 1.13, 0.81, 0.73 },
        spi = { 1.17, 1.28, 1.23, 1.05 }, int = { 0.71, 0.67, 0.66, 0.66 }, sta = { 0.82, 0.82, 0.86, 0.86 },
        mp5 = { 3.71, 4.03, 3.78, 3.19 }, crit = { 0.65, 1.06, 1.4, 1.8 },
    },
    ROGUE = {
        agi = { 2.03, 1.85, 1.71, 1.63 }, str = { 1, 1, 1, 1 }, ap = { 1, 1, 1, 1 }, sta = { 0.75, 0.75, 0.75, 0.75 },
        spi = { 0.2, 0.2, 0.2, 0.2 }, crit = { 3.09, 4.8, 6.1, 10 },
    },
    DRUID = {
        str = { 2, 2, 2, 2 }, agi = { 0.75, 1.75, 2, 2.1 }, ap = { 1, 1, 1, 1 }, sta = { 1, 0.75, 0.75, 0.75 },
        int = { 0.65, 0.55, 0.55, 0.55 }, spi = { 0.8, 0.65, 0.65, 0.65 }, crit = { 3.09, 5.28, 6.71, 12 },
        best = { 0, 0, 0, 1000 },
    },
    HUNTER = {
        agi = { 2.82, 2.56, 2.62, 2.57 }, ap = { 1, 1, 1, 1 }, sta = { 0.75, 0.75, 0.75, 0.75 },
        int = { 0.6, 0.6, 0.6, 0.8 }, spi = { 0.5, 0.5, 0.5, 0.5 }, str = { 0.2, 0.2, 0.2, 0.2 },
        mp5 = { 3.71, 4.03, 3.78, 3.2 }, crit = { 3.4, 5.28, 6.71, 8.4 },
    },
    SHAMAN = {
        str = { 2, 2, 2, 2 }, int = { 1.3, 1.55, 1.65, 1.75 }, ap = { 1, 1, 1, 1 }, agi = { 0.39, 0.63, 0.78, 0.81 },
        sta = { 0.7, 0.7, 0.7, 0.7 }, spi = { 0.5, 0.5, 0.9, 0.9 }, sp = { 0.83, 0.85, 0.61, 0.55 },
        na = { 0.83, 0.85, 0.61, 0.55 }, mp5 = { 4, 4, 4, 4 }, crit = { 4.35, 7.14, 9.98, 13 },
    },
    PALADIN = {
        sp = { 2, 2, 2, 2 }, ho = { 1.7, 1.7, 1.7, 1.7 }, str = { 1.2, 1.6, 1.6, 1.6 }, int = { 1, 1, 1, 1 },
        sta = { 0.75, 0.75, 0.75, 0.75 }, spi = { 0.6, 0.6, 0.6, 0.6 }, ap = { 0.35, 0.35, 0.35, 0.35 },
        agi = { 0.2, 0.2, 0.2, 0.4 }, heal = { 0.3, 0.3, 0.3, 0.3 }, mp5 = { 3, 3, 3, 3 }, crit = { 5, 5, 5, 8 },
    },
    WARRIOR = {
        str = { 2, 2, 2, 2 }, ap = { 1, 1, 1, 1 }, agi = { 0.87, 0.87, 0.92, 0.86 }, sta = { 0.75, 0.75, 0.75, 0.75 },
        spi = { 0.3, 0.3, 0.3, 0.3 }, crit = { 3.71, 5.76, 8.05, 10 },
    },
}
local WEARS = { MAGE = "C", PRIEST = "C", WARLOCK = "C", ROGUE = "CL", DRUID = "CL", HUNTER = "CL", SHAMAN = "CL",
    PALADIN = "CLM", WARRIOR = "CLM" }
local WEARS_AT_40 = { HUNTER = "M", SHAMAN = "M", PALADIN = "P", WARRIOR = "P" }

local class = select(2, UnitClass("player"))

function ns.HasList()
    return WEARS[class] ~= nil
end

function ns.IsMage()
    return class == "MAGE"
end

local function Build()
    return BUILDS[class] or BUILDS[ns.char.school]
end

-- 1 for levels 10-19, 2 for 20-29, 3 for 30-39, 4 for 40-49.
local function Bracket(level)
    return math.min(math.max(math.floor(level / 10), 1), 4)
end

-- The level from which your class can wear the armor, false for never.
local function WearLevel(item, kind, level)
    if ns.ONLY[item] and ns.ONLY[item] ~= class then return false end
    local armor = kind:sub(1, 1)
    if armor == "K" or armor == "N" or armor == "R" or WEARS[class]:find(armor) then return level end
    return armor == WEARS_AT_40[class] and math.max(level, 40)
end

local function WornFrom(piece)
    if piece.from == nil then piece.from = WearLevel(piece.item, piece.kind, piece.level) end
    return piece.from
end

local scores = {} -- [piece] = { by bracket }

function ns.Score(piece, level)
    local bracket = Bracket(level)
    scores[piece] = scores[piece] or {}
    if not scores[piece][bracket] then
        local build, score = Build(), 0
        for stat, amount in pairs(piece.stats) do
            score = score + amount * (build[stat] and build[stat][bracket] or 0)
        end
        scores[piece][bracket] = score
    end
    return scores[piece][bracket]
end

local function Beats(score, other)
    return score >= other * BETTER and score >= other + MARGIN
end

---------------------------------------------------------------- What is for sale

local named, greens -- wearable pieces and green bases in the local catalogue
local free -- [slot] = wearable pieces that are not sold
local offers -- [slot] = wearable pieces seen in the scan, nil until it is needed
local scanned = {} -- [piece] = its price in the scan
local hasScan = false
local best = {} -- [slot][level] = the best score within the price limit
local bestBuilds = 0 -- for diagnostics, counted once per ns.Lists

local function Catalogue()
    local span = D.Begin("Gear", "Catalogue")
    named, greens, free = {}, {}, {}
    for _, slot in ipairs(ns.SLOTS) do free[slot] = {} end
    for item in pairs(ns.ITEMS) do
        local piece = ns.Piece(item)
        local from = WornFrom(piece)
        if from and from <= LAST then tinsert(named, piece) end
    end
    for item, data in pairs(ns.GREENS) do
        local _, kind, level = strsplit("|", data)
        local from = WearLevel(item, kind, tonumber(level))
        if from and from <= LAST then tinsert(greens, item) end
    end
    for item in pairs(ns.FREE) do
        local piece = ns.Piece(item)
        if WornFrom(piece) then
            local quest = tonumber(piece.source:match("quest level (%d+)"))
            piece.ready = math.max(piece.from, quest and quest - EARLY or 0) -- when you can have it
            tinsert(free[piece.slot], piece)
        end
    end
    D.Finish(span, "Done")
end

local function FindOffers()
    local span = D.Begin("Gear", "FindOffers")
    if not named then Catalogue() end
    offers, hasScan = {}, false
    wipe(scanned)
    for _, slot in ipairs(ns.SLOTS) do offers[slot] = {} end
    local database = Auctionator and Auctionator.Database
    if not database then
        D.Finish(span, "NoDatabase")
        return
    end
    local found, newest, lookups = {}, nil, 0
    local function Record(piece, price, age)
        if not piece or not age then return end
        WornFrom(piece)
        tinsert(found, { piece = piece, price = price, age = age })
        if not newest or age < newest then newest = age end
    end
    for _, piece in ipairs(named) do
        local price = database:GetPrice(piece.key)
        lookups = lookups + 1
        if price and price > 0 then Record(piece, price, database:GetPriceAge(piece.key)) end
    end
    for _, item in ipairs(greens) do
        local prefix = "gr:" .. item .. ":"
        for suffix in pairs(ns.SUFFIXES) do
            local key = prefix .. suffix
            local price = database:GetPrice(key)
            lookups = lookups + 1
            -- Resolve suffix stats only for variants seen, using the same local piece data as owned gear.
            if price and price > 0 then Record(ns.Piece(item, suffix), price, database:GetPriceAge(key)) end
        end
    end
    hasScan = newest ~= nil
    for _, offer in ipairs(found) do
        if offer.age <= newest + RECENT then
            local piece = offer.piece
            scanned[piece] = offer.price
            tinsert(offers[piece.slot], piece)
        end
    end
    D.Count("Gear", "PriceLookups", lookups)
    D.Finish(span, "Done")
end

-- Looks at the last scan and the prices again.
function ns.Forget()
    offers = nil
    wipe(best)
end

-- Weighs everything again, after the settings changed.
function ns.Reweigh()
    wipe(scores)
    wipe(best)
end

function ns.Price(piece)
    if not offers then FindOffers() end
    return scanned[piece] or false
end

function ns.HasScan()
    if not offers then FindOffers() end
    return hasScan
end

local function Limit(level)
    return ns.char.limits[Bracket(level)] * 10000
end

---------------------------------------------------------------- Choosing

-- The pieces for a slot that beat `score` at this level, as { piece, score, price }. `from` is the
-- lowest level they may need.
local function Upgrades(slot, level, score, from)
    local found = {}
    for _, piece in ipairs(offers[slot]) do
        local price = piece.from <= level and piece.from >= (from or 0) and ns.Price(piece)
        if price then
            local worth = ns.Score(piece, level)
            if Beats(worth, score) then tinsert(found, { piece = piece, score = worth, price = price }) end
        end
    end
    return found
end

-- The cheapest of the upgrades that gives nearly as much as the best one.
local function Choose(upgrades, score, fits, nearly, taken)
    local function Available(upgrade)
        return not (taken and taken[upgrade.piece.key]) and fits(upgrade)
    end
    local most = 0
    for _, upgrade in ipairs(upgrades) do
        if Available(upgrade) then most = math.max(most, upgrade.score - score) end
    end
    local pick
    for _, upgrade in ipairs(upgrades) do
        if Available(upgrade) and upgrade.score - score >= most * (nearly or NEARLY) and (not pick or upgrade.price < pick.price
            or upgrade.price == pick.price and (upgrade.score > pick.score
                or upgrade.score == pick.score and upgrade.piece.key < pick.piece.key)) then
            pick = upgrade
        end
    end
    return pick
end

-- The best score you can buy for a slot at a level without passing the price limit.
local function BestAt(slot, level)
    best[slot] = best[slot] or {}
    if not best[slot][level] then
        local most, limit = 0, Limit(level)
        for _, piece in ipairs(offers[slot]) do
            local price = piece.from <= level and ns.Price(piece)
            if price and price <= limit then most = math.max(most, ns.Score(piece, level)) end
        end
        best[slot][level] = most
        bestBuilds = bestBuilds + 1
    end
    return best[slot][level]
end

-- The last level before something clearly better can be bought.
local function LastsTo(piece, level)
    for later = level + 1, LAST do
        if BestAt(piece.slot, later) >= ns.Score(piece, later) * OUTDONE then return later - 1 end
    end
    return LAST
end

-- A free piece that makes buying this one pointless within the next levels.
local function FreeInstead(piece, level)
    local found
    for _, other in ipairs(free[piece.slot]) do
        local at = math.max(other.ready, level)
        if at <= level + AHEAD and ns.Score(other, at) >= ns.Score(piece, at) * AS_GOOD
            and (not found or other.ready < found.ready) then
            found = other
        end
    end
    return found
end

---------------------------------------------------------------- What you have

local owned = {}
local mineByLevel = {} -- [level][slot], for this refresh

-- Your best pieces for a slot at a level, the best one first.
local function Mine(slot, level)
    mineByLevel[level] = mineByLevel[level] or {}
    local bySlot = mineByLevel[level]
    if bySlot[slot] then return bySlot[slot] end
    local mine = {}
    for _, have in ipairs(owned) do
        local from = have.piece.slot == slot and WornFrom(have.piece)
        if from and from <= level then
            tinsert(mine, { piece = have.piece, where = have.where, score = ns.Score(have.piece, level) })
        end
    end
    table.sort(mine, function(a, b) return a.score > b.score end)
    bySlot[slot] = mine
    return mine
end

-- The slots to fill: { slot, place, mine }, where `mine` is what a new piece would replace. Rings
-- have two places, the worse one first.
local function Places(level)
    local places = {}
    for _, slot in ipairs(ns.SLOTS) do
        if ns.char.slots[slot] then
            local mine = Mine(slot, level)
            if slot == 11 then
                tinsert(places, { slot = slot, place = 11, mine = mine[2] })
                tinsert(places, { slot = slot, place = 12, mine = mine[1] })
            else
                tinsert(places, { slot = slot, place = slot, mine = mine[1] })
            end
        end
    end
    return places
end

---------------------------------------------------------------- The lists

local function Row(piece, fields)
    fields.item, fields.piece, fields.short, fields.extra = piece.key, piece, 1, true
    return fields
end

local function AddAlternatives(row, upgrades, score, fits, nearly, taken, makeRow)
    row.alternatives = {}
    taken[row.item] = true
    for i = 1, ALTERNATIVES do
        local pick = Choose(upgrades, score, fits, nearly, taken)
        if not pick then break end
        taken[pick.piece.key] = true
        row.alternatives[i] = makeRow(pick, false)
    end
end

-- What to buy now. Also returns the score each place then has.
local function Now(level, taken)
    local rows, reached, ranked = {}, {}, {}
    local limit = Limit(level)
    local function Fits(upgrade) return upgrade.price <= limit end
    for _, place in ipairs(Places(level)) do
        local score = place.mine and place.mine.score or 0
        reached[place.place] = score
        local upgrades = Upgrades(place.slot, level, score)
        local chosen
        for _, upgrade in ipairs(upgrades) do
            if upgrade.piece.key == ns.char.picks[place.place] and not taken[upgrade.piece.key] then chosen = upgrade end
        end
        local nearly
        local pick = chosen or Choose(upgrades, score, Fits, nearly, taken)
        local lasts = pick and LastsTo(pick.piece, level)
        if pick and not chosen and lasts <= level + 1 and lasts < LAST then
            nearly = BRIEFLY
            pick = Choose(upgrades, score, Fits, nearly, taken)
        end
        if pick then
            taken[pick.piece.key] = true
            reached[place.place] = pick.score
            local function MakeRow(upgrade, picked)
                local piece = upgrade.piece
                return Row(piece, { place = place.place, mine = place.mine, picked = picked,
                    lasts = LastsTo(piece, level), free = FreeInstead(piece, level) })
            end
            local row = MakeRow(pick, chosen ~= nil)
            tinsert(rows, row)
            tinsert(ranked, { row = row, upgrades = upgrades, score = score, nearly = nearly, makeRow = MakeRow })
        end
    end
    -- Reserve both primary rings before handing out alternatives for either place.
    for _, rank in ipairs(ranked) do
        AddAlternatives(rank.row, rank.upgrades, rank.score, Fits, rank.nearly, taken, rank.makeRow)
    end
    return rows, reached
end

-- What becomes better than all that within the next levels.
local function Coming(level, reached, taken)
    local rows, ahead = {}, math.min(level + AHEAD, LAST)
    local limit = Limit(ahead)
    local function Fits(upgrade) return upgrade.price <= limit end
    for _, place in ipairs(Places(ahead)) do
        if place.place ~= 12 then
            -- weighed at the later level, which can be in another bracket
            local score = math.max(place.mine and place.mine.score or 0, reached[place.place] or 0)
            local upgrades = Upgrades(place.slot, ahead, score, level + 1)
            local pick = Choose(upgrades, score, Fits, nil, taken)
            if pick then
                local function MakeRow(upgrade)
                    local piece = upgrade.piece
                    return Row(piece, { level = piece.from, mine = place.mine, lasts = LastsTo(piece, ahead) })
                end
                local row = MakeRow(pick)
                AddAlternatives(row, upgrades, score, Fits, nil, taken, MakeRow)
                tinsert(rows, row)
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.item < b.item
    end)
    return rows
end

-- What is better still, but above the price limit.
local function Expensive(level, reached, taken)
    local rows, limit = {}, Limit(level)
    local function Fits(upgrade) return upgrade.price > limit end
    for _, place in ipairs(Places(level)) do
        if place.place ~= 12 then
            local score = reached[place.place]
            local upgrades = Upgrades(place.slot, level, score)
            local pick = Choose(upgrades, score, Fits, nil, taken)
            if pick then
                local function MakeRow(upgrade)
                    local piece = upgrade.piece
                    return Row(piece, { mine = place.mine, lasts = LastsTo(piece, level) })
                end
                local row = MakeRow(pick)
                AddAlternatives(row, upgrades, score, Fits, nil, taken, MakeRow)
                tinsert(rows, row)
            end
        end
    end
    return rows
end

-- Rewards and drops that beat what you have, in two groups: at your level and soon.
local function Free(level)
    local now, soon = {}, {}
    for _, slot in ipairs(ns.SLOTS) do
        local found = {}
        for _, piece in ipairs(ns.char.slots[slot] and free[slot] or {}) do
            local at = math.max(piece.ready, level)
            if at <= math.min(level + AHEAD, LAST) then
                local mine = Mine(slot, at)
                local worst = slot == 11 and mine[2] or slot ~= 11 and mine[1] or nil
                if Beats(ns.Score(piece, at), worst and worst.score or 0) then
                    tinsert(found, { piece = piece, item = piece.key, mine = worst, level = at > level and at or nil,
                        source = piece.source, score = ns.Score(piece, at) })
                end
            end
        end
        table.sort(found, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.item < b.item
        end)
        for i = 1, math.min(#found, FREE_ROWS) do tinsert(found[i].level and soon or now, found[i]) end
    end
    local order = {}
    for i, slot in ipairs(ns.SLOTS) do order[slot] = i end
    local function Sort(a, b)
        if a.level ~= b.level then return a.level < b.level end
        if a.piece.slot ~= b.piece.slot then return order[a.piece.slot] < order[b.piece.slot] end
        if a.score ~= b.score then return a.score > b.score end
        return a.item < b.item
    end
    table.sort(now, Sort)
    table.sort(soon, Sort)
    return { { title = "At your level", items = now }, { title = "Soon", items = soon } }
end

-- What the page shows: the list for now, the groups on the right, and the primary buyable rows.
function ns.Lists(view)
    if not offers then FindOffers() end
    owned = ns.Collect()
    wipe(mineByLevel)
    local level = UnitLevel("player")
    local now, reached, taken = {}, {}, {}
    if level >= FIRST and level <= LAST then
        local span = D.Begin("Gear", "Now")
        now, reached = Now(level, taken)
        D.Finish(span, "Done")
    end
    local groups = {}
    if level <= LAST and level + AHEAD >= FIRST then
        if view == "kits" then
            groups = {} -- Kits.lua fills that column
        elseif view == "free" then
            local span = D.Begin("Gear", "Free")
            groups = Free(level)
            D.Finish(span, "Done")
        elseif view == "coming" then
            local span = D.Begin("Gear", "Coming")
            groups = { { items = Coming(level, reached, taken) } }
            D.Finish(span, "Done")
        else
            local items = {}
            if level >= FIRST then
                local span = D.Begin("Gear", "Expensive")
                items = Expensive(level, reached, taken)
                D.Finish(span, "Done")
            end
            groups = { { items = items } }
        end
    end
    local all, filled = {}, {}
    for _, row in ipairs(now) do tinsert(all, row) end
    for _, group in ipairs(groups) do
        if #group.items > 0 then tinsert(filled, group) end
        for _, row in ipairs(view ~= "free" and group.items or {}) do tinsert(all, row) end
    end
    local function Register(row)
        local piece = row.piece
        Auction.AddGear(piece.key, piece.item, piece.base, piece.name, scanned[piece])
    end
    for _, row in ipairs(all) do
        Register(row)
        for _, alternative in ipairs(row.alternatives or {}) do Register(alternative) end
    end
    if bestBuilds > 0 then
        D.Count("Gear", "BestAtBuilds", bestBuilds)
        bestBuilds = 0
    end
    return now, filled, all
end

function ns.LastLevel()
    return LAST
end

function ns.Covers(level)
    return level >= FIRST and level <= LAST
end

-- The upgrades to choose from for a row, the best one first. Leaves out what costs more than one
-- that is at least as good.
function ns.Options(row)
    local span = D.Begin("Gear", "Options")
    local level = UnitLevel("player")
    local upgrades, options = Upgrades(row.piece.slot, level, row.mine and row.mine.score or 0), {}
    table.sort(upgrades, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.price < b.price
    end)
    local cheapest
    for _, upgrade in ipairs(upgrades) do
        if not cheapest or upgrade.price < cheapest then
            cheapest = upgrade.price
            tinsert(options, upgrade)
        end
    end
    while #options > OPTIONS do tremove(options, 1) end -- the dearest ones
    D.Finish(span, "Done")
    return options
end

-- Buys `key` in this place from now on, or what is suggested without a key.
function ns.Pick(place, key)
    ns.char.picks[place] = key
end
