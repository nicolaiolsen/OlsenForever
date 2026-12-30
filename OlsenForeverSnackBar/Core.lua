-- The two buttons, their layout, and the events. Nothing refreshes in combat:
-- one update runs when it ends.
local _, ns = ...

local DEFAULTS = { size = 36, spacing = 4, vertical = false, locked = false, stock = true }
local MAX_RETRIES = 10
local PAUSE = 0.5 -- seconds before the same button eats or drinks again

local UI = OlsenForever.UI
local D = OlsenForever.Diagnostics

local bar = CreateFrame("Frame", "OlsenForeverSnackBarFrame", UIParent)
bar:SetSize(1, 1)
bar:SetPoint("CENTER")
bar:SetMovable(true)
bar:SetClampedToScreen(true)

-------------------------------------------------------------------------------
-- Buttons
-------------------------------------------------------------------------------
local function ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.itemID then
        GameTooltip:SetItemByID(self.itemID)
    else
        GameTooltip:SetText(self.emptyText)
    end
    if self.conjureName then
        GameTooltip:AddLine("Shift+left-click: " .. self.conjureName, 0.05, 0.82, 0.62)
    end
    GameTooltip:AddLine("Shift+right-click: Choose " .. (self.kind == "food" and "Food" or "Drink"), 0.05, 0.82, 0.62)
    if self.mark:IsShown() then
        GameTooltip:AddLine("You picked this one", 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

local function HideTooltip()
    GameTooltip:Hide()
end

-- After a click that eats or drinks, the same button does nothing for a moment, so clicking
-- fast does not use up two. If the game refuses the click, the pause ends at once.
local lastUsed

local function SetClicks(b, on)
    for _, click in ipairs({ "1", "2" }) do -- left and right
        b:SetAttribute("*type" .. click, on and "item" or nil)
    end
end

local function OnPreClick(self, button)
    if InCombatLockdown() or SecureButton_GetModifiedAttribute(self, "type", button) ~= "item" then return end
    if GetTime() < (self.pausedUntil or 0) then
        self.blocked = true
        SetClicks(self, false) -- for this click only
    else
        self.pausedUntil = GetTime() + PAUSE
        lastUsed = self
    end
end

local function EndPause()
    if lastUsed then lastUsed.pausedUntil = nil end
    lastUsed = nil
end

local function OnPostClick(self, button)
    if self.blocked then
        self.blocked = nil
        SetClicks(self, true)
    end
    if button == "RightButton" and IsShiftKeyDown() and not IsControlKeyDown() and not IsAltKeyDown() then
        ns.ToggleList(self)
    else
        ns.HideList()
    end
end

local function CreateSnackButton(name, kind, emptyIcon, emptyText, conjureSpell)
    local b = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("shift-type2", "") -- opens the list instead of eating or drinking
    b.kind, b.emptyIcon, b.emptyText, b.conjureSpell = kind, emptyIcon, emptyText, conjureSpell

    local border = b:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0, 0, 0, 1)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(b.icon)
    hover:SetColorTexture(1, 1, 1, 0.12)

    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    b.cooldown:SetDrawEdge(false)

    -- Above the cooldown swipe, so the count stays readable.
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    top:SetFrameLevel(b.cooldown:GetFrameLevel() + 1)
    b.count = top:CreateFontString(nil, "OVERLAY")
    b.count:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)

    -- A line along the top while the button holds the player's own pick.
    b.mark = top:CreateTexture(nil, "OVERLAY")
    b.mark:SetPoint("TOPLEFT", b.icon)
    b.mark:SetPoint("TOPRIGHT", b.icon)
    b.mark:SetHeight(3)
    b.mark:Hide()

    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", HideTooltip)
    b:SetScript("PreClick", OnPreClick)
    b:SetScript("PostClick", OnPostClick)
    return b
end

