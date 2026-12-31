# Snack Bar

Off by default on new installs. Open `/of`, turn on **Snack Bar** and click **Reload to apply**.

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A small WoW Forever addon with two buttons: the best food and the best drink in your bags.

- **Left-click or right-click** eats or drinks whatever restores the most that you can use now. Conjured wins ties. The same button then ignores clicks for half a second, so clicking fast does not use up two.
- **Shift+left-click (mages)** casts your highest Conjure Food or Conjure Water.
- **Shift+right-click** lists all the food or drink the button may use, best first. Pick one and it stays on the button, marked with a line along the top, until you run out. The top row, "Pick the best one", goes back to choosing by itself. Picks are saved per character, and the list stays closed in combat.
- Only plain food and drink is picked: the "Use:" text may say what it restores and that you must stay seated, and nothing more. So buff food and alcohol are never picked. Food and drink are recognised by the English tooltip text, so this works on English game clients only.
- **Stock up:** a vendor that sells food or drink gets a panel to the right of its window with the best it sells for your level. The first button buys up to the next multiple of 20, the second buys one more stack on top. Nothing is bought until you click. In the dialog of a vendor whose shop this character has opened before, the panel is there before the shop opens, and a click opens the shop and buys. A new innkeeper gets one "Stock up" button that opens the shop. Vendors that sell in lots of 5 round down, so 24 becomes 39, not 40. A row stays hidden while you carry something better, and says so when your level could use better than the vendor has.
- **Sit button:** while you have the Campfire Nearby buff, a third button sits you down with one click. Its slot stays empty without a campfire. It can be turned off in the options.
- **Ctrl+drag** a button onto another slot to swap them, out of combat. The order is saved for all characters. **Grow left or up** in the options starts the bar from the right, or from the bottom when vertical.
- Nothing refreshes in combat. It updates once when the fight ends.

Open the Olsen Forever window or type `/snackbar` for icon size, spacing, direction and the vendor panel.
The bar starts unlocked. Drag it into place and right-click the green cover to lock it and enable the buttons. You can also press **Save** in Edit Mode to accept the current position. Empty food and drink slots show no quantity in the preview. To reposition it later, use [Edit Mode](../README.md#edit-mode).

## Diagnostics

When Olsen Forever diagnostics are on, Snack Bar records timings for bag scans, button updates, the food list, the vendor panel and purchases, counts of bag, tooltip and vendor reads, and events such as load retries, picks and refused purchases. A purchase event includes the amount. No item or vendor IDs or names are recorded.

To keep reads low, tooltip results are remembered per item until you level up, one bag scan is shared by the bar and the vendor panel until the bags change, and the vendor's list is read once and reused until the shop changes or you buy something; every Buy click reads it fresh. Food with a red reputation or skill requirement is checked again on every scan. Amounts for percentage food are still worked out from your current health and mana. The counters `TooltipCacheHits`, `BagScanReuses`, `MerchantReadReuses`, `LayoutSkips` and `AffordRefreshes` show how often each saved a read. Gold changes only refresh which vendor buttons you can afford.

## Files

- `Picker.lua`: finds the food and drink, chooses the best, and holds the plain food texts
- `Core.lua`: the buttons, layout, moving and events
- `List.lua`: the list for choosing the food or drink yourself
- `Stock.lua`: the panel for buying food and drink at vendors
- `Menu.lua`: the settings page
