<p align="center">
  <img src="https://github.com/Morgathys/TotA-Meter/blob/main/tota-bosses/icon.png?raw=true" width="72" alt="Bosses count icon">
</p>

<h1 align="center">TotA Meter DLC · Bosses count</h1>

<p align="center"><b>Every boss. Every kill. Every respawn.</b><br>
Your boss-hunting journal for <b>Shroud of the Avatar</b>, as a tab of <a href="../tota-meter/README.md">TotA Meter</a>.</p>

---

How many Torc'Dawls before that Silver Trophy? Is Baern'Dawl back up yet? Which coffer is next on T'eRKGL? **Bosses count keeps track of all of it for you.** It lists the **82 bosses** that give trophies or coffers, counts your kills from the game's own achievement counters and from your fights, and shows a respawn timer for the bosses you farm.

Version 1.3.5 · slug `tota-bosses` · minimum Lua API 25 · needs TotA Meter 1.4.3 or later · free and open source.

## Your boss kills at a glance

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/bosses-list.png" width="320" align="right" alt="The Boss kills panel">

A gold skull tab sits on the right of the TotA Meter HUD, just after Buff Monitoring's hourglass. **Hover it** and your boss list slides open beside the HUD; **click it** to keep it open.

- **Thin lines, all bosses.** One line per boss, built for a long list: name, respawn timer and kill count, with alternating shades so your eye never slips a row. The list scrolls.
- **The big picture** in the header: your total boss kills and how many of the 82 bosses you have taken down.
- **Respawn timers** right before the count. After a kill the timer counts down in orange, then turns green **up** when the boss should be back. No more guessing, no more running in too early.
- **Counts you can trust.** Where the game keeps a kill counter, that is the number you see. A kill the game has not recorded yet shows as **+1** (for example `80+2`) until its counter catches up.
- **Everything on hover**: where the boss is found, what it rewards, where its count comes from, your next trophy and next coffer, its respawn time and the date of your last kill.

<br clear="right">

## Trophies and coffers, step by step

Bosses count knows the reward ladder, so you always know what the next kill brings:

- **Trophies** at the **1st**, **10th** and **100th** kill (Trophy, Silver Trophy, Gold Trophy).
- **Coffers**, on the bosses that have them, at the **5th**, **10th**, **25th**, **50th** and **100th** kill.

Hover a boss and the next step on each ladder is right there. Hover a setting for a short explanation of it.

## Settings: make the list yours

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/bosses-settings.png" width="320" align="right" alt="The Boss kills settings">

Click the **gear** at the top right of the panel; its gold frame shows the settings are open. The options open above the list, and the list shows **every boss** so you can set its timer.

- **Respawn timers by 10 minutes.** Use **−** and **+** around each boss's respawn time to change it in 10-minute steps, from `10m` up to 24 hours, or down to `off`. Torc'Dawl the Broken, Baern'Dawl the Lonely and the four Breach elemental lords start at 10 minutes.
- **− and + buttons on kill counts** to correct a count by hand on bosses the game has no counter for. They stay greyed out where the game keeps the count.
- **Count kills automatically** from your combat chat and dead target, or switch it off and count by hand.
- **Use the game's kill counters** where the achievement journal has one (on by default).
- **Hide bosses never killed**, to keep only your hunting list.
- **Most kills first**, or sort by name.
- **Chat line on each kill**, if you like a little confirmation.

<br clear="right">

## How your kills are counted

- **The game's own counter first.** The achievement journal's boss rows ("X Slain", "X Vanquished", "Coffer of X") all carry the boss's full kill count. Bosses count reads them, so your numbers match the game's, kills from before you installed it included.
- **Kills from your fights.** A boss's death line in your combat chat counts, and so does a boss you or your pet hit that is then dead as your target. The same kill seen both ways counts once, and a boss that kills *you* is not a kill.
- **Good to know:** the game refreshes its achievement counters when you open the **Achievements** window, not on every kill. If a kill slipped past your combat chat, opening that window brings the count up to date, and starts the respawn timer.

## Install

1. Install **TotA Meter** first (1.4.3 or later): see [its guide](../tota-meter/README.md).
2. Download the latest `tota-bosses-<version>.zip` from [Releases](https://github.com/Morgathys/TotA-Meter/releases) and unzip it into your Lua folder, next to `tota-meter` (type `/lua path` in game to find it). You should have `<Lua folder>/tota-bosses/manifest.json`; the folder must be named `tota-bosses`, all lower case, or the game won't load it.
3. Type `/lua reload`, then switch **TotA Meter DLC - Bosses count** ON in the Add-on Manager (a new add-on starts switched off).
4. Hover the skull tab on the HUD. The list fills in over about ten seconds the first time you open it, as the game limits how fast an add-on can build its lines.

## Commands

| Command | What it does |
|---|---|
| `/totabosses` | List your kills in chat |
| `/totabosses set <kills> <boss>` | Set a count by hand, for example `/totabosses set 12 razox` (part of the name is enough when only one boss matches) |
| `/totabosses sync` | Read the game's kill counters now |
| `/totabosses compare` | Check the game's achievement journal against the boss list: missing bosses, coffers that differ, the game's kills against the add-on's own count |
| `/totabosses log` | For 5 minutes, print every death line of your combat chat with the name the add-on reads: handy if a kill is not counted |
| `/totabosses reset yes` | Set every count back to 0 |

## Good to know

- **The boss list** is `bosses.json`: each boss's name, where it is found, whether it gives trophies and coffers, and its default respawn time. It was built from the boss registry (December 2026).
- **Counts, timers and settings are kept per character**, across reloads and relogs.
- **Respawn timers** start from your last kill that the add-on saw. Before a first kill they show `--`; a boss with no respawn time set shows only the `|`.
