-- The page in the auction house: what to have now on the left, and on the right what comes up,
-- the endgame items or everything else. Each item has a button that buys it and a menu with its
-- ranks, and one button goes down the list.
local _, ns = ...
local UI, Auction = OlsenForever.UI, OlsenForever.Auction

local PAD, ROW, HEADER = 16, 20, 20
local TOP = PAD + 30 -- the right side starts below its buttons
local BOTTOM = 52 -- and both sides end above the ones at the bottom
local BUY, ONE = 88, 46 -- widths of a row's two buy buttons
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }
local KEY = "consumables" -- what was skipped is kept under this
local VIEWS = { { "coming", "Coming up" }, { "endgame", "Endgame" }, { "other", "Other" } }
local EMPTY = { coming = "You have the last versions of everything", endgame = "No endgame items for your class",
    other = "Nothing else at your level" }

local client = { name = "the Consumables page", buyText = "Buy all: %d %s, %s" }
local page, left, right
local view = "coming"
local choices = {} -- the buttons at the top
local open = {} -- the later brackets that are unfolded, by their first digit
local editing = false -- whether the rows show - and +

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

-- The menu with all ranks of a row's item: level and price of each, and hovering shows the item.
local function OpenRanks(button, name)
    local ranks = ns.Ranks(name)
    local function IsSelected(item)
        for _, rank in ipairs(ranks) do
            if rank.picked then return rank.item == item end
        end
        return not item
    end
    local function Select(item)
        ns.Pick(name, item or nil)
        ns.Refresh()
    end
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:CreateTitle(ranks.label .. " (price each, last scan)")
        root:CreateRadio("Best one for sale", IsSelected, Select, false)
        for i = #ranks, 1, -1 do
            local rank = ranks[i]
            local text = ("|T%s:14|t %s   |cffadadad%d%s|r   %s%s"):format(C_Item.GetItemIconByID(rank.item) or 134400,
                ns.NAMES[rank.item], rank.level, rank.endgame and ", endgame" or "",
                rank.price and UI.Coins(rank.price) or "never seen for sale", rank.current and " (now)" or "")
            root:CreateRadio(text, IsSelected, Select, rank.item):SetTooltip(function(tooltip)
                tooltip:SetItemByID(rank.item)
            end)
        end
    end)
