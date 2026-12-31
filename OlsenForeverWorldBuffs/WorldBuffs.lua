-- Sound and toast when a world buff is gained or refreshed in a capital city,
-- and when Well Fed is gained or refreshed anywhere.
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local ADDON = ...
local D = OlsenForever.Diagnostics

-- Every food's Well Fed is a spell of its own, but they share the name. This ID is only
-- used for that name and the icon.
local WELL_FED = { id = 19705, name = "Well Fed", toast = "WELL FED", color = { 0.3, 1, 0.3 }, sound = "BigWigs: Info" }

local BUFFS = {
    { id = 22888, name = "Rallying Cry of the Dragonslayer", toast = "RALLYING CRY", color = { 1, 0.6, 0.1 }, sound = "BigWigs: Flag Taken (PvP)" },
    { id = 16609, name = "Warchief's Blessing", toast = "WARCHIEF'S BLESSING", color = { 1, 0.25, 0.2 }, sound = "Raid Warning", playSound = false },
    WELL_FED,
}

local CITIES = {
    [1453] = true, -- Stormwind
    [1454] = true, -- Orgrimmar
    [1455] = true, -- Ironforge
    [1456] = true, -- Thunder Bluff
    [1457] = true, -- Darnassus
    [1458] = true, -- Undercity
}

local SETTLE_TIME = 3 -- silent seconds after entering a city, while buffs load in
local FRESH_TIME = 5 -- Well Fed older than this was already there, so it stays silent
local TOAST_HOLD, TOAST_FADE = 2, 1
local TOAST_HEIGHT, TOAST_SPACING = 24, 4
local STACK_WIDTH, STACK_HEIGHT = 300, #BUFFS * (TOAST_HEIGHT + TOAST_SPACING) - TOAST_SPACING
local DEFAULT_X, DEFAULT_Y = 0, 250 -- top middle of the stack, from the middle of the screen

local isSecret = issecretvalue or function() return false end
local db

---------------------------------------------------------------- Toast

local anchor -- holds all toasts
local toasts = {}

local function PlaceAnchor()
    anchor:ClearAllPoints()
    anchor:SetPoint("TOP", UIParent, "CENTER", db.x, db.y)
end

local function ArrangeToasts(list, parent)
    local y = 0
    for _, buff in ipairs(BUFFS) do
        local toast = list[buff.id]
        if toast and toast:IsShown() then
            toast:ClearAllPoints()
            toast:SetPoint("TOP", parent, "TOP", 0, -y)
            y = y + TOAST_HEIGHT + TOAST_SPACING
        end
    end
end

local function CreateAnchor()
    anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(STACK_WIDTH, STACK_HEIGHT)
    anchor:SetFrameStrata("HIGH")
    anchor:SetClampedToScreen(true)
    anchor:EnableMouse(false)
    PlaceAnchor()
end

-- The icon and the name, shared by the real toasts and the preview.
local function DrawToast(parent, buff)
    local toast = CreateFrame("Frame", nil, parent)
    toast:Hide()

    local icon = toast:CreateTexture(nil, "ARTWORK")
    icon:SetSize(TOAST_HEIGHT, TOAST_HEIGHT)
    icon:SetPoint("LEFT")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(C_Spell.GetSpellTexture(buff.id) or "Interface\\Icons\\INV_Misc_QuestionMark")

    local text = toast:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
    text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    text:SetTextColor(unpack(buff.color))
    text:SetText(buff.toast)

    toast:SetSize(TOAST_HEIGHT + 6 + text:GetStringWidth(), TOAST_HEIGHT)
    return toast
end

local function GetToast(buff)
    if toasts[buff.id] then return toasts[buff.id] end
    if not anchor then CreateAnchor() end
    local toast = DrawToast(anchor, buff)

    local anim = toast:CreateAnimationGroup()
    local fade = anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(TOAST_HOLD)
    fade:SetDuration(TOAST_FADE)
    anim:SetScript("OnFinished", function()
        toast:Hide()
        ArrangeToasts(toasts, anchor)
    end)
    toast.anim = anim

    toasts[buff.id] = toast
    return toast
