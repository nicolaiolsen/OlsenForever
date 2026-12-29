-- What the settings pages are made of. The look follows AES (near-black surfaces, black
-- edges, pill switches, value box and steppers beside each slider).
local _, ns = ...

ns.TEXT = { 0.914, 0.922, 0.945 }
ns.SOFT = { 0.678, 0.678, 0.678 }
ns.ACCENT = { 0.416, 0.510, 0.784 } -- replaced by EllesmereUI's when that is running
ns.PAGE_WIDTH = 372

OlsenForever.UI = ns -- for modules with a window of their own

local FIELD = { 19 / 255, 19 / 255, 21 / 255, 1 }
local LIT = { 52 / 255, 52 / 255, 58 / 255, 1 }
local AES_FONT = "Interface\\AddOns\\atrocityEssentials\\Media\\Fonts\\Expressway.TTF"
local ROW = 32

-- Takes over EllesmereUI's accent color. Call it before building a window.
function ns.UseAccent()
    local eui = EllesmereUI and EllesmereUI.ELLESMERE_GREEN
    if eui and eui.r then ns.ACCENT = { eui.r, eui.g, eui.b } end
end

-- One screen pixel, so thin lines stay sharp.
function ns.Pixel()
    local _, height = GetPhysicalScreenSize()
    if not height or height <= 0 then height = 1080 end
    return 768 / height / UIParent:GetEffectiveScale()
end

local function SetFont(object, size)
    if not object:SetFont(AES_FONT, size, "OUTLINE") then
        object:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    end
end

function ns.Text(parent, size, color)
    local text = parent:CreateFontString(nil, "OVERLAY")
    SetFont(text, size)
    text:SetTextColor(color[1], color[2], color[3])
    return text
end

-- A filled box with a one-pixel black edge.
function ns.Box(frame, color)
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

function ns.HoverWash(button)
    local wash = button:CreateTexture(nil, "HIGHLIGHT")
    wash:SetAllPoints()
    wash:SetColorTexture(1, 1, 1, 0.06)
end

function ns.CreateButton(parent, width, label, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 24)
    button.fill = ns.Box(button, FIELD)
    ns.HoverWash(button)
    button.label = ns.Text(button, 12, ns.TEXT)
    button.label:SetPoint("CENTER")
    button.label:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
end

-- Marks the chosen one in a row of buttons: brighter, with a line under it.
function ns.SetLit(button, on)
    if not button.line then
        button.line = button:CreateTexture(nil, "ARTWORK")
        button.line:SetPoint("BOTTOMLEFT", 1, 1)
        button.line:SetPoint("BOTTOMRIGHT", -1, 1)
        button.line:SetHeight(2)
    end
    button.line:SetColorTexture(ns.ACCENT[1], ns.ACCENT[2], ns.ACCENT[3], 1)
    button.line:SetShown(on)
    local fill, text = on and LIT or FIELD, on and ns.TEXT or ns.SOFT
    button.fill:SetColorTexture(fill[1], fill[2], fill[3], 1)
    button.label:SetTextColor(text[1], text[2], text[3])
end

-- setup(root) fills the menu, as with the game's own dropdowns.
function ns.CreateDropdown(parent, width, setup)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    dropdown:SetSize(width, 24)
    if dropdown.Background then dropdown.Background:SetAlpha(0) end
    ns.Box(dropdown, FIELD)
    ns.HoverWash(dropdown)
    if dropdown.Text then SetFont(dropdown.Text, 12) end
    dropdown:SetupMenu(function(_, root) setup(root) end)
    return dropdown
end

-- A pill switch. get() says whether it is on; it repaints itself after a click.
function ns.CreateSwitch(parent, get, onClick)
    local pill = CreateFrame("Button", nil, parent)
    pill:SetSize(34, 16)
    local track = ns.Box(pill, FIELD)
    ns.HoverWash(pill)
    local knob = pill:CreateTexture(nil, "OVERLAY")
    knob:SetSize(10, 10)

    function pill.Paint()
        local on, accent = get(), ns.ACCENT
        pill.on = on
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", on and 21 or 3, 0)
        if on then
            knob:SetColorTexture(accent[1], accent[2], accent[3], 1)
            track:SetColorTexture(0.055 + accent[1] * 0.3, 0.055 + accent[2] * 0.3, 0.055 + accent[3] * 0.3, 1)
        else
            knob:SetColorTexture(0.427, 0.427, 0.45, 1)
            track:SetColorTexture(FIELD[1], FIELD[2], FIELD[3], 1)
        end
    end
    pill:SetScript("OnClick", function()
        onClick()
        pill.Paint()
    end)
    pill.Paint()
    return pill
end

-- A button with two lines: what it does on top, the price below. While a price is coming in
-- ("...") or a purchase runs ("Buying"), a ring turns in their place.
local PriceButton = {}
local SPINNER = "Interface\\AddOns\\OlsenForever\\Media\\Spinner.tga" -- white, so it takes the accent
local WAITING = { ["..."] = true, Buying = true }

