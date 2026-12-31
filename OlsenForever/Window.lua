-- The settings window with one tab per module, and the minimap icon.
--
-- A module is an addon of its own. Its .toc needs:
--     ## Dependencies: OlsenForever
--     ## X-OlsenForever-Module: <name of its tab>
--     ## X-OlsenForever-Status: experimental (or stable for release)
-- and its code calls OlsenForever.RegisterModule once while loading.
local ADDON, ns = ...

local WINDOW = { 8 / 255, 8 / 255, 10 / 255, 0.95 }
local ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local HEADER, SIDEBAR, PAD, TAB = 34, 176, 14, 34
local MIN_HEIGHT = 300 -- of the part below the header

local modules = {} -- [addon name] = { build, onHide, page }
local tabs = {} -- General, stable modules, then experimental modules
local sidebarHeight = 0
local window, reload, devReload, current

-- options.build(page) fills the page the first time it is opened. options.onHide()
-- runs when the page closes or another tab is opened. Returns a function that
-- refreshes the page after a setting changed elsewhere.
function OlsenForever.RegisterModule(addon, options)
    modules[addon] = options
    return function()
        if options.page then options.page:Refresh() end
    end
end

---------------------------------------------------------------- Modules on and off

-- For this character. The GUID may not be known yet this early, so its name stands in.
local function IsEnabled(addon)
    local character = UnitGUID("player") or UnitName("player")
    return C_AddOns.GetAddOnEnableState(addon, character) > 0
end

-- The game only loads or drops an addon on a reload.
local guideButtonAtLogin
local function UpdateReload()
    local needed = OlsenForeverDB.guideButton ~= guideButtonAtLogin
    for _, tab in ipairs(tabs) do
        if tab.switch and IsEnabled(tab.addon) ~= (modules[tab.addon] ~= nil) then needed = true end
    end
    reload:SetShown(needed)
end

local CONFIRM = "OLSENFOREVER_ENABLE_EXPERIMENTAL"
StaticPopupDialogs[CONFIRM] = {
    text = "Enable experimental module?\n\n%s is still under development. Some features may be incomplete or behave unexpectedly.",
    button1 = "Enable anyway",
    button2 = CANCEL,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnAccept = function(_, tab)
        C_AddOns.EnableAddOn(tab.addon)
        tab.switch.Paint()
        UpdateReload()
    end,
}

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        page:AddHeader("RestedXP with atrocityEssentials")
        page:AddRow("Guide arrow button"):AddSwitch(OlsenForeverDB, "guideButton", UpdateReload)
        page:AddHeader("Developer")
        page:AddRow("Dev mode"):AddSwitch(OlsenForeverDB, "devMode", function()
            devReload:SetShown(OlsenForeverDB.devMode)
            ns.DiagnosticsDevChanged()
        end)
        ns.BuildDiagnostics(page)
    end,
})

---------------------------------------------------------------- Tabs

local offPages = {} -- the same as `modules`, for those switched off

local function BuildOffPage(page)
    local text = ns.Text(page, 13, ns.SOFT)
    text:SetPoint("TOPLEFT", 0, -8)
    text:SetText("Switched off. Switch it on and reload to use it.")
end

local function GetPage(addon)
    offPages[addon] = offPages[addon] or { build = BuildOffPage }
    local module = modules[addon] or offPages[addon]
    if not module.page then
        local page = ns.CreatePage(window)
        page:SetPoint("TOPLEFT", SIDEBAR + PAD, -HEADER - PAD)
        module.build(page)
        page:SetSize(ns.PAGE_WIDTH, math.max(page.height, 1))
        page:SetScript("OnHide", module.onHide)
        module.page = page
    end
    return module.page
end

local function Select(addon)
    if current == addon then return end
    if current then GetPage(current):Hide() end
    current = addon
    local page = GetPage(addon)
    window:SetHeight(HEADER + math.max(MIN_HEIGHT, page.height + PAD * 2, sidebarHeight + 60))
    page:Show()
    for _, tab in ipairs(tabs) do tab.selected:SetShown(tab.addon == addon) end
end

