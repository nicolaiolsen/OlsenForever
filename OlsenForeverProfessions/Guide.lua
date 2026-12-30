-- The leveling path and the sums behind it. Follows Wowhead's "Easiest" guides for WoW
-- Forever, 1 to 225. Skill levels, reagents, prices and trainers were checked there too.
-- Tailoring and Enchanting leave its path where that costs far more.
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local _, ns = ...
local D = OlsenForever.Diagnostics

ns.ITEMS = {
    [2319] = "Medium Leather", [2592] = "Wool Cloth", [2605] = "Green Dye", [2835] = "Rough Stone",
    [2836] = "Coarse Stone", [2838] = "Heavy Stone", [2840] = "Copper Bar", [2841] = "Bronze Bar",
    [2842] = "Silver Bar", [2880] = "Weak Flux", [2996] = "Bolt of Linen Cloth", [3466] = "Strong Flux",
    [3478] = "Coarse Grinding Stone", [3575] = "Iron Bar", [5956] = "Blacksmith Hammer",
    [6219] = "Arclight Spanner", [249425] = "Bauxite",
    -- from 150 on
    [2321] = "Fine Thread", [2604] = "Red Dye", [3577] = "Gold Bar", [3860] = "Mithril Bar",
    [4291] = "Silken Thread", [4305] = "Bolt of Silk Cloth", [4306] = "Silk Cloth",
    [4338] = "Mageweave Cloth", [4339] = "Bolt of Mageweave", [6261] = "Orange Dye",
    [7067] = "Elemental Earth", [7912] = "Solid Stone", [7994] = "Plans: Orcish War Leggings",
    [8343] = "Heavy Silken Thread", [10558] = "Gold Power Core", [14047] = "Runecloth",
    [14048] = "Bolt of Runecloth", [14341] = "Rune Thread",
    [1210] = "Shadowgem", [2367] = "Woven Boots", [2369] = "Woven Gloves", [3607] = "Woven Bracers",
    [5500] = "Iridescent Pearl", [6338] = "Silver Rod", [6339] = "Runed Silver Rod",
    [7971] = "Black Pearl", [10938] = "Lesser Magic Essence", [10940] = "Strange Dust",
    [11082] = "Greater Astral Essence", [11083] = "Soul Dust", [11128] = "Golden Rod",
    [11130] = "Runed Golden Rod", [11135] = "Greater Mystic Essence", [11137] = "Vision Dust",
    [11144] = "Truesilver Rod", [11145] = "Runed Truesilver Rod",
}

-- Sold by ordinary vendors: item = who sells it, from ns.PLACES. Bauxite is left out on
-- purpose: its vendor asks 19 gold each.
ns.VENDOR = {
    [2605] = "vendor", [2880] = "vendor", [3466] = "vendor", [5956] = "vendor",
    [7994] = "plans",
    [2321] = "tailoring", [2604] = "tailoring", [4291] = "tailoring", [6261] = "tailoring",
    [8343] = "tailoring", [14341] = "tailoring",
    [2367] = "clothes", [2369] = "clothes", [3607] = "clothes",
}

local HAMMER, SPANNER = 5956, 6219
local SILVER, GOLDEN, TRUESILVER = 6339, 11130, 11145
local BRACERS, BOOTS, GLOVES = 3607, 2367, 2369

