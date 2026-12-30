-- The page in the auction house: the enchants on the left, as in the game's Enchanting window, and
-- on the right the chosen one with its materials to buy, what they cost and the suggested tip.
local _, ns = ...
local UI, Auction = OlsenForever.UI, OlsenForever.Auction
local D = OlsenForever.Diagnostics

local PAD, LEFT = 16, 290 -- LEFT is the width of the list
local BOTTOM = 12
local BAR, LINE = 25, 20 -- heights in the list: a category and an enchant
local ROW, ROWS_TOP, BUY = 36, 114, 100 -- a material's height, where they start, its button's width
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }
local GOLD, WHITE = { 1, 0.82, 0 }, { 1, 1, 1 }

local client = { name = "the Enchants page" }
local page, search, list, detail
local bars, lines = {}, {} -- the list's frames, by category name and by enchant key
local rows = {} -- the materials
local pending -- the trigger of a refresh waiting for the next frame, the strongest of a burst
local drawn -- { key, pinned, expires } of the last full redraw, which a price redraw keeps
-- These change only prices and lookups, so the list and the enchant's text can stay. Anything
-- else, including purchases, bags, mail and every click, redraws the whole page.
local PRICES_ONLY = {
    Timer = true, COMMODITY_SEARCH_RESULTS_UPDATED = true, COMMODITY_SEARCH_RESULTS_ADDED = true,
    ITEM_SEARCH_RESULTS_UPDATED = true, AUCTION_HOUSE_THROTTLED_SYSTEM_READY = true,
    AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = true, AUCTION_HOUSE_BROWSE_RESULTS_ADDED = true,
    ITEM_KEY_ITEM_INFO_RECEIVED = true, COMMODITY_PRICE_UPDATED = true,
    COMMODITY_PRICE_UNAVAILABLE = true, COMMODITY_PURCHASE_FAILED = true, AUCTION_HOUSE_SHOW_ERROR = true,
}

local function Paint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

-- Without the coppers once there is silver, as these are estimates.
local function About(copper)
    return "about " .. UI.Coins(copper >= 100 and copper - copper % 100 or copper)
end

-- What is short of an enchant, for the shared buying code. What was already handed over is not
-- bought again: only what is still to give counts, so at the weapon step nothing is short.
local function Needs(enchant)
    local needs = {}
    for _, mat in ipairs(enchant and enchant.mats or {}) do
        if not mat.theirs then
            local bags, mail = ns.Have(mat)
            tinsert(needs, {
                item = mat.item, need = mat.need, give = ns.StillToGive(enchant, mat), bags = bags, mail = mail,
                short = math.max(ns.StillToGive(enchant, mat) - bags - mail, 0),
                one = true, -- keeps a price coming for the tip, also when nothing is short
            })
        end
    end
    return needs
end

-- Keeps the prices, so that the tip is still known at the enchanter.
local function SavePrices(needs)
    for _, entry in ipairs(needs) do
        local _, price = Auction.OneState(client, entry.item)
        if price then ns.char.prices[entry.item] = price end
    end
end

-- Buying for an enchant starts tracking it, but never takes over from another one. This can run
-- inside ns.Refresh, which then runs once more: by then something is tracked, so it ends there.
function client.onBought(key)
    if ns.Pinned() then return end
    for _, category in ipairs(ns.CATEGORIES) do
        for _, enchant in ipairs(category.enchants) do
            if enchant.key == key then
                ns.Pin(enchant)
                return
            end
        end
    end
end

---------------------------------------------------------------- The list

-- What is typed in the search box, "" when nothing is.
local function Query()
    return strtrim(search:GetText() or ""):lower()
end

local function IsFolded(category)
    return ns.char.folded ~= nil and ns.char.folded[category.name] == true
end

local function ToggleFold(category)
    if Query() ~= "" then return end -- a search shows its matches in any case
    ns.char.folded = ns.char.folded or {}
    ns.char.folded[category.name] = not IsFolded(category) or nil
    ns.Refresh()
end

