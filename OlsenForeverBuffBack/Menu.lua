-- The menu, the minimap icon, sounds and startup.
local _, ns = ...

local DEFAULTS = { x = 200, y = -40, seconds = 5, playSound = true, sound = "Map Ping", group = true, trades = true, timerBar = true }
local SECONDS = { 3, 5, 8, 10, 15 }
local ICON = "Interface\\Icons\\Spell_Holy_WordFortitude"

---------------------------------------------------------------- Sound

local BUILTIN_SOUNDS = {
    { "Map Ping", SOUNDKIT.MAP_PING or 3175 },
    { "Whisper", SOUNDKIT.TELL_MESSAGE },
    { "Ready Check", SOUNDKIT.READY_CHECK },
    { "Weapon Oil", 3084 },
}

-- Sounds shared by other addons (BigWigs, EllesmereUI, ...), if any.
local function SharedMedia()
    return LibStub("LibSharedMedia-3.0", true)
end

function ns.PlayByName(name)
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
        PlaySound(BUILTIN_SOUNDS[1][2], "Master") -- the chosen sound's addon is gone
    end
end

---------------------------------------------------------------- Test

-- A toast from yourself. Its buttons really work, on you.
local function Test()
    if InCombatLockdown() then
        print("ForeverBuffBack: toasts only work out of combat.")
        return
    end
    ns.StopMoving()
    local ranks = ns.ReturnBuff()
    local id = ranks and ranks[1] or 1243 -- Power Word: Fortitude
    local _, class = UnitClass("player")
    ns.ShowToast({
        guid = UnitGUID("player"),
        name = ns.UnitFullName("player"),
        class = class,
        level = UnitLevel("player"),
        buff = C_Spell.GetSpellName(id) or "Test buff",
        icon = C_Spell.GetSpellTexture(id),
    })
end

---------------------------------------------------------------- Window

local window, moveButton, buffDropdown

function ns.StopMoving()
    ns.SetMoving(false)
    if moveButton then moveButton:SetText("Move toasts") end
end

local function CreateLabel(text, y)
    local label = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 18, y - 6)
    label:SetText(text)
end

local function CreateCheck(label, key, y)
    local check = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", 14, y)
    check:SetChecked(ns.db[key])
    check:SetScript("OnClick", function(self) ns.db[key] = self:GetChecked() and true or false end)
    local text = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    text:SetText(label)
end

local function CreateDropdown(y, setup)
    local dropdown = CreateFrame("DropdownButton", nil, window, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", 130, y)
    dropdown:SetWidth(190)
    dropdown:SetupMenu(function(_, root) setup(root) end)
    return dropdown
end

local function BuffMenu(root)
    local function IsSelected(id)
        local ranks = ns.ReturnBuff()
        return (ranks and ranks[1] or false) == id
    end
    local function Select(id)
        ns.char.buff = id
        ns.RefreshToasts()
    end
    for _, ranks in ipairs(ns.KnownBuffs()) do
        root:CreateRadio(C_Spell.GetSpellName(ranks[1]), IsSelected, Select, ranks[1])
    end
    root:CreateRadio("None", IsSelected, Select, false)
end

local function SecondsMenu(root)
    local function IsSelected(n) return ns.db.seconds == n end
    local function Select(n) ns.db.seconds = n end
    for _, n in ipairs(SECONDS) do
        root:CreateRadio(n .. " seconds", IsSelected, Select, n)
    end
end

local function SoundMenu(root)
    local function IsSelected(name) return ns.db.sound == name end
    local function Select(name)
        ns.db.sound = name
        ns.PlayByName(name)
    end
    root:SetScrollMode(300)
    local listed = {}
    for _, s in ipairs(BUILTIN_SOUNDS) do
        if s[2] then
            listed[s[1]] = true
            root:CreateRadio(s[1], IsSelected, Select, s[1])
        end
    end
    local lsm = SharedMedia()
    for _, name in ipairs(lsm and lsm:List("sound") or {}) do
        if name ~= "None" and not listed[name] then
            root:CreateRadio(name, IsSelected, Select, name)
        end
    end
end

local function CreateMenuButton(label)
    local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    button:SetSize(120, 24)
    button:SetText(label)
    return button
end

local function CreateWindow()
    window = CreateFrame("Frame", "ForeverBuffBackWindow", UIParent, "BasicFrameTemplateWithInset")
    window:Hide()
    window:SetSize(345, 284)
    window:SetPoint("CENTER", 0, -120)
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    tinsert(UISpecialFrames, "ForeverBuffBackWindow") -- Escape closes it

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("ForeverBuffBack")

    CreateLabel("Buff to give back", -36)
    buffDropdown = CreateDropdown(-36, BuffMenu)
    CreateLabel("Time on screen", -68)
    CreateDropdown(-68, SecondsMenu)
    CreateCheck("Play sound", "playSound", -100)
    CreateDropdown(-100, SoundMenu)
    CreateCheck("Also show party and raid members", "group", -132)
    CreateCheck("Show after trades", "trades", -164)
    CreateCheck("Show timer bar", "timerBar", -196)

    local test = CreateMenuButton("Test")
    test:SetPoint("BOTTOMRIGHT", window, "BOTTOM", -4, 16)
    test:SetScript("OnClick", Test)

    moveButton = CreateMenuButton("Move toasts")
    moveButton:SetPoint("BOTTOMLEFT", window, "BOTTOM", 4, 16)
    moveButton:SetScript("OnClick", function(self)
        if InCombatLockdown() then return end
        ns.SetMoving(not ns.IsMoving())
        self:SetText(ns.IsMoving() and "Lock toasts" or "Move toasts")
    end)

    window:SetScript("OnShow", function() buffDropdown:GenerateMenu() end) -- new spells may be known
    window:SetScript("OnHide", ns.StopMoving)
end

local function ToggleWindow()
    if not ns.db then return end
    if not window then CreateWindow() end
    window:SetShown(not window:IsShown())
end

SLASH_FOREVERBUFFBACK1 = "/fbb"
SlashCmdList.FOREVERBUFFBACK = ToggleWindow

---------------------------------------------------------------- Startup

local function LoadSettings()
    ForeverBuffBackDB = ForeverBuffBackDB or {}
    ForeverBuffBackCharDB = ForeverBuffBackCharDB or {}
    ns.db, ns.char = ForeverBuffBackDB, ForeverBuffBackCharDB
    for key, value in pairs(DEFAULTS) do
        if ns.db[key] == nil then ns.db[key] = value end
    end
    ns.db.minimap = ns.db.minimap or {} -- LibDBIcon keeps the icon's position here
end

local function CreateMinimapIcon()
    local launcher = LibStub("LibDataBroker-1.1"):NewDataObject("ForeverBuffBack", {
        type = "launcher",
        text = "ForeverBuffBack",
        icon = ICON,
        OnClick = ToggleWindow,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("ForeverBuffBack")
            tooltip:AddLine("Click to open or close the menu", 1, 1, 1)
        end,
    })
    LibStub("LibDBIcon-1.0"):Register("ForeverBuffBack", launcher, ns.db.minimap)
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    LoadSettings()
    CreateMinimapIcon()
    ns.LoadRankNames()
    ns.StartDetecting() -- begins at the PLAYER_ENTERING_WORLD that follows
end)