local function CreateTab(addon, title, experimental)
    local tab = CreateFrame("Button", nil, window)
    tab.addon = addon
    tab:SetSize(SIDEBAR - 1, TAB)
    tab:SetPoint("TOPLEFT", 1, -HEADER - 1 - sidebarHeight)
    sidebarHeight = sidebarHeight + TAB
    ns.HoverWash(tab)
    tab:SetScript("OnClick", function() Select(addon) end)

    tab.selected = CreateFrame("Frame", nil, tab)
    tab.selected:SetAllPoints()
    tab.selected:Hide()
    local wash = tab.selected:CreateTexture(nil, "BACKGROUND")
    wash:SetAllPoints()
    wash:SetColorTexture(1, 1, 1, 0.08)
    local bar = tab.selected:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(2)
    bar:SetColorTexture(ns.ACCENT[1], ns.ACCENT[2], ns.ACCENT[3], 1)

    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 12, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(C_AddOns.GetAddOnMetadata(addon, "IconTexture") or ICON)
    local text = ns.Text(tab, 13, ns.TEXT)
    text:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    text:SetText(title)

    tinsert(tabs, tab)
    if addon == ADDON then return end -- General stays available even with every module off.
    tab.switch = ns.CreateSwitch(tab, function() return IsEnabled(addon) end, function()
        if IsEnabled(addon) then
            C_AddOns.DisableAddOn(addon)
        elseif experimental then
            StaticPopup_Show(CONFIRM, title, nil, tab)
            return
        else
            C_AddOns.EnableAddOn(addon)
        end
        UpdateReload()
    end)
    tab.switch:SetPoint("RIGHT", -10, 0)
end

---------------------------------------------------------------- Window

local function CreateSidebar()
    CreateTab(ADDON, "General")
    local experimental = {}
    for i = 1, C_AddOns.GetNumAddOns() do
        local addon = C_AddOns.GetAddOnInfo(i)
        local name = C_AddOns.GetAddOnMetadata(addon, "X-OlsenForever-Module")
        if name then
            if C_AddOns.GetAddOnMetadata(addon, "X-OlsenForever-Status") == "stable" then
                CreateTab(addon, name)
            else
                tinsert(experimental, { addon = addon, name = name })
            end
        end
    end
    if #experimental == 0 then return end

    local label = ns.Text(window, 11, { 1, 0.72, 0.25 })
    label:SetPoint("LEFT", window, "TOPLEFT", 12, -HEADER - 1 - sidebarHeight - 14)
    label:SetText("Experimental")
    local line = window:CreateTexture(nil, "ARTWORK")
    line:SetPoint("LEFT", label, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", window, "TOPLEFT", SIDEBAR - 12, -HEADER - 1 - sidebarHeight - 14)
    line:SetHeight(ns.Pixel())
    line:SetColorTexture(1, 0.72, 0.25, 0.3)
    sidebarHeight = sidebarHeight + 28
    for _, module in ipairs(experimental) do
        CreateTab(module.addon, module.name, true)
    end
end

local function CreateWindow()
    ns.UseAccent()
    local accent = ns.ACCENT

    window = CreateFrame("Frame", "OlsenForeverWindow", UIParent)
    window:Hide()
    window:SetSize(SIDEBAR + ns.PAGE_WIDTH + PAD * 2, HEADER + MIN_HEIGHT)
    window:SetPoint("CENTER", 0, 60)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    tinsert(UISpecialFrames, "OlsenForeverWindow") -- Escape closes it
    ns.Box(window, WINDOW)

    local title = ns.Text(window, 14, accent)
    title:SetPoint("TOPLEFT", PAD, -11)
    title:SetText("Olsen Forever")
    local px = ns.Pixel()
    local line = window:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -HEADER)
    line:SetPoint("TOPRIGHT", -1, -HEADER)
    line:SetHeight(px)
    line:SetColorTexture(accent[1], accent[2], accent[3], 0.6)
    local divider = window:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", SIDEBAR, -HEADER)
    divider:SetPoint("BOTTOMLEFT", SIDEBAR, 1)
    divider:SetWidth(px)
    divider:SetColorTexture(1, 1, 1, 0.1)

    local close = CreateFrame("Button", nil, window)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -6, -5)
    ns.HoverWash(close)
    local x = ns.Text(close, 14, ns.SOFT)
    x:SetPoint("CENTER")
    x:SetText("x")
    close:SetScript("OnClick", function() window:Hide() end)

    -- Dev mode: a reload button in the header, and the window comes back after a reload.
    local edit = ns.CreateButton(window, 80, "Edit Mode", function() ns.OpenEditMode() end)
    edit:SetPoint("RIGHT", close, "LEFT", -6, 0)
    devReload = ns.CreateButton(window, 80, "Reload UI", function() ReloadUI() end)
    devReload:SetPoint("RIGHT", edit, "LEFT", -6, 0)
    devReload:SetShown(OlsenForeverDB.devMode == true)

    reload = ns.CreateButton(window, SIDEBAR - 24, "Reload to apply", function() ReloadUI() end)
    reload:SetPoint("BOTTOMLEFT", 12, 12)

    CreateSidebar()
    window:SetScript("OnHide", function() StaticPopup_Hide(CONFIRM) end)
    window:SetScript("OnShow", function() -- the game's own addon list can change these too
        for _, tab in ipairs(tabs) do
            if tab.switch then tab.switch.Paint() end
        end
        UpdateReload()
    end)
