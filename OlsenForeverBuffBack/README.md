# ForeverBuffBack

A small WoW Forever addon that shows who just buffed you, with one click to buff them back and one to thank them.

- A toast shows the player's name and their buff for 5 seconds. A thin bar shows the time left. It waits while your mouse is on it.
- Left-click the toast to cast your buff on them. Low-level players get a rank that works on them. The toast then stays for another 5 seconds, so you can thank them too. Once you have done both, it closes.
- The button on the right does `/thank` at them. Right-click dismisses the toast.
- If you buffed them in the last 2 minutes, your buff's icon is greyed out with a green check. Clicking still works. Buffs you cast in combat don't count.
- The same toast appears after a completed trade.
- Your old target is given back after each click.
- Counts buffs from other players that last at least 5 minutes, refreshes included.
- Works out of combat only. Buffs you get during a fight are not shown afterwards.

Click the minimap button or type `/fbb` for the settings: the buff to give back (saved per character), time on screen, sound, party and raid members, trades, the timer bar, a test button and moving the toasts.

## Install

Clone into the AddOns folder. The folder must be called `ForeverBuffBack`:

```
cd "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns"
git clone https://github.com/nicolaiolsen/ForeverBuffBack.git
```

Restart the game afterwards.

## Files

- `Spells.lua`: the buffs each class can give, and the macros behind the buttons
- `Toast.lua`: the toasts
- `Detect.lua`: notices new buffs and trades, and remembers who you buffed
- `Menu.lua`: settings, minimap button and startup
- `Libs`: third-party libraries for the minimap button
