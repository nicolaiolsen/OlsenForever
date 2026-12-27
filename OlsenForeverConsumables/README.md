# Olsen Forever: Consumables

A tab in the auction house, next to Auctionator's, with the consumables for your class and level. Each item has its own buy button, and **Buy all** goes down the list.

- **Now** (left) has the best version of each item for your level. **Level 35**, **Level 38** and so on (right) have what comes up in the rest of your bracket (30-39, 40-49, ...). Levels that bring nothing new are left out.
- The button on a row shows what the missing amount costs and buys it in one click. It is gone when you have enough. Items in your bags and in the mail both count; the number is yellow while some wait in the mail. A skipped item is grey.
- **Buy all** buys the next missing item from the top. The game wants a click for each purchase, so keep pressing. **Skip** makes it leave an item out until you open the auction house again.
- Prices are looked up one after another when the tab opens, from the top.
- The - and + on a row change how many of it to keep. At 0 it is off.
- If a price is 1.5 times your last Auctionator scan or more, its text is yellow and the button wants a second click.
- Wizard oils do not stack, so they are bought one per click.
- Weapon stones follow the weapon you hold: sharpening stones for blades and axes, weightstones for the rest.
- Pricey items (such as Elixir of Brute Force or Major Mana Potion) are off until you switch them on in the Olsen Forever window (`/of`). Until then the one before stays on the list. The same goes for items the auction house never seems to have: Mageblood Elixir, Major Troll's Blood Elixir and Brilliant Wizard Oil.
- A priest who knows Divine Spirit gets no Spirit elixirs, as they do not stack.

Lists: Enhancement Shaman, Feral Druid, Retribution Paladin, Mage and Priest. Amounts and settings are kept per character. Needs Auctionator.

## Files

- `Items.lua`: the items, which replaces which, and what each class uses. New items or classes go here
- `Plan.lua`: what to have now, what comes up, and how much is missing
- `Tab.lua`, `Tab.xml`: the tab in the auction house
- `Menu.lua`: the settings page, startup, and handing the tab to Auctionator

The buying itself is in the main addon (`Auction.lua`, `Mail.lua`).
