-- The two buttons, the sit button, their layout, and the events. Nothing refreshes in combat:
-- one update runs when it ends.
local _, ns = ...

local DEFAULTS = { size = 36, spacing = 4, vertical = false, locked = false, stock = true, sit = true, reverse = false }
local CAMPFIRE = 1283391 -- the "Campfire Nearby" buff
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
    GameTooltip:AddLine("Ctrl+drag: Move", 0.05, 0.82, 0.62)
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
    b:SetAttribute("ctrl-type1", "") -- Ctrl+drag moves the button, so Ctrl+click does nothing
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

-- Shown only while a campfire is nearby: click to sit. Not a secure button, so it can show and
-- hide in combat too. Its slot stays empty while it is hidden, so the other buttons never move.
local sitButton = CreateFrame("Button", "OlsenForeverSnackBarSit", bar)
sitButton.kind = "sit"
sitButton:RegisterForClicks("AnyUp")
sitButton:Hide()
do
    local border = sitButton:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0, 0, 0, 1)
    sitButton.icon = sitButton:CreateTexture(nil, "ARTWORK")
    sitButton.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    sitButton.icon:SetTexture(C_Spell.GetSpellTexture(CAMPFIRE) or "Interface\\Icons\\Spell_Fire_Fire")
    local hover = sitButton:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(sitButton.icon)
    hover:SetColorTexture(1, 1, 1, 0.12)
end
sitButton:SetScript("OnClick", function()
    ns.HideList()
    if IsControlKeyDown() then return end -- Ctrl+drag moves it
    DoEmote("SIT")
end)
sitButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Sit")
    GameTooltip:AddLine("Ctrl+drag: Move", 0.05, 0.82, 0.62)
    GameTooltip:AddLine("A campfire is nearby", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
sitButton:SetScript("OnLeave", HideTooltip)

local function UpdateSit()
    local on = ns.db and ns.db.sit and C_UnitAuras.GetPlayerAuraBySpellID(CAMPFIRE) ~= nil
    sitButton:SetShown(on and true or false)
end
ns.UpdateSit = UpdateSit

local BUTTONS = { food = foodButton, drink = drinkButton, sit = sitButton }
local KINDS = { "food", "drink", "sit" } -- the default order
local SLOTS = #KINDS

-- 0 for the first slot. The order is saved by kind; Reverse order flips it.
local function SlotOf(kind)
    local db = ns.db
    for i, k in ipairs(db.order) do
        if k == kind then return db.reverse and SLOTS - i or i - 1 end
    end
    return 0
end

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

-- The width and height of all the slots together, the sit slot included.
local function BarSize(px)
    local db = ns.db
    local size, long = db.size * px, (db.size * SLOTS + db.spacing * (SLOTS - 1)) * px
    if db.vertical then return size, long end
    return long, size
end

-- Never moved: a bit below the middle of the screen.
local function DefaultPosition(px)
    return math.floor(UIParent:GetWidth() / px / 2), math.floor(UIParent:GetHeight() / px * 0.35)
end

local function Layout(force)
    local db, px = ns.db, Pixel()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight() -- the default position uses them
    local order = table.concat(db.order, ",")
    if not force and laid.done and laid.size == db.size and laid.spacing == db.spacing
        and laid.vertical == db.vertical and laid.locked == db.locked and laid.x == db.x and laid.y == db.y
        and laid.px == px and laid.width == width and laid.height == height
        and laid.order == order and laid.reverse == db.reverse then
        D.Count("SnackBar", "LayoutSkips")
        return
    end
    laid.done, laid.size, laid.spacing, laid.vertical, laid.locked = true, db.size, db.spacing, db.vertical, db.locked
    laid.x, laid.y, laid.px, laid.width, laid.height = db.x, db.y, px, width, height
    laid.order, laid.reverse = order, db.reverse
    D.Count("SnackBar", "LayoutRuns")
    local size, step = db.size * px, (db.size + db.spacing) * px

    bar:SetSize(BarSize(px))
    bar:ClearAllPoints()
    local x, y = db.x, db.y
    if not x or not y then x, y = DefaultPosition(px) end
    bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x * px, y * px)

    for kind, b in pairs(BUTTONS) do
        local offset = SlotOf(kind) * step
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
-- Re-arranging: Ctrl+drag a button onto another slot to swap them. Out of combat only.
-------------------------------------------------------------------------------
local dragKind -- the kind being dragged, while a drag is on

-- The slot under the cursor, 0 for the first, or nil when the cursor is off the bar.
local function SlotAtCursor()
    local left, top = bar:GetLeft(), bar:GetTop()
    if not left or not top then return end
    local scale = bar:GetEffectiveScale()
    local x, y = GetCursorPosition()
    x, y = x / scale - left, top - y / scale
    local px = Pixel()
    local size, step = ns.db.size * px, (ns.db.size + ns.db.spacing) * px
    local along, across = x, y
    if ns.db.vertical then along, across = y, x end
    if across < 0 or across > size or along < 0 then return end
    local slot = math.floor(along / step)
    if slot >= SLOTS or along - slot * step > size then return end
    return slot
end

local function KindAtSlot(slot)
    for kind in pairs(BUTTONS) do
        if SlotOf(kind) == slot then return kind end
    end
end

-- Marks the slot the dragged button would swap with.
local drop = CreateFrame("Frame", nil, bar)
drop:SetFrameLevel(bar:GetFrameLevel() + 15)
drop:Hide()
local dropTint = drop:CreateTexture(nil, "OVERLAY")
dropTint:SetAllPoints()

