-- A small window for the tracked enchant: which step you are on, which materials are still missing, and
-- a button that asks for an enchanter in trade chat. One click sends one message, never more.
local _, ns = ...
local UI = OlsenForever.UI
local D = OlsenForever.Diagnostics

local WIDTH, EDGE = 240, 8
local HEAD, STEP, MAT, TIP, ASK = 28, 20, 22, 22, 26 -- heights of the parts, from top to bottom
local STEPS = #ns.STEPS * STEP + 6 -- all the steps and the gap below them
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t"
local ENCHANTING = 136244 -- the icon when the spell has none
local TRADE, CHANNELS = 2, 20 -- the game's own number for Trade, the same in every language, and how many channels to look at
local REST = 30 -- seconds between two messages
local SAMPLE_TIP = 10000 -- for the editor's example, while no price is known
local SURFACE = { 13 / 255, 13 / 255, 15 / 255, 0.97 }
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }

local isSecret = issecretvalue or function() return false end

local window
local rows, steps = {}, {}
local restUntil, ticker = 0, nil -- kept here, so that hiding the window or changing the enchant does not end the rest
local editing = false -- the layout editor shows an example in the window's place

-- The value if it is one that may be looked at and has the right type.
local function Plain(value, kind)
    if isSecret(value) or type(value) ~= kind then return nil end
    return value
end

---------------------------------------------------------------- Trade chat

-- Your number for the Trade channel.
local function TradeChannel()
    D.Count("Enchants", "TradeChannelLookups")
    for i = 1, CHANNELS do
        local ok, id, name = pcall(GetChannelName, i)
        id, name = ok and Plain(id, "number"), ok and Plain(name, "string")
        if id and id > 0 and name then
            local found, info = pcall(C_ChatInfo.GetChannelInfoFromIdentifier, name)
            info = found and Plain(info, "table")
            if info and Plain(info.zoneChannelID, "number") == TRADE then return id end
        end
    end
end

-- Is the channel shown as active in the game's channel window?
local function IsShownActive(channel)
    if not (GetNumDisplayChannels and GetChannelDisplayInfo) then return false end
    local ok, count = pcall(GetNumDisplayChannels)
    for i = 1, ok and Plain(count, "number") or 0 do
        local found, _, _, _, id, _, active = pcall(GetChannelDisplayInfo, i)
        if found and Plain(id, "number") == channel then return Plain(active, "boolean") == true end
    end
    return false
end

-- You stay in Trade outside cities, but it is suspended there. The channel list says so with a
-- flag. That flag can be wrong, so the channel window gets a say before the button is blocked.
local function IsSuspended(channel)
    local list = { pcall(GetChannelList) }
    if not list[1] then return false end
    for i = 2, #list, 3 do -- number, name, is it suspended
        if Plain(list[i], "number") == channel then
            return Plain(list[i + 2], "boolean") == true and not IsShownActive(channel)
        end
    end
    return false
end

local function IsLocked()
    if not C_ChatInfo.InChatMessagingLockdown then return false end
    local locked = C_ChatInfo.InChatMessagingLockdown()
    return isSecret(locked) or locked == true
end

-- The channel to send to, or else nil and why not.
local function Channel()
    if IsLocked() then return nil, "The game does not let addons send chat messages right now." end
    local channel = TradeChannel()
    if not channel or IsSuspended(channel) then
        return nil, "Only in a city, with the trade channel joined."
    end
    return channel
end

local function UsableLink(fn, spell)
    if not fn then return nil end
    local ok, link = pcall(fn, spell)
    link = ok and Plain(link, "string")
    return link and link:find("|H", 1, true) and link or nil
end

-- Links go in just as the game gives them: the server drops a message with one that was changed.
local function Message(enchant)
    local link = UsableLink(C_TradeSkillUI and C_TradeSkillUI.GetRecipeLink, enchant.spell)
        or UsableLink(C_Spell.GetSpellLink, enchant.spell) or enchant.fullName
    local city = Plain(GetRealZoneText(), "string")
    return city and city ~= "" and "LF " .. link .. " in " .. city or nil
end

local function RestLeft()
    return math.max(math.ceil(restUntil - GetTime()), 0)
end