end

local function ShowToast(buff)
    if OlsenForever.IsEditing() then return end -- the editor shows examples in its place
    local build = D.Begin("WorldBuffs", "ToastBuild")
    local toast = GetToast(buff)
    toast.anim:Stop()
    toast:Show()
    ArrangeToasts(toasts, anchor)
    toast.anim:Play()
    D.Finish(build, "Done")
end

---------------------------------------------------------------- Moving, in the layout editor

OlsenForever.RegisterMover({
    id = "WorldBuffs",
    label = "World Buffs",
    layout = function(frame, defaults)
        local x, y = db.x, db.y
        if defaults then x, y = DEFAULT_X, DEFAULT_Y end
        frame:SetSize(STACK_WIDTH, STACK_HEIGHT)
        frame:ClearAllPoints()
        frame:SetPoint("TOP", UIParent, "CENTER", x, y)
    end,
    preview = function(frame) -- all three toasts, only drawn: no sound or animation
        if frame.sample then return end
        frame.sample = CreateFrame("Frame", nil, frame)
        frame.sample:SetAllPoints()
        local examples = {}
        for _, buff in ipairs(BUFFS) do
            examples[buff.id] = DrawToast(frame.sample, buff)
            examples[buff.id]:Show()
        end
        ArrangeToasts(examples, frame.sample)
    end,
    save = function(left, top, reset)
        if reset then
            db.x, db.y = DEFAULT_X, DEFAULT_Y
        else
            local x, y = UIParent:GetCenter()
            db.x, db.y = left + STACK_WIDTH / 2 - x, top - y
        end
        if anchor then PlaceAnchor() end
    end,
    active = function(on) -- real toasts would be a second copy on screen
        if not on then return end
        for _, toast in pairs(toasts) do
            toast.anim:Stop()
            toast:Hide()
        end
    end,
})

---------------------------------------------------------------- Buff tracking

local function Alert(buff)
    local cfg = db.buffs[buff.id]
    if cfg.playSound then OlsenForever.PlaySound(cfg.sound, "Raid Warning") end
    if cfg.showToast then ShowToast(buff) end
end

-- A gain and a refresh both move the expiry time later, so that is all we track.
-- A missing or hidden buff is ignored: combat can hide it without it being lost.
local lastExpiry = {}
local settled = false

local function CheckBuffs()
    local scan = D.Begin("WorldBuffs", "CityBuffScan")
    for _, buff in ipairs(BUFFS) do
        local ok, aura
        if buff ~= WELL_FED then -- has its own check, below
            D.Count("WorldBuffs", "AuraBySpellID")
            ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, buff.id)
        end
        if ok and not isSecret(aura) and aura then
            local expiry = aura.expirationTime
            if not isSecret(expiry) and expiry and expiry > (lastExpiry[buff.id] or 0) + 2 then
                lastExpiry[buff.id] = expiry
                if settled then
                    D.Event("info", "WorldBuffs", "Alert", nil, buff.id)
                    Alert(buff)
                else
                    D.Event("debug", "WorldBuffs", "SilentWhileSettling")
                end
            end
        end
    end
    D.Finish(scan, "Done")
end

-- Only registered while in a city.
local buffEvents = CreateFrame("Frame")
buffEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        C_Timer.After(0.5, CheckBuffs) -- catch anything combat hid
    else
        D.Count("WorldBuffs", "AuraEvents")
        CheckBuffs()
    end
end)

local function InCity()
    local mapID = C_Map.GetBestMapForUnit("player")
    while mapID and mapID > 0 do
        if CITIES[mapID] then return true end
        D.Count("WorldBuffs", "MapInfoReads")
        local info = C_Map.GetMapInfo(mapID)
        mapID = info and info.parentMapID
    end
    return false
end

local listening = false
local visit = 0

