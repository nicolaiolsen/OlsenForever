-- Edit Mode: moves the suite's frames with stand-ins, so the saved positions stay intact
-- and nothing changes until Save. A module calls, while loading:
--     OlsenForever.RegisterMover({
--         id = "SnackBar",                  -- its diagnostics code
--         label = "Snack Bar",
--         layout = function(frame, defaults) end, -- size and SetPoint against UIParent, from
--                                           -- the saved place, or the default one if `defaults`
--         preview = function(frame) end,    -- optional: draws a sample inside, once
--         save = function(left, top, reset) end, -- TOPLEFT from UIParent's BOTTOMLEFT, UI units.
--                                           -- Only for frames that were moved or reset.
--         active = function(on, saved) end,        -- optional: Edit Mode opened or closed
--     })
local _, ns = ...
local D = OlsenForever.Diagnostics

local GRID, CENTER_REACH = 16, 8
local STEP = 30 -- frame levels per stand-in: its sample below, the drag handle above
local TAG = 18 -- height of a name tag
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

local specs, places = {}, {} -- in the order registered; [id] = index
local views = {} -- [spec] = the frames standing in for it, made once
local layer, panel, snapButton
local lines = {}
local session -- while editing: { specs, movers, reopen }
local drag -- the mover being dragged
local snap = true -- kept until the next reload

function OlsenForever.RegisterMover(spec)
    local at = places[spec.id] or #specs + 1
    places[spec.id], specs[at] = at, spec
end

function OlsenForever.IsEditing()
    return session ~= nil
end

-- A module's mistake goes to the error handler and must not leave Edit Mode half open.
local function Call(fn, a, b, c)
    if not fn then return true end
    return (xpcall(function() fn(a, b, c) end, geterrorhandler()))
end

---------------------------------------------------------------- Places

local function Clamp(proxy, left, top)
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    return max(0, min(left, width - proxy:GetWidth())), min(height, max(top, proxy:GetHeight()))
end

local function Moved(mover)
    return abs(mover.left - mover.startLeft) > 0.01 or abs(mover.top - mover.startTop) > 0.01
end

local function Label(mover)
    local view, text = mover.view, mover.spec.label
    if drag == mover then
        text = ("%s   X %d  Y %d"):format(text, floor(mover.left + 0.5), floor(mover.top + 0.5))
    end
    if text == view.shown then return end
    view.shown = text
    view.text:SetText(text)
    view.tag:SetWidth(view.text:GetStringWidth() + 12)
end

local function Place(mover, left, top)
    local view = mover.view
    mover.left, mover.top = left, top
    view.proxy:ClearAllPoints()
    view.proxy:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    -- The name sits above, outside, so it can be read on the smallest frame.
    view.tag:ClearAllPoints()
    if top + TAG + 2 > UIParent:GetHeight() then
        view.tag:SetPoint("TOP", view.proxy, "BOTTOM", 0, -2)
    else
        view.tag:SetPoint("BOTTOM", view.proxy, "TOP", 0, 2)
    end
    Label(mover)
end

-- Where the module puts its stand-in. Nil if it failed to.
local function Read(mover, defaults)
    local proxy = mover.view.proxy
    proxy:ClearAllPoints()
    if not Call(mover.spec.layout, proxy, defaults) then return end
    local left, top = proxy:GetLeft(), proxy:GetTop()
    if left and top then return Clamp(proxy, left, top) end
end

-- The nearer of two edges goes to a grid line. The grid is counted from the middle.
local function ToLine(low, size, middle)
    local function Near(at) return middle + floor((at - middle) / GRID + 0.5) * GRID end
    local first, second = Near(low) - low, Near(low + size) - low - size
    return low + (abs(first) <= abs(second) and first or second)
end

local function Snap(proxy, left, top)
    local x, y = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local width, height = proxy:GetWidth(), proxy:GetHeight()
    if abs(left + width / 2 - x) <= CENTER_REACH then
        left = x - width / 2
    else
        left = ToLine(left, width, x)
    end
    if abs(top - height / 2 - y) <= CENTER_REACH then
        top = y + height / 2
    else
        top = ToLine(top - height, height, y) + height
    end
    return left, top
end

---------------------------------------------------------------- Dragging

local function Cursor()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

local function DragUpdate()
    if not drag then return end
    local x, y = Cursor()
    local left, top = x + drag.dx, y + drag.dy
    if snap then left, top = Snap(drag.view.proxy, left, top) end
    Place(drag, Clamp(drag.view.proxy, left, top))
end

local function EndDrag(keep)
    local mover = drag
    if not mover then return end
    if keep then DragUpdate() end
    drag = nil
    layer:SetScript("OnUpdate", nil)
    Label(mover)
    if keep and (abs(mover.left - mover.fromLeft) > 0.01 or abs(mover.top - mover.fromTop) > 0.01) then
        mover.reset = false
        D.Event("info", mover.spec.id, "MoverChanged", nil, 0)
    end
end

