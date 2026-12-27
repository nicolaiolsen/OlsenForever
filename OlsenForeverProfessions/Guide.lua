-- The leveling path and the sums behind it. Follows Wowhead's "Easiest" guides for WoW
-- Forever, 1 to 150. Skill levels, reagents, prices and trainers were checked there too.
local _, ns = ...

ns.GOAL = 150

ns.ITEMS = {
    [2319] = "Medium Leather", [2592] = "Wool Cloth", [2605] = "Green Dye", [2835] = "Rough Stone",
    [2836] = "Coarse Stone", [2838] = "Heavy Stone", [2840] = "Copper Bar", [2841] = "Bronze Bar",
    [2842] = "Silver Bar", [2880] = "Weak Flux", [2996] = "Bolt of Linen Cloth", [3466] = "Strong Flux",
    [3478] = "Coarse Grinding Stone", [3575] = "Iron Bar", [5956] = "Blacksmith Hammer",
    [6219] = "Arclight Spanner", [249425] = "Bauxite",
}

-- Sold by ordinary vendors. Bauxite is left out on purpose: its vendor asks 19 gold each.
ns.VENDOR = { [2605] = true, [2880] = true, [3466] = true, [5956] = true }

local HAMMER, SPANNER = 5956, 6219

-- skill: where a trainer teaches it. A craft always gives a point below `yellow`, and never
-- from `grey` on. makes: the item. auto: known from the start. tier: the lowest trainer who
-- teaches it, 2 if not given.
ns.RECIPES = {
    -- Blacksmithing
    [2660] = { name = "Rough Sharpening Stone", makes = 2862, auto = true, skill = 1, yellow = 15, grey = 55, reagents = { { 2835, 1 } } },
    [3320] = { name = "Rough Grinding Stone", makes = 3470, tier = 1, skill = 25, yellow = 45, grey = 85, cost = 100, reagents = { { 2835, 2 } } },
    [3326] = { name = "Coarse Grinding Stone", makes = 3478, tier = 1, skill = 50, yellow = 50, grey = 90, cost = 250, reagents = { { 2836, 2 } } },
    [2661] = { name = "Copper Chain Belt", makes = 2851, tier = 1, skill = 30, yellow = 70, grey = 110, cost = 100, reagents = { { 2840, 6 } }, tools = { HAMMER } },
    [2668] = { name = "Rough Bronze Leggings", makes = 2865, skill = 80, yellow = 120, grey = 150, cost = 300, reagents = { { 2841, 6 } }, tools = { HAMMER } },
    [2674] = { name = "Heavy Sharpening Stone", makes = 2871, skill = 100, yellow = 100, grey = 115, cost = 1000, reagents = { { 2838, 1 } } },
    [8768] = { name = "Iron Buckle", makes = 7071, skill = 125, yellow = 125, grey = 130, cost = 250, reagents = { { 3575, 1 } }, tools = { HAMMER } },
    [2672] = { name = "Patterned Bronze Bracers", makes = 2868, skill = 95, yellow = 125, grey = 155, cost = 500, reagents = { { 2841, 5 }, { 3478, 2 } }, tools = { HAMMER } },
    [9985] = { name = "Bronze Warhammer", makes = 7956, skill = 100, yellow = 155, grey = 185, cost = 250, reagents = { { 2841, 8 }, { 3466, 1 }, { 2319, 1 } }, tools = { HAMMER } },
    [3501] = { name = "Green Iron Bracers", makes = 3835, tier = 3, skill = 140, yellow = 165, grey = 190, cost = 1000, reagents = { { 3575, 6 }, { 2605, 1 } }, tools = { HAMMER } },
    -- Engineering
    [3918] = { name = "Rough Blasting Powder", makes = 4357, auto = true, skill = 1, yellow = 20, grey = 40, reagents = { { 2835, 1 } } },
    [3922] = { name = "Handful of Copper Bolts", makes = 4359, tier = 1, skill = 30, yellow = 45, grey = 60, cost = 115, reagents = { { 2840, 1 } }, tools = { HAMMER } },
    [3924] = { name = "Copper Tube", makes = 4361, tier = 1, skill = 50, yellow = 80, grey = 110, cost = 150, reagents = { { 2840, 2 }, { 2880, 1 } }, tools = { HAMMER } },
    [3929] = { name = "Coarse Blasting Powder", makes = 4364, tier = 1, skill = 75, yellow = 85, grey = 95, cost = 250, reagents = { { 2836, 1 } } },
    [3973] = { name = "Silver Contact", makes = 4404, skill = 90, yellow = 110, grey = 140, cost = 300, reagents = { { 2842, 1 } } },
    [1249634] = { name = "Sandpaper", makes = 249432, tier = 3, skill = 120, yellow = 130, grey = 155, cost = 500, reagents = { { 249425, 2 }, { 2996, 1 } } },
    [3945] = { name = "Heavy Blasting Powder", makes = 4377, skill = 125, yellow = 125, grey = 145, cost = 500, reagents = { { 2838, 1 } } },
    [7430] = { name = "Arclight Spanner", makes = 6219, tier = 1, skill = 50, yellow = 70, grey = 90, cost = 150, reagents = { { 2840, 6 } }, tools = { HAMMER } },
    [3942] = { name = "Whirring Bronze Gizmo", makes = 4375, skill = 125, yellow = 125, grey = 175, cost = 500, reagents = { { 2841, 2 }, { 2592, 1 } }, tools = { HAMMER, SPANNER } },
    [3953] = { name = "Bronze Framework", makes = 4382, skill = 145, yellow = 145, grey = 195, cost = 600, reagents = { { 2841, 2 }, { 2319, 1 }, { 2592, 1 } } },
}

