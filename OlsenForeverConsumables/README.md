# Olsen Forever: Consumables

Off by default on new installs. Open `/of`, turn on **Consumables** and click **Reload to apply**.

A page in the auction house, under the **Olsen Forever** tab, with the consumables for your class and level. Each item has its own buy button, and **Buy all** goes down the list.

- **Now** (left) has the best version of each item for your level. The buttons at the top choose what is on the right:
  - **Coming up**: what the next 4 levels unlock, then the levels after those summed up per bracket: how many items, and about what they cost by your last scan. Hover over a bracket to see the items, or click it to unfold them and buy them one by one.
  - **Endgame**: the expensive items from level 50 up, such as flasks, Elemental Sharpening Stone or Elixir of the Grizzly. Those that suit your build come first, and the ones above your level show it in front. They are never put in Now unless you pick them.
  - **Other**: the best version for your level of everything that is not recommended for you, such as Elixir of Minor Force for a priest or Dragonbreath Chili. What your class cannot use is left out.
- **Now** takes the best rank for your level that your Auctionator scans have seen for sale, whatever it costs. Endgame ranks show up in Coming up with the word endgame, are not in the bracket's cost, and one click buys 1.
- **Choosing a rank**: right-click a row for a menu with all ranks, their levels and last scanned prices. Hover over one for its full tooltip. Your pick replaces the best one, and Buy all buys it, until you choose "Best one for sale" again. The row says Highest, or Chosen in yellow while a pick is active. Better ranks stay in Coming up, marked "not picked". A pick above your level is used once you reach it.
- The **settings page** (`/of`, Consumables) holds your choices, kept per character:
  - **Focus**: Attack power or Spell power for a paladin, shaman or druid, Ranged or Melee for a hunter, Frost or Fire for a mage. What a focus drops moves to Other.
  - **On your list**: a switch for each type, grouped into food, elixirs, weapon and potions. On puts it in Now and Coming up with all its versions, off leaves it in Other. Each focus has its own list. Types with only endgame items have no switch. The **?** lists all ranks of a type with their levels and prices.
  - **Reset lists** (with your picked ranks) and **Reset amounts** bring back the defaults.
- **Amounts** cover up to 3 hours of play by default, capped at one stack or the amount needed until the next upgrade. Adjust **Buy for at most** per character in settings. What is in your bags and in the mail is subtracted. Buffs count for half of the hours played, the rest being towns and travel. The hours per level are in `Items.lua` (`ns.HOURS`), from section 13 of `consumables-progression.md`.
- Long lists scroll with the mouse wheel.
- Each row shows the full name, how many you have of how many, and two buttons. The left one buys everything missing in one click, with the price of all of it, and is gone when you have enough. Items in your bags and in the mail both count; the number is yellow while some wait in the mail. A skipped item is grey.
- **Buy all** buys the next missing item under Now, from the top. Everything on the right side is bought only with the buttons on its row. The game wants a click for each purchase, so keep pressing. **Skip** makes it leave an item out until you open the auction house again.
- Prices are looked up one after another when the page opens, from the top.
- **Buy 1** on a row buys a single extra one, also when you have enough, and shows the price of one.
- **Change amounts** shows a - and + on each row, and **Lock amounts** hides them again. They set your own amount, up to a full stack. At 0 the item is off. In Endgame they change how many one click buys, starting at 1.
- If a price is 1.5 times your last Auctionator scan or more, it is yellow and the button wants a second click.
- Wizard oils do not stack, so they are bought one per click.
- Weapon stones follow the weapons you hold: sharpening stones for blades and axes, weightstones for the rest. With two weapons of the same kind you get twice the amount. A blade and a mace get one row of each. Elemental Sharpening Stone suits both kinds, so if you pick it, it stays one row for both weapons. Shields and held-in-off-hand items do not count.
- Shadow Oil and Frost Oil count each weapon you hold too. Wizard and mana oils are for the main hand only.
- A priest who knows Divine Spirit gets no Spirit elixirs, as they do not stack.

Lists: all nine classes. Amounts and settings are kept per character. Needs Auctionator.

**Check mail** means a submitted purchase is still uncertain. Check your inbox before retrying. See the [shared purchase rules](../README.md#auction-purchases) for the temporary retry guard.

## Diagnostics

The [shared diagnostics](../README.md) time visible refreshes by view and split them into planning, auction updates and rendering. Debug events identify the trigger, such as a timer, view selection or auction event. A Buy click covers the button press and immediate refresh. Check the linked Auction events for the actual purchase outcome.

The profiler counts refresh triggers, selection passes, item count calls and hidden Coming up rows added to the pricing list while viewing Endgame or Other. A hidden row can share an item with a visible row or have a cached price. Auction counts attempts separately from API calls that returned. Neither proves the server accepted a request.

## Files

- `Items.lua`: the items, which replaces which, and what is recommended for each class and focus. New items go here, and new chains into `ns.ORDER` too
- `Plan.lua`: what to have now, which rank to use, what comes up, Endgame, Other, and how much to buy
- `Tab.lua`: the page in the auction house
- `Menu.lua`: the settings page with the focus and your lists, startup, and adding the page to the Olsen Forever tab

The buying itself is in the main addon (`Auction.lua`, `Mail.lua`).
