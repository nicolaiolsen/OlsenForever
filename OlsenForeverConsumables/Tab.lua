-- The tab in the auction house: what to have now on the left, what comes up on the right, and
-- the buttons that buy: one per item, and one that goes down the list.
local _, ns = ...
local UI, Auction = OlsenForever.UI, OlsenForever.Auction

local PAD, ROW, HEADER = 16, 20, 22
local BUY = 92 -- width of a row's buy button
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }
local KEY = "consumables" -- what was skipped is kept under this

local client = { name = "the Consumables tab", buyText = "Buy all: %d %s, %s" }
local tab
local rows, headers = {}, {}

local function Paint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

---------------------------------------------------------------- Parts

-- A small minus or plus that changes how many of the row's item to keep.
local function Stepper(row, sign, change)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(16, ROW)
    UI.HoverWash(button)
    local caption = UI.Text(button, 13, UI.SOFT)
    caption:SetPoint("CENTER")
    caption:SetText(sign)
    button:SetScript("OnClick", function()
        ns.ChangeAmount(row.item, change)
        ns.Refresh()
    end)
    return button
end

local function ItemRow(i)
    if rows[i] then return rows[i] end
    local row = CreateFrame("Frame", nil, tab)
    row:SetHeight(ROW)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = UI.Text(row, 12, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.buy = UI.CreateButton(row, BUY, "", function()
        Auction.Press(client, KEY, row.item)
        ns.Refresh()
    end)
    row.buy:SetHeight(ROW - 2)
    row.buy:SetPoint("RIGHT")
    row.mail = UI.Text(row, 12, UI.SOFT) -- in the button's place when nothing is missing
    row.mail:SetPoint("RIGHT", -4, 0)
    local plus = Stepper(row, "+", 1)
    plus:SetPoint("RIGHT", -BUY - 4, 0)
    local minus = Stepper(row, "-", -1)
    minus:SetPoint("RIGHT", plus, "LEFT")
    row.count = UI.Text(row, 12, UI.TEXT)
    row.count:SetPoint("RIGHT", minus, "LEFT", -6, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
    return row
end

local function Header(i)
    headers[i] = headers[i] or UI.Text(tab, 12, UI.ACCENT)
    return headers[i]
end

-- Auctionator calls this once, when it makes the tab.
function OlsenForeverConsumables_OnTabLoad(frame)
    tab = frame
    UI.UseAccent()
    tab.buy = UI.CreateButton(tab, 380, "", function()
        Auction.Press(client, KEY)
        ns.Refresh()
    end)
    tab.buy:SetHeight(32)
    tab.buy:SetPoint("BOTTOMLEFT", PAD, 12)
    tab.skip = UI.CreateButton(tab, 90, "Skip", function()
        Auction.Skip(client, KEY)
        ns.Refresh()
    end)
    tab.skip:SetHeight(32)
    tab.skip:SetPoint("LEFT", tab.buy, "RIGHT", 6, 0)
    tab.note = UI.Text(tab, 12, WARN)
    tab.note:SetPoint("LEFT", tab.skip, "RIGHT", 12, 0)
    tab.note:SetPoint("RIGHT", tab, "BOTTOMRIGHT", -PAD, 28) -- the middle of the buttons
    tab.note:SetJustifyH("LEFT")

    tab:HookScript("OnShow", function()
        Auction.Claim(client)
        ns.Refresh()
    end)
    tab:HookScript("OnHide", function() Auction.Release(client) end)
    tab:HookScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) + elapsed
        if self.wait >= 0.5 then ns.Refresh() end
    end)
end

---------------------------------------------------------------- Filling it in

-- What the missing amount costs, on the row's button.
local function FillBuy(row, entry)
    local text, usable, high = Auction.ItemState(client, entry.item)
    row.buy:SetShown(text ~= nil)
    row.mail:SetText(not text and entry.mail > 0 and entry.mail .. " in mail" or "")
    if not text then return end
    row.buy.label:SetText(text)
    Paint(row.buy.label, high and WARN or UI.TEXT)
    row.buy:SetEnabled(usable == true)
    row.buy.label:SetAlpha(usable and 1 or 0.5)
end

local function FillRow(row, entry)
    row.item = entry.item
    row.icon:SetTexture(C_Item.GetItemIconByID(entry.item))
    row.name:SetText(ns.NAMES[entry.item])
    FillBuy(row, entry)
    local off, skipped = entry.need == 0, entry.short > 0 and Auction.IsSkipped(KEY, entry.item)
    Paint(row.name, (off or skipped) and UI.SOFT or UI.TEXT)
    if off then
        row.count:SetText(entry.bags > 0 and entry.bags .. ", off" or "off")
        Paint(row.count, UI.SOFT)
        return
    end
    row.count:SetText(entry.bags + entry.mail .. "/" .. entry.need)
    Paint(row.count, skipped and UI.SOFT or entry.short > 0 and LOW or entry.bags < entry.need and WARN or GOOD)
end

local function FillGroups(groups)
    local width = (tab:GetWidth() - PAD * 3) / 2
    local x, y, used = PAD, PAD, 0
    for i, group in ipairs(groups) do
        if i == 2 then x, y = PAD * 2 + width, PAD end -- what comes up starts the right column
        local header = Header(i)
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", x, -y)
        header:SetText(group.level and "LEVEL " .. group.level or "NOW")
        header:Show()
        y = y + HEADER
        for _, entry in ipairs(group.rows) do
            used = used + 1
            local row = ItemRow(used)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", x, -y)
            row:SetWidth(width)
            FillRow(row, entry)
            row:Show()
            y = y + ROW
        end
        y = y + 4
    end
    for i = #groups + 1, #headers do headers[i]:Hide() end
    for i = used + 1, #rows do rows[i]:Hide() end
end

function ns.Refresh()
    if not (tab and tab:IsVisible()) then return end
    tab.wait = 0
    local groups, all = ns.Lists()
    Auction.Update(client, KEY, all, true)
    FillGroups(groups)

    local label, usable, remark, canSkip = Auction.State(client, KEY)
    tab.buy.label:SetText(label or "You have everything")
    tab.buy:SetEnabled(usable == true)
    tab.buy.label:SetAlpha(usable and 1 or 0.5)
    tab.skip:SetShown(canSkip == true)

    local left, cost = Auction.Left(KEY, all)
    local lines = {}
    if remark then tinsert(lines, remark) end
    if left > 0 then
        tinsert(lines, ("%d left%s"):format(left, cost > 0 and ", about " .. UI.Coins(cost >= 100 and cost - cost % 100 or cost) or ""))
    end
    tab.note:SetText(table.concat(lines, "\n"))
end