local function CreateSearch(parent)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetHeight(24)
    box:SetPoint("TOPLEFT", 8, -8)
    box:SetPoint("TOPRIGHT", -8, -8)
    UI.Box(box, { 30 / 255, 30 / 255, 33 / 255, 1 })
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", 6, -1)
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetVertexColor(0.6, 0.6, 0.6)
    local placeholder = UI.Text(box, 12, UI.SOFT)
    placeholder:SetPoint("LEFT", 24, 0)
    placeholder:SetText("Search")
    box:SetFont(placeholder:GetFont()) -- the one all other text has
    box:SetTextColor(1, 1, 1)
    box:SetTextInsets(24, 6, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self)
        placeholder:SetShown(self:GetText() == "")
        list.offset = 0
        ns.Refresh()
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    return box
end

local function CreateBar(category)
    local bar = CreateFrame("Button", nil, list.sheet)
    bar:SetHeight(BAR)
    UI.Box(bar, { 10 / 255, 10 / 255, 11 / 255, 1 })
    UI.HoverWash(bar)
    bar.name = UI.Text(bar, 12, GOLD)
    bar.name:SetPoint("LEFT", 8, 0)
    bar.name:SetText(category.name)
    local minus = bar:CreateTexture(nil, "ARTWORK")
    minus:SetSize(12, 3)
    minus:SetPoint("RIGHT", -8, 0)
    minus:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    bar.upright = bar:CreateTexture(nil, "ARTWORK") -- makes the minus a plus
    bar.upright:SetSize(3, 12)
    bar.upright:SetPoint("CENTER", minus, "CENTER")
    bar.upright:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    bar:SetScript("OnClick", function() ToggleFold(category) end)
    return bar
end

local function CreateLine(enchant)
    local line = CreateFrame("Button", nil, list.sheet)
    line:SetHeight(LINE)
    line.chosen = line:CreateTexture(nil, "BACKGROUND")
    line.chosen:SetAllPoints()
    line.chosen:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.35)
    UI.HoverWash(line)
    line.name = UI.Text(line, 12, WHITE)
    line.name:SetPoint("LEFT", 20, 0)
    line.name:SetPoint("RIGHT", -60, 0)
    line.name:SetJustifyH("LEFT")
    line.name:SetWordWrap(false)
    line.name:SetText(enchant.label)
    line.tracked = UI.Text(line, 11, UI.ACCENT)
    line.tracked:SetPoint("RIGHT", -8, 0)
    line.tracked:SetText("Tracked")
    line:SetScript("OnClick", function()
        search:ClearFocus()
        ns.View(enchant)
    end)
    line:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(enchant.spell)
        GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return line
end

local function CreateList()
    local box = CreateFrame("Frame", nil, page)
    box:SetPoint("TOPLEFT", PAD, -PAD)
    box:SetPoint("BOTTOMLEFT", PAD, BOTTOM)
    box:SetWidth(LEFT)
    UI.Box(box, { 19 / 255, 19 / 255, 21 / 255, 1 })
    list = UI.CreateScroller(box, LINE * 3)
    list:SetPoint("TOPLEFT", 8, -40)
    list:SetPoint("BOTTOMRIGHT", -12, 8) -- leaves room for the scroller's thumb
    list.empty = UI.Text(list.sheet, 12, UI.SOFT)
    list.empty:SetPoint("TOPLEFT", 8, -6)
    list.empty:SetText("No enchant by that name")
    search = CreateSearch(box)
    for _, category in ipairs(ns.CATEGORIES) do
        bars[category.name] = CreateBar(category)
        for _, enchant in ipairs(category.enchants) do lines[enchant.key] = CreateLine(enchant) end
    end
end

