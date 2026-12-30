-- Stock up: a panel beside a vendor with the best food and drink they sell for your level. It
-- is there from the vendor's dialog on, before the shop opens, once you have seen their shop.
-- Nothing is bought, and no shop is opened, until a button is clicked.
local _, ns = ...
local UI = OlsenForever.UI
local D = OlsenForever.Diagnostics

local STACK = 20
local WIDTH, ROW, EDGE, GAP, BUTTON = 210, 88, 6, 4, 97
local WAIT = 1.5 -- seconds the buttons rest after a purchase, unless the bags change first
local MAX_RETRIES = 10
local SURFACE = { 13 / 255, 13 / 255, 15 / 255, 0.97 }
local WARN = { 1, 0.8, 0.35 }

local TIERS = { 1, 5, 15, 25, 35, 45 } -- the levels that bring better vendor food and drink
local TIER_OF = { [287964] = 45 } -- a Morning Glory Dew that asks for no level

-- The icons of two options in an NPC's dialog.
local SHOP_ICON, INN_ICON = 132060, 132052
local SHOP_WAIT = 3 -- seconds the shop gets to open after a click in the dialog

local isSecret = issecretvalue or function() return false end

local panel, openButton
local rows = {}
local place, vendorID -- "dialog" or "shop", and the NPC
local order -- a click in the dialog: what to buy once the shop is open
local queued, retries, lockedUntil = false, 0, 0
local panelShown = false -- only for diagnostics
local planned = 0 -- how many rows the panel shows
local Queue

-------------------------------------------------------------------------------
-- The vendor
-------------------------------------------------------------------------------
local function ReadVendorID()
    local guid = UnitGUID("npc")
    if not guid or isSecret(guid) then return nil end
    return tonumber((select(6, strsplit("-", guid))) or "")
end

local function DialogOption(icon)
    D.Count("SnackBar", "GossipOptionReads")
    for _, option in ipairs(C_GossipInfo.GetOptions() or {}) do
        for _, key in ipairs({ "icon", "overrideIconID" }) do
            if not isSecret(option[key]) and option[key] == icon then return option.gossipOptionID end
        end
    end
end

-- All food and drink in the open shop that sells for gold, whatever your level. The second
-- value is true when the game has not loaded the whole shop yet.
-- The last read is reused until the shop changes (MERCHANT_SHOW, UPDATE, CLOSED) or a purchase is
-- sent, and never while the shop was still loading. A click always reads fresh, to check the shop.
local shop
local function ReadShop(fresh)
    if shop and not fresh then
        D.Count("SnackBar", "MerchantReadReuses")
        return shop.sold, false
    end
    shop = nil
    local read = D.Begin("SnackBar", "ReadShop")
    local sold, count = {}, GetMerchantNumItems()
    D.Count("SnackBar", "MerchantSlots", count)
    local loading = count == 0
    for index = 1, count do
        local id = GetMerchantItemID(index)
        local info = id and C_MerchantFrame.GetItemInfo(index)
        if not info then
            loading = true
        elseif ns.IsFoodOrDrink(id) and info.isPurchasable and not info.hasExtendedCost
            and info.price > 0 and info.numAvailable ~= 0 then
            tinsert(sold, {
                index = index, id = id, price = info.price,
                lot = math.max(info.stackCount or 1, 1), left = info.numAvailable,
            })
        end
    end
    if not loading then shop = { sold = sold } end
    D.Finish(read, "Done")
    return sold, loading
end

-- What each vendor sold last time, per character, as prices depend on reputation.
local function Remembered()
    ns.picked.vendors = ns.picked.vendors or {}
    return ns.picked.vendors
end

local function Sold()
    if place == "dialog" then return Remembered()[vendorID] or {}, false end
    local sold, loading = ReadShop()
    if vendorID and not loading then Remembered()[vendorID] = sold end
    return sold, loading
end

