# Buff Back

Part of [Olsen Forever](../README.md); needs the main `OlsenForever` addon.

A small WoW Forever addon that shows who just buffed you, with one click to buff them back and one to thank them.

- A toast shows the player's name and their buff for 5 seconds. A thin bar shows the time left. It waits while your mouse is on it.
- Left-click the toast to cast your buff on them. Low-level players get a rank that works on them. The toast then stays for another 5 seconds, so you can thank them too. Once you have done both, it closes.
- The button on the right does `/thank` at them. Right-click dismisses the toast.
- It remembers for 2 minutes whether you buffed, thanked or dismissed someone. If they buff you again, what you already did is greyed out with a green check, and still works. There is no toast if you did both, or dismissed them. Letting a toast time out is not dismissing.
- Buffs you cast in combat and a `/thank` you type yourself are not noticed. A reload clears the memory.
- The same toast appears after a completed trade, always with a fresh thank button.
- Your old target is given back after each click.
- Counts buffs from other players that last at least 5 minutes, refreshes included.
- Works out of combat only. Buffs you get during a fight are not shown afterwards.

Open the Olsen Forever window or type `/fbb` for the settings: the buff to give back (saved per character), time on screen, sound, party and raid members, trades, the timer bar, a test button and moving the toasts.

## Files

- `Spells.lua`: the buffs each class can give, and the macros behind the buttons
- `Toast.lua`: the toasts
- `Detect.lua`: notices new buffs and trades, and remembers who you buffed
- `Menu.lua`: the settings page and startup
