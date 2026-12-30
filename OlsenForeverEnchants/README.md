# Olsen Forever: Enchants

Off by default on new installs. Open `/of`, turn on **Enchants** and click **Reload to apply**.

Helps you get a weapon enchant from another player: Crusader, Fiery Weapon or Spellblasting. Needs Auctionator.

1. **Auction house** (tab "Olsen Forever", button "Enchants"): the enchants on the left, sorted as in the Enchanting window. The selected one is on the right, with a Buy button for each material. "Track" keeps it; buying does that too if you track nothing yet. Materials you already handed over are not bought again: their rows say "Handed over", or how many were handed over, and from the weapon step on nothing is offered to buy, though prices still load for the tip.
2. **Tracking window:** a small window you can drag anywhere. It shows the step you are on, the materials and the tip, until the enchant is done. The steps move on by themselves: when all materials are in your bags, and when a trade with them completes. Click a step to go to it yourself; going back from the last one starts the materials over. "Ask in trade chat" sends "LF [Enchant Weapon - Crusader] in Orgrimmar", one message per click.
3. **First trade** (step 2): a panel beside the trade window puts in the materials in the right amounts when you click it, and ticks off what is in.
4. **Second trade** (step 3): the same panel lists the weapons the enchant fits, worn ones first. Click one to put it in the bottom slot. When a weapon the enchant fits is enchanted and the trade is done, the tracking ends. An enchant on another item, or on one the game does not let the addon read, does not end it.

- Nothing goes into a trade without a click, and accepting is up to you.
- The suggested tip is 10% of what all the materials cost, in steps of 25s, or 50s above 5g. Addons can't put gold in a trade, so type it in yourself.
- Blood of Heroes (Spellblasting) binds when picked up, so the enchanter has to bring it. It is not in the cost.
- If a worn weapon doesn't go straight into the trade, it is taken off first, and a button to put it back on shows after the trade.
- **Settings** (`/of`, tab "Enchants"): switch the tracking window or the trade panel off, or stop tracking.

Check the material price before you confirm. Buying takes a second click when there is no scan price or the price is at least 1.5 times the last scan.

**Check mail** means a submitted purchase is still uncertain. Check your inbox before retrying. See the [shared purchase rules](../README.md#auction-purchases) for the temporary retry guard.

## Diagnostics

The auction page draws auction, mail and bag notices on the next frame, once per burst. When only prices changed, it updates the Buy buttons, counts, cost and tip, and leaves the list and the enchant's text alone. Clicks, bags, mail, purchases and tracking changes redraw the whole page, and so does the timer every ten seconds. The tip's prices are saved on every redraw.

With tracing or profiling on, Enchants records:

- Steps `Refresh`, `AuctionUpdate`, `Render`, `UpdateTracker`, `UpdateTrade`, `WeaponScan`, `MaterialPanel`, `NextMove` and `TradeCompleted`, and the waits `PutInMaterials` and `PutInWeapon`.
- Counters `BagScans`, `FreeSlotScans`, `ItemCountCalls`, `ItemInfoCalls` and `TradeChannelLookups`, plus events for tracking, steps, trades, item moves and the trade chat button. No player names or chat text are recorded.
- Counters `Redraws` and `PriceRedraws` for whole and price-only redraws, and `RefreshesQueued` and `RefreshesBatched` for the notices behind them.
- The debug events `EnchantedOtherItem`, with the item ID, and `EnchantedItemUnreadable`, when an enchanted item in the trade did not end the tracking, so the two cases can be told apart.

## Files

- `Enchants.lua`: the enchants, how far the tracked one is, and the tip
- `Tab.lua`: the page in the auction house
- `Tracker.lua`: the tracking window and the trade chat button
- `Trade.lua`: the panel beside the trade window
- `Menu.lua`: the settings and startup
