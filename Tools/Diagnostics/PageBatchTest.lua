-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- Loads the core engine and the real Consumables, Enchants and Gear pages and their listener
-- wiring, then fires events through the core's event frame. Checks that a burst of
-- notifications redraws a page once on its next frame, with the strongest trigger, that the
-- handlers still run inside their events, and that a click before the redraw buys nothing.
local function noop() end
local clock, frames, counts, log = 0, {}, {}, {}
local sent, starts, confirms, scrolls = {}, 0, 0, 0
local buttons, prices = {}, {} -- every CreateButton click by label, every price button click

local Widget = {}
Widget.__index = function(_, key) return Widget[key] or noop end
function Widget:SetShown(on) self.shown = on end
function Widget:IsShown() return self.shown ~= false end
function Widget:IsVisible() return self.visible end
function Widget:GetWidth() return 400 end
function Widget:GetText() return "" end
function Widget:CreateTexture() return setmetatable({}, Widget) end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:SetScript(kind, fn) self.scripts[kind] = fn end
function Widget:HookScript(kind, fn)
    local old = self.scripts[kind]
    self.scripts[kind] = old and function(...) old(...) fn(...) end or fn
end
function Widget:Scroll() scrolls = scrolls + 1 end
local function widget()
    local w = setmetatable({ events = {}, scripts = {}, visible = true }, Widget)
    tinsert(frames, w)
    return w
end
CreateFrame, tinsert, tremove = widget, table.insert, table.remove
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function Mixin(t, mix) for k, v in pairs(mix) do t[k] = v end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function GetTime() return clock end
function GetMoney() return 10000000 end
function UnitClass() return "Mage", "MAGE" end
function UnitLevel() return 22 end
function UnitXP() return 0 end
function UnitXPMax() return 100 end
GetInventoryItemID, print = noop, noop
C_Timer = { After = noop }
C_SpellBook = { IsSpellKnown = function() return false end }
C_Spell = { GetSpellTexture = noop, GetSpellDescription = noop }
C_Item = {
    GetItemMaxStackSizeByID = function() return 20 end,
    GetItemIconByID = noop,
    GetItemCount = function() return 0 end,
    IsEquippableItem = function() return false end,
}
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return true end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) tinsert(sent, key.itemID) end,
    GetNumCommoditySearchResults = function() return 1 end,
    GetCommoditySearchResultInfo = function() return { quantity = 100, unitPrice = 2 } end,
    HasFullCommoditySearchResults = function() return true end,
    StartCommoditiesPurchase = function() starts = starts + 1 end,
    ConfirmCommoditiesPurchase = function() confirms = confirms + 1 end,
    CancelCommoditiesPurchase = noop,
}
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 10 end } } }

local core = { itemNames = {}, Coins = tostring,
    SetMailOpen = function(open) tinsert(log, open and "Open" or "Close") end,
    ScanMail = function() tinsert(log, "Scan") end,
    MailToBags = function() tinsert(log, "Bags") end,
}
local function Count(module, name) counts[module .. name] = (counts[module .. name] or 0) + 1 end
local function N(name) return counts[name] or 0 end
local mailed = 0
OlsenForever = {
    Diagnostics = setmetatable({ Count = Count, Startup = function() return 0 end }, { __index = function() return noop end }),
    TrackItems = function(names) for id, name in pairs(names) do core.itemNames[id] = name end end,
    Mail = { Amount = function() return 0 end, Add = function(_, n) mailed = mailed + n end },
    RegisterModule = function() return noop end,
    AddAuctionPage = noop,
    UI = {
        TEXT = {}, SOFT = {}, ACCENT = {}, Text = widget, HoverWash = noop, SetLit = noop, Coins = tostring, Box = noop,
        CreateButton = function(_, _, label, click)
            buttons[label] = buttons[label] or {}
            tinsert(buttons[label], click)
            local b = widget()
            b.label = widget()
            return b
        end,
        CreatePriceButton = function(_, _, _, click) tinsert(prices, click) return widget() end,
        CreateScroller = function() local c = widget() c.sheet, c.kits = widget(), false return c end,
    },
}
OlsenForeverConsumablesCharDB = { lists = {}, picks = {}, amounts = {}, batch = {}, hours = 3 }
OlsenForeverEnchantsCharDB = { view = "crusader" }
OlsenForeverGearCharDB = {}

