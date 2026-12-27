# Professions

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A guide window that levels Blacksmithing and Engineering from 1 to 150, following Wowhead's "Easiest" guides for WoW Forever.

- **Each profession starts with step 0: buy its materials**, enough for 9 in 10 players. You can also start with what you have. What you bought for one profession is not counted for the other. With the auction house open, one button goes through the list, one purchase per click. It never pays more than the price it showed, asks twice when a price is 1.5 times your last Auctionator scan, and lets you skip a material.
- What you bought is remembered while it waits in the mailbox, so it is not bought twice.
- **One button crafts** the number the current step needs on average. If the bags allow fewer, it makes those. It shows how long that takes, and fills up as a progress bar while it runs. A ping tells you when the batch is over, also with the window closed; the settings have a switch and other sounds. When you can't craft, the button says why.
- Skill, step and materials are read from the game, so it can be picked up at any point.
- **Each step shows what it crafts**: the item's icon, and its name on a bar that fills as you get through the step.
- It makes parts and tools a step needs first (Coarse Grinding Stones, the Arclight Spanner).
- It sends you to the lowest trainer who teaches what you need, since the higher ones turn you away while your skill is low.
- **At a trainer**, one button learns Journeyman and the guide's recipes that you can learn now, and nothing else.
- **At a vendor**, one button buys the flux, dye and hammer you are still missing. Shimra in Orgrimmar sells all of them.
- **An arrow leads to the next stop**: auction house, mailbox, vendor, trainer or smithy, with the distance, in a straight line. It hides when you can craft where you are, and when the guide window is closed. Drag it to move it. Right-click closes it until the next stop, and **Map pin** brings it back. It uses RestedXP's arrow image if that addon is installed, else the game's own. The stops are in Orgrimmar; for Alliance only the trainers are known.
- **When a step is short of materials**, the window and one chat message say what is missing. At the auction house the button then buys what the rest of the profession lacks.
- Engineering makes Silver Contacts up to 125 and Sandpaper only from 135 to 140, because Sandpaper's trainer may want skill 125. Wowhead starts it at 123.
- At Blacksmithing 129 to 140 it uses Patterned Bronze Bracers, which are cheaper than Wowhead's Bronze Warhammers. A setting switches back.

Type `/fpg` to open it. The settings are in the Olsen Forever window (`/of`).

## Files

- `Guide.lua`: the steps, recipes and places, and the sums. New steps or professions go here
- `Craft.lua`: reads the game's state and crafts
- `Stock.lua`: the shopping list, what a step is short of, and what waits in the mail
- `Auction.lua`: buying from the auction house
- `Shop.lua`: buying from trainers and vendors
- `Arrow.lua`: the arrow
- `Route.lua`: when step 0 ends, where to go next, and the shortage message
- `Window.lua`: the guide window
- `Menu.lua`: the settings page, startup and events