local foodButton = CreateSnackButton("OlsenForeverSnackBarFood", "food", "Interface\\Icons\\INV_Misc_Food_15", "No usable food", 587)
local drinkButton = CreateSnackButton("OlsenForeverSnackBarDrink", "drink", "Interface\\Icons\\INV_Drink_07", "No usable drink", 5504)

-- Mages: Shift+left-click conjures. The spell is cast by name, without a rank, so the game
-- always uses the highest rank known.
local function SetConjure(b)
    if b.conjureName or select(2, UnitClass("player")) ~= "MAGE" then return end
    local name = C_Spell.GetSpellName(b.conjureSpell)
    if not name then return end
    b.conjureName = name
    b:SetAttribute("shift-type1", "spell")
    b:SetAttribute("shift-spell1", name)
end

-- The count and the cooldown swipe. Cheap, so it runs at once, without reading the bags.
local function ShowUse(b)
    local id = b.itemID
    b.count:SetText(id and C_Item.GetItemCount(id) or "")
    local start, duration
    if id then start, duration = C_Item.GetItemCooldown(id) end
    if start and duration and duration > 0 then
        b.cooldown:SetCooldown(start, duration)
    else
        b.cooldown:Clear()
    end
end

local function SetItem(b, id, picked)
    SetConjure(b)
    b.mark:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
    b.mark:SetShown(picked)
    if b.itemID ~= id or not b.ready then
        b.ready = true
        b.itemID = id
        SetClicks(b, id ~= nil)
        for _, click in ipairs({ "1", "2" }) do
            b:SetAttribute("*item" .. click, id and ("item:" .. id) or nil)
        end
        b.icon:SetTexture(id and C_Item.GetItemIconByID(id) or b.emptyIcon)
        b.icon:SetDesaturated(not id)
        b.icon:SetAlpha(id and 1 or 0.4)
    end
    ShowUse(b)
end

-------------------------------------------------------------------------------
-- Layout: sizes, spacing and position are stored in real screen pixels
-------------------------------------------------------------------------------
local function Pixel()
    local _, height = GetPhysicalScreenSize()
    if not height or height <= 0 then height = 1080 end
    return 768 / height / UIParent:GetEffectiveScale()
end

ns.Pixel = Pixel

-- What the last layout was made from. Nothing is moved again while all of it is the same.
local laid = {}

local function Layout(force)
    local db, px = ns.db, Pixel()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight() -- the default position uses them
    if not force and laid.done and laid.size == db.size and laid.spacing == db.spacing
        and laid.vertical == db.vertical and laid.locked == db.locked and laid.x == db.x and laid.y == db.y
        and laid.px == px and laid.width == width and laid.height == height then
        D.Count("SnackBar", "LayoutSkips")
        return
    end
    laid.done, laid.size, laid.spacing, laid.vertical, laid.locked = true, db.size, db.spacing, db.vertical, db.locked
    laid.x, laid.y, laid.px, laid.width, laid.height = db.x, db.y, px, width, height
    D.Count("SnackBar", "LayoutRuns")
    local size, step = db.size * px, (db.size + db.spacing) * px
    local long = size + step

    bar:SetSize(db.vertical and size or long, db.vertical and long or size)
    bar:ClearAllPoints()
    local x, y = db.x, db.y
    if not x or not y then -- never moved: a bit below the middle of the screen
        x = math.floor(UIParent:GetWidth() / px / 2)
        y = math.floor(UIParent:GetHeight() / px * 0.35)
    end
    bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x * px, y * px)

    for i, b in ipairs({ foodButton, drinkButton }) do
        local offset = (i - 1) * step
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar, "TOPLEFT", db.vertical and 0 or offset, db.vertical and -offset or 0)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("TOPLEFT", px, -px)
        b.icon:SetPoint("BOTTOMRIGHT", -px, px)
    end
    ns.mover:SetShown(not db.locked)
end

