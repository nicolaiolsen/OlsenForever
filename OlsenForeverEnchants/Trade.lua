-- A panel beside the trade window for the tracked enchant. In the first trade it puts in the
-- materials, in the next one your weapon. Nothing goes in without a click, and accepting the
-- trade is always up to you.
local _, ns = ...
local UI = OlsenForever.UI
local D = OlsenForever.Diagnostics

local WIDTH, EDGE, GAP = 210, 8, 4
local MAT, WEAPON, MOST = 26, 38, 8 -- row heights, and how many weapons are listed
local SLOTS, ENCHANT_SLOT = 6, 7 -- the slots that change hands, and the one that does not
local HANDS = { 16, 17 }
local TICK, PATIENCE, TRIES = 0.2, 1.5, 3 -- seconds between looks, seconds a move gets, and tries
local FITS = { twohand = 1378, melee = 189939 } -- the weapon types the enchants ask for, as the game stores them
local SURFACE = { 13 / 255, 13 / 255, 15 / 255, 0.97 }
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }

local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "

local isSecret = issecretvalue or function() return false end

local isOpen = false
local panel
local matRows, weaponRows = {}, {}
local job -- the moves going on after a click; one at a time
local note -- what went wrong
local shown -- the enchant and step the panel was last filled for
local agreed -- { key, amounts, enchanted }: what was in the window when someone last accepted
local takenOff -- { hand, id }: a weapon that had to go through the bags

local function ItemID(link)
    return link and not isSecret(link) and tonumber(link:match("item:(%d+)")) or nil
end

---------------------------------------------------------------- What is where

-- fn(bag, slot, info) for each filled bag slot, until it returns something.
local function EachItem(fn)
    D.Count("Enchants", "BagScans")
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local found = info and fn(bag, slot, info)
            if found then return found end
        end
    end
end

-- An empty slot in a bag that takes anything.
local function FreeBagSlot()
    D.Count("Enchants", "FreeSlotScans")
    for bag = 0, NUM_BAG_SLOTS do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if (free or 0) > 0 and (family or 0) == 0 then
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
            end
        end
    end
end

local function InBags(item)
    D.Count("Enchants", "ItemCountCalls")
    return C_Item.GetItemCount(item) or 0
end

local function InTrade(item)
    local amount = 0
    for slot = 1, SLOTS do
        if ItemID(GetTradePlayerItemLink(slot)) == item then
            amount = amount + (select(3, GetTradePlayerItemInfo(slot)) or 0)
        end
    end
    return amount
end

local function FreeTradeSlot()
    for slot = 1, SLOTS do
        if not GetTradePlayerItemLink(slot) then return slot end
    end
end

-- The stack to use when `left` more are needed: one of just that size, or else the smallest that
-- is larger, or else the largest. That takes the fewest trade slots. Items already in the trade
-- are locked, so they don't count.
local function ChooseStack(item, left)
    local exact, larger, smaller
    EachItem(function(bag, slot, info)
        if info.itemID ~= item or info.isLocked then return end
        local stack = { bag = bag, slot = slot, item = item, count = info.stackCount }
        if stack.count == left then
            exact = exact or stack
        elseif stack.count > left then
            if not larger or stack.count < larger.count then larger = stack end
        elseif not smaller or stack.count > smaller.count then
            smaller = stack
        end
    end)
    return exact or larger or smaller
end

