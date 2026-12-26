-- The settings window, built the first time it is opened. Its look follows AES (near-black
-- surfaces, black edges, value box and steppers beside each slider, pill switches) and it
-- takes EllesmereUI's accent color when that is running. Neither addon is required.
local _, ns = ...

local WINDOW = { 8 / 255, 8 / 255, 10 / 255, 0.95 }
local FIELD = { 19 / 255, 19 / 255, 21 / 255, 1 }
local TEXT = { 0.914, 0.922, 0.945 }
local SOFT = { 0.678, 0.678, 0.678 }
local ACCENT = { 0.416, 0.510, 0.784 }
local AES_FONT = "Interface\\AddOns\\atrocityEssentials\\Media\\Fonts\\Expressway.TTF"

local WIDTH, PAD, ROW, HEADER = 340, 14, 36, 34
local TRACK_WIDTH = 130
local window
local refreshers = {}

local function Text(parent, size, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    if not fs:SetFont(AES_FONT, size, "OUTLINE") then
        fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    end
    fs:SetTextColor(color[1], color[2], color[3])
    return fs
end

-- A filled box with a one-pixel black edge.
local function Box(frame, color)
    local px = ns.Pixel()
    local edge = frame:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(0, 0, 0, 1)
    local fill = frame:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", px, -px)
    fill:SetPoint("BOTTOMRIGHT", -px, px)
    fill:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return fill
end

local function HoverWash(button)
    local wash = button:CreateTexture(nil, "HIGHLIGHT")
    wash:SetAllPoints()
    wash:SetColorTexture(1, 1, 1, 0.06)
end

local function Row(index, label)
    local row = CreateFrame("Frame", nil, window)
    row:SetSize(WIDTH - PAD * 2, ROW)
    row:SetPoint("TOPLEFT", PAD, -HEADER - 6 - (index - 1) * ROW)
    local title = Text(row, 13, TEXT)
    title:SetPoint("LEFT")
    title:SetText(label)
    return row
end

-- Label on the left; value box, minus, track and plus on the right.
local function AddSlider(index, label, key, low, high)
    local row = Row(index, label)

    local function Stepper(sign, delta)
        local b = CreateFrame("Button", nil, row)
        b:SetSize(18, 20)
        HoverWash(b)
        local caption = Text(b, 14, SOFT)
        caption:SetPoint("CENTER")
        caption:SetText(sign)
        b:SetScript("OnClick", function() row.slider:SetValue(ns.db[key] + delta) end)
        return b
    end
    local plus = Stepper("+", 1)
    plus:SetPoint("RIGHT")

    local s = CreateFrame("Slider", nil, row)
    row.slider = s
    s:SetSize(TRACK_WIDTH, 14)
    s:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    s:SetOrientation("HORIZONTAL")
    s:EnableMouse(true)
    s:EnableMouseWheel(true)

    local track = CreateFrame("Frame", nil, s)
    track:SetFrameLevel(s:GetFrameLevel())
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(6)
    Box(track, FIELD)

    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(14, 12)
    thumb:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    s:SetThumbTexture(thumb)
    local fill = s:CreateTexture(nil, "ARTWORK")
    fill:SetHeight(4)
    fill:SetPoint("LEFT", 1, 0)
    fill:SetPoint("RIGHT", thumb, "LEFT")
    fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.35)

    local minus = Stepper("-", -1)
    minus:SetPoint("RIGHT", s, "LEFT", -2, 0)

    local value = CreateFrame("EditBox", nil, row)
    value:SetSize(50, 22)
    value:SetPoint("RIGHT", minus, "LEFT", -2, 0)
    Box(value, FIELD)
    if not value:SetFont(AES_FONT, 12, "OUTLINE") then value:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE") end
    value:SetJustifyH("CENTER")
    value:SetAutoFocus(false)

    s:SetMinMaxValues(low, high)
    s:SetValueStep(1)
    s:SetObeyStepOnDrag(true)

    local function Refresh()
        s:SetValue(ns.db[key])
        value:SetText(ns.db[key] .. " px")
    end
    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v + 0.5)
        if v == ns.db[key] then return end
        ns.db[key] = v
        value:SetText(v .. " px")
        ns.Update()
    end)
    s:SetScript("OnMouseWheel", function(self, delta) self:SetValue(ns.db[key] + delta) end)

    value:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    value:SetScript("OnEnterPressed", function(self)
        local typed = tonumber(self:GetText():match("%d+"))
        if typed then s:SetValue(math.max(low, math.min(high, typed))) end
        self:ClearFocus()
    end)
    value:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    value:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        Refresh()
    end)
    refreshers[#refreshers + 1] = Refresh
end

-- Label on the left, pill switch on the right.
local function AddSwitch(index, label, key)
    local row = Row(index, label)
    local pill = CreateFrame("Button", nil, row)
    pill:SetSize(34, 16)
    pill:SetPoint("RIGHT")
    local track = Box(pill, FIELD)
    HoverWash(pill)
    local knob = pill:CreateTexture(nil, "OVERLAY")
    knob:SetSize(10, 10)

    pill:SetScript("OnClick", function()
        ns.db[key] = not ns.db[key]
        ns.RefreshOptions()
        ns.Update()
    end)
    refreshers[#refreshers + 1] = function()
        local on = ns.db[key]
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", on and 21 or 3, 0)
        if on then
            knob:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
            track:SetColorTexture(0.055 + ACCENT[1] * 0.3, 0.055 + ACCENT[2] * 0.3, 0.055 + ACCENT[3] * 0.3, 1)
        else
            knob:SetColorTexture(0.427, 0.427, 0.45, 1)
            track:SetColorTexture(FIELD[1], FIELD[2], FIELD[3], 1)
        end
    end
end

function ns.RefreshOptions()
    for _, refresh in ipairs(refreshers) do refresh() end
end

local function Build()
    local eui = EllesmereUI and EllesmereUI.ELLESMERE_GREEN
    if eui and eui.r then ACCENT = { eui.r, eui.g, eui.b } end

    window = CreateFrame("Frame", "ForeverSnackBarOptions", UIParent)
    window:Hide()
    window:SetSize(WIDTH, HEADER + 12 + ROW * 4)
    window:SetPoint("CENTER", 0, 100)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:SetScript("OnShow", ns.RefreshOptions)
    tinsert(UISpecialFrames, "ForeverSnackBarOptions") -- Escape closes it
    Box(window, WINDOW)

    local title = Text(window, 14, ACCENT)
    title:SetPoint("TOPLEFT", PAD, -11)
    title:SetText("Forever Snack Bar")
    local line = window:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -HEADER)
    line:SetPoint("TOPRIGHT", -1, -HEADER)
    line:SetHeight(ns.Pixel())
    line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.6)

    local close = CreateFrame("Button", nil, window)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -6, -5)
    HoverWash(close)
    local x = Text(close, 14, SOFT)
    x:SetPoint("CENTER")
    x:SetText("x")
    close:SetScript("OnClick", function() window:Hide() end)

    AddSlider(1, "Icon Size", "size", 16, 80)
    AddSlider(2, "Spacing", "spacing", 0, 40)
    AddSwitch(3, "Vertical", "vertical")
    AddSwitch(4, "Lock Position", "locked")
end

function ns.ToggleOptions()
    if not window then Build() end
    window:SetShown(not window:IsShown())
end
