-- The enchants, which one is tracked and how far along it is, and the tip to suggest.
-- Materials are from the game's own tables for Forever, which differ from Classic.
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local _, ns = ...
local D = OlsenForever.Diagnostics

-- fits: "melee" is any melee weapon, "twohand" only two-handed ones, staves included.
-- theirs: binds when picked up, so the enchanter has to bring it.
-- effect: shown until the game has loaded the spell's own description.
ns.CATEGORIES = { -- named and ordered as in the Enchanting window
    { name = "Two-Handed Weapon Enchants", prefix = "Enchant 2H Weapon", enchants = {
        { key = "spellblasting", spell = 1219580, label = "Spellblasting", fits = "twohand",
            effect = "Permanently enchant a 2H Weapon to add 65 Spell Power.",
            mats = {
                { item = 20725, need = 3, name = "Nexus Crystal" },
                { item = 16204, need = 24, name = "Illusion Dust" },
                { item = 8831, need = 6, name = "Purple Lotus" },
                { item = 12938, need = 1, name = "Blood of Heroes", theirs = true },
            } },
    } },
    { name = "Weapon Enchants", prefix = "Enchant Weapon", enchants = {
        { key = "crusader", spell = 20034, label = "Crusader", fits = "melee",
            effect = "Permanently enchant a melee weapon to often heal you and increase Strength by 100 for 15 sec.",
            mats = {
                { item = 14344, need = 4, name = "Large Brilliant Shard" },
                { item = 12811, need = 2, name = "Righteous Orb" },
            } },
        { key = "fiery", spell = 13898, label = "Fiery Weapon", fits = "melee",
            effect = "Permanently enchant a melee weapon to often strike for 40 additional fire damage.",
            mats = {
                { item = 11177, need = 2, name = "Small Radiant Shard" },
                { item = 7078, need = 1, name = "Essence of Fire" },
            } },
    } },
}

local byKey, names = {}, {}
for _, category in ipairs(ns.CATEGORIES) do
    for _, enchant in ipairs(category.enchants) do
        byKey[enchant.key] = enchant
        enchant.fullName = category.prefix .. " - " .. enchant.label
        for _, mat in ipairs(enchant.mats) do
            if not mat.theirs then names[mat.item] = mat.name end
        end
    end
end
OlsenForever.TrackItems(names)

function ns.Description(enchant)
    local text = C_Spell.GetSpellDescription(enchant.spell)
    return text and text ~= "" and text or enchant.effect
end

-- How many of a material are in your bags, and in the mail.
function ns.Have(mat)
    D.Count("Enchants", "ItemCountCalls")
    return C_Item.GetItemCount(mat.item) or 0, OlsenForever.Mail.Amount(mat.item)
end

---------------------------------------------------------------- What is selected and tracked

-- The enchant shown on the auction page.
function ns.Viewed()
    return byKey[ns.char.view] or ns.Pinned()
end

function ns.View(enchant)
    ns.char.view = enchant.key
    ns.Refresh()
end

-- The tracked enchant.
function ns.Pinned()
    return byKey[ns.char.pin]
end

-- Progress is kept for each enchant, so looking at another one loses nothing.
local function Progress(enchant)
    local all = ns.char.progress
    all[enchant.key] = all[enchant.key] or { given = {} } -- given[item] = how many were handed over
    return all[enchant.key]
end

function ns.Pin(enchant)
    ns.char.pin = enchant.key
    D.Event("info", "Enchants", "EnchantPinned")
    ns.Changed()
end

-- Forgets the tracked enchant and how far it was.
function ns.Unpin()
    if ns.char.pin then
        ns.char.progress[ns.char.pin] = nil
        D.Event("info", "Enchants", "EnchantUnpinned")
    end
    ns.char.pin = nil
    ns.Changed()
end

ns.STEPS = { "Buy the materials", "Hand over the materials", "Enchant your weapon" }
local BUY, HAND_OVER, ENCHANT = 1, 2, 3

function ns.Step(enchant)
    return Progress(enchant).step or BUY
end

function ns.IsWeaponStep(enchant)
    return ns.Step(enchant) == ENCHANT
end

-- How many of a material the enchanter still has to get from you.
function ns.StillToGive(enchant, mat)
    if mat.theirs or ns.IsWeaponStep(enchant) then return 0 end
    return math.max(mat.need - (Progress(enchant).given[mat.item] or 0), 0)
end

-- Are all materials you still have to give in your bags?
local function HasAll(enchant)
    for _, mat in ipairs(enchant.mats) do
        if ns.Have(mat) < ns.StillToGive(enchant, mat) then return false end
    end
    return true
end

-- Goes to a step, forward or back. Going back from the weapon starts the materials over.
function ns.SetStep(enchant, step)
    local progress = Progress(enchant)
    if ns.IsWeaponStep(enchant) or step == ENCHANT then progress.given = {} end
    progress.step = step
    D.Event("info", "Enchants", "StepChanged", nil, step)
    -- Back at buying with everything in your bags: stay there until that changes.
    progress.stay = step == BUY and HasAll(enchant) or nil
    ns.Changed()
end

-- Moves on from buying once all materials are in your bags.
function ns.CheckBags(enchant)
    if ns.Step(enchant) ~= BUY then return end
    local progress = Progress(enchant)
    if not HasAll(enchant) then
        progress.stay = nil
    elseif not progress.stay then
        progress.step = HAND_OVER
        D.Event("info", "Enchants", "StepChanged", nil, HAND_OVER)
        C_Timer.After(0, ns.Changed) -- so that both windows show it at once
    end
end

-- Remembers what was handed over. Returns true when that was the last of it.
function ns.Give(enchant, amounts)
    if ns.IsWeaponStep(enchant) then return false end
    local given, isAll, isAny = Progress(enchant).given, true, false
    for _, mat in ipairs(enchant.mats) do
        local amount = amounts[mat.item] or 0
        if amount > 0 then
            given[mat.item] = (given[mat.item] or 0) + amount
            isAny = true
        end
        if ns.StillToGive(enchant, mat) > 0 then isAll = false end
    end
    if isAny and isAll then
        ns.SetStep(enchant, ENCHANT)
        return true
    end
    ns.Changed()
    return false
end

---------------------------------------------------------------- Cost and tip

local SHARE = 0.1 -- of what the materials cost
local STEP, BIG_STEP, BIG = 2500, 5000, 50000 -- 25s steps, and 50s steps above 5g

-- The price of one: the last one seen on the page, or else from your last scan.
local function Price(item)
    return ns.char.prices[item] or OlsenForever.Auction.ScanPrice(item)
end

-- What all the materials cost, also those you already had. nil while a price is unknown.
function ns.Cost(enchant)
    local cost = 0
    for _, mat in ipairs(enchant.mats) do
        if not mat.theirs then
            local price = Price(mat.item)
            if not price then return nil end
            cost = cost + price * mat.need
        end
    end
    return cost
end

function ns.RoundTip(copper)
    local step = copper > BIG and BIG_STEP or STEP
    return math.max(math.floor(copper / step + 0.5) * step, STEP)
end

function ns.Tip(enchant)
    local cost = ns.Cost(enchant)
    return cost and ns.RoundTip(cost * SHARE)
end
