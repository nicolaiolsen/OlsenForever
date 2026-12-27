-- Decides which gear to buy: what each stat is worth to your class, what is for sale and what is
-- better than what you have.
local _, ns = ...
local Auction = OlsenForever.Auction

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

-- The level from which your class can wear a piece, false for never.
local function WornFrom(piece)
    if piece.from == nil then
        local armor = piece.kind:sub(1, 1)
        if ns.ONLY[piece.item] and ns.ONLY[piece.item] ~= class then
            piece.from = false
        elseif armor == "K" or armor == "N" or armor == "R" or WEARS[class]:find(armor) then
            piece.from = piece.level
        else
            piece.from = armor == WEARS_AT_40[class] and math.max(piece.level, 40)
        end
    end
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

local offers -- [slot] = the pieces your class can wear that were for sale, nil until it is needed
local free -- the same for what is not sold
local scanned = {} -- [piece] = its price in your last scan
local live = {} -- [key] = its price now, false for none left; only for what was looked up this visit
local best = {} -- [slot][level] = the best score within the price limit

local function FindOffers()
    offers, free = {}, {}
    wipe(scanned)
    for _, slot in ipairs(ns.SLOTS) do offers[slot], free[slot] = {}, {} end
    local database, found, newest = Auctionator.Database, {}, nil
    local function Look(piece, key)
        local price = piece and WornFrom(piece) and database:GetPrice(key)
        if not price or price <= 0 then return end
        local age = database:GetPriceAge(key)
        if not age then return end
        tinsert(found, { piece = piece, age = age })
        scanned[piece] = price
        if not newest or age < newest then newest = age end
    end
    for item in pairs(ns.ITEMS) do Look(ns.Piece(item), tostring(item)) end
    for item in pairs(ns.GREENS) do
        for suffix in pairs(ns.SUFFIXES) do
            local key = "gr:" .. item .. ":" .. suffix
            if database:GetPrice(key) then Look(ns.Piece(item, suffix), key) end
        end
    end
    for _, offer in ipairs(found) do
        if offer.age <= newest + RECENT then tinsert(offers[offer.piece.slot], offer.piece) end
    end
    for item in pairs(ns.FREE) do
        local piece = ns.Piece(item)
        if WornFrom(piece) then
            local quest = tonumber(piece.source:match("quest level (%d+)"))
            piece.ready = math.max(piece.from, quest and quest - EARLY or 0) -- when you can have it
            tinsert(free[piece.slot], piece)
        end
    end
end

-- Looks at the last scan and the prices again.
function ns.Forget()
    offers = nil
    wipe(live)
    wipe(best)
end

-- Weighs everything again, after the settings changed.
function ns.Reweigh()
    wipe(scores)
    wipe(best)
end

function ns.Price(piece)
    if live[piece.key] ~= nil then return live[piece.key] end
    return scanned[piece] or false
end