local function Level(mover, place)
    local proxy = mover.view.proxy
    proxy:SetFrameLevel(layer:GetFrameLevel() + 10 + place * STEP)
    mover.view.handle:SetFrameLevel(proxy:GetFrameLevel() + STEP - 5)
    mover.view.tag:SetFrameLevel(proxy:GetFrameLevel() + STEP - 4)
end

local function Reset(mover)
    local left, top = Read(mover, true)
    if not left then
        Place(mover, mover.left, mover.top)
        return
    end
    local changed = abs(left - mover.left) > 0.01 or abs(top - mover.top) > 0.01
    Place(mover, left, top)
    if not changed then return end
    mover.reset = Moved(mover)
    D.Event("info", mover.spec.id, "MoverChanged", nil, 1)
end

local function ResetSome(movers)
    local span = D.Begin("EditMode", "EditModeReset")
    for _, mover in ipairs(movers) do Reset(mover) end
    D.Finish(span)
end

---------------------------------------------------------------- Stand-ins

local function Draggable(frame, view)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnMouseDown", function(_, button)
        local mover = view.mover
        if button ~= "LeftButton" or not session or drag then return end
        local x, y = Cursor()
        mover.dx, mover.dy = mover.left - x, mover.top - y
    end)
    frame:SetScript("OnDragStart", function()
        local mover = view.mover
        if not session or drag or not mover.dx then return end
        drag = mover
        mover.fromLeft, mover.fromTop = mover.left, mover.top
        for i, other in ipairs(session.movers) do Level(other, i - 1) end
        Level(mover, #session.movers)
        layer:SetScript("OnUpdate", DragUpdate) -- only while dragging
        DragUpdate()
    end)
    frame:SetScript("OnDragStop", function()
        if drag == view.mover then EndDrag(true) end
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and session and not drag then ResetSome({ view.mover }) end
    end)
end

local function CreateView()
    local view = {}
    view.proxy = CreateFrame("Frame", nil, layer)
    -- Lies over the sample, so nothing in it can take the mouse.
    local handle = CreateFrame("Frame", nil, view.proxy)
    handle:SetAllPoints(view.proxy)
    view.handle = handle
    local accent, px = ns.ACCENT, ns.Pixel()
    local fill = handle:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(accent[1], accent[2], accent[3], 0.2)
    for _, edge in ipairs({
        { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true },
    }) do
        local line = handle:CreateTexture(nil, "OVERLAY")
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetWidth(px) else line:SetHeight(px) end
        line:SetColorTexture(accent[1], accent[2], accent[3], 1)
    end
    local wash = handle:CreateTexture(nil, "HIGHLIGHT")
    wash:SetAllPoints()
    wash:SetColorTexture(1, 1, 1, 0.1)
    Draggable(handle, view)

    local tag = CreateFrame("Frame", nil, handle)
    tag:SetHeight(TAG)
    tag:SetClampedToScreen(true)
    ns.Box(tag, { 8 / 255, 8 / 255, 10 / 255, 0.95 })
    view.tag = tag
    view.text = ns.Text(tag, 12, ns.TEXT)
    view.text:SetPoint("CENTER")
    Draggable(tag, view) -- an easier hold on a tiny frame
    return view
end

-- The screen changed size while editing. A frame the player hasn't dragged is laid out
-- again, so that a new resolution alone is never saved as a move.
local function Refit(mover)
    if not mover.reset and Moved(mover) then
        Place(mover, Clamp(mover.view.proxy, mover.left, mover.top))
        return
    end
    local left, top = Read(mover, mover.reset)
    if not left then
        left, top = mover.left, mover.top
    elseif not mover.reset then
        mover.startLeft, mover.startTop = left, top
    end
    Place(mover, left, top)
end

---------------------------------------------------------------- Screen

local function Line(index, vertical, offset, color, alpha)
    local line = lines[index]
    if not line then
        line = layer:CreateTexture(nil, "BORDER")
        lines[index] = line
    end
    local px = ns.Pixel()
    line:ClearAllPoints()
    if vertical then
        line:SetPoint("TOPLEFT", offset, 0)
        line:SetPoint("BOTTOMLEFT", offset, 0)
        line:SetWidth(px)
    else
        line:SetPoint("BOTTOMLEFT", 0, offset)
        line:SetPoint("BOTTOMRIGHT", 0, offset)
        line:SetHeight(px)
    end
    line:SetColorTexture(color[1], color[2], color[3], alpha)
    line:Show()
end

local function LayGrid()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local count, white = 0, { 1, 1, 1 }
    for _, axis in ipairs({ { true, width / 2 }, { false, height / 2 } }) do
        local vertical, middle = axis[1], axis[2]
        for i = -floor(middle / GRID), floor(middle / GRID) do
            count = count + 1
            if i == 0 then
                Line(count, vertical, middle, ns.ACCENT, 0.8)
            else
                Line(count, vertical, middle + i * GRID, white, i % 4 == 0 and 0.12 or 0.05)
            end
        end
    end
    for i = count + 1, #lines do lines[i]:Hide() end
end

local Close

local function PaintSnap()
    snapButton.label:SetText(snap and "Snap on" or "Snap off")
    ns.SetLit(snapButton, snap)
end

local function CreatePanel()
    panel = CreateFrame("Frame", nil, layer)
    panel:SetSize(376, 82)
    panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24, -24)
    panel:SetFrameLevel(layer:GetFrameLevel() + 2000)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    ns.Box(panel, { 8 / 255, 8 / 255, 10 / 255, 0.95 })
    local title = ns.Text(panel, 14, ns.ACCENT)
    title:SetPoint("TOP", 0, -10)
    title:SetText("Edit Mode")
    local hint = ns.Text(panel, 11, ns.SOFT)
    hint:SetPoint("TOP", 0, -30)
    hint:SetText("Drag to move. Right-click resets one. Escape cancels.")

    local function Button(place, label, onClick)
        local button = ns.CreateButton(panel, 84, label, onClick)
        button:SetPoint("BOTTOMLEFT", 8 + (place - 1) * 92, 10)
        return button
    end
    Button(1, "Save", function() Close("Saved") end)
    Button(2, "Cancel", function() Close("Cancelled") end)
    Button(3, "Reset all", function()
        EndDrag(false)
        if session then ResetSome(session.movers) end
    end)
    snapButton = Button(4, "", function()
        snap = not snap
        PaintSnap()
    end)