-- Things the guide makes for its own use: item = the recipe for it.
ns.MADE = { [3478] = 3326, [6219] = 7430 }

local function Bracers()
    return ns.db.bracers and 2672 or 9985
end

-- Where the arrow leads besides the trainers. The vendor sells everything in ns.VENDOR, and
-- the smithy has the anvils. With several spots, the nearest counts.
ns.PLACES = {
    Horde = {
        auction = { name = "Auction house", city = "Orgrimmar", map = 1454, spots = { { 55.6, 62.8 } } },
        mailbox = { name = "Mailbox", city = "Orgrimmar", map = 1454, spots = { { 50.6, 70.5 }, { 62.2, 40.4 } } },
        vendor = { name = "Shimra", city = "Orgrimmar", map = 1454, spots = { { 48.0, 80.2 } } },
        smithy = { name = "Smithy", city = "Orgrimmar", map = 1454, spots = { { 82.4, 23.6 } } },
    },
}

-- Trainers go from low to high. The higher ones turn you away while your skill is low, so the
-- guide sends you to the lowest who teaches what you need. Alliance has only its top trainer
-- here; the others were not looked up.
ns.GUIDES = {
    {
        skill = 164, name = "Blacksmithing", icon = "Interface\\Icons\\Trade_BlackSmithing",
        journeyman = 3100,
        trainers = {
            Horde = {
                { name = "Ug'thok", city = "Orgrimmar", map = 1454, spots = { { 80.6, 23.4 } } },
                { name = "Snarl", city = "Orgrimmar", map = 1454, spots = { { 79.8, 23.4 } } },
                { name = "Saru Steelfury", city = "Orgrimmar", map = 1454, spots = { { 82.2, 23.0 } } },
            },
            Alliance = { { name = "Bengus Deepforge", city = "Ironforge", map = 1455, spots = { { 51.4, 42.2 } } } },
        },
        steps = {
            { to = 28, recipe = 2660 }, { to = 61, recipe = 3320 }, { to = 69, recipe = 3326 },
            { to = 80, recipe = 2661 }, { to = 100, recipe = 2668 }, { to = 109, recipe = 2674 },
            { to = 125, recipe = 2668 }, { to = 129, recipe = 8768 }, { to = 140, recipe = Bracers },
            { to = 150, recipe = 3501 },
        },
    },
    {
        skill = 202, name = "Engineering", icon = "Interface\\Icons\\Trade_Engineering",
        journeyman = 4037,
        trainers = {
            Horde = {
                { name = "Thund", city = "Orgrimmar", map = 1454, spots = { { 75.8, 24.4 } } },
                { name = "Nogg", city = "Orgrimmar", map = 1454, spots = { { 75.8, 25.2 } } },
                { name = "Roxxik", city = "Orgrimmar", map = 1454, spots = { { 76.0, 25.0 } } },
            },
            Alliance = { { name = "Springspindle Fizzlegear", city = "Ironforge", map = 1455, spots = { { 68.2, 43.4 } } } },
        },
        -- Wowhead starts Sandpaper at 123, but its trainer may not talk to you before 125.
        steps = {
            { to = 30, recipe = 3918 }, { to = 51, recipe = 3922 }, { to = 75, recipe = 3924 },
            { to = 90, recipe = 3929 }, { to = 125, recipe = 3973 },
            { to = 135, recipe = 3945 }, { to = 140, recipe = 1249634 }, { to = 145, recipe = 3942 },
            { to = 150, recipe = 3953 },
        },
    },
}

-- The skill each tier of trainer wants: a guess, from what they need to teach the next rank.
local OPENS_AT = { 1, 50, 125 }

function ns.Tier(id)
    return ns.RECIPES[id].tier or 2
end

-- The skill at which you can learn a recipe.
function ns.LearnableAt(id)
    return math.max(ns.RECIPES[id].skill, OPENS_AT[ns.Tier(id)])
end

function ns.StepRecipe(step)
    if type(step.recipe) == "function" then return step.recipe() end
    return step.recipe
end

-- The step for this skill level and its number. nil once the guide is done.
function ns.CurrentStep(guide, rank)
    for i, step in ipairs(guide.steps) do
        if rank < step.to then return step, i end
    end
end

---------------------------------------------------------------- Sums