local function ShowAskTooltip()
    local enchant = ns.Pinned()
    if not enchant then return end
    local channel, why = Channel()
    local message = Message(enchant)
    GameTooltip:SetOwner(window.ask, "ANCHOR_RIGHT")
    if channel and message then
        GameTooltip:AddLine("Sends this to trade chat:", UI.SOFT[1], UI.SOFT[2], UI.SOFT[3])
        GameTooltip:AddLine(message, 1, 1, 1, true)
    else
        GameTooltip:AddLine(why or "The game has not named this place yet.", WARN[1], WARN[2], WARN[3], true)
    end
    GameTooltip:Show()
end

local function UpdateAsk()
    local ask, enchant, left = window.ask, ns.Pinned(), RestLeft()
    local usable = enchant ~= nil and left == 0 and Channel() ~= nil and Message(enchant) ~= nil
    ask.label:SetText(left > 0 and ("Sent, again in %d s"):format(left) or "Ask in trade chat")
    ask.label:SetAlpha(usable and 1 or 0.5)
    ask:SetEnabled(usable)
    if GameTooltip:IsOwned(ask) then ShowAskTooltip() end
end

local function StartRest()
    restUntil = GetTime() + REST
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(0.5, function()
        if RestLeft() == 0 then
            ticker:Cancel()
            ticker = nil
        end
        if window:IsShown() then UpdateAsk() end
    end)
end

-- Runs straight from the click, as the game only lets a click or key press send to a channel.
local function Ask()
    local enchant = ns.Pinned()
    if not enchant or RestLeft() > 0 then return end
    local channel, message = Channel(), Message(enchant)
    if channel and message then
        local send = C_ChatInfo.SendChatMessage or SendChatMessage
        if pcall(send, message, "CHANNEL", nil, channel) then
            D.Event("info", "Enchants", "AskSent")
            StartRest()
        else
            D.Event("warning", "Enchants", "AskFailed")
        end
    else
        D.Event("debug", "Enchants", "AskBlocked")
    end
    UpdateAsk()
end

---------------------------------------------------------------- The window

local function Paint(text, color)
    text:SetTextColor(color[1], color[2], color[3])
end

local function Line(parent, size, color)
    local text = UI.Text(parent, size, color)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function HideTooltip()
    GameTooltip:Hide()
end

-- Puts the window, or the editor's stand-in for it, at a saved place or else the default one.
local function Place(frame, point)
    frame:ClearAllPoints()
    if type(point) == "table" and point[1] and point[2] then
        frame:SetPoint(point[1], UIParent, point[2], point[3] or 0, point[4] or 0)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "RIGHT", -40, 200)
    end
end

-- A material's row, without anything to hover.
local function DrawMat(parent, i)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(WIDTH - 2 * EDGE, MAT)
    row:SetPoint("TOPLEFT", EDGE, -EDGE - HEAD - STEPS - (i - 1) * MAT)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 2, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.count = UI.Text(row, 11, UI.TEXT)
    row.count:SetPoint("RIGHT", -2, 0)
    row.name = Line(row, 11, UI.TEXT)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    return row
end

local function CreateMat(i)
    local row = DrawMat(window, i)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", HideTooltip)
    return row
end

-- The enchant's icon and name, with room for the x. `close` is the frame that holds the x.
local function DrawHead(frame, close)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(22, 22)
    frame.icon:SetPoint("TOPLEFT", EDGE, -EDGE)
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -EDGE, -EDGE)
    local x = UI.Text(close, 14, UI.SOFT)
    x:SetPoint("CENTER")
    x:SetText("x")

    frame.title = Line(frame, 14, UI.ACCENT)
    frame.title:SetPoint("LEFT", frame.icon, "RIGHT", 6, 0)
    frame.title:SetPoint("RIGHT", close, "LEFT", -6, 0)
end

local function CreateHead()
    local close = CreateFrame("Button", nil, window)
    DrawHead(window, close)
    UI.HoverWash(close)
    close:SetScript("OnClick", function()
        HideTooltip()
        ns.Unpin()
    end)
    close:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Stop tracking")
        GameTooltip:Show()
    end)
    close:SetScript("OnLeave", HideTooltip)
end

local function DrawStep(step, i)
    step:SetSize(WIDTH - 2 * EDGE, STEP)
    step:SetPoint("TOPLEFT", EDGE, -EDGE - HEAD - (i - 1) * STEP)
    step.now = step:CreateTexture(nil, "BACKGROUND", nil, 2)
    step.now:SetAllPoints()
    step.now:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.35)
    step.mark = UI.Text(step, 11, UI.TEXT)
    step.mark:SetPoint("CENTER", step, "LEFT", 11, 0)
    step.name = Line(step, 11, UI.TEXT)
    step.name:SetPoint("LEFT", 24, 0)
    step.name:SetText(ns.STEPS[i])
    return step
