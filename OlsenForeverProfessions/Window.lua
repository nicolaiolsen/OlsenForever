-- The guide window: a menu with the professions, the chosen one's step 0 or current step, and
-- the buttons.
local _, ns = ...
local UI, D = OlsenForever.UI, OlsenForever.Diagnostics

local WIDTH, PAD, ROW = 340, 12, 20
local INNER = WIDTH - PAD * 2
local PRODUCT = 32 -- the height of the row with what a step crafts
local STEP_BAR = INNER - PRODUCT - 4
local BACK = { 8 / 255, 8 / 255, 10 / 255, 0.95 }
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }

local window
local rows = {}

ns.Coins = UI.Coins

local function Paint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

local function SetUsable(button, usable)
    button:SetEnabled(usable)
    button.label:SetAlpha(usable and 1 or 0.5)
end

---------------------------------------------------------------- Which profession

-- The one you chose, else the first you can level now, else the first you have.
function ns.Selected()
    local guides = ns.ActiveGuides()
    for _, guide in ipairs(guides) do
        if guide.skill == ns.char.skill then return guide end
    end
    for _, guide in ipairs(guides) do
        if ns.CanLevel(guide) then return guide end
    end
    for _, guide in ipairs(guides) do
        if ns.Rank(guide) then return guide end
    end
    return guides[1]
end

local function Select(guide)
    ns.char.skill = guide.skill
    window.early = nil
    ns.UpdateMacro()
    ns.Refresh()
end

-- "Tailoring  150", in grey if you don't have the profession.
local function GuideLabel(guide)
    local rank = ns.Rank(guide)
    if rank then return guide.name .. "  " .. rank end
    return "|cff808080" .. guide.name .. "|r"
end

-- Your own professions first.
local function FillMenu(root)
    local function IsSelected(guide) return guide.skill == ns.Selected().skill end
    for _, known in ipairs({ true, false }) do
        for _, guide in ipairs(ns.ActiveGuides()) do
            if (ns.Rank(guide) ~= nil) == known then root:CreateRadio(GuideLabel(guide), IsSelected, Select, guide) end
        end
    end
end

-- The menu's button takes its text from the menu, so it is filled again when that changes.
local function RefreshMenu(guide)
    local label = GuideLabel(guide)
    if window.menuLabel == label then return end
    window.menuLabel = label
    window.menu:GenerateMenu()
end

---------------------------------------------------------------- Trainer line

-- What to see the trainers about: text, whether it can wait, and the first trainer. nil if
-- nothing.
local function TrainerNote(guide, rank, cap)
    local function From(tier)
        local trainer = ns.Trainer(guide, tier)
        return (" from %s in %s."):format(trainer.name, trainer.city)
    end
    if not rank then return "Learn " .. guide.name .. From(1), false, ns.Trainer(guide, 1) end
    if rank >= guide.to then return end

    local lines, first = {}, nil
    local missing, tooLow = ns.NextRank(guide)
    if missing and tooLow and rank >= cap then
        return ("%s needs character level %d. Then learn it%s"):format(missing.name, missing.level, From(missing.tier)), true
    elseif missing and not tooLow and rank >= missing.skill then
        first = missing.tier
        tinsert(lines, ("Learn %s before you pass %d%s"):format(missing.name, missing.cap, From(missing.tier)))
    end
    local ready, later = {}, nil -- ready: tier = { count, cost }
    for _, id in ipairs(ns.Unlearned(guide, rank, ns.IsKnown)) do
        if ns.LearnableAt(id) <= rank then
            local tier = ns.Tier(id)
            ready[tier] = ready[tier] or { count = 0, cost = 0 }
            ready[tier].count = ready[tier].count + 1
            ready[tier].cost = ready[tier].cost + ns.RECIPES[id].cost
        else
            later = later or id
        end
    end
    for tier = 1, 4 do
        local group = ready[tier]
        if group then
            first = first or tier
            tinsert(lines, ("%d recipe%s to learn now (about %s)%s"):format(group.count, group.count == 1 and "" or "s", ns.Coins(group.cost), From(tier)))
        end
    end
    if first then return table.concat(lines, "\n"), false, ns.Trainer(guide, first) end
    if later and ns.LearnableAt(later) - rank <= 10 then
        local tier = ns.Tier(later)
        return ("Coming up: learn %s at skill %d%s"):format(ns.RECIPES[later].name, ns.LearnableAt(later), From(tier)), true, ns.Trainer(guide, tier)
    end
