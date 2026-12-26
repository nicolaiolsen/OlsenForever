-- Sound and toast when a world buff is gained or refreshed in a capital city,
-- and when Well Fed is gained or refreshed anywhere.

-- Every food's Well Fed is a spell of its own, but they share the name. This ID is only
-- used for that name and the icon.
local WELL_FED = { id = 19705, name = "Well Fed", toast = "WELL FED", color = { 0.3, 1, 0.3 }, sound = "Weapon Oil" }

local BUFFS = {
    { id = 22888, name = "Rallying Cry of the Dragonslayer", toast = "RALLYING CRY", color = { 1, 0.6, 0.1 }, sound = "BigWigs: Flag Taken (PvP)" },
    { id = 16609, name = "Warchief's Blessing", toast = "WARCHIEF'S BLESSING", color = { 1, 0.25, 0.2 }, sound = "Raid Warning" },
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

local BUILTIN_SOUNDS = {
    { "Raid Warning", SOUNDKIT.RAID_WARNING },
    { "Ready Check", SOUNDKIT.READY_CHECK },
    { "Alarm Clock", SOUNDKIT.ALARM_CLOCK_WARNING_3 },
    { "Whisper", SOUNDKIT.TELL_MESSAGE },
    { "Weapon Oil", 3084 }, -- the game's own sound for applying a wizard or mana oil
}

local SETTLE_TIME = 3 -- silent seconds after entering a city, while buffs load in
local FRESH_TIME = 5 -- Well Fed older than this was already there, so it stays silent
local TOAST_HOLD, TOAST_FADE = 2, 1
local TOAST_HEIGHT, TOAST_SPACING = 24, 4

local isSecret = issecretvalue or function() return false end
local db

---------------------------------------------------------------- Sound

-- Sounds shared by other addons (BigWigs, EllesmereUI, ...), if any.
local function SharedMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local function PlayByName(name)
    for _, s in ipairs(BUILTIN_SOUNDS) do
        if s[1] == name and s[2] then
            PlaySound(s[2], "Master")
            return
        end
    end
    local lsm = SharedMedia()
    local path = lsm and lsm:Fetch("sound", name, true)
    if path then
        PlaySoundFile(path, "Master")
    else
        PlaySound(SOUNDKIT.RAID_WARNING, "Master") -- the chosen sound's addon is gone
    end
end

---------------------------------------------------------------- Toast

local anchor -- holds all toasts; this is what gets dragged
local toasts = {}
local moving = false

local function PlaceAnchor()
    anchor:ClearAllPoints()
    anchor:SetPoint("TOP", UIParent, "CENTER", db.x, db.y)
end

local function ArrangeToasts()
    local y = 0
    for _, buff in ipairs(BUFFS) do
        local toast = toasts[buff.id]
        if toast and toast:IsShown() then
            toast:ClearAllPoints()
            toast:SetPoint("TOP", anchor, "TOP", 0, -y)
            y = y + TOAST_HEIGHT + TOAST_SPACING
        end
    end
end

local function CreateAnchor()
    anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(300, #BUFFS * (TOAST_HEIGHT + TOAST_SPACING) - TOAST_SPACING)
    anchor:SetFrameStrata("HIGH")
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    anchor:EnableMouse(false)
    anchor:RegisterForDrag("LeftButton")
    anchor:SetScript("OnDragStart", anchor.StartMoving)
    anchor:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x = self:GetCenter()
        local centerX, centerY = UIParent:GetCenter()
        db.x, db.y = x - centerX, self:GetTop() - centerY
        PlaceAnchor()
    end)

    anchor.background = anchor:CreateTexture(nil, "BACKGROUND")
    anchor.background:SetAllPoints()
    anchor.background:SetColorTexture(0, 0.5, 1, 0.25)
    anchor.background:Hide()
    PlaceAnchor()
end

local function GetToast(buff)
    if toasts[buff.id] then return toasts[buff.id] end
    if not anchor then CreateAnchor() end

    local toast = CreateFrame("Frame", nil, anchor)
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

    local anim = toast:CreateAnimationGroup()
    local fade = anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(TOAST_HOLD)
    fade:SetDuration(TOAST_FADE)
    anim:SetScript("OnFinished", function()
        toast:Hide()
        ArrangeToasts()
    end)
    toast.anim = anim

    toasts[buff.id] = toast
    return toast
end

local function ShowToast(buff)
    if moving then return end -- already on screen
    local toast = GetToast(buff)
    toast.anim:Stop()
    toast:Show()
    ArrangeToasts()
    toast.anim:Play()
end

local function SetMoving(on)
    if moving == on then return end
    moving = on
    for _, buff in ipairs(BUFFS) do
        local toast = GetToast(buff)
        toast.anim:Stop()
        toast:SetShown(on)
    end
    ArrangeToasts()
    anchor:EnableMouse(on)
    anchor.background:SetShown(on)
end

---------------------------------------------------------------- Buff tracking

local function Alert(buff)
    local cfg = db.buffs[buff.id]
    if cfg.playSound then PlayByName(cfg.sound) end
    if cfg.showToast then ShowToast(buff) end
end

-- A gain and a refresh both move the expiry time later, so that is all we track.
-- A missing or hidden buff is ignored: combat can hide it without it being lost.
local lastExpiry = {}
local settled = false

local function CheckBuffs()
    for _, buff in ipairs(BUFFS) do
        local ok, aura
        if buff ~= WELL_FED then -- has its own check, below
            ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, buff.id)
        end
        if ok and not isSecret(aura) and aura then
            local expiry = aura.expirationTime
            if not isSecret(expiry) and expiry and expiry > (lastExpiry[buff.id] or 0) + 2 then
                lastExpiry[buff.id] = expiry
                if settled then Alert(buff) end
            end
        end
    end
