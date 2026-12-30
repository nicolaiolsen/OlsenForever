-- One button that buys what the guide needs from the trainer or vendor you have open.
local _, ns = ...
local D = OlsenForever.Diagnostics

local WAIT = 1.5 -- seconds after a purchase before the button works again

local place -- "trainer" or "vendor" while such a window is open
local lockedUntil = 0

function ns.IsOpen(where)
    return place == where
end

function ns.SetPlace(where)
    place = where
    lockedUntil = 0
end

---------------------------------------------------------------- Trainer

-- The spell or item a trainer's line shows in its tooltip.
local function ServiceID(index)
    D.Count("Professions", "TrainerTooltips")
    local tooltip = C_TooltipInfo.GetTrainerService(index)
    if not tooltip then return end
    if tooltip.type == Enum.TooltipDataType.Spell then return tooltip.id end
end

-- The next rank first, then recipes in the order the guide needs them.
local function TrainerOffers()
    local lines = {}
    local services = GetNumTrainerServices()
    D.Count("Professions", "TrainerServices", services)
    for index = 1, services do
        local name, kind = GetTrainerServiceInfo(index)
        if name and kind == "available" then
            tinsert(lines, { index = index, name = name, id = ServiceID(index), cost = GetTrainerServiceCost(index) or 0 })
        end
    end

    local offers = {}
    local function Take(matches)
        for i, line in ipairs(lines) do
            if matches(line) then
                tinsert(offers, tremove(lines, i))
                return
            end
        end
    end
    for _, guide in ipairs(ns.ActiveGuides()) do
        local rank = ns.Rank(guide)
        if rank then
            local missing = ns.NextRank(guide)
            if missing then
                Take(function(line)
                    return missing.spell and line.id == missing.spell or line.name == guide.name
                        or line.name:find("^" .. missing.name .. " " .. guide.name:sub(1, 6)) ~= nil
                end)
            end
            for _, id in ipairs(ns.Unlearned(guide, rank, ns.IsKnown)) do
                Take(function(line) return line.id == id or line.name == ns.RECIPES[id].name end)
            end
        end
    end
    return offers
end

local function PlanTraining()
    local plan, money = { cost = 0 }, GetMoney()
    for _, offer in ipairs(TrainerOffers()) do
        if plan.cost + offer.cost <= money then
            tinsert(plan, offer)
            plan.cost = plan.cost + offer.cost
        else
            plan.short = true
        end
    end
    return plan
end

---------------------------------------------------------------- Vendor

local function PlanVendor()
    local wanted = {}
    for _, entry in ipairs(ns.ShoppingList(ns.Selected())) do
        if entry.vendor then wanted[entry.item] = entry.short end
    end

    local plan, money = { cost = 0 }, GetMoney()
    local items = GetMerchantNumItems()
    D.Count("Professions", "MerchantItems", items)
    for index = 1, items do
        local item = GetMerchantItemID(index)
        local info = item and (wanted[item] or 0) > 0 and C_MerchantFrame.GetItemInfo(index)
        if info and info.isPurchasable and not info.hasExtendedCost and info.price > 0 then
            local stack = math.max(info.stackCount, 1) -- the price is for this many
            local lots = math.ceil(wanted[item] / stack)
            if info.numAvailable >= 0 then lots = math.min(lots, info.numAvailable) end
            local afford = math.floor((money - plan.cost) / info.price)
            if afford < lots then plan.short = true end
            lots = math.min(lots, afford)
            if lots > 0 then
                tinsert(plan, { index = index, item = item, amount = lots * stack, stack = stack })
                plan.cost = plan.cost + lots * info.price
            end
            wanted[item] = 0
        end
    end
    return plan
end

---------------------------------------------------------------- The button

local function Plan()
    if place == "trainer" then return PlanTraining() end
    if place == "vendor" then return PlanVendor() end
end

-- What the button says and lists. nil when there is nothing to buy here.
function ns.ShopState()
    local span = place and D.Begin("Professions", "ShopPlan")
    local plan = Plan()
    D.Finish(span, "Done")
    if not plan or (#plan == 0 and not plan.short) then return end
    if #plan == 0 then return "Not enough gold", {} end
    local lines = {}
    for _, entry in ipairs(plan) do
        tinsert(lines, entry.name or (entry.amount .. " " .. ns.ITEMS[entry.item]))
    end
    local what = place == "trainer" and ("Learn %d guide recipe%s"):format(#plan, #plan == 1 and "" or "s")
        or "Buy guide materials"
    return what .. ": " .. ns.Coins(plan.cost), lines, GetTime() >= lockedUntil
end

-- Returns the outcome of the press, for diagnostics.
local function Buy()
    if GetTime() < lockedUntil then
        D.Event("debug", "Professions", "BuyLocked")
        return "Locked"
    end
    local plan = Plan()
    if plan and plan.short then
        D.Event("info", "Professions", place == "trainer" and "TrainerShort" or "VendorShort")
    end
    if not plan or #plan == 0 then
        D.Event("debug", "Professions", "NothingToBuy")
        return "Nothing"
    end
    lockedUntil = GetTime() + WAIT
    if place == "trainer" then
        -- From the bottom up, so learning one does not move the others.
        table.sort(plan, function(a, b) return a.index > b.index end)
        for _, offer in ipairs(plan) do BuyTrainerService(offer.index) end
        D.Count("Professions", "TrainerBuyCalls", #plan)
        return "Bought"
    end
    local calls = 0
    for _, entry in ipairs(plan) do
        local most = math.max(GetMerchantItemMaxStack(entry.index) or 1, entry.stack)
        most = most - most % entry.stack
        while entry.amount > 0 do
            local amount = math.min(entry.amount, most)
            BuyMerchantItem(entry.index, amount)
            calls = calls + 1
            entry.amount = entry.amount - amount
        end
    end
    D.Count("Professions", "VendorBuyCalls", calls)
    return "Bought"
end

function ns.Buy()
    local span = D.Begin("Professions", "BuyPress")
    D.Finish(span, Buy())
end
