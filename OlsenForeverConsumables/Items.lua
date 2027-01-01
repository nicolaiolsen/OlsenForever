-- The items, which replaces which, and what is recommended for each class. From the twink
-- guides, their recipe and consumables-progression.md. IDs and levels were checked on Wowhead's
-- Forever pages.
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local _, ns = ...

-- How many of a kind you use up in an hour of play, and how many stack if the game doesn't say.
-- Buffs count for half of the time, as the rest goes to towns and travel: an elixir lasts an
-- hour, food and stones 30 minutes, an oil has five times 30 minutes.
ns.KINDS = {
    elixir = { perHour = 0.5, stack = 20 }, scroll = { perHour = 0.5, stack = 5 },
    food = { perHour = 1, stack = 20 }, stone = { perHour = 1, stack = 20 }, oil = { perHour = 0.2, stack = 1 },
    healing = { perHour = 2, stack = 5 }, mana = { perHour = 2, stack = 5 },
    utility = { perHour = 0, stack = 5 }, -- not used up by the hour, see keep
}

-- The Gourmand Legacy perk makes food buffs last 0, 33, 67 or 100% longer: 15, 20, 25 or 30
-- minutes, so this many food an hour by rank. The perk is one node in one of the three Legacy
-- trees. While its rank can't be read, food keeps the perHour above.
ns.GOURMAND = { node = 110313, trees = { 1187, 1188, 1189 }, perHour = { [0] = 2, 1.5, 1.2, 1 } }

-- Hours played per level at 1-9, 10-19, ... 50-59, from section 13 of consumables-progression.md.
ns.HOURS = { 0.3, 0.8, 1.5, 2.5, 3.5, 4.5 }
ns.MOST_HOURS = 3 -- Default hours of play to buy for on a new character.

