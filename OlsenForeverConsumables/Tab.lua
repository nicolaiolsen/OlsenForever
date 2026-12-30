-- The page in the auction house: what to have now on the left, and on the right what comes up,
-- the endgame items or everything else. Each item has a button that buys it and a menu with its
-- ranks, and one button goes down the list.
local _, ns = ...
local UI, Auction = OlsenForever.UI, OlsenForever.Auction
local D = OlsenForever.Diagnostics

local PAD, ROW, LINE, HEADER = 16, 42, 26, 26 -- LINE is a later bracket
local TOP = PAD + 30 -- both sides start below the buttons at the top
local BOTTOM = 52 -- and end above the ones at the bottom
local BUY = 80 -- width of a row's two buy buttons
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }
local KEY = "consumables" -- what was skipped is kept under this
local VIEWS = { { "coming", "Coming up" }, { "endgame", "Endgame" }, { "other", "Other" } }
local REFRESH = { coming = "RefreshComing", endgame = "RefreshEndgame", other = "RefreshOther" }
local EMPTY = { coming = "You have the last versions of everything", endgame = "No endgame items for your class",
    other = "Nothing else at your level" }

local client = { visibleOrder = true, name = "the Consumables page", buyText = "Buy all: %d %s, %s" }
local page, left, right
local now, side, all, expires
-- Only these notifications can reuse ownership, rank choices and layout.
-- Everything else (including purchases, settings and bags) rebuilds the plan.
local PRICES_ONLY = {
    Timer = true, COMMODITY_SEARCH_RESULTS_UPDATED = true, COMMODITY_SEARCH_RESULTS_ADDED = true,
    ITEM_SEARCH_RESULTS_UPDATED = true, AUCTION_HOUSE_THROTTLED_SYSTEM_READY = true,
    AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = true, AUCTION_HOUSE_BROWSE_RESULTS_ADDED = true,
    ITEM_KEY_ITEM_INFO_RECEIVED = true, COMMODITY_PRICE_UPDATED = true,
    COMMODITY_PRICE_UNAVAILABLE = true, COMMODITY_PURCHASE_FAILED = true, AUCTION_HOUSE_SHOW_ERROR = true,
}
local pending -- the trigger of a refresh waiting for the next frame, the strongest of a burst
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
    button:SetSize(28, ROW - 8)
    UI.HoverWash(button)
    local caption = UI.Text(button, 16, UI.TEXT)
    caption:SetPoint("CENTER")
    caption:SetText(sign)
    button:SetScript("OnClick", function()
        ns.ChangeAmount(row.entry, change)
        ns.Refresh("AmountChanged")
    end)
    return button
end

-- The menu with all ranks of a row's item: level and price of each, and hovering shows the item.
-- A choice here lasts until you close the auction house; your setting stays.
local function OpenRanks(row, name)
    local ranks = ns.Ranks(name)
    local saved = false -- the item your setting picks, false for the best one
    for _, rank in ipairs(ranks) do
        if rank.saved then saved = rank.item end
    end
    local function IsSelected(item)
        for _, rank in ipairs(ranks) do
            if rank.picked then return rank.item == item end
        end
        return not item
    end
    local function Select(item)
        -- Choosing what your setting says goes back to it. nil, false and an item differ here.
        if item == saved then ns.PickForVisit(name, nil) else ns.PickForVisit(name, item) end
        ns.Refresh("RankChanged")
    end
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(ranks.label .. " for this visit (price each, last scan)")
        root:CreateRadio("Best one for sale" .. (saved == false and " (your setting)" or ""), IsSelected, Select, false)
        for i = #ranks, 1, -1 do
            local rank = ranks[i]
            local text = ("|T%s:14|t %s   |cffadadad%d%s|r   %s%s%s"):format(C_Item.GetItemIconByID(rank.item) or 134400,
                ns.NAMES[rank.item], rank.level, rank.endgame and ", endgame" or "",
                rank.price and UI.Coins(rank.price) or "never seen for sale", rank.current and " (now)" or "",
                rank.saved and " (your setting)" or "")
            root:CreateRadio(text, IsSelected, Select, rank.item):SetTooltip(function(tooltip)
                tooltip:SetItemByID(rank.item)
            end)
        end
    end)
end

-- What finished lookups say about an item, for ns.Recheck. A skipped item is left as it is.
local market = {
    empty = function(item)
        return not Auction.IsSkipped(KEY, item) and Auction.ConfirmedEmpty(client, item)
    end,
    stocked = function(item)
        local amount = select(4, Auction.ItemState(client, item))
        return (amount or 0) > 0
    end,
}

-- A click can ask for confirmation or start a purchase. Only Auction knows the result.
local function Press(action, ...)
    local span = D.Begin("Consumables", action)
    Auction.Press(client, KEY, ...)
    ns.Refresh("BuyClick")
    D.Finish(span, "Done")