-- skill: where a trainer teaches it. A craft always gives a point below `yellow`, and never
-- from `grey` on. makes: the item. auto: known from the start. tier: the lowest trainer who
-- teaches it, 2 if not given. yields: how many one craft makes, if that matters. plans: the
-- item that teaches it, instead of a trainer. gear: the item it enchants, instead of `makes`.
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
    [9918] = { name = "Solid Sharpening Stone", makes = 7964, tier = 3, skill = 175, yellow = 175, grey = 185, cost = 2500, reagents = { { 7912, 1 } } },
    [9928] = { name = "Heavy Mithril Gauntlet", makes = 7919, tier = 3, skill = 180, yellow = 200, grey = 220, cost = 5000, reagents = { { 3860, 6 }, { 4338, 4 } }, tools = { HAMMER } },
    [9931] = { name = "Mithril Plate Pants", makes = 7920, tier = 3, skill = 185, yellow = 205, grey = 225, cost = 5000, reagents = { { 3860, 12 } }, tools = { HAMMER } },
    [9957] = { name = "Orcish War Leggings", makes = 7929, plans = 7994, skill = 205, yellow = 225, grey = 245, cost = 450, reagents = { { 3860, 12 }, { 7067, 1 } }, tools = { HAMMER } },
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
    [12584] = { name = "Gold Power Core", makes = 10558, yields = 3, skill = 150, yellow = 150, grey = 190, cost = 1000, reagents = { { 3577, 1 } }, tools = { HAMMER, SPANNER } },
    [3961] = { name = "Gyrochronatom", makes = 4389, tier = 3, skill = 170, yellow = 170, grey = 210, cost = 900, reagents = { { 3575, 1 }, { 10558, 1 } }, tools = { HAMMER, SPANNER } },
    [12585] = { name = "Solid Blasting Powder", makes = 10505, tier = 3, skill = 175, yellow = 175, grey = 195, cost = 1000, reagents = { { 7912, 2 } } },
    [12589] = { name = "Mithril Tube", makes = 10559, tier = 3, skill = 195, yellow = 195, grey = 235, cost = 1300, reagents = { { 3860, 3 } }, tools = { HAMMER } },
    [12599] = { name = "Mithril Casing", makes = 10561, tier = 3, skill = 215, yellow = 215, grey = 255, cost = 1800, reagents = { { 3860, 3 } }, tools = { HAMMER, SPANNER } },
    -- Tailoring
    [3839] = { name = "Bolt of Silk Cloth", makes = 4305, tier = 3, skill = 100, yellow = 100, grey = 100, cost = 500, reagents = { { 4306, 4 } } },
    [3865] = { name = "Bolt of Mageweave", makes = 4339, tier = 3, skill = 140, yellow = 140, grey = 140, cost = 1000, reagents = { { 4338, 5 } } },
    [8791] = { name = "Crimson Silk Vest", makes = 7058, tier = 3, skill = 150, yellow = 170, grey = 190, cost = 2500, reagents = { { 4305, 4 }, { 2604, 2 }, { 2321, 2 } } },
    [12048] = { name = "Black Mageweave Vest", makes = 9998, tier = 3, skill = 170, yellow = 185, grey = 215, cost = 4000, reagents = { { 4339, 2 }, { 4291, 3 } } },
    [12061] = { name = "Orange Mageweave Shirt", makes = 10056, tier = 3, skill = 180, yellow = 185, grey = 195, cost = 2500, reagents = { { 4339, 1 }, { 6261, 1 }, { 8343, 1 } } },
    [12053] = { name = "Black Mageweave Gloves", makes = 10003, tier = 3, skill = 180, yellow = 195, grey = 225, cost = 5000, reagents = { { 4339, 2 }, { 8343, 2 } } },
    [18401] = { name = "Bolt of Runecloth", makes = 14048, tier = 4, skill = 205, yellow = 210, grey = 215, cost = 10000, reagents = { { 14047, 5 } } },
    [18402] = { name = "Runecloth Belt", makes = 13856, tier = 4, skill = 210, yellow = 225, grey = 255, cost = 10000, reagents = { { 14048, 3 }, { 14341, 1 } } },
    -- Enchanting
    [7795] = { name = "Runed Silver Rod", makes = SILVER, tier = 3, skill = 100, yellow = 130, grey = 170, cost = 1000, reagents = { { 6338, 1 }, { 10940, 3 }, { 10938, 4 }, { 1210, 1 } } },
    [13628] = { name = "Runed Golden Rod", makes = GOLDEN, tier = 3, skill = 150, yellow = 175, grey = 215, cost = 2500, reagents = { { 11128, 1 }, { 5500, 1 }, { 11082, 1 }, { 11083, 1 } } },
    [13702] = { name = "Runed Truesilver Rod", makes = TRUESILVER, tier = 3, skill = 200, yellow = 220, grey = 260, cost = 4000, reagents = { { 11144, 1 }, { 7971, 1 }, { 11135, 1 }, { 11137, 1 } } },
    [13501] = { name = "Bracer - Lesser Stamina", gear = BRACERS, tier = 3, skill = 130, yellow = 155, grey = 195, cost = 1500, reagents = { { 11083, 1 } }, tools = { SILVER, BRACERS } },
    [13637] = { name = "Boots - Lesser Agility", gear = BOOTS, tier = 3, skill = 160, yellow = 180, grey = 220, cost = 2800, reagents = { { 11083, 1 } }, tools = { GOLDEN, BOOTS } },
    [13661] = { name = "Bracer - Strength", gear = BRACERS, tier = 3, skill = 180, yellow = 200, grey = 240, cost = 3600, reagents = { { 11137, 1 } }, tools = { GOLDEN, BRACERS } },
    [13815] = { name = "Gloves - Agility", gear = GLOVES, tier = 3, skill = 210, yellow = 230, grey = 270, cost = 4400, reagents = { { 11137, 1 } }, tools = { TRUESILVER, GLOVES } },
}