-- Items that replace each other, the ranks of a type, weakest first: { item, level, name, endgame }.
-- Endgame ranks are the expensive ones from level 50 up. They are never recommended, so the rank
-- before stays in use unless you pick them.
--   label: its name on the settings page
--   side: the focus it suits, "attack" or "spell"; "school" suits only who has it below; none
--         suits everyone. This sorts the endgame items.
--   mana: only for classes with mana
--   only: only for this class
--   keep: always have this many, whatever the hours
ns.CHAINS = {
    -- Food
    meleeFood = { label = "Attack power food", kind = "food", side = "attack",
        { 787, 1, "Slitherskin Mackerel" }, { 4592, 5, "Longjaw Mud Snapper" },
        { 8364, 25, "Mithril Head Trout" }, { 13932, 35, "Poached Sunscale Salmon" } },
    casterFood = { label = "Spell damage food", kind = "food", side = "spell", mana = true,
        { 5525, 1, "Boiled Clams" }, { 5095, 5, "Rainbow Fin Albacore" }, { 21072, 10, "Smoked Sagefish" },
        { 274971, 25, "Briny Seafood Stew" }, { 21217, 30, "Sagefish Delight" },
        { 6887, 35, "Spotted Yellowtail" }, { 13933, 45, "Lobster Stew" } },
    strengthFood = { label = "Strength food", kind = "food", side = "attack",
        { 6890, 1, "Smoked Bear Meat" }, { 2687, 5, "Dry Pork Ribs" }, { 5480, 15, "Lean Venison" },
        { 274976, 25, "Plain Ol' Paletusk" }, { 250065, 35, "Savory Stag Sliders" }, { 250070, 45, "Bear Bruscitti" } },
    agilityFood = { label = "Agility food", kind = "food", side = "attack",
        { 2680, 1, "Spiced Wolf Meat" }, { 3662, 5, "Crocolisk Steak" }, { 3727, 15, "Hot Lion Chops" },
        { 13851, 25, "Hot Wolf Ribs" }, { 12212, 35, "Jungle Stew" }, { 250069, 45, "Flank au Poivre" } },
    critFood = { label = "Crit food", kind = "food", { 13928, 35, "Grilled Squid" } },
    intellectFood = { label = "Intellect food", kind = "food", side = "spell", mana = true,
        { 250079, 1, "Tasty Raptor Bites" }, { 250077, 5, "Twice-Spiced Raptor Slice" }, { 12210, 15, "Roast Raptor" },
        { 250073, 25, "Raging Raptor Ribs" }, { 18254, 35, "Runn Tum Tuber Surprise" }, { 250067, 45, "Bat Hachee" } },
    spiritFood = { label = "Spirit food", kind = "food", side = "spell", mana = true,
        { 11584, 1, "Cactus Apple Surprise" }, { 249872, 5, "Slimy Smoothie" }, { 249873, 15, "Mrrggl Smrrthle" },
        { 249874, 25, "Calcified Smoothie" }, { 249875, 35, "Spicy Smoothie" }, { 249876, 45, "Wicked Smoothie" } },
    staminaFood = { label = "Stamina food", kind = "food",
        { 5525, 1, "Boiled Clams" }, { 5479, 5, "Crispy Lizard Tail" }, { 5527, 15, "Goblin Deviled Clams" },
        { 6038, 25, "Giant Clam Scorcho" }, { 16766, 35, "Undermine Clam Chowder" }, { 250081, 45, "Clam Linguine" } },
    armorFood = { label = "Armor food", kind = "food", { 286152, 35, "Plated Armorfish" } },
    healingFood = { label = "Healing tea", kind = "food", side = "school", mana = true,
        { 249865, 1, "Peace Tea" }, { 249866, 5, "Royal Tea" }, { 249867, 15, "Root Tea" },
        { 249868, 25, "Triage Tea" }, { 249869, 35, "Sunny Tea" }, { 249870, 45, "Sage's Tea" } },

    -- Attack
    force = { label = "Minor Force elixir", kind = "elixir", side = "attack", { 247755, 1, "Elixir of Minor Force" } },
    strength = { label = "Strength elixirs", kind = "elixir", side = "attack",
        { 2454, 1, "Elixir of Minor Strength" }, { 3391, 20, "Elixir of Ogre Strength" },
        { 250349, 45, "Elixir of Strength" }, { 13453, 45, "Elixir of Brute Force" },
        { 9206, 48, "Elixir of Greater Strength" }, { 250351, 55, "Elixir of the Grizzly", true } },
    agility = { label = "Agility elixirs", kind = "elixir", side = "attack",
        { 2457, 2, "Elixir of Minor Agility" }, { 3390, 18, "Elixir of Lesser Agility" },
        { 8949, 27, "Elixir of Agility" }, { 9187, 38, "Elixir of Greater Agility" },
        { 13452, 46, "Elixir of the Mongoose" } },
    firewater = { label = "Distilled Firewater", kind = "elixir", side = "attack", { 246948, 45, "Distilled Firewater" } },
    ferocity = { kind = "elixir", side = "attack", { 250350, 55, "Elixir of Ferocity", true } },
    cunning = { kind = "elixir", side = "attack", { 250328, 55, "Elixir of Cunning", true } },
    chili = { label = "Dragonbreath Chili", kind = "elixir", side = "attack",
        { 12217, 25, "Dragonbreath Chili" } }, -- next to other food

    -- Spells
    spellPower = { label = "Arcane elixirs", kind = "elixir", side = "spell", mana = true,
        { 247754, 1, "Minor Arcane Elixir" }, { 250342, 25, "Lesser Arcane Elixir" },
        { 9155, 37, "Arcane Elixir" }, { 13454, 47, "Greater Arcane Elixir" } },
    firePower = { label = "Fire Power elixir", kind = "elixir", side = "school", mana = true,
        { 6373, 18, "Elixir of Fire Power" } },
    frostPower = { label = "Frost Power elixir", kind = "elixir", side = "school", mana = true,
        { 17708, 28, "Elixir of Frost Power" } },
    shadowPower = { label = "Shadow Power elixir", kind = "elixir", side = "school", mana = true,
        { 9264, 40, "Elixir of Shadow Power" } },
    holyPower = { label = "Holy Power elixir", kind = "elixir", side = "school", mana = true,
        { 21546, 40, "Elixir of Holy Power" } },
    naturePower = { kind = "elixir", side = "school", mana = true, { 250343, 55, "Elixir of Nature Power", true } },
    healingPower = { label = "Cleric's elixirs", kind = "elixir", side = "school", mana = true,
        { 250330, 5, "Minor Cleric's Elixir" }, { 250331, 25, "Lesser Cleric's Elixir" },
        { 250332, 45, "Cleric's Elixir" }, { 250333, 55, "Greater Cleric's Elixir", true } },
    intellect = { label = "Intellect elixirs", kind = "elixir", side = "spell", mana = true,
        { 3383, 10, "Elixir of Wisdom" }, { 250353, 25, "Elixir of Lesser Intellect" },
        { 250354, 45, "Elixir of Intellect" }, -- the cheap one, weaker than the next
        { 9179, 37, "Elixir of Greater Intellect" }, { 250337, 55, "Elixir of the Owl", true } },
    spirit = { label = "Spirit elixirs", kind = "elixir", side = "spell", mana = true,
        { 250344, 5, "Elixir of Minor Spirit" }, { 250345, 25, "Elixir of Lesser Spirit" },
        { 250346, 45, "Elixir of Spirit" }, { 250347, 55, "Elixir of Greater Spirit" },
        { 250348, 55, "Elixir of the Whale", true } },
    sages = { label = "Elixir of the Sages", kind = "elixir", side = "spell", mana = true,
        { 13447, 38, "Elixir of the Sages" } },

    -- Survival and regeneration
    fortitude = { label = "Health elixirs", kind = "elixir",
        { 2458, 2, "Elixir of Minor Fortitude" }, { 3825, 25, "Elixir of Lesser Fortitude" },
        { 250334, 45, "Elixir of Fortitude" }, { 250335, 55, "Elixir of Greater Fortitude" } },
    defense = { label = "Armor elixirs", kind = "elixir",
        { 5997, 1, "Elixir of Minor Defense" }, { 3389, 16, "Elixir of Lesser Defense" },
        { 8951, 29, "Elixir of Defense" }, { 13445, 43, "Elixir of Greater Defense" } },
    phalanx = { kind = "elixir", { 250329, 55, "Elixir of the Phalanx", true } },
    trollsBlood = { label = "Troll's Blood elixirs", kind = "elixir",
        { 3382, 1, "Minor Troll's Blood Elixir" }, { 3388, 15, "Lesser Troll's Blood Elixir" },
        { 3826, 26, "Troll's Blood Elixir" }, { 20004, 53, "Major Troll's Blood Elixir" } },
    mageblood = { label = "Mageblood elixirs", kind = "elixir", mana = true,
        { 250339, 5, "Minor Mageblood Elixir" }, { 250340, 25, "Lesser Mageblood Elixir" },
        { 20007, 40, "Mageblood Elixir" }, { 250341, 55, "Greater Mageblood Elixir", true } },
    wicked = { kind = "elixir", mana = true, { 250336, 55, "Elixir of Wicked Regeneration", true } },

    -- On the weapon
    sharpStone = { label = "Weapon stones", kind = "stone", side = "attack",
        { 2862, 1, "Rough Sharpening Stone" }, { 2863, 5, "Coarse Sharpening Stone" },
        { 2871, 15, "Heavy Sharpening Stone" }, { 7964, 25, "Solid Sharpening Stone" },
        { 12404, 35, "Dense Sharpening Stone" }, { 18262, 50, "Elemental Sharpening Stone", true } },
    bluntStone = { label = "Weapon stones", kind = "stone", side = "attack",
        { 3239, 1, "Rough Weightstone" }, { 3240, 5, "Coarse Weightstone" },
        { 3241, 15, "Heavy Weightstone" }, { 7965, 25, "Solid Weightstone" },
        { 12643, 35, "Dense Weightstone" }, { 18262, 50, "Elemental Sharpening Stone", true } },
    shadowOil = { label = "Shadow Oil", kind = "oil", side = "attack", { 3824, 24, "Shadow Oil" } },
    frostOil = { label = "Frost Oil", kind = "oil", side = "attack", { 3829, 30, "Frost Oil" } },
    wizardOil = { label = "Wizard oil", kind = "oil", side = "spell", mana = true,
        { 20744, 5, "Minor Wizard Oil" }, { 20746, 30, "Lesser Wizard Oil" }, { 20750, 40, "Wizard Oil" },
        { 20749, 45, "Brilliant Wizard Oil" } },
    manaOil = { label = "Mana oil", kind = "oil", side = "spell", mana = true,
        { 20745, 20, "Minor Mana Oil" }, { 20747, 40, "Lesser Mana Oil" },
        { 20748, 45, "Brilliant Mana Oil" } },
    frostScroll = { label = "Frost staff scrolls", kind = "scroll", only = "MAGE",
        { 274947, 5, "Scroll of Imbue Lesser Flame" }, { 277485, 16, "Scroll of Imbue Frost" },
        { 277501, 46, "Scroll of Imbue Greater Frost" } },
    flameScroll = { label = "Fire staff scrolls", kind = "scroll", only = "MAGE",
        { 274947, 5, "Scroll of Imbue Lesser Flame" }, { 277497, 25, "Scroll of Imbue Flame" },
        { 277500, 46, "Scroll of Imbue Greater Flame" } },
    strikingScroll = { label = "Striking staff scroll", kind = "scroll", only = "MAGE",
        { 277486, 16, "Scroll of Imbue Striking" } },
    precisionScroll = { label = "Hit staff scroll", kind = "scroll", only = "MAGE",
        { 277494, 25, "Scroll of Imbue Accuracy" } },
    critScroll = { label = "Crit staff scroll", kind = "scroll", only = "MAGE",
        { 277502, 46, "Scroll of Imbue Precision" } },
    wandScroll = { label = "Quickening staff scroll", kind = "scroll", only = "MAGE",
        { 277495, 25, "Scroll of Imbue Quickening" } },
    baleflameScroll = { label = "Baleflame staff scroll", kind = "scroll", only = "MAGE",
        { 277487, 16, "Scroll of Imbue Baleflame" } },
    balefrostScroll = { label = "Balefrost staff scroll", kind = "scroll", only = "MAGE",
        { 277496, 25, "Scroll of Imbue Balefrost" } },

    -- Utility
    liminalPassage = { label = "Liminal Passage scroll", kind = "utility", only = "MAGE", keep = 5,
        { 213548, 1, "Scroll of Liminal Passage" } },

    -- Potions and flasks
    healing = { label = "Healing potions", kind = "healing",
        { 118, 1, "Minor Healing Potion" }, { 858, 3, "Lesser Healing Potion" }, { 929, 12, "Healing Potion" },
        { 1710, 21, "Greater Healing Potion" },
        { 3928, 35, "Superior Healing Potion" }, { 13446, 45, "Major Healing Potion" } },
    mana = { label = "Mana potions", kind = "mana", mana = true,
        { 2455, 5, "Minor Mana Potion" }, { 3385, 14, "Lesser Mana Potion" }, { 3827, 22, "Mana Potion" },
        { 6149, 31, "Greater Mana Potion" }, { 13443, 41, "Superior Mana Potion" },
        { 13444, 49, "Major Mana Potion" } },
    rejuvenation = { label = "Rejuvenation potions", kind = "mana", mana = true,
        { 2456, 5, "Minor Rejuvenation Potion" }, { 9144, 35, "Wildvine Potion" },
        { 18253, 50, "Major Rejuvenation Potion", true } },
    discolored = { label = "Discolored potions", kind = "healing", -- most of the healing comes back as damage
        { 247239, 3, "Lesser Discolored Healing Potion" }, { 247240, 12, "Discolored Healing Potion" },
        { 247241, 21, "Greater Discolored Healing Potion" }, { 247242, 35, "Superior Discolored Healing Potion" },
        { 241650, 60, "Major Discolored Healing Potion" } },
    flaskTitans = { kind = "elixir", { 13510, 50, "Flask of the Titans", true } },
    flaskPower = { kind = "elixir", side = "spell", mana = true, { 13512, 50, "Flask of Supreme Power", true } },
    flaskWisdom = { kind = "elixir", side = "spell", mana = true, { 13511, 50, "Flask of Distilled Wisdom", true } },
    flaskResistance = { kind = "elixir", { 13513, 50, "Flask of Chromatic Resistance", true } },
}