-- Community model, as Wowhead uses: the chance falls in a straight line from yellow to grey.
local function Chance(recipe, rank)
    if rank < recipe.yellow then return 1 end
    return math.max((recipe.grey - rank) / (recipe.grey - recipe.yellow), 0)
end

-- How many crafts it takes to get from one skill level to another: on average, or with
-- `safe` enough for 9 in 10 players.
function ns.CraftsNeeded(id, from, to, safe)
    local recipe, sum, variance = ns.RECIPES[id], 0, 0
    for rank = from, to - 1 do
        local chance = Chance(recipe, rank)
        if chance <= 0 then break end
        sum = sum + 1 / chance
        variance = variance + (1 - chance) / chance ^ 2
    end
    if safe then sum = sum + 1.28 * math.sqrt(variance) end
    return math.ceil(sum - 0.001)
end

-- Visits every step still to do: visit(recipe id, crafts, step).
local function EachStep(guide, rank, visit, safe)
    for _, step in ipairs(guide.steps) do
        if rank < step.to then
            local id = ns.StepRecipe(step)
            visit(id, ns.CraftsNeeded(id, rank, step.to, safe), step)
            rank = step.to
        end
    end
end

-- What to gather or buy, as a list of { item, need, tool }. Things the guide makes itself are
-- broken down into their materials. count(item) says how many are in the bags.
function ns.Materials(guide, rank, count, onlyCurrent, safe)
    local list, byItem, stock = {}, {}, {}

    local function Need(item, amount, tool)
        local entry = byItem[item]
        if not entry then
            entry = { item = item, need = 0, tool = tool }
            byItem[item] = entry
            tinsert(list, entry)
        end
        entry.need = tool and amount or entry.need + amount
    end
    local function Stock(item)
        stock[item] = stock[item] or count(item)
        return stock[item]
    end

    local function Use(id, crafts)
        local recipe = ns.RECIPES[id]
        for _, tool in ipairs(recipe.tools or {}) do
            if not ns.MADE[tool] then
                Need(tool, 1, true)
            elseif Stock(tool) < 1 then
                Use(ns.MADE[tool], 1)
                stock[tool] = 1
            end
        end
        for _, reagent in ipairs(recipe.reagents) do
            local item, amount = reagent[1], reagent[2] * crafts
            if ns.MADE[item] then
                local fromStock = math.min(Stock(item), amount)
                stock[item] = stock[item] - fromStock
                if amount > fromStock then Use(ns.MADE[item], amount - fromStock) end
            else
                Need(item, amount)
            end
        end
    end

    EachStep(guide, rank, function(id, crafts, step)
        if onlyCurrent and step ~= ns.CurrentStep(guide, rank) then return end
        Use(id, crafts)
        local makes = ns.RECIPES[id].makes
        if makes then stock[makes] = Stock(makes) + crafts end
    end, safe)
    return list
end

-- How many of a recipe the bags allow.
function ns.CanMake(id, count)
    local most = math.huge
    for _, reagent in ipairs(ns.RECIPES[id].reagents) do
        most = math.min(most, math.floor(count(reagent[1]) / reagent[2]))
    end
    return most
end

-- The next thing to craft: { recipe, crafts (wanted), can (the bags allow), target }. Without
-- a target it is a part or tool for the step, made first. Skill stops rising at `cap`, so no
-- craft is planned past it. nil once the guide is done.
function ns.NextCraft(guide, rank, count, cap)
    local step = ns.CurrentStep(guide, rank)
    if not step then return end
    local id = ns.StepRecipe(step)
    local target = math.min(step.to, cap or step.to)
    local recipe, crafts = ns.RECIPES[id], ns.CraftsNeeded(id, rank, target)
    local main = { recipe = id, crafts = crafts, can = ns.CanMake(id, count), target = target }

    for _, tool in ipairs(recipe.tools or {}) do
        local make = ns.MADE[tool]
        if make and count(tool) < 1 then
            return { recipe = make, crafts = 1, can = ns.CanMake(make, count) }
        end
    end
    for _, reagent in ipairs(recipe.reagents) do
        local make = ns.MADE[reagent[1]]
        local short = make and reagent[2] * crafts - count(reagent[1]) or 0
        if short > 0 then
            local part = { recipe = make, crafts = short, can = ns.CanMake(make, count) }
            if part.can > 0 or main.can == 0 then return part end
        end
    end
    return main
end

-- Recipes the rest of the guide uses that are not known yet, in the order they are needed.
function ns.Unlearned(guide, rank, isKnown)
    local list, seen = {}, {}
    local function Add(id)
        if seen[id] then return end
        seen[id] = true
        local recipe = ns.RECIPES[id]
        for _, tool in ipairs(recipe.tools or {}) do
            if ns.MADE[tool] then Add(ns.MADE[tool]) end
        end
        for _, reagent in ipairs(recipe.reagents) do
            if ns.MADE[reagent[1]] then Add(ns.MADE[reagent[1]]) end
        end
        if not recipe.auto and not isKnown(id) then tinsert(list, id) end
    end
    EachStep(guide, rank, Add)
    return list
end
