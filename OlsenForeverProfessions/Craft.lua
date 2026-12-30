-- Reads your skill, bags and recipes from the game, and crafts. The game only lets an addon
-- craft or open a profession straight from a key press or click.
local _, ns = ...
local D = OlsenForever.Diagnostics

local TOTEM = Enum.RecipeRequirementType and Enum.RecipeRequirementType.Totem or 1
local GAP = 1.5 -- seconds without a cast before a batch counts as over
local ENCHANT_GAP = 0.2 -- the same for an enchant, which is always cast one at a time

-- The crafts we started: { guide, recipe, target, total, each (seconds), last, begun, share (done, 0 to 1) }
local batch

-- A number the game lets us use, or nil. It can hold some back, in instances for example.
function ns.Usable(value)
    if issecretvalue and issecretvalue(value) then return end
    return type(value) == "number" and value or nil
end

function ns.Count(item)
    D.Count("Professions", "ItemCounts")
    return C_Item.GetItemCount(item) or 0
end

function ns.IsKnown(id)
    D.Count("Professions", "KnownChecks")
    return C_SpellBook.IsSpellKnown(id, Enum.SpellBookSpellBank.Player) == true
end

-- Your skill level and its current cap. nil if you don't have the profession.
function ns.Rank(guide)
    D.Count("Professions", "RankLookups")
    local first, second = GetProfessions()
    for _, index in pairs({ first or false, second or false }) do
        if index then
            local _, _, rank, cap, _, _, skill = GetProfessionInfo(index)
            if skill == guide.skill then return rank, cap end
        end
    end
end

