-- Shift+right-click a button: a list of every food or drink the bar may use. Picking one
-- puts it on the button until it runs out.
local _, ns = ...
local UI = OlsenForever.UI
local D = OlsenForever.Diagnostics

local WIDTH, ROW, EDGE, GAP = 290, 26, 4, 4
local SURFACE = { 13 / 255, 13 / 255, 15 / 255, 0.97 }
local WHAT = { food = "health", drink = "mana" }

local list, opener
local rows = {}

local function Pick(self)
    ns.picked[opener.kind] = self.itemID
    list:Hide()
    D.Event("debug", "SnackBar", "PickChosen")
    ns.Update()
end

local function ShowRowTooltip(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
end

local function CreateRow(i)
    local row = CreateFrame("Button", nil, list)
    row:SetHeight(ROW)
    row:SetPoint("TOPLEFT", EDGE, -EDGE - (i - 1) * ROW)
    row:SetPoint("TOPRIGHT", -EDGE, -EDGE - (i - 1) * ROW)
    UI.HoverWash(row)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 3, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.count = UI.Text(row, 12, UI.TEXT)
    row.count:SetPoint("RIGHT", -4, 0)
    row.amount = UI.Text(row, 12, UI.SOFT)
    row.amount:SetPoint("RIGHT", -40, 0)
    row.name = UI.Text(row, 12, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.amount, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row:SetScript("OnClick", Pick)
    row:SetScript("OnEnter", ShowRowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function FillRow(i, id, icon, name, amount, count)
    rows[i] = rows[i] or CreateRow(i)
    local row = rows[i]
    row.itemID = id
    row.icon:SetTexture(icon)
    row.name:SetText(name)
    row.amount:SetText(amount)
    row.count:SetText(count)
    local color = ns.picked[opener.kind] == id and UI.ACCENT or UI.TEXT -- the choice in use
    row.name:SetTextColor(color[1], color[2], color[3])
    row:Show()
end

-- Up from a horizontal bar, sideways from a vertical one, or the other way without room.
local function Place(height)
    list:SetSize(WIDTH, height)
    list:ClearAllPoints()
    if ns.db.vertical then
        if opener:GetRight() + GAP + WIDTH <= UIParent:GetWidth() then
            list:SetPoint("TOPLEFT", opener, "TOPRIGHT", GAP, 0)
        else
            list:SetPoint("TOPRIGHT", opener, "TOPLEFT", -GAP, 0)
        end
    elseif opener:GetTop() + GAP + height <= UIParent:GetHeight() then
        list:SetPoint("BOTTOMLEFT", opener, "TOPLEFT", 0, GAP)
    else
        list:SetPoint("TOPLEFT", opener, "BOTTOMLEFT", 0, -GAP)
    end
end

local function Fill(items)
    local kind = opener.kind
    local choices = ns.Choices(items, kind)
    FillRow(1, nil, choices[1] and C_Item.GetItemIconByID(choices[1].id) or opener.emptyIcon,
        "Pick the best one", "", "")
    for i, item in ipairs(choices) do
        FillRow(i + 1, item.id, C_Item.GetItemIconByID(item.id), C_Item.GetItemInfo(item.id),
            math.floor(item[kind] + 0.5) .. " " .. WHAT[kind], C_Item.GetItemCount(item.id))
    end
    for i = #choices + 2, #rows do rows[i]:Hide() end
    Place((#choices + 1) * ROW + 2 * EDGE)
end

local function Create()
    list = CreateFrame("Frame", "OlsenForeverSnackBarList", UIParent)
    list:SetFrameStrata("DIALOG")
    list:SetClampedToScreen(true)
    list:EnableMouse(true)
    list:Hide()
    UI.Box(list, SURFACE)
    tinsert(UISpecialFrames, "OlsenForeverSnackBarList") -- Escape closes it

    list:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    list:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
    list:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not opener:IsMouseOver() then self:Hide() end
    end)
end

function ns.HideList()
    if list then list:Hide() end
end

-- Keeps an open list in step with the bags.
function ns.RefreshList(items)
    if list and list:IsShown() then
        local fill = D.Begin("SnackBar", "ListFill")
        Fill(items)
        D.Finish(fill, "Done")
    end
end

function ns.ToggleList(button)
    if list and list:IsShown() and opener == button then return list:Hide() end
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
        return
    end
    if not list then Create() end
    opener = button
    GameTooltip:Hide()
    list:Show()
    ns.Update() -- fills the list
end
