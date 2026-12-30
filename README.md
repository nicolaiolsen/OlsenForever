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

## Auction purchases

Consumables, Enchants and Gear share one purchase at a time. If the auction house closes or gives no answer for eight seconds after submission, **Check mail** means the outcome is uncertain. Check your mailbox before trying again. The addon never retries a purchase on its own.

The same item is blocked for up to two minutes in this UI session. A late bid receipt with the exact auction ID can confirm it. If you have already visited the mailbox, the inbox handles ownership to avoid double counting. Commodity receipts have no order ID, so other commodity purchases also wait for a response or the two-minute limit. A late anonymous response alone never adds items to your mail count. Reloading clears temporary guards.

Price searches wait for stack information. Where the game reports incomplete commodity results, the addon waits for enough listings to cover the order or for a complete result before offering a smaller amount.

Purchases, quotes, mail and bag changes are handled the moment the game reports them. The pages draw on the next frame, once for a burst of changes. Search results the addon did not ask for, such as Auctionator's or the game's own, no longer refresh the pages. A Buy click that lands before an item's new price is drawn, or before a bag, mail or purchase change is drawn, buys nothing. The page shows the new price at once, and the next press buys what is shown.

## Diagnostics

The recorder keeps warnings and errors by default. It also records every login and reload, with how long each addon in the suite takes to load and start. Since 1.15.0 every module is instrumented: the shared auction engine and mailbox, Consumables, Gear, Enchants, Snack Bar, Buff Back and World Buffs. Each module README lists what it records. The mailbox, filtered as **Mail**, records opening and closing it, inbox scans, items taken into the bags, purchases it expects and items still on their way, with item IDs only. Since 1.19.0 it skips mails without items and counts only items waiting in the mail, counted as `MailsSkipped` and `ItemCounts`. Lua exceptions still go to the game's error handler and BugGrabber. The recorder does not intercept chat or automatically upload data.

The diagnostics controls and commands are available only in **Dev mode**. Open `/of` and turn it on in General. Without Dev mode the recorder runs in regular mode: warnings, errors and startup times only.

With Dev mode on, a small **diagnostics panel** stays on screen, including after a reload. Drag it anywhere. It remembers where it is, and **-** folds it to its title bar. The Diagnostics section in `/of` has the same controls, with **Status** in place of Save & reload and the status line:

- **Logging level**: off, error, warning, info, debug or trace. Debug adds actions, item IDs and refresh triggers. **Trace** also records every timed step, with trace, span and parent IDs.
- **Module filter**: **All**, or tick any set of modules. Clearing every module returns to All. Leave it on All to follow work between modules.
- **Profiling**: while on, collects call counts, timings, API counters and the game's own addon CPU figures. It stays on through reloads, with one run per session, until you turn it off.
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

The account's `SavedVariables/OlsenForever.lua` stores up to ten nonempty sessions, 20,000 recent events and five runs across those sessions in `OlsenForeverDiagnosticsDB`. Startup records are kept apart, for the last ten logins and reloads, so a quiet reload never pushes out a useful recording. A long recording can overwrite the start of a trace. If the recorder fails, it warns once and stops collecting. Reload or logout still attempts to save completed profiles and retained events. The file also holds normal settings. Keep it private.

### Reading a recording

From the AddOns source folder in Windows PowerShell, run the [offline analyser](Tools/Diagnostics/Analyze.ps1) with the path to the saved file. It reads data without running Lua. The tool stays outside the release ZIP.

```powershell
$capture = '..\..\WTF\Account\YOUR_ACCOUNT\SavedVariables\OlsenForever.lua'
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Tools\Diagnostics\Analyze.ps1 -Path $capture
```

Each report starts with the retained logins and reloads: whether it was a login or a reload, the time to `PLAYER_LOGIN` and to the first `PLAYER_ENTERING_WORLD`, and the suite's total load and startup time. A table per module follows for the selected session, or the latest recorded one. **Files** runs from the module's first file to its `ADDON_LOADED`, which includes its saved variables. **Startup** is its `PLAYER_LOGIN` work. A dash means its login code started but never finished, usually because of a Lua error. Core's file time includes reading `OlsenForever.lua`, which holds the diagnostic history, so it grows with the history and drops after a clear. The times to login and world also include other addons and the game, so compare them only between sessions of the same kind. The first login after starting the game is usually slower than a reload.

By default the report shows the latest session and its latest run. Add `-Session 12 -Run 2` to select a previous profile or `-Session 12 -Trace 42` for one ordered trace. The session start is UTC. Event times are milliseconds from the first Olsen Forever file loading. The report ends with the recording settings changes in the session. A span ID identifies a step or request within a session. Zero means no recorded identifier. The game may omit request IDs, so a response matched to the pending request is evidence of how the addon handled it. An unmatched event alone cannot establish that a previous request succeeded.