-- tier: 1 for the profession itself, else that of the rank or recipe.
function ns.Trainer(guide, tier)
    local trainers = guide.trainers[UnitFactionGroup("player")]
    return trainers[math.min(tier, #trainers)]
end

---------------------------------------------------------------- Which guide

-- One guide per profession: the first you have not finished, else its last.
function ns.ActiveGuides()
    D.Count("Professions", "ActiveGuidesBuilds")
    local list, at = {}, {}
    for _, guide in ipairs(ns.GUIDES) do
        if guide.trainers[UnitFactionGroup("player")] then
            local place = at[guide.skill]
            if not place then
                tinsert(list, guide)
                at[guide.skill] = #list
            elseif (ns.Rank(guide) or 0) >= list[place].to then
                list[place] = guide
            end
        end
    end
    return list
end

-- The skill level to plan from: yours, or where the guide starts if you are not there yet.
function ns.PlanRank(guide)
    return math.max(ns.Rank(guide) or guide.from, guide.from)
end

function ns.IsTooLow(guide)
    return (ns.Rank(guide) or guide.from) < guide.from
end

-- The rank that lifts your current cap, and whether your character is too low for it. nil if
-- the guide has none left.
function ns.NextRank(guide)
    local _, cap = ns.Rank(guide)
    for _, rank in ipairs(guide.ranks) do
        if cap and cap <= rank.cap then return rank, UnitLevel("player") < rank.level end
    end
end

-- Can you get further in this guide right now?
function ns.CanLevel(guide)
    local rank, cap = ns.Rank(guide)
    if not rank or rank < guide.from or rank >= guide.to then return false end
    local _, tooLow = ns.NextRank(guide)
    return rank < cap or not tooLow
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
    for _, guide in ipairs(ns.ActiveGuides()) do
        if guide.skill == skill then return guide end
    end
end

-- Is one of our batches running, and how many crafts are left, the current one included?
function ns.Crafting()
    D.Count("Professions", "CraftingChecks")
    if not batch then return false end
    local casting = UnitCastingInfo("player") ~= nil
    if casting then batch.last, batch.begun = GetTime(), true end
    local over = batch
    if GetTime() - over.last > (over.begun and ns.RECIPES[over.recipe].gear and ENCHANT_GAP or GAP) then
        batch = nil
        D.Finish(over.span, over.begun and "Ended" or "NotStarted")
        if over.begun and ns.db.playSound and not ns.CanRepeat(over) then OlsenForever.PlaySound(ns.db.sound, "Map Ping") end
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

-- The name with "a" or "an" where that reads right.
local function One(item)
    local name = ns.ITEMS[item]
    return (name:find("s$") and "" or name:find("^[AEIOU]") and "an " or "a ") .. name
end

-- What stops a craft the bags have the materials for, or nil.
local function MissingRequirement(id)
    for _, tool in ipairs(ns.RECIPES[id].tools or {}) do
        if ns.Count(tool) < 1 then return "Get " .. One(tool) end
    end
    D.Count("Professions", "RequirementLookups")
    for _, need in ipairs(C_TradeSkillUI.GetRecipeRequirements(id) or {}) do
        if not need.met then
            return (need.type == TOTEM and "Needs: " or "Go to: ") .. need.name
        end
    end
end

-- Does the craft need an anvil or the like that is not near you?
function ns.NeedsSmithy(id)
    D.Count("Professions", "RequirementLookups")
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
    D.Count("Professions", "CraftStates")
    local rank, cap = ns.Rank(guide)
    if not rank then return "Learn " .. guide.name .. " first" end
    local next = ns.NextCraft(guide, rank, ns.Count, cap)
    if not next then return "Done: " .. guide.to .. " reached" end
    if ns.IsTooLow(guide) then return "This guide starts at skill " .. guide.from end

    local crafting, left = ns.Crafting()
    if crafting then
        if left < 1 then return "Crafting" end
        local _, seconds = ns.CraftProgress(guide)
        return ("Crafting, %d left"):format(left) .. Duration(seconds)
    end
    if InCombatLockdown() then return "In combat" end
    if rank >= cap then
        local missing, tooLow = ns.NextRank(guide)
        if tooLow then return ("%s needs character level %d"):format(missing.name, missing.level) end
        return "Train " .. missing.name .. " first"
    end
    local recipe = ns.RECIPES[next.recipe]
    if recipe.plans and not ns.IsKnown(next.recipe) then
        if ns.Count(recipe.plans) < 1 then return "Get " .. ns.ITEMS[recipe.plans] end
        return "Use the plans in your bags"
    end
    if not recipe.auto and not ns.IsKnown(next.recipe) then return "Learn " .. recipe.name end
    if next.can < 1 then return Shortage(next) end
    local missing = MissingRequirement(next.recipe)
    if missing then return missing end

    next.now = recipe.gear and 1 or math.min(next.crafts, next.can)
    if OpenSkill() ~= guide.skill then return "Open " .. guide.name, next end
    if recipe.gear then return ("Enchant %s (about %d to go)"):format(ns.ITEMS[recipe.gear], next.crafts), next end
    local time = Duration(next.now * CraftTime(next.recipe))
    if next.now < next.crafts then
        return ("Craft %d of %d"):format(next.now, next.crafts) .. time, next
    end
    return "Craft " .. next.now .. time, next
end

-- The icon of what a recipe makes, or of the gear it enchants.
function ns.CraftIcon(id)
    return C_Item.GetItemIconByID(ns.RECIPES[id].makes or ns.RECIPES[id].gear)
end

-- Can the same enchant be cast again at once? Then its end is no news.
function ns.CanRepeat(over)
    if not ns.RECIPES[over.recipe].gear then return false end
    local _, next = ns.CraftState(over.guide)
    return next ~= nil and next.recipe == over.recipe
end

-- Where the item to enchant is: in your bags, else worn.
local function FindGear(item)
    local scanned = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            scanned = scanned + 1
            if C_Container.GetContainerItemID(bag, slot) == item then
                D.Count("Professions", "BagSlotScans", scanned)
                return ItemLocation:CreateFromBagAndSlot(bag, slot)
            end
        end
    end
    D.Count("Professions", "BagSlotScans", scanned)
    for slot = 1, 19 do
        if GetInventoryItemID("player", slot) == item then return ItemLocation:CreateFromEquipmentSlot(slot) end
    end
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

-- Returns the outcome of the press, for diagnostics.
local function Press(guide)
    local _, next = ns.CraftState(guide)
    if not next then return "Nothing" end
    if OpenSkill() ~= guide.skill then
        C_TradeSkillUI.OpenTradeSkill(guide.skill)
        if OpenSkill() ~= guide.skill then -- still loading: the next press crafts
            D.Event("info", "Professions", "CraftStillLoading")
            return "StillLoading"
        end
    end
    local gear = ns.RECIPES[next.recipe].gear
    local target = gear and FindGear(gear)
    if gear and not target then
        D.Event("warning", "Professions", "GearNotFound")
        return "GearNotFound"
    end
    if batch then D.Finish(batch.span, "Replaced") end
    batch = {
        guide = guide, recipe = next.recipe, target = next.target, total = next.now, each = CraftTime(next.recipe),
        last = GetTime(), share = 0,
    }
    batch.span = D.Begin("Professions", "CraftBatch", nil, true)
    D.Event("info", "Professions", "CraftStarted", batch.span, next.now)
    if gear then
        ns.askedAt = GetTime() -- the game may ask whether to replace the last enchant
        C_TradeSkillUI.CraftEnchant(next.recipe, 1, nil, target)
    else
        C_TradeSkillUI.CraftRecipe(next.recipe, next.now)
    end
    WatchBatch()
    return "Started"
end

function ns.Press(guide)
    local span = D.Begin("Professions", "CraftPress")
    D.Finish(span, Press(guide))
end

-- A lucky batch reaches the step's skill level early. Closing the profession drops the rest
-- of the queue; the game has no call of its own for that.
function ns.StopAtTarget()
    if not (batch and batch.target) then return end
    local rank = ns.Rank(batch.guide)
    if not rank or rank < batch.target then return end
    if (C_TradeSkillUI.GetRemainingRecasts() or 0) > 0 then
        D.Finish(batch.span, "StoppedAtTarget")
        C_TradeSkillUI.CloseTradeSkill()
    end
    batch.target = nil
end
