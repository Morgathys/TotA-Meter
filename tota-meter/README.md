<p align="center">
  <img src="https://github.com/Morgathys/TotA-Meter/blob/main/tota-meter/icon.png?raw=true" width="72" alt="TotA Meter icon">
</p>

<h1 align="center">TotA Meter</h1>

<p align="center"><b>Know your damage. Track your progress. Share your build.</b><br>
The DPS meter for <b>Shroud of the Avatar</b>, made for <a href="https://tota.149600000.xyz">Tools of the Avatar</a>.</p>

---

Ever wondered whether that new deck really hits harder, how much XP an hour your farming spot is worth, or which skill carries your fights? **TotA Meter answers all of that at a glance.** It sits quietly on your screen, counts only **your** damage and **your pet's**, and turns every fight into clear numbers. When you are ready, it sends your decks and skills to **Tools of the Avatar** in a few clicks.

Version 1.7.1 · slug `tota-meter` · minimum Lua API 25 · free and open source.

## The HUD: everything you need, nothing you don't

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/hud.png" width="320" align="right" alt="The TotA Meter HUD">

A compact panel that lives beside your game, in four tidy sections:

- **The world around you**: season, moon phase, day or night, weather, wind and the time of day, as icons that follow the game clock and the compass. Hover any of them for its name; the wind tells you which way it blows.
- **Your progress**: Adventurer and Producer XP gained since your last reset, each with its **XP per hour**, so you know exactly what a session is worth.
- **Your fight**: DPS (with the "now" value while you fight), your best 5 seconds, critical rate, and your top skills with their share of the damage.
- **Your rewards**: gold gained with **gold per hour**, and the last artifact, Crown of the Obsidians or blueprint you looted, in its colour. Hover it to see your last 20 finds. Only real loot counts: items you take out of a chest or the bank are left out.
- **The gear** at the top right opens the full window. Extensions add their own tabs on the HUD's right side.

<br clear="right">

## Meter: the whole story of your fights

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/meter.png" width="520" alt="The Meter tab">

Every fight adds up until you press **Reset meter**, and DPS is measured over combat time only, so walking between camps never drags your numbers down.

- **Eight headline cards**: DPS, peak DPS (best 5 s), total damage (you and your pet), combat time and fights, critical rate, casts per minute, pet share and missed attacks.
- **Skills and attacks table**: damage, share, highest hit, uses and uses per minute, critical, glancing and ultraslay rates, and an estimate of the **focus each cast costs**.
- **Details**: damage by type, combos, the split between your Combat and Alt decks, your attack speed and crit at the start, and any food or potion active.

## Export: your build on Tools of the Avatar in seconds

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/export.png" width="520" alt="The Export tab">

Planning a build on [Tools of the Avatar](https://tota.149600000.xyz/#deck/) and tired of copying skill levels by hand? Let TotA Meter do it.

- **Decks**: pick your Combat deck and your Alt deck (or press **Use equipped and alternate decks**), then **Make codes**.
- **Deck code** (`TOTA1D:`): both decks with their exact locked and drawn slots.
- **Adventurer XP code** (`TOTA1A:`): every adventurer skill's level, the XP inside it, and your total adventurer XP.
- **Producer XP code** (`TOTA1P:`): the same for your producer skills.
- **Bring them to the site**: open your build in the [Deck Builder](https://tota.149600000.xyz/#deck/), choose **Import** in its **⋯** menu, and paste each code in the box of the same name (click in a code's box in game, **Ctrl+A**, then **Ctrl+C**). Each code replaces only its own part of the build, so paste one, two or all three; your goal levels are kept.
- **Private by design**: no character name in any code, and nothing is sent over the Internet. You copy, you paste, that's it.
- **Or save a file**: *Save tota_export.json* writes everything to your Lua folder; on the site choose Import, then *Use the export file instead*.

## Setup: make it yours

<img src="https://github.com/Morgathys/TotA-Meter/raw/main/docs/images/setup.png" width="520" alt="The Setup tab">

- **Show or hide the HUD**, and pick each line it shows: date and weather, Adventurer XP, Producer XP, DPS, peak DPS, total damage, critical rate, skill share, max hit, uses per minute, loot and gold.
- **Skills listed**: 3, 5 or 8 of your top skills.
- **Position**: drag the HUD by its grip (shown while *Lock Status Movement* is off in the Interface options), or nudge it with the Left / Up / Down / Right buttons, or put it back with **Reset position**.
- **Commands**: every chat command, listed right there.

## Extensions (DLC)

Grow TotA Meter with extensions that plug into the HUD as tabs on its right side: hover a tab to open its panel, click it to keep it open. Its border lights up when the extension wants your attention.

- **Buff Monitoring** (`tota-buffs`): your buffs and their timers.
- **Bosses count** (`tota-bosses`): your boss kills, trophies, coffers and respawn timers.
- **Build Tester** (`tota-tester`): 5-minute runs on the Training Dummy, 31 KPIs, and a code for your build's *Metrics & KPIs* on Tools of the Avatar.

Makers of other add-ons: declare `"dependencies": ["tota-meter"]` and call `TotaMeter.RegisterTab{ id, name, icon, width, build, refresh, badge }` (see the DLC section at the top of `ui.lua`).

## Install

1. Download the latest `tota-meter-<version>.zip` from [Releases](https://github.com/Morgathys/TotA-Meter/releases), and unzip it into your Lua folder (type `/lua path` in game to find it). You should have `<Lua folder>/tota-meter/manifest.json`; the folder must be named `tota-meter`, or the game won't load it.
2. Type `/lua reload`, then switch **TotA Meter** ON in the Add-on Manager.
3. Open the window with the HUD's **gear**, or type `/tota`.

## Commands

| Command | What it does |
|---|---|
| `/tota` | Open or close the window |
| `/tota export` | Open the Export tab |
| `/tota setup` | Open the Setup tab |
| `/tota hud` | Show or hide the HUD |
| `/tota weather` | The weather and wind now, and every condition seen so far |
| `/tota debug` | Check that the meter receives and counts your combat lines |
| `/tota errors` · `errors clear` | List the errors caught since the last reload, or forget them |

## Good to know

- **Loot of note**: artifacts (any item with *common*, *uncommon*, *rare*, *legendary* or *epic* in its name, plus Short Glowing (Blue) Cylinder, Ring of Luck, Cowbell of Reaping, Embry's Harp, Fleet Flute, Flute of Defiance, Glowing Belt Buckle, Harp of Invigoration, Lute of Discordant Notes and Lute of Inspiration) show in **orange**; Crowns of the Obsidians in **yellow**; Supply Bundle, Book of Learning, Strip of Thick Troll Skin, Mossy Green Handle, Savage Handle, Torc'Dawl's, Lich Skull, Troll Rib Cage, Troll Pelvic Bones, Unicorn Blood, Unicorn Hair, Shadow Essence and blueprints in the normal colour. An item counts when it reaches your bags **and** the chat says "You looted / harvested an item (…)" for it.
- **XP and gold** count from your last **Reset meter** and are kept across reloads and relogs. The rates use the time the add-on ran (time offline doesn't count) and show after the first minute. Gold counts what came into your purse; spending is not taken off.
- **Weather**: the game doesn't list every weather in advance, so TotA Meter remembers each one it meets; `/tota weather` lists them. A cloud with "?" means a weather it has not learned yet.
- **Focus per cast** is an estimate: the focus you lose just before each hit.
- Only you and your pet are counted; other players and party members are ignored.
