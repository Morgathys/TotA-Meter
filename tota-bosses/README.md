# TotA Meter DLC - Bosses count

An extension of **TotA Meter** for Shroud of the Avatar. It needs TotA Meter 1.4.3 or later and does nothing on its own.

Version 1.1.0 · slug `tota-bosses` · minimum Lua API 25 · requires `tota-meter`.

## Install
Copy the `tota-bosses` folder into your Lua folder next to `tota-meter` (type `/lua path` to find it), `/lua reload`, then switch **TotA Meter DLC - Bosses count** ON in the Add-on Manager (a new add-on starts switched off).

The folder must be named `tota-bosses`, all lower case, or the game won't load it.

## The skull tab
The skull tab sits on the right of the TotA Meter HUD, after Buff Monitoring's hourglass. Hover it to open the list beside the HUD. Click it to keep the list open.

- Each line is a boss that gives trophies or coffers (82 of them), with your kill count. Bosses you never killed are greyed out.
- The list scrolls. Hover a line to see where the boss is found, what it rewards, the game's kill counter, the next trophy and coffer step, and the date of your last kill.
- The header shows your total kills and how many bosses you have killed.

## How kills are counted
- **Combat chat:** the boss's death line in your combat chat counts one kill.
- **Your target:** a boss you or your pet hit that is then dead as your target counts too. This catches a kill whose death line you did not see, like another group's killing blow.

  The same kill seen both ways counts once. A boss that kills you is not a kill.
- **The game's counters:** the achievement journal's trophy and coffer rows are kill counters. Trophies mark the 1st, 10th and 100th kill (Trophy, Silver, Gold), coffers the 5th, 10th, 25th, 50th and 100th. Your count is raised to what they show, and to at least each step you earned. Counts are only ever raised, never lowered.

  The game's coffer counters only started with Build 404 (December 10, 2026), so earlier kills come from this add-on's own count.

## Settings (gear)
- **- and + buttons on each line**, to correct a count by hand.
- **Count kills automatically**: switch it off to count only by hand.
- **Raise counts to the game's kill counters (trophies, coffers)**. With this on and **Count kills automatically** off, counts come from the game only.
- **Hide bosses never killed**.
- **Most kills first** (otherwise by name).
- **Chat line on each kill**.

## Commands
- `/totabosses` lists your kills.
- `/totabosses set <kills> <boss>` sets a count, for example `/totabosses set 12 razox`. Part of the name is enough when only one boss matches it.
- `/totabosses sync` reads the game's kill counters now.
- `/totabosses compare` checks the game's achievement journal against the boss list: bosses the game has that the list is missing, list bosses with no trophy or coffer in the game, rewards that differ, and missing steps.
- `/totabosses log` prints every death line of your combat chat for 5 minutes, with the name the add-on reads. Use it to check a boss whose kills are not counted.
- `/totabosses reset yes` sets every count back to 0.

## The boss list
The list is `bosses.json`: name, where it is found, and whether it gives trophies and coffers. It was built from the boss registry sheet (December 2026). Counts are kept per character.
