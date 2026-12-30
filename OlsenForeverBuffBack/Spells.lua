-- The buffs each class can give, and the macros the toast's buttons run.
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local _, ns = ...
local D = OlsenForever.Diagnostics

-- Every rank, lowest first. All of these last an hour, except the warlock's and shaman's, who have
-- no such buff. `greater` are the versions for a group, with the rank that is just as strong.
local BUFFS = {
    PRIEST = {
        { 1243, 1244, 1245, 2791, 10937, 10938, greater = { [21562] = 5, [21564] = 6 } }, -- Power Word: Fortitude
        { 14752, 14818, 14819, 27841, greater = { [27681] = 4 } }, -- Divine Spirit
    },
    DRUID = {
        { 1126, 5232, 6756, 5234, 8907, 9884, 9885, greater = { [21849] = 6, [21850] = 7 } }, -- Mark of the Wild
    },
    MAGE = {
        { 1459, 1460, 1461, 10156, 10157, greater = { [23028] = 5 } }, -- Arcane Intellect
    },
    PALADIN = {
        { 19740, 19834, 19835, 19836, 19837, 19838, 25291, greater = { [25782] = 6, [25916] = 7 } }, -- Blessing of Might
        { 19742, 19850, 19852, 19853, 19854, 25290, greater = { [25894] = 5, [25918] = 6 } }, -- Blessing of Wisdom
        { 20217, greater = { [25898] = 1 } }, -- Blessing of Kings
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
local FIRST_CHOICE = { PALADIN = 20217 } -- the default if known; otherwise the first known buff
local NO_DEFAULT = { SHAMAN = true } -- can pick one, but starts with none
local ONLY_CHOSEN = { WARLOCK = true, SHAMAN = true } -- their toast shows just the buff they picked
local ONE_EACH = { PALADIN = true } -- a new blessing replaces the one you gave before

local RANK_GAP = 10 -- a rank works on players down to this many levels below its own

local isSecret = issecretvalue or function() return false end

-- The value, or nil if the game is hiding it.
function ns.Plain(value)
    if isSecret(value) then return nil end
    return value
end

local function IsKnown(id)
    D.Count("BuffBack", "SpellKnownChecks")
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

-- The buff that a spell is a rank of, among those this character knows.
function ns.BuffOfSpell(spellID)
    for _, ranks in ipairs(ns.KnownBuffs()) do
        for _, id in ipairs(ranks) do
            if id == spellID then return ranks end
        end
    end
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
    for _, ranks in ipairs(known) do
        if ranks[1] == FIRST_CHOICE[class] then return ranks end
    end
    return known[1]
end

-- The buffs that get an icon on the toast.
function ns.OfferedBuffs()
    local _, class = UnitClass("player")
    if ONLY_CHOSEN[class] then return { ns.ReturnBuff() } end
    return ns.KnownBuffs()
end

function ns.OneBuffEach()
    local _, class = UnitClass("player")
    return ONE_EACH[class] == true
end

-- The number of the highest rank you know that works on a player of this level, and of the
-- highest you know. Without a level they are the same.
function ns.CastRank(ranks, level)
    local highest, pick
    for i = #ranks, 1, -1 do
        if IsKnown(ranks[i]) then
            highest, pick = highest or i, i
            if not level or level < 1 or not C_Spell.GetSpellLevelLearned
                or level + RANK_GAP >= (C_Spell.GetSpellLevelLearned(ranks[i]) or 0) then break end
        end
    end
    return pick, highest
end

-- What /cast needs to say: the plain name casts the highest rank.
function ns.CastText(ranks, level)
    local name = C_Spell.GetSpellName(ranks[1])
    local pick, highest = ns.CastRank(ranks, level)
    if not pick or pick == highest then return name end
    local rank = C_Spell.GetSpellSubtext(ranks[pick])
    if not rank or rank == "" then return name end
    return name .. "(" .. rank .. ")"
end

---------------------------------------------------------------- What they already have

local Plain = ns.Plain

-- The unit for a player, if the game has one now: your target, your group or a nameplate.
local function UnitOf(guid)
    if UnitTokenFromGUID then
        D.Count("BuffBack", "UnitTokenLookups")
        local ok, unit = pcall(UnitTokenFromGUID, guid)
        unit = ok and Plain(unit)
        if unit then return unit end
    end
    for _, unit in ipairs({ "target", "mouseover" }) do
        if UnitExists(unit) and Plain(UnitGUID(unit)) == guid then return unit end
    end
end

-- The unit of a player whose buffs the game lets us read, or nil.
function ns.ReadableUnit(guid)
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return nil end
    local unit = UnitOf(guid)
    if unit and Plain(UnitIsVisible(unit)) then return unit end
end

local function RankOf(ranks, spellID)
    for i, id in ipairs(ranks) do
        if id == spellID then return i end
    end
    return ranks.greater and ranks.greater[spellID]
end

-- Whether a unit has this buff, from anyone and also as its greater version: nil if the game won't
-- say, false if not, or else the rank (nil for an unlisted one) and when it ends.
function ns.ReadBuff(unit, ranks)
    local ids = { ranks[1] }
    for id in pairs(ranks.greater or {}) do ids[#ids + 1] = id end
    local found = false
    local rank, ends
    for _, id in ipairs(ids) do
        D.Count("BuffBack", "SpellNameReads")
        local name = C_Spell.GetSpellName(id)
        if not name then return nil end
        D.Count("BuffBack", "BuffReads")
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, "HELPFUL")
        if not ok or (aura ~= nil and Plain(aura) == nil) then return nil end
        if aura then
            local spellID = Plain(aura.spellId)
            if not spellID then return nil end
            local this = RankOf(ranks, spellID)
            if not found or (this or 0) > (rank or 0) then
                found, rank, ends = true, this, Plain(aura.expirationTime)
            end
        end
    end
    return found, rank, ends
end

-- Rank names are empty until the game has loaded them, so ask early.
function ns.LoadRankNames()
    if not C_Spell.RequestLoadSpellData then return end
    for _, ranks in ipairs(ns.KnownBuffs()) do
        for _, id in ipairs(ranks) do C_Spell.RequestLoadSpellData(id) end
        for id in pairs(ranks.greater or {}) do C_Spell.RequestLoadSpellData(id) end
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
