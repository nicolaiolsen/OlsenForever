# Snack Bar

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A small WoW Forever addon with two buttons: the best food and the best drink in your bags.

- **Left-click** eats or drinks whatever restores the most that you can use now. Conjured wins ties.
- **Right-click (mages)** casts your highest Conjure Food or Conjure Water.
- Only plain food and drink is picked: the "Use:" text may say what it restores and that you must stay seated, and nothing more. So buff food and alcohol are never picked.
- Nothing refreshes in combat. It updates once when the fight ends.

Open the Olsen Forever window or type `/snackbar` for icon size, spacing, direction and position lock.
The buttons only work while the position is locked.

## Files

- `Picker.lua`: chooses the food and drink, and holds the plain food texts
- `Core.lua`: the buttons, layout, moving and events
- `Menu.lua`: the settings page
