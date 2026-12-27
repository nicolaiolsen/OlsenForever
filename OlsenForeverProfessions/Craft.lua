-- Reads your skill, bags and recipes from the game, and crafts. The game only lets an addon
-- craft or open a profession straight from a key press or click.
local _, ns = ...

local TOTEM = Enum.RecipeRequirementType and Enum.RecipeRequirementType.Totem or 1
local GAP = 1.5 -- seconds without a cast before a batch counts as over

-- The crafts we started: { guide, target, total, each (seconds), last, begun, share (done, 0 to 1) }
local batch

-- A number the game lets us use, or nil. It can hold some back, in instances for example.
function ns.Usable(value)
    if issecretvalue and issecretvalue(value) then return end
    return type(value) == "number" and value or nil
end

function ns.Count(item)
    return C_Item.GetItemCount(item) or 0
end

function ns.IsKnown(id)
    return C_SpellBook.IsSpellKnown(id, Enum.SpellBookSpellBank.Player) == true
end

-- Your skill level and its current cap. nil if you don't have the profession.
function ns.Rank(guide)
    local first, second = GetProfessions()
    for _, index in pairs({ first or false, second or false }) do
        if index then
            local _, _, rank, cap, _, _, skill = GetProfessionInfo(index)
            if skill == guide.skill then return rank, cap end
        end
    end
end

