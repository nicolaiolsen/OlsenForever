-- The Enchants tab in the Olsen Forever window, startup, and the page in the auction house.
local ADDON, ns = ...

local RefreshSettings = OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        page:AddRow("Tracking window"):AddSwitch(ns.char, "tracker", ns.UpdateTracker)
        page:AddRow("Panel beside the trade window"):AddSwitch(ns.char, "panel", ns.UpdateTrade)
        page:AddButtons({ function()
            local enchant = ns.Pinned()
            return enchant and "Stop tracking" or "Nothing is tracked"
        end, ns.Unpin })
    end,
})

-- Runs when the tracked enchant or how far it is changed.
function ns.Changed()
    ns.UpdateTracker()
    ns.UpdateTrade()
    ns.Refresh()
    RefreshSettings()
end

OlsenForever.AddAuctionPage("Enchants", ns.BuildPage)

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    local started = OlsenForever.Diagnostics.Startup("Enchants")
    OlsenForeverEnchantsCharDB = OlsenForeverEnchantsCharDB or {}
    ns.char = OlsenForeverEnchantsCharDB -- char.pin is the key of the tracked enchant, char.view of the one on the page
    ns.char.progress = ns.char.progress or {} -- enchant = { given = { item = amount }, step, stay = wait with leaving step 1 }
    ns.char.prices = ns.char.prices or {} -- item = price of one when last seen, for the tip
    if ns.char.panel == nil then ns.char.panel = true end
    if ns.char.tracker == nil then ns.char.tracker = true end
    -- char.point is where the tracking window was dragged to
    C_Timer.After(0, ns.UpdateTracker) -- once Auctionator has its prices ready, which the tip needs
    OlsenForever.OnTrade(ns.Refresh)
    OlsenForever.Diagnostics.Ready("Enchants", started)
end)
