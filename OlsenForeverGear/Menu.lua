-- The Gear tab in the Olsen Forever window, startup, and the page in the auction house.
local ADDON, ns = ...
local UI = OlsenForever.UI
local D = OlsenForever.Diagnostics

local MOST_GOLD = 50 -- on the sliders for the price limit
local BRACKETS = { "Levels 10-19", "Levels 20-29", "Levels 30-39", "Levels 40-49" }
local LIMITS = { 1, 2, 3, 5 } -- gold a piece may cost, for each bracket

local function Changed()
    D.Event("debug", "Gear", "SettingsChanged")
    ns.Reweigh()
    ns.Refresh()
end

local function AddSchool(page)
    page:AddHeader("Your spells")
    page.height = page.height + 4
    for i, school in ipairs({ { "FROST", "Frost" }, { "FIRE", "Fire" } }) do
        local button = UI.CreateButton(page, 120, school[2], function()
            ns.char.school = school[1]
            page:Refresh()
            Changed()
        end)
        button:SetPoint("TOPLEFT", (i - 1) * 128, -page.height)
        tinsert(page.refreshers, function() UI.SetLit(button, ns.char.school == school[1]) end)
    end
    page.height = page.height + 28
end

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        if not ns.HasList() then
            page:AddHeader("There is no list for your class yet")
            return
        end
        if ns.IsMage() then AddSchool(page) end
        page:AddHeader("Suggest pieces up to this price")
        for i, label in ipairs(BRACKETS) do
            page:AddRow(label):AddSlider(ns.char.limits, i, 1, MOST_GOLD, Changed, "g")
        end
        page:AddHeader("Slots to find gear for")
        for _, slot in ipairs(ns.SLOTS) do
            page:AddRow(ns.SLOT_NAMES[slot]):AddSwitch(ns.char.slots, slot, Changed)
        end
        page:AddButtons({ "Reset choices", function()
            wipe(ns.char.picks)
            D.Event("debug", "Gear", "SettingsChanged")
            ns.Refresh()
        end })
    end,
})

---------------------------------------------------------------- Startup

if ns.HasList() then OlsenForever.AddAuctionPage("Gear", ns.BuildPage) end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    local started = OlsenForever.Diagnostics.Startup("Gear")
    OlsenForeverGearCharDB = OlsenForeverGearCharDB or {}
    ns.char = OlsenForeverGearCharDB
    ns.char.picks = ns.char.picks or {} -- place = the piece you chose over the suggested one
    ns.char.bought = ns.char.bought or {} -- piece = { had, at }, until it shows up
    ns.char.mail = ns.char.mail or {} -- links of the gear in the mailbox when you last looked
    ns.char.limits = ns.char.limits or {}
    for i, gold in ipairs(LIMITS) do ns.char.limits[i] = ns.char.limits[i] or gold end
    ns.char.school = ns.char.school or "FROST"
    if not ns.char.slots then -- which slots to find gear for
        ns.char.slots = {}
        for _, slot in ipairs(ns.SLOTS) do ns.char.slots[slot] = true end
        local _, class = UnitClass("player")
        if class == "MAGE" or class == "PRIEST" then ns.char.slots[9] = false end -- the shared bracers beat all
    end
    OlsenForever.OnTrade(function(event)
        if event == "MAIL_INBOX_UPDATE" then ns.ScanMail() end -- at once, while the mailbox is open
        ns.Notify()
    end)
    OlsenForever.Diagnostics.Ready("Gear", started)
end)