local C, E = { char = OlsenForeverConsumablesCharDB }, {}
local G = { client = { name = "the Gear page", manual = true }, SLOTS = {}, HasList = function() return true end }
local function load(path, target) assert(loadfile(path .. ".lua"))("Test", target) end
load("OlsenForeverConsumables/Items", C)
load("OlsenForeverEnchants/Enchants", E)
load("OlsenForever/Auction", core)
load("OlsenForeverConsumables/Plan", C)
load("OlsenForeverConsumables/Tab", C)
load("OlsenForeverConsumables/Menu", C)
load("OlsenForeverEnchants/Tab", E)
load("OlsenForeverEnchants/Menu", E)
-- Gear's page, with its planner and search queue left out.
G.ScanMail = function() tinsert(log, "GearScan") end
G.Lists = function() return {}, {}, {} end
G.UpdateSearch = function(rows) OlsenForever.Auction.Update(G.client, "gear", rows, false) end
G.SearchState = function() return "Search gear", true end
G.Covers, G.HasScan, G.ResetSearch, G.Forget = function() return true end, function() return true end, noop, noop
load("OlsenForeverGear/Tab", G)
load("OlsenForeverGear/Menu", G)

local function Fire(event, ...)
    for _, f in ipairs({ unpack(frames) }) do
        local fn = f.events[event] and f.scripts.OnEvent
        if fn then fn(f, event, ...) end
    end
end
local function EndFrame(dt)
    clock = clock + (dt or 1 / 60)
    for _, f in ipairs({ unpack(frames) }) do
        local fn = f.visible and f.scripts.OnUpdate
        if fn then fn(f, dt or 1 / 60) end
    end
end
local function Page(build) -- the core makes the page frames; the pages only hook them
    local page = widget()
    page.visible = false
    build(page)
    return page
end
local function Show(page) page.visible = true page.scripts.OnShow() end
local function Hide(page) page.visible = false page.scripts.OnHide() end

Fire("PLAYER_LOGIN")
local consPage, enchPage, gearPage = Page(C.BuildPage), Page(E.BuildPage), Page(G.BuildPage)
local consBuy = buttons[""][2] -- after Change amounts
Fire("AUCTION_HOUSE_SHOW")