-- Each category and enchant has its own frame, so a refresh never puts another one under the mouse.
local function FillList(viewed, pinned)
    local query, width, y = Query(), list:GetWidth(), 0
    local function Place(frame, height)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", 0, -y)
        frame:SetWidth(width)
        frame:Show()
        y = y + height
    end
    list.sheet:SetWidth(width)
    for _, category in ipairs(ns.CATEGORIES) do
        local bar, matches, hasMatch = bars[category.name], {}, false
        for _, enchant in ipairs(category.enchants) do
            if enchant.label:lower():find(query, 1, true) then
                matches[enchant.key], hasMatch = true, true
            end
        end
        local isOpen = query ~= "" or not IsFolded(category)
        bar.upright:SetShown(not isOpen)
        if hasMatch then Place(bar, BAR + 2) else bar:Hide() end
        for _, enchant in ipairs(category.enchants) do
            local line = lines[enchant.key]
            line.chosen:SetShown(enchant == viewed)
            line.tracked:SetShown(enchant == pinned)
            if isOpen and matches[enchant.key] then Place(line, LINE) else line:Hide() end
        end
        if hasMatch then y = y + 4 end
    end
    list.empty:SetShown(y == 0)
    list.content = y
    list.sheet:SetHeight(math.max(y, 1))
    list:Scroll(list.offset)
end

---------------------------------------------------------------- The materials

local function CreateRow(i)
    local row = CreateFrame("Frame", nil, detail)
    row:SetHeight(ROW)
    row:SetPoint("TOPLEFT", 0, -ROWS_TOP - (i - 1) * ROW)
    row:SetPoint("TOPRIGHT", 0, -ROWS_TOP - (i - 1) * ROW)
    local line = row:CreateTexture(nil, "BACKGROUND")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.07)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.buy = UI.CreatePriceButton(row, BUY, ROW - 6, function()
        Auction.Press(client, row.key, row.item)
        ns.Refresh()
    end)
    row.buy:SetPoint("RIGHT")
    row.name = UI.Text(row, 13, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 7)
    row.name:SetPoint("RIGHT", row.buy, "LEFT", -8, 7)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.count = UI.Text(row, 11, UI.SOFT)
    row.count:SetPoint("LEFT", row.icon, "RIGHT", 8, -8)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function FillBuy(row, entry)
    local text, usable, high, amount, total
    if entry then text, usable, high, amount, total = Auction.ItemState(client, entry.item) end
    row.buy:SetShown(text ~= nil)
    if not text then return end
    local label = "Buy " .. (amount or entry.short)
    if text == "Sure?" then label, text = text, UI.Coins(total) end
    row.buy:Fill(label, text, usable, high)
end

local function FillCount(row, entry)
    if not entry then
        row.count:SetText("The enchanter brings this one")
        Paint(row.count, WARN)
    else
        -- Counted against what is still to give. What was handed over is said, not counted.
        local given = entry.need - entry.give
        local mail = entry.mail > 0 and (", %d in mail"):format(entry.mail) or ""
        if entry.give == 0 and given > 0 then
            row.count:SetText("Handed over")
        else
            row.count:SetText(entry.bags + entry.mail .. "/" .. entry.give .. mail
                .. (given > 0 and (", %d handed over"):format(given) or ""))
        end
        Paint(row.count, entry.short > 0 and (Auction.IsSkipped(row.key, row.item) and UI.SOFT or LOW)
            or entry.bags < entry.give and WARN or GOOD)
    end
end

-- With `pricesOnly` the rows are already there, for the same enchant: only buttons and counts.
local function FillRows(enchant, needs, pricesOnly)
    local byItem = {}
    for _, entry in ipairs(needs) do byItem[entry.item] = entry end
    for i, mat in ipairs(enchant.mats) do
        rows[i] = rows[i] or CreateRow(i)
        local row, entry = rows[i], byItem[mat.item]
        if not pricesOnly then
            row.item, row.key = mat.item, enchant.key
            row.icon:SetTexture(C_Item.GetItemIconByID(mat.item) or 134400)
            row.name:SetText(mat.need .. " " .. mat.name)
        end
        FillBuy(row, entry)
        FillCount(row, entry)
        if not pricesOnly then row:Show() end
    end
    if not pricesOnly then
        for i = #enchant.mats + 1, #rows do rows[i]:Hide() end
    end
end

---------------------------------------------------------------- The chosen enchant