end

-- On where the arrow leads, or on the trainer when it leads nowhere. Brings back an arrow you
-- closed.
local function Pin()
    local place = window.place or window.trainer
    if not place then return end
    window.early = not window.place and place or nil
    ns.PointArrow(place, true)
    if not C_Map.CanSetUserWaypointOnMap(place.map) then
        print("Professions: that map can't hold a pin. " .. place.name .. " is in " .. place.city .. ".")
        return
    end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(place.map, place.spots[1][1] / 100, place.spots[1][2] / 100))
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    print("Professions: map pin on " .. place.name .. " in " .. place.city .. ".")
end

-- Fills the craft button while a batch runs. Runs every frame, to move smoothly.
local function PaintProgress()
    D.Count("Professions", "ProgressPaints")
    local share = window.crafting and ns.CraftProgress(window.crafting)
    window.fill:SetShown(share ~= nil)
    if share then window.fill:SetWidth(math.max((INNER - 2) * share, 1)) end
end

---------------------------------------------------------------- Building

-- Shows the tooltip of frame.item while the mouse is on the frame.
-- An enchant makes no item, so it shows frame.spell.
local function GiveTooltip(frame)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.item then GameTooltip:SetItemByID(self.item) else GameTooltip:SetSpellByID(self.spell) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function MaterialRow(i)
    if rows[i] then return rows[i] end
    local row = CreateFrame("Frame", nil, window)
    row:SetSize(INNER, ROW)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = UI.Text(row, 12, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.count = UI.Text(row, 12, UI.TEXT)
    row.count:SetPoint("RIGHT")
    GiveTooltip(row)
    rows[i] = row
    return row
end

-- What a step crafts: its icon, and its name on a bar that shows how far through the step you
-- are.
local function CreateProduct()
    local product = CreateFrame("Frame", nil, window)
    product:SetSize(INNER, PRODUCT)
    product:SetPoint("TOPLEFT", PAD, -98)
    GiveTooltip(product)
    product.icon = product:CreateTexture(nil, "ARTWORK")
    product.icon:SetSize(PRODUCT, PRODUCT)
    product.icon:SetPoint("LEFT")
    product.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local bar = CreateFrame("Frame", nil, product)
    bar:SetSize(STEP_BAR, PRODUCT)
    bar:SetPoint("RIGHT")
    UI.Box(bar, { 0.075, 0.075, 0.082, 1 })
    product.fill = bar:CreateTexture(nil, "ARTWORK")
    product.fill:SetPoint("TOPLEFT", 1, -1)
    product.fill:SetPoint("BOTTOMLEFT", 1, 1)
    product.fill:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.22)
    product.name = UI.Text(bar, 13, UI.TEXT)
    product.name:SetPoint("LEFT", 8, 0)
    product.range = UI.Text(bar, 12, UI.SOFT)
    product.range:SetPoint("RIGHT", -8, 0)
    return product
end

local function SavePosition()
    window:StopMovingOrSizing()
    window:SetUserPlaced(false) -- the position is saved here, not by the game per character
    ns.db.x, ns.db.y = window:GetLeft(), window:GetTop()
end

