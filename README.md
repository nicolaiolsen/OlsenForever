# Forever Snack Bar

A small WoW Forever addon with two buttons: the best food and the best drink in your bags.

- **Left-click** eats or drinks whatever restores the most that you can use now. Conjured wins ties.
- **Right-click (mages)** casts your highest Conjure Food or Conjure Water.
- Buff food is never picked.
- Nothing refreshes in combat. It updates once when the fight ends.

Click the minimap button or type `/snackbar` for icon size, spacing, direction and position lock.
The buttons only work while the position is locked.

## Install

Clone into the AddOns folder. The folder must be called `ForeverSnackBar`:

```
cd "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns"
git clone https://github.com/nicolaiolsen/ForeverSnackBar.git
```

Restart the game afterwards.

## Files

- `Picker.lua`: chooses the food and drink, and holds the "never use" list
- `Core.lua`: the buttons, layout, moving and events
- `Options.lua`: the settings window
- `Libs`: third-party libraries for the minimap button
