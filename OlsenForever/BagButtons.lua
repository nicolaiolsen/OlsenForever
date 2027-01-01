-- Buttons that modules put on the bag window, in three groups:
--   1: right side, on the bag-slot row under Sort, growing left
--   2: the header's icon row, after the view, bag and keyring icons, growing right
--   3: outside the window's top left corner, growing down
-- A button that doesn't fit its group goes on at the end of group 3. So does group 1 while
-- the bag-slot row is hidden. The window is atrocityEssentials' (AE_BagsFrame); with
-- EllesmereUI's bags everything goes in group 3. Neither: no buttons. This only hooks into
-- those addons, so their updates don't remove it; a missing part means no buttons and one warning.
--
--   local button = OlsenForever.BagButtons.Register({
--       id = "MageComprehend", module = "Mage", group = 1, order = 10,
--       secure = true,          -- a click runs the attributes set in update
--       update = function(b) b:SetShown(...) b:SetIcon(...) b:SetCount(...) b:SetEnabled(...)
--           b:SetAttributes({ type = "spell", ... }) end,
--       tooltip = function(tip, b) tip:AddLine(...) end,
--       onClick = function(b, mouse) end, -- buttons that aren't secure
--       combatLocked = true,    -- a button that isn't secure but does nothing in combat
--       onHide = function(b) end, -- the bag window closed
--   })
--   button:Refresh() -- next frame, and only while the window is open
--   b:SetLit(on) -- a gold border, for a mode that is on
--   OlsenForever.BagButtons.Host() -- 1 and the atrocityEssentials Bags module, 2 for EllesmereUI, or nil
--
-- update(b, reason) runs when the window opens, at Refresh, and just before a click on a
-- secure button with reason "click".
-- Secure buttons are a protected overlay on UIParent over the visible icon. It hides as combat
-- starts, so the bag window stays free to move and open in combat, and comes back after.

local D = OlsenForever.Diagnostics
local BagButtons = {}
OlsenForever.BagButtons = BagButtons

local GAP = 3
local HEADER_SIZE, OUTSIDE_SIZE = 20, 28
local MODULE = "BagButtons"

local entries = {} -- in the order they were registered
local host -- { kind = 1 for atrocityEssentials or 2 for EllesmereUI, win, bags }
local queued, warned, searching, gaveUp
local combat -- set as combat starts, a moment before the lockdown
local function Locked() return combat or InCombatLockdown() end
local Button = {}
Button.__index = Button