local function Create()
    UI.UseAccent()
    window = CreateFrame("Frame", "OlsenForeverProfessionsFrame", UIParent)
    window:Hide()
    window:SetSize(WIDTH, 200)
    if ns.db.x then
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", ns.db.x, ns.db.y)
    else
        window:SetPoint("TOPLEFT", UIParent, "CENTER", 200, 200)
    end
    window:SetFrameStrata("HIGH")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", SavePosition)
    UI.Box(window, BACK)

    local title = UI.Text(window, 13, UI.ACCENT)
    title:SetPoint("TOPLEFT", PAD, -11)
    title:SetText("Profession Guide")
    local close = CreateFrame("Button", nil, window)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -4, -4)
    UI.HoverWash(close)
    local x = UI.Text(close, 14, UI.SOFT)
    x:SetPoint("CENTER")
    x:SetText("x")
    close:SetScript("OnClick", function() window:Hide() end)

    window.menu = UI.CreateDropdown(window, INNER, FillMenu)
    window.menu:SetPoint("TOPLEFT", PAD, -34)

    window.skill = UI.Text(window, 12, UI.SOFT)
    window.skill:SetPoint("TOPLEFT", PAD, -66)
    window.step = UI.Text(window, 12, UI.SOFT)
    window.step:SetPoint("TOPRIGHT", -PAD, -66)

    local track = CreateFrame("Frame", nil, window)
    track:SetSize(INNER, 6)
    track:SetPoint("TOPLEFT", PAD, -82)
    UI.Box(track, { 0.075, 0.075, 0.082, 1 })
    window.bar = track:CreateTexture(nil, "ARTWORK")
    window.bar:SetPoint("LEFT", 1, 0)
    window.bar:SetHeight(4)
    window.bar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)

    window.recipe = UI.Text(window, 14, UI.TEXT)
    window.recipe:SetPoint("TOPLEFT", PAD, -98)
    window.range = UI.Text(window, 12, UI.SOFT)
    window.range:SetPoint("TOPRIGHT", -PAD, -99)

    window.product = CreateProduct()

    window.view = UI.CreateButton(window, INNER, "", function()
        ns.char.all = not ns.char.all
        ns.Refresh()
    end)
    window.craft = UI.CreateButton(window, INNER, "", function()
        window.craft.press()
        ns.Refresh()
    end)
    window.craft:SetHeight(32)
    window.fill = window.craft:CreateTexture(nil, "ARTWORK")
    window.fill:SetPoint("TOPLEFT", 1, -1)
    window.fill:SetPoint("BOTTOMLEFT", 1, 1)
    window.fill:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.45)
    window.fill:Hide()
    window.skip = UI.CreateButton(window, INNER, "Skip this one for now", function()
        ns.SkipAuction(ns.Selected())
        ns.Refresh()
    end)
    window.start = UI.CreateButton(window, INNER, "", function()
        ns.Start(ns.Selected())
        ns.Refresh()
    end)
    window.shop = UI.CreateButton(window, INNER, "", function()
        ns.Buy()
        ns.Refresh()
    end)
    window.shop:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("This buys")
        for _, line in ipairs(self.lines or {}) do GameTooltip:AddLine(line, 1, 1, 1) end
        GameTooltip:Show()
    end)
    window.shop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.note = UI.Text(window, 12, WARN)
    window.note:SetWidth(INNER - 78)
    window.note:SetJustifyH("LEFT")
    window.pin = UI.CreateButton(window, 70, "Map pin", Pin)

    -- Walking up to an anvil fires no event, so the window looks for itself.
    window:SetScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) + elapsed
        if self.wait >= 0.5 then
            -- Timer refreshes trace one Tick, not their whole tree.
            local tick = D.Begin("Professions", "Tick", nil, "tick")
            ns.Refresh()
            D.Finish(tick)
        end
        PaintProgress()
    end)
    window:SetScript("OnShow", function() ns.Refresh() end)
    window:SetScript("OnHide", function() ns.PointArrow(nil) end)
end

---------------------------------------------------------------- Filling it in

-- Materials from y down. entry.short is only there in step 0. Returns the new y.
local function FillMaterials(list, y)
    for i, entry in ipairs(list) do
        local row = MaterialRow(i)
        local have, mail = entry.bags, entry.mail
        row.item = entry.item
        row:SetPoint("TOPLEFT", PAD, -y)
        row.icon:SetTexture(C_Item.GetItemIconByID(entry.item))
        row.name:SetText(ns.ITEMS[entry.item] .. (ns.VENDOR[entry.item] and " (vendor)" or ""))
        row.count:SetText((mail > 0 and ("%d + %d in mail"):format(have, mail) or have) .. " / " .. entry.need)
        local enough = have + mail >= entry.need
        if entry.short then enough = entry.short == 0 end
        Paint(row.count, enough and (have < entry.need and mail > 0 and WARN or GOOD) or LOW)
        row:Show()
        y = y + ROW
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    return y
end

-- Puts a button at y if it has a label. Returns the new y.
local function PlaceButton(button, label, usable, y)
    button:SetShown(label ~= nil)
    if not label then return y end
    button:SetPoint("TOPLEFT", PAD, -y)
    button.label:SetText(label)
    SetUsable(button, usable == true)
    return y + button:GetHeight() + 6
end

local function PlaceShop(y)
    local label, lines, usable = ns.ShopState()
    window.shop.lines = lines
    return PlaceButton(window.shop, label, usable, y)
end

local function PlaceNote(text, color, hasPin, y)
    window.note:SetShown(text ~= nil)
    window.pin:SetShown(hasPin)
    if text then
        window.note:SetPoint("TOPLEFT", PAD, -y - 2)
        window.note:SetText(text)
        Paint(window.note, color)
        window.pin:SetPoint("TOPRIGHT", -PAD, -y - 2)
        y = y + math.max(window.note:GetStringHeight(), 24) + 6
    end
    window:SetHeight(y + 6)
