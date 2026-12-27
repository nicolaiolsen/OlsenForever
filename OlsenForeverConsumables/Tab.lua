-- The tab in the auction house: what to have now on the left, and on the right what comes up,
-- the luxuries or everything else. Each item has a button that buys it, and one goes down the
-- list.
local _, ns = ...
local UI, Auction = OlsenForever.UI, OlsenForever.Auction

local PAD, ROW, HEADER = 16, 20, 20
local TOP = PAD + 30 -- the right side starts below its buttons
local BOTTOM = 52 -- and both sides end above the ones at the bottom
local BUY = 92 -- width of a row's buy button
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }
local KEY = "consumables" -- what was skipped is kept under this
local VIEWS = { { "coming", "Coming up" }, { "luxury", "Luxury" }, { "other", "Other" } }
local EMPTY = { coming = "Nothing new in the rest of this bracket", luxury = "No luxuries at your level yet",
    other = "Nothing else at your level" }

local client = { name = "the Consumables tab", buyText = "Buy all: %d %s, %s" }
local tab, left, right
local view = "coming"
local choices = {} -- the buttons at the top

local function Paint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

---------------------------------------------------------------- Rows

-- A small minus or plus that changes the row's amount.
local function Stepper(row, sign, change)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(16, ROW)
    UI.HoverWash(button)
    local caption = UI.Text(button, 13, UI.SOFT)
    caption:SetPoint("CENTER")
    caption:SetText(sign)
    button:SetScript("OnClick", function()
        ns.ChangeAmount(row.entry, change)
        ns.Refresh()
    end)
    return button
end

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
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
    return row
end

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
    row.item, row.entry = entry.item, entry
    row.icon:SetTexture(C_Item.GetItemIconByID(entry.item))
    row.name:SetText(ns.NAMES[entry.item])
    FillBuy(row, entry)
    if entry.batch then -- how many you have, and how many a click buys
        local have = entry.bags + entry.mail
        Paint(row.name, UI.TEXT)
        row.count:SetText((have > 0 and "have " .. have .. ", " or "") .. "x" .. entry.need)
        Paint(row.count, UI.SOFT)
        return
    end
    local off, skipped = entry.need == 0, entry.short > 0 and Auction.IsSkipped(KEY, entry.item)
    Paint(row.name, (off or skipped) and UI.SOFT or UI.TEXT)
    if off then
        row.count:SetText(entry.bags > 0 and entry.bags .. ", off" or "off")
        Paint(row.count, UI.SOFT)
        return
    end
    row.count:SetText(entry.bags + entry.mail .. "/" .. entry.need)
    Paint(row.count, entry.short > 0 and ((skipped or entry.extra) and UI.SOFT or LOW) or entry.bags < entry.need and WARN or GOOD)
end

---------------------------------------------------------------- Columns

local Column = {}

function Column:Scroll(offset)
    local room = math.max(self.content - self:GetHeight(), 0)
    self.offset = math.min(math.max(offset, 0), room)
    self:SetVerticalScroll(self.offset)
    self.thumb:SetShown(room > 0)
    if room > 0 then
        local height = self:GetHeight()
        local size = math.max(height * height / self.content, 20)
        self.thumb:SetHeight(size)
        self.thumb:ClearAllPoints()
        self.thumb:SetPoint("TOPLEFT", self, "TOPRIGHT", 4, -(height - size) * self.offset / room)
    end
end

function Column:Fill(groups, empty)
    local width, y, used = self:GetWidth(), 0, 0
    self.page:SetWidth(width)
    for i, group in ipairs(groups) do
        self.headers[i] = self.headers[i] or UI.Text(self.page, 12, UI.ACCENT)
        local header = self.headers[i]
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", 0, -y)
        header:SetText(group.title)
        header:Show()
        y = y + HEADER
        for _, entry in ipairs(group.items) do
            used = used + 1
            self.rows[used] = self.rows[used] or CreateRow(self.page)
            local row = self.rows[used]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetWidth(width)
            FillRow(row, entry)
            row:Show()
            y = y + ROW
        end
        y = y + 4
    end
    for i = #groups + 1, #self.headers do self.headers[i]:Hide() end
    for i = used + 1, #self.rows do self.rows[i]:Hide() end
    self.empty:SetText(#groups == 0 and empty or "")
    self.content = y
    self.page:SetHeight(math.max(y, 1))
    self:Scroll(self.offset)
end

-- A list that scrolls with the mouse wheel. The settings page has two as well.
function ns.CreateColumn(parent)
    local column = Mixin(CreateFrame("ScrollFrame", nil, parent), Column)
    column.rows, column.headers, column.offset, column.content = {}, {}, 0, 0
    column.page = CreateFrame("Frame", nil, column)
    column.page:SetSize(1, 1)
    column:SetScrollChild(column.page)
    column.thumb = parent:CreateTexture(nil, "ARTWORK")
    column.thumb:SetWidth(3)
    column.thumb:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.7)
    column.empty = UI.Text(column.page, 12, UI.SOFT)
    column.empty:SetPoint("TOPLEFT")
    column:EnableMouseWheel(true)
    column:SetScript("OnMouseWheel", function(self, delta) self:Scroll(self.offset - delta * ROW * 2) end)
    return column
end

---------------------------------------------------------------- The tab

-- A button at the top that stays lit while isOn() holds.
local function Choice(anchor, x, width, label, isOn, onClick)
    local button = UI.CreateButton(tab, width, label, function()
        onClick()
        ns.Refresh()
    end)
    button:SetPoint("TOPLEFT", tab, anchor, x, -PAD + 4)
    button.isOn = isOn
    tinsert(choices, button)
    return button
end

local function CreateChoices()
    for i, spec in ipairs(VIEWS) do
        Choice("TOP", PAD / 2 + (i - 1) * 106, 100, spec[2], function() return view == spec[1] end, function()
            view = spec[1]
            right.offset = 0
        end)
    end
end

-- Auctionator calls this once, when it makes the tab.
function OlsenForeverConsumables_OnTabLoad(frame)
    tab = frame
    UI.UseAccent()
    left, right = ns.CreateColumn(tab), ns.CreateColumn(tab)
    left:SetPoint("TOPLEFT", PAD, -PAD)
    left:SetPoint("BOTTOMRIGHT", tab, "BOTTOM", -PAD / 2, BOTTOM)
    right:SetPoint("TOPLEFT", tab, "TOP", PAD / 2, -TOP)
    right:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    CreateChoices()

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

function ns.Refresh()
    if not (tab and tab:IsVisible()) then return end
    tab.wait = 0
    local now, side, all = ns.Lists(view)
    Auction.Update(client, KEY, all, true)
    left:Fill({ now })
    right:Fill(side, EMPTY[view])
    for _, button in ipairs(choices) do Paint(button.label, button.isOn() and UI.ACCENT or UI.SOFT) end

    local label, usable, remark, canSkip = Auction.State(client, KEY)
    tab.buy.label:SetText(label or "You have everything on your list")
    tab.buy:SetEnabled(usable == true)
    tab.buy.label:SetAlpha(usable and 1 or 0.5)
    tab.skip:SetShown(canSkip == true)

    local missing, cost = Auction.Left(KEY, all)
    local lines = {}
    if remark then tinsert(lines, remark) end
    if missing > 0 then
        tinsert(lines, ("%d left%s"):format(missing, cost > 0 and ", about " .. UI.Coins(cost >= 100 and cost - cost % 100 or cost) or ""))
    end
    tab.note:SetText(table.concat(lines, "\n"))
end