local function Sorted()
    local list = {}
    for _, e in ipairs(entries) do list[#list + 1] = e end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    return list
end

local function Warn(name)
    if warned then return end
    warned = true
    D.Event("warning", MODULE, name)
end

-- EllesmereUI can show another character's bags, where these buttons would act on yours.
local function Offline()
    if host.kind ~= 2 then return false end
    local eui = _G.EllesmereUI and _G.EllesmereUI._ModuleNS and _G.EllesmereUI._ModuleNS.EllesmereUIBags
    return eui and type(eui.OfflineUp) == "function" and eui.OfflineUp() and true or false
end

---------------------------------------------------------------- Finding the window

local function AESBags()
    local aes = _G.atrocityEssentials
    if type(aes) ~= "table" or type(aes.GetModule) ~= "function" then return end
    local ok, bags = pcall(aes.GetModule, aes, "Bags", true)
    if ok and type(bags) == "table" and bags.active then return bags end
end

local Refresh, HideOverlays

local function Attach()
    if host then return true end
    local span = D.Begin(MODULE, "Attach")
    local bags = AESBags()
    if bags then
        if not bags.win then
            D.Finish(span, "NotBuilt") -- made at login, maybe after this
            return false
        end
        if not (bags.header and bags.sortBtn and bags.bagsBtn and bags.title
            and type(bags.Layout) == "function" and type(bags.UpdateKeyringButton) == "function") then
            Warn("HookPointMissing")
            gaveUp = true -- an update renamed a part; no buttons until the next reload
            D.Finish(span, "Missing")
            return false
        end
        host = { kind = 1, win = bags.win, bags = bags }
        -- Bank views share these functions; only the bag window counts.
        local function Relayout(view) if view == bags then Refresh() end end
        hooksecurefunc(bags, "Layout", Relayout)
        hooksecurefunc(bags, "UpdateKeyringButton", Relayout)
    elseif type(_G.EUI_Bags) == "table" and _G.EUI_Bags.HookScript then
        host = { kind = 2, win = _G.EUI_Bags }
    else
        D.Finish(span, "NoHost")
        return false
    end
    host.win:HookScript("OnShow", function() Refresh() end)
    host.win:HookScript("OnHide", function()
        HideOverlays()
        for _, e in ipairs(entries) do
            -- One module's error is reported, and the others still hear about it.
            if e.spec.onHide then
                local ok, err = pcall(e.spec.onHide, e)
                if not ok then geterrorhandler()(err) end
            end
        end
    end)
    D.Event("info", MODULE, "HostAttached", span, host.kind)
    D.Finish(span, "Done")
    return true
end

-- The window is built at login, after some addons' PLAYER_LOGIN.
local function Search()
    if searching or host or gaveUp or #entries == 0 then return end
    searching = true
    local tries = 0
    local function Try()
        tries = tries + 1
        if Attach() then
            Refresh()
        elseif tries < 3 and not gaveUp then
            C_Timer.After(tries * 2, Try)
        else
            gaveUp = true
            D.Event("debug", MODULE, "NoHost")
        end
    end
    Try()
end

---------------------------------------------------------------- The buttons

local function Skins()
    local ns = _G.atrocityEssentials and _G.atrocityEssentials.NS
    return ns and ns.Skins
end

local function ShowTip(e, owner)
    if not e.spec.tooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    e.spec.tooltip(GameTooltip, e)
    if (e.secure or e.spec.combatLocked) and Locked() then
        GameTooltip:AddLine("Out of combat only", 1, 0.3, 0.3)
    end
    GameTooltip:Show()
end

local GOLD = { 1, 0.82, 0 }

local function Paint(e)
    if not e.cell then return end
    local off = not e.enabled or ((e.secure or e.spec.combatLocked) and Locked())
    e.cell.icon:SetTexture(e.icon)
    e.cell.icon:SetDesaturated(off)
    e.cell.icon:SetAlpha(off and 0.5 or 1)
    e.cell.count:SetText(e.count and e.count > 0 and e.count or "")
    for _, edge in ipairs(e.cell.lit) do edge:SetShown(e.lit and true or false) end
end

-- Four thin gold edges over the cell, shown while lit.
local function MakeLit(cell)
    local px = OlsenForever.UI and OlsenForever.UI.Pixel and OlsenForever.UI.Pixel() or 1
    local size = px * 2
    local edges = {}
    local function Edge(a, b, width, height)
        local t = cell:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        t:SetPoint(a)
        t:SetPoint(b)
        if width then t:SetWidth(width) else t:SetHeight(height) end
        t:Hide()
        edges[#edges + 1] = t
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, size)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, size)
    Edge("TOPLEFT", "BOTTOMLEFT", size)
    Edge("TOPRIGHT", "BOTTOMRIGHT", size)
    return edges
end

local function MakeCell(e)
    local cell = CreateFrame("Button", nil, host.win)
    local skins = Skins()
    if host.kind == 1 and skins and skins.Plate then
        skins.Plate(cell)
    else
        local back = cell:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0, 0, 0, 0.6)
    end
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetPoint("TOPLEFT", 2, -2)
    cell.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cell.count = cell:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    cell.count:SetPoint("BOTTOMRIGHT", -1, 1)
    local shine = cell:CreateTexture(nil, "HIGHLIGHT")
    shine:SetAllPoints(cell.icon)
    shine:SetColorTexture(1, 1, 1, 0.15)
    cell.lit = MakeLit(cell)
    cell:SetScript("OnEnter", function(self)
        -- Clicking the window raises it, and the cell with it, over the secure overlay.
        -- The mouse then reaches the cell: lift the overlay back on top.
        local overlay = e.overlay
        if overlay and overlay:IsShown() and not Locked() then
            D.Count(MODULE, "CellHovers") -- the overlay should have had the mouse
            overlay:SetFrameLevel(self:GetFrameLevel() + 2)
        end
        ShowTip(e, self)
    end)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if not e.secure then
        cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        cell:SetScript("OnClick", function(self, mouse)
            if e.spec.combatLocked and Locked() then return end
            if e.enabled and e.spec.onClick then
                e.spec.onClick(e, mouse)
                Paint(e)
                if GameTooltip:IsOwned(self) then ShowTip(e, self) end -- its text may follow the state
            end
        end)
    end
    cell:Hide()
    e.cell = cell
end

