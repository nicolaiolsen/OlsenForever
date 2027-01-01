# Olsen Forever: development

Notes for working on the suite. Players need only the [README](README.md).

## Diagnostics internals

The player-facing controls and commands are in the [README](README.md#diagnostics). This is how the recorder is read and fed.

### Reading a recording

From the AddOns source folder in Windows PowerShell, run the [offline analyser](Tools/Diagnostics/Analyze.ps1) with the path to the saved file. It reads data without running Lua. The tool stays outside the release ZIP.

```powershell
$capture = '..\..\WTF\Account\YOUR_ACCOUNT\SavedVariables\OlsenForever.lua'
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Tools\Diagnostics\Analyze.ps1 -Path $capture
```

Each report starts with the retained logins and reloads: whether it was a login or a reload, the time to `PLAYER_LOGIN` and to the first `PLAYER_ENTERING_WORLD`, and the suite's total load and startup time. A table per module follows for the selected session, or the latest recorded one. **Files** runs from the module's first file to its `ADDON_LOADED`, which includes its saved variables. **Startup** is its `PLAYER_LOGIN` work. A dash means its login code started but never finished, usually because of a Lua error. Core's file time includes reading `OlsenForever.lua`, which holds the diagnostic history, so it grows with the history and drops after a clear. The times to login and world also include other addons and the game, so compare them only between sessions of the same kind. The first login after starting the game is usually slower than a reload.

**First 10 s** covers the first ten seconds after `PLAYER_ENTERING_WORLD`, recorded only when profiling is on at that login or reload and the game's addon profiler is on. The column shows the frames over 50 ms for the whole game and for all addons together. For the selected session a table follows: the frames over 5, 10, 50, 100 and 500 ms and 1 s in those ten seconds for the whole game, all addons, each Olsen Forever addon, and the ten other addons with the most slow frames. "rose to" means the addon's worst frame since the game started counting came in the window. "earlier" means it came before: the game keeps that figure across reloads, so it is usually from an earlier reload or the first login. A timeline then gives the frames over 10, 50 and 100 ms for each second. The recorder reads every loaded addon once at the start and once at the end, and the two totals once a second. It saves the time spent reading. **Cut** means a reload, logout or the end of profiling came first; what was read is kept. **Off** or **Unavailable** means the game's profiler could not be read. Addons whose names hold characters the saved format cannot, such as `!BugGrabber`, are left out and counted. As elsewhere, the game charges time to the addon whose frame received the event, and the table names addons, not their functions.

By default the report shows the latest session and its latest run. Add `-Session 12 -Run 2` to select a previous profile or `-Session 12 -Trace 42` for one ordered trace. The session start is UTC. Event times are milliseconds from the first Olsen Forever file loading. The report ends with the recording settings changes in the session. A span ID identifies a step or request within a session. Zero means no recorded identifier. The game may omit request IDs, so a response matched to the pending request is evidence of how the addon handled it. An unmatched event alone cannot establish that a previous request succeeded.

**Total** includes nested steps. **Self** excludes timed synchronous children. **Slow** counts steps taking at least 5 ms. The report ranks local work separately from **AuctionWait**. A matched request ends at the arrival of the event that resolves it. The event duration measures local handling, and Notify measures the listeners. A multi-step purchase includes intermediate steps before the final response. Waits can also end on a timeout or cancellation. Avoid adding nested totals together. These measurements include recorder overhead and measure elapsed time. The GetTime fallback can report zero for work inside a single frame.

While a run is active, the recorder also reads the game's own addon profiler, `C_AddOnProfiler`, if it is on. Nothing is read between runs. A run under way at a login or reload also reads every loaded addon for the first ten seconds in the world, as described above. At the start and stop it reads each loaded Olsen Forever addon's slow-frame counts and peak, plus the totals for all addons and the whole game. Once a second it samples their recent CPU per frame and finds the busiest other addons. The report's **WoW profiler** section shows the mean and maximum CPU per frame in ms, the frames over 5, 10, 50 and 100 ms during the run, and whether the peak since login rose during it. It then lists the five busiest other addons. Their mean counts the seconds they were not among the busiest as zero, so it is a lower bound. If the game's profiler is off or missing, the run records only Olsen Forever's own figures and says so. The game charges CPU to the addon whose frame received the event. Auction events arrive at the core, so the auction pages' work in Consumables and Enchants counts under `OlsenForever`. Use Olsen Forever's own figures to see which module did the work.

Auction counts each event it receives as `EventsReceived`. Results that cannot change its state reach no listener and count as `NotificationsSkipped`. Further results in the same frame, before any page has drawn, count as `NotificationsMerged`. Everything else counts as `Notifications`. At trace level the first two also record `NotificationSkipped` and `NotificationMerged`. Notify times the listeners queuing their work. The pages draw on the next frame, timed under their own Refresh. Each page counts `RefreshesQueued` for the first notification before a redraw, `RefreshesBatched` for each one that joins it, and `Redraws` for each redraw. Enchants counts its lighter redraws as `PriceRedraws`. `OutdatedClicks` and the debug event `DisplayOutdated` mark a Buy click refused because the page had not yet drawn that item's new price, or a bag, mail or purchase change that refuses every Buy click until the next redraw.

Unanswered submissions record `UncertainOnTimeout` or `UncertainOnReset`. An exact late auction ID records `LateBidConfirmed`. An error during a bid records `AuctionErrorDuringBid`, with the game's error code as its value, and drops the offer at once. A success with the same auction ID within two minutes then records `LateBidAfterError` and is credited once, as a late receipt is. A success without an auction ID during that time records `AmbiguousBidSuccess` and credits nothing. Each possible refused bid blocks a retry for up to two minutes from the first ambiguous receipt, even if no new bid is active. An exact receipt resolves only its own bid. After a mailbox visit the inbox handles the count. Auction ID zero follows a commodity purchase and never counts as a bid. The auction house decides whether an item is sold one auction at a time, remembered per item; `StackingSingleItem`, with the item ID, marks a stacking item sold that way. An anonymous commodity success during the wait records `PossibleLateCommoditySuccess`.

Auction attempts are counted before calling the game API and returns after the call completes. Only a separate confirmation indicates success. At debug level, the analyser compares auction IDs from unmatched bid confirmations with earlier attempts in the same session. A candidate is a lead to investigate. It never changes ownership or triggers a purchase. The game follows a commodity purchase with a completion event that has no auction ID. It is recorded as `PurchaseCompletedWithoutID`, not as an unmatched bid.

### Checking purchases and rank changes

Record Auction, Consumables and Mail together. Use Trace with profiling on. For a purchase, follow the click into `AuctionWait.Purchase`. A `MissingPriceConfirmation` means the addon needs another click before submitting the order. The quote and confirmation calls returning still leave the outcome unknown. Look for the success event and a single `Mail.PurchaseExpected` for the item.

For an external purchase, follow the `ExternalPurchase` span for a commodity or `ExternalBid` for an individual buyout. Look for `ExternalPurchaseMatched` and check that the next refresh subtracts the incoming quantity. `ExternalPurchaseIgnored` marks an order left for mailbox reconciliation. `ExternalPurchaseTimeout` means the eight-second window had elapsed when the addon checked the order. There is no polling timer.

`QuoteReplaced` means an outside request displaced our unconfirmed commodity quote. If two submitted orders overlap, `AmbiguousCommodity` ends our purchase without crediting it. Check the mailbox for purchases the addon could not verify. A caller using a function reference saved before the hooks loaded can bypass observation entirely.

In Consumables, `RankFallback` marks a change after an empty live result. `RanksExhausted` means no eligible alternative remains. Compare selection passes and search attempts against the number of rank changes. A delayed or partial result must leave the current rank in place. Check that temporary choices survive page switches and reset on auction house close (`TemporaryOverridesCleared`). Use a recording that includes login to check `PreferenceMigration` on upgrade.

### Instrumenting a module

Use `local D = OlsenForever.Diagnostics`. Pass fixed module and operation names made of letters, digits and underscores. Warnings and errors are recorded whatever the module filter, so they need no special case. Reserve the module suffix `Wait` for the recorder. Never pass player data, messages or raw event arguments.

- Every module starts its first file with `if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end` and wraps its `PLAYER_LOGIN` work in `local started = D.Startup("SnackBar")` and `D.Ready("SnackBar", started)`. Call Ready before every return. The module name is the folder name without `OlsenForever`. These record once per session, outside the log level and filter.
- Use `local step = D.Begin("Consumables", "Plan")` and `D.Finish(step, "Done")` for synchronous work. Close steps in reverse order on every exit. Keep them within one callback. A disabled recorder returns nil, which Finish accepts.
- A page that refreshes on a timer wraps the refresh in `D.Begin("Consumables", "Tick", nil, "tick")` and `D.Finish(tick)`, as Enchants and Consumables do. Its tree is then traced once, not twice a second, and its parts are still profiled. Name the outcome of a normal step `Done`.
- Use `D.Count("Consumables", "SelectionPasses")` for frequent calls. Use `D.Event("debug", "Auction", "SearchAttempt", request, itemID)` for a specific event with an optional numeric value.
- Store the async step with the pending operation. Use `D.Begin("Auction", "Purchase", nil, true)` to stay on the click's trace. For a price queue use `D.Begin("Auction", "Search", nil, "request")`. Each search starts a separate trace linked to the step that triggered it. The analyser shows that link when the parent is available.
- Start a response handler with `D.Begin("Auction", event, nil, "response")`. When the handler resolves the request, finish the request inside that handler and pass it to `D.Finish(response, "Done", request)`. Use nil for an unmatched response.
- When a request is known at entry, pass it as the third argument to Begin. If the match is discovered later, earlier events cannot be relabelled. Pass the known request explicitly to events and child steps, or defer those steps until the response is finished and use the finished response as their parent.

### Tests

Run each `Tools/Diagnostics/*Test.lua` file in a fresh Lua 5.1 interpreter from the AddOns folder. The tests use mocks in place of the game. Each returns a line of text on success and raises an error on failure. `ConsumablesVisitTest` covers rank fallback, visit changes and migration. `ReloadWindowTest` covers the first ten seconds in the world with a mocked game profiler. `ExternalPurchasesTest` exercises the purchase hooks with the shared auction and mail code.

## Releases

The core and stable modules ship together. All modules share a version, including experimental ones. For a change to any addon, bump `## Version` in `OlsenForever/OlsenForever.toc` and sync every module from the repository root. Use a patch for fixes, a minor version for new features and a major version for breaking changes.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .github/release.ps1 -Sync
```

Run the same command without `-Sync` to validate and build a ZIP in the system temporary directory. Use `-OutputDirectory` with a fresh directory for a repeat build. Only tracked files under the addon folders are packaged.

After pushing to `main`, open **Actions → Release Olsen Forever → Run workflow**, select `main` and enter player-facing release notes. The workflow checks that the versions match and exceed all previous `vX.Y.Z` tags, then publishes `OlsenForever-X.Y.Z-forever.zip` under `vX.Y.Z`. Pushing alone does not publish an update.

## Adding a movable element

Register the element once with `OlsenForever.RegisterMover(spec)`. Give it a stable `id` and a short player-facing `label`. The core owns the editor and handles dragging, alignment, clamping, resets and cancellation. The module owns its saved position and the conversion to its existing coordinate system.

- `layout(frame, defaults)` sets the preview size and anchors it to UIParent. Use the default position when requested and the current position otherwise. Leave saved settings unchanged.
- `preview(frame)` can add sample text and icons. Keep these inert. Opening the editor must never cast, consume an item, send a chat message or start a notification timer.
- `save(left, top, reset)` receives the preview's top left corner in UI units from the bottom left of UIParent. Apply a reset using the module's defaults. Preserve the existing account or character scope.
- `active(on, saved)` can temporarily suppress a live element while its preview is visible. On close, `saved` is true only for Save, even when the element stayed in place. Handle cancellation on combat entry without moving protected frames.

To check a new element, open the editor with the live element hidden. Drag, cancel and reopen. Repeat with Save, then reload. Check the right-click reset and combat interruption. The EditMode filter records opening, resetting and closing the editor. A completed drag records MoverChanged with value 0 under the owning module. A reset records 1 only when it moves the preview. Only EditModeSaved confirms that changes were applied. Never trace individual mouse movements.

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

## Adding a bag button

Register the button once while loading or at login with `OlsenForever.BagButtons.Register(spec)`, described at the top of `OlsenForever/BagButtons.lua`. `OlsenForeverMage/Mage.lua` is the example.

- `id`: a fixed name of letters, digits and underscores. `module`: the owner, for diagnostics.
- `group`: 1 on the bag-slot row under Sort, growing left; 2 in the header after the view, bag and keyring icons, growing right; 3 outside the top left corner, growing down. Within a group, lower `order` comes first. What doesn't fit goes on at the end of group 3, as does group 1 while the bag-slot row is hidden. With EllesmereUI's bags everything is in group 3.
- `update(b, reason)` sets the state with `b:SetShown`, `b:SetEnabled`, `b:SetIcon`, `b:SetCount` and, for secure buttons, `b:SetAttributes`. It runs when the window opens, after `b:Refresh()` on the next frame, and just before each click on a secure button, with `reason` "click" so the module can look again. Call `b:Refresh()` after bag or spell changes; it does nothing while the window is closed.
- `secure = true` puts a protected `SecureActionButtonTemplate` over the icon, parented to UIParent. It hides as combat starts, and attributes set in combat apply when it ends. Other buttons take `onClick(b, mouse)`.
- `tooltip(tip, b)` adds lines to GameTooltip.
- `b:SetLit(on)` draws a gold border, for a mode that is on. `combatLocked = true` greys an ordinary button in combat and ignores its clicks there. `onHide(b)` runs when the bag window closes. `OlsenForever.BagButtons.Host()` returns 1 and atrocityEssentials' Bags module, 2 for EllesmereUI, or nil, so a module can hook the window itself. `OlsenForeverEnchanter/Disenchant.lua` is the example.

Nothing is cast, bought or used without the player's click. To check a new button, open the bags, click it, toggle the bag-slot row in atrocityEssentials' settings, move the window, and enter and leave combat with the bags open.

The **BagButtons** filter records `Attach`, `Refresh` and `Layout` steps. `HostAttached` gives the window found (1 atrocityEssentials, 2 EllesmereUI), `NoHost` says none was, `Overflow` counts buttons moved to group 3, and `HookPointMissing` warns once when an update removed a part the layout needs. Counters: `Layouts`, `RefreshesQueued`, `RefreshesBatched`, `RefreshSkips` (window closed), `SecureApplies`, `SecureQueued` (held back by combat), `CombatHides`, `PreClicks`, `OverlayHovers` (the mouse reached a secure button) and `CellHovers` (it reached the icon under one instead). A refresh runs on the next frame, so it is traced as a `tick`.