end

-- Only registered while in a city.
local buffEvents = CreateFrame("Frame")
buffEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        C_Timer.After(0.5, CheckBuffs) -- catch anything combat hid
    else
        CheckBuffs()
    end
end)

local function InCity()
    local mapID = C_Map.GetBestMapForUnit("player")
    while mapID and mapID > 0 do
        if CITIES[mapID] then return true end
        local info = C_Map.GetMapInfo(mapID)
        mapID = info and info.parentMapID
    end
    return false
end

local listening = false
local visit = 0

local function UpdateListening()
    local inCity = InCity()
    if inCity == listening then return end
    listening = inCity
    settled = false
    visit = visit + 1

    if not inCity then
        buffEvents:UnregisterAllEvents()
        return
    end

    buffEvents:RegisterUnitEvent("UNIT_AURA", "player")
    buffEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    CheckBuffs()
    local thisVisit = visit
    C_Timer.After(SETTLE_TIME, function()
        if visit ~= thisVisit then return end
        CheckBuffs() -- note the buffs already there, silently
        settled = true
    end)
end

---------------------------------------------------------------- Well Fed

-- Gaining it, refreshing it and switching food all give it a new start time.
local lastFed = -math.huge

local function CheckWellFed()
    if InCombatLockdown() then return end -- nobody eats in combat
    local name = C_Spell.GetSpellName(WELL_FED.id) -- in the game's language
    if not name then return end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
    if not ok or isSecret(aura) or not aura then return end
    local expiry, duration = aura.expirationTime, aura.duration
    if isSecret(expiry) or isSecret(duration) or not expiry or not duration then return end

    local start = expiry - duration
    if start > lastFed + 2 then
        lastFed = start
        if GetTime() - start < FRESH_TIME then Alert(WELL_FED) end
    end
end

local foodEvents = CreateFrame("Frame") -- registered at login, works everywhere
foodEvents:SetScript("OnEvent", CheckWellFed)

---------------------------------------------------------------- Menu

local window

local function CreateCheck(label, cfg, key, x, y)
    local check = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", x, y)
    check:SetChecked(cfg[key])
    check:SetScript("OnClick", function(self) cfg[key] = self:GetChecked() and true or false end)

    local text = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    text:SetText(label)
end