-- Protected attributes only change out of combat. Old keys are cleared first.
local function ApplySecure(e)
    if not e.secure then return end
    if InCombatLockdown() or not e.overlay then
        e.secureDirty = true
        D.Count(MODULE, "SecureQueued")
        return
    end
    e.secureDirty = nil
    for key in pairs(e.setKeys) do
        if not (e.attributes and e.attributes[key] ~= nil) then e.overlay:SetAttribute(key, nil) end
    end
    e.setKeys = {}
    for key, value in pairs(e.attributes or {}) do
        e.overlay:SetAttribute(key, value)
        e.setKeys[key] = true
    end
    D.Count(MODULE, "SecureApplies")
end

-- reason is "click" just before a secure click, so the module can look again.
local function RunUpdate(e, reason)
    if e.spec.update then e.spec.update(e, reason) end
    ApplySecure(e)
    Paint(e)
end

local function MakeOverlay(e)
    if e.overlay or InCombatLockdown() then return end
    local overlay = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    overlay:RegisterForClicks("LeftButtonUp")
    overlay:SetAttribute("useOnKeyDown", false)
    overlay:SetScript("PreClick", function()
        if InCombatLockdown() then return end
        D.Count(MODULE, "PreClicks")
        RunUpdate(e, "click") -- the target may have moved since the last refresh
    end)
    -- A click can use up the last one; lay out again after it.
    overlay:SetScript("PostClick", function() Refresh() end)
    overlay:SetScript("OnEnter", function(self)
        D.Count(MODULE, "OverlayHovers")
        if e.cell then e.cell:LockHighlight() end
        ShowTip(e, self)
    end)
    overlay:SetScript("OnLeave", function()
        if e.cell then e.cell:UnlockHighlight() end
        GameTooltip:Hide()
    end)
    overlay:Hide()
    e.overlay, e.setKeys = overlay, {}
end

local function SyncOverlay(e)
    local overlay = e.overlay
    if not overlay or InCombatLockdown() then return end
    local on = e.placed and e.enabled and host and host.win:IsVisible()
    if on then
        -- Above the window's strata: at the same strata the window raises itself, and the
        -- icon under it, over the overlay when it opens or is clicked (as EllesmereUI found).
        overlay:SetFrameStrata("DIALOG")
        overlay:ClearAllPoints()
        overlay:SetAllPoints(e.cell)
        overlay:Show()
    else
        overlay:Hide()
        overlay:ClearAllPoints()
    end
end

function HideOverlays()
    if InCombatLockdown() then return end
    for _, e in ipairs(entries) do
        if e.overlay then
            e.overlay:Hide()
            e.overlay:ClearAllPoints()
        end
    end
end

---------------------------------------------------------------- Layout

local function Put(e, size, point, anchor, relative, x, y)
    local cell = e.cell
    cell:ClearAllPoints()
    cell:SetSize(size, size)
    cell:SetPoint(point, anchor, relative, x, y)
    -- Above the header, which takes the mouse for dragging the window.
    cell:SetFrameLevel(host.win:GetFrameLevel() + 10)
    cell:Show()
    e.placed = true
end