end

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW)
    local line = row:CreateTexture(nil, "BACKGROUND") -- between the rows
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.07)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.one = UI.CreatePriceButton(row, BUY, ROW - 8, function()
        Press("BuyOne", row.item, true)
    end)
    row.one:SetPoint("RIGHT")
    row.buy = UI.CreatePriceButton(row, BUY, ROW - 8, function()
        Press("BuyRow", row.item)
    end)
    row.buy:SetPoint("RIGHT", -BUY - 4, 0)
    row.plus = Stepper(row, "+", 1) -- these two take the place of "Buy 1" while you change amounts
    row.plus:SetPoint("RIGHT", -4, 0)
    row.minus = Stepper(row, "-", -1)
    row.minus:SetPoint("RIGHT", row.plus, "LEFT", -6, 0)

    row.name = UI.Text(row, 13, UI.TEXT) -- the upper line
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.level = UI.Text(row, 11, UI.SOFT) -- the lower line; the level only on what comes up
    row.level:SetPoint("LEFT", row.icon, "RIGHT", 8, -8)
    row.count = UI.Text(row, 11, UI.TEXT)
    row.rank = UI.Text(row, 11, UI.SOFT) -- whether you chose the rank
    row.rank:SetPoint("LEFT", row.count, "RIGHT", 8, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        if self.entry.fallback then
            GameTooltip:AddLine(("Fallback: no %s for sale, so this lower rank stands in until you close the auction house."
                .. " What you have of the sold out ranks counts."):format(ns.NAMES[self.entry.fallback]),
                WARN[1], WARN[2], WARN[3], true)
        elseif self.entry.soldOut then
            GameTooltip:AddLine("Sold out: no rank that can stand in was for sale. Buy all leaves it out. Click None to"
                .. " look again.", LOW[1], LOW[2], LOW[3], true)
        end
        if self.hasRanks then
            GameTooltip:AddLine("Right-click to choose a rank", UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3])
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or not self.hasRanks then return end
        GameTooltip:Hide()
        OpenRanks(self, self.entry.chain)
    end)
    return row
end

-- The button for the missing amount, with what all of it costs.
local function FillBuy(row, entry)
    local text, usable, high, amount, total = Auction.ItemState(client, entry.item)
    row.buy:SetShown(text ~= nil and not (entry.batch and entry.need == 1)) -- "Buy 1" does the same
    if not text then return end
    local label = "Buy " .. (amount or entry.short)
    if text == "Sure?" then label, text = text, UI.Coins(total) end
    row.buy:Fill(label, text, usable, high)
end

-- The button for one more, with the price of one, or - and + while you change amounts.
local function FillOne(row, entry)
    row.plus:SetShown(editing)
    row.minus:SetShown(editing)
    row.one:SetShown(not editing)
    local usable, price, high, agreed, none, pending, wait = Auction.OneState(client, entry.item)
    if pending then row.one:Fill(wait or "Check mail", "", false) return end
    row.one:Fill(agreed and "Sure?" or "Buy 1", price and UI.Coins(price) or none and "None" or "...", usable, high)
end

-- The lower line: how many you have of how many, and what makes the row special.
local function FillCount(row, entry)
    local have = entry.bags + entry.mail
    local mail = entry.mail > 0 and (", %d in mail"):format(entry.mail) or ""
    if entry.batch then
        local parts = { entry.tag }
        if have > 0 then tinsert(parts, "have " .. have) end
        if entry.need > 1 or #parts == 0 then tinsert(parts, "x" .. entry.need) end
        row.count:SetText(table.concat(parts, ", "))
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
    row.count:SetText(have .. "/" .. entry.need .. mail)
    Paint(row.count, entry.short > 0 and ((skipped or entry.extra) and UI.SOFT or LOW) or entry.bags < entry.need and WARN or GOOD)
end

local function FillRow(row, entry)
    row.item, row.entry = entry.item, entry
    row.icon:SetTexture(C_Item.GetItemIconByID(entry.item))
    row.name:SetText(ns.NAMES[entry.item])
    Paint(row.name, UI.TEXT)
    FillBuy(row, entry)
    FillOne(row, entry)
    row.name:ClearAllPoints() -- it gets the room of a hidden button
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 8)
    row.name:SetPoint("RIGHT", row.buy:IsShown() and row.buy or row.one, "LEFT", -8, 8)
    row.level:SetText(entry.level and "Level " .. entry.level or "")
    row.count:ClearAllPoints()
    if entry.level then
        row.count:SetPoint("LEFT", row.level, "RIGHT", 8, 0)
    else
        row.count:SetPoint("LEFT", row.icon, "RIGHT", 8, -8)
    end
    FillCount(row, entry)
    row.hasRanks = entry.chain ~= nil and ns.HasRanks(entry.chain)
    row.rank:SetText(entry.soldOut and "Sold out" or entry.fallback and "Fallback" or entry.picked and "Chosen"
        or row.hasRanks and not entry.level and "Highest" or "")
    Paint(row.rank, entry.soldOut and LOW or (entry.fallback or entry.picked) and WARN or UI.SOFT)
