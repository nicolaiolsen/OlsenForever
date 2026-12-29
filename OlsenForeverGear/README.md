# Olsen Forever: Gear

**Experimental.** Available from source only and off by default. Some features may be incomplete. Open `/of`, switch on **Gear**, choose **Enable anyway**, then click **Reload to apply**.

A page in the auction house (tab "Olsen Forever", button "Gear") that finds better armor, cloaks, necks and rings for levels 10-49. Needs Auctionator and a recent scan with it.

- **Left:** for each slot, the best buy that beats what you have. Things in your bags or in the mail count as yours. Each row has its own Buy button, and nothing is bought any other way. Right-click a row for a cheaper or better piece, or to leave the slot out.
- **Right:** "Coming up" (the next 4 levels), "Quests & drops" (what you can get without buying) and "Expensive" (above your price limit).
- **Settings** (`/of`, tab "Gear"): the price limit for each bracket, which slots to find gear for, and frost or fire for mages.

Builds: enhancement shaman, feral druid, combat rogue, hunter, shockadin paladin, warrior, frost or fire mage, shadow priest and warlock. The Horde's quests only.

## Files

- `Items.lua`: what is sold, what the suffixes give, and the quest rewards and drops. Made from the lists behind `gear-1-39.md` and `gear-40-49.md`
- `Owned.lua`: what a piece gives, and which pieces you have
- `Plan.lua`: what each stat is worth to a class, and which pieces to suggest
- `Tab.lua`: the page in the auction house
- `Menu.lua`: the settings and startup