-------------------------------------------------------------------- Consumables
Show(consPage)
assert(N("ConsumablesRedraws") == 1 and N("ConsumablesSelectionPasses") == 1 and #sent == 1)
local first = sent[1]
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", first) -- priced inside the event
assert(N("ConsumablesRedraws") == 1 and N("ConsumablesRefreshesQueued") == 1, "drawn on the next frame")
Fire("BAG_UPDATE_DELAYED")
assert(log[#log] == "Bags" and N("ConsumablesRefreshesBatched") == 1, "bags run at once and join the redraw")
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", first) -- a late page for a finished lookup
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 999) -- someone else's search
Fire("ITEM_KEY_ITEM_INFO_RECEIVED", 999)
Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(N("AuctionNotificationsSkipped") == 4 and N("ConsumablesRefreshesBatched") == 1, "no-op events tell nobody")
-- A click before the redraw saw the old page: it buys nothing, and its own refresh draws the new one.
consBuy()
assert(starts == 0 and N("AuctionOutdatedClicks") == 1, "a click before the redraw buys nothing")
assert(N("ConsumablesRedraws") == 2 and N("ConsumablesSelectionPasses") == 2, "the click's refresh rebuilt the plan")
EndFrame()
assert(N("ConsumablesRedraws") == 2, "the click's refresh took the waiting one along")
-- Two price-only notices in one frame: one redraw, which keeps the plan.
local second = sent[#sent]
assert(second ~= first)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", second)
Fire("COMMODITY_PRICE_UNAVAILABLE")
assert(N("ConsumablesRefreshesBatched") == 2)
EndFrame()
assert(N("ConsumablesRedraws") == 3 and N("ConsumablesSelectionPasses") == 2 and N("ConsumablesPlanReuses") == 1)
-- After the redraw the click buys, also while the price of another item comes in, and the
-- quote is confirmed inside its event.
local other = sent[#sent]
assert(other ~= first and other ~= second)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", other)
consBuy()
assert(starts == 1 and OlsenForever.Auction.Busy(), "the press after the redraw buys what is shown")
consBuy()
assert(starts == 1, "a second click cannot start a second purchase")
Fire("COMMODITY_PRICE_UPDATED", 0, 1) -- the item, and a total not above what was shown
assert(confirms == 1, "the quote is confirmed inside its event")
Fire("COMMODITY_PURCHASE_SUCCEEDED")
Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 0)
assert(mailed > 0 and not OlsenForever.Auction.Busy(), "the purchase is credited inside its event")
local passes, redraws = N("ConsumablesSelectionPasses"), N("ConsumablesRedraws")
EndFrame()
assert(N("ConsumablesRedraws") == redraws + 1 and N("ConsumablesSelectionPasses") == passes + 1,
    "three purchase notices, one redraw that rebuilds the plan")
-- A notice waiting when the page hides is dropped, and opening it again draws once.
Fire("BAG_UPDATE_DELAYED")
Hide(consPage)
EndFrame()
Show(consPage)
EndFrame()
assert(N("ConsumablesRedraws") == redraws + 2, "no stale redraw after hiding")
-- The half-second timer refresh is traced as one Tick, as in Gear and Enchants.
local ticks, diag = 0, OlsenForever.Diagnostics
diag.Begin = function(_, name, _, mode) if name == "Tick" and mode == "tick" then ticks = ticks + 1 end end
EndFrame(0.6)
assert(ticks == 1, "the timer refresh is one tick")
diag.Begin = nil
Hide(consPage)

-------------------------------------------------------------------- Enchants
Show(enchPage)
local listed = scrolls
assert(N("EnchantsRedraws") == 1 and listed > 0)
local mat = sent[#sent]
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", mat)
EndFrame()
assert(N("EnchantsPriceRedraws") == 1 and scrolls == listed, "a price redraw keeps the list")
assert(E.char.prices[mat] == 2, "the tracker's tip price is still saved")
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", sent[#sent])
Fire("BAG_UPDATE_DELAYED")
EndFrame()
assert(N("EnchantsRedraws") == 2 and scrolls == listed + 1, "bags redraw the whole page")
EndFrame(0.6)
assert(N("EnchantsPriceRedraws") == 2 and N("EnchantsRedraws") == 2, "the timer redraws prices")
clock = clock + 10
EndFrame(0.6)
assert(N("EnchantsRedraws") == 3, "after ten seconds the timer redraws the whole page")
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", sent[#sent])
Hide(enchPage)
Show(enchPage)
assert(N("EnchantsRedraws") == 4)
EndFrame()
assert(N("EnchantsRedraws") == 4 and N("EnchantsPriceRedraws") == 2, "no stale redraw after reopening")
Hide(enchPage)

-------------------------------------------------------------------- Gear
Show(gearPage)
assert(N("GearRedraws") == 1)
wipe(log)
Fire("MAIL_SHOW")
Fire("MAIL_INBOX_UPDATE")
Fire("MAIL_INBOX_UPDATE")
Fire("MAIL_CLOSED")
assert(table.concat(log, ",") == "Open,Scan,GearScan,Scan,GearScan,Close", table.concat(log, ","))
assert(N("GearRedraws") == 1, "the mail scans ran at once, the redraw waits")
EndFrame()
assert(N("GearRedraws") == 2, "four notices, one redraw")
Hide(gearPage)
Fire("AUCTION_HOUSE_CLOSED")
return ("Page batch checks passed: %d notices, %d skipped, %d redraws"):format(N("AuctionNotifications"),
    N("AuctionNotificationsSkipped"), N("ConsumablesRedraws") + N("EnchantsRedraws") + N("EnchantsPriceRedraws")
    + N("GearRedraws"))