-- Things the guide makes for its own use: item = the recipe for it.
ns.MADE = {
    [3478] = 3326, [SPANNER] = 7430, [10558] = 12584,
    [4305] = 3839, [4339] = 3865, [14048] = 18401,
    [SILVER] = 7795, [GOLDEN] = 13628, [TRUESILVER] = 13702,
}

local function Bracers()
    return ns.db.bracers and 2672 or 9985
end

-- Where the arrow leads besides the trainers. The smithy has the anvils. With several spots, the nearest counts.
ns.PLACES = {
    Horde = {
        auction = { name = "Auction house", city = "Orgrimmar", map = 1454, spots = { { 55.6, 62.8 } } },
        mailbox = { name = "Mailbox", city = "Orgrimmar", map = 1454, spots = { { 50.6, 70.5 }, { 62.2, 40.4 } } },
        vendor = { name = "Shimra", city = "Orgrimmar", map = 1454, spots = { { 48.0, 80.2 } } },
        plans = { name = "Sumi", city = "Orgrimmar", map = 1454, spots = { { 82.4, 23.4 } } },
        tailoring = { name = "Borya", city = "Orgrimmar", map = 1454, spots = { { 63.0, 51.1 } } },
        clothes = { name = "Ollanus", city = "Orgrimmar", map = 1454, spots = { { 56.3, 73.6 } } },
        smithy = { name = "Smithy", city = "Orgrimmar", map = 1454, spots = { { 82.4, 23.6 } } },
    },
}

-- Trainers go from low to high. The higher ones turn you away while your skill is low, so the
-- guide sends you to the lowest who teaches what you need. Alliance has only its top trainer
-- here; the others were not looked up.
local BLACKSMITHS = {
    Horde = {
        { name = "Ug'thok", city = "Orgrimmar", map = 1454, spots = { { 80.6, 23.4 } } },
        { name = "Snarl", city = "Orgrimmar", map = 1454, spots = { { 79.8, 23.4 } } },
        { name = "Saru Steelfury", city = "Orgrimmar", map = 1454, spots = { { 82.2, 23.0 } } },
    },
    Alliance = { { name = "Bengus Deepforge", city = "Ironforge", map = 1455, spots = { { 51.4, 42.2 } } } },
}
local ENGINEERS = {
    Horde = {
        { name = "Thund", city = "Orgrimmar", map = 1454, spots = { { 75.8, 24.4 } } },
        { name = "Nogg", city = "Orgrimmar", map = 1454, spots = { { 75.8, 25.2 } } },
        { name = "Roxxik", city = "Orgrimmar", map = 1454, spots = { { 76.0, 25.0 } } },
    },
    Alliance = { { name = "Springspindle Fizzlegear", city = "Ironforge", map = 1455, spots = { { 68.2, 43.4 } } } },
}
local TAILORS = {
    Horde = {
        { name = "Snang", city = "Orgrimmar", map = 1454, spots = { { 62.9, 49.5 } } },
        { name = "Magar", city = "Orgrimmar", map = 1454, spots = { { 63.5, 50.0 } } },
        { name = "Josef Gregorian", city = "Undercity", map = 1458, spots = { { 70.7, 30.3 } } },
        { name = "Daryl Stack", city = "Tarren Mill", map = 1424, spots = { { 63.7, 20.8 } } },
    },
}
local ENCHANTERS = {
    Horde = {
        { name = "Jhag", city = "Orgrimmar", map = 1454, spots = { { 53.6, 38.3 } } },
        { name = "Godan", city = "Orgrimmar", map = 1454, spots = { { 53.8, 38.4 } } },
        { name = "Hgarth", city = "Sun Rock Retreat, Stonetalon", map = 1442, spots = { { 49.2, 57.2 } } },
    },
}

-- The ranks to train on the way: the cap each one lifts, its spell, the skill and character
-- level it needs, and the tier of the trainer. Without a spell it is found by its name.
local function Ranks(journeyman, expert)
    return {
        { cap = 75, name = "Journeyman", spell = journeyman, skill = 50, level = 1, tier = 2 },
        { cap = 150, name = "Expert", spell = expert, skill = 125, level = 20, tier = 3 },
    }
end
local SMITH_RANKS, ENGINEER_RANKS = Ranks(3100, 3538), Ranks(4037, 4038)

