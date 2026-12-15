# TotA Meter DLC - Bosses count

An extension of **TotA Meter** for Shroud of the Avatar. It needs TotA Meter 1.4.3 or later and does nothing on its own.

Version 1.3.1 · slug `tota-bosses` · minimum Lua API 25 · requires `tota-meter`.

## Install
Copy the `tota-bosses` folder into your Lua folder next to `tota-meter` (type `/lua path` to find it), `/lua reload`, then switch **TotA Meter DLC - Bosses count** ON in the Add-on Manager (a new add-on starts switched off).

The folder must be named `tota-bosses`, all lower case, or the game won't load it.

## The skull tab
The skull tab sits on the right of the TotA Meter HUD, after Buff Monitoring's hourglass. Hover it to open the list beside the HUD. Click it to keep the list open.

- Each line is a boss that gives trophies or coffers (82 of them): its name, its respawn timer, a `|`, then your kill count. Bosses you never killed are greyed out.
- **Respawn timers** count down from your last kill of that boss (seen in combat chat, as your dead target, or with +): orange while it runs, `up` once the boss should be back, `--` before a first kill. Bosses with no respawn time show only the `|`.
- The list scrolls. Hover a line to see where the boss is found, what it rewards, where the count comes from, the next trophy and coffer step, its respawn time and the date of your last kill.
- The header shows your total kills and how many bosses you have killed.

## How kills are counted
- **The game's own counter first.** The achievement journal's boss rows count every kill: "X Slain (Troll)" (1st kill, Trophy), "X Vanquished (Troll)" (10th and 100th, Silver and Gold) and "Coffer of X (N Kills)". Each row's number is the boss's full kill count. Where the game has such a row, the line shows that number.
- **Kills since the journal last moved.** The journal updates a little after the kill, so a kill seen in your combat chat shows as **+1** (for example `60+1`) until the game's number catches up.
- **Bosses with no row** (a boss you never killed may have none yet) use the add-on's own count. A kill counts when the boss's death line shows in your combat chat, or when a boss you or your pet hit is then dead as your target. The same kill seen both ways counts once, and a boss that kills you is not a kill.

## Settings (gear)
The settings open above the list, and the list then shows every boss with **- and +** around its respawn time: each click is 10 minutes (up to 24 hours; `off` = no timer). Torc'Dawl the Broken, Baern'Dawl the Lonely and the four Breach elemental lords start at 10 minutes.

- **- and + buttons**, to correct a count by hand on bosses the game has no counter for (greyed out where the game counts).
- **Count kills automatically**: switch it off to count only by hand.
- **Use the game's kill counter where it has one** (on by default).
- **Hide bosses never killed**.
- **Most kills first** (otherwise by name).
- **Chat line on each kill**.

## Commands
- `/totabosses` lists your kills.
- `/totabosses set <kills> <boss>` sets a count, for example `/totabosses set 12 razox`. Part of the name is enough when only one boss matches it.
- `/totabosses sync` reads the game's kill counters now.
- `/totabosses compare` checks the game's achievement journal against the boss list: bosses the game has that the list is missing, list bosses with no row in the game, coffers that differ, the game's kills against the add-on's own count, and trophy rows named unlike the others.
- `/totabosses log` prints every death line of your combat chat for 5 minutes, with the name the add-on reads. Use it to check a boss whose kills are not counted.
- `/totabosses reset yes` sets every count back to 0.

## The boss list
The list is `bosses.json`: name, where it is found, and whether it gives trophies and coffers. It was built from the boss registry sheet (December 2026). Counts are kept per character.