-------------------------------------------------------------------------------
-- What to buy
-------------------------------------------------------------------------------
-- How many to buy when you have `have` and the vendor sells `lot` at a time: up to the next
-- multiple of 20, rounded down to whole lots. When less than one lot is missing, a full stack.
-- The second number is the same plus one more stack.
function ns.StockAmounts(have, lot)
    local stack = math.max(STACK - STACK % lot, lot)
    local missing = STACK - have % STACK
    local amount = missing - missing % lot
    if amount == 0 then amount = stack end
    return amount, amount + stack
end

local function UnitPrice(offer)
    return offer.price / offer.lot
end

local function BetterOffer(a, b, kind)
    if a.item[kind] ~= b.item[kind] then return a.item[kind] > b.item[kind] end
    if (a.have > 0) ~= (b.have > 0) then return a.have > 0 end
    if UnitPrice(a) ~= UnitPrice(b) then return UnitPrice(a) < UnitPrice(b) end
    return a.index < b.index
end

-- The plain food and drink this vendor sells that you can use now.
local function Offers()
    local offers = {}
    local sold, loading = Sold()
    for _, entry in ipairs(sold) do
        local item, wait = ns.Inspect(entry.id)
        loading = loading or wait or false
        if item then
            tinsert(offers, {
                index = entry.index, id = entry.id, price = entry.price, lot = entry.lot, left = entry.left,
                item = item, have = C_Item.GetItemCount(entry.id),
            })
        end
    end
    return offers, loading
end

local function Best(offers, kind)
    local best
    for _, offer in ipairs(offers) do
        if offer.item[kind] and (not best or BetterOffer(offer, best, kind)) then best = offer end
    end
    return best
end

-- True when a higher level step than this item's is already open to you.
local function IsOutgrown(id)
    local tier = 1
    for _, level in ipairs(TIERS) do
        if UnitLevel("player") >= level then tier = level end
    end
    return (TIER_OF[id] or select(5, C_Item.GetItemInfo(id)) or 1) < tier
end

-- The offers to show, food first.
local function Plan()
    local offers, loading = Offers()
    local plan = {}
    if #offers == 0 then return plan, loading end
    local carried, _, wait = ns.FindItems()
    for _, kind in ipairs({ "food", "drink" }) do
        local offer = Best(offers, kind)
        local own = ns.Choices(carried, kind)[1]
        if offer and not (own and own[kind] > offer.item[kind])
            and not (kind == "drink" and UnitPowerMax("player", 0) == 0)
            and not (plan[1] and plan[1].id == offer.id) then
            offer.weak = IsOutgrown(offer.id)
            tinsert(plan, offer)
        end
    end
    return plan, loading or wait
end

-------------------------------------------------------------------------------
-- Buying
-------------------------------------------------------------------------------
local function Rest()
    lockedUntil = GetTime() + WAIT
    for _, row in ipairs(rows) do
        row.topUp:SetEnabled(false)
        row.extra:SetEnabled(false)
    end
    C_Timer.After(WAIT, function()
        shop = nil -- the buttons wake up: read the shop as it is now
        Queue(0)
    end)
end

-- Buys only if the shop still has the item at the price the button showed.
-- `reuse` is for a read made a moment ago, in the same step.
local function BuyFromShop(id, price, lot, amount, reuse)
    local purchase = D.Begin("SnackBar", "Purchase")
    for _, entry in ipairs((ReadShop(not reuse))) do
        if entry.id == id and entry.price == price and entry.lot == lot
            and (entry.left < 0 or amount <= entry.left) then
            Rest()
            D.Event("info", "SnackBar", "Purchase", purchase, amount)
            local most = math.max(GetMerchantItemMaxStack(entry.index) or 1, lot)
            most = most - most % lot
            while amount > 0 do
                local now = math.min(amount, most)
                BuyMerchantItem(entry.index, now)
                amount = amount - now
            end
            shop = nil -- the shop is about to change
            D.Finish(purchase, "Sent")
            return true
        end
    end
    D.Event("warning", "SnackBar", "PurchaseRefused", purchase)
    Queue(0) -- shows what the shop has now
    D.Finish(purchase, "Refused")
    return false
end

local function OpenShop()
    local option = place == "dialog" and DialogOption(SHOP_ICON)
    if option then C_GossipInfo.SelectOption(option) end
    return option and true or false
end

