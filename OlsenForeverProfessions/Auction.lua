-- Hands the auction part of the shopping list to the main addon, which does the buying and
-- remembers what waits in the mail for all modules.
local _, ns = ...

local Auction, Mail = OlsenForever.Auction, OlsenForever.Mail
local D = OlsenForever.Diagnostics

local client = {
    name = "the profession guide",
    onBought = function(guide, item)
        ns.char.stocked[guide.key] = true
        D.Event("info", "Professions", "Bought", nil, item)
    end,
}

OlsenForever.TrackItems(ns.ITEMS)

ns.IsSkipped = Auction.IsSkipped
ns.IsAuctionOpen = Auction.IsOpen
ns.ScanPrice = Auction.ScanPrice
ns.InMail = Mail.Amount
ns.IsMailOpen = Mail.IsOpen

function ns.UpdateAuction(guide, list) Auction.Update(client, guide, list) end
-- The button's text, whether it can be pressed, a remark, and whether Skip makes sense.
function ns.AuctionState(guide) return Auction.State(client, guide) end
function ns.PressAuction(guide) Auction.Press(client, guide) end
function ns.SkipAuction(guide) Auction.Skip(client, guide) end