local function ToggleTrack()
    local enchant = ns.Viewed()
    if not enchant then return end
    if enchant == ns.Pinned() then
        ns.char.view = enchant.key -- it may be here only because it is tracked; keep it on the page
        ns.Unpin()
    else
        ns.Pin(enchant)
    end
end

-- Icon, name, Track button and description.
local function CreateTop()
    detail.icon = detail:CreateTexture(nil, "ARTWORK")
    detail.icon:SetSize(44, 44)
    detail.icon:SetPoint("TOPLEFT")
    detail.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    detail.track = UI.CreateButton(detail, 110, "", ToggleTrack)
    detail.track:SetPoint("TOPRIGHT")
    detail.title = UI.Text(detail, 15, GOLD)
    detail.title:SetPoint("LEFT", detail, "TOPLEFT", 54, -22) -- the middle of the icon
    detail.title:SetPoint("RIGHT", detail, "TOPRIGHT", -120, -22)
    detail.title:SetJustifyH("LEFT")
    detail.about = UI.Text(detail, 12, UI.TEXT)
    detail.about:SetPoint("TOPLEFT", 0, -50)
    detail.about:SetPoint("TOPRIGHT", 0, -50)
    detail.about:SetHeight(42) -- three lines
    detail.about:SetJustifyH("LEFT")
    detail.about:SetJustifyV("TOP")
    local header = UI.Text(detail, 13, GOLD)
    header:SetPoint("TOPLEFT", 0, -96)
    header:SetText("Reagents:")
end

-- From the bottom up: the note, the buttons that buy, and the line with the cost and the tip.
local function CreateBottom()
    detail.note = UI.Text(detail, 11, WARN)
    detail.note:SetPoint("BOTTOMLEFT")
    detail.note:SetPoint("BOTTOMRIGHT")
    detail.note:SetHeight(28) -- two lines
    detail.note:SetJustifyH("LEFT")
    detail.note:SetJustifyV("TOP")

    detail.skip = UI.CreateButton(detail, 80, "Skip", function()
        local enchant = ns.Viewed()
        if enchant then Auction.Skip(client, enchant.key) end
        ns.Refresh()
    end)
    detail.skip:SetHeight(30)
    detail.skip:SetPoint("BOTTOMRIGHT", 0, 32)
    detail.buy = UI.CreateButton(detail, 380, "", function()
        local enchant = ns.Viewed()
        if enchant then Auction.Press(client, enchant.key) end
        ns.Refresh()
    end)
    detail.buy:SetHeight(30)
    detail.buy:SetPoint("BOTTOMLEFT", 0, 32)
    detail.buy:SetPoint("BOTTOMRIGHT", -86, 32) -- beside Skip

    detail.cost = UI.Text(detail, 12, UI.TEXT)
    detail.cost:SetPoint("LEFT", detail, "BOTTOMLEFT", 0, 78)
    detail.cost:SetPoint("RIGHT", detail, "BOTTOMRIGHT", 0, 78)
    detail.cost:SetJustifyH("LEFT")
    detail.cost:SetWordWrap(false)
end

local function CreateDetail()
    detail = CreateFrame("Frame", nil, page)
    detail:SetPoint("TOPLEFT", PAD + LEFT + PAD, -PAD)
    detail:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    CreateTop()
    CreateBottom()
    page.hint = UI.Text(page, 13, UI.SOFT)
    page.hint:SetPoint("CENTER", detail, "CENTER")
    page.hint:SetText("Choose an enchant on the left")
end

local function FillCost(enchant)
    local cost, tip = ns.Cost(enchant), ns.Tip(enchant)
    detail.cost:SetText(("|cffadadadMaterials:|r %s   |cffadadadSuggested tip:|r %s"):format(
        cost and About(cost) or "No price yet", tip and UI.Coins(tip) or "No price yet"))
end

local function FillFacts(enchant, isTracked)
    detail.icon:SetTexture(C_Spell.GetSpellTexture(enchant.spell) or 136244)
    detail.title:SetText(enchant.fullName)
    detail.about:SetText(ns.Description(enchant))
    detail.track.label:SetText(isTracked and "Stop tracking" or "Track")
    FillCost(enchant)
