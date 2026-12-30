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
local SURFACE = { 13 / 255, 13 / 255, 15 / 255, 0.97 }
local GOOD, LOW, WARN = { 0.4, 0.85, 0.45 }, { 0.95, 0.45, 0.4 }, { 1, 0.8, 0.35 }

local isSecret = issecretvalue or function() return false end

local window
local rows, steps = {}, {}
local restUntil, ticker = 0, nil -- kept here, so that hiding the window or changing the enchant does not end the rest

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

local function Restore()
    local point = ns.char.point
    window:ClearAllPoints()
    if type(point) == "table" and point[1] and point[2] then
        window:SetPoint(point[1], UIParent, point[2], point[3] or 0, point[4] or 0)
    else
        window:SetPoint("TOPRIGHT", UIParent, "RIGHT", -40, 200)
    end
end

-- Remembers where the top left corner is, so that the window grows and shrinks at the bottom.
local function StopMoving()
    if not window.isMoving then return end
    window.isMoving = false
    window:StopMovingOrSizing()
    window:SetUserPlaced(false) -- or the game would remember a place of its own
    local left, top = window:GetLeft(), window:GetTop()
    if left and top then ns.char.point = { "TOPLEFT", "BOTTOMLEFT", left, top } end
    Restore()
end

local function CreateMat(i)
    local row = CreateFrame("Frame", nil, window)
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
    row:EnableMouse(true)
    row:SetMouseClickEnabled(false) -- so that the window can be dragged here too
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.item)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", HideTooltip)
    return row
end

local function CreateHead()
    window.icon = window:CreateTexture(nil, "ARTWORK")
    window.icon:SetSize(22, 22)
    window.icon:SetPoint("TOPLEFT", EDGE, -EDGE)
    window.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local close = CreateFrame("Button", nil, window)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -EDGE, -EDGE)
    UI.HoverWash(close)
    local x = UI.Text(close, 14, UI.SOFT)
    x:SetPoint("CENTER")
    x:SetText("x")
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

    window.title = Line(window, 14, UI.ACCENT)
    window.title:SetPoint("LEFT", window.icon, "RIGHT", 6, 0)
    window.title:SetPoint("RIGHT", close, "LEFT", -6, 0)
end

-- A step you can click to go to it.
local function CreateStep(i)
    local step = CreateFrame("Button", nil, window)
    step:SetSize(WIDTH - 2 * EDGE, STEP)
    step:SetPoint("TOPLEFT", EDGE, -EDGE - HEAD - (i - 1) * STEP)
    step.now = step:CreateTexture(nil, "BACKGROUND", nil, 2)
    step.now:SetAllPoints()
    step.now:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.35)
    UI.HoverWash(step)
    step.mark = UI.Text(step, 11, UI.TEXT)
    step.mark:SetPoint("CENTER", step, "LEFT", 11, 0)
    step.name = Line(step, 11, UI.TEXT)
    step.name:SetPoint("LEFT", 24, 0)
    step.name:SetText(ns.STEPS[i])
    step:SetScript("OnClick", function()
        local enchant = ns.Pinned()
        if enchant and ns.Step(enchant) ~= i then ns.SetStep(enchant, i) end
    end)
    return step
end

-- Lights the step you are on and ticks the ones before it.
local function FillSteps(enchant)
    local current = ns.Step(enchant)
    for i, step in ipairs(steps) do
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
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function()
        window.isMoving = true
        window:StartMoving()
    end)
    window:SetScript("OnDragStop", StopMoving)
    window:SetScript("OnHide", StopMoving) -- it can go away while you drag it
    UI.Box(window, SURFACE)
    CreateHead()

    for i = 1, #ns.STEPS do steps[i] = CreateStep(i) end
    window.tip = Line(window, 12, UI.TEXT)
    window.ask = UI.CreateButton(window, WIDTH - 2 * EDGE, "", Ask)
    window.ask:SetHeight(ASK)
    window.ask:SetMotionScriptsWhileDisabled(true) -- the tooltip says why it is disabled
    window.ask:SetScript("OnEnter", ShowAskTooltip)
    window.ask:SetScript("OnLeave", HideTooltip)
    Restore()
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

-- Puts the tip and the button below the rows and fits the height.
local function Layout(enchant)
    local y = EDGE + HEAD + STEPS + #enchant.mats * MAT + 4
    local tip = ns.Tip(enchant)
    window.tip:SetShown(tip ~= nil)
    if tip then
        window.tip:SetText("Suggested tip: " .. UI.Coins(tip))
        window.tip:SetPoint("TOPLEFT", EDGE, -y - 2)
        y = y + TIP
    end
    window.ask:SetPoint("TOPLEFT", EDGE, -y)
    window:SetHeight(y + ASK + EDGE)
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
    FillSteps(enchant)
    FillMats(enchant)
    Layout(enchant)
    UpdateAsk()
    window:Show()
end

function ns.UpdateTracker()
    if not ns.char then return end
    local span = D.Begin("Enchants", "UpdateTracker")
    UpdateWindow()
    D.Finish(span, "Done")
end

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
