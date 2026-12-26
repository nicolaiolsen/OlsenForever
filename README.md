# Forever Snack Bar

A small WoW Forever addon with two buttons: the best food and the best drink in your bags.

- **Left-click** eats or drinks whatever restores the most that you can use now. Conjured wins ties.
- **Right-click (mages)** casts your highest Conjure Food or Conjure Water.
- Only plain food and drink is picked: the "Use:" text may say what it restores and that you must stay seated, and nothing more. So buff food and alcohol are never picked.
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

- `Picker.lua`: chooses the food and drink, and holds the plain food texts
- `Core.lua`: the buttons, layout, moving and events
- `Options.lua`: the settings window
- `Libs`: third-party libraries for the minimap button