-- Forgets a click made in the dialog.
local function DropOrder(outcome)
    if order then D.Finish(order.span, outcome) end
    order = nil
end

local function Buy(button)
    local offer, amount = button.offer, button.amount
    if not place or not offer or GetTime() < lockedUntil then return end
    if place == "shop" then return BuyFromShop(offer.id, offer.price, offer.lot, amount) end
    Rest()
    DropOrder("Replaced")
    order = {
        vendor = vendorID, id = offer.id, price = offer.price, lot = offer.lot, amount = amount,
        expires = GetTime() + SHOP_WAIT,
    }
    order.span = D.Begin("SnackBar", "StockOrder", nil, true)
    if not OpenShop() then DropOrder("NoOption") end
end

-- Carries out a click made in the dialog, now that the shop is open.
local function FillOrder()
    if not order or place ~= "shop" then return end
    if order.vendor ~= vendorID or GetTime() > order.expires then
        DropOrder("Expired")
        return
    end
    local _, loading = ReadShop(true)
    if loading then return end -- tried again when the shop has loaded
    local wanted = order
    order = nil
    local sent = BuyFromShop(wanted.id, wanted.price, wanted.lot, wanted.amount, true)
    D.Finish(wanted.span, sent and "Sent" or "Refused")
end

-------------------------------------------------------------------------------
-- The panel
-------------------------------------------------------------------------------
local function ShowTooltip(self)
    if not self.offer then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.offer.id)
    GameTooltip:Show()
end

local function CreateRow(i)
    local row = CreateFrame("Frame", nil, panel)
    row:SetHeight(ROW)
    row:SetPoint("TOPLEFT", EDGE, -EDGE - (i - 1) * ROW)
    row:SetPoint("TOPRIGHT", -EDGE, -EDGE - (i - 1) * ROW)
    row:EnableMouse(true)
    row:SetScript("OnEnter", ShowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("TOPLEFT", 2, -7)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.extra = UI.CreatePriceButton(row, BUTTON, 36, Buy)
    row.extra:SetPoint("BOTTOMRIGHT", 0, 6)
    row.topUp = UI.CreatePriceButton(row, BUTTON, 36, Buy)
    row.topUp:SetPoint("BOTTOMLEFT", 0, 6)

    local width = WIDTH - 2 * EDGE - 40 -- what the icon leaves
    local function Line(size, color, y)
        local text = UI.Text(row, size, color)
        text:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, y)
        text:SetWidth(width)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        return text
    end
    row.name = Line(12, UI.TEXT, 3)
    row.have = Line(11, UI.SOFT, -11)
    row.note = Line(11, WARN, -24)
    row.note:SetText("Better exists for your level")
    return row
end

local function FillButton(button, offer, amount)
    local price = amount / offer.lot * offer.price
    button.offer, button.amount = offer, amount
    button:Fill("Buy " .. amount, UI.Coins(price), GetTime() >= lockedUntil and GetMoney() >= price
        and (offer.left < 0 or amount <= offer.left))
end

local function FillRow(i, offer)
    rows[i] = rows[i] or CreateRow(i)
    local row = rows[i]
    row.offer = offer
    row.icon:SetTexture(C_Item.GetItemIconByID(offer.id))
    row.name:SetText((C_Item.GetItemInfo(offer.id)))
    row.have:SetText("You have " .. offer.have)
    row.note:SetShown(offer.weak)
    local amount, more = ns.StockAmounts(offer.have, offer.lot)
    FillButton(row.topUp, offer, amount)
    FillButton(row.extra, offer, more)
    row:Show()
end

-- Right of the window, or left of it when there is no room.
local function Place(host, height)
    panel:SetParent(host)
    panel:SetFrameStrata(host:GetFrameStrata())
    panel:SetFrameLevel(host:GetFrameLevel() + 5)
    panel:SetSize(WIDTH, height)
    panel:ClearAllPoints()
    local right = host:GetRight()
    local screen = UIParent:GetRight() * UIParent:GetEffectiveScale() / host:GetEffectiveScale()
    if right and right + GAP + WIDTH > screen then
        panel:SetPoint("TOPRIGHT", host, "TOPLEFT", -GAP, 0)
    else
        panel:SetPoint("TOPLEFT", host, "TOPRIGHT", GAP, 0)
    end
