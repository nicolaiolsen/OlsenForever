-- The Consumables tab in the Olsen Forever window, startup, and the tab in the auction house.
local ADDON, ns = ...
local UI = OlsenForever.UI

local ROW, HEIGHT, GAP = 22, 330, 20 -- of the two lists of types

---------------------------------------------------------------- Settings

-- A type of consumable, with an arrow to the other list. The whole line is the button.
local function CreateType(column, onList)
    local row = CreateFrame("Button", nil, column.page)
    row:SetHeight(ROW)
    UI.HoverWash(row)
    local arrow = UI.Text(row, 13, UI.ACCENT)
    arrow:SetPoint(onList and "RIGHT" or "LEFT", onList and -4 or 4, 0)
    arrow:SetText(onList and ">" or "<")
    row.label = UI.Text(row, 12, UI.TEXT)
    row.label:SetPoint("LEFT", onList and 4 or 20, 0)
    row:SetScript("OnClick", function()
        ns.Move(row.name, not onList)
        column.refresh()
        ns.Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item) -- the one for your level
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function FillTypes(column, types, onList)
    column.page:SetWidth(column.width)
    for i, entry in ipairs(types) do
        column.rows[i] = column.rows[i] or CreateType(column, onList)
        local row = column.rows[i]
        row.name, row.item = entry.name, entry.item
        row.label:SetText(entry.label)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        row:SetWidth(column.width)
        row:Show()
    end
    for i = #types + 1, #column.rows do column.rows[i]:Hide() end
    column.content = #types * ROW
    column.page:SetHeight(math.max(column.content, 1))
    column:Scroll(column.offset)
end

local function AddFocus(page)
    local focuses = ns.Focuses()
    if #focuses < 2 then return end
    page:AddHeader("Focus")
    page.height = page.height + 4
    for i, focus in ipairs(focuses) do
        local button = UI.CreateButton(page, 120, focus.label, function()
            ns.char.focus = focus.key
            page:Refresh()
            ns.Refresh()
        end)
        button:SetPoint("TOPLEFT", (i - 1) * 128, -page.height)
        tinsert(page.refreshers, function()
            local color = ns.Focus() == focus and UI.ACCENT or UI.SOFT
            button.label:SetTextColor(color[1], color[2], color[3])
        end)
    end
    page.height = page.height + 28
end

local function AddTypes(page)
    page:AddHeader("On your list")
    local width = (UI.PAGE_WIDTH - GAP) / 2
    local title = UI.Text(page, 13, UI.ACCENT)
    title:SetPoint("TOPLEFT", width + GAP, -page.height + 18) -- beside the header
    title:SetText("Other")
    local mine, others = ns.CreateColumn(page), ns.CreateColumn(page)
    for i, column in ipairs({ mine, others }) do
        column.width = width
        column:SetSize(width, HEIGHT)
        column:SetPoint("TOPLEFT", (i - 1) * (width + GAP), -page.height)
        column.refresh = function() page:Refresh() end
    end
    page.height = page.height + HEIGHT
    tinsert(page.refreshers, function()
        local listed, rest = ns.Types()
        FillTypes(mine, listed, true)
        FillTypes(others, rest, false)
    end)
end

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        if not ns.HasList() then
            page:AddHeader("There is no list for your class yet")
            return
        end
        AddFocus(page)
        AddTypes(page)
        page:AddButtons({ "Reset lists", function()
            wipe(ns.char.lists)
            ns.Refresh()
        end }, { "Reset amounts", function()
            wipe(ns.char.amounts)
            wipe(ns.char.batch)
            ns.Refresh()
        end })
    end,
})

---------------------------------------------------------------- Startup

if ns.HasList() then
    Auctionator.Tabs.Register({
        name = "OlsenForeverConsumables",
        textLabel = "Consumables",
        tabTemplate = "OlsenForeverConsumablesTabTemplate",
        tabHeader = "Consumables",
        tabFrameName = "OlsenForeverConsumablesFrame",
        tabOrder = 5, -- after Auctionator's own
    })
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    OlsenForeverConsumablesCharDB = OlsenForeverConsumablesCharDB or {}
    ns.char = OlsenForeverConsumablesCharDB
    ns.char.amounts = ns.char.amounts or {} -- item = how many to keep, where you changed it
    ns.char.batch = ns.char.batch or {} -- item = how many a click in Luxury buys, likewise
    ns.char.lists = ns.char.lists or {} -- the types you moved, for each focus: name = true (your list) or false
    -- ns.char.focus is the focus you chose
    ns.char.pricey, ns.char.added = nil, nil -- from older versions
    OlsenForever.OnTrade(ns.Refresh)
end)
