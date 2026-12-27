# Olsen Forever: Consumables

A tab in the auction house, next to Auctionator's, with the consumables for your class and level. Each item has its own buy button, and **Buy all** goes down the list.

- **Now** (left) has the best version of each item for your level. The buttons at the top choose what is on the right:
  - **Coming up**: what unlocks in the rest of your bracket (30-39, 40-49, ...). Levels that bring nothing new are left out.
  - **Luxury**: expensive or short-lived extras you can use now, such as Dragonbreath Chili, Greater Arcane Elixir or flasks, and what the auction house never seems to have. Those that suit your build come first.
  - **Other**: the best version for your level of everything that is not recommended for you, such as Elixir of Minor Force for a priest. What your class cannot use is left out.
- The **settings page** (`/of`, Consumables) holds your choices, kept per character:
  - **Focus**: Attack power or Spell power for a paladin, shaman or druid, Ranged or Melee for a hunter, Frost or Fire for a mage. What a focus drops moves to Other.
  - **On your list** and **Other**: click a type to move it to the other side. All its versions move along, and each focus has its own list. Luxuries can't be moved.
  - **Reset lists** and **Reset amounts** bring back the defaults.
- **Amounts** are worked out for you: enough until the next version takes over, counted from your level and experience, at most a full stack. What is in your bags and in the mail is subtracted. Buffs count for half of the hours played, the rest being towns and travel. The hours per level are in `Items.lua` (`ns.HOURS`), from section 13 of `consumables-progression.md`. At 60 it keeps 5 of each.
- Long lists scroll with the mouse wheel.
- The button on a row shows what the missing amount costs and buys it in one click. It is gone when you have enough. Items in your bags and in the mail both count; the number is yellow while some wait in the mail. A skipped item is grey.
- **Buy all** buys the next missing item from the top. The game wants a click for each purchase, so keep pressing. **Skip** makes it leave an item out until you open the auction house again.
- Prices are looked up one after another when the tab opens, from the top.
- The - and + on a row set your own amount, up to a full stack. At 0 the item is off. In Luxury they change how many one click buys, starting at 1.
- **Buy all** leaves Luxury and Other alone. Those are bought with the button on the row.
- If a price is 1.5 times your last Auctionator scan or more, its text is yellow and the button wants a second click.
- Wizard oils do not stack, so they are bought one per click.
- Weapon stones follow the weapon you hold: sharpening stones for blades and axes, weightstones for the rest.
- A priest who knows Divine Spirit gets no Spirit elixirs, as they do not stack.

Lists: all nine classes. Amounts and settings are kept per character. Needs Auctionator.

## Files

- `Items.lua`: the items, which replaces which, and what is recommended for each class and focus. New items go here, and new chains into `ns.ORDER` too
- `Plan.lua`: what to have now, what comes up, Luxury, Other, and how much to buy
- `Tab.lua`, `Tab.xml`: the tab in the auction house
- `Menu.lua`: the settings page with the focus and your lists, startup, and handing the tab to Auctionator

The buying itself is in the main addon (`Auction.lua`, `Mail.lua`).
