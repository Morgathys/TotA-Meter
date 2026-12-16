<p align="center">
  <img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/buffs-icon.png" width="72" alt="Buff Monitoring icon">
</p>

<h1 align="center">TotA Meter DLC - Buff Monitoring</h1>

<p align="center"><b>Never fight without your buffs again.</b><br>
Buff timers right above your combat bar and a single tab for every blessing, long buff, food and potion, for <b>Shroud of the Avatar</b>.</p>

---

Ever pulled a boss and realised Enlightenment had faded, your Devotional blessing ran out yesterday, or you missed the window to cast Aetheric Feedback after that big critical? **Buff Monitoring watches all of it for you.** Thin strips on your combat bar tell you which skill buffs are running and which need recasting. A tab on the TotA Meter HUD keeps your long buffs together, and a warning comes before any of them runs out.

Version 1.4.1 · slug `tota-buffs` · minimum Lua API 56 · an extension of [TotA Meter](../tota-meter/README.md) (1.4.3 or later), free and open source.

## Hotbar strips: your skill buffs at a glance

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/buffs-hotbar.png" width="900" alt="Buff strips above the combat bar">

A thin strip sits over each combat-deck slot whose skill puts a buff on you, and shows its state without a look at the buff bar:

- **Green** while the buff runs, emptying as the time runs down.
- **Orange** in its last 5 seconds: recast now.
- **Red** when it's missing, and **flashing** in combat, so you can't miss it.
- **Flashing magenta and white** when a **trigger window** opens: Aetheric Feedback after a spell critical, Riposte after a parry, Answering Blow after a block, Opportunity Strike after a dodge, Fortify Defenses after a critical you take. The strip drains over the window and stops as soon as you cast. The window follows your specialization, as the Oracle set it.
- **Songs** too: bard songs count down even though the game gives them no timer.
- **Click a strip** to switch it off for a skill you use only when needed (Sprint...); click its faint line to switch it back on.
- **Out of combat mode** (Z), the strips hide along with the game's combat bar.

Behind the strips is a library of **65 skill rules** checked against the game: which effect to time, which skills are long buffs rather than combat buffs, and which have a trigger window.

## The Buff tab: every long buff in one place

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/buffs-panel.png" width="360" align="right" alt="The Buff Monitoring panel">

Hover the hourglass tab on the right of the TotA Meter HUD; click it to keep the panel open.

- **Blessings in their own places**: Devotional (2), Attunement shrines (2), Adventure (2), Castle Atos and Dungeon, each with its own icon. An empty place keeps its icon, so you can see what's missing. Shorter parts, like Castle Atos' 1-day critical hit reduction, have their own timer.
- **Long skill buffs and other blessings**: Enlightenment, Immolation, Celestial Blessing, a charged Air's Embrace, appear the moment you cast them.
- **Food and potions**: added when you eat or drink one.
- **The tab warns you**: its border turns **orange** when a buff you follow has 5 minutes or less left, and **flashes red** once one has worn off. A chat line warns earlier, and you still get it for a buff that ran out while you were logged off.
- **Your list, your rules**: untick a buff to stop its warnings, **x** to remove it until you take it again.
- **Tidy**: fold any list by its heading (a folded heading shows how many buffs it holds). The panel scrolls past the height you choose, so it never runs under your chat window.

<br clear="right">

## Settings: make it yours

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/buffs-settings.png" width="360" align="right" alt="Buff Monitoring settings">

Open them with the panel's **gear**.

- **Strips** on or off.
- **Size**: **1** a dot, **2** a short strip, **3** a full strip over each slot.
- **Placement**: the strips line up with the game's combat bar on their own. If you move the bar, tick **Alignment guide** and move them with **< > ^ v**, or put them back with **Reset**.
- **Panel height**: how tall the lists get before they scroll (160 to 1000).
- **Warnings**: a chat message before a buff ends and when it wears off, and a spoken warning in the game's English voice if you want one.

<br clear="right">

## Install

1. Install [TotA Meter](../tota-meter/README.md) 1.4.3 or later first: Buff Monitoring does nothing on its own.
2. Download the latest `tota-buffs-<version>.zip` from [Releases](https://github.com/Morgathys/TotA-Meter/releases), and unzip it into your Lua folder (type `/lua path` in game to find it). You should have `<Lua folder>/tota-buffs/manifest.json`; the folder must be named `tota-buffs`, or the game won't load it.
3. Type `/lua reload`, then switch **TotA Meter DLC - Buff Monitoring** ON in the Add-on Manager (a new add-on starts switched off).

## Commands

- `/totabuffs` lists the buffs on you and where the add-on puts them, with their effects and times.
- `/totabuffs hotbar` shows or hides the hotbar strips.
- `/totabuffs deck` shows, for each combat slot, the skill, its rule, and the buff and time the add-on finds for it.
- `/totabuffs trace` logs for 60 s every critical, dodge, parry and block the add-on receives, and the windows they open.
- `/totabuffs where` prints the strips' place and size (as a share of the screen, so it fits any resolution).
- `/totabuffs reset` forgets every followed buff (the hotbar settings stay).

## How it works

- **Strips**: a strip shows over a slot whose skill is locked there or is the only one assigned to it. Each skill shows in one place only. A **Hotbar** skill gets a strip and stays out of the panel. A **Long buffs** skill (a charged Air's Embrace, Douse...) appears in the panel and never gets a strip, even when it's on your combat bar. A buff with a strong short part and a weaker longer part is timed by the longer part, unless its rule names the effect to time. A skill missing from `rules.json` gets a strip once the add-on has seen it give you a buff shorter than 10 minutes; longer ones go to the panel.
- **Trigger windows**: Riposte, Answering Blow and Opportunity Strike last from 2 s at specialization 0 to 4.5 s at 100, and Aetheric Feedback from 4 to 6.5 s. Fortify Defenses is always 2 s. A specialization only counts when it's one the Oracle gave you. A trigger skill never shows red.
- **Times** come from the game's buff list: the add-on reads the time left in two places and keeps the shorter (`/totabuffs` shows both). Songs, which the game gives no time left for, are counted from when they appear. A song recast before it ends keeps its old countdown.
