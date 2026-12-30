local _, ns = ...
local D = OlsenForever.Diagnostics
local panel
local pages = {} -- every page showing the controls: the /of page and the Dev mode panel
local function Say(message)
    print("Olsen Forever: " .. message)
end

-- The filter's dropdown names the modules chosen, or how many.
local function FilterText()
    local filter = D.options and D.Filter(D.options.module) or "All"
    if filter == "All" then return "All" end
    local _, count = filter:gsub("%+", "")
    return count == 0 and filter or count == 1 and filter:gsub("%+", ", ") or (count + 1) .. " modules"
end

local function Refresh()
    for _, page in ipairs(pages) do
        if page:IsVisible() then
            for _, menu in ipairs(page.menus) do menu:GenerateMenu() end
            if page.filterMenu and page.filterMenu.OverrideText then page.filterMenu:OverrideText(FilterText()) end
            page:Refresh()
        end
    end
    if ns.RefreshDiagnosticsPanel then ns.RefreshDiagnosticsPanel() end
end
ns.RefreshDiagnostics = Refresh

-- While the filter menu is open, only its text changes. Rebuilding would close it.
local function ShowFilter()
    for _, page in ipairs(pages) do
        if page.filterMenu and page.filterMenu.OverrideText then page.filterMenu:OverrideText(FilterText()) end
    end
    if ns.RefreshDiagnosticsPanel then ns.RefreshDiagnosticsPanel() end
end

local function Profile(start)
    if start then
        if D.Profiling() then return Say("Already profiling.") end
        if not D.Start() then return Say(D.Status()) end
        Say("Profiling started. It carries on after a reload until you stop it.")
    elseif D.Profiling() then
        local id = D.Stop()
        Say(id and ("Profile " .. id .. " stopped. Reload to save it.") or D.Status())
    else
        Say("No profile is running.")
    end
end

StaticPopupDialogs.OLSENFOREVER_CLEAR_DIAGNOSTICS = {
    text = "Clear all Olsen Forever diagnostic sessions and stop profiling?",
    button1 = "Clear", button2 = CANCEL, timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function()
        if not OlsenForeverDB.devMode then return end -- Dev mode was turned off meanwhile
        local cleared = D.Clear()
        Refresh()
        Say(cleared and "Diagnostic history cleared." or "Could not clear diagnostic history.")
    end,
}
function ns.ClearDiagnostics()
    StaticPopup_Show("OLSENFOREVER_CLEAR_DIAGNOSTICS")
end

local function LevelMenu(root)
    local function Checked(level) return OlsenForeverDB.logLevel == level end
    local function Choose(level)
        OlsenForeverDB.logLevel = level
        D.Configure()
        Refresh()
    end
    for _, level in ipairs(D.levels) do
        root:CreateRadio(level:gsub("^%l", string.upper), Checked, Choose, level)
    end
end

-- All, or any set of modules. Ticking a module leaves All; clearing every module returns to it.
local function FilterMenu(root)
    local function Set(filter)
        D.options.module = D.Filter(filter)
        D.Configure()
        ShowFilter()
        return MenuResponse and MenuResponse.Refresh
    end
    local function IsAll() return D.Filter(D.options.module) == "All" end
    local function Has(code) return ("+" .. D.Filter(D.options.module) .. "+"):find("+" .. code .. "+", 1, true) ~= nil end
    root:CreateCheckbox("All", IsAll, function() return Set("All") end)
    for _, code in ipairs(D.modules) do
        root:CreateCheckbox(code, Has, function()
            local current = IsAll() and "" or D.Filter(D.options.module)
            if Has(code) then
                return Set(("+" .. current .. "+"):gsub("%+" .. code .. "%+", "+"))
            end
            return Set(current .. "+" .. code)
        end, code)
    end
end

-- A bouncing mouse button or a quick double click must not stop and restart a run.
local lastToggle = 0
local function ToggleProfiling()
    local now = GetTime()
    if now - lastToggle < 0.5 then return end
    lastToggle = now
    Profile(not D.Profiling())
    Refresh()
end

-- The three recording controls, for any settings page.
function ns.AddDiagnosticControls(page)
    page:AddRow("Logging level"):AddMenu(LevelMenu)
    page:AddRow("Module filter"):AddMenu(FilterMenu)
    page.filterMenu = page.menus[#page.menus]
    local row = page:AddRow("Profiling")
    local switch = ns.CreateSwitch(row, D.Profiling, ToggleProfiling)
    row:Place(switch)
    tinsert(page.refreshers, switch.Paint)
    tinsert(pages, page)
    page:HookScript("OnShow", function()
        if page.filterMenu.OverrideText then page.filterMenu:OverrideText(FilterText()) end
    end)
end

function ns.BuildDiagnostics(page)
    if D.failed or not D.options then return end
    OlsenForeverDB.logLevel = D.level
    panel = ns.CreatePage(page)
    panel:SetPoint("TOPLEFT", 0, -page.height - 8)
    panel:AddHeader("Diagnostics")
    ns.AddDiagnosticControls(panel)
    panel:AddButtons({ "Status", function() Say(D.Status()) end }, { "Clear history", ns.ClearDiagnostics })
    panel:SetSize(ns.PAGE_WIDTH, panel.height)
    page.height = page.height + 8 + panel.height
    panel:SetShown(OlsenForeverDB.devMode == true)
end

-- Turning Dev mode off returns the recorder to regular mode: warnings and errors
-- only, no tracing, no filter and no profiling.
function ns.DiagnosticsDevChanged()
    if D.options and not D.failed then
        D.Setting("DevMode", OlsenForeverDB.devMode and "On" or "Off")
        if not OlsenForeverDB.devMode then
            StaticPopup_Hide("OLSENFOREVER_CLEAR_DIAGNOSTICS")
            if D.Profiling() then Profile(false) end
            D.options.module = "All"
            OlsenForeverDB.logLevel = "warning"
            D.Configure()
        end
    end
    if panel then panel:SetShown(OlsenForeverDB.devMode == true) end
    if ns.ShowDiagnosticsPanel then ns.ShowDiagnosticsPanel() end
    Refresh()
end

function ns.DiagnosticsCommand(text)
    local command, arg = text:lower():match("^%s*(%S+)%s*(.-)%s*$")
    if command ~= "diagnostics" and command ~= "profile" and command ~= "log" then
        return false
    end
    if not OlsenForeverDB.devMode then Say("Turn on Dev mode in /of first.") return true end
    if not D.options or D.failed and not (command == "diagnostics" and arg == "clear") then
        Say(D.Status())
        return true
    end
    if command == "diagnostics" and (arg == "" or arg == "status") then
        Say(D.Status())
        return true
    end
    if command == "profile" and (arg == "start" or arg == "stop") then
        Profile(arg == "start")
    elseif command == "diagnostics" and arg == "clear" then
        ns.ClearDiagnostics()
    elseif command == "log" and tContains(D.levels, arg) then
        OlsenForeverDB.logLevel = arg
        D.Configure()
        Say(D.Status())
    else
        Say("/of log off|error|warning|info|debug|trace, /of profile start|stop, /of diagnostics [clear]")
    end
    Refresh()
    return true
end