end

-- The button that goes down the list, Skip, and the note under them.
local function FillBuying(enchant, needs)
    local label, usable, remark, canSkip = Auction.State(client, enchant.key)
    detail.buy.label:SetText(label or "You have all the materials")
    detail.buy:SetEnabled(usable == true)
    detail.buy.label:SetAlpha(usable and 1 or 0.5)
    detail.skip:SetShown(canSkip == true)

    local missing, cost = Auction.Left(enchant.key, needs)
    local notes = {}
    if remark then tinsert(notes, remark) end
    if missing > 0 then
        tinsert(notes, ("%d left%s"):format(missing, cost > 0 and ", " .. About(cost) or ""))
    end
    detail.note:SetText(table.concat(notes, "\n"))
end

---------------------------------------------------------------- The page

-- Fills the page when it is first opened.
function ns.BuildPage(frame)
    page = frame
    CreateList()
    CreateDetail()
    page:HookScript("OnShow", function()
        Auction.Claim(client)
        ns.Refresh()
    end)
    page:HookScript("OnHide", function()
        search:ClearFocus() -- or it would go on taking your keys
        pending, drawn = nil, nil
        Auction.Release(client)
    end)
    page:HookScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) + elapsed
        if pending then
            ns.Refresh(pending)
        elseif self.wait >= 0.5 then
            -- Timer refreshes trace one Tick, not their whole tree.
            local tick = D.Begin("Enchants", "Tick", nil, "tick")
            ns.Refresh("Timer")
            D.Finish(tick)
        end
    end)
end

-- A refresh of the whole page wins over one of prices. nil is the whole page.
local function Stronger(trigger, other)
    if PRICES_ONLY[trigger] and other then return other end
    return trigger
end

-- For OlsenForever.OnTrade: a burst of changes is drawn once, on the next frame.
function ns.Notify(event)
    if not (page and page:IsVisible()) then return end
    D.Count("Enchants", pending and "RefreshesBatched" or "RefreshesQueued")
    pending = pending and Stronger(pending, event) or event
end

-- Without a trigger, as from clicks and the tracker, it redraws the whole page.
function ns.Refresh(trigger)
    if not (page and page:IsVisible()) then return end
    trigger, pending = Stronger(trigger, pending), nil
    page.wait = 0
    local refresh = D.Begin("Enchants", "Refresh")
    local enchant = ns.Viewed()
    local key, needs = enchant and enchant.key or "none", Needs(enchant)
    if page.key ~= key then
        -- Claiming anew drops the price that was being looked up for the other enchant, which
        -- would hold up this one's for some seconds.
        page.key = key
        Auction.Release(client)
        Auction.Claim(client)
    end
    local update = D.Begin("Enchants", "AuctionUpdate")
    Auction.Update(client, key, needs, true)
    D.Finish(update, "Done")
    local render = D.Begin("Enchants", "Render")
    SavePrices(needs)

    local pinned = ns.Pinned() -- only now, as the update can start tracking
    -- Prices alone keep the list, the text and the rows of the same enchant. Silent changes,
    -- such as a spell description that loads late, still show within ten seconds.
    local pricesOnly = PRICES_ONLY[trigger] and enchant ~= nil and drawn ~= nil and drawn.key == key
        and drawn.pinned == pinned and GetTime() < drawn.expires
    D.Count("Enchants", pricesOnly and "PriceRedraws" or "Redraws")
    if pricesOnly then
        FillCost(enchant)
        FillRows(enchant, needs, true)
        FillBuying(enchant, needs)
    else
        drawn = { key = key, pinned = pinned, expires = GetTime() + 10 }
        FillList(enchant, pinned)
        detail:SetShown(enchant ~= nil)
        page.hint:SetShown(enchant == nil)
        if enchant then
            FillFacts(enchant, enchant == pinned)
            FillRows(enchant, needs)
            FillBuying(enchant, needs)
        end
    end
    D.Finish(render, "Done")
    D.Finish(refresh, "Done")
end
