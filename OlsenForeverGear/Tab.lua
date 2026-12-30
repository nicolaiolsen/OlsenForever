-- The page in the auction house: better gear for each slot on the left, and on the right what
-- comes up, what is better but dear, or what you can get without buying. Each piece has a button
-- that buys it, and nothing is bought any other way.
local _, ns = ...
local UI, Auction = OlsenForever.UI, OlsenForever.Auction
local D = OlsenForever.Diagnostics

local PAD, ROW, HEADER = 16, 56, 26
local TOP = PAD + 30 -- both sides start below the buttons at the top
local BUY = 80 -- width of a buy button
local ICON = 38
local SOON = 3 -- "good to" within this many levels is shown as a warning
local GOOD, WARN = { 0.4, 0.85, 0.45 }, { 1, 0.8, 0.35 }
local VIEWS = { { "coming", "Coming up" }, { "free", "Quests & drops" }, { "expensive", "Expensive" },
    { "kits", "Armor kits" } }
local EMPTY = { coming = "Nothing better in the next levels", free = "Nothing better from quests or drops",
    expensive = "Nothing better above your price limit" }
local STAT_NAMES = { { "str", "Str" }, { "agi", "Agi" }, { "sta", "Sta" }, { "int", "Int" }, { "spi", "Spi" },
    { "ap", "AP" }, { "sp", "SP" }, { "heal", "Healing" }, { "ar", "Arcane" }, { "fi", "Fire" }, { "fr", "Frost" },
    { "ho", "Holy" }, { "na", "Nature" }, { "sh", "Shadow" }, { "mp5", "Mp5" }, { "crit", "% Crit" } }

local client = ns.client
local hoverUntil = 0
local page, left, right
local view = "coming"
local choices = {} -- the buttons at the top
local shown = {} -- the rows on screen that can be bought
local pending = false -- whether a refresh waits for the next frame

local function Paint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

local function StatText(piece)
    local parts = {}
    for _, stat in ipairs(STAT_NAMES) do
        local amount = piece.stats[stat[1]]
        if amount then tinsert(parts, ("+%g%s%s"):format(amount, stat[2]:sub(1, 1) == "%" and "" or " ", stat[2])) end
    end
    return table.concat(parts, " ")
end

---------------------------------------------------------------- Rows

-- The menu with the other upgrades for a row's slot: level and price of each, and hovering shows it.
local function OpenOptions(row)
    local entry = row.entry
    local function IsSelected(key)
        if entry.picked then return key == entry.item end
        return not key
    end
    local function Select(key)
        ns.Pick(entry.place, key or nil)
        ns.Refresh()
    end
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(ns.SLOT_NAMES[entry.piece.slot] .. ", best first")
        root:CreateRadio("What is suggested", IsSelected, Select, false)
        for _, option in ipairs(ns.Options(entry)) do
            local piece = option.piece
            local text = ("|T%s:14|t %s   |cffadadad%s|r   ~%s%s"):format(C_Item.GetItemIconByID(piece.item) or 134400,
                piece.name, StatText(piece), UI.Coins(option.price), piece.key == entry.item and " (now)" or "")
            root:CreateRadio(text, IsSelected, Select, piece.key):SetTooltip(function(tooltip)
                tooltip:SetHyperlink(piece.link)
            end)
        end
        root:CreateDivider()
        root:CreateButton("Leave this slot out", function()
            ns.char.slots[entry.piece.slot] = false
            ns.Refresh()
        end)
    end)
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
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.buy = UI.CreatePriceButton(row, BUY, ROW - 18, function()
        Auction.Press(client, "gear", row.entry.item)
        ns.Refresh()
    end)
    row.buy:SetPoint("RIGHT")
    -- Give a click priority without stalling the queue under a stationary mouse.
    row.buy:HookScript("OnEnter", function(self)
        if self:IsEnabled() then hoverUntil = GetTime() + 1 end
    end)

    local function Line(size, color, y)
        local text = UI.Text(row, size, color)
        text:SetPoint("LEFT", row.icon, "RIGHT", 8, y)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        text.y = y
        return text
    end
    row.name = Line(13, UI.TEXT, 16)
    row.stats = Line(11, GOOD, 0)
    row.note = Line(11, UI.SOFT, -15)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.entry.piece.link)
        for _, text in ipairs(self.hints) do GameTooltip:AddLine(text, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or not self.entry.place then return end
        GameTooltip:Hide()
        OpenOptions(self)
    end)
    return row