end

local function SetHeading(skill, step, title, range, share)
    window.skill:SetText(skill)
    window.step:SetText(step)
    window.recipe:SetText(title)
    window.range:SetText(range)
    window.bar:SetWidth(math.max((INNER - 2) * math.min(share, 1), 1))
end

---------------------------------------------------------------- Buying: step 0, or later at the auction house

-- How far through the guide you are, 0 to 1.
function ns.Progress(guide)
    local from = guide.from > 1 and guide.from or 0
    return math.max((ns.Rank(guide) or 0) - from, 0) / (guide.to - from)
end

local function RefreshStock(guide, list, left, needs)
    local rank, ready = ns.Rank(guide), 0
    for _, entry in ipairs(list) do
        if entry.short == 0 then ready = ready + 1 end
    end
    local first = ns.OnStepZero(guide)
    SetHeading(rank and ("Skill %d / %d"):format(rank, guide.to) or "Not learned",
        first and ("Step 0 of %d"):format(#guide.steps) or "", first and "Buy materials" or "Restock",
        ("%d of %d ready"):format(ready, #list), #list == 0 and 1 or ready / #list)
    window.view:Hide()
    window.product:Hide()
    local y = FillMaterials(list, 122) + 8

    local label, usable, remark, canSkip
    if ns.IsAuctionOpen() then label, usable, remark, canSkip = ns.AuctionState(guide) end
    window.craft.press = function() ns.PressAuction(guide) end
    window.crafting = nil
    if not label then
        if left.auction > 0 then
            label = "Open the auction house"
        elseif #needs.collect > 0 then
            label = "Collect from the mailbox"
        elseif left.vendor > 0 then
            label = "Visit " .. (window.place and window.place.name or "a trade goods vendor")
        end
    end
    y = PlaceButton(window.craft, label, usable, y)
    y = PlaceButton(window.skip, canSkip and "Skip this one for now" or nil, true, y)
    y = PlaceShop(y)
    y = PlaceButton(window.start, first and "Start crafting with what I have" or nil, true, y)

    local lines = {}
    if remark then tinsert(lines, remark) end
    if ns.IsTooLow(guide) then
        tinsert(lines, ("This guide starts at skill %d."):format(guide.from))
    end
    local missing, tooLow = ns.NextRank(guide)
    if tooLow and rank >= missing.cap then
        tinsert(lines, ("%s needs character level %d, so there is no hurry."):format(missing.name, missing.level))
    end
    if first and guide.trip then tinsert(lines, guide.trip) end
    if left.auction > 0 then
        local cost = left.cost > 0 and (", about " .. ns.Coins(math.floor(left.cost / 100) * 100)) or ""
        tinsert(lines, ("Auction house: %d to buy%s"):format(left.auction, cost))
    end
    if left.skipped > 0 then tinsert(lines, ("Skipped: %d"):format(left.skipped)) end
    if #needs.collect > 0 then
        tinsert(lines, "Mailbox: collect at least " .. ns.ListItems(needs.collect) .. ". The rest can wait there")
    end
    if left.vendor > 0 then tinsert(lines, ("Vendor: %d to buy"):format(left.vendor)) end
    PlaceNote(#lines > 0 and table.concat(lines, "\n") or nil, WARN, window.place ~= nil and #lines > 0, y)
end

---------------------------------------------------------------- A step

-- What the step is short of or has waiting in the mail, or nil.
local function NeedsNote(guide, needs)
    if #needs.buy > 0 then
        local text = "Short for this step: " .. ns.ListItems(needs.buy) .. "."
        for _, need in ipairs(needs.buy) do
            if need.kept then
                return text .. " What your other profession needs is not counted."
            end
        end
        return text
    end
    if #needs.collect > 0 then return "Waiting in your mail: " .. ns.ListItems(needs.collect) .. "." end
end

-- Shows what the step crafts next. share = how far through the step, 0 to 1.
local function FillProduct(craft, range, share)
    local product, recipe = window.product, ns.RECIPES[craft.recipe]
    product.item, product.spell = recipe.makes, craft.recipe
    product.icon:SetTexture(ns.CraftIcon(craft.recipe))
    product.name:SetText(recipe.name)
    product.range:SetText(range)
    product.fill:SetShown(share > 0)
    if share > 0 then product.fill:SetWidth((STEP_BAR - 2) * math.min(share, 1)) end
end

local seenStep = {} -- by guide: the step number last shown, for diagnostics

local function RefreshStep(guide, needs)
    local rank, cap = ns.Rank(guide)
    local plan = ns.PlanRank(guide)
    local step, number = ns.CurrentStep(guide, plan)
    if number then
        if seenStep[guide] and number > seenStep[guide] then
            D.Event("info", "Professions", "StepAdvanced", nil, number)
        end
        seenStep[guide] = number
    end
    if step then
        local craft = ns.NextCraft(guide, plan, ns.Count, cap)
        local from = number > 1 and guide.steps[number - 1].to or guide.from
        FillProduct(craft, craft.target and ("%d to %d"):format(from, step.to) or "part for this step",
            (plan - from) / (step.to - from))
    end
    window.product:SetShown(step ~= nil)
    SetHeading(rank and ("Skill %d / %d"):format(rank, guide.to) or "Not learned",
        step and ("Step %d of %d"):format(number, #guide.steps) or "", step and "" or "Finished", "", ns.Progress(guide))

    local y = PlaceButton(window.view, step and rank and (ns.char.all and "Materials: all to " .. guide.to or "Materials: this step") or nil, true, step and 98 + PRODUCT + 8 or 122)
    y = FillMaterials(rank and ns.StepMaterials(guide, ns.char.all) or {}, y) + 8

    local label, craft = ns.CraftState(guide)
    window.craft.press = function() ns.Press(guide) end
    y = PlaceButton(window.craft, label, craft ~= nil, y)
    window.crafting = guide
    if ns.CraftProgress(guide) then window.craft.label:SetAlpha(1) end -- readable on the fill
    window.skip:Hide()
    window.start:Hide()
    y = PlaceShop(y)

    local lines, color = {}, WARN
    local needsNote = rank and NeedsNote(guide, needs)
    if needsNote then
        tinsert(lines, needsNote)
        if #needs.buy > 0 then color = LOW end
    end
    local span = D.Begin("Professions", "TrainerNote")
    local trainerNote, early, trainer = TrainerNote(guide, rank, cap)
    D.Finish(span, "Done")
    window.trainer = trainer
    if trainerNote then
        tinsert(lines, trainerNote)
        if early and not needsNote then color = UI.SOFT end
    end
    if not step then lines[1] = "This guide ends at " .. guide.to .. "." end
    PlaceNote(#lines > 0 and table.concat(lines, "\n") or nil, color,
        step ~= nil and (window.place ~= nil or trainerNote ~= nil), y)
end

---------------------------------------------------------------- Showing

function ns.Refresh()
    if not (window and window:IsShown()) then return end
    window.wait = 0
    local refresh = D.Begin("Professions", "Refresh")
    local guide = ns.Selected()
    local span = D.Begin("Professions", "ShoppingList")
    local list = ns.ShoppingList(guide)
    D.Finish(span, "Done")
    span = D.Begin("Professions", "AuctionUpdate")
    ns.UpdateAuction(guide, list)
    D.Finish(span, "Done")
    span = D.Begin("Professions", "StockNeeds")
    local left, needs = ns.StockLeft(guide, list), ns.StepNeeds(guide)
    D.Finish(span, "Done")
    ns.CheckStepZero(guide, left, needs)
    ns.TellShortage(guide, needs)

    local there
    span = D.Begin("Professions", "Destination")
    window.place, there = ns.Destination(guide, left, needs)
    D.Finish(span, "Done")
    if window.place or ns.IsOpen("trainer") then window.early = nil end
    span = D.Begin("Professions", "Arrow")
    ns.PointArrow(not there and (window.place or window.early) or nil)
    D.Finish(span, "Done")

    RefreshMenu(guide)
    if ns.OnStepZero(guide) or ns.IsAuctionOpen() and left.auction + left.skipped > 0 then
        span = D.Begin("Professions", "RenderStock")
        RefreshStock(guide, list, left, needs)
    else
        span = D.Begin("Professions", "RenderStep")
        RefreshStep(guide, needs)
    end
    D.Finish(span, "Done")
    D.Finish(refresh, "Done")
end

-- Opens the window, on a profession if given.
function ns.Show(guide)
    if not window then Create() end
    if guide then ns.char.skill = guide.skill end
    window:Show()
    ns.Refresh()
end

function ns.Toggle()
    if window and window:IsShown() then window:Hide() else ns.Show() end
end
