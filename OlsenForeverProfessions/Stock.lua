-- Step 0: everything a guide still needs, what you have, and what waits in the
-- mail. Also what the current step is short of.
local _, ns = ...

local ARRIVAL = 120 -- seconds a purchase may take to show up in the mailbox

---------------------------------------------------------------- Mail

local mailOpen, bags = false, {}
local allShown = false -- the mailbox shows its first mails only when it is very full

function ns.InMail(item)
    return ns.char.mail[item] or 0
end

function ns.AddToMail(item, amount)
    ns.char.mail[item] = math.max(ns.InMail(item) + amount, 0)
    ns.char.mailAt[item] = GetServerTime()
end

-- Can the mailbox be trusted for this item, or could a purchase still be on its way?
local function IsSettled(item)
    return allShown and GetServerTime() - (ns.char.mailAt[item] or 0) >= ARRIVAL
end

function ns.IsMailOpen()
    return mailOpen
end

function ns.ScanMail()
    if not mailOpen then return end
    local shown, total = GetInboxNumItems()
    allShown = (total or shown) <= shown
    local found = {}
    for i = 1, shown do
        local _, _, _, _, _, toPay = GetInboxHeaderInfo(i)
        if (toPay or 0) == 0 then
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local _, item, _, amount = GetInboxItem(i, slot)
                if item and ns.ITEMS[item] then found[item] = (found[item] or 0) + (amount or 0) end
            end
        end
    end
    for item in pairs(ns.ITEMS) do
        local amount = found[item] or 0
        if IsSettled(item) or amount > ns.InMail(item) then ns.char.mail[item] = amount end
    end
end

-- While the mailbox is open, what lands in the bags came out of it.
function ns.MailToBags()
    if not mailOpen then return end
    for item in pairs(ns.ITEMS) do
        local now = ns.Count(item)
        local taken = now - (bags[item] or now)
        if taken > 0 and not IsSettled(item) then
            ns.char.mail[item] = math.max(ns.InMail(item) - taken, 0)
        end
        bags[item] = now
    end
end

function ns.SetMailOpen(open)
    mailOpen, allShown = open, false
    for item in pairs(ns.ITEMS) do bags[item] = ns.Count(item) end
end

---------------------------------------------------------------- Whose is it

-- What the other profession still needs, once you have shopped for it: item = amount. Both
-- use the same bars and stones, and one must not live off the other's.
local function KeptForOther(guide)
    local first, second = GetProfessions()
    local kept = {}
    for _, other in ipairs(ns.ActiveGuides()) do
        local wanted = ns.Rank(other) or not (first and second)
        if other ~= guide and ns.char.stocked[other.key] and wanted then
            for _, material in ipairs(ns.Materials(other, ns.PlanRank(other), ns.Count)) do
                if not material.tool then kept[material.item] = material.need end
            end
        end
    end
    return kept
end

-- Adds to each material what this profession can count on: bags, mail, and kept (for the
-- other profession, already taken off).
local function AddOwned(guide, list)
    local kept = KeptForOther(guide)
    for _, entry in ipairs(list) do
        local bags, mail = ns.Count(entry.item), ns.InMail(entry.item)
        entry.kept = math.min(kept[entry.item] or 0, bags + mail)
        entry.mail = math.min(mail, bags + mail - entry.kept)
        entry.bags = bags + mail - entry.kept - entry.mail
        entry.vendor = ns.VENDOR[entry.item]
    end
    return list
end

---------------------------------------------------------------- The lists

-- Everything still needed: { item, need, bags, mail, short }. `short` is what to buy. It
-- stays 0 while you have the average amount, so a bit of bad luck does not reopen step 0.
function ns.ShoppingList(guide)
    local rank, average = ns.PlanRank(guide), {}
    for _, material in ipairs(ns.Materials(guide, rank, ns.Count)) do
        average[material.item] = material.need
    end
    local list = AddOwned(guide, ns.Materials(guide, rank, ns.Count, false, true))
    for _, entry in ipairs(list) do
        local total = entry.bags + entry.mail
        entry.short = total >= (average[entry.item] or 0) and 0 or entry.need - total
    end
    return list
end

-- The materials to show for the current step, or for all steps left.
function ns.StepMaterials(guide, all)
    return AddOwned(guide, ns.Materials(guide, ns.PlanRank(guide), ns.Count, not all))
end

local lastNeeds = {}

-- What the current step is short of: `buy` and `collect` (from the mail), both lists of
-- { item, amount, vendor, kept }. A craft takes the materials before it gives the skill
-- point, so while a batch runs the last answer stands.
function ns.StepNeeds(guide)
    if lastNeeds[guide] and ns.Crafting() then return lastNeeds[guide] end
    local needs = { buy = {}, collect = {} }
    for _, entry in ipairs(ns.StepMaterials(guide)) do
        local short, inBags = entry.need - entry.bags - entry.mail, ns.Count(entry.item)
        if short > 0 then
            tinsert(needs.buy, { item = entry.item, amount = short, vendor = entry.vendor, kept = entry.kept > 0 })
        end
        if inBags < entry.need and ns.InMail(entry.item) > 0 then
            tinsert(needs.collect, { item = entry.item, amount = math.min(entry.need - inBags, ns.InMail(entry.item)) })
        end
    end
    lastNeeds[guide] = needs
    return needs
end

-- Auctionator's price from your last scan, if you use it.
function ns.ScanPrice(item)
    if not (Auctionator and Auctionator.API and Auctionator.API.v1) then return end
    return Auctionator.API.v1.GetAuctionPriceByItemID("Olsen Forever", item)
end

-- How many things are left to buy, about what the auction part costs, and the first vendor to
-- visit (its name in ns.PLACES).
function ns.StockLeft(guide, list)
    local left = { auction = 0, skipped = 0, vendor = 0, cost = 0 }
    for _, entry in ipairs(list) do
        if entry.short > 0 then
            local where = entry.vendor and "vendor" or ns.IsSkipped(guide, entry.item) and "skipped" or "auction"
            left[where] = left[where] + 1
            left.seller = left.seller or entry.vendor
            if where == "auction" then left.cost = left.cost + entry.short * (ns.ScanPrice(entry.item) or 0) end
        end
    end
    return left
end