end

local function CreateLayer()
    layer = CreateFrame("Frame", nil, UIParent)
    layer:Hide()
    layer:SetAllPoints(UIParent)
    layer:SetFrameStrata("FULLSCREEN_DIALOG")
    -- Takes every click and wheel turn, so nothing underneath can be used by mistake.
    layer:EnableMouse(true)
    layer:EnableMouseWheel(true)
    layer:SetScript("OnMouseWheel", function() end)
    local shade = layer:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.3)
    layer:EnableKeyboard(true)
    layer:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end -- the game bars the next call in combat
        self:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key == "ESCAPE" then Close("Cancelled") end
    end)
    layer:SetScript("OnSizeChanged", function()
        if not session then return end
        LayGrid()
        for _, mover in ipairs(session.movers) do Refit(mover) end
    end)
    CreatePanel()
end

---------------------------------------------------------------- Open and close

local CLOSING = { Saved = "EditModeSave", Cancelled = "EditModeCancel", CombatExit = "EditModeCombat" }
local RESULT = { Saved = "EditModeSaved", Cancelled = "EditModeCancelled", CombatExit = "EditModeCombatExit" }

function Close(how)
    if not session then return end
    if how == "Saved" and InCombatLockdown() then how = "CombatExit" end
    local span = D.Begin("EditMode", CLOSING[how])
    EndDrag(false)
    local closing = session
    session = nil -- so that modules draw their real frames again from here on
    panel:StopMovingOrSizing()
    layer:Hide()
    local changed = 0
    for _, mover in ipairs(closing.movers) do
        if mover.reset or Moved(mover) then
            changed = changed + 1
            if how == "Saved" then Call(mover.spec.save, mover.left, mover.top, mover.reset) end
        end
    end
    for _, spec in ipairs(closing.specs) do Call(spec.active, false, how == "Saved") end
    D.Event("info", "EditMode", RESULT[how], span, changed)
    -- The settings window stays closed when a fight starts.
    if closing.reopen and how ~= "CombatExit" then ns.ShowWindow() end
    D.Finish(span)
end

function ns.OpenEditMode()
    if session then return end
    if InCombatLockdown() then
        D.Event("debug", "EditMode", "EditModeRefused")
        print("Olsen Forever: Edit Mode is not available in combat.")
        return
    end
    if #specs == 0 then
        print("Olsen Forever: Nothing to move. Switch on a module with a movable frame and reload.")
        return
    end
    local span = D.Begin("EditMode", "EditModeOpen")
    ns.UseAccent()
    if not layer then CreateLayer() end
    session = { specs = {}, movers = {}, reopen = ns.HideWindow and ns.HideWindow() }
    layer:SetPropagateKeyboardInput(true)
    layer:Show()
    LayGrid()
    PaintSnap()
    for i, spec in ipairs(specs) do
        session.specs[i] = spec
        Call(spec.active, true)
    end
    for _, spec in ipairs(session.specs) do
        local view = views[spec]
        if not view then
            view = CreateView()
            views[spec] = view
        end
        local mover = { spec = spec, view = view, reset = false }
        view.mover, view.shown = mover, nil
        view.proxy:Show()
        local left, top = Read(mover, false)
        if left then
            mover.startLeft, mover.startTop = left, top
            tinsert(session.movers, mover)
            Level(mover, #session.movers - 1)
            Place(mover, left, top)
            if spec.preview and not view.previewed then
                view.previewed = true
                Call(spec.preview, view.proxy)
            end
        else
            view.proxy:Hide()
        end
    end
    D.Event("info", "EditMode", "EditModeOpened", span, #session.movers)
    D.Finish(span)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED") -- still before the lockdown
events:SetScript("OnEvent", function()
    if not session then return end
    Close("CombatExit")
    print("Olsen Forever: Edit Mode closed for combat. Unsaved changes were discarded.")
end)
