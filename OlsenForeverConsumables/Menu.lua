-- The Consumables tab in the Olsen Forever window, startup, and the page in the auction house.
local ADDON, ns = ...
local UI = OlsenForever.UI

local ROW, HEIGHT = 24, 400 -- of the list of types

---------------------------------------------------------------- Settings

-- A "?" that lists all ranks of the row's type, the one in use in the accent color.
local function CreateHelp(row)
    local help = CreateFrame("Button", nil, row)
    help:SetSize(20, 20)
    UI.HoverWash(help)
    local mark = UI.Text(help, 13, UI.SOFT)
    mark:SetPoint("CENTER")
    mark:SetText("?")
    help:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.label:GetText())
        for _, rank in ipairs(ns.Ranks(row.name)) do
            local color = rank.current and UI.ACCENT or rank.endgame and UI.SOFT or UI.TEXT
            local text = ("|T%s:14|t %s%s"):format(C_Item.GetItemIconByID(rank.item) or 134400,
                ns.NAMES[rank.item], rank.current and " (now)" or rank.endgame and " (endgame)" or "")
            local price = rank.price and UI.Coins(rank.price) or "never seen for sale"
            GameTooltip:AddDoubleLine(text, ("Level %d, %s"):format(rank.level, price), color[1], color[2], color[3],
                color[1], color[2], color[3])
        end
        GameTooltip:Show()
    end)
    help:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return help
end

-- The rank this character always takes of a type: the best one for sale, or one of them.
local function CreateRankMenu(row)
    return UI.CreateDropdown(row, 150, function(root)
        local name = row.name
        if not name then return end -- not filled in yet
        local ranks = ns.Ranks(name)
        local function Caption(item)
            if row.rank and row.rank.OverrideText then
                row.rank:OverrideText(ns.NAMES[item] or "Best for sale")
            end
        end
        local saved
        for _, rank in ipairs(ranks) do
            if rank.saved then saved = rank.item end
        end
        Caption(saved)
        local function IsSelected(item)
            for _, rank in ipairs(ranks) do
                if rank.saved then return rank.item == item end
            end
            return not item
        end
        local function Select(item)
            ns.Pick(name, item or nil)
            for _, rank in ipairs(ranks) do rank.saved = rank.item == item end
            Caption(item)
            ns.Refresh()
        end
        root:CreateRadio("Best for sale", IsSelected, Select, false)
        for i = #ranks, 1, -1 do
            local rank = ranks[i]
            local label = ("%s   Level %d   %s"):format(ns.NAMES[rank.item], rank.level,
                rank.price and UI.Coins(rank.price) or "No scan price")
            root:CreateRadio(label, IsSelected, Select, rank.item):SetTooltip(function(tooltip)
                tooltip:SetItemByID(rank.item)
            end)
        end
    end)
end

-- A type of consumable, with its rank and a switch that puts it on your list.
local function CreateType(list)
    local row = CreateFrame("Frame", nil, list.sheet)
    row:SetSize(UI.PAGE_WIDTH, ROW)
    row.label = UI.Text(row, 13, UI.TEXT)
    row.label:SetPoint("LEFT", 10, 0)
    row.switch = UI.CreateSwitch(row, function() return row.name ~= nil and ns.IsOnList(row.name) end, function()
        ns.Move(row.name, not ns.IsOnList(row.name))
        ns.Refresh()
    end)
    row.switch:SetPoint("RIGHT", -4, 0)
    row.help = CreateHelp(row)
    row.help:SetPoint("RIGHT", row.switch, "LEFT", -10, 0)
    row.rank = CreateRankMenu(row)
    row.rank:SetPoint("RIGHT", row.help, "LEFT", -6, 0)
    row.label:SetPoint("RIGHT", row.rank, "LEFT", -6, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item) -- the one for your level
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function FillTypes(list)
    local groups, y, used = ns.Types(), 0, 0
    for i, group in ipairs(groups) do
        list.headers[i] = list.headers[i] or UI.Text(list.sheet, 12, UI.SOFT)
        local header = list.headers[i]
        header:SetPoint("TOPLEFT", 0, -y - 5)
        header:SetText(group.title)
        header:Show()
        y = y + ROW
        for _, entry in ipairs(group.items) do
            used = used + 1
            list.rows[used] = list.rows[used] or CreateType(list)
            local row = list.rows[used]
            row.name, row.item = entry.name, entry.item
            row.label:SetText(entry.label)
            row.switch.Paint()
            local multiple = ns.HasRanks(entry.name)
            row.rank:SetShown(multiple)
            if multiple then row.rank:GenerateMenu() end
            row:SetPoint("TOPLEFT", 0, -y)
            row:Show()
            y = y + ROW
        end
        y = y + 6
    end
    for i = #groups + 1, #list.headers do list.headers[i]:Hide() end
    for i = used + 1, #list.rows do list.rows[i]:Hide() end
    list.content = y
    list.sheet:SetSize(UI.PAGE_WIDTH, math.max(y, 1))
    list:Scroll(list.offset)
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
            UI.SetLit(button, ns.Focus() == focus)
        end)
    end
    page.height = page.height + 28
end

local function AddTypes(page)
    page:AddHeader("On your list")
    local list = ns.CreateColumn(page)
    list:SetSize(UI.PAGE_WIDTH, HEIGHT)
    list:SetPoint("TOPLEFT", 0, -page.height)
    page.height = page.height + HEIGHT
    tinsert(page.refreshers, function() FillTypes(list) end)
end

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        if not ns.HasList() then
            page:AddHeader("There is no list for your class yet")
            return
        end
        AddFocus(page)
        page:AddRow("Buy for at most"):AddSlider(ns.char, "hours", 1, 40, function() ns.Refresh() end, "hours")
        AddTypes(page)
        page:AddButtons({ "Reset lists", function()
            wipe(ns.char.lists)
            ns.ResetPicks()
            ns.Refresh()
        end }, { "Reset amounts", function()
            ns.ResetAmounts()
            ns.Refresh()
        end })
    end,
})

---------------------------------------------------------------- Startup

if ns.HasList() then OlsenForever.AddAuctionPage("Consumables", ns.BuildPage) end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    local started = OlsenForever.Diagnostics.Startup("Consumables")
    OlsenForeverConsumablesCharDB = OlsenForeverConsumablesCharDB or {}
    ns.char = OlsenForeverConsumablesCharDB
    -- Changed amounts last one auction visit since 1.20.0, so saved ones go, once.
    if ns.char.amounts or ns.char.batch then
        local dropped = 0
        for _, key in ipairs({ "amounts", "batch" }) do
            for _ in pairs(ns.char[key] or {}) do dropped = dropped + 1 end
            ns.char[key] = nil
        end
        OlsenForever.Diagnostics.Event("info", "Consumables", "PreferenceMigration", nil, dropped)
    end
    ns.char.lists = ns.char.lists or {} -- the types you moved, for each focus: name = true (your list) or false
    ns.char.picks = ns.char.picks or {} -- type = the rank you picked over the best one
    ns.char.hours = ns.char.hours or ns.MOST_HOURS -- of play to buy for at most
    -- ns.char.focus is the focus you chose
    ns.char.pricey, ns.char.added = nil, nil -- from older versions
    OlsenForever.OnTrade(ns.Notify)
    OlsenForever.Diagnostics.Ready("Consumables", started)
end)