-- tier: 1 for the profession itself, 2 for Journeyman, ns.Tier(id) for a recipe.
function ns.Trainer(guide, tier)
    local trainers = guide.trainers[UnitFactionGroup("player")] or guide.trainers.Horde
    return trainers[math.min(tier, #trainers)]
end

---------------------------------------------------------------- Crafting

-- The profession the game has open and loaded.
local function OpenSkill()
    if not C_TradeSkillUI.IsTradeSkillReady() then return end
    local info = C_TradeSkillUI.GetBaseProfessionInfo()
    return info and info.professionID
end

function ns.OpenGuide()
    local skill = OpenSkill()
    for _, guide in ipairs(ns.GUIDES) do
        if guide.skill == skill then return guide end
    end
end

-- Is one of our batches running, and how many crafts are left, the current one included?
function ns.Crafting()
    if not batch then return false end
    local casting = UnitCastingInfo("player") ~= nil
    if casting then batch.last, batch.begun = GetTime(), true end
    if GetTime() - batch.last > GAP then
        local begun = batch.begun
        batch = nil
        if begun and ns.db.playSound then OlsenForever.PlaySound(ns.db.sound, "Map Ping") end
        return false
    end
    return true, (C_TradeSkillUI.GetRemainingRecasts() or 0) + (casting and 1 or 0)
end

-- How far a batch of this profession is, 0 to 1, and the seconds left. nil if none runs.
function ns.CraftProgress(guide)
    local crafting, left = ns.Crafting()
    if not crafting or batch.guide ~= guide then return end
    local _, _, _, from, to = UnitCastingInfo("player")
    from, to = ns.Usable(from), ns.Usable(to)
    if not (from and to and to > from) then -- between two crafts, or before the first
        return batch.share, (batch.share > 0 and left or batch.total) * batch.each
    end
    batch.each = (to - from) / 1000
    local part = math.min(math.max((GetTime() - from / 1000) / batch.each, 0), 1)
    local share = (batch.total - left + part) / batch.total
    batch.share = math.min(math.max(share, batch.share), 1)
    return batch.share, (left - part) * batch.each
end

-- Seconds one craft takes.
local function CraftTime(id)
    local info = C_Spell.GetSpellInfo(id)
    return (info and ns.Usable(info.castTime) or 0) / 1000
end

-- " (1:30)", or nothing if the time is not known.
local function Duration(seconds)
    seconds = math.ceil(seconds or 0)
    if seconds <= 0 then return "" end
    return (" (%d:%02d)"):format(math.floor(seconds / 60), seconds % 60)
end

-- What stops a craft the bags have the materials for, or nil.
local function MissingRequirement(id)
    for _, tool in ipairs(ns.RECIPES[id].tools or {}) do
        if ns.Count(tool) < 1 then return "Get a " .. ns.ITEMS[tool] end
    end
    for _, need in ipairs(C_TradeSkillUI.GetRecipeRequirements(id) or {}) do
        if not need.met then
            return (need.type == TOTEM and "Needs: " or "Go to: ") .. need.name
        end
    end
end

-- Does the craft need an anvil or the like that is not near you?
function ns.NeedsSmithy(id)
    for _, need in ipairs(C_TradeSkillUI.GetRecipeRequirements(id) or {}) do
        if not need.met and need.type ~= TOTEM then return true end
    end
    return false
end

-- The first material that stops the craft, and how many more the step needs.
local function Shortage(craft)
    for _, reagent in ipairs(ns.RECIPES[craft.recipe].reagents) do
        local item, have = reagent[1], ns.Count(reagent[1])
        if have < reagent[2] then
            local short = reagent[2] * craft.crafts - have
            if ns.InMail(item) > 0 then return "Collect " .. ns.ITEMS[item] .. " from your mail" end
            return ("Get %d more %s"):format(short, ns.ITEMS[item])
        end
    end
end

-- What the craft button says, and what to craft if it can be pressed.
function ns.CraftState(guide)
    local rank, cap = ns.Rank(guide)
    if not rank then return "Learn " .. guide.name .. " first" end
    local next = ns.NextCraft(guide, rank, ns.Count, cap)
    if not next then return "Done: " .. ns.GOAL .. " reached" end

    local crafting, left = ns.Crafting()
    if crafting then
        if left < 1 then return "Crafting" end
        local _, seconds = ns.CraftProgress(guide)
        return ("Crafting, %d left"):format(left) .. Duration(seconds)
    end
    if InCombatLockdown() then return "In combat" end
    if rank >= cap then return "Train Journeyman first" end
    local recipe = ns.RECIPES[next.recipe]
    if not recipe.auto and not ns.IsKnown(next.recipe) then return "Learn " .. recipe.name end
    if next.can < 1 then return Shortage(next) end
    local missing = MissingRequirement(next.recipe)
    if missing then return missing end

    next.now = math.min(next.crafts, next.can)
    if OpenSkill() ~= guide.skill then return "Open " .. guide.name, next end
    local time = Duration(next.now * CraftTime(next.recipe))
    if next.now < next.crafts then
        return ("Craft %d of %d"):format(next.now, next.crafts) .. time, next
    end
    return "Craft " .. next.now .. time, next
end

local watch

-- Notices the end of a batch, and so pings, even with the guide window closed.
local function WatchBatch()
    if watch then return end
    watch = C_Timer.NewTicker(0.25, function()
        if ns.Crafting() then return end
        watch:Cancel()
        watch = nil
    end)
end

function ns.Press(guide)
    local _, next = ns.CraftState(guide)
    if not next then return end
    if OpenSkill() ~= guide.skill then
        C_TradeSkillUI.OpenTradeSkill(guide.skill)
        if OpenSkill() ~= guide.skill then return end -- still loading: the next press crafts
    end
    batch = {
        guide = guide, target = next.target, total = next.now, each = CraftTime(next.recipe),
        last = GetTime(), share = 0,
    }
    C_TradeSkillUI.CraftRecipe(next.recipe, next.now)
    WatchBatch()
end

-- A lucky batch reaches the step's skill level early. Closing the profession drops the rest
-- of the queue; the game has no call of its own for that.
function ns.StopAtTarget()
    if not (batch and batch.target) then return end
    local rank = ns.Rank(batch.guide)
    if not rank or rank < batch.target then return end
    if (C_TradeSkillUI.GetRemainingRecasts() or 0) > 0 then C_TradeSkillUI.CloseTradeSkill() end
    batch.target = nil
end
