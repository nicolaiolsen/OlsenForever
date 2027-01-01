# Olsen Forever: Consumables

Off by default on new installs. Open `/of`, turn on **Consumables** and click **Reload to apply**.

A page in the auction house, under the **Olsen Forever** tab, with the consumables for your class and level. Each item has its own buy button, and **Buy all** goes down the list.

- **Now** (left) has the best version of each item for your level. The buttons at the top choose what is on the right:
  - **Coming up**: what the next 4 levels unlock, then the levels after those summed up per bracket: how many items, and about what they cost by your last scan. Hover over a bracket to see the items, or click it to unfold them and buy them one by one.
  - **Endgame**: the expensive items from level 50 up, such as flasks, Elemental Sharpening Stone or Elixir of the Grizzly. Those that suit your build come first, and the ones above your level show it in front. They are never put in Now unless you pick them.
  - **Other**: the best version for your level of everything that is not recommended for you, such as Elixir of Minor Force for a priest or Dragonbreath Chili. What your class cannot use is left out.
- **Now** starts with the best regular rank for your level seen in your Auctionator scans. If no rank has a scan price, it starts with the highest eligible regular rank. When a complete live search finds no stock, the addon tries lower ranks in order. **Fallback** marks the substitute. A slow search, incomplete results or insufficient gold never trigger a substitution. Opening the auction house again gives the higher ranks another chance.
- **Choosing a rank for this visit**: right-click a row to see ranks, levels and last scanned prices. Hover for an item tooltip. Your choice takes priority over settings until you close the auction house. Switching tabs keeps the choice. Buy all respects a specific rank and never substitutes another when that rank is unavailable.
- The **settings page** (`/of`, Consumables) holds your choices, kept per character:
  - **Focus**: Attack power or Spell power for a paladin, shaman or druid, Ranged or Melee for a hunter, Frost or Fire for a mage. What a focus drops moves to Other.
  - **On your list**: a switch for each type, grouped into food, elixirs, weapon, potions and utility. On puts it in Now and Coming up with all its versions, off leaves it in Other. Each focus has its own list. Types with only endgame items have no switch. The **?** lists all ranks of a type with their levels and prices.
  - **Preferred rank**: leave a group on automatic selection or choose a particular rank to use whenever you open the auction house. Your existing rank choices become these preferences on upgrade.
  - **Reset lists** clears your list changes and rank choices, including temporary picks. **Reset amounts** clears this visit's quantity changes.
- **Amounts** cover up to 3 hours of play by default, capped at one stack or the amount needed until the next upgrade. Adjust **Buy for at most** per character in settings. What is in your bags and in the mail is subtracted. Buffs count for half of the hours played, the rest being towns and travel. The hours per level are in `Items.lua` (`ns.HOURS`), from section 13 of `consumables-progression.md`.
- Long lists scroll with the mouse wheel.
- Each row shows the full name, how many you have of how many, and two buttons. The left one buys everything missing in one click, with the price of all of it, and is gone when you have enough. Items in your bags and in the mail both count; the number is yellow while some wait in the mail. A skipped item is grey.
- **Buy all** buys the next missing item under Now, from the top. Everything on the right side is bought only with the buttons on its row. The game wants a click for each purchase, so keep pressing. **Skip** makes it leave an item out until you open the auction house again.
- Live prices are requested one at a time. The next **Buy all** item has priority, then the remaining **Now** rows, then the selected view. Switching views drops the wait for a hidden row. A request already sent may still return. Folded brackets use historical prices for estimates and enter the live queue only when expanded.
- **Buy 1** on a row buys a single extra one, also when you have enough, and shows the price of one.
- **Fallback** counts higher ranks you already have in bags or mail toward the target. When no eligible rank is available, the row says **Sold out** and Buy all moves on. If a rank you chose is unavailable, you can retry it or press Skip. A choice above your level takes effect once you reach it.
- **Change amounts** shows a - and + on each row, and **Lock amounts** hides them again. Set a target up to a full stack, or 0 to leave an item out. Closing the auction house restores the quantity calculated from your duration setting. Endgame resets to one per purchase. Upgrading to 1.20.0 clears old manual amounts and keeps your duration.
- If there is no scan price, or the price is at least 1.5 times your last scan, check the displayed total and click again to confirm.
- Wizard oils do not stack. When several auctions share a price, **Buy 1** still buys one oil at the displayed buyout, even if you have enough in the mail. If the listing or price changes before your click, check the new price and click again. If a search only returns already purchased auctions, the addon checks the price again after the usual delay. It never repeats a purchase automatically.
- Weapon stones follow the weapons you hold: sharpening stones for blades and axes, weightstones for the rest. With two weapons of the same kind you get twice the amount. A blade and a mace get one row of each. Elemental Sharpening Stone suits both kinds, so if you pick it, it stays one row for both weapons. Shields and held-in-off-hand items do not count.
- Shadow Oil and Frost Oil count each weapon you hold too. Wizard and mana oils are for the main hand only.
- Mage staff scrolls appear on the auction page only with a staff equipped. You can still set their preferences in settings. Switching weapons preserves those choices.
- Mages keep 5 Scrolls of Liminal Passage, whatever the hours, with or without a staff.
- Food amounts use your active Gourmand rank. For three hours of play the targets are 6 food with no points, 5 at rank 1, 4 at rank 2 and 3 at rank 3, before the usual limits and deductions. If the game does not report a rank, the addon keeps the previous estimate of one food per hour.
- A priest who knows Divine Spirit gets no Spirit elixirs, as they do not stack.

