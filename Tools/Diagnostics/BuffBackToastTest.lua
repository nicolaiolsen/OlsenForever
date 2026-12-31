-- Offline test: Buff Back's toasts keep their shape while any is up. Run from the AddOns folder:
-- lua Tools/Diagnostics/BuffBackToastTest.lua
-- No game files or SavedVariables are read.
local offered = {}

-- A frame or region that remembers its size, points and whether it is shown. Other calls do nothing.
local function Widget()
    local widget = { shown = true, width = 0, points = {}, scripts = {} }
    function widget:SetWidth(width) self.width = width end
    function widget:GetWidth() return self.width end
    function widget:SetSize(width) self.width = width end
    function widget:SetPoint(point, ...) self.points[point] = { ... } end
    function widget:ClearAllPoints() self.points = {} end
    function widget:Show() self.shown = true end
    function widget:Hide() self.shown = false end
    function widget:SetShown(shown) self.shown = shown and true or false end
    function widget:IsShown() return self.shown end
    function widget:IsMouseOver() return false end
    function widget:IsPlaying() return false end
    function widget:SetFont() return true end
    function widget:GetText() return "" end
    function widget:CreateTexture() return Widget() end
    function widget:CreateFontString() return Widget() end
    function widget:CreateAnimationGroup() return Widget() end
    function widget:CreateAnimation() return Widget() end
    return setmetatable(widget, { __index = function(_, key)
        if key:match("^%u") then return function() end end
    end })
end

local frames = {}
function CreateFrame(_, _, parent)
    local frame = Widget()
    frame.parent = parent
    frames[#frames + 1] = frame
    return frame
end
UIParent = Widget()
function UIParent:GetEffectiveScale() return 1 end
function GetPhysicalScreenSize() return 1920, 1080 end
function InCombatLockdown() return false end
function GetTime() return 100 end
function wipe(t) for key in pairs(t) do t[key] = nil end return t end
function LibStub() end
STANDARD_TEXT_FONT, RAID_CLASS_COLORS = "font", {}
C_Spell = { GetSpellTexture = function(id) return id end, GetSpellName = tostring }

OlsenForever = {
    Diagnostics = { Event = function() end, Begin = function() end, Finish = function() end },
    IsEditing = function() return false end,
    PlaySound = function() end,
    RegisterMover = function() end,
}

local ns = {
    db = { seconds = 10, timerBar = true },
    OfferedBuffs = function() return offered end,
    IsSuspended = function() return false end,
    DidRecently = function() return false end,
    ReadableUnit = function() end,
    Plain = function(value) return value end,
}
assert(loadfile("OlsenForeverBuffBack/Toast.lua"))("OlsenForeverBuffBack", ns)

local function Offer(count)
    offered = {}
    for i = 1, count do offered[i] = { i } end
end

local function Show(guid)
    ns.ShowToast({ guid = guid, name = guid, buff = "Fortitude", icon = 1 })
end

-- The anchor, then the toasts on it.
local function Toasts()
    local list = {}
    for _, frame in ipairs(frames) do
        if frame.parent == frames[1] then list[#list + 1] = frame end
    end
    return list
end

-- The buttons shown, the anchor's and toast's widths, and where each button sits.
local function Shape(toast)
    local places = {}
    for _, button in ipairs(toast.buffButtons) do
        if button.shown then places[#places + 1] = button.points.TOPRIGHT[3] + 0 end -- + 0: never "-0"
    end
    return table.concat({ frames[1].width, toast.width, toast.cast.points.BOTTOMRIGHT[3],
        table.concat(places, " ") }, "/")
end

local function Expect(toast, shape)
    assert(Shape(toast) == shape, Shape(toast) .. " is not " .. shape)
end

Offer(2)
Show("A")
local first = Toasts()[1]
Expect(first, "330/330/-60/-30 0")

-- Fewer buffs: nothing moves.
Offer(1)
ns.RefreshToasts()
Expect(first, "330/330/-60/-30")

-- More buffs: the extra one waits, and a second toast matches the first.
Offer(3)
ns.RefreshToasts()
Expect(first, "330/330/-60/-30 0")
Show("B")
Expect(Toasts()[2], "330/330/-60/-30 0")

-- One toast left still holds the width.
ns.HideToasts("Test")
first:Show()
ns.RefreshToasts()
Expect(first, "330/330/-60/-30 0")

-- Once all are gone, the next one gets the new width.
ns.HideToasts("Test")
Show("C")
Expect(first, "360/360/-90/-60 -30 0")

-- No buffs: the name's button reaches the thank button.
ns.HideToasts("Test")
Offer(0)
Show("D")
Expect(first, "300/300/0/")
Offer(2)
ns.RefreshToasts()
Expect(first, "300/300/-30/0")

return "BuffBackToastTest passed"