-- All chains, in the order Endgame and Other show them. "stone" becomes the sharpening stone
-- or weightstone chain, after the weapon you hold.
ns.ORDER = {
    "meleeFood", "casterFood", "strengthFood", "agilityFood", "critFood", "intellectFood", "spiritFood",
    "staminaFood", "armorFood", "healingFood",
    "force", "strength", "agility", "firewater", "ferocity", "cunning", "chili",
    "spellPower", "firePower", "frostPower", "shadowPower", "holyPower", "naturePower", "healingPower",
    "intellect", "spirit", "sages",
    "fortitude", "defense", "phalanx", "trollsBlood", "mageblood", "wicked",
    "stone", "shadowOil", "frostOil", "wizardOil", "manaOil",
    "frostScroll", "flameScroll", "strikingScroll", "precisionScroll", "critScroll", "wandScroll",
    "baleflameScroll", "balefrostScroll",
    "liminalPassage",
    "healing", "mana", "rejuvenation", "discolored",
    "flaskTitans", "flaskPower", "flaskWisdom", "flaskResistance",
}

local CASTER_BASE = { "fortitude", "mageblood", "trollsBlood", "wizardOil", "healing", "mana" }

local function Caster(...)
    local list = { "casterFood", "spellPower", ... }
    for _, name in ipairs(CASTER_BASE) do list[#list + 1] = name end
    return list
end

-- What is recommended, in the order it is shown and bought: one list per focus, the first one
-- being the default. `side` is the kind of endgame items it wants. An entry can be for some levels
-- only: from (which leaves out the items below it) and to.
ns.CLASSES = {
    WARRIOR = { { side = "attack", list = { "meleeFood", "force", "strength", "fortitude", "defense", "trollsBlood",
        "stone", "healing" } } },
    ROGUE = { { side = "attack", list = { "meleeFood", "force", "strength", "agility",
        "fortitude", "trollsBlood", "stone", "healing" } } },
    HUNTER = {
        { key = "ranged", label = "Ranged", side = "attack", list = { "meleeFood", "force", "agility", "fortitude",
            "mageblood", "trollsBlood", "manaOil", "healing", "mana" } },
        { key = "melee", label = "Melee", side = "attack", list = { "meleeFood", "force",
            "strength", "agility", "fortitude", "mageblood", "trollsBlood", "stone",
            "healing", "mana" } },
    },
    SHAMAN = {
        { key = "attack", label = "Attack power", side = "attack", list = { "meleeFood", "force", "strength", "agility",
            "spellPower", "fortitude", "mageblood", "intellect", "spirit", "trollsBlood",
            "stone", "healing", "mana" } },
        { key = "spell", label = "Spell power", side = "spell",
            list = Caster("naturePower", "intellect", "spirit") },
    },
    DRUID = {
        { key = "attack", label = "Attack power", side = "attack", list = { "meleeFood", "force", "strength", "agility",
            { "spellPower", to = 9 }, "fortitude", "mageblood", "trollsBlood", "stone", "healing", "mana" } },
        { key = "spell", label = "Spell power", side = "spell",
            list = Caster("naturePower", "intellect", "spirit") },
    },
    PALADIN = {
        { key = "attack", label = "Attack power", side = "attack", list = { "meleeFood", "force", "strength",
            { "agility", from = 38 }, "spellPower", "intellect", "fortitude", "mageblood", "trollsBlood",
            "stone", "healing", "mana" } },
        { key = "spell", label = "Spell power", side = "spell", list = Caster("intellect") },
    },
    MAGE = {
        { key = "frost", label = "Frost", side = "spell", list = Caster("defense", "frostScroll", "liminalPassage") },
        { key = "fire", label = "Fire", side = "spell", list = Caster("firePower", "defense", "flameScroll", "liminalPassage") },
    },
    PRIEST = { { side = "spell", list = Caster("intellect", "spirit", "defense") } },
    WARLOCK = { { side = "spell", list = Caster("defense") } },
}

-- Class spells that make a chain pointless, as the buffs don't stack: Divine Spirit, all ranks.
ns.COVERED = {
    PRIEST = { spirit = { 14752, 14818, 14819, 27841 } },
}

ns.NAMES, ns.KIND_OF, ns.LEVEL_OF, ns.KEEP_OF = {}, {}, {}, {} -- by item
for _, chain in pairs(ns.CHAINS) do
    for _, entry in ipairs(chain) do
        ns.NAMES[entry[1]], ns.KIND_OF[entry[1]], ns.LEVEL_OF[entry[1]] = entry[3], chain.kind, entry[2]
        ns.KEEP_OF[entry[1]] = chain.keep
    end
end
OlsenForever.TrackItems(ns.NAMES)
