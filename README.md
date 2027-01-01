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

## Edit Mode

Open `/of` and choose **Edit Mode**, or type `/of edit` out of combat. Drag the labelled previews of the Snack Bar, Buff Back notifications, World Buffs notifications and Enchants tracker. Only loaded modules appear. You can position the tracker without tracking an enchant.

Use the grid and centre lines to align previews. Turn snapping off for free placement. Coordinates appear while you drag. Right-click a preview to reset that element, or use **Reset all** to start from the defaults.

**Save** applies the changes. Saving also locks a new Snack Bar in place and enables its buttons, even if you keep the default position. **Cancel**, Escape and entering combat discard unsaved changes, including resets. The Enchants tracker position belongs to the current character. The other three positions apply across characters. The settings window and diagnostics panel still move by dragging them directly.

While editing, Buff Back skips both toasts and sounds. World Buffs still plays enabled sounds. Neither module replays missed toasts when you close the editor.

## Auction purchases

Check the price shown before buying. If the addon has no scan price to compare against, or the price is at least 1.5 times the last scan, the first click asks you to confirm. Press again to buy. A different listing, quantity or price requires a fresh confirmation.

When you buy through Auctionator or the game's auction window, Olsen Forever can count tracked purchases as incoming mail. This covers commodity orders with an unambiguous confirmation and individual non-stacking buyouts when the game exposes the item, price and matching auction ID. Ordinary bids do not count. If the details are missing, orders overlap or the auction house closes before the reply, check your mailbox before buying more.

**Wait** on a commodity button shows the remaining time on another order. A price request can hold the button for up to eight seconds. A submitted order normally clears when the result arrives. If confirmations overlap, the addon waits two minutes from the last ambiguous confirmation. Checking mail updates your counts but does not end this wait.

Consumables and Enchants share one purchase at a time. If the auction house closes or gives no answer for eight seconds after submission, **Check mail** means the outcome is uncertain. Check your mailbox before trying again. The addon never retries a purchase on its own.

The same item is blocked for up to two minutes in this UI session. A late bid receipt with the exact auction ID can confirm it. If you have already visited the mailbox, the inbox handles ownership to avoid double counting. Commodity receipts have no order ID, so other commodity purchases also wait for a response or the two-minute limit. A late anonymous response alone never adds items to your mail count. If the auction house shows an error during a bid, the offer is dropped at once so you can buy another. A bid that was refused but still goes through within the two minutes, with the same auction ID, is counted like a late receipt. Reloading clears temporary guards.

Whether an item sells as a commodity or one auction at a time comes from the auction house's own item data, or from its stack size while that has not loaded. Price searches wait until one of them is known. Where the game reports incomplete commodity results, the addon waits for enough listings to cover the order or for a complete result before offering a smaller amount.

Purchases, quotes, mail and bag changes are handled the moment the game reports them. The pages draw on the next frame, once for a burst of changes. Search results the addon did not ask for, such as Auctionator's or the game's own, no longer refresh the pages. A Buy click that lands before an item's new price is drawn, or before a bag, mail or purchase change is drawn, buys nothing. The page shows the new price at once, and the next press buys what is shown.

## Diagnostics

The recorder keeps warnings and errors by default. It also records every login and reload, with how long each addon in the suite takes to load and start. Since 1.15.0 every module is instrumented: the shared auction engine and mailbox, Consumables, Enchants, Snack Bar, Buff Back and World Buffs. The **EditMode** filter covers opening, resetting and closing the editor. Choose **All** to include individual moves under each module. The **BagButtons** filter covers buttons on the bag window: finding the window, layout, refreshes and protected button changes held back by combat. **Mage** covers the Comprehend Scroll button and **Enchanter** the disenchant mode, including each cast and its result. Each module README lists what it records. The mailbox, filtered as **Mail**, records opening and closing it, inbox scans, items taken into the bags, purchases it expects and items still on their way, with item IDs only. Since 1.19.0 it skips mails without items and counts only items waiting in the mail, counted as `MailsSkipped` and `ItemCounts`. Lua exceptions still go to the game's error handler and BugGrabber. The recorder does not intercept chat or automatically upload data.

The diagnostics controls and commands are available only in **Dev mode**. Open `/of` and turn it on in General. Without Dev mode the recorder runs in regular mode: warnings, errors and startup times only.

With Dev mode on, a small **diagnostics panel** stays on screen, including after a reload. Drag it anywhere. It remembers where it is, and **-** folds it to its title bar. The Diagnostics section in `/of` has the same controls, with **Status** in place of Save & reload and the status line:

- **Logging level**: off, error, warning, info, debug or trace. Debug adds actions, item IDs and refresh triggers. **Trace** also records every timed step, with trace, span and parent IDs.
- **Module filter**: **All**, or tick any set of modules. Clearing every module returns to All. Leave it on All to follow work between modules. Warnings and errors are recorded whatever the filter.
- **Profiling**: while on, collects call counts, timings, API counters and the game's own addon CPU figures. It stays on through reloads, with one run per session, until you turn it off. After each login or reload with profiling on, it also notes for ten seconds which addons had slow frames, to show what makes the first seconds in the world lag.
- **Save & reload** writes everything to disk. The game saves addon data only on a reload or logout, so this is how a capture reaches the analyser.
- **Clear history** asks before removing all diagnostic history, startup records included, and stopping the current run.
- A status table shows this session, its events, profiling time, and two counts against their limits. **Profiling runs** counts individual performance recordings. **Recorded sessions** counts saved sessions, each of which can contain several runs. The bar forecasts the history after reload, accounting for both the ten-session and 20,000-event limits. Older retained events are dim, this session is bright. Green turns yellow at 60% and dark orange-red at 80%. The grey striped section on the left shows events that will drop at reload. Its stripes are cut off at the box edges, so the pattern looks as if it carries on outside the box. It stays at least four pixels wide and overlaps the oldest fill when space runs out. The centered label gives the retained percentage and exact drop count. Settings-only sessions without a profiling run leave history unchanged.

