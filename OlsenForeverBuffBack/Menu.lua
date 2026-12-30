-- The Buff Back tab in the Olsen Forever window, and startup.
local ADDON, ns = ...

local DEFAULTS = { x = 200, y = -40, seconds = 5, playSound = true, sound = "BigWigs: Info", group = true, trades = true, timerBar = true }
local SECONDS = { 3, 5, 8, 10, 15 }

---------------------------------------------------------------- Test

-- A fresh toast from yourself. Its buttons really work, on you.
local function Test()
    if InCombatLockdown() then
        print("Buff Back: toasts only work out of combat.")
        return
    end
    ns.StopMoving()
    local ranks = ns.ReturnBuff()
    local id = ranks and ranks[1] or 1243 -- Power Word: Fortitude
    local _, class = UnitClass("player")
    local name = ns.UnitFullName("player")
    for _, what in ipairs({ "buffed", "thanked", "dismissed" }) do ns.Forget(name, what) end
    for _, known in ipairs(ns.KnownBuffs()) do ns.Forget(name, known[1]) end
    ns.ShowToast({
        guid = UnitGUID("player"),
        name = name,
        class = class,
        level = UnitLevel("player"),
        buff = C_Spell.GetSpellName(id) or "Test buff",
        icon = C_Spell.GetSpellTexture(id),
    })
end

---------------------------------------------------------------- Settings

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

local function MoveLabel()
    return ns.IsMoving() and "Lock toasts" or "Move toasts"
end

local function ToggleMoving()
    if InCombatLockdown() then return end
    ns.SetMoving(not ns.IsMoving())
end

local RefreshPage = OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        page:AddRow("Buff when you click the name"):AddMenu(BuffMenu)
        page:AddRow("Time on screen"):AddMenu(SecondsMenu)
        page:AddRow("Play sound"):AddSwitch(ns.db, "playSound")
        page:AddRow("Sound"):AddMenu(OlsenForever.SoundMenu(ns.db, "sound"))
        page:AddRow("Also show party and raid members"):AddSwitch(ns.db, "group")
        page:AddRow("Show after trades"):AddSwitch(ns.db, "trades")
        page:AddRow("Show timer bar"):AddSwitch(ns.db, "timerBar")
        page:AddButtons({ "Test", Test }, { MoveLabel, ToggleMoving })
    end,
    onHide = function() ns.StopMoving() end,
})

function ns.StopMoving()
    ns.SetMoving(false)
    RefreshPage()
end

SLASH_OLSENFOREVERBUFFBACK1 = "/fbb"
SlashCmdList.OLSENFOREVERBUFFBACK = function() OlsenForever.Toggle(ADDON) end

---------------------------------------------------------------- Startup

local function LoadSettings()
    OlsenForeverBuffBackDB = OlsenForeverBuffBackDB or {}
    OlsenForeverBuffBackCharDB = OlsenForeverBuffBackCharDB or {}
    ns.db, ns.char = OlsenForeverBuffBackDB, OlsenForeverBuffBackCharDB
    for key, value in pairs(DEFAULTS) do
        if ns.db[key] == nil then ns.db[key] = value end
    end
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    local started = OlsenForever.Diagnostics.Startup("BuffBack")
    LoadSettings()
    ns.LoadRankNames()
    ns.StartDetecting() -- begins at the PLAYER_ENTERING_WORLD that follows
    OlsenForever.Diagnostics.Ready("BuffBack", started)
end)