**Total** includes nested steps. **Self** excludes timed synchronous children. **Slow** counts steps taking at least 5 ms. The report ranks local work separately from **AuctionWait**. A matched request ends at the arrival of the event that resolves it. The event duration measures local handling, and Notify measures the listeners. A multi-step purchase includes intermediate steps before the final response. Waits can also end on a timeout or cancellation. Avoid adding nested totals together. These measurements include recorder overhead and measure elapsed time. The GetTime fallback can report zero for work inside a single frame.

While a run is active, the recorder also reads the game's own addon profiler, `C_AddOnProfiler`, if it is on. Nothing is read between runs. At the start and stop it reads each loaded Olsen Forever addon's slow-frame counts and peak, plus the totals for all addons and the whole game. Once a second it samples their recent CPU per frame and finds the busiest other addons. The report's **WoW profiler** section shows the mean and maximum CPU per frame in ms, the frames over 5, 10, 50 and 100 ms during the run, and whether the peak since login rose during it. It then lists the five busiest other addons. Their mean counts the seconds they were not among the busiest as zero, so it is a lower bound. If the game's profiler is off or missing, the run records only Olsen Forever's own figures and says so. The game charges CPU to the addon whose frame received the event. Auction events arrive at the core, so the auction pages' work in Consumables, Enchants and Gear counts under `OlsenForever`. Use Olsen Forever's own figures to see which module did the work.

Auction counts each event it receives as `EventsReceived`. Results that cannot change its state reach no listener and count as `NotificationsSkipped`. Further results in the same frame, before any page has drawn, count as `NotificationsMerged`. Everything else counts as `Notifications`. At trace level the first two also record `NotificationSkipped` and `NotificationMerged`. Since 1.18.0 Notify mostly times the listeners queuing their work; Gear's mail scan still runs inside it. The pages draw on the next frame, timed under their own Refresh. Each page counts `RefreshesQueued` for the first notification before a redraw, `RefreshesBatched` for each one that joins it, and `Redraws` for each redraw. Enchants counts its lighter redraws as `PriceRedraws`. `OutdatedClicks` and the debug event `DisplayOutdated` mark a Buy click refused because the page had not yet drawn that item's new price, or a bag, mail or purchase change that refuses every Buy click until the next redraw.

Unanswered submissions record `UncertainOnTimeout` or `UncertainOnReset`. An exact late auction ID records `LateBidConfirmed`. An anonymous commodity success during the wait records `PossibleLateCommoditySuccess`.

Auction attempts are counted before calling the game API and returns after the call completes. Only a separate confirmation indicates success. At debug level, the analyser compares auction IDs from unmatched bid confirmations with earlier attempts in the same session. A candidate is a lead to investigate. It never changes ownership or triggers a purchase. The game follows a commodity purchase with a completion event that has no auction ID. It is recorded as `PurchaseCompletedWithoutID`, not as an unmatched bid.

### Instrumenting a module

Use `local D = OlsenForever.Diagnostics`. Pass fixed module and operation names made of letters, digits and underscores. Reserve the module suffix `Wait` for the recorder. Never pass player data, messages or raw event arguments.

- Every module starts its first file with `if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end` and wraps its `PLAYER_LOGIN` work in `local started = D.Startup("SnackBar")` and `D.Ready("SnackBar", started)`. Call Ready before every return. The module name is the folder name without `OlsenForever`. These record once per session, outside the log level and filter.
- Use `local step = D.Begin("Consumables", "Plan")` and `D.Finish(step, "Done")` for synchronous work. Close steps in reverse order on every exit. Keep them within one callback. A disabled recorder returns nil, which Finish accepts.
- Use `D.Count("Consumables", "SelectionPasses")` for frequent calls. Use `D.Event("debug", "Auction", "SearchAttempt", request, itemID)` for a specific event with an optional numeric value.
- Store the async step with the pending operation. Use `D.Begin("Auction", "Purchase", nil, true)` to stay on the click's trace. For a price queue use `D.Begin("Auction", "Search", nil, "request")`. Each search starts a separate trace linked to the step that triggered it. The analyser shows that link when the parent is available.
- Start a response handler with `D.Begin("Auction", event, nil, "response")`. When the handler resolves the request, finish the request inside that handler and pass it to `D.Finish(response, "Done", request)`. Use nil for an unmatched response.
- When a request is known at entry, pass it as the third argument to Begin. If the match is discovered later, earlier events cannot be relabelled. Pass the known request explicitly to events and child steps, or defer those steps until the response is finished and use the finished response as their parent.

## Experimental modules

These modules are available from source and excluded from WowUp release ZIPs. In `/of`, they appear together under **Experimental** at the bottom of the sidebar, even when disabled. The section appears only when at least one experimental module is installed. Choose **Enable anyway** to turn one on, then reload. Cancel leaves it off.

- [Gear](OlsenForeverGear/README.md) finds armor upgrades for levels 10–49 in the auction house. Requires Auctionator.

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
