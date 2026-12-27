-- What each class uses, from the twink guides and their recipe. IDs and levels were checked on
-- Wowhead's Forever pages.
local _, ns = ...

-- How many to keep, by kind. Each item's amount can be changed in the tab.
ns.AMOUNTS = { elixir = 5, food = 5, stone = 5, scroll = 5, oil = 2, healing = 3, mana = 5 }

-- Items that replace each other, weakest first: { item, level, name, pricey }. Pricey ones, and
-- ones the auction house never has, are off until you switch them on; until then the one before
-- stays in use.
ns.CHAINS = {
    meleeFood = { kind = "food",
        { 787, 1, "Slitherskin Mackerel" }, { 4592, 5, "Longjaw Mud Snapper" },
        { 8364, 25, "Mithril Head Trout" }, { 13932, 35, "Poached Sunscale Salmon" } },
    casterFood = { kind = "food",
        { 6888, 1, "Herb Baked Egg" }, { 5095, 5, "Rainbow Fin Albacore" }, { 21072, 10, "Smoked Sagefish" },
        { 274971, 25, "Briny Seafood Stew" }, { 6887, 35, "Spotted Yellowtail" }, { 13933, 45, "Lobster Stew" } },
    force = { kind = "elixir", { 247755, 1, "Elixir of Minor Force" } },
    strength = { kind = "elixir",
        { 2454, 4, "Elixir of Minor Strength" }, { 3391, 20, "Elixir of Ogre Strength" },
        { 13453, 45, "Elixir of Brute Force", true }, { 9206, 48, "Elixir of Greater Strength" },
        { 250351, 55, "Elixir of the Grizzly", true } },
    agility = { kind = "elixir",
        { 2457, 2, "Elixir of Minor Agility" }, { 3390, 18, "Elixir of Lesser Agility" },
        { 8949, 27, "Elixir of Agility" }, { 9187, 38, "Elixir of Greater Agility" },
        { 13452, 46, "Elixir of the Mongoose" } },
    spellPower = { kind = "elixir",
        { 247754, 1, "Minor Arcane Elixir" }, { 250342, 25, "Lesser Arcane Elixir" },
        { 13454, 47, "Greater Arcane Elixir", true } },
    intellect = { kind = "elixir",
        { 3383, 10, "Elixir of Wisdom" }, { 250353, 25, "Elixir of Lesser Intellect" },
        { 9179, 37, "Elixir of Greater Intellect", true }, { 250337, 55, "Elixir of the Owl", true } },
    spirit = { kind = "elixir",
        { 250344, 5, "Elixir of Minor Spirit" }, { 250345, 25, "Elixir of Lesser Spirit" },
        { 250346, 45, "Elixir of Spirit" }, { 250348, 55, "Elixir of the Whale", true } },
    fortitude = { kind = "elixir",
        { 2458, 2, "Elixir of Minor Fortitude" }, { 3825, 25, "Elixir of Lesser Fortitude" },
        { 250334, 45, "Elixir of Fortitude" }, { 250335, 55, "Elixir of Greater Fortitude" } },
    defense = { kind = "elixir",
        { 5997, 1, "Elixir of Minor Defense" }, { 3389, 16, "Elixir of Lesser Defense" },
        { 8951, 29, "Elixir of Defense" }, { 13445, 43, "Elixir of Greater Defense" } },
    mageblood = { kind = "elixir",
        { 250339, 5, "Minor Mageblood Elixir" }, { 250340, 25, "Lesser Mageblood Elixir" },
        { 20007, 40, "Mageblood Elixir", true }, { 250341, 55, "Greater Mageblood Elixir", true } },
    trollsBlood = { kind = "elixir",
        { 3382, 6, "Minor Troll's Blood Elixir" }, { 3388, 15, "Lesser Troll's Blood Elixir" },
        { 3826, 26, "Troll's Blood Elixir" }, { 20004, 53, "Major Troll's Blood Elixir", true } },
    sharpStone = { kind = "stone",
        { 2863, 5, "Coarse Sharpening Stone" }, { 2871, 15, "Heavy Sharpening Stone" },
        { 7964, 25, "Solid Sharpening Stone" }, { 12404, 35, "Dense Sharpening Stone" },
        { 18262, 50, "Elemental Sharpening Stone", true } },
    bluntStone = { kind = "stone",
        { 3240, 5, "Coarse Weightstone" }, { 3241, 15, "Heavy Weightstone" },
        { 7965, 25, "Solid Weightstone" }, { 12643, 35, "Dense Weightstone" },
        { 18262, 50, "Elemental Sharpening Stone", true } },
    wizardOil = { kind = "oil",
        { 20744, 5, "Minor Wizard Oil" }, { 20746, 30, "Lesser Wizard Oil" }, { 20750, 40, "Wizard Oil" },
        { 20749, 45, "Brilliant Wizard Oil", true } },
    staffScroll = { kind = "scroll",
        { 274947, 5, "Scroll of Imbue Lesser Flame" }, { 277485, 16, "Scroll of Imbue Frost" },
        { 277501, 46, "Scroll of Imbue Greater Frost" } },
    healing = { kind = "healing",
        { 858, 3, "Lesser Healing Potion" }, { 929, 12, "Healing Potion" }, { 1710, 21, "Greater Healing Potion" },
        { 3928, 35, "Superior Healing Potion" }, { 13446, 45, "Major Healing Potion" } },
    mana = { kind = "mana",
        { 2455, 5, "Minor Mana Potion" }, { 3385, 14, "Lesser Mana Potion" }, { 3827, 22, "Mana Potion" },
        { 6149, 31, "Greater Mana Potion" }, { 13443, 41, "Superior Mana Potion" },
        { 13444, 49, "Major Mana Potion", true } },
}

-- The chains a class uses, in the order they are shown and bought. "stone" becomes sharpStone
-- or bluntStone, after the weapon you hold.
ns.CLASSES = {
    SHAMAN = { "meleeFood", "force", "strength", "agility", "fortitude", "mageblood", "intellect", "spirit",
        "trollsBlood", "stone", "healing", "mana" },
    DRUID = { "meleeFood", "force", "strength", "agility", "fortitude", "mageblood", "trollsBlood", "stone",
        "healing", "mana" },
    PALADIN = { "meleeFood", "force", "strength", "spellPower", "intellect", "fortitude", "mageblood",
        "trollsBlood", "wizardOil", "healing", "mana" },
    MAGE = { "casterFood", "spellPower", "fortitude", "defense", "mageblood", "trollsBlood", "staffScroll",
        "wizardOil", "healing", "mana" },
    PRIEST = { "casterFood", "spellPower", "intellect", "spirit", "defense", "mageblood", "trollsBlood",
        "wizardOil", "healing", "mana" },
}

-- Class spells that make a chain pointless, as the buffs don't stack: Divine Spirit, all ranks.
ns.COVERED = {
    PRIEST = { spirit = { 14752, 14818, 14819, 27841 } },
}

ns.NAMES, ns.DEFAULTS = {}, {} -- by item: its name, and how many to keep
for _, chain in pairs(ns.CHAINS) do
    for _, entry in ipairs(chain) do
        ns.NAMES[entry[1]] = entry[3]
        ns.DEFAULTS[entry[1]] = ns.AMOUNTS[chain.kind]
    end
end
OlsenForever.TrackItems(ns.NAMES)
