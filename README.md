# Olsen Forever

Small addons for WoW Forever, with one shared settings window. This repo sits on the game's AddOns folder and ignores every other addon in it.

- `OlsenForever`: the main addon. It holds the settings window (`/of`, `/olsen` or the minimap icon), the controls and sounds the modules share, and the third-party libraries. The modules don't load without it.
- [`OlsenForeverBuffBack`](OlsenForeverBuffBack/README.md): shows who buffed you, with a button for each buff you can give back (`/fbb`)
- [`OlsenForeverConsumables`](OlsenForeverConsumables/README.md): a page in the auction house that buys the consumables for your class and level, one per click
- [`OlsenForeverEnchants`](OlsenForeverEnchants/README.md): buys the materials for a weapon enchant, then helps you trade them and your weapon to the enchanter
- [`OlsenForeverGear`](OlsenForeverGear/README.md): a page in the auction house that finds better armor for levels 10-49, with a buy button for each piece
- [`OlsenForeverProfessions`](OlsenForeverProfessions/README.md): a step-by-step leveling guide for Blacksmithing, Engineering, Tailoring and Enchanting with a craft button (`/fpg`)
- [`OlsenForeverSnackBar`](OlsenForeverSnackBar/README.md): the best food and drink in your bags as two buttons (`/snackbar`)
- [`OlsenForeverWorldBuffs`](OlsenForeverWorldBuffs/README.md): sound and toast for world buffs and Well Fed (`/fwb`)

On a new install, only the main addon and minimap icon start enabled. Open `/of`, switch on the modules you want and click **Reload to apply**. Module switches apply to all characters. Updates keep existing choices.

Under **General**, **Guide arrow button** adds a button to the atrocityEssentials RestedXP window. It starts off on new installs and stays on for existing users until switched off. Reload to apply. This setting controls only the extra button.

## Install

Clone somewhere outside the game, copy the `OlsenForever*` folders into `_forever_\Interface\AddOns`, and restart the game:

```
git clone https://github.com/nicolaiolsen/OlsenForever.git
```

To work in the AddOns folder itself, copy the hidden `.git` folder, `.gitignore` and this file there too.

## Adding a module

Make a folder whose name starts with `OlsenForever`; Git picks it up by itself. Its `.toc` needs:

```
## Dependencies: OlsenForever
## DefaultState: disabled
## X-OlsenForever-Module: Name of the tab
```

and its code calls `OlsenForever.RegisterModule` while loading. `OlsenForeverSnackBar/Menu.lua` is a short example. A module with a window of its own can use the same controls through `OlsenForever.UI`.

## Main addon files

- `Sounds.lua`: the alert sounds and the dropdown for choosing one
- `Widgets.lua`: the rows and controls settings pages are made of
- `Window.lua`: the window, tabs, on/off switches and minimap icon
- `Mail.lua`: the items the modules buy, and how many wait in the mailbox
- `Auction.lua`: buying from the auction house, one module at a time
- `AuctionTab.lua`, `AuctionTab.xml`: the Olsen Forever tab in the auction house. A module adds a page to it with `OlsenForever.AddAuctionPage`
- `GuideArrow.lua`: a button on the RestedXP window of atrocityEssentials that shows or hides the waypoint arrow, and the words under it on right-click. It hooks into both addons and changes neither