-- Takes over the prices the auction house has answered with.
local function UpdateLive(rows)
    for _, row in ipairs(rows) do
        local price = Auction.Offer(row.item)
        if price ~= nil and live[row.item] ~= price then
            live[row.item] = price
            wipe(best)
        end
    end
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
local function Choose(upgrades, score, fits, nearly)
    local most = 0
    for _, upgrade in ipairs(upgrades) do
        if fits(upgrade) then most = math.max(most, upgrade.score - score) end
    end
    local pick
    for _, upgrade in ipairs(upgrades) do
        if fits(upgrade) and upgrade.score - score >= most * (nearly or NEARLY) and (not pick or upgrade.price < pick.price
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

-- Your best pieces for a slot at a level, the best one first.
local function Mine(slot, level)
    local mine = {}
    for _, have in ipairs(owned) do
        local from = have.piece.slot == slot and WornFrom(have.piece)
        if from and from <= level then
            tinsert(mine, { piece = have.piece, where = have.where, score = ns.Score(have.piece, level) })
        end
    end
    table.sort(mine, function(a, b) return a.score > b.score end)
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

-- What to buy now. Also returns the score each place then has.
local function Now(level)
    local rows, reached, taken = {}, {}, {}
    for _, place in ipairs(Places(level)) do
        local score = place.mine and place.mine.score or 0
        reached[place.place] = score
        local upgrades = Upgrades(place.slot, level, score)
        local limit, chosen = Limit(level), nil
        for _, upgrade in ipairs(upgrades) do
            if upgrade.piece.key == ns.char.picks[place.place] and not taken[upgrade.piece.key] then chosen = upgrade end
        end
        local function Fits(upgrade)
            return upgrade.price <= limit and not taken[upgrade.piece.key]
        end
        local pick = chosen or Choose(upgrades, score, Fits)
        local lasts = pick and LastsTo(pick.piece, level)
        if pick and not chosen and lasts <= level + 1 and lasts < LAST then
            pick = Choose(upgrades, score, Fits, BRIEFLY)
        end
        if pick then
            taken[pick.piece.key] = true
            reached[place.place] = pick.score
            tinsert(rows, Row(pick.piece, { place = place.place, mine = place.mine, picked = chosen ~= nil,
                lasts = LastsTo(pick.piece, level), free = FreeInstead(pick.piece, level) }))
        end
    end
    return rows, reached
end

-- What becomes better than all that within the next levels.
local function Coming(level, reached)
    local rows, ahead = {}, math.min(level + AHEAD, LAST)
    local limit = Limit(ahead)
    for _, place in ipairs(Places(ahead)) do
        if place.place ~= 12 then
            -- weighed at the later level, which can be in another bracket
            local score = math.max(place.mine and place.mine.score or 0, reached[place.place] or 0)
            local pick = Choose(Upgrades(place.slot, ahead, score, level + 1), score, function(upgrade)
                return upgrade.price <= limit
            end)
            if pick then tinsert(rows, Row(pick.piece, { level = pick.piece.from, mine = place.mine, lasts = LastsTo(pick.piece, ahead) })) end
        end
    end
    table.sort(rows, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.item < b.item
    end)
    return rows
end

-- What is better still, but above the price limit.
local function Expensive(level, reached)
    local rows, limit = {}, Limit(level)
    for _, place in ipairs(Places(level)) do
        if place.place ~= 12 then
            local score = reached[place.place]
            local pick = Choose(Upgrades(place.slot, level, score), score, function(upgrade) return upgrade.price > limit end)
            if pick then tinsert(rows, Row(pick.piece, { mine = place.mine, lasts = LastsTo(pick.piece, level) })) end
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

-- What the page shows: the list for now, the groups on the right, and all rows that can be bought.
-- `shown` are the rows it showed last, whose prices may have come in.
function ns.Lists(view, shown)
    if not offers then FindOffers() end
    UpdateLive(shown)
    owned = ns.Collect()
    local level = UnitLevel("player")
    local now, reached = {}, {}
    if level >= FIRST and level <= LAST then now, reached = Now(level) end
    local groups = {}
    if level <= LAST and level + AHEAD >= FIRST then
        if view == "free" then
            groups = Free(level)
        else
            groups = { { items = view == "coming" and Coming(level, reached) or level >= FIRST and Expensive(level, reached) or {} } }
        end
    end
    local all, filled = {}, {}
    for _, row in ipairs(now) do tinsert(all, row) end
    for _, group in ipairs(groups) do
        if #group.items > 0 then tinsert(filled, group) end
        for _, row in ipairs(view ~= "free" and group.items or {}) do tinsert(all, row) end
    end
    for _, row in ipairs(all) do
        local piece = row.piece
        Auction.AddGear(piece.key, piece.item, piece.base, piece.name, scanned[piece])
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
    return options
end

-- Buys `key` in this place from now on, or what is suggested without a key.
function ns.Pick(place, key)
    ns.char.picks[place] = key
end