end

local WHERE = { bags = " (in your bags)", mail = " (in the mail)" }

local function FillBuy(row, entry, state)
    row.buy:SetShown(entry.short ~= nil)
    if not entry.short then return end
    local text, usable, high, _, total = Auction.ItemState(client, entry.item)
    if text == "Check mail" then
        row.buy:Fill(text, "", false)
    elseif text == "Buying" or state == "searching" and not Auction.Busy() then
        row.buy:Fill("...", "", false) -- the button turns its ring
    elseif state == "missing" or state == "timeout" then
        row.buy:Fill(state == "missing" and "Unavailable" or "No reply", "", false)
    elseif state ~= "found" or not total then
        row.buy:Fill("Estimate", "~" .. UI.Coins(ns.Price(entry.piece)), false)
    elseif text == "Sure?" then
        row.buy:Fill(text, UI.Coins(total), usable, high)
    else
        row.buy:Fill("Buy", text, usable, high)
    end
end

-- The last line, and what the tooltip adds to it.
local function FillNote(row, entry)
    local hints = {}
    row.hints = hints
    Paint(row.note, UI.SOFT)
    if entry.source then
        row.note:SetText(entry.source)
        tinsert(hints, entry.source)
    elseif entry.free then
        local at = entry.free.ready > UnitLevel("player") and "at " .. entry.free.ready or "now"
        row.note:SetText(("Good to %d, a free one %s"):format(entry.lasts, at))
        Paint(row.note, WARN)
        tinsert(hints, ("As good and free %s: %s. %s"):format(at, entry.free.name, entry.free.source))
    else
        row.note:SetText(("Good to %d, for %s"):format(entry.lasts, entry.mine and entry.mine.piece.name or "an empty slot"))
        if entry.lasts < (entry.level or UnitLevel("player")) + SOON and entry.lasts < ns.LastLevel() then Paint(row.note, WARN) end
    end
    local mine = entry.mine
    tinsert(hints, mine and ("Better than %s%s: %s"):format(mine.piece.name, WHERE[mine.where] or "", StatText(mine.piece))
        or "You have nothing for this slot")
    if entry.lasts and entry.lasts < ns.LastLevel() then tinsert(hints, ("Something clearly better comes at level %d"):format(entry.lasts + 1)) end
    if entry.place then tinsert(hints, "Right-click for a cheaper or better one") end
end

local function FillRow(row, primary)
    local entry, state, alternativeFor = ns.Display(primary)
    row.entry = entry
    row.icon:SetTexture(C_Item.GetItemIconByID(entry.piece.item))
    row.name:SetText(entry.piece.name)
    row.stats:SetText((entry.level and "Level " .. entry.level .. ", " or "") .. StatText(entry.piece)
        .. (entry.picked and ", chosen" or ""))
    FillBuy(row, entry, state)
    FillNote(row, entry)
    if alternativeFor then
        row.note:SetText("Alternative for " .. alternativeFor)
        Paint(row.note, WARN)
        tinsert(row.hints, 1, alternativeFor .. " was unavailable. Showing an alternative.")
    end
    for _, text in ipairs({ row.name, row.stats, row.note }) do -- they get the room of a hidden button
        text:SetPoint("RIGHT", row, "RIGHT", entry.short and -BUY - 8 or 0, text.y)
    end
end

---------------------------------------------------------------- Columns

local function FillColumn(column, groups, empty)
    local width, used, y = column:GetWidth(), 0, 0
    column.sheet:SetWidth(width)
    for i, group in ipairs(groups) do
        column.headers[i] = column.headers[i] or UI.Text(column.sheet, 12, UI.ACCENT)
        local header = column.headers[i]
        header:SetShown(group.title ~= nil)
        if group.title then
            header:SetPoint("TOPLEFT", 0, -y - 4)
            header:SetText(group.title)
            y = y + HEADER
        end
        for _, entry in ipairs(group.items) do
            used = used + 1
            column.rows[used] = column.rows[used] or CreateRow(column.sheet)
            local row = column.rows[used]
            FillRow(row, entry)
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetWidth(width)
            row:Show()
            y = y + ROW
        end
        y = y + 10
    end
    for i = #groups + 1, #column.headers do column.headers[i]:Hide() end
    for i = used + 1, #column.rows do column.rows[i]:Hide() end
    for _, row in ipairs(column.kits or {}) do row:Hide() end
    column.empty:SetText(used == 0 and empty or "")
    column.content = y
    column.sheet:SetHeight(math.max(y, 1))
    column:Scroll(column.offset)
