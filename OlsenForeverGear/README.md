# Olsen Forever: Gear

**Experimental.** Available from source only and off by default. Some features may be incomplete. Open `/of`, switch on **Gear**, choose **Enable anyway**, then click **Reload to apply**.

A page in the auction house (tab "Olsen Forever", button "Gear") that finds better armor, cloaks, necks and rings for levels 10-49. Needs Auctionator and a recent scan with it.

- **Left:** for each slot, the best buy that beats what you have. Things in your bags or in the mail count as yours. Each row has its own Buy button, and nothing is bought any other way. Right-click a row for a cheaper or better piece, or to leave the slot out.
- **Right:** "Coming up" (the next 4 levels), "Quests & drops" (what you can get without buying), "Expensive" (above your price limit) and "Armor kits".
- **Armor kits:** every armor kit, from Light to Wild Leather with the Mystic and Forceful ones, sorted by level. Hover over a row for its tooltip. Press **Check price** to look up that kit alone. The button then shows the price of one, and each click buys one. Press it again on **None** to look again. Search gear leaves the kits out.
- **Settings** (`/of`, tab "Gear"): the price limit for each bracket, which slots to find gear for, and frost or fire for mages.

Builds: enhancement shaman, feral druid, combat rogue, hunter, shockadin paladin, warrior, frost or fire mage, shadow priest and warlock. The Horde's quests only.

Opening the page makes no auction house searches. Suggestions come from the item lists and your last Auctionator scan, and prices marked `~` are estimates from that scan. Press **Search gear** to look up the shown suggestions, left column first. A spinner shows which row is being checked. If a suggestion isn't for sale, Gear tries up to two alternatives for that row and marks the row **Alternative for …**. After that it shows **Unavailable**. When it finishes, the button becomes **Refresh prices**. Gear never searches by itself.

Hover over **Buy** to pause other price searches. If the auction house is busy or the listing changes, refresh the prices and click again. Gear never retries a purchase automatically. If a browse response cannot be tied to the requested base item, the row can time out as **No reply**, even for an empty search. Only a verified absence triggers alternative suggestions.

If WoW doesn't confirm a purchase, check your mail before trying again. Only confirmed purchases count as incoming gear. A matching late auction ID can resolve a bid during the [two-minute retry guard](../README.md#auction-purchases). To clear missing items remembered by older versions, open your mailbox at least two minutes after the attempt and let the full inbox load.

Gear only updates remembered equipment while your mailbox is open. If some messages or attachments are still loading or hidden, Gear adds newly visible pieces and keeps earlier ones until a complete scan. This can temporarily include a piece you have just collected.

## Diagnostics

With tracing or profiling on, Gear records:

- Steps `Refresh`, `Lists`, `SearchUpdate`, `Render`, `Catalogue`, `FindOffers`, `Collect`, `Now`, `Coming`, `Expensive`, `Free`, `ScanMail` and `Options`, and the waits `SearchGear` and `SearchRow`.
- Counters `PriceLookups`, `Collections`, `PieceReads`, `ItemInfoCalls`, `ItemStatsCalls`, `MailAttachments` and `BestAtBuilds`, plus events for searches, purchases, the mail and settings changes. No player names are recorded.
- Counters `Redraws`, `RefreshesQueued` and `RefreshesBatched`. Mail is still scanned as each inbox update arrives. The page then redraws once on the next frame.

## Files

- `Items.lua`: what is sold, what the suffixes give, and the quest rewards and drops. Made from the lists behind `gear-1-39.md` and `gear-40-49.md`
- `Owned.lua`: what a piece gives, and which pieces you have
- `Plan.lua`: what each stat is worth to a class, and which pieces to suggest
- `Search.lua`: the Search gear button's queue, with up to two alternatives per row
- `Kits.lua`: the armor kits, their item IDs and levels, and their rows
- `Tab.lua`: the page in the auction house
- `Menu.lua`: the settings and startup