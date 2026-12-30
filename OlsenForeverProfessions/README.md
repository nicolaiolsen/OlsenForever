# Professions

**Experimental.** Available from source only and off by default. Some features may be incomplete. Open `/of`, switch on **Professions**, choose **Enable anyway**, then click **Reload to apply**.

The default batch completion sound is **BigWigs: Ready Check**. If that sound is unavailable, Map Ping plays instead.

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A guide window that levels Blacksmithing and Engineering from 1 to 225, and Tailoring and Enchanting from 150 to 225. It follows Wowhead's "Easiest" guides for WoW Forever, except where noted below. The menu at the top picks the profession, with your own first.

1 to 150 and 150 to 225 are separate guides. The second starts by itself at 150, with its own step 0. It needs the Expert rank, and so character level 20.

- **Each guide starts with step 0: buy its materials**, enough for 9 in 10 players. You can also start with what you have. What you bought for one profession is not counted for the other. With the auction house open, one button goes through the list, one purchase per click. It never pays more than the price it showed, asks twice when a price is 1.5 times your last Auctionator scan, and lets you skip a material.
- What you bought is remembered while it waits in the mailbox, so it is not bought twice.
- **One button crafts** the number the current step needs on average. If the bags allow fewer, it makes those. It shows how long that takes, and fills up as a progress bar while it runs. A ping tells you when the batch is over, also with the window closed; the settings have a switch and other sounds. When you can't craft, the button says why.
- Skill, step and materials are read from the game, so it can be picked up at any point.
- **Each step shows what it crafts**: the item's icon, and its name on a bar that fills as you get through the step.
- It makes parts and tools a step needs first (Coarse Grinding Stones, bolts of cloth, enchanting rods).
- **A macro does the same from your action bar**: "Get the macro" in the settings puts it on the cursor. Each press crafts what the guide wants next, also with the window closed, and its icon shows what that is. It never buys anything.
- **Enchants are cast one at a time**, over and over on a cheap piece from a vendor. The macro also answers the game's question whether to replace the last enchant, so it takes one press each. With the button in the window you answer it yourself. The ping comes when the step ends or something is missing, not after each enchant.
- It sends you to the lowest trainer who teaches what you need, since the higher ones turn you away while your skill is low.
- **At a trainer**, one button learns the next rank and the guide's recipes that you can learn now, and nothing else.
- **At a vendor**, one button buys what you are still missing there. In Orgrimmar, Shimra sells the flux, dye and hammer for Blacksmithing and Engineering, Sumi the plans for Orcish War Leggings, Borya the thread and dye for Tailoring, and Ollanus the gear to enchant.
- Plain rods don't stack, so the auction button can't buy them. It tells you to.
- **An arrow leads to the next stop**: auction house, mailbox, vendor, trainer or smithy, with the distance, in a straight line. It hides when you can craft where you are, and when the guide window is closed. Drag it to move it. Right-click closes it until the next stop, and **Map pin** brings it back. It uses RestedXP's arrow image if that addon is installed, else the game's own. For Alliance only the trainers of Blacksmithing and Engineering are known, so it does not see the other two.
- **When a step is short of materials**, the window and one chat message say what is missing. At the auction house the button then buys what the rest of the profession lacks.
- Engineering makes Silver Contacts up to 125 and Sandpaper only from 135 to 140, because Sandpaper's trainer may want skill 125. Wowhead starts it at 123.
- At Blacksmithing 129 to 140 it uses Patterned Bronze Bracers, which are cheaper than Wowhead's Bronze Warhammers. A setting switches back.
- Blacksmithing 210 to 225 uses Orcish War Leggings, so it can all be done in Orgrimmar.
- Tailoring starts with Crimson Silk Vests instead of recipes that need elementals. You craft beside Josef Gregorian in Undercity, and from 205 beside Daryl Stack in Tarren Mill: no trainer in Orgrimmar teaches Expert.
- Enchanting uses Soul Dust to 180, where Wowhead uses the dearer Greater Astral Essence. You enchant beside Hgarth in Sun Rock Retreat, Stonetalon.

Type `/fpg` to open it. The settings are in the Olsen Forever window (`/of`).

## Diagnostics

While Olsen Forever's tracing or profiling is on, this module records timings for event handling, window refreshes and their parts, shop plans, the macro update, and craft and buy presses. It counts frequent reads and paints, and notes events such as a started craft, a finished step 0 or a shortage, with only counts, step numbers and item IDs.

A craft batch ends as Ended when it finishes or is interrupted, NotStarted if no craft began, Replaced when a new press starts another batch (usual for enchanting), or StoppedAtTarget once the step is reached.

## Files

- `Guide.lua`: the steps, recipes and places, and the sums. New steps or professions go here
- `Craft.lua`: reads the game's state and crafts
- `Stock.lua`: the shopping list and what a step is short of
- `Auction.lua`: passes the list to the main addon, which buys from the auction house
- `Shop.lua`: buying from trainers and vendors
- `Arrow.lua`: the arrow
- `Route.lua`: when step 0 ends, where to go next, and the shortage message
- `Window.lua`: the guide window
- `Macro.lua`: the macro for the action bar and the two hidden buttons it clicks
- `Menu.lua`: the settings page, startup and events
