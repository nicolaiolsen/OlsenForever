-- The Professions tab in the Olsen Forever window, startup and events.
local ADDON, ns = ...

local DEFAULTS = { bracers = true, auto = true, arrow = true, playSound = true, sound = "Map Ping" }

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

function handlers.AUCTION_HOUSE_SHOW()
    ns.SetAuctionOpen(true)
    if not (ns.db.auto and IsLeveling()) then return end
    local guide = ns.Selected()
    if ns.StockLeft(guide, ns.ShoppingList(guide)).auction > 0 then ns.Show() end
end
function handlers.AUCTION_HOUSE_CLOSED() ns.SetAuctionOpen(false) end
function handlers.COMMODITY_SEARCH_RESULTS_UPDATED(item) ns.OnAuctionResults(item) end
function handlers.COMMODITY_PRICE_UPDATED(_, total) ns.OnAuctionQuote(total) end
function handlers.COMMODITY_PRICE_UNAVAILABLE() ns.OnAuctionUnavailable() end
function handlers.COMMODITY_PURCHASE_SUCCEEDED() ns.OnAuctionBought() end
function handlers.COMMODITY_PURCHASE_FAILED() ns.OnAuctionFailed() end

function handlers.MAIL_SHOW() ns.SetMailOpen(true) end
function handlers.MAIL_INBOX_UPDATE() ns.ScanMail() end
function handlers.MAIL_CLOSED() ns.SetMailOpen(false) end
function handlers.BAG_UPDATE_DELAYED()
    ns.MailToBags()
    ns.UpdateMacro()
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
        OlsenForeverProfessionsDB = OlsenForeverProfessionsDB or {}
        OlsenForeverProfessionsCharDB = OlsenForeverProfessionsCharDB or {}
        ns.db, ns.char = OlsenForeverProfessionsDB, OlsenForeverProfessionsCharDB
        ns.char.mail = ns.char.mail or {}
        ns.char.mailAt = ns.char.mailAt or {}
        ns.char.stocked = ns.char.stocked or {} -- professions you have shopped for
        ns.char.started = ns.char.started or {} -- professions past step 0
        for key, value in pairs(DEFAULTS) do
            if ns.db[key] == nil then ns.db[key] = value end
        end
        for name in pairs(handlers) do self:RegisterEvent(name) end
        return
    end
    handlers[event](...)
    ns.Refresh()
end)
