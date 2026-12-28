# Snack Bar

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A small WoW Forever addon with two buttons: the best food and the best drink in your bags.

- **Left-click or right-click** eats or drinks whatever restores the most that you can use now. Conjured wins ties. The same button then ignores clicks for half a second, so clicking fast does not use up two.
- **Shift+left-click (mages)** casts your highest Conjure Food or Conjure Water.
- **Shift+right-click** lists all the food or drink the button may use, best first. Pick one and it stays on the button, marked with a line along the top, until you run out. The top row, "Pick the best one", goes back to choosing by itself. Picks are saved per character, and the list stays closed in combat.
- Only plain food and drink is picked: the "Use:" text may say what it restores and that you must stay seated, and nothing more. So buff food and alcohol are never picked.
- Nothing refreshes in combat. It updates once when the fight ends.

Open the Olsen Forever window or type `/snackbar` for icon size, spacing, direction and position lock.
The buttons only work while the position is locked.

## Files

- `Picker.lua`: finds the food and drink, chooses the best, and holds the plain food texts
- `Core.lua`: the buttons, layout, moving and events
- `List.lua`: the list for choosing the food or drink yourself
- `Menu.lua`: the settings page