-------------------------------------------------------------------------------
-- Mover: covers the buttons while unlocked
-------------------------------------------------------------------------------
local mover = CreateFrame("Frame", nil, bar)
ns.mover = mover
mover:SetAllPoints()
mover:SetFrameLevel(bar:GetFrameLevel() + 20)
mover:EnableMouse(true)
mover:RegisterForDrag("LeftButton")
mover:Hide()

local tint = mover:CreateTexture(nil, "OVERLAY")
tint:SetAllPoints()
tint:SetColorTexture(0.05, 0.82, 0.62, 0.35)

local dragging = false
local function StopDrag()
    if not dragging then return end
    dragging = false
    bar:StopMovingOrSizing()
    bar:SetUserPlaced(false) -- the position is saved here, not by the game per character
    local px = Pixel()
    ns.db.x = math.floor(bar:GetLeft() / px + 0.5)
    ns.db.y = math.floor(bar:GetTop() / px + 0.5)
    Layout(true) -- the drag moved the bar itself
end

mover:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    dragging = true
    bar:StartMoving()
end)
mover:SetScript("OnDragStop", StopDrag)
mover:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
        ns.db.locked = true
        ns.Update()
        ns.RefreshOptions()
    end
end)
mover:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Snack Bar")
    GameTooltip:AddLine("Drag to move. Right-click to lock.", 1, 1, 1)
    GameTooltip:AddLine("The buttons work once it is locked.", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
mover:SetScript("OnLeave", HideTooltip)

-------------------------------------------------------------------------------
-- Updates
-------------------------------------------------------------------------------
local queued, retries = false, 0
local Queue

function ns.Update()
    if not ns.db or dragging or InCombatLockdown() then return end
    local update = D.Begin("SnackBar", "Update")
    Layout()
    local items, seen, loading = ns.FindItems()
    for _, b in ipairs({ foodButton, drinkButton }) do
        SetItem(b, ns.PickItem(items, seen, b.kind))
    end
    ns.RefreshList(items)
    if loading and retries < MAX_RETRIES then
        retries = retries + 1
        D.Event("debug", "SnackBar", "LoadRetry", update, retries)
        Queue(1)
    elseif loading then
        D.Event("warning", "SnackBar", "LoadGaveUp", update)
    end
    D.Finish(update, "Done")
end

function Queue(delay)
    if queued then return end
    queued = true
    C_Timer.After(delay, function()
        queued = false
        ns.Update()
    end)
end

local function LoadSettings()
    OlsenForeverSnackBarDB = OlsenForeverSnackBarDB or {}
    local db = OlsenForeverSnackBarDB
    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    ns.db = db
    OlsenForeverSnackBarCharDB = OlsenForeverSnackBarCharDB or {}
    ns.picked = OlsenForeverSnackBarCharDB -- food, drink: the item IDs this character picked; vendors: see Stock.lua
end

local refusals = CreateFrame("Frame")
refusals:RegisterEvent("UI_ERROR_MESSAGE") -- "You can't do that while moving", and so on
refusals:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
refusals:SetScript("OnEvent", EndPause)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        local started = OlsenForever.Diagnostics.Startup("SnackBar")
        LoadSettings()
        UI.UseAccent()
        for _, name in ipairs({
            "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP",
            "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
        }) do
            self:RegisterEvent(name)
        end
        -- Some UI addons change the scale directly, which fires no event.
        hooksecurefunc(UIParent, "SetScale", function() Queue(0.3) end)
        ns.Update()
        OlsenForever.Diagnostics.Ready("SnackBar", started)
    elseif event == "PLAYER_REGEN_DISABLED" then
        StopDrag() -- the last moment the bar can still be moved
        ns.HideList()
    elseif not InCombatLockdown() then
        D.Count("SnackBar", "UseRefresh")
        ShowUse(foodButton)
        ShowUse(drinkButton)
        if event == "BAG_UPDATE_COOLDOWN" then return end -- the bags are the same
        retries = 0
        Queue(0.3) -- lets a burst of bag changes, or a level-up, settle
    end
end)
