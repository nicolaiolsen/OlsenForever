-- The toasts: who buffed you, with a button for each buff you can give back and one to thank them.
-- The buttons are secure, so nothing here may run in combat; toasts close as it starts.
local _, ns = ...
local D = OlsenForever.Diagnostics

local MAX_TOASTS = 3
local WIDTH, HEIGHT, SPACING = 300, 36, 3 -- the width with one buff icon or none
local ACTION_ICON, ICON_STEP, TEXT_GAP = 26, 30, 6
local CHECK_EVERY = 0.5 -- seconds between looks at which buffs they have
local ARROW = "Interface\\AddOns\\OlsenForever\\Media\\arrow.tga" -- white, points to the top right
local TIMER = 2 -- height in screen pixels
local FILL = { 8 / 255, 8 / 255, 10 / 255 }
local SLIDE, FADE_IN, FADE_OUT = 24, 0.25, 0.6
local THANK_ICON = 134411 -- INV_Misc_Ribbon_01
local CAST_WAIT = 3 -- seconds after a click in which our cast counts as the answer
local STACK = MAX_TOASTS * (HEIGHT + SPACING) - SPACING -- the height of a full stack

ns.DEFAULT_X, ns.DEFAULT_Y = 200, -40 -- top left corner, from the middle of the screen

local anchor
local places -- buff button places on the toasts that are up
local toasts = {}

---------------------------------------------------------------- Position

local function Width(offered)
    return WIDTH + ICON_STEP * math.max(#(offered or ns.OfferedBuffs()) - 1, 0)
end

local function PlaceAnchor()
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "CENTER", ns.db.x, ns.db.y)
end

local function CreateAnchor()
    anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(Width(), STACK)
    anchor:SetClampedToScreen(true)
    anchor:SetFrameStrata("HIGH")
    PlaceAnchor()
end

---------------------------------------------------------------- One toast

-- outcome: why it closes, only for diagnostics.
local function HideToast(toast, outcome)
    if InCombatLockdown() then return end
    D.Finish(toast.span, outcome)
    toast.span = nil
    toast.intro:Stop()
    toast.fade:Stop()
    toast:Hide()
end