end

-- A line for a bracket further ahead: its levels, how many items and what they cost. Hovering
-- lists them, a click unfolds them into rows with their own buy buttons.
local function CreateSum(parent)
    local line = CreateFrame("Button", nil, parent)
    line:SetHeight(LINE)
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
        ns.Refresh("BracketToggled")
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

function Column:RefreshPrices()
    for i = 1, self.used do
        local row = self.rows[i]
        FillBuy(row, row.entry)
        FillOne(row, row.entry)
    end
end

function Column:Fill(groups, empty)
    local width, y = self:GetWidth(), 0
    local rows, sums = 0, 0 -- used so far
    self.sheet:SetWidth(width)
    local function Place(line, height)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetWidth(width)
        line:Show()
        y = y + height
    end
    local function PlaceRow(entry)
        rows = rows + 1
        self.rows[rows] = self.rows[rows] or CreateRow(self.sheet)
        FillRow(self.rows[rows], entry)
        Place(self.rows[rows], ROW)
    end
    for i, group in ipairs(groups) do
        if group.title then
            self.headers[i] = self.headers[i] or UI.Text(self.sheet, 12, UI.ACCENT)
            local header = self.headers[i]
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", 0, -y - 4)
            header:SetText(group.title)
            header:Show()
            y = y + HEADER
        end
        for _, entry in ipairs(group.items) do PlaceRow(entry) end
        for _, sum in ipairs(group.sums or {}) do
            sums = sums + 1
            self.sums[sums] = self.sums[sums] or CreateSum(self.sheet)
            FillSum(self.sums[sums], sum)
            Place(self.sums[sums], LINE)
            for _, entry in ipairs(sum.open and sum.rows or {}) do PlaceRow(entry) end
        end
        y = y + 10
    end
    for i = #groups + 1, #self.headers do self.headers[i]:Hide() end
    for i = rows + 1, #self.rows do self.rows[i]:Hide() end
    for i = sums + 1, #self.sums do self.sums[i]:Hide() end
    self.empty:SetText(#groups == 0 and empty or "")
    self.used = rows
    self.content = y
    self.sheet:SetHeight(math.max(y, 1))
    self:Scroll(self.offset)
end

-- A list that scrolls with the mouse wheel. The settings page has two as well.
function ns.CreateColumn(parent)
    local column = Mixin(UI.CreateScroller(parent, ROW * 2), Column)
    column.rows, column.sums, column.headers = {}, {}, {}
    column.empty = UI.Text(column.sheet, 12, UI.SOFT)
    column.empty:SetPoint("TOPLEFT")
    return column
end

---------------------------------------------------------------- The page

-- A button at the top that stays lit while isOn() holds.
local function Choice(anchor, x, width, label, isOn, onClick)
    local button = UI.CreateButton(page, width, label, function()
        onClick()
        ns.Refresh("ViewSelected")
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
    left:SetPoint("TOPLEFT", PAD, -TOP)
    left:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -PAD / 2, BOTTOM)
    right:SetPoint("TOPLEFT", page, "TOP", PAD / 2, -TOP)
    right:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    CreateChoices()
    page.title = UI.Text(page, 13, UI.ACCENT) -- stays put while the list scrolls
    page.title:SetPoint("TOPLEFT", PAD, -PAD - 2)
    page.edit = UI.CreateButton(page, 120, "", function()
        editing = not editing
        ns.Refresh("EditToggled")
    end)
    page.edit:SetPoint("TOPRIGHT", page, "TOP", -PAD / 2, -PAD + 6)

    page.buy = UI.CreateButton(page, 380, "", function()
        Press("BuyAll")
    end)
    page.buy:SetHeight(32)
    page.buy:SetPoint("BOTTOMLEFT", PAD, 12)
    page.skip = UI.CreateButton(page, 90, "Skip", function()
        Auction.Skip(client, KEY)
        ns.Refresh("Skip")
    end)
    page.skip:SetHeight(32)
    page.skip:SetPoint("LEFT", page.buy, "RIGHT", 6, 0)
    page.note = UI.Text(page, 12, WARN)
    page.note:SetPoint("LEFT", page.skip, "RIGHT", 12, 0)
    page.note:SetPoint("RIGHT", page, "BOTTOMRIGHT", -PAD, 28) -- the middle of the buttons
    page.note:SetJustifyH("LEFT")

    local changes = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "SPELLS_CHANGED" }) do
        changes:RegisterEvent(event)
    end
    changes:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    changes:RegisterEvent("AUCTION_HOUSE_CLOSED") -- leaving the page keeps the visit's choices
    changes:SetScript("OnEvent", function(_, event, item, success)
        if event == "AUCTION_HOUSE_CLOSED" then
            ns.ClearVisit()
            expires = nil
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            -- A burst of item data can replace fallback stack sizes and icons.
            -- Replan once on the next refresh, never once per loaded item.
            if success and ns.NAMES[item] then expires = nil end
        else
            ns.Refresh(event)
        end
    end)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if api and api.RegisterForDBUpdate then
        api.RegisterForDBUpdate("Olsen Forever", function()
            if expires then
                D.Count("Consumables", "ScanInvalidations")
                expires = nil
            end
        end)
    end

    page:HookScript("OnShow", function()
        Auction.Claim(client)
        ns.Refresh("PageShown")
    end)
    page:HookScript("OnHide", function()
        editing = false
        now, side, all, expires, pending = nil, nil, nil, nil, nil
        Auction.Release(client)
    end)
    page:HookScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) + elapsed
        if pending then
            ns.Refresh(pending)
        elseif self.wait >= 0.5 then
            -- Timer refreshes trace one Tick, not their whole tree.
            local tick = D.Begin("Consumables", "Tick", nil, "tick")
            ns.Refresh("Timer")
            D.Finish(tick)
        end
    end)
