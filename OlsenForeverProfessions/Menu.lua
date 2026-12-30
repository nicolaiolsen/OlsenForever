-- The Professions tab in the Olsen Forever window, startup and events.
local ADDON, ns = ...
local D = OlsenForever.Diagnostics

local DEFAULTS = { bracers = true, auto = true, arrow = true, playSound = true, sound = "BigWigs: Ready Check" }

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        page:AddRow("Cheaper Bronze Bracers at 129-140"):AddSwitch(ns.db, "bracers", ns.Refresh)
        page:AddRow("Open by itself when useful"):AddSwitch(ns.db, "auto")
        page:AddRow("Arrow to the trainer or vendor"):AddSwitch(ns.db, "arrow", ns.Refresh)
        page:AddRow("Ping when a batch is done"):AddSwitch(ns.db, "playSound")
        page:AddRow("Sound"):AddMenu(OlsenForever.SoundMenu(ns.db, "sound"))
        page:AddButtons({ "Open the guide", function() ns.Show() end }, { "Get the macro", ns.PickUpMacro })
    end,
})

SLASH_OLSENFOREVERPROFESSIONS1 = "/fpg"
SlashCmdList.OLSENFOREVERPROFESSIONS = function() ns.Toggle() end

---------------------------------------------------------------- Events

local handlers = {}

function handlers.TRADE_SKILL_SHOW()
    local guide = ns.OpenGuide()
    if guide and ns.db.auto and ns.CanLevel(guide) then ns.Show(guide) end
end
-- The profession can still be loading at the event above.
handlers.TRADE_SKILL_LIST_UPDATE = function() ns.Refresh() end

-- Leaves characters alone that have nothing to level here.
local function IsLeveling()
    for _, guide in ipairs(ns.ActiveGuides()) do
        if ns.CanLevel(guide) then return true end
    end
    return false
end

function handlers.TRAINER_SHOW()
    ns.SetPlace("trainer")
    if ns.db.auto and ns.ShopState() then ns.Show() end
end
function handlers.TRAINER_CLOSED() ns.SetPlace(nil) end
function handlers.MERCHANT_SHOW()
    ns.SetPlace("vendor")
    if ns.db.auto and IsLeveling() and ns.ShopState() then ns.Show() end
end
function handlers.MERCHANT_CLOSED() ns.SetPlace(nil) end

local function OnAuctionShow()
    if not (ns.db.auto and IsLeveling()) then return end
    local guide = ns.Selected()
    if ns.StockLeft(guide, ns.ShoppingList(guide)).auction > 0 then ns.Show() end
end

-- Runs after the main addon has dealt with the auction house, the mailbox or the bags.
local function OnTrade(event)
    if event == "AUCTION_HOUSE_SHOW" then
        local span = D.Begin("Professions", "AuctionOpen")
        OnAuctionShow()
        D.Finish(span, "Done")
    end
    if event == "BAG_UPDATE_DELAYED" then ns.UpdateMacro() end
    ns.Refresh()
end

function handlers.SKILL_LINES_CHANGED()
    ns.StopAtTarget()
    ns.UpdateMacro()
end

for _, event in ipairs({
    "TRAINER_UPDATE", "MERCHANT_UPDATE", "SPELLS_CHANGED", "NEW_RECIPE_LEARNED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
}) do
    handlers[event] = function() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        local started = OlsenForever.Diagnostics.Startup("Professions")
        OlsenForeverProfessionsDB = OlsenForeverProfessionsDB or {}
        OlsenForeverProfessionsCharDB = OlsenForeverProfessionsCharDB or {}
        ns.db, ns.char = OlsenForeverProfessionsDB, OlsenForeverProfessionsCharDB
        if ns.char.mail then -- from before the main addon kept this
            OlsenForever.Mail.Import(ns.char.mail, ns.char.mailAt)
            ns.char.mail, ns.char.mailAt = nil, nil
        end
        ns.char.stocked = ns.char.stocked or {} -- professions you have shopped for
        ns.char.started = ns.char.started or {} -- professions past step 0
        for key, value in pairs(DEFAULTS) do
            if ns.db[key] == nil then ns.db[key] = value end
        end
        for name in pairs(handlers) do self:RegisterEvent(name) end
        OlsenForever.OnTrade(OnTrade)
        OlsenForever.Diagnostics.Ready("Professions", started)
        return
    end
    local span = D.Begin("Professions", "EventDispatch")
    D.Count("Professions", "Events")
    handlers[event](...)
    ns.Refresh()
    D.Finish(span, "Done")
end)