function ns.HideToasts(outcome)
    for _, toast in ipairs(toasts) do HideToast(toast, outcome) end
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
    toast.wait = toast.wait - elapsed
    if toast.wait <= 0 then ns.PaintBuffs(toast) end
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
        local action = getAction(toast, self)
        self:SetAttribute("*macrotext1", action and ns.TargetMacro(toast.name, toast.guid, action) or "")
    end)
    button:SetScript("PostClick", function(_, mouse)
        if mouse == "RightButton" then
            ns.Remember(toast.name, "dismissed")
            HideToast(toast, "Dismissed")
        else
            CloseIfDone(toast)
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tooltip(toast, self))
        GameTooltip:AddLine("Right-click to dismiss", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

-- The buff a button gives: an icon's own, or your default for the name.
local function BuffOf(button)
    return button.ranks or ns.ReturnBuff()
end

local function CastAction(toast, button)
    local ranks = BuffOf(button)
    if not ranks then return nil end
    toast.castRanks, toast.castTime = ranks, GetTime()
    return "/cast [help] " .. ns.CastText(ranks, toast.level)
end

-- What is known about a buff on them: "given" by you just now, "better" if a higher rank than yours
-- is up, "refused" if the game said so, "has" with the seconds left, "none", or "unknown".
local function BuffState(toast, ranks)
    if ns.DidRecently(toast.name, ranks[1]) then return "given" end
    if toast.refused[ranks[1]] then return "refused" end
    local unit = ns.ReadableUnit(toast.guid)
    if not unit then return "unknown" end
    toast.level = toast.level or ns.Plain(UnitLevel(unit))
    local has, rank, ends = ns.ReadBuff(unit, ranks)
    if has == nil then return "unknown" end
    if not has then return "none" end
    if rank and rank > (ns.CastRank(ranks, toast.level) or 0) then return "better" end
    return "has", ends and ends > 0 and ends - GetTime() or nil
end

local function Minutes(seconds)
    return math.max(math.ceil(seconds / 60), 1) .. "m"
end

local function CastTooltip(toast, button)
    local ranks = BuffOf(button)
    if not ranks then return "No buff to give back" end
    local spell = C_Spell.GetSpellName(ranks[1])
    local state, left = BuffState(toast, ranks)
    if state == "given" then
        return "You just buffed " .. toast.name .. ". Click to cast " .. spell .. " anyway"
    end
    local text = "Cast " .. spell .. " on " .. toast.name
    if state == "better" then return text .. "\nAlready has a higher rank" end
    if state == "refused" then return text .. "\nAlready has something stronger" end
    if state == "has" then return text .. "\nHas it" .. (left and ", " .. Minutes(left) .. " left" or "") end
    if state == "unknown" then return text .. "\nCouldn't check what they have" end
    return text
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

-- A small red arrow up, with a dark one behind it so it shows on any icon.
local function CreateArrow(button, icon)
    local lines = {}
    for i, size in ipairs({ 20, 14 }) do
        local line = button:CreateTexture(nil, "OVERLAY", nil, i)
        line:SetSize(size, size)
        line:SetPoint("CENTER", icon.back)
        line:SetTexture(ARROW)
        line:SetRotation(math.pi / 4)
        local red = i == 2
        line:SetVertexColor(red and 1 or 0, red and 0.25 or 0, red and 0.2 or 0, 1)
        lines[i] = line
    end
    return lines
end

-- The button for one buff, counted from the left.
local function CreateBuffButton(toast, number)
    local button = CreateButton(toast, CastAction, CastTooltip)
    button:SetSize(ICON_STEP, HEIGHT)
    button.icon = CreateIcon(button, ACTION_ICON)
    button.icon.back:SetPoint("CENTER", 0, toast.lift)
    button.check = CreateCheck(button, button.icon)
    button.arrow = CreateArrow(button, button.icon)
    button.time = CreateText(button, 9)
    button.time:SetPoint("BOTTOM", button.icon.back, "BOTTOM", 0, 1)
    toast.buffButtons[number] = button
    return button
end

local function StackShown()
    for _, toast in ipairs(toasts) do
        if toast:IsShown() then return true end
    end
    return false
end

-- One button for each buff you can give, and a toast wide enough for them. The width and the
-- button places only change while no toast is up: a stack clamped to the screen's edge would
-- otherwise slide under the mouse. Extra buttons wait until the stack clears.
local function Arrange(toast)
    local offered = ns.OfferedBuffs()
    if not StackShown() then
        places = math.max(#offered, 1)
        local width = Width(offered)
        if anchor:GetWidth() ~= width then anchor:SetWidth(width) end
    end
    local width, count = anchor:GetWidth(), math.min(#offered, places)
    toast:SetWidth(width)
    toast.timerWidth = width - HEIGHT - toast.px
    for i = 1, count do
        local ranks = offered[i]
        local button = toast.buffButtons[i] or CreateBuffButton(toast, i)
        button.ranks = ranks
        button.icon:SetTexture(C_Spell.GetSpellTexture(ranks[1]))
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", toast.thank, "TOPLEFT", -(places - i) * ICON_STEP, 0)
        button:Show()
    end
    for i = count + 1, #toast.buffButtons do toast.buffButtons[i]:Hide() end
    toast.cast:SetPoint("BOTTOMRIGHT", toast.thank, "BOTTOMLEFT", count > 0 and -places * ICON_STEP or 0, 0)
end

-- Grey with a check for what you just gave, grey with an arrow for what they have better, and the
-- time left on what they have.
function ns.PaintBuffs(toast)
    local paint = D.Begin("BuffBack", "PaintBuffs")
    toast.wait = CHECK_EVERY
    for _, button in ipairs(toast.buffButtons) do
        if button:IsShown() then
            local state, left = BuffState(toast, button.ranks)
            local better = state == "better" or state == "refused"
            local grey = better or state == "given"
            button.icon:SetDesaturated(grey)
            button.icon:SetAlpha(grey and 0.4 or 1)
            button.check:SetShown(state == "given")
            for _, line in ipairs(button.arrow) do line:SetShown(better) end
            button.time:SetText(state == "has" and left and Minutes(left) or "")
        end
    end
    D.Finish(paint, "Done")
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
    fade:SetScript("OnFinished", function() HideToast(toast, "Faded") end)
    toast.intro, toast.fade = intro, fade
end

-- Everything on a toast that can't be clicked: shared by the real ones and the preview.
-- Like AES's loot roll bars: the icon in a box of its own, then a dark box with the
-- timer along its bottom, both with a thin black border.
local function DrawToast(toast, slot)
    toast:SetSize(WIDTH, HEIGHT)
    -- Each toast keeps its place, so none moves away under the mouse.
    toast:SetPoint("TOPLEFT", 0, -(slot - 1) * (HEIGHT + SPACING))

    local px = Pixel()
    local lift = TIMER * px / 2
    toast.px, toast.lift = px, lift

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

    -- Two lines of text beside the icon, moved up a little to make room for the timer.
    local textWidth = WIDTH - 2 * HEIGHT - ACTION_ICON - 2 * TEXT_GAP
    toast.nameText = CreateText(toast, 13)
    toast.nameText:SetPoint("BOTTOMLEFT", plate, "RIGHT", TEXT_GAP, lift + 1)
    toast.nameText:SetWidth(textWidth)
    toast.buffText = CreateText(toast, 11)
    toast.buffText:SetPoint("TOPLEFT", plate, "RIGHT", TEXT_GAP, lift - 1)
    toast.buffText:SetWidth(textWidth)
    toast.buffText:SetTextColor(0.7, 0.7, 0.7)
end

local function CreateToast(slot)
    if not anchor then CreateAnchor() end
    local toast = CreateFrame("Frame", nil, anchor)
    toast:Hide()
    toast.buffButtons, toast.refused, toast.wait = {}, {}, 0
    DrawToast(toast, slot)

    toast.thank = CreateButton(toast, ThankAction, ThankTooltip)
    toast.thank:SetPoint("TOPRIGHT")
    toast.thank:SetPoint("BOTTOMRIGHT")
    toast.thank:SetWidth(HEIGHT)
    toast.thankIcon = CreateIcon(toast.thank, ACTION_ICON)
    toast.thankIcon.back:SetPoint("CENTER", 0, toast.lift)
    toast.thankIcon:SetTexture(THANK_ICON)
    toast.thankCheck = CreateCheck(toast.thank, toast.thankIcon)

    toast.cast = CreateButton(toast, CastAction, CastTooltip)
    toast.cast:SetPoint("TOPLEFT")
    toast.cast:SetPoint("BOTTOMRIGHT", toast.thank, "BOTTOMLEFT")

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

-- After you buffed someone, or chose another buff to give back.
function ns.RefreshToasts()
    if InCombatLockdown() then return end
    local refresh = D.Begin("BuffBack", "RefreshToasts")
    for _, toast in ipairs(toasts) do
        Arrange(toast)
        ns.PaintBuffs(toast)
        CloseIfDone(toast)
    end
    D.Finish(refresh, "Done")
end

-- The class colour on the icon's border, the timer and the name.
local function Colour(toast, class)
    local color = class and RAID_CLASS_COLORS[class]
    local r, g, b = 1, 1, 1
    if color then r, g, b = color.r, color.g, color.b end
    for _, line in ipairs(toast.iconBorder) do line:SetColorTexture(r, g, b, 1) end
    toast.timer:SetVertexColor(r, g, b, 0.9)
    toast.nameText:SetTextColor(r, g, b)
end

-- Returns what happened, for diagnostics.
local function BuildToast(info)
    if InCombatLockdown() or OlsenForever.IsEditing() or ns.IsSuspended() then return "Suppressed" end
    if IsDone(info.name) then
        D.Event("debug", "BuffBack", "SuppressedDone")
        return "Suppressed"
    end
    if ns.DidRecently(info.name, "dismissed") then
        D.Event("debug", "BuffBack", "SuppressedDismissed")
        return "Suppressed"
    end

    -- Another buff from someone already on screen joins their toast.
    for _, toast in ipairs(toasts) do
        if toast:IsShown() and not toast.closing and toast.guid == info.guid then
            if not toast.buffs[info.buff] then
                toast.buffs[info.buff] = true
                toast.buffText:SetText(toast.buffText:GetText() .. ", " .. info.buff)
                D.Event("debug", "BuffBack", "ToastMerged")
            else
                D.Event("debug", "BuffBack", "DuplicateIgnored")
            end
            toast.fade:Stop()
            toast.left = ns.db.seconds
            PaintThank(toast) -- a trade makes it fresh again
            return "Merged"
        end
    end

    local toast = PickToast()
    if not toast then return "Suppressed" end
    HideToast(toast, "Replaced")
    toast.guid, toast.name, toast.level = info.guid, info.name, info.level
    toast.buffs = { [info.buff] = true }
    toast.left, toast.shownAt = ns.db.seconds, GetTime()
    toast.closing, toast.castRanks = false, nil
    wipe(toast.refused)
    Arrange(toast)

    Colour(toast, info.class)
    PaintTimer(toast)
    toast.nameText:SetText(info.name)
    toast.buffText:SetText(info.buff)
    toast.icon:SetTexture(info.icon)
    ns.PaintBuffs(toast)
    PaintThank(toast)

    toast:Show()
    toast.intro:Play()
    if ns.db.playSound then OlsenForever.PlaySound(ns.db.sound, "Map Ping") end
    toast.span = D.Begin("BuffBack", "ToastLife", nil, true)
    D.Event("debug", "BuffBack", "ToastShown")
    return "Shown"
end

-- info: guid, name, class, level, buff (the second line), icon. Class and level may be missing.
function ns.ShowToast(info)
    local build = D.Begin("BuffBack", "ToastBuild")
    D.Finish(build, BuildToast(info))
end

-- The toast whose button you clicked last, while its cast can still be on its way.
local function CastingToast()
    local latest
    for _, toast in ipairs(toasts) do
        if toast:IsShown() and toast.castRanks and GetTime() - toast.castTime < CAST_WAIT
            and (not latest or toast.castTime > latest.castTime) then
            latest = toast
        end
    end
    return latest
end

-- Your cast went through. The toast's time restarts, so you can still thank them. Returns
-- whose toast it was.
function ns.OnCastSucceeded(ranks)
    local toast = CastingToast()
    if not toast or toast.castRanks[1] ~= ranks[1] then return end
    toast.castRanks = nil
    D.Event("debug", "BuffBack", "CastConfirmed")
    toast.refused[ranks[1]] = nil
    toast.fade:Stop()
    toast.left = ns.db.seconds
    return toast.name
end

-- The game turned your cast down because they have something stronger.
function ns.OnCastRefused()
    local toast = CastingToast()
    if not toast then return end
    D.Event("debug", "BuffBack", "CastRefused")
    toast.refused[toast.castRanks[1]] = true
    toast.castRanks = nil
    ns.PaintBuffs(toast)
end

---------------------------------------------------------------- Moving, in the layout editor

-- Three examples for the editor. They are only drawn: no buttons, sound or animation.
local SAMPLES = {
    { name = "Mira Thornfield", class = "PRIEST", spell = 1243, buff = "Power Word: Fortitude", share = 1 },
    { name = "Bram Ashdown", class = "DRUID", spell = 1126, buff = "Mark of the Wild", share = 0.65 },
    { name = "Tilde Varn", class = "MAGE", spell = 1459, buff = "Arcane Intellect", share = 0.3 },
}

-- Run again on each layout, as your buffs and the timer setting can change in between.
local function FillPreview(sample)
    local offered, width = ns.OfferedBuffs(), Width()
    for slot, example in ipairs(SAMPLES) do
        local toast = sample.toasts[slot]
        if not toast then
            toast = CreateFrame("Frame", nil, sample)
            DrawToast(toast, slot)
            toast.thankIcon = CreateIcon(toast, ACTION_ICON)
            toast.thankIcon.back:SetPoint("CENTER", toast, "RIGHT", -HEIGHT / 2, toast.lift)
            toast.thankIcon:SetTexture(THANK_ICON)
            toast.buffIcons = {}
            toast.icon:SetTexture(C_Spell.GetSpellTexture(example.spell))
            toast.nameText:SetText(example.name)
            toast.buffText:SetText(C_Spell.GetSpellName(example.spell) or example.buff)
            Colour(toast, example.class)
            sample.toasts[slot] = toast
        end
        toast:SetWidth(width)
        for i = 1, math.max(#offered, #toast.buffIcons) do
            local icon = toast.buffIcons[i]
            if not icon then
                icon = CreateIcon(toast, ACTION_ICON)
                toast.buffIcons[i] = icon
            end
            local ranks = offered[i]
            icon:SetShown(ranks ~= nil)
            icon.back:SetShown(ranks ~= nil)
            if ranks then
                icon.back:ClearAllPoints()
                icon.back:SetPoint("CENTER", toast, "RIGHT", -HEIGHT - (#offered - i) * ICON_STEP - ICON_STEP / 2, toast.lift)
                icon:SetTexture(C_Spell.GetSpellTexture(ranks[1]))
            end
        end
        toast.timer:SetShown(ns.db.timerBar)
        toast.timer:SetWidth((width - HEIGHT - toast.px) * example.share)
    end
end

OlsenForever.RegisterMover({
    id = "BuffBack",
    label = "Buff Back",
    layout = function(frame, defaults)
        local x, y = ns.db.x, ns.db.y
        if defaults then x, y = ns.DEFAULT_X, ns.DEFAULT_Y end
        frame:SetSize(Width(), STACK)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "CENTER", x, y)
        if frame.sample then FillPreview(frame.sample) end
    end,
    preview = function(frame)
        if not frame.sample then
            frame.sample = CreateFrame("Frame", nil, frame)
            frame.sample:SetAllPoints()
            frame.sample.toasts = {}
        end
        FillPreview(frame.sample)
    end,
    save = function(left, top, reset)
        if reset then
            ns.db.x, ns.db.y = ns.DEFAULT_X, ns.DEFAULT_Y
        else
            local x, y = UIParent:GetCenter()
            ns.db.x, ns.db.y = left - x, top - y
        end
        if anchor and not InCombatLockdown() then PlaceAnchor() end
    end,
    active = function(on) -- real toasts would be a second copy on screen
        if on then ns.HideToasts("Moved") end
    end,
})