local function EndDrag()
    if not dragKind then return end
    BUTTONS[dragKind]:SetAlpha(1)
    dragKind = nil
    drop:Hide()
    bar:SetScript("OnUpdate", nil)
end

local function FollowCursor()
    local slot = SlotAtCursor()
    local kind = slot and KindAtSlot(slot)
    if not kind or kind == dragKind then
        drop:Hide()
        return
    end
    drop:ClearAllPoints()
    drop:SetAllPoints(BUTTONS[kind])
    dropTint:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.45)
    drop:Show()
end

local function OnDragStart(self)
    if InCombatLockdown() or not IsControlKeyDown() or not ns.db.locked then return end
    ns.HideList()
    GameTooltip:Hide()
    dragKind = self.kind
    self:SetAlpha(0.4)
    bar:SetScript("OnUpdate", FollowCursor)
end

local function OnDragStop()
    if not dragKind then return end
    local from, slot = dragKind, SlotAtCursor()
    local to = slot and KindAtSlot(slot)
    EndDrag()
    if not to or to == from or InCombatLockdown() then return end
    local order = ns.db.order
    for i, k in ipairs(order) do
        if k == from then order[i] = to elseif k == to then order[i] = from end
    end
    Layout()
end

for _, b in pairs(BUTTONS) do
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", OnDragStart)
    b:SetScript("OnDragStop", OnDragStop)
end

-------------------------------------------------------------------------------
-- Mover: covers the buttons until first placed. Later moves are made in the layout editor.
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
-- Layout editor
-------------------------------------------------------------------------------
-- The three slots as large and as far apart as the real buttons, the sit slot dimmed.
-- Only drawn: nothing to click.
local function FillPreview(sample)
    local px = Pixel()
    local size, step = ns.db.size * px, (ns.db.size + ns.db.spacing) * px
    for i, kind in ipairs(KINDS) do
        local button = BUTTONS[kind]
        local slot = sample.slots[i]
        if not slot then
            slot = {
                border = sample:CreateTexture(nil, "BACKGROUND"),
                icon = sample:CreateTexture(nil, "ARTWORK"),
                count = sample:CreateFontString(nil, "OVERLAY"),
            }
            slot.border:SetColorTexture(0, 0, 0, 1)
            slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            slot.count:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
            sample.slots[i] = slot
        end
        local offset = SlotOf(kind) * step
        slot.border:ClearAllPoints()
        slot.border:SetPoint("TOPLEFT", sample, "TOPLEFT", ns.db.vertical and 0 or offset, ns.db.vertical and -offset or 0)
        slot.border:SetSize(size, size)
        slot.icon:ClearAllPoints()
        slot.icon:SetPoint("TOPLEFT", slot.border, px, -px)
        slot.icon:SetPoint("BOTTOMRIGHT", slot.border, -px, px)
        slot.count:ClearAllPoints()
        slot.count:SetPoint("BOTTOMRIGHT", slot.border, -2, 2)
        if kind == "sit" then
            slot.icon:SetTexture(button.icon:GetTexture())
            slot.icon:SetAlpha(0.4)
            slot.border:SetAlpha(0.4)
            slot.count:SetText("")
        else
            slot.icon:SetTexture(button.itemID and C_Item.GetItemIconByID(button.itemID) or button.emptyIcon)
            slot.count:SetText(button.itemID and C_Item.GetItemCount(button.itemID) or "")
        end
    end
end

if OlsenForever.RegisterMover then
    OlsenForever.RegisterMover({
        id = "SnackBar",
        label = "Snack Bar",
        layout = function(frame, defaults)
            local px = Pixel()
            local x, y = ns.db.x, ns.db.y
            if defaults or not x or not y then x, y = DefaultPosition(px) end
            frame:SetSize(BarSize(px))
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x * px, y * px)
            if frame.sample then FillPreview(frame.sample) end
        end,
        preview = function(frame)
            if not frame.sample then
                frame.sample = CreateFrame("Frame", nil, frame)
                frame.sample:SetAllPoints()
                frame.sample.slots = {}
            end
            FillPreview(frame.sample)
        end,
        save = function(left, top, reset)
            local px = Pixel()
            if reset then
                ns.db.x, ns.db.y = nil, nil
            else
                ns.db.x, ns.db.y = math.floor(left / px + 0.5), math.floor(top / px + 0.5)
            end
            ns.db.locked = true -- placed, so the buttons work
            ns.Update()
        end,
        -- See-through, not hidden: that is allowed even if combat has begun.
        active = function(on, saved)
            if on then ns.HideList() end
            -- Accepting the default placement keeps its screen-relative positioning.
            if saved and not ns.db.locked then
                ns.db.locked = true
                ns.Update()
            end
            bar:SetAlpha(on and 0 or 1)
        end,
    })
end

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
    -- The order of the slots by kind: each kind once, or back to the default.
    local valid = type(db.order) == "table" and #db.order == SLOTS
    if valid then
        local seen = {}
        for _, kind in ipairs(db.order) do
            if not BUTTONS[kind] or seen[kind] then valid = false end
            seen[kind] = true
        end
    end
    if not valid then db.order = { unpack(KINDS) } end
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
        self:RegisterUnitEvent("UNIT_AURA", "player")
        ns.Update()
        UpdateSit()
        OlsenForever.Diagnostics.Ready("SnackBar", started)
    elseif event == "UNIT_AURA" then
        UpdateSit() -- also in combat
    elseif event == "PLAYER_REGEN_DISABLED" then
        StopDrag() -- the last moment the bar can still be moved
        EndDrag() -- and the buttons re-arranged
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
