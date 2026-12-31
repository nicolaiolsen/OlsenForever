# Buff Back

Off by default on new installs. Open `/of`, turn on **Buff Back** and click **Reload to apply**.

The default alert uses **BigWigs: Info**. If that sound is unavailable, Map Ping plays instead.

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A small WoW Forever addon that shows who just buffed you, with a button for each buff you can give back and one to thank them.

- A toast shows the player's name and their buff for 5 seconds. A thin bar shows the time left. It waits while your mouse is on it. The stack keeps its width until all toasts close, so extra buff buttons may appear on the next stack. Edit Mode skips alerts and sounds without replaying them later.
- It has an icon for each 1-hour buff you know: Might, Wisdom and Kings for paladins, Fortitude and Divine Spirit for priests, Mark of the Wild for druids, Arcane Intellect for mages. Click an icon to cast that buff, or the name to cast your default. Warlocks and shamans have no such buff and see only the one they picked.
- An icon turns grey with a green check when you gave that buff, and grey with a red arrow when they already have a higher rank than you would give (greater versions count too). Otherwise it shows the minutes left on what they have. The game only lets the addon look at your target, your group and players with a nameplate; for others the tooltip says it could not check.
- Low-level players get a rank that works on them. The toast then stays for another 5 seconds, so you can thank them too. Once you have done both, it closes.
- The button on the right does `/thank` at them. Right-click dismisses the toast.
- It remembers for 2 minutes whether you buffed, thanked or dismissed someone. If they buff you again, what you already did is greyed out with a green check, and still works. There is no toast if you did both, or dismissed them. Letting a toast time out is not dismissing.
- Buffs you cast in combat and a `/thank` you type yourself are not noticed. A reload clears the memory.
- The same toast appears after a completed trade, always with a fresh thank button.
- Your old target is given back after each click.
- Counts buffs from other players that last at least 5 minutes, refreshes included.
- Works out of combat only. Buffs you get during a fight are not shown afterwards.

Buff Back pauses when you join a raid. It clears open notifications and ignores buffs and trades until you leave the raid and are out of combat. The party setting still applies in a regular party.

Open the Olsen Forever window or type `/fbb` to choose your character's default buff, duration, sound, party notifications, trades and timer bar, or to test a toast. Use [Edit Mode](../README.md#edit-mode) to move the stack.

## Diagnostics

When Olsen Forever diagnostics are on, Buff Back records timings for buff scans and toasts, how long a toast stayed and why it closed, counts of game lookups, and plain events such as a toast shown or a cast refused. At Info level, RaidSuspended and RaidResumed mark when detection stops and restarts. No names, units, classes, levels, spells or buff names of other players are ever recorded.

## Files

- `Spells.lua`: the buffs each class can give, and the macros behind the buttons
- `Toast.lua`: the toasts
- `Detect.lua`: notices new buffs and trades, and remembers who you buffed
- `Menu.lua`: the settings page and startup
