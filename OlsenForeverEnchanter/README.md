# Olsen Forever: Enchanter

For enchanters. Experimental. Off by default. Open `/of`, choose **Enchanter** under **Experimental**, click **Enable anyway** and then **Reload to apply**. A new addon folder needs a game restart the first time.

## Disenchant mode

A button on atrocityEssentials' bag window, in group 1: on the bag-slot row under **Sort**, left of the Mage's Comprehend Scroll button. It shows once you know Disenchant.

- Click it to turn the mode on. The button gets a gold border, and everything you can't disenchant dims, empty slots too. The window's own search and its dimming of locked items still apply.
- Hover a bright item: its tooltip gets "Left-click: Disenchant". A left click disenchants it. One cast per click, nothing automatic. Just before the cast it checks that the same item is still in that slot, free, not in an equipment set, with nothing on the cursor and no modifier held; otherwise the click does nothing. It never casts on another item.
- Bright means an uncommon, rare or epic weapon or armour piece. Cosmetic armour, items in an equipment set, items the game says can't be disenchanted, and items the window itself dims (a search, a locked item) stay dim. An item still loading stays dim until it has loaded.
- Hold Shift, Ctrl or Alt to use the item's own clicks, such as linking or splitting. Right-click does nothing on a bright item. Dimmed items keep their normal clicks.
- The mode ends when you click the button again, as combat starts, when you close the bags, or if you lose the spell. It never turns itself back on. In combat the button is grey and does nothing.
- With EllesmereUI's bags there is no button; they have a mode of their own.

## Diagnostics

Filter **Enchanter**. `Toggle` times turning the mode on or off; `ModeOn` and `ModeOff` record it, the second with the reason: 1 click, 2 combat, 3 bags closed, 4 spell lost, 5 the window or a part of it missing. A click records `CastPressed` with the item ID and opens a `Cast` step, which ends as `Succeeded`, `Failed` or `Interrupted` with a `CastSucceeded`, `CastFailed` or `CastInterrupted` event, as `Replaced` by another press, or as `NoAnswer` after 10 seconds. Only Disenchant casts that followed a press of the mode are recorded. `TargetChecks`, `TargetHits` and `TargetMisses` count the checks before each click; a miss does nothing. `PaintHooks` and `SlotsDimmed` count slots painted and dimmed, `Classifications`, `CacheHits` and `TooltipReads` the items looked at for the first time, answered from memory, or read, `SetChecks` the equipment-set checks, `ItemLoadRequests` items asked for while loading, `Repaints` the window redrawn once they arrive, `SlotsHooked` slot buttons hooked, `OverlayShows` the cast button placed over a slot and `ModifierHides` it taken away for a held modifier. `HookPointMissing` warns once if an atrocityEssentials update renamed what the mode needs. Only item IDs, reasons and counts are recorded. The mode records under **Enchanter**; the button's place on the window and its refreshes record under **BagButtons**.

## Files

- `Disenchant.lua`: the mode, which items count, dimming and the cast button
- `Menu.lua`: the Enchanter page in `/of`
