# Olsen Forever: Enchants

Off by default on new installs. Open `/of`, turn on **Enchants** and click **Reload to apply**.

Helps you get a weapon enchant from another player: Crusader, Fiery Weapon or Spellblasting. Needs Auctionator.

1. **Auction house** (tab "Olsen Forever", button "Enchants"): the enchants on the left, sorted as in the Enchanting window. The selected one is on the right, with a Buy button for each material. "Track" keeps it; buying does that too if you track nothing yet.
2. **Tracking window:** a small window you can drag anywhere. It shows the step you are on, the materials and the tip, until the enchant is done. The steps move on by themselves: when all materials are in your bags, and when a trade with them completes. Click a step to go to it yourself; going back from the last one starts the materials over. "Ask in trade chat" sends "LF [Enchant Weapon - Crusader] in Orgrimmar", one message per click.
3. **First trade** (step 2): a panel beside the trade window puts in the materials in the right amounts when you click it, and ticks off what is in.
4. **Second trade** (step 3): the same panel lists the weapons the enchant fits, worn ones first. Click one to put it in the bottom slot. When it is enchanted and the trade is done, the tracking ends.

- Nothing goes into a trade without a click, and accepting is up to you.
- The suggested tip is 10% of what all the materials cost, in steps of 25s, or 50s above 5g. Addons can't put gold in a trade, so type it in yourself.
- Blood of Heroes (Spellblasting) binds when picked up, so the enchanter has to bring it. It is not in the cost.
- If a worn weapon doesn't go straight into the trade, it is taken off first, and a button to put it back on shows after the trade.
- **Settings** (`/of`, tab "Enchants"): switch the tracking window or the trade panel off, or stop tracking.

**Check mail** means a submitted purchase is still uncertain. Check your inbox before retrying. See the [shared purchase rules](../README.md#auction-purchases) for the temporary retry guard.

## Diagnostics

With tracing or profiling on, Enchants records:

- Steps `Refresh`, `AuctionUpdate`, `Render`, `UpdateTracker`, `UpdateTrade`, `WeaponScan`, `MaterialPanel`, `NextMove` and `TradeCompleted`, and the waits `PutInMaterials` and `PutInWeapon`.
- Counters `BagScans`, `FreeSlotScans`, `ItemCountCalls`, `ItemInfoCalls` and `TradeChannelLookups`, plus events for tracking, steps, trades, item moves and the trade chat button. No player names or chat text are recorded.

## Files

- `Enchants.lua`: the enchants, how far the tracked one is, and the tip
- `Tab.lua`: the page in the auction house
- `Tracker.lua`: the tracking window and the trade chat button
- `Trade.lua`: the panel beside the trade window
- `Menu.lua`: the settings and startup