-- One guide per stretch of a profession, each with its own step 0. A character is on the
-- first one it has not finished. key: names the guide in the saved settings. `from` above 1:
-- it cannot help below that skill. A faction without trainers here does not see the guide.
ns.GUIDES = {
    {
        key = 164, skill = 164, name = "Blacksmithing", from = 1, to = 150,
        trainers = BLACKSMITHS, ranks = SMITH_RANKS,
        steps = {
            { to = 28, recipe = 2660 }, { to = 61, recipe = 3320 }, { to = 69, recipe = 3326 },
            { to = 80, recipe = 2661 }, { to = 100, recipe = 2668 }, { to = 109, recipe = 2674 },
            { to = 125, recipe = 2668 }, { to = 129, recipe = 8768 }, { to = 140, recipe = Bracers },
            { to = 150, recipe = 3501 },
        },
    },
    {
        key = "164-225", skill = 164, name = "Blacksmithing", from = 150, to = 225,
        trainers = BLACKSMITHS, ranks = SMITH_RANKS,
        -- Wowhead ends with recipes from Swamp of Sorrows and Booty Bay. The leggings do the
        -- same without leaving Orgrimmar.
        steps = {
            { to = 175, recipe = 3501 }, { to = 182, recipe = 9918 }, { to = 205, recipe = 9928 },
            { to = 210, recipe = 9931 }, { to = 225, recipe = 9957 },
        },
    },
    {
        key = 202, skill = 202, name = "Engineering", from = 1, to = 150,
        trainers = ENGINEERS, ranks = ENGINEER_RANKS,
        -- Wowhead starts Sandpaper at 123, but its trainer may not talk to you before 125.
        steps = {
            { to = 30, recipe = 3918 }, { to = 51, recipe = 3922 }, { to = 75, recipe = 3924 },
            { to = 90, recipe = 3929 }, { to = 125, recipe = 3973 },
            { to = 135, recipe = 3945 }, { to = 140, recipe = 1249634 }, { to = 145, recipe = 3942 },
            { to = 150, recipe = 3953 },
        },
    },
    {
        key = "202-225", skill = 202, name = "Engineering", from = 150, to = 225,
        trainers = ENGINEERS, ranks = ENGINEER_RANKS,
        steps = {
            { to = 170, recipe = 12584 }, { to = 175, recipe = 3961 }, { to = 185, recipe = 12585 },
            { to = 195, recipe = 3961 }, { to = 215, recipe = 12589 }, { to = 225, recipe = 12599 },
        },
    },
    {
        key = "197-225", skill = 197, name = "Tailoring", from = 150, to = 225,
        trainers = TAILORS, ranks = Ranks(nil, 3910),
        trip = "You craft beside Josef Gregorian in Undercity to 205, then beside Daryl Stack in Tarren Mill. Take everything with you.",
        -- Wowhead starts with Earthen Vests and Robes of Power, whose elementals double the cost.
        steps = {
            { to = 170, recipe = 8791 }, { to = 180, recipe = 12048 }, { to = 190, recipe = 12061 },
            { to = 205, recipe = 12053 }, { to = 214, recipe = 18401 }, { to = 225, recipe = 18402 },
        },
    },
    {
        key = "333-225", skill = 333, name = "Enchanting", from = 150, to = 225,
        trainers = ENCHANTERS, ranks = Ranks(nil, 7413),
        trip = "You enchant beside Hgarth in Sun Rock Retreat, Stonetalon. Take everything with you.",
        -- Wowhead uses Greater Astral Essence to 184. Soul Dust does it for less.
        steps = {
            { to = 160, recipe = 13501 }, { to = 180, recipe = 13637 }, { to = 210, recipe = 13661 },
            { to = 225, recipe = 13815 },
        },
    },
}

-- The skill each tier of trainer wants: a guess, from what they need to teach the next rank.
local OPENS_AT = { 1, 50, 125, 200 }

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
    D.Count("Professions", "MaterialPlans")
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
        if recipe.plans and not ns.IsKnown(id) then Need(recipe.plans, 1, true) end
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
                if amount > fromStock then
                    local part, yields = ns.MADE[item], ns.RECIPES[ns.MADE[item]].yields or 1
                    local runs = math.ceil((amount - fromStock) / yields)
                    Use(part, runs)
                    stock[item] = stock[item] + runs * yields - (amount - fromStock)
                end
            else
                Need(item, amount)
            end
        end
    end

    EachStep(guide, rank, function(id, crafts, step)
        if onlyCurrent and step ~= ns.CurrentStep(guide, rank) then return end
        Use(id, crafts)
        local recipe = ns.RECIPES[id]
        if recipe.makes then stock[recipe.makes] = Stock(recipe.makes) + crafts * (recipe.yields or 1) end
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
            local part = { recipe = make, crafts = math.ceil(short / (ns.RECIPES[make].yields or 1)), can = ns.CanMake(make, count) }
            if part.can > 0 or main.can == 0 then return part end
        end
    end
    return main
end

-- Trainer recipes the rest of the guide uses that are not known yet, in the order they are needed.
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
        if not (recipe.auto or recipe.plans) and not isKnown(id) then tinsert(list, id) end
    end
    EachStep(guide, rank, Add)
    return list
end
