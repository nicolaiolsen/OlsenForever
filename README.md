# ForeverBuffBack

A small WoW Forever addon that shows who just buffed you, with one click to buff them back and one to thank them.

- A toast shows the player's name and their buff for 5 seconds. It waits while your mouse is on it.
- Left-click the toast to cast your buff on them. Low-level players get a rank that works on them.
- The button on the right does `/thank` at them. Right-click dismisses the toast.
- Your old target is given back after each click.
- Counts buffs from other players that last at least 5 minutes, refreshes included.
- Works out of combat only. Buffs you get during a fight are not shown afterwards.

Click the minimap button or type `/fbb` for the settings: the buff to give back (saved per character), time on screen, sound, party and raid members, a test button and moving the toasts.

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
- `Detect.lua`: notices new buffs and who cast them
- `Menu.lua`: settings, minimap button and startup
- `Libs`: third-party libraries for the minimap button