end

local function Create(host)
    panel = CreateFrame("Frame", "OlsenForeverSnackBarStock", host)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    UI.Box(panel, SURFACE)
    openButton = UI.CreateButton(panel, WIDTH - 2 * EDGE, "Stock up", OpenShop)
    openButton:SetPoint("TOPLEFT", EDGE, -EDGE)
end

-- The window to sit beside. In a dialog, only when it leads to a shop.
local function Host()
    if not ns.db.stock then return nil end
    if place == "shop" then return MerchantFrame end
    if place == "dialog" and vendorID and DialogOption(SHOP_ICON) then return GossipFrame end
end

local function HidePanel()
    if not panel then return end
    if panelShown then D.Event("debug", "SnackBar", "PanelHidden") end
    panelShown, planned = false, 0
    panel:Hide()
end

function ns.UpdateStock()
    local update = D.Begin("SnackBar", "StockUpdate")
    FillOrder()
    local host = Host()
    if not host then
        HidePanel()
        D.Finish(update, "NoHost")
        return
    end
    local planning = D.Begin("SnackBar", "StockPlan")
    local plan, loading = Plan()
    D.Finish(planning, "Done")
    -- An innkeeper whose shop you have not seen yet: one button that opens it.
    local isNew = place == "dialog" and not Remembered()[vendorID] and DialogOption(INN_ICON) ~= nil
    if #plan > 0 or isNew then
        if not panel then Create(host) end
        for i, offer in ipairs(plan) do FillRow(i, offer) end
        for i = #plan + 1, #rows do rows[i]:Hide() end
        planned = #plan
        openButton:SetShown(isNew)
        Place(host, (isNew and openButton:GetHeight() or #plan * ROW) + 2 * EDGE)
        if not panelShown then D.Event("debug", "SnackBar", "PanelShown") end
        panelShown = true
        panel:Show()
    else
        HidePanel()
    end
    if loading and retries < MAX_RETRIES then
        retries = retries + 1
        D.Event("debug", "SnackBar", "StockLoadRetry", update, retries)
        Queue(0.5)
    end
    D.Finish(update, "Done")
end

function Queue(delay)
    if queued then return end
    queued = true
    C_Timer.After(delay, function()
        queued = false
        ns.UpdateStock()
    end)
end

local function Enter(where)
    place, vendorID = where, ReadVendorID()
    retries, lockedUntil = 0, 0
    Queue(0)
end

local function Leave(where)
    if place ~= where then return end -- the shop can open before its dialog closes
    place = nil
    ns.UpdateStock()
end

local events = CreateFrame("Frame")
for _, name in ipairs({
    "GOSSIP_SHOW", "GOSSIP_CLOSED", "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED",
    "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "PLAYER_LEVEL_UP",
}) do
    events:RegisterEvent(name)
end
-- Money only changes what the buttons can afford, so the panel is not planned again.
local function RefreshAffordability()
    D.Count("SnackBar", "AffordRefreshes")
    for i = 1, planned do
        FillButton(rows[i].topUp, rows[i].topUp.offer, rows[i].topUp.amount)
        FillButton(rows[i].extra, rows[i].extra.offer, rows[i].extra.amount)
    end
end

events:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" or event == "MERCHANT_CLOSED" then
        shop = nil -- the next read sees the shop as it is now
    end
    if event == "PLAYER_MONEY" and place and panelShown and not queued and planned > 0 then
        return RefreshAffordability()
    end
    if event == "GOSSIP_SHOW" then
        DropOrder("Replaced")
        return Enter("dialog")
    elseif event == "MERCHANT_SHOW" then
        return Enter("shop")
    elseif event == "GOSSIP_CLOSED" then
        return Leave("dialog")
    elseif event == "MERCHANT_CLOSED" then
        DropOrder("Closed")
        return Leave("shop")
    end
    if not place then return end
    if event == "BAG_UPDATE_DELAYED" then lockedUntil = 0 end -- the purchase has arrived
    Queue(0.2) -- lets a burst of changes, or a level-up, settle
end)