end

local function CreateColumn()
    local column = UI.CreateScroller(page, ROW * 2)
    column.rows, column.headers = {}, {}
    column.empty = UI.Text(column.sheet, 12, UI.SOFT)
    column.empty:SetPoint("TOPLEFT")
    return column
end

---------------------------------------------------------------- The page

local function CreateChoices()
    for i, spec in ipairs(VIEWS) do
        local button = UI.CreateButton(page, 90, spec[2], function()
            if view == spec[1] then return end
            ns.ResetSearch()
            view = spec[1]
            right.offset = 0
            ns.Refresh()
        end)
        button:SetPoint("TOPLEFT", page, "TOP", PAD / 2 + (i - 1) * 94, -PAD + 4)
        button.view = spec[1]
        tinsert(choices, button)
    end
end

-- Fills the page when it is first opened.
function ns.BuildPage(frame)
    page = frame
    left, right = CreateColumn(), CreateColumn()
    left:SetPoint("TOPLEFT", PAD, -TOP)
    left:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -PAD / 2, 34)
    right:SetPoint("TOPLEFT", page, "TOP", PAD / 2, -TOP)
    right:SetPoint("BOTTOMRIGHT", -PAD, 34)
    CreateChoices()
    page.search = UI.CreateButton(page, 128, "Search gear", function()
        ns.StartSearch(shown)
        ns.Refresh()
    end)
    page.search:SetPoint("TOPRIGHT", page, "TOP", -PAD / 2, -PAD + 4)
    page.title = UI.Text(page, 13, UI.ACCENT)
    page.title:SetPoint("TOPLEFT", PAD, -PAD - 2)
    page.note = UI.Text(page, 12, WARN)
    page.note:SetPoint("BOTTOMLEFT", PAD, 12)

    page:HookScript("OnShow", function()
        Auction.Claim(client)
        ns.ResetSearch()
        ns.Forget() -- there may be a new scan
        shown = {}
        ns.Refresh()
    end)
    page:HookScript("OnHide", function()
        hoverUntil = 0
        pending = false
        ns.ResetSearch()
        Auction.Release(client)
    end)
    page:HookScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) + elapsed
        if pending then
            ns.Refresh()
        elseif self.wait >= 0.5 then
            -- Timer refreshes trace one Tick, not their whole tree.
            local tick = D.Begin("Gear", "Tick", nil, "tick")
            ns.Refresh()
            D.Finish(tick)
        end
    end)
end

-- For OlsenForever.OnTrade, after the mail scan: a burst of changes is drawn once, on the next
-- frame. The search goes on from there as before, one row at a time.
function ns.Notify()
    if not (page and page:IsVisible()) then return end
    D.Count("Gear", pending and "RefreshesBatched" or "RefreshesQueued")
    pending = true
end

function ns.Refresh()
    if not (page and page:IsVisible()) then return end
    pending = false
    page.wait = 0
    D.Count("Gear", "Redraws")
    local refresh = D.Begin("Gear", "Refresh")
    local level = UnitLevel("player")
    local lists = D.Begin("Gear", "Lists")
    local now, groups, all = ns.Lists(view)
    D.Finish(lists, "Done")
    shown = all
    local update = D.Begin("Gear", "SearchUpdate")
    ns.UpdateSearch(all, GetTime() < hoverUntil, view == "kits" and ns.KitList() or nil)
    D.Finish(update, "Done")
    local render = D.Begin("Gear", "Render")
    local label, ready = ns.SearchState()
    page.search.label:SetText(label)
    page.search:SetEnabled(ready and #all > 0)
    page.search.label:SetAlpha(page.search:IsEnabled() and 1 or 0.5)
    page.title:SetText(("Better gear at level %d"):format(level))
    FillColumn(left, { { items = now } }, not ns.Covers(level) and "This page covers levels 10 to 49"
        or not ns.HasScan() and "Scan with Auctionator to see prices" or "Nothing worth buying at your level")
    if view == "kits" then ns.FillKits(right) else FillColumn(right, groups, EMPTY[view]) end
    for _, button in ipairs(choices) do UI.SetLit(button, button.view == view) end
    local _, _, remark = Auction.State(client, "gear")
    page.note:SetText(remark or "")
    D.Finish(render, "Done")
    D.Finish(refresh, "Done")
end