end

-- Opens the window, on the tab of `addon` if given. Closes it if it is already there.
function OlsenForever.Toggle(addon)
    if OlsenForever.IsEditing() then
        print("Olsen Forever: Save or cancel Edit Mode first.")
        return
    end
    if not window then CreateWindow() end
    if window:IsShown() and (not addon or addon == current) then
        window:Hide()
        return
    end
    addon = addon or current or (tabs[1] and tabs[1].addon)
    if addon then Select(addon) end
    window:Show()
end

-- Edit Mode sets the window aside and brings it back. True if it was open.
function ns.HideWindow()
    if not (window and window:IsShown()) then return false end
    window:Hide()
    return true
end

function ns.ShowWindow()
    window:Show()
end

SLASH_OLSENFOREVER1 = "/of"
SLASH_OLSENFOREVER2 = "/olsen"
SlashCmdList.OLSENFOREVER = function(text)
    text = text or ""
    if text:lower():match("^%s*edit%s*$") then
        ns.OpenEditMode()
    elseif not ns.DiagnosticsCommand(text) then
        OlsenForever.Toggle()
    end
end

---------------------------------------------------------------- Minimap icon

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:RegisterEvent("PLAYER_LOGOUT") -- also fires on a reload
login:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then -- dev mode reopens the window on this tab
        OlsenForeverDB.devOpen = window and window:IsShown() and current or nil
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        login:UnregisterEvent(event)
        C_Timer.After(0.5, function()
            if not window then CreateWindow() end
            for _, tab in ipairs(tabs) do
                if tab.addon == login.reopen then Select(login.reopen) end
            end
            if not current then Select(ADDON) end -- that tab is gone
            window:Show()
        end)
        return
    end
    local started = OlsenForever.Diagnostics.Startup("Core")
    OlsenForeverDB = OlsenForeverDB or {}
    if OlsenForeverDB.guideButton == nil then
        -- Earlier versions always created the minimap table and enabled the guide button.
        OlsenForeverDB.guideButton = OlsenForeverDB.minimap ~= nil
    end
    guideButtonAtLogin = OlsenForeverDB.guideButton
    OlsenForeverDB.minimap = OlsenForeverDB.minimap or {} -- LibDBIcon keeps the icon's position here
    local launcher = LibStub("LibDataBroker-1.1"):NewDataObject("OlsenForever", {
        type = "launcher",
        text = "Olsen Forever",
        icon = ICON,
        OnClick = function() OlsenForever.Toggle() end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("Olsen Forever")
            tooltip:AddLine("Click to open or close the settings", 1, 1, 1)
        end,
    })
    LibStub("LibDBIcon-1.0"):Register("OlsenForever", launcher, OlsenForeverDB.minimap)
    if guideButtonAtLogin then ns.InitGuideButton() end
    local reopen = OlsenForeverDB.devMode and OlsenForeverDB.devOpen
    OlsenForeverDB.devOpen = nil
    if reopen then
        -- Opened right at login, the game closes it again while it finishes loading.
        login:RegisterEvent("PLAYER_ENTERING_WORLD")
        login.reopen = reopen
    end
    OlsenForever.Diagnostics.Ready("Core", started)
end)