-- The weapons the enchant fits, worn ones first, then the best in your bags.
local function Weapons(enchant)
    local worn, bagged = {}, {}
    local infoCalls = 0
    local function Add(list, link, weapon)
        local id = ItemID(link)
        if not id then return end
        infoCalls = infoCalls + 1
        local _, _, _, _, icon, class, subclass = C_Item.GetItemInfoInstant(id)
        if class ~= 2 or bit.band(FITS[enchant.fits], bit.lshift(1, subclass)) == 0 then return end
        weapon.id, weapon.link, weapon.icon = id, link, icon
        infoCalls = infoCalls + 1
        weapon.level = C_Item.GetDetailedItemLevelInfo(link) or 0
        weapon.isEnchanted = (tonumber(link:match("item:%d+:(%d+)")) or 0) > 0
        weapon.isIn = weapon.isLocked and ItemID(GetTradePlayerItemLink(ENCHANT_SLOT)) == id or false
        tinsert(list, weapon)
    end
    for _, hand in ipairs(HANDS) do
        Add(worn, GetInventoryItemLink("player", hand), { hand = hand, isLocked = IsInventoryItemLocked(hand) })
    end
    EachItem(function(bag, slot, info)
        Add(bagged, info.hyperlink, { bag = bag, slot = slot, isLocked = info.isLocked })
    end)
    table.sort(bagged, function(a, b)
        if a.isIn ~= b.isIn then return a.isIn end
        if a.level ~= b.level then return a.level > b.level end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    for _, weapon in ipairs(bagged) do tinsert(worn, weapon) end
    D.Count("Enchants", "ItemInfoCalls", infoCalls)
    return worn
end

---------------------------------------------------------------- Moving things

-- Ends the diagnostics wait of the current job; call it before the job is cleared.
local function EndJob(outcome)
    if job then D.Finish(job.span, outcome) end
end

local function Stop(why)
    if job then ClearCursor() end
    EndJob(why and "Failed" or "Done")
    job, note = nil, why
    ns.UpdateTrade()
end

-- Starts a new job if one can start now.
local function Start(name)
    if job or not isOpen then return false end
    note = nil
    if InCombatLockdown() then
        note = "Not while you are in combat."
        D.Event("debug", "Enchants", "CombatRefused")
    elseif GetCursorInfo() then
        note = "Put down what you are holding first."
        D.Event("debug", "Enchants", "CursorRefused")
    else
        job = { fails = 0, span = D.Begin("Enchants", name, nil, true) }
    end
    ns.UpdateTrade()
    return job ~= nil
end

-- The game answers a move a little later. Goes on when isDone() holds, or gives up on the move.
local function Await(isDone, onDone, onFail)
    local mine, deadline = job, GetTime() + PATIENCE
    local function Look()
        if job ~= mine then return end
        if InCombatLockdown() then return Stop("Stopped, as you are in combat.") end
        if isDone() then
            onDone()
        elseif GetTime() >= deadline then
            D.Event("warning", "Enchants", "MoveTimeout", mine.span)
            onFail()
        else
            C_Timer.After(TICK, Look)
        end
    end
    C_Timer.After(TICK, Look)
end

-- Puts what is on the cursor into a trade slot.
local function Drop(slot)
    if GetCursorInfo() == "item" then ClickTradeButton(slot) end
    ClearCursor()
end

local NextMaterial

local function Retry()
    ClearCursor()
    job.fails = job.fails + 1
    D.Event("debug", "Enchants", "MoveRetry", job.span, job.fails)
    if job.fails >= TRIES then
        D.Event("warning", "Enchants", "MoveGaveUp", job.span)
        return Stop("The game did not take it. Put in the rest by hand.")
    end
    NextMaterial()
end

local function PlaceStack(stack)
    local slot, before = FreeTradeSlot(), InTrade(stack.item)
    if not slot then
        D.Event("warning", "Enchants", "TradeFull", job and job.span)
        return Stop("The trade window is full. Merge your stacks first.")
    end
    C_Container.PickupContainerItem(stack.bag, stack.slot)
    Drop(slot)
    Await(function() return InTrade(stack.item) > before end, NextMaterial, Retry)
end

-- Only whole stacks fit in a trade, so the right amount first becomes a stack of its own.
local function SplitStack(stack, amount)
    local bag, slot = FreeBagSlot()
    if not bag then
        D.Event("warning", "Enchants", "NoBagSlot", job and job.span)
        return Stop("Splitting a stack needs a free bag slot.")
    end
    D.Event("debug", "Enchants", "SplitStack", job and job.span)
    C_Container.SplitContainerItem(stack.bag, stack.slot, amount)
    if GetCursorInfo() == "item" then C_Container.PickupContainerItem(bag, slot) end
    Await(function()
        local info = C_Container.GetContainerItemInfo(bag, slot)
        return info and info.itemID == stack.item and info.stackCount == amount and not info.isLocked
    end, NextMaterial, Retry)
end

-- Makes the next move, looking at the window afresh each time.
local function MoveMaterial()
    local enchant = ns.Pinned()
    if not enchant then return Stop() end
    for _, mat in ipairs(enchant.mats) do
        local inside = InTrade(mat.item)
        local left = math.min(ns.StillToGive(enchant, mat), InBags(mat.item)) - inside
        if left > 0 then
            local stack = ChooseStack(mat.item, left)
            if not stack then -- still locked by the last move
                return Await(function() return ChooseStack(mat.item, left) ~= nil end, NextMaterial, Retry)
            elseif stack.count > left then
                return SplitStack(stack, left)
            end
            return PlaceStack(stack)
        end
    end
    Stop()
end

function NextMaterial()
    local span = D.Begin("Enchants", "NextMove")
    MoveMaterial()
    D.Finish(span, "Done")
end

local function PutInMaterials()
    if Start("PutInMaterials") then NextMaterial() end
end

local function IsWeaponIn(weapon)
    return ItemID(GetTradePlayerItemLink(ENCHANT_SLOT)) == weapon.id
end

local function WeaponFailed()
    D.Event("warning", "Enchants", "WeaponFailed", job and job.span)
    Stop("The game did not take it. Drag it to the bottom slot yourself.")
end

local function PlaceFromBag(weapon)
    if ItemID(C_Container.GetContainerItemLink(weapon.bag, weapon.slot)) ~= weapon.id then return Stop("Your bags changed. Try again.") end
    C_Container.PickupContainerItem(weapon.bag, weapon.slot)
    Drop(ENCHANT_SLOT)
    Await(function() return IsWeaponIn(weapon) end, Stop, WeaponFailed)
end

-- For when a worn weapon does not go straight into the trade.
local function PlaceThroughBags(weapon)
    ClearCursor()
    local bag, slot = FreeBagSlot()
    if not bag then
        D.Event("warning", "Enchants", "NoBagSlot", job and job.span)
        return Stop("Taking it off needs a free bag slot.")
    end
    D.Event("debug", "Enchants", "ThroughBags", job and job.span)
    PickupInventoryItem(weapon.hand)
    if GetCursorInfo() == "item" then C_Container.PickupContainerItem(bag, slot) end
    Await(function()
        local info = C_Container.GetContainerItemInfo(bag, slot)
        return info and info.itemID == weapon.id and not info.isLocked
    end, function()
        takenOff = { hand = weapon.hand, id = weapon.id }
        weapon.bag, weapon.slot = bag, slot
        PlaceFromBag(weapon)
    end, WeaponFailed)
end

local function PlaceWorn(weapon)
    if ItemID(GetInventoryItemLink("player", weapon.hand)) ~= weapon.id then return Stop("Your weapons changed. Try again.") end
    PickupInventoryItem(weapon.hand)
    Drop(ENCHANT_SLOT)
    Await(function() return IsWeaponIn(weapon) end, Stop, function() PlaceThroughBags(weapon) end)
end

local function PutInWeapon(weapon)
    if weapon.isIn or not Start("PutInWeapon") then return end
    local function Place()
        if weapon.hand then PlaceWorn(weapon) else PlaceFromBag(weapon) end
    end
    if not GetTradePlayerItemLink(ENCHANT_SLOT) then return Place() end
    ClickTradeButton(ENCHANT_SLOT, true) -- takes out the one that is there
    ClearCursor()
    Await(function() return not GetTradePlayerItemLink(ENCHANT_SLOT) end, Place, WeaponFailed)
end

---------------------------------------------------------------- Putting a weapon back on

local again

local function CreateAgain()
    again = CreateFrame("Frame", "OlsenForeverEnchantsEquip", UIParent)
    again:SetSize(286, 44)
    again:SetPoint("CENTER", 0, 160)
    again:SetFrameStrata("DIALOG")
    again:EnableMouse(true)
    UI.Box(again, SURFACE)
    again.button = UI.CreateButton(again, 236, "", function()
        if InCombatLockdown() or GetCursorInfo() then return end
        local weapon = takenOff
        local found = EachItem(function(bag, slot, info)
            if info.itemID == weapon.id and not info.isLocked then return { bag, slot } end
        end)
        if found then
            C_Container.PickupContainerItem(found[1], found[2])
            PickupInventoryItem(weapon.hand)
        end
        takenOff = nil
        again:Hide()
    end)
    again.button:SetPoint("LEFT", 8, 0)
    again.button:SetHeight(28)
    again.close = UI.CreateButton(again, 28, "x", function()
        takenOff = nil
        again:Hide()
    end)
    again.close:SetHeight(28)
    again.close:SetPoint("RIGHT", -8, 0)
end

-- Offers it once the trade is over, unless you are wearing it already.
local function OfferAgain()
    if takenOff and GetInventoryItemID("player", takenOff.hand) == takenOff.id then takenOff = nil end
    if not takenOff or isOpen then
        if again then again:Hide() end
        return
    end
    if not again then CreateAgain() end
    again.button.label:SetText("Equip " .. (C_Item.GetItemNameByID(takenOff.id) or "your weapon") .. " again")
    again:Show()
    D.Event("debug", "Enchants", "WeaponOffered")
end

---------------------------------------------------------------- The panel

local function Paint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

local function Line(parent, size, color)
    local text = UI.Text(parent, size, color)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function AddIcon(row, size)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(size, size)
    row.icon:SetPoint("LEFT", 3, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

local function HideTooltip()
    GameTooltip:Hide()
end

local function CreateMat()
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(WIDTH - 2 * EDGE, MAT)
    AddIcon(row, 20)
    row.count = UI.Text(row, 11, UI.TEXT)
    row.count:SetPoint("RIGHT", -2, 0)
    row.name = Line(row, 11, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", HideTooltip)
    return row
end

local function CreateWeapon()
    local row = UI.CreateButton(panel, WIDTH - 2 * EDGE, "", function(self) PutInWeapon(self.weapon) end)
    row:SetHeight(WEAPON - 4)
    AddIcon(row, 26)
    row.name = Line(row, 12, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 7)
    row.name:SetPoint("RIGHT", -4, 7)
    row.where = Line(row, 11, UI.SOFT)
    row.where:SetPoint("LEFT", row.icon, "RIGHT", 6, -7)
    row.where:SetPoint("RIGHT", -4, -7)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.weapon.link)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", HideTooltip)
    return row
end

local function Create()
    UI.UseAccent()
    panel = CreateFrame("Frame", "OlsenForeverEnchantsTrade", TradeFrame)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    UI.Box(panel, SURFACE)
    panel.title = Line(panel, 14, UI.ACCENT)
    panel.step = Line(panel, 11, UI.SOFT)
    panel.tip = Line(panel, 12, UI.TEXT)
    panel.note = UI.Text(panel, 11, WARN)
    panel.note:SetJustifyH("LEFT")
    panel.note:SetWidth(WIDTH - 2 * EDGE)
    panel.put = UI.CreateButton(panel, WIDTH - 2 * EDGE, "", PutInMaterials)
    panel.put:SetHeight(30)
    panel.switch = UI.CreateButton(panel, WIDTH - 2 * EDGE, "", function()
        local enchant = ns.Pinned()
        if enchant and not job then
            note = nil
            ns.SetStep(enchant, ns.IsWeaponStep(enchant) and 2 or 3)
        end
    end)
end

local function FillMat(row, enchant, mat)
    row.item = mat.item
    row.icon:SetTexture(C_Item.GetItemIconByID(mat.item))
    row.name:SetText(mat.name)
    if mat.theirs then
        row.count:SetText("theirs")
        Paint(row.count, WARN)
        return
    end
    local need, have, inside = ns.StillToGive(enchant, mat), InBags(mat.item), InTrade(mat.item)
    if need == 0 then
        row.count:SetText("given")
    else -- how many are in the window, whoever put them there
        row.count:SetText((inside >= need and CHECK or "") .. inside .. "/" .. need)
    end
    Paint(row.count, inside >= need and GOOD or have < need and LOW or UI.TEXT)
end

local function FillWeapon(row, weapon)
    row.weapon = weapon
    row.icon:SetTexture(weapon.icon)
    row.name:SetText(C_Item.GetItemNameByID(weapon.link) or "...")
    local color = { C_Item.GetItemQualityColor(C_Item.GetItemQualityByID(weapon.link) or 1) }
    Paint(row.name, color)
    row.where:SetText(weapon.isIn and "In the trade"
        or (weapon.hand and "Worn" or "In your bags") .. (weapon.isEnchanted and ", has an enchant" or ""))
    Paint(row.where, weapon.isIn and GOOD or weapon.isEnchanted and WARN or UI.SOFT)
    row:SetEnabled(not job and not weapon.isIn)
end

-- Puts the parts below each other, hides the others and returns the height they take. What stays
-- is never hidden on the way, as that would lose a click on it.
local function Layout(parts)
    local y, used = EDGE, {}
    for _, part in ipairs(parts) do
        local region, height = part[1], part[2]
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", panel, "TOPLEFT", EDGE, -y)
        region:Show()
        used[region] = true
        y = y + height
    end
    for _, group in ipairs({ matRows, weaponRows, { panel.put, panel.tip, panel.note } }) do
        for _, region in ipairs(group) do
            if not used[region] then region:Hide() end
        end
    end
    return y + EDGE
end

-- Returns whether there is something to put in, and whether something is missing.
local function LookAtMaterials(enchant)
    local canPut, isShort = false, false
    for _, mat in ipairs(enchant.mats) do
        local need, have = ns.StillToGive(enchant, mat), InBags(mat.item)
        if math.min(need, have) > InTrade(mat.item) then canPut = true end
        if have < need then isShort = true end
    end
    return canPut, isShort
end

-- Only as text: the game lets no addon put gold in a trade.
local function AddTip(enchant, parts)
    local tip = ns.Tip(enchant)
    if tip then
        panel.tip:SetText("Suggested tip: " .. UI.Coins(tip))
        tinsert(parts, { panel.tip, 22 })
    end
end

local function MaterialParts(enchant, parts)
    for i, mat in ipairs(enchant.mats) do
        matRows[i] = matRows[i] or CreateMat()
        FillMat(matRows[i], enchant, mat)
        tinsert(parts, { matRows[i], MAT })
    end
    local canPut, isShort = LookAtMaterials(enchant)
    panel.put.label:SetText(job and "Putting them in..." or canPut and (isShort and "Put in what you have" or "Put in the materials")
        or isShort and "You don't have them yet" or "All in, accept when ready")
    panel.put:SetEnabled(canPut and not job)
    panel.put.label:SetAlpha(canPut and not job and 1 or 0.5)
    tinsert(parts, { panel.put, 36 })
    AddTip(enchant, parts)
    panel.switch.label:SetText("Materials handed over")
end

local function WeaponParts(enchant, parts)
    local scan = D.Begin("Enchants", "WeaponScan")
    local weapons = Weapons(enchant)
    D.Finish(scan, "Done")
    for i = 1, math.min(#weapons, MOST) do
        weaponRows[i] = weaponRows[i] or CreateWeapon()
        FillWeapon(weaponRows[i], weapons[i])
        tinsert(parts, { weaponRows[i], WEAPON })
    end
    AddTip(enchant, parts)
    panel.switch.label:SetText("Back to the materials")
    return #weapons == 0 and "You have no weapon that this fits." or nil
end

-- Right of the trade window, or left of it when there is no room.
local function Place(height)
    panel:SetSize(WIDTH, height)
    panel:SetFrameLevel(TradeFrame:GetFrameLevel() + 5)
    panel:ClearAllPoints()
    local right = TradeFrame:GetRight()
    local screen = UIParent:GetRight() * UIParent:GetEffectiveScale() / TradeFrame:GetEffectiveScale()
    if right and right + GAP + WIDTH > screen then
        panel:SetPoint("TOPRIGHT", TradeFrame, "TOPLEFT", -GAP, 0)
    else
        panel:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", GAP, 0)
    end
end

-- What was going on for another step ends when you leave it.
local function LeaveStep(now)
    if now == shown then return end
    if job then ClearCursor() end
    EndJob("StepLeft")
    shown, job, note = now, nil, nil
end

-- While you are still buying there is nothing to trade, so the panel stays away.
function ns.UpdateTrade()
    local enchant = isOpen and ns.char.panel and ns.Pinned()
    if enchant then ns.CheckBags(enchant) end
    LeaveStep(enchant and enchant.key .. ns.Step(enchant) or nil)
    if not enchant or ns.Step(enchant) == 1 then
        if panel then panel:Hide() end
        return
    end
    local span = D.Begin("Enchants", "UpdateTrade")
    if not panel then Create() end
    local isWeapon = ns.IsWeaponStep(enchant)
    panel.title:SetText(enchant.label)
    local step = ns.Step(enchant)
    panel.step:SetText(step .. ". " .. ns.STEPS[step]) -- as in the tracking window
    local parts = { { panel.title, 20 }, { panel.step, 20 } }
    local remark
    if isWeapon then
        remark = WeaponParts(enchant, parts)
    else
        local materials = D.Begin("Enchants", "MaterialPanel")
        MaterialParts(enchant, parts)
        D.Finish(materials, "Done")
    end
    remark = note or remark
    if remark then
        panel.note:SetText(remark)
        tinsert(parts, { panel.note, panel.note:GetStringHeight() + 8 })
    end
    tinsert(parts, { panel.switch, 24 })
    Place(Layout(parts))
    panel:Show()
    D.Finish(span, "Done")
end

---------------------------------------------------------------- How the trade goes

-- Does the enchant fit this item: a weapon of a type it asks for?
local function FitsEnchant(enchant, id)
    local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(id)
    return class == 2 and subclass ~= nil and bit.band(FITS[enchant.fits], bit.lshift(1, subclass)) ~= 0
end

-- Is the item in the weapon slot enchanted, and is it one this enchant is for? An unreadable item
-- or another kind of item (a bracer, say) never ends the tracking.
local function IsEnchanted(enchant)
    local enchantment = select(5, GetTradePlayerItemInfo(ENCHANT_SLOT)) -- what the other side is putting on it
    if enchantment == nil or (not isSecret(enchantment) and enchantment == "") then return false end
    local id = ItemID(GetTradePlayerItemLink(ENCHANT_SLOT))
    if not id then
        D.Event("debug", "Enchants", "EnchantedItemUnreadable")
        return false
    end
    if not FitsEnchant(enchant, id) then
        D.Event("debug", "Enchants", "EnchantedOtherItem", nil, id)
        return false
    end
    return true
end

-- A change takes back both sides' accept, so this is what the trade ends with.
local function Remember()
    local enchant = ns.Pinned()
    agreed = nil
    if not enchant then return end
    local amounts = {}
    for _, mat in ipairs(enchant.mats) do amounts[mat.item] = InTrade(mat.item) end
    agreed = { key = enchant.key, amounts = amounts, enchanted = IsEnchanted(enchant) }
    D.Event("debug", "Enchants", "TradeAccepted")
end

local function Completed()
    local trade, enchant = agreed, ns.Pinned()
    agreed = nil
    if not trade or not enchant or enchant.key ~= trade.key then return end
    local span = D.Begin("Enchants", "TradeCompleted")
    if trade.enchanted then
        D.Event("info", "Enchants", "WeaponEnchanted")
        print(("Olsen Forever: your weapon is enchanted, so %s is no longer tracked."):format(enchant.label))
        ns.Unpin()
    elseif ns.Give(enchant, trade.amounts) then
        D.Event("info", "Enchants", "MaterialsHandedOver")
        print(("Olsen Forever: the materials for %s are handed over. Trade again to choose your weapon."):format(enchant.label))
    end
    D.Finish(span, "Done")
end

local queued = false
local function Queue() -- lets a burst of changes settle
    if queued or not isOpen then return end
    queued = true
    C_Timer.After(0.1, function()
        queued = false
        ns.UpdateTrade()
    end)
end

local events = CreateFrame("Frame")
for _, name in ipairs({
    "TRADE_SHOW", "TRADE_CLOSED", "TRADE_UPDATE", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE",
    "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED",
}) do
    events:RegisterEvent(name)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UI_INFO_MESSAGE" then -- comes just after the window closed
        local _, message = ...
        if not isSecret(message) and message == ERR_TRADE_COMPLETE then Completed() end
        return
    elseif event == "TRADE_SHOW" then
        isOpen, note, agreed = true, nil, nil
        D.Event("debug", "Enchants", "TradeOpened")
        OfferAgain()
    elseif event == "TRADE_CLOSED" then
        D.Event("debug", "Enchants", "TradeClosed")
        EndJob("TradeClosed")
        isOpen, job, note = false, nil, nil
        ns.UpdateTrade()
        OfferAgain()
        return
    elseif event == "TRADE_ACCEPT_UPDATE" then
        local mine, theirs = ...
        if mine == 1 or theirs == 1 then Remember() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" and takenOff then
        OfferAgain()
    end
    Queue()
end)
