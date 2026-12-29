# Olsen Forever

Small addons for WoW Forever, with one shared settings window. This repo sits on the game's AddOns folder and ignores every other addon in it.

- `OlsenForever`: the main addon. It holds the settings window (`/of`, `/olsen` or the minimap icon), the controls and sounds the modules share, and the third-party libraries. The modules don't load without it.
- [`OlsenForeverBuffBack`](OlsenForeverBuffBack/README.md): shows who buffed you, with a button for each buff you can give back (`/fbb`)
- [`OlsenForeverConsumables`](OlsenForeverConsumables/README.md): a page in the auction house that buys the consumables for your class and level, one per click
- [`OlsenForeverEnchants`](OlsenForeverEnchants/README.md): buys the materials for a weapon enchant, then helps you trade them and your weapon to the enchanter
- [`OlsenForeverSnackBar`](OlsenForeverSnackBar/README.md): the best food and drink in your bags as two buttons (`/snackbar`)
- [`OlsenForeverWorldBuffs`](OlsenForeverWorldBuffs/README.md): sound and toast for world buffs and Well Fed (`/fwb`)

On a new install, only the main addon and minimap icon start enabled. Open `/of`, switch on the modules you want and click **Reload to apply**. Module switches apply to all characters. Updates keep existing choices.

Under **General**, **Guide arrow button** adds a button to the atrocityEssentials RestedXP window. It starts off on new installs and stays on for existing users until switched off. Reload to apply. This setting controls only the extra button.

**Dev mode** under General adds a **Reload UI** button to the top of the window. With it on, a window left open at a reload opens again on the same tab. It starts off.

## Experimental modules

These modules are available from source and excluded from WowUp release ZIPs. In `/of`, they appear together under **Experimental** at the bottom of the sidebar, even when disabled. The section appears only when at least one experimental module is installed. Choose **Enable anyway** to turn one on, then reload. Cancel leaves it off.

- [Gear](OlsenForeverGear/README.md) finds armor upgrades for levels 10–49 in the auction house. Requires Auctionator.
- [Professions](OlsenForeverProfessions/README.md) guides crafting and leveling for Blacksmithing, Engineering, Tailoring and Enchanting (`/fpg`).

## Install

In WowUp, choose **WoW Forever → Get Addons → Install from URL** and paste the repository URL once a release is available.

```text
https://github.com/nicolaiolsen/OlsenForever
```

Use the repository URL for updates. A direct ZIP link only installs once. Install Auctionator separately for Consumables and Enchants.

For manual installation, extract the `-forever.zip` asset from the [latest release](https://github.com/nicolaiolsen/OlsenForever/releases/latest) into `_forever_/Interface/AddOns`. The addon folders should sit side by side. Restart WoW and open `/of`.

### Development

Clone somewhere outside the game, copy the `OlsenForever*` folders into `_forever_\Interface\AddOns`, and restart the game:

```
git clone https://github.com/nicolaiolsen/OlsenForever.git
```

## Releases

The core and stable modules ship together. All modules share a version, including experimental ones. For a change to any addon, bump `## Version` in `OlsenForever/OlsenForever.toc` and sync every module from the repository root. Use a patch for fixes, a minor version for new features and a major version for breaking changes.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .github/release.ps1 -Sync
```

Run the same command without `-Sync` to validate and build a ZIP in the system temporary directory. Use `-OutputDirectory` with a fresh directory for a repeat build. Only tracked files under the addon folders are packaged.

After pushing to `main`, open **Actions → Release Olsen Forever → Run workflow**, select `main` and enter player-facing release notes. The workflow checks that the versions match and exceed all previous `vX.Y.Z` tags, then publishes `OlsenForever-X.Y.Z-forever.zip` under `vX.Y.Z`. Pushing alone does not publish an update.

## Adding a module

Make a folder whose name starts with `OlsenForever`; Git picks it up by itself. Its `.toc` needs:

```
## Dependencies: OlsenForever
## DefaultState: disabled
## X-OlsenForever-Module: Name of the tab
## X-OlsenForever-Status: experimental
```

Call `OlsenForever.RegisterModule` while loading. `OlsenForeverSnackBar/Menu.lua` is a short example. A module with a window of its own can use the same controls through `OlsenForever.UI`.

Change the status to `stable` when the module is ready to ship. This includes it in the ZIP, moves it out of the experimental section and removes the confirmation. Packaging rejects missing or invalid statuses.

## Main addon files

- `Sounds.lua`: the alert sounds and the dropdown for choosing one
- `Widgets.lua`: the rows and controls settings pages are made of, and the price buttons
- `Media/Spinner.tga`: the ring a price button turns while a price comes in or a purchase runs. White, so it takes the accent colour
- `Window.lua`: the window, tabs, on/off switches and minimap icon
- `Mail.lua`: the items the modules buy, and how many wait in the mailbox
- `Auction.lua`: buying from the auction house, one module at a time
- `AuctionTab.lua`, `AuctionTab.xml`: the Olsen Forever tab in the auction house. A module adds a page to it with `OlsenForever.AddAuctionPage`
- `GuideArrow.lua`: a button on the RestedXP window of atrocityEssentials that shows or hides the waypoint arrow, and the words under it on right-click. It hooks into both addons and changes neither