end

-- A refresh that must rebuild the plan wins over one that only shows prices.
local function Stronger(trigger, other)
    if PRICES_ONLY[trigger] and other then return other end
    return trigger
end

-- For OlsenForever.OnTrade, which gives a registered event name: a burst of them is drawn once,
-- on the next frame. The auction work behind them has already run.
function ns.Notify(event)
    if not (page and page:IsVisible()) then return end
    D.Count("Consumables", pending and "RefreshesBatched" or "RefreshesQueued")
    pending = pending and Stronger(pending, event) or event
end

-- Local actions use fixed labels and refresh at once, which also draws a waiting refresh.
function ns.Refresh(trigger)
    if not (page and page:IsVisible()) then return end
    trigger, pending = Stronger(trigger, pending), nil
    page.wait = 0
    D.Count("Consumables", "Redraws")
    local refresh = D.Begin("Consumables", REFRESH[view])
    D.Event("debug", "Consumables", trigger or "Settings", refresh)
    D.Count("Consumables", trigger or "Settings")
    -- A lookup that found none, or found a given up item again, changes the rows too.
    local reuse = PRICES_ONLY[trigger] and expires and GetTime() < expires and not ns.Recheck(now, market)
    if reuse then
        D.Count("Consumables", "PlanReuses")
    else
        local plan = D.Begin("Consumables", "Plan")
        now, side, all = ns.Lists(view, open, market)
        -- Bound staleness when item data or scan prices change silently.
        expires = GetTime() + 10
        D.Finish(plan, "Done")
    end
    local auction = D.Begin("Consumables", "AuctionUpdate")
    Auction.Update(client, KEY, all, true)
    D.Finish(auction, "Done")
    local render = D.Begin("Consumables", "Render")
    if reuse then
        left:RefreshPrices()
        right:RefreshPrices()
    else
        page.title:SetText(now.title)
        left:Fill({ { items = now.items } })
        right:Fill(side, EMPTY[view])
        for _, button in ipairs(choices) do UI.SetLit(button, button.isOn()) end
        page.edit.label:SetText(editing and "Lock amounts" or "Change amounts")
        UI.SetLit(page.edit, editing)
    end

    local label, usable, remark, canSkip = Auction.State(client, KEY)
    local soldOut = 0
    for _, row in ipairs(now.items) do
        if row.soldOut and row.short > 0 then soldOut = soldOut + 1 end
    end
    page.buy.label:SetText(label or soldOut > 0 and "The rest is sold out" or "You have everything you need now")
    page.buy:SetEnabled(usable == true)
    page.buy.label:SetAlpha(usable and 1 or 0.5)
    page.skip:SetShown(canSkip == true)

    local missing, cost = Auction.Left(KEY, all, true)
    local lines = {}
    if remark then tinsert(lines, remark) end
    local counts = {}
    if missing > 0 then
        tinsert(counts, ("%d left%s"):format(missing, cost > 0 and ", about " .. UI.Coins(cost >= 100 and cost - cost % 100 or cost) or ""))
    end
    if soldOut > 0 then tinsert(counts, soldOut .. " sold out") end
    if #counts > 0 then tinsert(lines, table.concat(counts, ", ")) end
    page.note:SetText(table.concat(lines, "\n"))
    D.Finish(render, "Done")
    D.Finish(refresh, "Done")
end