end

-- A step you can click to go to it.
local function CreateStep(i)
    local step = DrawStep(CreateFrame("Button", nil, window), i)
    UI.HoverWash(step)
    step:SetScript("OnClick", function()
        local enchant = ns.Pinned()
        if enchant and ns.Step(enchant) ~= i then ns.SetStep(enchant, i) end
    end)
    return step
end

-- Lights the step you are on and ticks the ones before it.
local function FillSteps(list, current)
    for i, step in ipairs(list) do
        step.now:SetShown(i == current)
        step.mark:SetText(i < current and CHECK or i)
        Paint(step.mark, i == current and UI.TEXT or UI.SOFT)
        Paint(step.name, i == current and UI.TEXT or UI.SOFT)
    end
end

local function Create()
    UI.UseAccent()
    window = CreateFrame("Frame", "OlsenForeverEnchantsTracker", UIParent)
    window:Hide()
    window:SetSize(WIDTH, 100)
    window:SetClampedToScreen(true)
    window:EnableMouse(true) -- clicks don't go through to the world
    UI.Box(window, SURFACE)
    CreateHead()

    for i = 1, #ns.STEPS do steps[i] = CreateStep(i) end
    window.tip = Line(window, 12, UI.TEXT)
    window.ask = UI.CreateButton(window, WIDTH - 2 * EDGE, "", Ask)
    window.ask:SetHeight(ASK)
    window.ask:SetMotionScriptsWhileDisabled(true) -- the tooltip says why it is disabled
    window.ask:SetScript("OnEnter", ShowAskTooltip)
    window.ask:SetScript("OnLeave", HideTooltip)
    window:SetAlpha(editing and 0 or 1)
    Place(window, ns.char.point)
end

local function FillMat(row, enchant, mat)
    row.item = mat.item
    row.icon:SetTexture(C_Item.GetItemIconByID(mat.item))
    row.name:SetText(mat.name)
    local need = ns.StillToGive(enchant, mat)
    if mat.theirs or need == 0 then
        row.count:SetText(mat.theirs and "theirs" or "given")
        Paint(row.count, mat.theirs and WARN or GOOD)
        return
    end
    local bags, mail = ns.Have(mat)
    local count = math.min(bags, need) .. "/" .. need
    local isShort = bags < need
    local isCovered = isShort and bags + mail >= need
    row.count:SetText(isCovered and count .. ", " .. mail .. " in mail" or count)
    Paint(row.count, isCovered and WARN or isShort and LOW or GOOD)
end

-- Fills the rows and hides the ones left over.
local function FillMats(enchant)
    for i, mat in ipairs(enchant.mats) do
        rows[i] = rows[i] or CreateMat(i)
        FillMat(rows[i], enchant, mat)
        rows[i]:Show()
    end
    for i = #enchant.mats + 1, #rows do rows[i]:Hide() end
end

local function Height(enchant, tip)
    return EDGE + HEAD + STEPS + #enchant.mats * MAT + 4 + (tip and TIP or 0) + ASK + EDGE
end

-- Puts the tip and the button below the rows and fits the height.
local function Layout(frame, enchant, tip)
    local y = EDGE + HEAD + STEPS + #enchant.mats * MAT + 4
    frame.tip:SetShown(tip ~= nil)
    if tip then
        frame.tip:SetText("Suggested tip: " .. UI.Coins(tip))
        frame.tip:ClearAllPoints()
        frame.tip:SetPoint("TOPLEFT", EDGE, -y - 2)
        y = y + TIP
    end
    frame.ask:ClearAllPoints()
    frame.ask:SetPoint("TOPLEFT", EDGE, -y)
    frame:SetHeight(Height(enchant, tip))
end

local function UpdateWindow()
    local enchant = ns.Pinned()
    if enchant then ns.CheckBags(enchant) end
    if not enchant or not ns.char.tracker then
        if window then window:Hide() end
        return
    end
    if not window then Create() end
    window.icon:SetTexture(C_Spell.GetSpellTexture(enchant.spell) or ENCHANTING)
    window.title:SetText(enchant.label)
    FillSteps(steps, ns.Step(enchant))
    FillMats(enchant)
    Layout(window, enchant, ns.Tip(enchant))
    UpdateAsk()
    window:Show()
