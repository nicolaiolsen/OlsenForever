local _, ns = ...
local D = OlsenForever.Diagnostics
local panel
local function Say(message)
    print("Olsen Forever: " .. message)
end
local function Refresh()
    if panel and panel:IsShown() then
        for _, menu in ipairs(panel.menus) do menu:GenerateMenu() end
        panel:Refresh()
    end
end
local function Profile(start)
    if start then
        if D.Profiling() then return Say("Already profiling.") end
        if not D.Start() then return Say(D.Status()) end
        Say("Profiling started. Use /of profile stop before /reload.")
    elseif D.Profiling() then
        local id = D.Stop()
        Say(id and ("Profile " .. id .. " stopped. /reload to save.") or D.Status())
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
local function Clear()
    StaticPopup_Show("OLSENFOREVER_CLEAR_DIAGNOSTICS")
end
local function Menu(list, settings, key)
    local function Checked(value) return settings[key] == value end
    local function Choose(value)
        settings[key] = value
        D.Configure()
    end
    return function(root)
        for _, value in ipairs(list) do
            root:CreateRadio(value:gsub("^%l", string.upper), Checked, Choose, value)
        end
    end
end

function ns.BuildDiagnostics(page)
    if D.failed or not D.options then return end
    OlsenForeverDB.logLevel = D.level
    panel = ns.CreatePage(page)
    panel:SetPoint("TOPLEFT", 0, -page.height - 8)
    panel:AddHeader("Diagnostics")
    panel:AddRow("Logging level"):AddMenu(Menu(D.levels, OlsenForeverDB, "logLevel"))
    panel:AddRow("Module filter"):AddMenu(Menu({ "All", "Auction", "Consumables" }, D.options, "module"))
    panel:AddRow("Detailed tracing"):AddSwitch(D.options, "trace", D.Configure)
    panel:AddButtons({
        function() return D.Profiling() and "Stop profiling" or "Start profiling" end,
        function() Profile(not D.Profiling()) end,
    }, { "Status", function() Say(D.Status()) end }, { "Clear history", Clear })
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
            D.options.trace, D.options.module = false, "All"
            OlsenForeverDB.logLevel = "warning"
            D.Configure()
        end
    end
    if panel then
        panel:SetShown(OlsenForeverDB.devMode == true)
        Refresh()
    end
end

function ns.DiagnosticsCommand(text)
    local command, arg = text:lower():match("^%s*(%S+)%s*(.-)%s*$")
    if command ~= "diagnostics" and command ~= "profile" and command ~= "trace" and command ~= "log" then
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
    elseif command == "trace" and (arg == "on" or arg == "off") then
        D.options.trace = arg == "on"
        D.Configure()
        Say(D.Status())
    elseif command == "diagnostics" and arg == "clear" then
        Clear()
    elseif command == "log" and tContains(D.levels, arg) then
        OlsenForeverDB.logLevel = arg
        D.Configure()
        Say(D.Status())
    else
        Say("/of log off|error|warning|info|debug|trace, /of trace on|off, /of profile start|stop, /of diagnostics [clear]")
    end
    Refresh()
    return true
end