-- Group 1 on the bag-slot row, right to left from under Sort.
local function PlaceRow(list, rest)
    local bags = host.bags
    local row, sort = bags.bagRow, bags.sortBtn
    local rowTop, rowRight = row and row:IsShown() and row:GetTop(), row and row:GetRight()
    local sortRight, sortBottom = sort:GetRight(), sort:GetBottom()
    if not (rowTop and rowRight and sortRight and sortBottom) then
        for _, e in ipairs(list) do rest[#rest + 1] = e end
        return
    end
    local size = row:GetHeight()
    local x = 0
    for _, e in ipairs(list) do
        if sortRight + x - size < rowRight + 6 then
            rest[#rest + 1] = e
        else
            Put(e, size, "TOPRIGHT", sort, "BOTTOMRIGHT", x, rowTop - sortBottom)
            x = x - size - GAP
        end
    end
end

-- Group 2 left to right after the last shown header icon, stopping before the title.
local function PlaceHeader(list, rest)
    local bags = host.bags
    local anchor, right
    for _, key in ipairs({ "bagsBtn", "reagentBtn", "keyringBtn" }) do
        local b = bags[key] -- each may be missing
        local r = b and b:IsShown() and b:GetRight()
        if r and (not right or r > right) then anchor, right = b, r end
    end
    local limit = bags.title:GetLeft()
    if not (anchor and limit) then
        for _, e in ipairs(list) do rest[#rest + 1] = e end
        return
    end
    local x = GAP
    for _, e in ipairs(list) do
        if right + x + HEADER_SIZE > limit - 6 then
            rest[#rest + 1] = e
        else
            Put(e, HEADER_SIZE, "LEFT", anchor, "RIGHT", x, 0)
            x = x + HEADER_SIZE + GAP
        end
    end
end

local function PlaceOutside(list)
    for i, e in ipairs(list) do
        Put(e, OUTSIDE_SIZE, "TOPRIGHT", host.win, "TOPLEFT", -4, -(i - 1) * (OUTSIDE_SIZE + GAP))
    end
end

local function Layout()
    local span = D.Begin(MODULE, "Layout")
    local groups, outside = { {}, {}, {} }, {}
    local offline = Offline()
    for _, e in ipairs(Sorted()) do
        e.placed = nil
        if e.cell then
            e.cell:Hide()
            if e.shown and not offline then
                local group = host.kind == 1 and groups[e.group] and e.group or 3
                table.insert(groups[group], e)
            end
        end
    end
    -- Group 3's own buttons first, then what didn't fit inside.
    for _, e in ipairs(groups[3]) do outside[#outside + 1] = e end
    local own = #outside
    if host.kind == 1 then
        PlaceRow(groups[1], outside)
        PlaceHeader(groups[2], outside)
        if #outside > own then D.Event("debug", MODULE, "Overflow", span, #outside - own) end
    else
        for _, e in ipairs(groups[1]) do outside[#outside + 1] = e end
        for _, e in ipairs(groups[2]) do outside[#outside + 1] = e end
    end
    PlaceOutside(outside)
    for _, e in ipairs(entries) do SyncOverlay(e) end
    D.Count(MODULE, "Layouts")
    D.Finish(span, "Done")
end

local function Run()
    queued = nil
    if not host then return end -- Search attaches, at login
    if not host.win:IsVisible() then
        D.Count(MODULE, "RefreshSkips")
        return
    end
    -- On a timer: traced alone, its parts still profiled.
    local span = D.Begin(MODULE, "Refresh", nil, "tick")
    for _, e in ipairs(entries) do
        if not e.cell then MakeCell(e) end
        if e.secure then MakeOverlay(e) end
        RunUpdate(e)
    end
    Layout()
    D.Finish(span, "Done")
end

-- Bursts of changes are drawn once, on the next frame.
function Refresh()
    D.Count(MODULE, "RefreshesQueued")
    if queued then
        D.Count(MODULE, "RefreshesBatched")
        return
    end
    queued = true
    C_Timer.After(0, Run)
end

---------------------------------------------------------------- What a module calls

function Button:SetShown(on) self.shown = on and true or false end
function Button:SetEnabled(on) self.enabled = on and true or false end
function Button:SetIcon(texture) self.icon = texture end
function Button:SetCount(n) self.count = n end
function Button:SetAttributes(attributes) self.attributes = attributes end
function Button:SetLit(on)
    self.lit = on and true or false
    Paint(self)
end

-- The bag window found: 1 and the atrocityEssentials Bags module, 2 for EllesmereUI, or nil.
function BagButtons.Host()
    if host then return host.kind, host.bags end
end
function Button:Refresh() Refresh() end

function BagButtons.Register(spec)
    assert(type(spec.id) == "string" and spec.id:match("^[%w_]+$"), "BagButtons: id needs letters, digits or _")
    local e = setmetatable({
        spec = spec, id = spec.id, group = spec.group or 3, order = spec.order or 100,
        secure = spec.secure and true or false, shown = false, enabled = true,
    }, Button)
    entries[#entries + 1] = e
    if IsLoggedIn() then C_Timer.After(0, Search) end
    return e
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        C_Timer.After(1, Search) -- modules may register in their own PLAYER_LOGIN, after this
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Fires just before the lockdown: the last moment the overlays can be hidden.
        combat = true
        for _, e in ipairs(entries) do
            if e.overlay and e.overlay:IsShown() then D.Count(MODULE, "CombatHides") end
            Paint(e)
        end
        HideOverlays()
    elseif event == "PLAYER_REGEN_ENABLED" then
        combat = nil
        if not host then return end
        for _, e in ipairs(entries) do
            if e.secureDirty then ApplySecure(e) end
        end
        Refresh()
    end
end)