function PriceButton:Spin(on)
    self.label:SetShown(not on)
    self.price:SetShown(not on)
    self.spinner:SetShown(on)
    if not on then
        self.spin:Stop()
    elseif not self.spin:IsPlaying() then
        self.spinner:SetVertexColor(ns.ACCENT[1], ns.ACCENT[2], ns.ACCENT[3]) -- EllesmereUI's may come later
        self.spin:Play()
    end
end

function PriceButton:Fill(label, price, usable, high)
    self:Spin(WAITING[label] or WAITING[price] or false)
    self.label:SetText(label)
    self.price:SetText(price)
    local color = high and { 1, 0.8, 0.35 } or ns.TEXT
    self.price:SetTextColor(color[1], color[2], color[3])
    self:SetEnabled(usable == true)
    self.label:SetAlpha(usable and 1 or 0.5)
    self.price:SetAlpha(usable and 1 or 0.5)
end

function ns.CreatePriceButton(parent, width, height, onClick)
    local button = Mixin(ns.CreateButton(parent, width, "", onClick), PriceButton)
    button:SetHeight(height)
    button.label:ClearAllPoints()
    button.label:SetPoint("CENTER", 0, 7)
    button.price = ns.Text(button, 11, ns.TEXT)
    button.price:SetPoint("CENTER", 0, -7)
    -- Drawn at 64 px and filtered smoothly, so the thin ring stays whole this small.
    local spinner = button:CreateTexture(nil, "OVERLAY")
    spinner:SetTexture(SPINNER, "CLAMP", "CLAMP", "TRILINEAR")
    spinner:SetSnapToPixelGrid(false)
    spinner:SetTexelSnappingBias(0)
    local size = math.min(28, height - 6)
    spinner:SetSize(size, size)
    spinner:SetPoint("CENTER")
    spinner:Hide()
    button.spinner = spinner
    button.spin = spinner:CreateAnimationGroup()
    button.spin:SetLooping("REPEAT")
    local turn = button.spin:CreateAnimation("Rotation")
    turn:SetDegrees(-360) -- clockwise, the bright end first
    turn:SetDuration(1)
    button:HookScript("OnHide", function(self) self.spin:Stop() end)
    return button
end

-- A list that scrolls with the mouse wheel, `step` at a time. Put its lines on list.sheet, set
-- list.content to their height and call list:Scroll(list.offset).
local Scroller = {}

function Scroller:Scroll(offset)
    local room = math.max(self.content - self:GetHeight(), 0)
    self.offset = math.min(math.max(offset, 0), room)
    self:SetVerticalScroll(self.offset)
    self.thumb:SetShown(room > 0)
    if room > 0 then
        local height = self:GetHeight()
        local size = math.max(height * height / self.content, 20)
        self.thumb:SetHeight(size)
        self.thumb:ClearAllPoints()
        self.thumb:SetPoint("TOPLEFT", self, "TOPRIGHT", 4, -(height - size) * self.offset / room)
    end
end

function ns.CreateScroller(parent, step)
    local list = Mixin(CreateFrame("ScrollFrame", nil, parent), Scroller)
    list.offset, list.content = 0, 0
    list.sheet = CreateFrame("Frame", nil, list)
    list.sheet:SetSize(1, 1)
    list:SetScrollChild(list.sheet)
    list.thumb = parent:CreateTexture(nil, "ARTWORK")
    list.thumb:SetWidth(3)
    list.thumb:SetColorTexture(ns.ACCENT[1], ns.ACCENT[2], ns.ACCENT[3], 0.7)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta) self:Scroll(self.offset - delta * step) end)
    return list
end

local COIN = "%d|TInterface\\MoneyFrame\\UI-%sIcon:11:11:1:0|t"

-- "3g 20s 5c", with the game's coins for the letters.
function ns.Coins(copper)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then tinsert(parts, COIN:format(gold, "Gold")) end
    if silver > 0 then tinsert(parts, COIN:format(silver, "Silver")) end
    if rest > 0 or #parts == 0 then tinsert(parts, COIN:format(rest, "Copper")) end
    return table.concat(parts, " ")
end

---------------------------------------------------------------- Rows

-- Controls go on a row from right to left. db[key] holds the setting; the optional
-- changed() runs after it is changed here.
local Row = {}

function Row:Place(control, gap)
    if self.last then
        control:SetPoint("RIGHT", self.last, "LEFT", -(gap or 10), 0)
    else
        control:SetPoint("RIGHT")
    end
    self.last = control
end

function Row:AddSwitch(db, key, changed)
    local switch = ns.CreateSwitch(self, function() return db[key] end, function()
        db[key] = not db[key]
        if changed then changed() end
    end)
    self:Place(switch)
    tinsert(self.page.refreshers, switch.Paint)
    return self
end

