# TotA Meter DLC - Buff Monitoring

An extension of **TotA Meter** for Shroud of the Avatar. It needs TotA Meter 1.4.3 or later and does nothing on its own.

Version 1.4.1 · slug `tota-buffs` · minimum Lua API 56 · requires `tota-meter`.

## Install
Copy the `tota-buffs` folder into your Lua folder next to `tota-meter` (type `/lua path` to find it), `/lua reload`, then switch **TotA Meter DLC - Buff Monitoring** ON in the Add-on Manager.

## Hotbar strips
A thin strip sits above each combat-deck slot whose rune puts a buff on you (a rune locked in the slot, or the only rune assigned to it):
- **green** while the buff runs; the fill is the time left,
- **orange** in its last 5 seconds,
- **red** when it is missing: flashing in combat, dark red otherwise.

**Click a strip** to switch it off for that skill (for a buff you only use when needed, like Sprint): a faint grey line stays in its place, and clicking that line switches it back on. Hover a strip to see its skill.

Slots without a buff rune show nothing.

**Skill rules** (`rules.json`, built from the skill sheet): each skill that gives a timed buff is shown in one place only. **Hotbar**: a strip over its slot, never in the panel. **Long buffs** (a charged Air's Embrace, Douse...): in the panel under Long skill buffs, never a strip, even when the skill is on your combat bar. A buff with a strong short part and a weaker longer part is timed by the longer one, unless its rule names the effect to time. A skill missing from the rules gets a strip once the add-on has seen it give you a buff shorter than 10 minutes (longer ones go to the panel).

**Trigger windows**: a skill whose bonus needs something to happen first (Aetheric Feedback after a spell critical, Answering Blow after a block) makes its strip **flash bright magenta and white** when it happens, draining over the window: cast it now. The window shows even while the skill's buff runs, and ends as soon as you cast it. The window grows with your level in that school's specialization, when it is one the Oracle gave you (otherwise it stays at its shortest): Riposte, Answering Blow and Opportunity Strike 2 s at specialization 0 up to 4.5 s at 100, Aetheric Feedback 4 to 6.5 s; Fortify Defenses is always 2 s. Casting it, or the window running out, ends it. Such a skill never shows red. Triggers: spell critical, weapon critical, critical heal, a critical hit you take, dodge, parry, block (what your combat chat shows).

**Size** (gear): **1** a small dot (colour only), **2** a short strip, **3** the full strip. Each sits centred over its slot.

**Placement:** the strips are built to the game's combat bar, so they only need moving when you move the bar. Tick **Alignment guide** in Settings and move them with **< > ^ v** (10 or 1 unit steps; **Reset** puts them back), or drag the small grip at the frame's top-left corner (unlock the HUD if it is hidden).

## Long buffs: the TotA Meter tab
Hover the hourglass tab on the right of the TotA Meter HUD; click it to keep the panel open.

- **Blessings**, in fixed places: Devotional (2, 5 days), Attunement shrines (2, 3 days), Adventure (2, 3 days), Castle Atos (1: health/focus 3 days, critical hit reduction 1 day), Dungeon "Stack" blessings from The Rise (1: 7 days, 24 hours, 4 hours). The shorter effects of Atos and Dungeon blessings show under their name.
- **Long skill buffs and other blessings**: any skill buff of 10 minutes or more (Enlightenment...), added when you cast it.
- **Food and potions**: added when you eat or drink one.

The **tab's border** turns **orange** when any ticked buff (or a part of one, like Castle Atos' 1-day critical hit reduction) has 5 minutes or less left, and **flashes red** once one has worn off. Unticked buffs never colour it. A chat line also warns earlier for long buffs (a tenth of their length: at least 1 minute, at most 1 hour) and when one wears off, also when that happened while you were logged off.

Click a list's heading (or its arrow) to fold it; a folded heading shows how many buffs it holds. Past a set height the lists scroll: change the height under **Panel** in the settings (gear), from 160 to 1000 (default 420), so the panel stays clear of your chat window.

Untick a buff to stop its warnings. **x** removes a food, potion or skill buff until you take it again, empties a blessing place once it has worn off, and on a blessing still running clears the warning of a part that has worn off.

Times come from the buff bar itself: the add-on reads the time left from two places in the game and keeps the shorter (`/totabuffs` shows both).

## Commands
- `/totabuffs` lists the buffs on you and where the add-on puts them (to check the groups).
- `/totabuffs hotbar` shows or hides the hotbar strips.
- `/totabuffs deck` shows, for each combat slot, the skill, its rule, and the buff and time the add-on finds for it.
- `/totabuffs trace` logs for 60 s every critical, dodge, parry and block the add-on receives, and the windows it opens.
- `/totabuffs where` prints the strips' place and size (as a share of the screen, so it fits any resolution).
- `/totabuffs reset` forgets every followed buff (the hotbar settings stay).
