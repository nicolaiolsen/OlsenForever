# World Buffs

Off by default on new installs. Open `/of`, turn on **World Buffs** and click **Reload to apply**.

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A small WoW Forever addon that shows a toast and optionally plays a sound when you gain or refresh a world buff in a capital city, or Well Fed anywhere.

- Tracks Rallying Cry of the Dragonslayer, Warchief's Blessing and Well Fed (from any food that gives it).
- Each buff has its own sound and toast settings, with a test button.
- All three toasts start enabled. Rallying Cry uses **BigWigs: Flag Taken (PvP)** and Well Fed uses **BigWigs: Info**. If either sound is unavailable, Raid Warning plays instead. Warchief's Blessing starts silent.
- Buffs you already have when you log in or enter a city don't trigger an alert.
- Sounds shared by other addons through LibSharedMedia (BigWigs, for example) can be picked too.

Open the Olsen Forever window or type `/fwb` (or `/ony`) for the settings. Use [Edit Mode](../README.md#edit-mode) to move the notification stack.

## Diagnostics

When Olsen Forever diagnostics are on, World Buffs records timings for city checks, buff scans and toasts, counts of buff and map reads, and events such as entering a city or an alert. An alert includes the fixed ID of the tracked buff.

## Files

- `WorldBuffs.lua`: the whole addon. The tracked buffs and cities are listed at the top