function Row:AddButton(label, onClick)
    self:Place(ns.CreateButton(self, 80, label, onClick))
    return self
end

function Row:AddMenu(setup)
    local dropdown = ns.CreateDropdown(self, 180, setup)
    self:Place(dropdown)
    tinsert(self.page.menus, dropdown)
    return self
end

-- Value box, minus, track and plus. Whole numbers, of pixels unless another unit is given.
function Row:AddSlider(db, key, low, high, changed, unit)
    unit = unit or "px"
    local slider = CreateFrame("Slider", nil, self)
    local accent = ns.ACCENT

    local function Stepper(sign, delta)
        local button = CreateFrame("Button", nil, self)
        button:SetSize(18, 20)
        ns.HoverWash(button)
        local caption = ns.Text(button, 14, ns.SOFT)
        caption:SetPoint("CENTER")
        caption:SetText(sign)
        button:SetScript("OnClick", function() slider:SetValue(db[key] + delta) end)
        return button
    end

    self:Place(Stepper("+", 1))
    self:Place(slider, 2)
    self:Place(Stepper("-", -1), 2)

    slider:SetSize(130, 14)
    slider:SetOrientation("HORIZONTAL")
    slider:EnableMouse(true)
    slider:EnableMouseWheel(true)
    local track = CreateFrame("Frame", nil, slider)
    track:SetFrameLevel(slider:GetFrameLevel())
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(6)
    ns.Box(track, FIELD)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(14, 12)
    thumb:SetColorTexture(accent[1], accent[2], accent[3], 1)
    slider:SetThumbTexture(thumb)
    local fill = slider:CreateTexture(nil, "ARTWORK")
    fill:SetHeight(4)
    fill:SetPoint("LEFT", 1, 0)
    fill:SetPoint("RIGHT", thumb, "LEFT")
    fill:SetColorTexture(accent[1], accent[2], accent[3], 0.35)

    local value = CreateFrame("EditBox", nil, self)
    value:SetSize(50, 22)
    self:Place(value, 2)
    ns.Box(value, FIELD)
    SetFont(value, 12)
    value:SetJustifyH("CENTER")
    value:SetAutoFocus(false)

    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)

    local function Refresh()
        slider:SetValue(db[key])
        value:SetText(db[key] .. " " .. unit)
    end
    slider:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v + 0.5)
        if v == db[key] then return end
        db[key] = v
        value:SetText(v .. " " .. unit)
        if changed then changed() end
    end)
    slider:SetScript("OnMouseWheel", function(_, delta) slider:SetValue(db[key] + delta) end)

    value:SetScript("OnEditFocusGained", function() value:HighlightText() end)
    value:SetScript("OnEnterPressed", function()
        local typed = tonumber(value:GetText():match("%d+"))
        if typed then slider:SetValue(math.max(low, math.min(high, typed))) end
        value:ClearFocus()
    end)
    value:SetScript("OnEscapePressed", function() value:ClearFocus() end)
    value:SetScript("OnEditFocusLost", function()
        value:HighlightText(0, 0)
        Refresh()
    end)
    tinsert(self.page.refreshers, Refresh)
    return self
end

---------------------------------------------------------------- Pages

local Page = {}

function Page:AddHeader(text)
    if self.height > 0 then self.height = self.height + 8 end
    local header = ns.Text(self, 13, ns.ACCENT)
    header:SetPoint("TOPLEFT", 0, -self.height - 6)
    header:SetText(text)
    self.height = self.height + 24
end

function Page:AddRow(label)
    local row = Mixin(CreateFrame("Frame", nil, self), Row)
    row.page = self
    row:SetSize(ns.PAGE_WIDTH, ROW)
    row:SetPoint("TOPLEFT", 0, -self.height)
    local title = ns.Text(row, 13, ns.TEXT)
    title:SetPoint("LEFT")
    title:SetText(label)
    self.height = self.height + ROW
    return row
end

-- A line of buttons at the bottom of a page: { label, onClick }, ... A label that is a
-- function is asked again whenever the page refreshes.
function Page:AddButtons(...)
    self.height = self.height + 10
    for i, spec in ipairs({ ... }) do
        local label, onClick = spec[1], spec[2]
        local button = ns.CreateButton(self, 120, "", function()
            onClick()
            self:Refresh()
        end)
        button:SetPoint("TOPLEFT", (i - 1) * 128, -self.height)
        tinsert(self.refreshers, function()
            button.label:SetText(type(label) == "function" and label() or label)
        end)
    end
    self.height = self.height + 24
end

function Page:Refresh()
    for _, refresh in ipairs(self.refreshers) do refresh() end
end

function ns.CreatePage(parent)
    local page = Mixin(CreateFrame("Frame", nil, parent), Page)
    page:Hide()
    page.refreshers, page.menus, page.height = {}, {}, 0
    page:SetScript("OnShow", function()
        for _, menu in ipairs(page.menus) do menu:GenerateMenu() end
        page:Refresh()
    end)
    return page
end