local function CreateSoundDropdown(cfg, x, y)
    local dropdown = CreateFrame("DropdownButton", nil, window, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", x, y)
    dropdown:SetWidth(190)

    local function IsSelected(name) return cfg.sound == name end
    local function Select(name)
        cfg.sound = name
        PlayByName(name)
    end

    dropdown:SetupMenu(function(_, root)
        root:SetScrollMode(300)
        local seen = {}
        for _, s in ipairs(BUILTIN_SOUNDS) do
            if s[2] then
                seen[s[1]] = true
                root:CreateRadio(s[1], IsSelected, Select, s[1])
            end
        end
        local lsm = SharedMedia()
        if lsm then
            for _, name in ipairs(lsm:List("sound")) do
                if name ~= "None" and not seen[name] then
                    root:CreateRadio(name, IsSelected, Select, name)
                end
            end
        end
    end)
end

local function CreateButton(label, width)
    local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetText(label)
    return button
end

local function CreateSection(buff, y)
    local cfg = db.buffs[buff.id]

    local header = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", 18, y)
    header:SetText(buff.name)

    CreateCheck("Play sound", cfg, "playSound", 16, y - 18)
    CreateSoundDropdown(cfg, 130, y - 18)
    CreateCheck("Show toast", cfg, "showToast", 16, y - 46)

    local test = CreateButton("Test", 80)
    test:SetPoint("TOPLEFT", 130, y - 48)
    test:SetScript("OnClick", function() Alert(buff) end)
end

local function CreateWindow()
    window = CreateFrame("Frame", "ForeverWorldBuffsWindow", UIParent, "BasicFrameTemplateWithInset")
    window:Hide()
    window:SetSize(345, 78 + #BUFFS * 88)
    window:SetPoint("CENTER", 0, -80)
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    tinsert(UISpecialFrames, "ForeverWorldBuffsWindow") -- Escape closes it

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("ForeverWorldBuffs")

    for i, buff in ipairs(BUFFS) do
        CreateSection(buff, -38 - (i - 1) * 88)
    end

    local move = CreateButton("Move toast", 120)
    move:SetPoint("BOTTOM", 0, 14)
    move:SetScript("OnClick", function(self)
        SetMoving(not moving)
        self:SetText(moving and "Lock toast" or "Move toast")
    end)
    window:SetScript("OnHide", function()
        SetMoving(false)
        move:SetText("Move toast")
    end)
end

local function ToggleWindow()
    if not db then return end
    if not window then CreateWindow() end
    window:SetShown(not window:IsShown())
end

SLASH_FOREVERWORLDBUFFS1 = "/fwb"
SLASH_FOREVERWORLDBUFFS2 = "/ony"
SlashCmdList.FOREVERWORLDBUFFS = ToggleWindow

local function CreateMinimapIcon()
    local launcher = LibStub("LibDataBroker-1.1"):NewDataObject("ForeverWorldBuffs", {
        type = "launcher",
        text = "ForeverWorldBuffs",
        icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
        OnClick = ToggleWindow,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("ForeverWorldBuffs")
            tooltip:AddLine("Click to open or close the menu", 1, 1, 1)
        end,
    })
    LibStub("LibDBIcon-1.0"):Register("ForeverWorldBuffs", launcher, db.minimap)
end

---------------------------------------------------------------- Startup

local function LoadSettings()
    ForeverWorldBuffsDB = ForeverWorldBuffsDB or {}
    db = ForeverWorldBuffsDB
    db.x = db.x or 0
    db.y = db.y or 250
    db.buffs = db.buffs or {}
    db.minimap = db.minimap or {} -- LibDBIcon keeps the icon's position here
    for _, buff in ipairs(BUFFS) do
        db.buffs[buff.id] = db.buffs[buff.id]
            or { playSound = true, sound = buff.sound, showToast = true }
    end
end

local zoneEvents = CreateFrame("Frame")
zoneEvents:RegisterEvent("PLAYER_LOGIN")
zoneEvents:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        LoadSettings()
        CreateMinimapIcon()
        foodEvents:RegisterUnitEvent("UNIT_AURA", "player")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("PLAYER_UPDATE_RESTING")
    end
    UpdateListening()
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(2, UpdateListening) -- the map can be unknown right after a loading screen
    end
end)
