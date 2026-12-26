# ForeverWorldBuffs

A small WoW Forever addon that plays a sound and shows a toast when you gain or refresh a world buff in a capital city, or Well Fed anywhere.

- Tracks Rallying Cry of the Dragonslayer, Warchief's Blessing and Well Fed (from any food that gives it).
- Each buff has its own sound and toast settings, with a test button.
- Buffs you already have when you log in or enter a city don't trigger an alert.
- Sounds shared by other addons through LibSharedMedia (BigWigs, for example) can be picked too.

Click the minimap button or type `/fwb` (or `/ony`) for the settings, including moving the toast.

## Install

Clone into the AddOns folder. The folder must be called `ForeverWorldBuffs`:

```
cd "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns"
git clone https://github.com/nicolaiolsen/ForeverWorldBuffs.git
```

Restart the game afterwards.

## Files

- `ForeverWorldBuffs.lua`: the whole addon. The tracked buffs and cities are listed at the top
- `Libs`: third-party libraries for the minimap button
