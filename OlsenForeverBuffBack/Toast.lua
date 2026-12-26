-- The toasts: who buffed you, with a button to buff them back and one to thank them.
-- The buttons are secure, so nothing here may run in combat; toasts close as it starts.
local _, ns = ...

local MAX_TOASTS = 3
local WIDTH, HEIGHT, SPACING = 300, 36, 3
local ACTION_ICON, TEXT_GAP = 26, 6
local TIMER = 2 -- height in screen pixels
local FILL = { 8 / 255, 8 / 255, 10 / 255 }
local SLIDE, FADE_IN, FADE_OUT = 24, 0.25, 0.6
local THANK_ICON = 134411 -- INV_Misc_Ribbon_01
local CAST_WAIT = 3 -- seconds after a click in which our cast counts as the answer

local anchor, mover
local toasts = {}

---------------------------------------------------------------- Position

local function PlaceAnchor()
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "CENTER", ns.db.x, ns.db.y)
end

local function CreateAnchor()
    anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(WIDTH, MAX_TOASTS * (HEIGHT + SPACING) - SPACING)
    anchor:SetFrameStrata("HIGH")
    PlaceAnchor()
end

-- A separate frame is dragged, and its place copied over.
local function StopDrag()
    if not mover.dragging then return end
    mover.dragging = false
    mover:StopMovingOrSizing()
    local x, y = UIParent:GetCenter()
    ns.db.x, ns.db.y = mover:GetLeft() - x, mover:GetTop() - y
    if anchor and not InCombatLockdown() then PlaceAnchor() end
end

local function CreateMover()
    mover = CreateFrame("Frame", nil, UIParent)
    mover:Hide()
    mover:SetSize(WIDTH, MAX_TOASTS * (HEIGHT + SPACING) - SPACING)
    mover:SetFrameStrata("DIALOG")
    mover:SetMovable(true)
    mover:SetClampedToScreen(true)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:SetScript("OnDragStart", function(self)
        self.dragging = true
        self:StartMoving()
    end)
    mover:SetScript("OnDragStop", StopDrag)
    mover:SetScript("OnHide", StopDrag)

    local tint = mover:CreateTexture(nil, "BACKGROUND")
    tint:SetAllPoints()
    tint:SetColorTexture(0.05, 0.82, 0.62, 0.35)
    local text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("CENTER")
    text:SetText("Buff toasts: drag to move")
end

function ns.IsMoving()
    return mover ~= nil and mover:IsShown()
end

function ns.SetMoving(on)
    if not mover then
        if not on then return end
        CreateMover()
    end
    if on then
        ns.HideToasts()
        mover:ClearAllPoints()
        mover:SetPoint("TOPLEFT", UIParent, "CENTER", ns.db.x, ns.db.y)
    end
    mover:SetShown(on)
end

---------------------------------------------------------------- One toast

local function HideToast(toast)
    if InCombatLockdown() then return end
    toast.intro:Stop()
    toast.fade:Stop()
    toast:Hide()
end

function ns.HideToasts()
    for _, toast in ipairs(toasts) do HideToast(toast) end
end

-- Buffed and thanked: nothing left to do for them.
local function IsDone(name)
    return ns.DidRecently(name, "buffed") and ns.DidRecently(name, "thanked")
end

-- Fades out once done, even under the mouse.
local function CloseIfDone(toast)
    if toast.closing or not toast:IsShown() or not IsDone(toast.name) then return end
    toast.closing = true
    toast.fade:Play()
end

-- The line along the bottom shrinks as the time runs out.
local function PaintTimer(toast)
    local share = math.min(toast.left / ns.db.seconds, 1)
    local shown = ns.db.timerBar and share > 0
    toast.timer:SetShown(shown)
    if shown then toast.timer:SetWidth(toast.timerWidth * share) end
end

-- Counts down, and waits while the mouse is on the toast.
local function OnUpdate(toast, elapsed)
    if toast.closing then return end
    if toast:IsMouseOver() then
        if toast.fade:IsPlaying() then
            toast.fade:Stop()
            toast.left = 1
        end
    elseif not toast.fade:IsPlaying() then
        toast.left = toast.left - elapsed
        if toast.left <= 0 then toast.fade:Play() end
    end
    PaintTimer(toast)
