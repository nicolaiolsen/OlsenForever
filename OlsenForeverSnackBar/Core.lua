-- The two buttons, their layout, and the events. Nothing refreshes in combat:
-- one update runs when it ends.
local ADDON, ns = ...

local DEFAULTS = { size = 36, spacing = 4, vertical = false, locked = false }
local MAX_RETRIES = 10

local bar = CreateFrame("Frame", "ForeverSnackBarFrame", UIParent)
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
        GameTooltip:AddLine("Right-click: " .. self.conjureName, 0.05, 0.82, 0.62)
    end
    GameTooltip:Show()
end

local function HideTooltip()
    GameTooltip:Hide()
end

local function CreateSnackButton(name, emptyIcon, emptyText, conjureSpell)
    local b = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b.emptyIcon, b.emptyText, b.conjureSpell = emptyIcon, emptyText, conjureSpell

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

    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", HideTooltip)
    return b
end

local foodButton = CreateSnackButton("ForeverSnackBarFood", "Interface\\Icons\\INV_Misc_Food_15", "No usable food", 587)
local drinkButton = CreateSnackButton("ForeverSnackBarDrink", "Interface\\Icons\\INV_Drink_07", "No usable drink", 5504)

-- Mages: right-click conjures. The spell is cast by name, without a rank, so the game
-- always uses the highest rank known.
local function SetConjure(b)
    if b.conjureName or select(2, UnitClass("player")) ~= "MAGE" then return end
    local name = C_Spell.GetSpellName(b.conjureSpell)
    if not name then return end
    b.conjureName = name
    b:SetAttribute("*type2", "spell")
    b:SetAttribute("*spell2", name)
end

local function SetItem(b, id)
    SetConjure(b)
    if b.itemID ~= id or not b.ready then
        b.ready = true
        b.itemID = id
        b:SetAttribute("*type1", id and "item" or nil)
        b:SetAttribute("*item1", id and ("item:" .. id) or nil)
        b.icon:SetTexture(id and C_Item.GetItemIconByID(id) or b.emptyIcon)
        b.icon:SetDesaturated(not id)
        b.icon:SetAlpha(id and 1 or 0.4)
    end
    b.count:SetText(id and C_Item.GetItemCount(id) or "")
    local start, duration
    if id then start, duration = C_Item.GetItemCooldown(id) end
    if start and duration and duration > 0 then
        b.cooldown:SetCooldown(start, duration)
    else
        b.cooldown:Clear()
    end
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

local function Layout()
    local db, px = ns.db, Pixel()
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
    Layout()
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
        if ns.RefreshOptions then ns.RefreshOptions() end
    end
end)
mover:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Forever Snack Bar")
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
    Layout()
    local food, drink, loading = ns.PickBest()
    SetItem(foodButton, food)
    SetItem(drinkButton, drink)
    if loading and retries < MAX_RETRIES then
        retries = retries + 1
        Queue(1)
    end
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
    ForeverSnackBarDB = ForeverSnackBarDB or {}
    local db = ForeverSnackBarDB
    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    db.minimap = db.minimap or {}
    ns.db = db
end

local function CreateMinimapButton()
    local launcher = LibStub("LibDataBroker-1.1"):NewDataObject(ADDON, {
        type = "launcher",
        label = "Forever Snack Bar",
        icon = "Interface\\Icons\\INV_Misc_Food_15",
        OnClick = function() ns.ToggleOptions() end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("Forever Snack Bar")
            tooltip:AddLine("Click to open settings.", 1, 1, 1)
        end,
    })
    LibStub("LibDBIcon-1.0"):Register(ADDON, launcher, ns.db.minimap)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        LoadSettings()
        CreateMinimapButton()
        for _, name in ipairs({
            "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP",
            "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
        }) do
            self:RegisterEvent(name)
        end
        -- Some UI addons change the scale directly, which fires no event.
        hooksecurefunc(UIParent, "SetScale", function() Queue(0.3) end)
        ns.Update()
    elseif event == "PLAYER_REGEN_DISABLED" then
        StopDrag() -- the last moment the bar can still be moved
    elseif not InCombatLockdown() then
        retries = 0
        Queue(0.3) -- lets a burst of bag changes, or a level-up, settle
    end
end)

SLASH_FOREVERSNACKBAR1 = "/snackbar"
SlashCmdList.FOREVERSNACKBAR = function() ns.ToggleOptions() end
