# Olsen Forever: Mage

Experimental. Off by default. Open `/of`, choose **Mage** under **Experimental**, click **Enable anyway** and then **Reload to apply**. Loads on every character but only does something on a mage.

## Comprehend Scroll

A button on the bag window, in group 1: on the bag-slot row, right under **Sort**. Each click casts Comprehend Scroll on the next scroll in your bags, from the first bag and slot on. One scroll per click, nothing automatic.

- A scroll is an item whose tooltip says "Requires Comprehension (n)". Scrolls your rank is too low for (the game shows that line in red) are skipped and not counted.
- The number on the button is how many scrolls you can read. Hover it to see which scroll is next, or how many you carry that need a higher Comprehension rank, and which rank.
- The button is always there once you know Comprehend Scroll. With nothing you can read it is grey and a click does nothing.
- In combat the button turns grey and does nothing. It works again as combat ends.
- With **Show bag slots** off in atrocityEssentials' bag settings, the button sits outside the window's top left corner instead. With EllesmereUI's bags it is always there.

Scrolls are recognised from a list of known scroll IDs, or by a name starting with "Scroll: " (English client). What rank a scroll asks for is read from its tooltip once per item. Your rank comes from the skill list; if the skill list doesn't show Comprehension, the game's red line decides instead.

Opening the bags never scans them. Shortly after a bag changes, open or closed, only that bag is read again. All bags are read at login, at a reload and when you swap a bag. A click first checks the one slot the button aims at. Only if the scroll has moved there without the game saying so are all bags read again, once.

## Diagnostics

Filter **Mage**. `Scan` times reading the changed bags. `BagsRescanned` and `BagsReused` count bags read and kept, and `FallbackScans` counts full reads after a click found its scroll gone. `TooltipReads` should stay at 0 once each scroll has been seen; `NeedCacheHits` counts the items answered from memory. `TargetChecks`, `TargetHits` and `TargetMisses` count the one-slot checks on click. `ItemLoadRequests` counts items whose data was still loading and was asked for. A click records `CastPressed` (info) with the scroll's item ID, or `NoScroll` or `SpellUnknown` (debug). The cast then records `CastSucceeded`, `CastFailed` or `CastInterrupted` (info), with the same item ID. Only item IDs and counts are recorded, never names or tooltip text. The button itself records under **BagButtons**.

## Files

- `Mage.lua`: finding the next scroll and the bag button
- `Menu.lua`: the Mage page in `/of`
