-- The Armor kits view: every armor kit, by level. A price is looked up only when you press its
-- row's button, and each click after that buys one. IDs from Wowhead's Forever database, levels
-- from the auction house.
local _, ns = ...
local UI, Auction = OlsenForever.UI, OlsenForever.Auction

local ROW, ICON, BUY = 44, 32, 80

ns.KITS = {
    { 2304, 1, "Light Armor Kit" }, { 2313, 5, "Medium Armor Kit" },
    { 252436, 15, "Mystic Medium Armor Kit" }, { 252437, 15, "Forceful Medium Armor Kit" },
    { 4265, 20, "Heavy Armor Kit" },
    { 252452, 30, "Mystic Heavy Armor Kit" }, { 252453, 30, "Forceful Heavy Armor Kit" },
    { 8173, 30, "Thick Armor Kit" },
    { 252462, 40, "Mystic Thick Armor Kit" }, { 252463, 40, "Forceful Thick Armor Kit" },
    { 15564, 40, "Rugged Armor Kit" },
    { 252487, 50, "Mystic Rugged Armor Kit" }, { 252488, 50, "Forceful Rugged Armor Kit" },
    { 279258, 60, "Wild Leather Armor Kit" },
}

local names = {}
for _, kit in ipairs(ns.KITS) do names[kit[1]] = kit[3] end
OlsenForever.TrackItems(names)

-- The entries Auction.Update needs: only the price of one, and never bought by another button.
function ns.KitList()
    local list = {}
    for _, kit in ipairs(ns.KITS) do tinsert(list, { item = kit[1], short = 0, one = true, extra = true }) end
    return list
end

local function Press(row)
    local client = ns.client
    local _, price = Auction.OneState(client, row.item)
    if price then
        Auction.Press(client, "gear", row.item, true)
    else
        Auction.CheckItem(client, row.item)
    end
    ns.Refresh()
end

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW)
    local line = row:CreateTexture(nil, "BACKGROUND")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.07)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.buy = UI.CreatePriceButton(row, BUY, ROW - 8, function() Press(row) end)
    row.buy:SetPoint("RIGHT")
    row.name = UI.Text(row, 13, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 8)
    row.name:SetPoint("RIGHT", row.buy, "LEFT", -8, 8)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.level = UI.Text(row, 11, UI.SOFT)
    row.level:SetPoint("LEFT", row.icon, "RIGHT", 8, -8)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function FillBuy(row)
    local client = ns.client
    local usable, price, high, agreed, none, pending = Auction.OneState(client, row.item)
    if pending then
        row.buy:Fill("Check mail", "", false)
    elseif Auction.IsLookingUp(row.item) then
        row.buy:Fill("...", "", false)
    elseif price then
        row.buy:Fill(agreed and "Sure?" or "Buy 1", UI.Coins(price), usable, high)
    else
        -- Not looked up yet, none for sale, or the price expired: press to look again.
        row.buy:Fill(none and "None" or "Check price", none and "Check again" or "",
            not Auction.Busy() and Auction.IsOpen())
    end
end

-- Fills a column of the page with the kits, in place of its gear rows.
function ns.FillKits(column)
    local width = column:GetWidth()
    column.sheet:SetWidth(width)
    for _, header in ipairs(column.headers) do header:Hide() end
    for _, row in ipairs(column.rows) do row:Hide() end
    column.empty:SetText("")
    column.kits = column.kits or {}
    local y = 0
    for i, kit in ipairs(ns.KITS) do
        column.kits[i] = column.kits[i] or CreateRow(column.sheet)
        local row = column.kits[i]
        row.item = kit[1]
        row.icon:SetTexture(C_Item.GetItemIconByID(kit[1]) or 134400)
        row.name:SetText(kit[3])
        row.level:SetText("Level " .. kit[2])
        FillBuy(row)
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetWidth(width)
        row:Show()
        y = y + ROW
    end
    column.content = y
    column.sheet:SetHeight(y)
    column:Scroll(column.offset)
end