end

function ns.UpdateTracker()
    if not ns.char then return end
    local span = D.Begin("Enchants", "UpdateTracker")
    UpdateWindow()
    D.Finish(span, "Done")
end

---------------------------------------------------------------- Moving, in the layout editor

-- The enchant the editor's example shows: the tracked one, or else Crusader.
local function Example()
    local pinned = ns.Pinned()
    return pinned or ns.CATEGORIES[2].enchants[1], pinned ~= nil
end

local function ExampleTip(enchant, isTracked)
    return ns.Tip(enchant) or (not isTracked and SAMPLE_TIP or nil)
end

local function DrawSample(frame)
    UI.UseAccent()
    local sample = CreateFrame("Frame", nil, frame)
    sample:SetPoint("TOPLEFT")
    sample:SetWidth(WIDTH)
    UI.Box(sample, SURFACE)
    DrawHead(sample, CreateFrame("Frame", nil, sample))
    sample.steps, sample.rows = {}, {}
    for i = 1, #ns.STEPS do sample.steps[i] = DrawStep(CreateFrame("Frame", nil, sample), i) end
    sample.tip = Line(sample, 12, UI.TEXT)
    sample.ask = CreateFrame("Frame", nil, sample) -- looks like the button, but is none
    sample.ask:SetSize(WIDTH - 2 * EDGE, ASK)
    UI.Box(sample.ask, { 19 / 255, 19 / 255, 21 / 255 })
    local label = UI.Text(sample.ask, 12, UI.TEXT)
    label:SetPoint("CENTER")
    label:SetText("Ask in trade chat")
    return sample
end

-- Run again on each layout, as the tracked enchant can change in between. Reads only:
-- it must not move a step on, or start keeping progress for the example.
local function FillSample(sample)
    local enchant, isTracked = Example()
    sample.icon:SetTexture(C_Spell.GetSpellTexture(enchant.spell) or ENCHANTING)
    sample.title:SetText(enchant.label)
    FillSteps(sample.steps, isTracked and ns.Step(enchant) or 1)
    for i, mat in ipairs(enchant.mats) do
        sample.rows[i] = sample.rows[i] or DrawMat(sample, i)
        local row = sample.rows[i]
        if isTracked then
            FillMat(row, enchant, mat)
        else
            row.icon:SetTexture(C_Item.GetItemIconByID(mat.item))
            row.name:SetText(mat.name)
            row.count:SetText(mat.theirs and "theirs" or "0/" .. mat.need)
            Paint(row.count, mat.theirs and WARN or LOW)
        end
        row:Show()
    end
    for i = #enchant.mats + 1, #sample.rows do sample.rows[i]:Hide() end
    Layout(sample, enchant, ExampleTip(enchant, isTracked))
end

OlsenForever.RegisterMover({
    id = "Enchants",
    label = "Enchants",
    layout = function(frame, defaults)
        if frame.sample then FillSample(frame.sample) end
        local enchant, isTracked = Example()
        frame:SetSize(WIDTH, Height(enchant, ExampleTip(enchant, isTracked)))
        Place(frame, not defaults and ns.char.point or nil)
    end,
    preview = function(frame)
        frame.sample = frame.sample or DrawSample(frame)
        FillSample(frame.sample)
    end,
    -- The top left corner is kept, so that the window grows and shrinks at the bottom.
    save = function(left, top, reset)
        ns.char.point = not reset and { "TOPLEFT", "BOTTOMLEFT", left, top } or nil
        if window then Place(window, ns.char.point) end
    end,
    active = function(on) -- the real window would be a second copy on screen
        editing = on and true or false
        if window then window:SetAlpha(editing and 0 or 1) end
    end,
})

---------------------------------------------------------------- Keeping it up to date

local queued = false
local function Queue() -- lets a burst of changes settle
    if queued or not window or not window:IsShown() then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        ns.UpdateTracker()
    end)
end

local events = CreateFrame("Frame")
for _, name in ipairs({
    "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING",
    "CHANNEL_UI_UPDATE", "CHANNEL_LEFT", "CHAT_MSG_CHANNEL_NOTICE", -- the last also tells when Trade is suspended
}) do
    pcall(events.RegisterEvent, events, name) -- not every client has them all
end
events:SetScript("OnEvent", Queue)
OlsenForever.OnTrade(Queue)