end

-- One screen pixel, so thin lines stay sharp.
local function Pixel()
    local _, height = GetPhysicalScreenSize()
    if not height or height <= 0 then height = 1080 end
    return 768 / height / UIParent:GetEffectiveScale()
end

-- Four lines just inside a texture's edges.
local function AddBorder(parent, region, px, layer, r, g, b)
    local lines = {}
    for i, points in ipairs({
        { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" },
    }) do
        local line = parent:CreateTexture(nil, layer)
        line:SetPoint(points[1], region)
        line:SetPoint(points[2], region)
        if i <= 2 then line:SetHeight(px) else line:SetWidth(px) end
        line:SetColorTexture(r, g, b, 1)
        lines[i] = line
    end
    return lines
end

-- AES's own bar texture, or a plain one without AES.
local function BarTexture()
    local lsm = LibStub("LibSharedMedia-3.0", true)
    return lsm and lsm:Fetch("statusbar", "Atrocity", true) or "Interface\\Buttons\\WHITE8X8"
end

local function CreateIcon(parent, size)
    local back = parent:CreateTexture(nil, "BORDER")
    back:SetSize(size, size)
    back:SetColorTexture(0, 0, 0, 1)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", back, 1, -1)
    icon:SetPoint("BOTTOMRIGHT", back, -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.back = back
    return icon
end

local function Font()
    if EllesmereUI and EllesmereUI.GetFontPath then
        local ok, path = pcall(EllesmereUI.GetFontPath)
        if ok and path then return path end
    end
    return STANDARD_TEXT_FONT
end

local function CreateText(parent, size)
    local text = parent:CreateFontString(nil, "OVERLAY")
    if not text:SetFont(Font(), size, "OUTLINE") then
        text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    end
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

-- A secure button that runs a macro on left-click and closes the toast on right-click.
-- The macro is written just before each click, so it knows your current target.
local function CreateButton(toast, getAction, tooltip)
    local button = CreateFrame("Button", nil, toast, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("*type1", "macro")

    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.1)

    button:SetScript("PreClick", function(self, mouse)
        if InCombatLockdown() or mouse ~= "LeftButton" then return end
        local action = getAction(toast)
        self:SetAttribute("*macrotext1", action and ns.TargetMacro(toast.name, toast.guid, action) or "")
    end)
    button:SetScript("PostClick", function(_, mouse)
        if mouse == "RightButton" then
            ns.Remember(toast.name, "dismissed")
            HideToast(toast)
        else
            CloseIfDone(toast)
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tooltip(toast))
        GameTooltip:AddLine("Right-click to dismiss", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

local function CastAction(toast)
    local ranks = ns.ReturnBuff()
    if not ranks then return nil end
    toast.castName, toast.castTime = C_Spell.GetSpellName(ranks[1]), GetTime()
    return "/cast [help] " .. ns.CastText(ranks, toast.level)
end

local function CastTooltip(toast)
    local ranks = ns.ReturnBuff()
    if not ranks then return "No buff to give back" end
    if ns.DidRecently(toast.name, "buffed") then
        return "You just buffed " .. toast.name .. ". Click to cast " .. C_Spell.GetSpellName(ranks[1]) .. " anyway"
    end
    return "Cast " .. C_Spell.GetSpellName(ranks[1]) .. " on " .. toast.name
end

-- Greyed out with a check if you thanked them recently.
local function PaintThank(toast)
    local done = ns.DidRecently(toast.name, "thanked")
    toast.thankIcon:SetDesaturated(done)
    toast.thankIcon:SetAlpha(done and 0.4 or 1)
    toast.thankCheck:SetShown(done)
end

local function ThankAction(toast)
    ns.Remember(toast.name, "thanked")
    PaintThank(toast)
    return "/thank"
end

local function ThankTooltip(toast)
    if ns.DidRecently(toast.name, "thanked") then
        return "You just thanked " .. toast.name .. ". Click to thank them again"
    end
    return "Thank " .. toast.name
end

local function CreateCheck(button, icon)
    local check = button:CreateTexture(nil, "OVERLAY")
    check:SetSize(18, 18)
    check:SetPoint("CENTER", icon.back)
    check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    return check
end

local function AddAnimations(toast)
    local intro = toast:CreateAnimationGroup()
    local jump = intro:CreateAnimation("Translation")
    jump:SetOrder(1)
    jump:SetDuration(0)
    jump:SetOffset(-SLIDE, 0)
    local glide = intro:CreateAnimation("Translation")
    glide:SetOrder(2)
    glide:SetDuration(FADE_IN)
    glide:SetSmoothing("OUT")
    glide:SetOffset(SLIDE, 0)
    local appear = intro:CreateAnimation("Alpha")
    appear:SetOrder(2)
    appear:SetDuration(FADE_IN)
    appear:SetFromAlpha(0)
    appear:SetToAlpha(1)

    local fade = toast:CreateAnimationGroup()
    local vanish = fade:CreateAnimation("Alpha")
    vanish:SetDuration(FADE_OUT)
    vanish:SetFromAlpha(1)
    vanish:SetToAlpha(0)
    fade:SetScript("OnFinished", function() HideToast(toast) end)
    toast.intro, toast.fade = intro, fade
end

local function CreateToast(slot)
    if not anchor then CreateAnchor() end
    local toast = CreateFrame("Frame", nil, anchor)
    toast:Hide()
    toast:SetSize(WIDTH, HEIGHT)
    -- Each toast keeps its place, so none moves away under the mouse.
    toast:SetPoint("TOPLEFT", 0, -(slot - 1) * (HEIGHT + SPACING))

    -- Like AES's loot roll bars: the icon in a box of its own, then a dark box with the
    -- timer along its bottom, both with a thin black border.
    local px = Pixel()
    local lift = TIMER * px / 2

    local plate = toast:CreateTexture(nil, "BACKGROUND")
    plate:SetPoint("TOPLEFT")
    plate:SetSize(HEIGHT, HEIGHT)
    plate:SetColorTexture(FILL[1], FILL[2], FILL[3], 1)
    AddBorder(toast, plate, px, "BORDER", 0, 0, 0)

    local body = toast:CreateTexture(nil, "BACKGROUND")
    body:SetPoint("TOPLEFT", HEIGHT - px, 0)
    body:SetPoint("BOTTOMRIGHT")
    body:SetColorTexture(FILL[1], FILL[2], FILL[3], 0.8)
    AddBorder(toast, body, px, "BORDER", 0, 0, 0)

    toast.icon = toast:CreateTexture(nil, "ARTWORK")
    toast.icon:SetPoint("TOPLEFT", plate, px, -px)
    toast.icon:SetPoint("BOTTOMRIGHT", plate, -px, px)
    toast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    toast.iconBorder = AddBorder(toast, toast.icon, px, "OVERLAY", 1, 1, 1) -- class colour

    toast.timer = toast:CreateTexture(nil, "ARTWORK")
    toast.timer:SetPoint("BOTTOMLEFT", HEIGHT, px)
    toast.timer:SetHeight(TIMER * px)
    toast.timer:SetTexture(BarTexture())
    toast.timerWidth = WIDTH - HEIGHT - px

    toast.thank = CreateButton(toast, ThankAction, ThankTooltip)
    toast.thank:SetPoint("TOPRIGHT")
    toast.thank:SetPoint("BOTTOMRIGHT")
    toast.thank:SetWidth(HEIGHT)
    toast.thankIcon = CreateIcon(toast.thank, ACTION_ICON)
    toast.thankIcon.back:SetPoint("CENTER", 0, lift)
    toast.thankIcon:SetTexture(THANK_ICON)
    toast.thankCheck = CreateCheck(toast.thank, toast.thankIcon)

    toast.cast = CreateButton(toast, CastAction, CastTooltip)
    toast.cast:SetPoint("TOPLEFT")
    toast.cast:SetPoint("BOTTOMRIGHT", toast.thank, "BOTTOMLEFT")
    toast.castIcon = CreateIcon(toast.cast, ACTION_ICON)
    toast.castIcon.back:SetPoint("RIGHT", 0, lift)
    toast.check = CreateCheck(toast.cast, toast.castIcon)

    -- Two lines of text beside the icon, moved up a little to make room for the timer.
    local textWidth = WIDTH - 2 * HEIGHT - ACTION_ICON - 2 * TEXT_GAP
    toast.nameText = CreateText(toast, 13)
    toast.nameText:SetPoint("BOTTOMLEFT", plate, "RIGHT", TEXT_GAP, lift + 1)
    toast.nameText:SetWidth(textWidth)
    toast.buffText = CreateText(toast, 11)
    toast.buffText:SetPoint("TOPLEFT", plate, "RIGHT", TEXT_GAP, lift - 1)
    toast.buffText:SetWidth(textWidth)
    toast.buffText:SetTextColor(0.7, 0.7, 0.7)

    AddAnimations(toast)
    toast:SetScript("OnUpdate", OnUpdate)
    toasts[slot] = toast
    return toast
end

---------------------------------------------------------------- Showing them

-- A free place, or the oldest toast the mouse isn't on.
local function PickToast()
    local oldest
    for slot = 1, MAX_TOASTS do
        local toast = toasts[slot] or CreateToast(slot)
        if not toast:IsShown() then return toast end
        if not toast:IsMouseOver() and (not oldest or toast.shownAt < oldest.shownAt) then
            oldest = toast
        end
    end
    return oldest
end

-- Your buff's icon, greyed out with a check if you buffed them recently.
local function PaintReturnBuff(toast)
    local ranks = ns.ReturnBuff()
    local done = ranks ~= nil and ns.DidRecently(toast.name, "buffed")
    toast.castIcon:SetDesaturated(done)
    toast.castIcon:SetAlpha(done and 0.4 or 1)
    toast.check:SetShown(done)
    toast.castIcon:SetShown(ranks ~= nil)
    toast.castIcon.back:SetShown(ranks ~= nil)
    if ranks then toast.castIcon:SetTexture(C_Spell.GetSpellTexture(ranks[1])) end
end

-- After you buffed someone, or chose another buff to give back.
function ns.RefreshToasts()
    if InCombatLockdown() then return end
    for _, toast in ipairs(toasts) do
        PaintReturnBuff(toast)
        CloseIfDone(toast)
    end
end

-- info: guid, name, class, level, buff (the second line), icon. Class and level may be missing.
function ns.ShowToast(info)
    if InCombatLockdown() or ns.IsMoving() then return end
    if IsDone(info.name) or ns.DidRecently(info.name, "dismissed") then return end

    -- Another buff from someone already on screen joins their toast.
    for _, toast in ipairs(toasts) do
        if toast:IsShown() and not toast.closing and toast.guid == info.guid then
            if not toast.buffs[info.buff] then
                toast.buffs[info.buff] = true
                toast.buffText:SetText(toast.buffText:GetText() .. ", " .. info.buff)
            end
            toast.fade:Stop()
            toast.left = ns.db.seconds
            PaintThank(toast) -- a trade makes it fresh again
            return
        end
    end

    local toast = PickToast()
    if not toast then return end
    HideToast(toast)
    toast.guid, toast.name, toast.level = info.guid, info.name, info.level
    toast.buffs = { [info.buff] = true }
    toast.left, toast.shownAt = ns.db.seconds, GetTime()
    toast.closing, toast.castName = false, nil

    local color = info.class and RAID_CLASS_COLORS[info.class]
    local r, g, b = 1, 1, 1
    if color then r, g, b = color.r, color.g, color.b end
    for _, line in ipairs(toast.iconBorder) do line:SetColorTexture(r, g, b, 1) end
    toast.timer:SetVertexColor(r, g, b, 0.9)
    PaintTimer(toast)
    toast.nameText:SetTextColor(r, g, b)
    toast.nameText:SetText(info.name)
    toast.buffText:SetText(info.buff)
    toast.icon:SetTexture(info.icon)
    PaintReturnBuff(toast)
    PaintThank(toast)

    toast:Show()
    toast.intro:Play()
    if ns.db.playSound then OlsenForever.PlaySound(ns.db.sound, "Map Ping") end
end

-- Your cast went through. The toast's time restarts, so you can still thank them. Returns
-- whose toast it was.
function ns.OnCastSucceeded(spellName)
    for _, toast in ipairs(toasts) do
        if toast:IsShown() and toast.castName == spellName
            and GetTime() - toast.castTime < CAST_WAIT then
            toast.castName = nil
            toast.fade:Stop()
            toast.left = ns.db.seconds
            return toast.name
        end
    end
end