end

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.level = UI.Text(row, 12, UI.SOFT) -- only on what comes up
    row.level:SetPoint("LEFT")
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
    row.one = UI.CreateButton(row, ONE, "Buy 1", function()
        Auction.Press(client, KEY, row.item, true)
        ns.Refresh()
    end)
    row.one:SetHeight(ROW - 2)
    row.one:SetPoint("RIGHT", -BUY - 4, 0)
    row.one:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.price and "One more for " .. UI.Coins(row.price) or "Checking the price, or none for sale")
        GameTooltip:Show()
    end)
    row.one:HookScript("OnLeave", function() GameTooltip:Hide() end)
    row.plus = Stepper(row, "+", 1) -- these two take the place of "Buy 1" while you change amounts
    row.plus:SetPoint("RIGHT", -BUY - 8, 0)
    row.minus = Stepper(row, "-", -1)
    row.minus:SetPoint("RIGHT", row.plus, "LEFT")
    row.count = UI.Text(row, 12, UI.TEXT)
    row.count:SetPoint("RIGHT", -BUY - ONE - 12, 0)
    row.ranks = CreateFrame("Button", nil, row)
    row.ranks:SetSize(16, ROW)
    row.ranks:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    UI.HoverWash(row.ranks)
    row.ranks.mark = UI.Text(row.ranks, 12, UI.ACCENT)
    row.ranks.mark:SetPoint("CENTER")
    row.ranks.mark:SetText("v")
    row.ranks:SetScript("OnClick", function(self) OpenRanks(self, row.entry.chain) end)
    row.ranks:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.entry.picked and "You picked this rank yourself. Click to change it" or "Choose a cheaper or better rank")
        GameTooltip:Show()
    end)
    row.ranks:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.name:SetPoint("RIGHT", row.ranks, "LEFT", -2, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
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

-- The button for one more, or - and + while you change amounts.
local function FillOne(row, entry)
    row.plus:SetShown(editing)
    row.minus:SetShown(editing)
    row.one:SetShown(not editing and not (entry.batch and entry.need == 1)) -- the other button does the same
    local usable, price, high, agreed = Auction.OneState(client, entry.item)
    row.price = price
    row.one.label:SetText(agreed and "Sure?" or "Buy 1")
    Paint(row.one.label, high and WARN or UI.TEXT)
    row.one:SetEnabled(usable == true)
    row.one.label:SetAlpha(usable and 1 or 0.5)
end

local function FillRow(row, entry)
    row.item, row.entry = entry.item, entry
    row.level:SetText(entry.level or "")
    row.icon:SetPoint("LEFT", entry.level and 26 or 0, 0)
    row.icon:SetTexture(C_Item.GetItemIconByID(entry.item))
    row.name:SetText(ns.NAMES[entry.item])
    FillBuy(row, entry)
    FillOne(row, entry)
    row.ranks:SetShown(entry.chain ~= nil and ns.HasRanks(entry.chain))
    Paint(row.ranks.mark, entry.picked and WARN or UI.ACCENT)
    if entry.batch then -- how many you have, and how many a click buys
        local have = entry.bags + entry.mail
        Paint(row.name, UI.TEXT)
        row.count:SetText((entry.tag and entry.tag .. ", " or "") .. (have > 0 and "have " .. have .. ", " or "") .. "x" .. entry.need)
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

-- A line for a bracket further ahead: its levels, how many items and what they cost. Hovering
-- lists them, a click unfolds them into rows with their own buy buttons.
local function CreateSum(parent)
    local line = CreateFrame("Button", nil, parent)
    line:SetHeight(ROW)
    line.levels = UI.Text(line, 12, UI.SOFT)
    line.levels:SetPoint("LEFT", 14, 0)
    line.arrow = UI.Text(line, 12, UI.ACCENT)
    line.arrow:SetPoint("LEFT", 2, 0)
    line.count = UI.Text(line, 12, UI.TEXT)
    line.count:SetPoint("LEFT", 62, 0)
    line.cost = UI.Text(line, 12, UI.TEXT)
    line.cost:SetPoint("RIGHT", -4, 0)
    UI.HoverWash(line)
    line:SetScript("OnClick", function(self)
        open[self.sum.bracket] = not open[self.sum.bracket]
        ns.Refresh()
    end)
    line:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Level " .. self.levels:GetText())
        for _, row in ipairs(self.sum.rows) do
            GameTooltip:AddDoubleLine(("|T%s:14|t %s"):format(C_Item.GetItemIconByID(row.item) or 134400, ns.NAMES[row.item]),
                "Level " .. row.level, 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return line
end

local function FillSum(line, sum)
    line.sum = sum
    line.arrow:SetText(sum.open and "v" or ">")
    line.levels:SetText(sum.first == sum.last and sum.first or sum.first .. "-" .. sum.last)
    line.count:SetText(#sum.rows == 1 and "1 item" or #sum.rows .. " items")
    line.cost:SetText(sum.cost > 0 and "about " .. UI.Coins(sum.cost >= 100 and sum.cost - sum.cost % 100 or sum.cost) or "")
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
    local width, y = self:GetWidth(), 0
    local rows, sums = 0, 0 -- used so far
    self.sheet:SetWidth(width)
    local function Place(line)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetWidth(width)
        line:Show()
        y = y + ROW
    end
    local function PlaceRow(entry)
        rows = rows + 1
        self.rows[rows] = self.rows[rows] or CreateRow(self.sheet)
        FillRow(self.rows[rows], entry)
        Place(self.rows[rows])
    end
    for i, group in ipairs(groups) do
        self.headers[i] = self.headers[i] or UI.Text(self.sheet, 12, UI.ACCENT)
        local header = self.headers[i]
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", 0, -y)
        header:SetText(group.title)
        header:Show()
        y = y + HEADER
        for _, entry in ipairs(group.items) do PlaceRow(entry) end
        for _, sum in ipairs(group.sums or {}) do
            sums = sums + 1
            self.sums[sums] = self.sums[sums] or CreateSum(self.sheet)
            FillSum(self.sums[sums], sum)
            Place(self.sums[sums])
            for _, entry in ipairs(sum.open and sum.rows or {}) do PlaceRow(entry) end
        end
        y = y + 4
    end
    for i = #groups + 1, #self.headers do self.headers[i]:Hide() end
    for i = rows + 1, #self.rows do self.rows[i]:Hide() end
    for i = sums + 1, #self.sums do self.sums[i]:Hide() end
    self.empty:SetText(#groups == 0 and empty or "")
    self.content = y
    self.sheet:SetHeight(math.max(y, 1))
    self:Scroll(self.offset)
end

-- A list that scrolls with the mouse wheel. The settings page has two as well.
function ns.CreateColumn(parent)
    local column = Mixin(CreateFrame("ScrollFrame", nil, parent), Column)
    column.rows, column.sums, column.headers, column.offset, column.content = {}, {}, {}, 0, 0
    column.sheet = CreateFrame("Frame", nil, column)
    column.sheet:SetSize(1, 1)
    column:SetScrollChild(column.sheet)
    column.thumb = parent:CreateTexture(nil, "ARTWORK")
    column.thumb:SetWidth(3)
    column.thumb:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.7)
    column.empty = UI.Text(column.sheet, 12, UI.SOFT)
    column.empty:SetPoint("TOPLEFT")
    column:EnableMouseWheel(true)
    column:SetScript("OnMouseWheel", function(self, delta) self:Scroll(self.offset - delta * ROW * 2) end)
    return column
end

---------------------------------------------------------------- The page

-- A button at the top that stays lit while isOn() holds.
local function Choice(anchor, x, width, label, isOn, onClick)
    local button = UI.CreateButton(page, width, label, function()
        onClick()
        ns.Refresh()
    end)
    button:SetPoint("TOPLEFT", page, anchor, x, -PAD + 4)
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

-- Fills the page when it is first opened.
function ns.BuildPage(frame)
    page = frame
    left, right = ns.CreateColumn(page), ns.CreateColumn(page)
    left:SetPoint("TOPLEFT", PAD, -PAD)
    left:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -PAD / 2, BOTTOM)
    right:SetPoint("TOPLEFT", page, "TOP", PAD / 2, -TOP)
    right:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    CreateChoices()
    page.edit = UI.CreateButton(page, 120, "", function()
        editing = not editing
        ns.Refresh()
    end)
    page.edit:SetPoint("TOPRIGHT", page, "TOP", -PAD / 2, -PAD + 6)

    page.buy = UI.CreateButton(page, 380, "", function()
        Auction.Press(client, KEY)
        ns.Refresh()
    end)
    page.buy:SetHeight(32)
    page.buy:SetPoint("BOTTOMLEFT", PAD, 12)
    page.skip = UI.CreateButton(page, 90, "Skip", function()
        Auction.Skip(client, KEY)
        ns.Refresh()
    end)
    page.skip:SetHeight(32)
    page.skip:SetPoint("LEFT", page.buy, "RIGHT", 6, 0)
    page.note = UI.Text(page, 12, WARN)
    page.note:SetPoint("LEFT", page.skip, "RIGHT", 12, 0)
    page.note:SetPoint("RIGHT", page, "BOTTOMRIGHT", -PAD, 28) -- the middle of the buttons
    page.note:SetJustifyH("LEFT")

    page:HookScript("OnShow", function()
        Auction.Claim(client)
        ns.Refresh()
    end)
    page:HookScript("OnHide", function()
        editing = false
        Auction.Release(client)
    end)
    page:HookScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) + elapsed
        if self.wait >= 0.5 then ns.Refresh() end
    end)
end

function ns.Refresh()
    if not (page and page:IsVisible()) then return end
    page.wait = 0
    local now, side, all = ns.Lists(view, open)
    Auction.Update(client, KEY, all, true)
    left:Fill({ now })
    right:Fill(side, EMPTY[view])
    for _, button in ipairs(choices) do UI.SetLit(button, button.isOn()) end
    page.edit.label:SetText(editing and "Lock amounts" or "Change amounts")
    UI.SetLit(page.edit, editing)

    local label, usable, remark, canSkip = Auction.State(client, KEY)
    page.buy.label:SetText(label or "You have everything you need now")
    page.buy:SetEnabled(usable == true)
    page.buy.label:SetAlpha(usable and 1 or 0.5)
    page.skip:SetShown(canSkip == true)

    local missing, cost = Auction.Left(KEY, all)
    local lines = {}
    if remark then tinsert(lines, remark) end
    if missing > 0 then
        tinsert(lines, ("%d left%s"):format(missing, cost > 0 and ", about " .. UI.Coins(cost >= 100 and cost - cost % 100 or cost) or ""))
    end
    page.note:SetText(table.concat(lines, "\n"))
end