Lists: all nine classes. Settings are kept per character. Needs Auctionator.

**Check mail** means a submitted purchase is still uncertain. Check your inbox before retrying. See the [shared purchase rules](../README.md#auction-purchases) for the temporary retry guard.

## Diagnostics

`GourmandDetected` records the first readable rank and any changes, including rank zero. `GourmandTreeScans` and `GourmandTreeReuses` count searches for the perk and reuse of its tree. `StaffScrollLooks` and `StaffScrollSkips` count the scroll groups considered and omitted by the planner.

At Info level, `RankFallback` identifies the replacement item and `RanksExhausted` marks a sold-out group. `TemporaryOverridesCleared` counts temporary changes discarded at closing. `PreferenceMigration` counts old manual quantities cleared on upgrade.

The [shared diagnostics](../README.md) time visible refreshes by view and split them into planning, auction updates and rendering. Debug events identify the trigger, such as a timer, view selection or auction event. A Buy click covers the button press and immediate refresh. The refresh on the half-second timer is recorded as one `Tick`, with its parts still profiled, and every step ends as `Done`. Check the linked Auction events for the actual purchase outcome.

Each plan selects recommendations once and reads a historical price at most once per item, including missing prices. Incoming prices and half-second timer updates can refresh buttons and totals without rebuilding the list. Purchases, bags, mail, equipment, level, experience, spells, settings and view changes trigger a fresh plan. An Auctionator scan invalidates the plan for the next refresh. The page also rebuilds after ten seconds to pick up silent changes. Auction, mail and bag notices are drawn on the next frame, once per burst. If any notice in the burst needs a fresh plan, the redraw makes one. Clicks and settings still refresh at once.

Compare `SelectionPasses` with `PlanReuses` to see how often a refresh needs new recommendations. `ScanInvalidations` counts plans invalidated by Auctionator database updates. `ItemCountCalls` counts inventory reads. `Redraws` counts refreshes that ran, and `RefreshesQueued` and `RefreshesBatched` count the notices behind them. The shared Auction counters cover historical prices, live attempts and API calls that returned. Only the server response confirms a purchase. At Debug or Trace, Auction reports the size of a selected group (`GroupedOffer`), empty searches and counts of rejected rows by reason, including `OwnAuction`, `MissingAuctionID`, `ListingGone` and `NoBuyout`. Match these to the item ID on the same `SearchAttempt` span. `StaleListingResults` means every row was already marked gone.

## Files

- `Items.lua`: the items, which replaces which, and what is recommended for each class and focus. New items go here, and new chains into `ns.ORDER` too
- `Plan.lua`: what to have now, which rank to use, what comes up, Endgame, Other, and how much to buy
- `Tab.lua`: the page in the auction house
- `Menu.lua`: the settings page with the focus and your lists, startup, and adding the page to the Olsen Forever tab

The buying itself is in the main addon (`Auction.lua`, `Mail.lua`).