Every change to the recording settings is logged, whatever the level: Dev mode, logging level, module filter, profiling start and stop, and clearing. Each Dev mode session also records the level and filter it starts with. A session holding only settings changes is not saved, so toggling settings never pushes out a capture.

| Command (Dev mode) | Effect |
|---|---|
| `/of diagnostics` | Show recording status |
| `/of log trace` | Set the logging level: off, error, warning, info, debug or trace |
| `/of profile start` | Turn profiling on. `/of profile stop` turns it off |
| `/of diagnostics clear` | Ask to clear all sessions |

For a detailed capture, set the level to trace, choose the modules, turn on profiling, then reproduce the action and press **Save & reload**. For lower overhead when comparing timings, profile at warning level, without tracing. A run locks the level and filter until profiling is turned off. A page refresh on a timer traces as one Tick; its parts are still profiled.

The level, filter and profiling switch persist while Dev mode stays on. Turning off Dev mode returns to regular mode: it stops profiling, resets the filter and restores warning level. A login or reload without Dev mode always starts in regular mode. A run cut by a reload while profiling is still on is saved as Continued, and the next session starts a new one. A logout or crash is otherwise saved as Interrupted. Only completed steps within a single run count towards its totals. Unsaved data can be lost on a crash.

The account's `SavedVariables/OlsenForever.lua` stores up to ten nonempty sessions, 20,000 recent events and five runs across those sessions in `OlsenForeverDiagnosticsDB`. Startup records are kept apart, for the last ten logins and reloads, so a quiet reload never pushes out a useful recording. A long recording can overwrite the start of a trace. If the recorder fails, it warns once and stops collecting. Reload or logout still attempts to save completed profiles and retained events. The file also holds normal settings. Keep it private. To read a saved capture, add counters or instrument a module, see [DEVELOPMENT.md](DEVELOPMENT.md).

## Experimental modules

These modules are available from source and excluded from WowUp release ZIPs. In `/of`, they appear together under **Experimental** at the bottom of the sidebar, even when disabled. The section appears only when at least one experimental module is installed. Choose **Enable anyway** to turn one on, then reload. Cancel leaves it off.

- [Mage](OlsenForeverMage/README.md) adds a Comprehend Scroll button to the bag window: each click deciphers the next scroll you can read.
- [Enchanter](OlsenForeverEnchanter/README.md) is for enchanters: a disenchant mode on the bag window that dims what you can't disenchant, and disenchants a bright item on click.

## Install

In WowUp, choose **WoW Forever → Get Addons → Install from URL** and paste the repository URL once a release is available.

```text
https://github.com/nicolaiolsen/OlsenForever
```

Use the repository URL for updates. A direct ZIP link only installs once. Install Auctionator separately for Consumables and Enchants.

For manual installation, extract the `-forever.zip` asset from the [latest release](https://github.com/nicolaiolsen/OlsenForever/releases/latest) into `_forever_/Interface/AddOns`. The addon folders should sit side by side. Restart WoW and open `/of`.

### Development

How the recorder is read and fed, the tests, releases and adding a module are in [DEVELOPMENT.md](DEVELOPMENT.md).

If you installed an earlier version from source, remove the old `OlsenForeverGear` folder from `_forever_\Interface\AddOns` before starting 1.24.0. Copying the new folders over the old ones leaves that incompatible module installed. Keep your SavedVariables.

Clone somewhere outside the game, copy the `OlsenForever*` folders into `_forever_\Interface\AddOns`, and restart the game:

```
git clone https://github.com/nicolaiolsen/OlsenForever.git
```

## Main addon files

- `Sounds.lua`: the alert sounds and the dropdown for choosing one
- `Widgets.lua`: the rows and controls settings pages are made of, and the price buttons
- `BagButtons.lua`: buttons modules put on the bag window of atrocityEssentials (or EllesmereUI), in three groups. It hooks into the bag addon and changes nothing in it
- `EditMode.lua`: preview frames, dragging, alignment guides and saving positions
- `Media/Spinner.tga`: the ring a price button turns while a price comes in or a purchase runs. White, so it takes the accent colour
- `Window.lua`: the window, tabs, on/off switches and minimap icon
- `Mail.lua`: the items the modules buy, and how many wait in the mailbox
- `Auction.lua`: buying from the auction house, one module at a time
- `ExternalPurchases.lua`: recognising confirmed purchases made outside the suite
- `AuctionTab.lua`, `AuctionTab.xml`: the Olsen Forever tab in the auction house. A module adds a page to it with `OlsenForever.AddAuctionPage`
- `GuideArrow.lua`: a button on the RestedXP window of atrocityEssentials that shows or hides the waypoint arrow, and the words under it on right-click. It hooks into both addons and changes neither
