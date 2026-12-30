-- Decides what the guide wants next: which page to show, where the arrow leads, and when to
-- tell you that materials run short.
local _, ns = ...
local D = OlsenForever.Diagnostics

local SURE = 2 -- seconds a shortage must last: a craft takes materials before it gives skill

-- Step 0 lasts until everything is bought, or until you choose to start.
function ns.OnStepZero(guide)
    return not ns.char.started[guide.key] and ns.PlanRank(guide) < guide.to
end

function ns.Start(guide)
    ns.char.started[guide.key] = true
    D.Event("info", "Professions", "StepZeroDone")
end

-- Ends step 0 by itself once nothing is left to buy or to collect for the first steps.
function ns.CheckStepZero(guide, left, needs)
    if left.auction + left.skipped + left.vendor + #needs.collect > 0 then return end
    if not ns.OnStepZero(guide) then return end
    ns.char.stocked[guide.key] = true
    ns.Start(guide)
end

---------------------------------------------------------------- Where to go

-- "auction", "mailbox", "vendor", "trainer", "smithy", or nil when you can stay put. With
-- "trainer" also the tier, with "vendor" which one.
local function NextStop(guide, left, needs)
    if ns.OnStepZero(guide) then
        if left.auction > 0 then return "auction" end
        if #needs.collect > 0 then return "mailbox" end
        if left.vendor > 0 then return "vendor", left.seller end
        return
    end
    local rank, cap = ns.Rank(guide)
    if not rank then return "trainer", 1 end
    local craft = ns.NextCraft(guide, rank, ns.Count, cap)
    if not craft or ns.Crafting() or ns.IsTooLow(guide) then return end
    if rank >= cap then
        local missing, tooLow = ns.NextRank(guide)
        if tooLow then return end
        return "trainer", missing.tier
    end
    local recipe = ns.RECIPES[craft.recipe]
    if not (recipe.auto or recipe.plans) and not ns.IsKnown(craft.recipe) then
        return "trainer", ns.Tier(craft.recipe)
    end

    local vendor
    for _, need in ipairs(needs.buy) do
        if need.vendor then
            vendor = vendor or need.vendor
        elseif not ns.IsSkipped(guide, need.item) then
            return "auction"
        end
    end
    if #needs.collect > 0 then return "mailbox" end
    if vendor then return "vendor", vendor end
    if craft.can > 0 and ns.NeedsSmithy(craft.recipe) then return "smithy" end
end

-- The place to go to and whether you are there with its window open. nil if nowhere.
function ns.Destination(guide, left, needs)
    local stop, which = NextStop(guide, left, needs)
    if not stop then return end
    local open = stop == "auction" and ns.IsAuctionOpen() or stop == "mailbox" and ns.IsMailOpen() or ns.IsOpen(stop)
    if stop == "trainer" then return ns.Trainer(guide, which), open end
    local places = ns.PLACES[UnitFactionGroup("player")]
    return places and places[stop == "vendor" and which or stop], open
end

---------------------------------------------------------------- Running short

-- "6 Bronze Bar, 2 Coarse Stone"
function ns.ListItems(list)
    local parts = {}
    for _, need in ipairs(list) do tinsert(parts, need.amount .. " " .. ns.ITEMS[need.item]) end
    return table.concat(parts, ", ")
end

local since, told = {}, {} -- by guide

-- One chat message when a step turns out short, and again only after it was solved.
function ns.TellShortage(guide, needs)
    if #needs.buy == 0 or ns.OnStepZero(guide) or not ns.CanLevel(guide) then
        since[guide], told[guide] = nil, nil
        return
    end
    since[guide] = since[guide] or GetTime()
    if told[guide] or GetTime() - since[guide] < SURE then return end
    told[guide] = true
    D.Event("info", "Professions", "MaterialsShort", nil, #needs.buy)
    local _, number = ns.CurrentStep(guide, ns.Rank(guide))
    print(("Professions: short for %s step %d: %s."):format(guide.name, number, ns.ListItems(needs.buy)))
end