local function UpdateListening()
    local update = D.Begin("WorldBuffs", "UpdateListening")
    local inCity = InCity()
    if inCity == listening then
        D.Finish(update, "Unchanged")
        return
    end
    listening = inCity
    settled = false
    visit = visit + 1

    if not inCity then
        buffEvents:UnregisterAllEvents()
        D.Event("debug", "WorldBuffs", "CityLeft", update)
        D.Finish(update, "Left")
        return
    end

    D.Event("debug", "WorldBuffs", "CityEntered", update)
    buffEvents:RegisterUnitEvent("UNIT_AURA", "player")
    buffEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    CheckBuffs()
    local thisVisit = visit
    C_Timer.After(SETTLE_TIME, function()
        if visit ~= thisVisit then
            D.Event("debug", "WorldBuffs", "SettleStale")
            return
        end
        CheckBuffs() -- note the buffs already there, silently
        settled = true
        D.Event("debug", "WorldBuffs", "Settled")
    end)
    D.Finish(update, "Entered")
end

---------------------------------------------------------------- Well Fed

-- Gaining it, refreshing it and switching food all give it a new start time.
local lastFed = -math.huge

local function CheckWellFed()
    if InCombatLockdown() then return end -- nobody eats in combat
    D.Count("WorldBuffs", "FoodChecks")
    local name = C_Spell.GetSpellName(WELL_FED.id) -- in the game's language
    if not name then return end
    D.Count("WorldBuffs", "AuraByName")
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
    if not ok or isSecret(aura) or not aura then return end
    local expiry, duration = aura.expirationTime, aura.duration
    if isSecret(expiry) or isSecret(duration) or not expiry or not duration then return end

    local start = expiry - duration
    if start > lastFed + 2 then
        lastFed = start
        if GetTime() - start < FRESH_TIME then
            D.Event("info", "WorldBuffs", "Alert", nil, WELL_FED.id)
            Alert(WELL_FED)
        else
            D.Event("debug", "WorldBuffs", "OldWellFedIgnored")
        end
    end
end

local foodEvents = CreateFrame("Frame") -- registered at login, works everywhere
foodEvents:SetScript("OnEvent", CheckWellFed)

---------------------------------------------------------------- Menu

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        for _, buff in ipairs(BUFFS) do
            local cfg = db.buffs[buff.id]
            page:AddHeader(buff.name)
            page:AddRow("Play sound"):AddSwitch(cfg, "playSound"):AddMenu(OlsenForever.SoundMenu(cfg, "sound"))
            page:AddRow("Show toast"):AddSwitch(cfg, "showToast"):AddButton("Test", function() Alert(buff) end)
        end
    end,
})

SLASH_OLSENFOREVERWORLDBUFFS1 = "/fwb"
SLASH_OLSENFOREVERWORLDBUFFS2 = "/ony"
SlashCmdList.OLSENFOREVERWORLDBUFFS = function() OlsenForever.Toggle(ADDON) end

---------------------------------------------------------------- Startup

local function LoadSettings()
    OlsenForeverWorldBuffsDB = OlsenForeverWorldBuffsDB or {}
    db = OlsenForeverWorldBuffsDB
    db.x = db.x or DEFAULT_X
    db.y = db.y or DEFAULT_Y
    db.buffs = db.buffs or {}
    for _, buff in ipairs(BUFFS) do
        db.buffs[buff.id] = db.buffs[buff.id]
            or { playSound = buff.playSound ~= false, sound = buff.sound, showToast = true }
    end
end

local zoneEvents = CreateFrame("Frame")
zoneEvents:RegisterEvent("PLAYER_LOGIN")
zoneEvents:SetScript("OnEvent", function(self, event)
    local started
    if event == "PLAYER_LOGIN" then
        started = OlsenForever.Diagnostics.Startup("WorldBuffs")
        LoadSettings()
        foodEvents:RegisterUnitEvent("UNIT_AURA", "player")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("PLAYER_UPDATE_RESTING")
    end
    UpdateListening()
    OlsenForever.Diagnostics.Ready("WorldBuffs", started)
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(2, UpdateListening) -- the map can be unknown right after a loading screen
    end
end)
