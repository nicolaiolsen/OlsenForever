-- The Consumables tab in the Olsen Forever window, startup, and the tab in the auction house.
local ADDON, ns = ...

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        if not ns.HasList() then
            page:AddHeader("There is no list for your class yet")
            return
        end
        page:AddHeader("Pricey items to buy too")
        for _, entry in ipairs(ns.PriceyItems()) do
            page:AddRow(("%s (level %d)"):format(entry[3], entry[2])):AddSwitch(ns.char.pricey, entry[1], ns.Refresh)
        end
        page:AddButtons({ "Reset amounts", function()
            wipe(ns.char.amounts)
            ns.Refresh()
        end })
    end,
})

if ns.HasList() then
    Auctionator.Tabs.Register({
        name = "OlsenForeverConsumables",
        textLabel = "Consumables",
        tabTemplate = "OlsenForeverConsumablesTabTemplate",
        tabHeader = "Consumables",
        tabFrameName = "OlsenForeverConsumablesFrame",
        tabOrder = 5, -- after Auctionator's own
    })
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    OlsenForeverConsumablesCharDB = OlsenForeverConsumablesCharDB or {}
    ns.char = OlsenForeverConsumablesCharDB
    ns.char.amounts = ns.char.amounts or {} -- item = how many to keep, where you changed it
    ns.char.pricey = ns.char.pricey or {} -- pricey items you switched on
    OlsenForever.OnTrade(ns.Refresh)
end)
