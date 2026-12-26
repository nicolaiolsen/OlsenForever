-- The buffs each class can give, and the macros the toast's buttons run.
local _, ns = ...

-- Every rank, lowest first. The first buff a character knows is their default.
local BUFFS = {
    PRIEST = {
        { 1243, 1244, 1245, 2791, 10937, 10938 }, -- Power Word: Fortitude
        { 14752, 14818, 14819, 27841 }, -- Divine Spirit
        { 976, 10957, 10958 }, -- Shadow Protection
    },
    DRUID = {
        { 1126, 5232, 6756, 5234, 8907, 9884, 9885 }, -- Mark of the Wild
        { 467, 782, 1075, 8914, 9756, 9910 }, -- Thorns
    },
    MAGE = {
        { 1459, 1460, 1461, 10156, 10157 }, -- Arcane Intellect
    },
    PALADIN = {
        { 20217 }, -- Blessing of Kings
        { 19740, 19834, 19835, 19836, 19837, 19838, 25291 }, -- Blessing of Might
        { 19742, 19850, 19852, 19853, 19854, 25290 }, -- Blessing of Wisdom
    },
    WARLOCK = {
        { 5697 }, -- Unending Breath
        { 132, 2970, 11743 }, -- Detect Invisibility
    },
    SHAMAN = {
        { 131 }, -- Water Breathing
        { 546 }, -- Water Walking
    },
}
local NO_DEFAULT = { SHAMAN = true } -- can pick one, but starts with none

local RANK_GAP = 10 -- a rank works on players down to this many levels below its own

local isSecret = issecretvalue or function() return false end

-- The value, or nil if the game is hiding it.
function ns.Plain(value)
    if isSecret(value) then return nil end
    return value
end

local function IsKnown(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    return C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id) or false
end

local function KnowsAny(ranks)
    for _, id in ipairs(ranks) do
        if IsKnown(id) then return true end
    end
    return false
end

-- The buffs this character knows, as lists of ranks.
function ns.KnownBuffs()
    local known = {}
    local _, class = UnitClass("player")
    for _, ranks in ipairs(BUFFS[class] or {}) do
        if KnowsAny(ranks) then known[#known + 1] = ranks end
    end
    return known
end

-- Whether a spell is any rank of a buff this character's menu can offer.
function ns.IsReturnBuff(spellID)
    for _, ranks in ipairs(ns.KnownBuffs()) do
        for _, id in ipairs(ranks) do
            if id == spellID then return true end
        end
    end
    return false
end

-- The chosen buff, or nil for none. A choice is saved as the ID of its first rank,
-- false means "none", and nil means nothing was chosen yet.
function ns.ReturnBuff()
    local choice = ns.char.buff
    if choice == false then return nil end
    local known = ns.KnownBuffs()
    for _, ranks in ipairs(known) do
        if ranks[1] == choice then return ranks end
    end
    local _, class = UnitClass("player")
    if NO_DEFAULT[class] then return nil end
    return known[1]
end

-- What /cast needs to say: the plain name casts the highest rank, and a low-level
-- player gets the highest rank that works on them.
function ns.CastText(ranks, level)
    local name = C_Spell.GetSpellName(ranks[1])
    if not level or level < 1 or not C_Spell.GetSpellLevelLearned then return name end

    local highest, pick
    for i = #ranks, 1, -1 do
        local id = ranks[i]
        if IsKnown(id) then
            highest = highest or id
            pick = id
            if level + RANK_GAP >= (C_Spell.GetSpellLevelLearned(id) or 0) then break end
        end
    end
    if not pick or pick == highest then return name end
    local rank = C_Spell.GetSpellSubtext(pick)
    if not rank or rank == "" then return name end
    return name .. "(" .. rank .. ")"
end

-- Rank names are empty until the game has loaded them, so ask early.
function ns.LoadRankNames()
    if not C_Spell.RequestLoadSpellData then return end
    for _, ranks in ipairs(ns.KnownBuffs()) do
        for _, id in ipairs(ranks) do C_Spell.RequestLoadSpellData(id) end
    end
end

-- Targets the player, runs the action, and gives the old target back. Clearing first
-- means a player who isn't found leaves nothing targeted, so the action can't reach
-- whoever was targeted before.
function ns.TargetMacro(name, guid, action)
    local hasTarget = UnitExists("target")
    local target = hasTarget and ns.Plain(UnitGUID("target"))
    if target and target == guid then return action end
    return "/cleartarget\n/targetexact " .. name .. "\n" .. action
        .. (hasTarget and "\n/targetlasttarget" or "\n/cleartarget")
end
