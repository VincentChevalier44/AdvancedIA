<p align="center"><img src="docs/banner.gif" width="100%" alt="AdvancedIA, more human, more racing: smarter opponents, more immersive offline racing. Human-like AI, overtaking and defence, flags and Safety Car, pit and weather strategy."></p>

# AdvancedIA

> ⚠️ **Before reporting a bug, please read this.** Most of the problems reported to me don't come from AdvancedIA, but from the track or the cars being used. Many tracks and cars (mods, and sometimes even official content) have hidden flaws: a wrong AI line, track sides that are too narrow or too wide, broken pit boxes, unusual car physics. You don't notice any of this when you drive alone, but it shows as soon as AI cars are on track: AI going off, crashing, spinning, getting stuck or behaving strangely.
>
> So first: 1. run the same race with the app switched off (its main switch): if it happens too, the cause is the track, the cars or CSP; 2. try a Kunos track with Kunos cars; 3. if it only happens with the app on, send me `Documents\Assetto Corsa\logs\AdvancedIA.log`, copied right after the race, with your CSP version, the track and the cars. Thanks! ✌️

**Human-like AI drivers for Assetto Corsa, powered by Custom Shaders Patch.**

AdvancedIA is a Lua app for Assetto Corsa running on Custom Shaders Patch (CSP). Its HumanAI engine sits on top of the game's own AI and makes the AI cars drive more like people. On a track day they move aside for faster cars and spread out around the lap. In a race they respect blue flags, overtake and defend with intent, and flash their headlights at slower cars. They make the odd mistake, slow down for yellow flags, and follow Full Course Yellows, Virtual Safety Cars, a Safety Car and red flags. They make their mandatory pit stops, refuel and repair, and fit wet tyres when it rains. The app enforces the racing rules for you as well (delta time, penalties, DRS rules), and its in-game overlay tells you what is happening. It works in **offline sessions only**.

- **Current version:** Beta 2.2.0. See [CHANGELOG.md](CHANGELOG.md).
- **Interactive guide:** chapter-by-chapter videos and the full manual: https://vincentchevalier44.github.io/AdvancedIA/
- **Interface:** English by default, French available (**FR** | **EN** buttons in the settings window).
- **Author:** VincentChevalier44. MIT License.
- **Support my work:** AdvancedIA is and stays free. If you enjoy it and want to support the time I spend on it, you can do so on Patreon: https://www.patreon.com/cw/WHKRacing. Thank you!

<p align="center"><a href="https://www.patreon.com/cw/WHKRacing" target="_blank"><img src="docs/patreon-support.webp" alt="Support WHK Advanced IA on Patreon" width="70%"></a></p>

## Contents

- [Requirements](#requirements)
- [Installation](#installation)
  - [With Content Manager (recommended)](#with-content-manager-recommended)
  - [Manual installation](#manual-installation)
  - [First launch](#first-launch)
- [Updating](#updating)
  - [Moving from ACAdvancedIA (Beta 1.48 and older)](#moving-from-acadvancedia-beta-148-and-older)
- [Uninstalling and resetting the settings](#uninstalling-and-resetting-the-settings)
- [Features](#features)
  - [The settings window](#the-settings-window)
  - [Session profiles and automatic detection](#session-profiles-and-automatic-detection)
  - [Sections, built-in presets and first-install behaviour](#sections-built-in-presets-and-first-install-behaviour)
  - [General driving: level, aggression, caution and spreads](#general-driving-level-aggression-caution-and-spreads)
  - [Personality, focus and driving mistakes](#personality-focus-and-driving-mistakes)
  - [Yielding](#yielding)
  - [Blue flags](#blue-flags)
  - [Headlight flashes and horn](#headlight-flashes-and-horn)
  - [Overtaking, defending and slipstream](#overtaking-defending-and-slipstream)
  - [Lateral movement, lane holding and anti-weaving](#lateral-movement-lane-holding-and-anti-weaving)
  - [Race start](#race-start)
  - [Pit exit](#pit-exit)
  - [Accidents, yellow flags and recovery](#accidents-yellow-flags-and-recovery)
  - [Delta time, penalties and AI sanctions](#delta-time-penalties-and-ai-sanctions)
  - [Racing rules and rule sets](#racing-rules-and-rule-sets)
  - [Neutralisations: FCY, VSC and Safety Car](#neutralisations-fcy-vsc-and-safety-car)
  - [Red flag](#red-flag)
  - [DRS and Overtake Mode](#drs-and-overtake-mode)
  - [Pit stops: mandatory stops, tyres, fuel and repairs](#pit-stops-mandatory-stops-tyres-fuel-and-repairs)
  - [AI strategy, out-lap, tyre wear and failures](#ai-strategy-out-lap-tyre-wear-and-failures)
  - [Endurance and multi-class](#endurance-and-multi-class)
  - [Weather and tyres](#weather-and-tyres)
  - [Track-day traffic spacing](#track-day-traffic-spacing)
  - [AI distribution at session start and CSP AI flood](#ai-distribution-at-session-start-and-csp-ai-flood)
  - [Front radar and the other global options](#front-radar-and-the-other-global-options)
  - [In-game overlay](#in-game-overlay)
  - [Track light panels](#track-light-panels)
  - [Companion apps (SpotterEngineer bridge)](#companion-apps-spotterengineer-bridge)
  - [Beeps](#beeps)
  - [Custom presets](#custom-presets)
  - [Track zones and class patterns](#track-zones-and-class-patterns)
  - [Track memory](#track-memory)
  - [Diagnostics tab](#diagnostics-tab)
  - [Safety guards and what the app never does](#safety-guards-and-what-the-app-never-does)
- [Settings overview](#settings-overview)
  - [Settings reference](#settings-reference)
- [Session log](#session-log)
- [Compatibility and known limitations](#compatibility-and-known-limitations)
- [Troubleshooting](#troubleshooting)
- [Development and tests](#development-and-tests)
- [Changelog, license and credits](#changelog-license-and-credits)

## Requirements

- **Assetto Corsa** for PC.
- **Custom Shaders Patch** installed and enabled, with Lua apps working (the app lives in `assettocorsa/apps/lua/`).
  - The manifest declares no minimum CSP version. The app was developed and checked against **CSP 0.3.0-preview675** (build 4210, see [docs/API_NOTES.md](docs/API_NOTES.md)).
  - The app checks every CSP function it uses while it runs. Anything missing is simply left unused, and the **DIAGNOSTICS** tab lists what is available.
  - If CSP is too old to draw the settings window, the window shows: *This CSP version lacks the drawing functions the settings window needs: please update CSP.*
- **Content Manager** (recommended).
  - The app reads the session type that Content Manager writes to `race.ini`. That is how it tells a Track day from a practice session, and practice from qualifying in a race weekend.
  - Without a readable `race.ini`, it uses the CSP session type, and practice sessions count as a Track day.
- **Offline sessions only.** In an online session the app stands aside: no command is sent and the status reads *Online session: commands suspended*. CSP's **alt-online** modes (a fake online session run by a CSP New Modes Lua script, reported as online even when you are offline) are treated the same way, with their own status: *CSP alt-online mode: commands suspended*. See [Troubleshooting](#troubleshooting).
- The engine drives **up to 60 AI cars**. Cars in the pits, off track, or with invalid data are left out.

## Installation

The game loads the app from `assettocorsa/apps/lua/AdvancedIA/`. The folder name matters, because CSP stores the app's settings under that name.

### With Content Manager (recommended)

1. Close Assetto Corsa.
2. Download `AdvancedIA-Beta-<version>.zip` from the [latest release](https://github.com/VincentChevalier44/AdvancedIA/releases/latest).
3. Drag the zip onto the Content Manager window and confirm the installation when Content Manager offers it.

The package already contains the right structure (`apps/lua/AdvancedIA/…`). Without Content Manager, you can also extract it straight into the `assettocorsa` root folder. It holds only what the game loads (entry point, manifest, icon, `src/`, `sounds/`, `tracks/`, `fonts2/`) plus the README, the changelog and the license. Use the `.sha256` file published next to it to check the download.

### Manual installation

1. Close Assetto Corsa.
2. On this GitHub page, click **Code › Download ZIP**.
3. Extract the archive. It contains a folder named `AdvancedIA-main`.
4. Copy that folder into `assettocorsa/apps/lua/` and **rename it exactly `AdvancedIA`**.
5. Check the final path: `assettocorsa/apps/lua/AdvancedIA/manifest.ini`. With Steam this is usually `C:\Program Files (x86)\Steam\steamapps\common\assettocorsa\apps\lua\AdvancedIA\manifest.ini`.

The repository download also contains the test bench and the technical documents (`tests/`, `docs/`). The game never loads them, so they can stay.

### First launch

1. **Start an offline session** from Content Manager: Practice, Track day, Race weekend, Race or Hotlap.
2. **Open the pause menu (Esc) or the setup/pits screen.** The AdvancedIA settings window opens there by itself.
   - It closes as soon as you drive again. While you drive, only the **in-game overlay** is shown.
   - You can also open it while you drive from AC's apps bar, on any app desktop (it is listed with the other apps as
     **AdvancedIA - Config**): it
     shows a compact view (profile and preset, AI state, current flag, overlay on/off, overlay on this desktop, each
     overlay element on this desktop, move or lock the overlay, put it back on this desktop) with a **Full view** button. It stays closed until you open it and costs nothing
     while closed; settings read at the start of a session are greyed there and apply from the next session.
   - The app also has an icon among the setup screen's settings apps. Use it if the window does not appear.
   - The engine keeps running in the garage/setup screen, so a practice session goes on. Only the real pause freezes the commands.
3. **Language.** The interface is in English on a first installation. Click **FR** or **EN** at the top right of the window to switch.
   - The window, the tooltips, the overlay and the on-screen messages change at once, and the choice is saved.
   - The session log file stays in French; the DIAGNOSTICS window shows its lines in the interface language.
4. **Find your way around.**
   - The window has four tabs: **HOME**, **SETTINGS**, **RACING RULES** and **DIAGNOSTICS**. The profile shown and edited is picked at the right of the tabs, on every tab.
   - The **SETTINGS** tab has a sidebar with four groups: **DRIVING**, **TRAFFIC**, **RACE & SAFETY** and **ADVANCED**. See [Settings overview](#settings-overview).
   - The window has no title bar. Drag an empty area to move it.
5. **What is active on a first installation:**
   - With **Automatic profile** and **Built-in preset for the session detected** on (both by default), each new session gets its built-in preset as soon as it is detected: Track day → **Nordschleife Touristenfahrten** on the Nordschleife or **Track day** elsewhere, Practice → **Free practice**, Qualifying → **Flying-lap qualifying**, Race → **Realistic race**. The racing rules start as the **Base rules**. See [Sections, built-in presets and first-install behaviour](#sections-built-in-presets-and-first-install-behaviour).
   - **Hotlap** gets no preset: only the racing rules are on (flag overlay, DRS beep, no AI to drive).
   - With that switch off, or with a manual profile, **Track day** stays fully native (*No section enabled: native AI*) until you load a preset on **HOME** or tick a section; the AI distribution and the CSP AI flood handling stay inactive too.
6. **The overlay** appears centred at the top of the screen.
   - **Per desktop (Beta 2.0.0):** each overlay element can be shown, hidden and placed separately on each AC
     desktop; the app remembers it per desktop. Open AdvancedIA from AC's apps bar on that desktop to show,
     hide, move or reset the overlay there.
   - **Hidden with AC's apps (Beta 2.0.4):** when you hide AC's apps (Ctrl+H), the overlay hides with them and comes
     back with them; the app keeps running.
   - Move it, resize it or choose its content in **SETTINGS › ADVANCED › In-game overlay**.
   - While the app is active, it hides Assetto Corsa's own flags and its top message banner (CSP options **Hide race flags** and **Hide system messages**). Your values come back each time the game closes, and at once when you switch the app or the option off (see [CSP display options](#csp-display-options)). Hiding them needs a CSP that reads this file again during the session; **HOME › TO CHECK** says so if yours does not.
7. **Track days on long circuits (7 km and more) with many AI.**
   - CSP's *AI flood* spawns the AI around you. The app switches it off for you, but CSP only reads that setting when the game starts.
   - So the first such session is still CSP's, and the full-track distribution applies from the **next launch**. The overlay announces it (**AI flood (CSP)**).
8. **Races.** The Safety Car is on by default in races. Add its model, by default the **Ferrari 458 Italia Stage 3** from the base game (`ferrari_458_s3`), to the grid in Content Manager. Without it, the app falls back to a VSC or an FCY.

## Updating

### Moving from ACAdvancedIA (Beta 1.48 and older)

Since Beta 1.49 the app is called **AdvancedIA**: its folder is `apps/lua/AdvancedIA`, its GitHub repository `VincentChevalier44/AdvancedIA`, its packages `AdvancedIA-Beta-X.zip`. The update button of ACAdvancedIA (Beta 1.48 and older) cannot move the app to the new folder, so **install Beta 1.49 once by hand**:

1. Close Assetto Corsa.
2. Back up, then **delete** the old folder `assettocorsa/apps/lua/ACAdvancedIA`. Both apps must never run together: while the old folder (its `manifest.ini`) is still there, AdvancedIA drives nothing and only shows this instruction, in its window and on screen.
3. Extract the package of the [latest release](https://github.com/VincentChevalier44/AdvancedIA/releases/latest) into the `assettocorsa` root folder (or drag it onto Content Manager). Check `assettocorsa/apps/lua/AdvancedIA/manifest.ini`.
4. **To keep your settings and custom presets**, before the first launch, rename `Documents/Assetto Corsa/cfg/extension/state/lua/app/ACAdvancedIA.ini` to `AdvancedIA.ini` (same folder). CSP stores each app's settings under its folder name. If you launched AdvancedIA first, close the game and replace `AdvancedIA.ini` with a copy of `ACAdvancedIA.ini`; the app reminds you under **HOME › TO CHECK** on that first launch.
5. Start the game and reopen the window from the app bar: as a new app, its window and overlay positions start from their defaults.

What keeps its old name on purpose: the CSP state file `Documents/Assetto Corsa/cfg/extension/state/ACAdvancedIA-cspgui.ini` (it holds your original **Hide race flags** / **Hide system messages** values, given back when you switch the options off), and the keys of the companion-app bridge (`ACAdvancedIA.Bridge.*`, a frozen format shared with SpotterEngineer). SpotterEngineer needs a version that knows the new folder name. The previous update work folder `state/ACAdvancedIA-update` is no longer used and can be deleted. The update button then works again, from the new repository.

**From the app.** At launch, about ten seconds into the game, the app makes **one request** to GitHub (`api.github.com`) to read the latest published release; nothing about you or your installation is sent. When a newer version exists:
- **UPDATE · <version>** appears in the header, right of the tabs, and *Update available* under **HOME › TO CHECK**, with an **Update** button (both greyed while you drive);
- **DIAGNOSTICS › UPDATES** shows the installed and available versions, the first lines of the release notes and **Read everything on GitHub**;
- in the pits, the overlay shows **UPDATE AVAILABLE** once per launch, for 6 seconds. Never on track.

One click on **Update**, stopped (paused, in a menu, or at your pit box at standstill):
1. downloads the release's SHA-256 digest, then its package, from the repository's release downloads only (no other address is followed);
2. checks the digest, the package contents (everything under `apps/lua/AdvancedIA/`, no path outside it, the updater itself included) and the version in its `manifest.ini`;
3. unpacks it into CSP's state folder, `Documents/Assetto Corsa/cfg/extension/state/AdvancedIA-update/next`, never into the app folder, and checks the unpacked copy;
4. then, on the first frame you are stopped (**READY · WHEN STOPPED** until then), copies the installed files that the update changes to `AdvancedIA-update/current` (only the files whose content differs, so the stop is shorter), writes a marker, copies the changed files into the app folder in one go with CSP's live reload paused (`src/` first, `AdvancedIA.lua` next, `manifest.ini` last), keeps the version you had in `AdvancedIA-update/backup`, writes the session log, hands every AI back to AC and restarts the app.

Steps 1 to 3 can be cancelled and never touch the app folder. A failed copy in step 4 puts the installed version back at once (*Cannot write to the app folder: current version kept*; the log names the file). If that fails too, the block says *Recovery impossible*, names the marker file and does nothing more: restart the game, and reinstall manually if it persists. An install cut short by a crash or a power cut is finished at the next launch, before the app loads anything else: from the unpacked package when it is intact, otherwise by putting the starting version back; the app then restarts once. Two attempts at most, never a loop. **Roll back to Beta X** puts the previous version back the same way. **Check now** asks at most once a minute (greyed in between); GitHub's request limit is shown as such. Your settings, profiles and presets are kept: they live in CSP's storage, not in the app folder. Untick **Check for updates at launch** to never contact GitHub. With a CSP version that lacks the web, zip, copy or digest functions, the block says so: update manually as below. The download size is shown, but not its progress (CSP does not report it).

Each file is copied next to its destination under a temporary name, then renamed over it, so a crash never leaves a half-written file. Each kept version carries its file list, and **Roll back** is offered only for a complete one, kept for the version still installed (after a manual install over a version installed by the button, the previous version is no longer offered: the log says `version precedente … non proposee`; a previous version kept by 2.0.5 or older carries no such record and is still offered). A freshly installed version that does not start properly twice in a row (the engine and the window or the overlay running without error) is rolled back automatically at the next launch. Your settings are kept after a roll back: a version reads settings written by a newer one, validating each setting it knows.

**Clean-up.** At every launch, once the app has started properly and no install is pending or watched, the state folder is tidied: the unpacked package (`next/`), the working copy (`current/`), any other leftover file (`*.bak`, `*.tmp`, `*.new`) and empty folders are removed. `backup/` (the previous version, for **Roll back**), a pending marker and `failed.txt` are always kept. The log says `mise a jour: nettoyage (n fichiers)` when something was removed. CSP's safe file replacement keeps the old content of a replaced file as `<file>.bak`: the app deletes that `.bak` right after each write.

**Online**, the app drives nothing: checking and installing at your pit box only replace files and restart the app.

**Manually or with Content Manager:**

1. Close Assetto Corsa.
2. Install the new version:
   - **Content Manager:** install the new package over the old one (drag the new zip onto Content Manager).
   - **Manually:** delete `assettocorsa/apps/lua/AdvancedIA` and copy the new folder in its place, with the same name `AdvancedIA`.
3. Start the game. Your settings and custom presets are kept.

If you created your own zone files in `tracks/` (see [Track zones and class patterns](#track-zones-and-class-patterns)), back them up before replacing the folder or installing over it, then copy them back.

**Why nothing is lost:** the app keeps its settings in CSP's own storage (`ac.storage`), not in its folder. CSP writes them to `Documents/Assetto Corsa/cfg/extension/state/lua/app/AdvancedIA.ini`.

**Settings migrate automatically** between versions:
- Each version carries a data revision number. On the first start after an update, the app applies the one-off changes of every revision you skipped.
- Values you set yourself are kept. Values still on an old default follow the new default, in your profiles and in your custom presets.
- What changed is written to the session log (`profils mis a jour …`) and shown under **HOME › TO CHECK** (*Updated to the current presets: …*).

Rolling back keeps your settings: a version reads the settings written by a newer one, validating each setting it knows. Read [CHANGELOG.md](CHANGELOG.md) for what changed and what to check in game.

## Uninstalling and resetting the settings

### Uninstalling

1. With the game running and the app loaded, click **Give everything back to AC** in the settings (under **Restore game display**). The app switches itself off and gives back everything it changed in AC and CSP: the CSP display options (`gui.ini`), CSP's AI flood (`new_behaviour.ini`, used again from the next launch) and every AI command. Switching the app off with the **APP** switch in the header does the same.
2. Close Assetto Corsa, then delete the folder `assettocorsa/apps/lua/AdvancedIA`. Keep a copy of your own `tracks/*.lua` zone files first if you want them later.
3. If the game crashed while the app was on, launch the game once before deleting the folder: the app gives back what it had changed as soon as it starts. Then do step 1.
4. Optionally, delete what the app left in your Documents folder:
   - its settings and custom presets: `Documents/Assetto Corsa/cfg/extension/state/lua/app/AdvancedIA.ini`;
   - its session logs: `Documents/Assetto Corsa/logs/AdvancedIA.log`, `AdvancedIA.1.log` to `AdvancedIA.3.log` and, if present, `AdvancedIA.next.log`.
   - what **Track memory** and the zone editor wrote: the folders `Documents/Assetto Corsa/AdvancedIA/pace` and `Documents/Assetto Corsa/AdvancedIA/tracks`.

No track, car or `surfaces.ini` file is ever changed, so there is nothing else to undo.

### Stopping the app without uninstalling

- The **APP** switch (header) switches the whole app on or off. When it is off, the AI are fully native again.
- **PANIC** (header) stops every command at once, until you click **RESUME**.
- Unticking a section's toggle switches that feature off for the profile shown. Its values are kept, and its settings stay visible, dimmed under a warning.

### Resetting the settings

| What | Where | What is kept |
|---|---|---|
| One setting | Right-click the setting | Nothing: back to the profile default |
| One section | **RESET SECTION** at the top of the section | Display preferences, class patterns, values set by the rule set |
| A whole profile | **HOME › RESTORE DEFAULTS: <profile>** | Ticked sections, chosen championship rules, your preferences (panel, messages, HUD flag, DRS and delta beeps, volume) and class patterns |
| Racing rules of Practice, Qualifying and Race | **RACING RULES › Reset · …** (the button names the rule set, for example **Reset · Base rules**) | The highlighted rule set is re-applied (or the closest one if you edited it). Your DRS beep and panel, volume, pit window message and Safety Car model are kept |
| Overlay | **SETTINGS › ADVANCED › In-game overlay › RESET SECTION**; **PUT BACK ON SCREEN** recentres it at its default size (0.85x) | Everything else |
| Global options | **SETTINGS › ADVANCED › Global options › RESET SECTION** | The measured lateral direction, personality seed, language and Safety Car |
| AI personalities | **New draw** (Global options) | Draws a new seed |
| **Everything** (factory reset) | Click **Give everything back to AC** first (see [Uninstalling](#uninstalling)): the backup of your original AI flood values is kept in the settings file. Then close the game and delete `Documents/Assetto Corsa/cfg/extension/state/lua/app/AdvancedIA.ini` | Nothing: the next start behaves like a first installation, and custom presets are deleted too |

## Features

### The settings window

- **Interface log lines.** A window or overlay frame longer than 50 ms (500 ms for the first frame) is logged once per place (`interface lente`); missing bundled fonts are logged once (`polices de l interface absentes`).
- **Header** (on every tab):
  - the brand, the version chip and, when a newer version is published, the one-click **UPDATE** button;
  - the track and the profile in use, how many AI cars the app drives and the engine state;
  - a state chip (**ACTIVE · RACE**, **PAUSED · RACE**, **SUSPENDED** in a replay or after the session, **APP OFF**, **PANIC**, **ONLINE**, **WAITING**, **NATIVE AI**), **FR | EN**, the **APP** switch and **PANIC / RESUME**;
  - the tabs (the racing-rules tab shows the rule set in use) and the profile selector, which marks the profile in use; in a narrow window the profiles show as their first letter, never hidden.
- **HOME**: the session panel (profile in use, detection source, automatic profile switch), the built-in presets as tiles, live figures (AI driven, incidents, yellow zones, neutralisation, light panels), the **TO CHECK** list with a link to the section concerned, and the custom presets with their byte counter (64 bytes at most). Below them, a compact **WHK Racing** block: optional support on Patreon and links to the other WHK Racing apps, opened in your browser only with the car stopped (or the game paused). A banner explains a disabled app, a panic, an online session or the wait for the first session, with a one-click action.
- **SETTINGS**: the sidebar lists 17 entries in four groups: the 16 sections of the profile, each with its switch and the number of settings changed from the profile defaults, and the overlay. A section shows its settings in **sub-groups** on two columns (one when the window is narrow). Sliders show the profile default; changed settings are marked; a right click restores the default. Choices with up to three values are segments (a ‹ value › button when their labels do not fit), longer ones a ‹ value › button. An unticked section, **Global options** included, shows why its settings do not apply at the top, and its settings dimmed underneath: they stay adjustable and apply once the section is ticked.
- **RACING RULES**: the three views (racing rules, mandatory stop, Safety Car) with their switches, then the championship rule sets with their main features and the reset. On a track-day or hotlap profile the mandatory-stop and Safety Car switches are greyed out and their views cannot be opened.
- **DIAGNOSTICS**: updates, sign calibration, headlight flashes (learnt field, with the last event id and count in its tooltip) and zones, the session log, CSP capabilities (two columns), the AI functions CSP exposes (names only), the AI table, performance tiles and the circular log with its level filter.
- **Window size**: 765 × 595 by default (480 × 390 minimum). Narrower windows scale everything down in proportion, like a zoom, with sharp text, down to half size; wider ones widen the columns while the text keeps its size. Columns, lists, the sidebar and the logs scroll with the wheel.

All numbers below are the shipped defaults unless stated otherwise. Every value can be changed in the settings. The complete list, with ranges and per-profile defaults, is in the [Settings reference](#settings-reference).

### Session profiles and automatic detection

The app has five independent profiles: **Track day**, **Practice**, **Qualifying**, **Race** and **Hotlap**. Each one keeps its own values and its own set of enabled sections.

With **Automatic profile** on (recommended), the profile follows the session declared in `race.ini`, for every Content Manager mode. It is chosen again at each new session of a weekend.

| Content Manager mode | Sessions | Profile used |
|---|---|---|
| Track day | "Track Day" session (declared as practice, or as qualifying by some Content Manager versions) | Track day |
| Practice | practice | Practice |
| Race weekend | practice → qualifying → race | Practice → Qualifying → Race |
| Race (quick race) | race | Race |
| Hotlap, time attack, drift, drag | no AI | Hotlap |

- Without a readable `race.ini`, the CSP session type is used, and practice sessions count as a Track day.
- **HOME › SESSION** shows the detected session, its source (race.ini or CSP) and the automatic profile, for example *Detected: track day · source race.ini*.
- **Clicking a profile button** (**TRACK DAY**, **PRACTICE**, **QUALI**, **RACE**, **HOTLAP**):
  - With **Automatic profile** on, the click only *shows* that profile so you can view or edit it. The detection still picks the profile used in game, and the window tells you which one is in use.
  - With **Automatic profile** off, the click chooses the profile used, until you tick **Automatic profile** again.
- **Track day**: Touristenfahrten-style traffic, standard yielding to the right, AI spacing. Never any penalties or championship rules.
- **Practice**: standalone or race-weekend practice. The AI yield to faster cars and drive at practice pace.
- **Qualifying**: slow AI move clearly out of the way of a flying lap.
- **Race**: no standard yielding. Blue flags, overtaking and defending, standing start, racing rules.
- **Hotlap**: sessions without AI (hotlap, time attack, drift, drag). By default only the racing rules are on, with the base rules: flag overlay and messages, DRS beep and badge. Penalties and championship rules do not apply. Track day settings are not affected by these sessions.

### Sections, built-in presets and first-install behaviour

**Sections are opt-in.**
- Each profile has 16 sections in the **SETTINGS** tab (**Global options** included), plus the racing rules in their own tab. Each one has its own on/off toggle.
- Switching a section off keeps its values, but they stop applying. The tooltip of each toggle says what happens when it is off. For example, with **General** off the AI keep their native level, aggression and caution, with no differences between drivers (its session start settings still apply while another section is on).
- With no section enabled, the app sends no command at all (*No section enabled: native AI*).
- **Global options** off means conservative defaults for that profile: **Automatic** level mode, no grip bonus, front radar on, native awareness kept, default occupancy margins, default personality seed. To change any global option (for example to switch the front radar off), tick **Global options** for that profile first.

Built-in presets (**HOME › BUILT-IN PRESETS**).
- One click sets the profile concerned, and **ticks every section that acts in that session**: General, Headlights (AI-to-AI flashes included), Overtaking, Lines, Personality, Accidents, Racing rules, Classes / Endurance (multi-class on), Weather and Track light panels. Multi-class only splits the grid when the pace gaps are large enough, so a one-class grid stays one class.
- On top of that, each preset ticks the sections of its own session:

| Preset | Applied to | Extra sections | Own values |
|---|---|---|---|
| **Nordschleife Touristenfahrten** | Track day on the Nordschleife | Yielding, Spacing | keep right, pass left (the right is still allowed when the left is taken), progressive warm-up lap; Beta 1.62: finer inputs, dynamic personalities, wear-based pace, rear awareness and live weather on |
| **Track day** | Track day on any other track | Yielding, Spacing | yield side **Keep line** (the slower car keeps its line and lifts, the faster one moves aside; Beta 1.62), overtaking side **Automatic** (no keep-right rule), fewer headlight flashes (range 150 m, 15 km/h advantage), progressive warm-up lap; Beta 1.62: finer inputs, dynamic personalities, wear-based pace, rear awareness and live weather on |
| **Free practice** | Practice | Yielding, Sanctions | level 97%, aggression 40%, level spread 6%, lapses in focus on, chained overtakes; Beta 1.62: finer inputs, dynamic personalities, wear-based pace, rear awareness and live weather on, plus pit stop for damage and real practice runs |
| **Flying-lap qualifying** | Qualifying | Yielding, Sanctions | Beta 1.62: finer inputs, dynamic personalities (frozen during a flying lap), wear-based pace, rear awareness, live weather, pit stop for damage and real qualifying runs (out-lap, flying lap, in-lap) on; Beta 2.2.0: official format of the rule set chosen (Q1/Q2/Q3, Hyperpole…) on |
| **Realistic race** | Race | Blue flags, Start, AI strategy, Sanctions | overtaking side **Automatic**; Beta 1.62: passing aid, rear awareness, AI sanctions, realistic starts, dynamic personalities, finer inputs, wear-based pace, smart strategy, live weather, pit stop for damage and varied starting strategies on; Beta 2.2.0: alternative lines on (standing start kept, your own contact penalties never imposed) |
| **Multi-class endurance** | Race (or Track day if that is the profile shown) | the Race or Track day base | Endurance layer, multi-class, lapses in focus, nuanced lapped cars and classes (Beta 1.62). Applied to the Race profile, it also sets the **Endurance** rules for Practice, Qualifying and Race; on a Track day it uses the **Track day** base (the Nordschleife base only on the Nordschleife) |

- Left unticked because they would do nothing: **Start** outside the race, **Spacing** outside the Track day, standard **Yielding** in the race, and **Global options**. In the race, the yielding offset, hold and confirmation values still serve blue flags, faster classes and overtakes, at their defaults.
- The **Blue flags** section is only ticked in the race. In practice and qualifying, being a lap down rarely means a real deficit.
- A preset keeps your preferences (flag panel, messages, HUD flag, DRS and delta beeps, beep volume) and your class patterns. They are also ignored when the app decides whether a preset still matches.
- A preset sets everything else in its profile, **championship rules included** (mandatory stop, Safety Car, rule set). A Practice, Qualifying or Race preset, built-in or custom, sets those rules for the whole weekend (Practice, Qualifying and Race), without ticking or unticking their Racing rules tab: loading **Realistic race** after adding a mandatory stop by hand removes it. A Track day preset leaves the race weekend as it is.
- A built-in preset button lights up only for the profile shown, after it was loaded for that profile (by you, or by the session preset below), and while the profile still matches it; the championship rules (rule set, mandatory stop, Safety Car) are left out of that comparison. **RESTORE DEFAULTS: <profile>** switches the highlight off. A preset aimed at another profile than the one shown (Realistic race from Practice, Multi-class endurance from Qualifying) is applied to that profile without switching the profile shown: HOME says *Applied to the Race profile*, and its button lights up when you show that profile. **HOME** then reads *Preset recognised for this profile: …*, or *Last preset loaded: … — modified, or another profile selected*.
- The Nordschleife preset is not limited to the Nordschleife: use it on any other track.

**First installation** (no saved settings):
- **Practice**, **Qualifying** and **Race** start as if you had clicked **Base rules**: their recommended preset, then the base rules, with racing rules on. **Track day** starts with no section ticked, **Hotlap** with its racing rules only.
- At the first session detected, the session preset below applies: a Track day gets **Nordschleife Touristenfahrten** on the Nordschleife and **Track day** elsewhere, the other sessions their own preset, with the base rules kept. With that switch off (or a manual profile), a Track day sends no command, probe or calibration until one of its sections is ticked.

**Built-in preset for the session detected** (**HOME › BUILT-IN PRESETS**, switch on by default).
- With the automatic profile, as soon as a new session is detected (track and session index), its built-in preset is applied and lit: Track day → **Nordschleife Touristenfahrten** on the Nordschleife (a track name with *nordschleife*, or *nurburgring* / *nuerburgring* longer than 15 km; the journal notes the track) and **Track day** on any other track, Practice → **Free practice**, Qualifying → **Flying-lap qualifying**, Race → **Realistic race**. Hotlap gets none.
- Another built-in preset you chose for that profile (**Multi-class endurance** for the Race or the Track day) is kept and applied again; a custom preset you loaded into that profile is never replaced.
- Your championship rules (rule set, mandatory stop, Safety Car), preferences and class patterns are kept. Your own changes during the session stay until the next session: reloading the app in the same game launch, or switching profile back and forth (A → B → A) in the same session, does not apply the preset again. Nothing is applied while the app is switched off, in a replay or online. Journal: `preset_session: <name> (profil <P>)`.
- **Your own presets win.** Loading or saving a custom preset marks the profile **Perso**: the session preset never replaces it. Deleting the loaded preset, or **RESTORE DEFAULTS: <profile>**, clears the mark, and the next session applies the recommended preset again.
- With the switch off, or with a manual profile: once any preset has been loaded at least once, a profile you have **never set up** receives its recommended preset once, when it becomes active (never in a replay or online), and nothing lights up; a profile you have already set up is never touched.

### General driving: level, aggression, caution and spreads

Section **General** (sidebar **DRIVING**).

- **Level (%)**: the driving level imposed on the AI. 100% gives level 102 in Content Manager terms: the app adds 2% to the setting (when the level is capped at 100%, by **Cap at 100%** or by a CSP that refuses a native level above 100%, settings from 98% all give about 100%: the lift has no effect from 100%). Defaults: 95% on a Track day, 100% in Practice, Qualifying and Race.
  - Above 100%, the result depends on **Requested level mode** in the Global options.
  - Beta 2.0.6: the level you set applies on the whole lap, corners included (before, a level above 100% was held at
    103% in every corner).
  - CSP's `physics.setAILevel` accepts a level from 0 to 2 (only the `aiLevel` value it reads back is documented from 0 to 1). In **Automatic** mode (the default) the app therefore writes the native level up to 110% straight away (the 2% lift is included before that cap, so settings from 108% give 110%).
  - It also writes a trial value of 1.05 once and reads it back a moment later; the original value is restored after the check. The result is written to the session log (`niveau au-dessus de 100 %: sonde 1.05 relue …`) and shown under **DIAGNOSTICS › CSP capabilities**. A read-back capped at 1.00 is information only: the native level stays in use (writing 1.05 to a CSP that caps it gives the same result as a cap).
  - **From 100 to 110 %** (Beta 2.2.0): the closer to 110 %, the fewer mistakes, lapses and line variations added by the app, the harder the attacks (caution at most 0.8, full aggressiveness at 110 %), and up to 15 % more grip: the AI uses a small part of it to go faster in the corners and keeps the rest as a margin. In fast corners it aims a little lower (up to 4 %). Behind another car it brakes no later than that car, and after a crash or a hard hit it drives with more margin until its next pit stop. At 110 % the app adds no mistake; contacts and slides still happen, and a whole field at 110 % has more of them than at 100 %. It applies to the level of the whole field and to a driver set by hand in the drivers table. With **Realistic pace**, no grip is added.
  - With the **grip bonus** allowed, the AI also get extra grip on top of the native level (Beta 2.0.6; before, the bonus did nothing while the native level was in use): `1.2 × (1 + 0.004 × points above 100)` of the level actually written, so 1.248 at 110% and nothing extra at 100% or below (a warm-up lap, for example). With the rain grip assist the two multiply. Only when the read-back proves a cap does Automatic use the grip bonus in place of the native level. Switching it off restores the base exactly.
  - **Native if confirmed** uses the native level only after a 1.05 read-back, and caps at 100% otherwise; **Cap at 100%** always caps.
  - With a level of 95% and a spread of 8%, the AI range from about 89% to 105% (the setting lifted by 2%, plus the slow pace variation of 2%), so only some of them go above 100%, by a few points.
- **Aggression (%)**: later braking and more determined attacks, with more contact. 0 to 105%: 100% equals 95% of the maximum native aggression, and 105% gives the native maximum (Beta 2.0.9). Defaults: 55% / 45% / 80% (Track day / Practice and Qualifying / Race).
- **Caution**: the safety and braking margin behind another car (1 = native). The app then adjusts it to the situation: following, yielding, rain, start, incident. Defaults: 1.6 / 2.2 / 1.2.
- **Emulated braking zone (%)**: CSP exposes no AI braking distance, so the app emulates one through caution when an AI brakes or closes in on a car. 100% = native.
- **Level spread**, **Aggression spread**, **Caution spread (%)**: each AI gets a fixed, random offset around the base values. The result is a field of faster and slower, calmer and more aggressive, more and less careful drivers.
- **Drivers table** (Beta 2.0.9, bottom of this section, and in the compact in-race view): one line per AI of the session with its mode, level, aggression, caution, state, offset and gap; the car followed by the camera is highlighted.
  - **Automatic** (default): the AI gets the profile settings above, spread included, as before.
  - **By hand**: the AI gets its own level, aggression and caution, with no spread. The values are remembered by driver name for every profile and come back in later sessions (400 names at most; a message tells you when the memory is full).
  - Click a name to follow that car with the camera; hover it to see why the AI is in its current state.
  - In a narrow window every column still fits: the sliders of the drivers set by hand go first (- and + stay), then the name column; hover or click the position to see the driver and car.
  - **Take the levels from Content Manager** sets each AI of this computer by hand with its Content Manager level; **All automatic** puts every AI of the session back to automatic.
- The same section holds the session-start settings: **AI distribution at session start**, **Spread from (AI)**, **AI left in the pits at the start (%)**, **Start gap variation (%)**, **CSP AI flood range** and **Staggered pit exits**. See [AI distribution at session start and CSP AI flood](#ai-distribution-at-session-start-and-csp-ai-flood).

### Personality, focus and driving mistakes

Section **Personality** (sidebar **DRIVING**).

- **Deterministic personalities.** Each driver's reaction time, courtesy, patience, braking and level offsets come from the **Personality seed** (Global options). The same seed gives the same drivers again; **New draw** draws new ones.
- **Reaction and awareness.**
  - Each driver gets a reaction delay (0.25–0.9 s on a Track day, 0.2–0.6 s elsewhere) between deciding to yield and starting to move.
  - Each also gets an awareness delay (0.6–2 s / 0.4–1.2 s) before noticing a faster car behind.
- **Pace map.** Every car learns its own usual pace at each point of the track, on a 400-cell map, lap after lap. The app uses it to judge whether a car is held up, and to build the delta reference.
- **Slow pace drift** (2% / 1%): the pace drifts slowly, over cycles of 1.5 to 4 minutes.
- **Line variation**: each driver's line varies slowly when no car is within 40 m, so the AI do not all drive exactly the same line. The anti-weaving limit never counts it.
- **Brief lapses in focus** (on by default for the Track day): now and then a driver loses a few per cent of pace for one to three seconds. Beta 1.62: never in a corner (lateral acceleration counted), under braking, within 3 s of a known braking point, nor with a car on a flying lap or a clearly faster car within 6 s behind.
  - Interval 60–300 s on a Track day (120–600 s elsewhere); loss 6–12% (3–7%).
  - Never side by side, while defending or at the start of a yield.
- **Pace-based line** (Track day): the slowest drivers naturally run slightly over on the yield side, while the fastest keep the racing line.
- **AI driving mistakes (lock-ups, wheelspin)**, on in every session:
  - Wheel lock-ups under braking and wheelspin out of corners, triggered through CSP's native functions. They may end in an off, a spin or a crash, and therefore in a yellow flag, a neutralisation or a Safety Car.
  - Rate: 1 per hour per AI on a Track day, 0.5 elsewhere (a 20-AI grid makes about ten mistakes an hour, not all of them ending in a crash).
  - More frequent for a weaker driver, a tired one (Endurance layer), one in a lapse of focus, or in the rain.
  - Never under flags or within three minutes after a neutralisation, in the first minute of a race, on pit exit, side by side or within 40 m of you. Never more than once every three minutes for the same AI, and at least 60 s between two mistakes anywhere in the field (Beta 1.59; 20 s before).
  - Each mistake is written to the log (`erreur de pilotage: …`).
- **Finer driving** (Beta 1.60, off by default). Out of a corner the AI gets back on the throttle progressively: faster for a professional, slower for an amateur, in the rain or on worn rear tyres. An amateur also coasts for an instant after a heavy braking. A car sliding at the exit may make a small traction mistake (`a la limite` in the log). It uses the existing throttle ceiling and native mistakes: no new CSP function.
- **Dynamic personalities** (Beta 1.60, off by default). Each AI has a mood. Pressure from a car close behind, a contact, a mistake or a lost place raise its stress: an assertive driver attacks more, a timid one becomes more careful, and both make more mistakes. Fatigue grows over a stint: slightly slower, less focused; a pit stop gives some rest. In the race, aggression is a little lower early on and rises at the end. Professionals keep their calm better than amateurs. Everything stays within fixed bounds and is frozen at the start, in the careful first lap and under flags. Journal: `humeur: …` lines, and the mood of a car that spins.

### Yielding

Section **Yielding** (sidebar **TRAFFIC**). It applies on a Track day, in Practice and in Qualifying, but not in the Race (where only blue flags, a faster class or an accepted headlight flash make a car yield).

- **Standard yielding**: a slower AI moves aside for a clearly faster car behind, player or AI. **Yield side** is **Right** by default (**Left**, **Right**, **Automatic** or **Keep line**). Automatic picks a free side from the position of the car behind, then keeps it for the whole manoeuvre. **Keep line** (Beta 1.62, the **Track day** preset): the slower car stays on its line and lifts on the straight, and the faster one moves aside to the side with room and passes; a damaged or very slow car still moves off the line. The same side is used for a car on a flying lap in practice and qualifying.
- **Left and right are the driver's**, whatever sign the calibration measures (see [Lateral movement](#lateral-movement-lane-holding-and-anti-weaving)).
- **When to yield.**
  - The AI watches at least **Rear detection (m)** behind it (100 m on a Track day, 200 m in Practice and Qualifying). The real range grows with the speed difference, up to 400 m, and by 30% on a wet track.
  - It yields if the car behind is at least **Follower speed advantage (km/h)** faster (6 / 4) and will catch it within **Rear horizon (s)** (10 / 12).
  - For an AI behind, that speed advantage must also be real: when both cars' usual pace at this point of the track is known and the car behind is not faster there, the AI does not move aside (a closing moment in a braking zone is not enough). Unknown pace still yields as before. You, blue flags, a faster class, flying laps and headlight flashes are not affected. Journal: `cession refusee: <name> ne cede pas a <name> (pas plus rapide ici)`, once per car behind and per episode.
  - The situation must hold for **Confirmation (s)** first.
- **How it yields.**
  - **Yield offset**: 0.65 of the half-width on a Track day, 0.8 in Practice and Qualifying. Reduced to as little as 40% in corners and restored on the exit, always within the real track width.
  - Slowdown while yielding: 6% / 8%.
  - The AI holds the position for at least 1 s, and stays aside after the pass (0.8–2.2 s on a Track day, 0.6–1.6 s in Practice and Qualifying) so the passing car can move back across.
  - With several cars in a train under a blue flag or ahead of a faster class, 1 s is added to let the whole train through.
- **Inviting a pass.** If the car behind stays within 25 m for more than 12 s while the AI yields, the AI slows down a further 10% to invite it past.
- **Letting an AI by yourself**. Move at least 2 m aside in front of an AI (within 40 m): it passes on the side you freed, with no speed advantage needed. In the race and on a track day this works on straights only (Beta 1.62); in practice and qualifying also in gentle corners (up to about 0.4 g), the part of the gap due to the bend itself being taken off. Outside the race, simply slowing down clearly below the AI's own pace there is enough too: it passes you even at a crawl, is never written off after a failed attempt, and the courtesy rule (no counter-attack right after you passed it) no longer holds it back.
- **Timeout.** After **Maximum yield duration (s)** (25 s), the AI returns to its line and ignores that car for 10 s.
- **Rules for each kind of session** (Beta 1.62, for everyone):
  - **Track day:** passes and invitations on straights only; a car that cannot pass keeps about a second behind instead of sitting on the bumper, with a wider margin when it passes; progressive warm-up lap after leaving the pits and a cool-down pace once called to the pits; after an off, an AI waits up to 30 s for a clear track behind before rejoining.
  - **Practice and qualifying:** a yielding car lifts only on a straight outside braking (in a corner it keeps its speed and only moves aside); in a long practice run an AI eases a car past only if it is clearly faster per lap (1.5 %); in qualifying, in the last 600 m of the lap, two cars on an out-lap do not pass each other (never against a car cooling down, slow or damaged); a damaged or very slow car moves off the line for the car coming.
  - **Qualifying:** with a flying car within 2 s the yield starts at once and the offset is kept through the corner; a flying lap spoilt by track limits or a yellow flag is redone instead of the cool-down (its time stays in AC's classification); on the out-lap an AI keeps at least 2 s to the car ahead by easing off early in the lap, never at the end of the lap, and never behind a car of a slower class (multi-class, both cars in a class).
  - **Race:** three blue flags ignored in a row give the AI a time penalty (under **Collisions and blue flags: AI sanctions**); an AI leaving its pit box waits for a car already coming down the fast lane (at most 8 s).
  - Every « straight » rule also looks at the lateral acceleration: a fast sweeper is not a straight.
- **Traffic that flows** (Track day, Practice and Qualifying; the race is unchanged):
  - A yielding AI really lifts: on straights its top speed drops to 15 km/h under the speed of the car it lets by (never below 30 km/h), reached gently at 6 km/h per second (a lift-off, never a brake check), for a follower up to 40 m behind or alongside; the reference is the highest follower speed seen in the episode, so the follower braking to keep its gap never drags the cap down. It is lifted gently too (never below the current speed, rising 8 km/h per second). With two or more cars queued behind it for 3 s, or when the yielding car is already slow (abnormal, or under 60% of its usual or class pace), there is no cap, so a car held under its speed never becomes a jam.
  - The follower commits: while the car ahead is yielding to it, its attempt is not abandoned for *target faster*, *no progress*, *no closing* or *attempt too long*. Closed side, a fast car behind and a stalled side-by-side still end it.
  - The AI refuses to yield only to a follower clearly slower at this point of the track (usual pace more than 3 km/h lower); a similar or unknown pace gets the yield.
  - A car abnormally slow for its class (under 50% of the class pace here) with traffic behind becomes an obstacle to pass even when its own usual pace is not known yet; every car of the queue behind it (up to six cars, each within 60 m of the next) may then go round it or pass it, light braking from AC's gap keeping included (under 30% brake), on straights. Heavier braking still forbids any change of line.
  - The front radar no longer brakes for a car ahead that is moving aside and will be clear of its path at contact (you moving off the line to let it by); a real overlap still brakes. With you at least 2 m off its line within 40 m on a straight, the light braking AC does to keep its gap (under 30%) no longer holds back the pass.
- **Corner-entry priority** (every profile, the race included): when two cars arrive side by side at a corner (braking or turn-in), the one whose nose is ahead by more than 2.2 m has priority. An AI whose nose is behind (you included as the other car) leaves its pass or defence, lifts off gently (never with a car within 20 m behind it), never moves towards the other car and does not attack again for 1.5 s. The decision is made in the first second of the corner, so a pass already alongside in a long curve is not cut. A bend taken flat out (nobody braking, the next known braking point at least 2 s away) is not a corner entry: both cars keep their line there (Beta 2.0.6). Journal: `priorite au virage: A cede a B (nez derriere)`, once per pair and episode (a pair giving way again and again in a jam is logged once); minute summary `priorites au virage cedees N`.
  - Minute summary: `trafic : depassements de voiture lente N (dont de file N), limites de cession levees pour la file N`.
- **Minute summary**: besides `cessions`, `abouties` and `cessions sans passage`, the line gives how the other yields ended (`fins de cession : duree max, jaune, autres`) and the yields refused for lack of a real advantage.
- **Reaction to pressure.** A car sitting within 15 m behind at a similar speed (8 km/h difference at most) is let through after **Pressure duration (s)** (4 s on a Track day, 3 s in Practice and Qualifying).
- **Queues on a track day**:
  - An AI right behind the car ahead (less than 60 m) no longer yields to a car only slightly faster, nor to pressure, nor to an AI's headlight flash. Doing so would slow the whole queue without letting anyone through.
  - It yields as soon as the track ahead is clear, or to a car at least 15 km/h faster.
  - Your own headlight flash is always honoured.
- **Flying laps in Practice and Qualifying** (**Practice and qualifying: flying laps first**, on by default in Practice and Qualifying, never in the Race or on a Track day). As in F1, every car (you included) is either on a flying lap or not: out-lap from the pit exit to the line (one more lap if the line comes less than 30 s after the pit exit), cool-down or aborted lap (below 75% of the fleet's pace there, corrected by the car's own long pace, for 4 s; until the line), in-lap, damaged car.
  - An AI that is not on a flying lap moves aside for the closest flying car behind it within 6 s that is closing in (or within 30 m), like under a blue flag, so it is off the line before the flying car arrives: even with a car ahead of it, a slower car closer behind does not hide the flying one, and the flying AI takes the gap at once.
  - Beta 2.0.6: while the flying car is behind, it keeps its warm-up pace (no speeding up out of a corner), holds its line in a corner and moves aside on the exit, and it keeps yielding as long as that car is behind it and still on its flying lap (no time limit, not dropped while the flying car brakes for a corner).
  - It never attacks a flying car ahead of it (unless invited or that car is abnormally slow), and an AI on a flying lap does not do standard yielding for a car that is not.
  - An AI leaving the pits waits at the end of the pit lane while a flying car reaches the merge (see [Pit exit](#pit-exit)).
  - **Warm-up laps:** on its out-lap an AI drives at a level 12% lower (reached in 3 s, given back within 3 s after the line), on top of the tyre warm-up setting, so warm-up laps are clearly slower than flying laps. It acts through the AI level, so it needs the **General** section ticked. Journal: `tour de chauffe: <name> (niveau -12 %)`. When a yield ends or is refused in these sessions, the journal also says which lap each car was on: `tours de la cession: <name> (tour de sortie), suiveur <name> (tour lance)`.
  - **AI cool-down laps** (Qualifying only, **Qualifying: AI cool-down laps**, on by default): after one or two flying laps in a row (drawn for each AI), an AI drives a cool-down lap at a level 18% lower (reached in 4 s, given back within 3 s after the line), then starts a new flying lap; during that lap it is not on a flying lap and lets flying cars by. Never when less than 2.5 laps of session time remain (based on its last lap, at least 60 s), so the last attempt counts. It acts through the AI level, so it needs the **General** section ticked. Journal: `tour de refroidissement: <name>`.
  - **Practice and qualifying: real AI runs** (Yielding section, practice and qualifying profiles, off by default). The AI drive real runs and go back to the pits between them.
    - **Qualifying:** an out-lap to warm the tyres, one flying lap, an in-lap, then a wait in the box (60 to 150 s) and a new run.
      - The AI get a second flying lap only rarely, when the first one was spoiled.
      - Each run uses the softest dry compound and just enough fuel: out-lap, flying lap, in-lap and a lap and a half of reserve (the consumption learnt in the session first, otherwise the one CSP gives).
      - A run that could no longer be finished before the flag is not started; the AI then stays in its box.
      - The planned cool-down laps (**Qualifying: AI cool-down laps**) are not used while this is on.
    - **Practice:** for each AI and each run, a programme drawn at random:
      - qualifying simulation (soft tyres, low fuel, one flying lap);
      - long run (8 to 14 laps, race fuel, tyre kept);
      - tyre test (4 to 7 laps on another dry compound);
      - fuel test (5 to 8 laps, heavy or light);
      - setup test (2 or 3 laps, then back to the box). AI setups cannot be changed through CSP, so this is only the run-and-stop pattern; no pace change is invented.
      - Every run ends in the pits, and the box wait is 90 to 300 s. A run is shortened so that it never goes past the end of the session; with less than one lap left, the AI stays in its box.
    - **How it works:**
      - The softest compound is found from the tyre names, with the same ranking as the varied starting strategies (SS, S, M, H…, Hyper/Ultra/Extra/Super Soft, Soft, Medium, Hard, Pirelli C1–C6). On a wet track, or when the weather has chosen the tyres, no dry compound is fitted. For a car whose compounds cannot be ranked, the tyre is left as it is, with one line per model in the log.
      - Fuel is set in the box with CSP's `physics.setCarFuel`, and only when the car's consumption is known.
      - The in-lap goes through the usual pit request, with at most 3 cars called at once (a car keeps its place until it reaches the pit lane), never under a red flag or a neutralisation; no box wait is added under a red flag. Nothing is planned during a penalty pass at the box.
      - The 1.58 rule applies: one service per pass through the pit lane.
      - The first run of the session has no box wait; the staggered pit exits handle it.
      - The length of a run is planned from the AI's best real lap of the session (Beta 2.0.6), else from the best real lap of its class (when several classes are recognised) or of the field, never from a lap that includes a wait in the box or a stop; with no real lap in the session yet, from AC's lap times as before.
      - The pit request of the in-lap is lifted 2 s before the end of the box wait, while the car is still held, once AC has finished its service there (repair, refuel, tyres) (Beta 2.0.6); while AC is still at work, it is lifted when the car leaves its box, as before.
    - **Log:** `passage en piste: <name>, <programme>, N tour(s) prevu(s), pneu X, carburant N L, attente N s`, `passage en piste: <name> reste aux stands (plus assez de temps avant la fin)`, `passage en piste: <name>, second tour rapide (premier tour gache)`, `carburant du passage: N L (N L avant)`.
  - You too: on your out-lap or a cool-down lap, the message **Flying lap — <driver> is coming on a flying lap: let them by** warns you when a flying AI is within 3 s behind you and really catching you (once per AI every 30 s).
    - The gap is a time gap measured at the same point of the track (when you passed that point, and when the AI passes it), never metres or km/h, which swing in every braking zone.
    - The AI must gain at least 0.1 s per second over 3 s, or 0.3 s per second over 1 s, and be on course to catch you within 15 s. That has to be confirmed within 6 s of it coming within 3 s of you; a car at your pace, even with ups and downs, is never announced. A car in the pit lane or off the track is never announced either.
    - With the debug log on, an AI that came within 3 s without a confirmed catch is noted once: `tour lance non confirme: <name> (ecart, rapprochement)`.
  - Journal: `cede a <name> en tour lance`, `tour lance: <name> arrive derriere le joueur`, and in the minute summary `tours lances : cessions N (abouties, perdues), attaques retenues, retenues a la jonction, avis au joueur`.
- **Letting an AI past you** (every session, race included):
  - Move at least 2 m off its line on a straight, without overtaking yourself.
  - The AI following within 40 m pulls out on the side you free, even at equal speed, and does not hand the place straight back.

### Blue flags

Section **Blue flags** (sidebar **TRAFFIC**). It is ticked by the **Realistic race** preset. It is never active on a Track day.

- An AI about to be lapped moves aside to let the lapping car (player or AI) through, with a limited loss of pace (a fixed 8% reduction).
- **Blue flag range (m)**: 150 m in the race. It is multiplied by 1.5 for a backmarker two or more laps down, and for a faster class.
- **Side under blue flag**: **Automatic** (from the position of the lapping car, then the free side), **Left** or **Right**.
- **Equal speed**: when you sit within 40 m behind an AI you are lapping, the blue flag stays waved even if you are not faster. The AI keeps its line through the corners and moves over at the exit.
- The log notes each blue flag: `drapeau bleu: X laisse passer le joueur…` (*lets the player by*). If it has not let you by after 3 s, the log gives the reason, gap and speed.
- Under yellow, a neutralisation or a red flag, yielding is forbidden.
- A blue flag only concerns cars a lap down. A slower car on the same lap is simply overtaken.
- In the race (Beta 2.0.6), an AI that has moved aside for a lapping car or a faster class does not come back towards its
  line while a car behind is closing in on that path (`cession: X garde son ecart, Y arrive derriere`), and a car behind
  missed for less than a second is not given up.

- **Between AI** (Beta 1.60): the log also notes blue flags between two AI: `drapeau bleu IA: X laisse passer Y` when the backmarker lets the lapping car by, and `drapeau bleu IA: X devant Y depuis N s sans la laisser passer (reason)` after 3 s. The minute summary counts both. A failed attempt on a car being lapped never suspends further attempts on it.
- **A crawling car** (slow, damaged, well under its class pace) never defends its place; in the race it moves aside like a backmarker (`IA lente: X s ecarte pour Y`).

**Nuanced lapped cars and classes (off by default)** (**Lapped cars and classes: nuanced behaviour**, Beta 1.61):
- A backmarker moves over when the lapping car is really arriving (about five seconds away, or already right behind), no longer on distance alone.
- It never moves over just before a braking point: it waits for the exit of the corner.
- It loses less time when the lapping car is much faster: it only gives the line.
- Two backmarkers fighting each other call a truce until the lapping car has passed both.
- A lapped car that is faster may un-lap itself, on a straight; the car ahead does not defend. A car that has just been lapped does not attack back at once.
- Your own blue flag has two stages (advise, then order) and is not shown in the 30 seconds after a start or restart.

### Headlight flashes and horn

Section **Headlights** (sidebar **TRAFFIC**).

- **No fighting with you outside the race** (Track day, Practice, Qualifying). When you pass an AI, it does not try to pass you back for 20 s, unless you slow down sharply (25 km/h slower). While you are right behind it, alongside, or just ahead after passing it (within 30 m), it eases its aggressiveness. In the race, the AI fights as usual and may defend.
- **Your headlight flashes.**
  - Teach the app your car's flash signal once: **DIAGNOSTICS › Learn headlight flashes (6 s)**, then give several short flashes.
  - Unlearned, ordinary yielding still works. **Horn counts as a flash** (off by default) is the alternative.
- **Headlight flashes** mode: **Never**, **Lapped cars** or **Always**.
  - The default is **Always** on a Track day and in Practice and Qualifying, **Lapped cars** in the Race.
  - Outside the race, an accepted flash makes the AI yield.
  - In the race, **Lapped cars** only targets AI you are lapping, while **Always** counts as a request to pass for every car.
- **Acceptance.**
  - Beyond 60 m you must be at least **Speed advantage for a flash (km/h)** faster (12 / 8 / 15), and able to reach the AI before its yield would end (**Maximum yield duration (s)** minus 5 s). Otherwise it would move over for nothing, give up and then ignore you.
  - Within 60 m, **Close-range advantage (km/h)** is enough (−5 / −5 / 6). Outside the race, stuck right behind at the same speed, your flash is understood: it means “let me by”.
  - The advantage is judged for as long as the request lives, so a flash refused from further back is understood as soon as you close in.
  - **Flash range (m)** is 200 m on a Track day, in Practice and in Qualifying, and 150 m in the Race.
  - A request stays valid for **Request lifetime (s)** (8 s).
  - An AI may miss the first flash (**First flash missed (%)**, 10% / 5% / 10%). A second flash within 4 s is always seen and makes the request urgent.
  - Up to three AI ahead of you react to the same flash, nearest first, 0.5 s apart, to clear a short train.
- **AI-to-AI headlight flashes** (on by default):
  - An AI held up behind a slower car gives it a visible double flash, and that car yields as it would to your flash.
  - In the race, only to lap a car or for a faster class (an LMP1 behind an LMP3, for example). Never between cars fighting for position.
  - Flashes are debounced and rate-limited, and a request reaches at most three cars.
  - Outside the race: after two yields to an AI's flashes in a row with no pass, that AI stops flashing that car for 2 minutes (journal: `appels de phares suspendus`). After an attempt that ended because a fast car arrived behind, or because the AI itself moved aside for one, it waits 20 s before flashing that target again. Race flashes (lapping, faster class) are unchanged.

### Overtaking, defending and slipstream

Section **Overtaking** (sidebar **TRAFFIC**).

- **Overtaking** (app-driven).
  - The AI prepares, pulls out, runs side by side, then moves back across with a margin: two car lengths plus **Clearance after overtaking (m)** (18 / 20 / 10). An occupied side is always respected.
  - Beta 2.0.9: the overtaking AI goes fully beside the car it passes, up to 1 m from the edge of the track (side counted 6 m at most, never on the kerb), and never past the pit lane limit.
- **No lifting for an opponent when a side is free** (Beta 2.0.9, race, outside yellow flags, neutralisations and red flags): an AI catching a slower car keeps its foot down and moves out while a side is free up to the edge, with no following caution. Only when both sides are taken does it keep its distance, and its radar then lifts at 1.5 s from contact (2.5 s before). Under braking, and in the 2 s before a braking point, it keeps its usual distance behind the car ahead. Dirty air in corners is unchanged.
  - With the section off, the AI only overtake their native way.
- **Always looking for a way past** (Beta 2.2.0, race, against other AI; outside yellow flags, neutralisations and red flags).
  - **Flat out until the braking point**: once the first corner is behind them, the AI keep their foot down until their own braking when nobody is straight ahead, and until 1 s before the braking point behind a car in line (2 s before the first corner). They ease off when a queue has already slowed down ahead, and brake at once when the car right in front does.
  - **Beside the queue**: in any corner, an AI held behind a slower car moves into the free lane next to it, as long as there is room on the track (log `virage: … sort de la file derriere …`).
  - **The whole road**: the free places are looked for across the full width of the road (up to 14 m), so the pack can run three or more cars wide where there is room.
  - **The inside**: approaching a corner, an AI in a queue takes the inside when it is free, otherwise any other free place across the track (log `virage: … prend l interieur derriere …`).
  - The room is measured from the real position of the cars. If the lane closes, the AI goes back on its line.
  - **An attack in the tow** goes for the inside before the corner, up to 4.5 s before braking, instead of waiting behind.
- **Overtaking side.**
  - **Opposite to yield side** (consistent on a track day), **Automatic**, **Left** or **Right**. The free side always has priority.
  - **Automatic** works out the side, in the race, from the position of the car ahead and the next corner; elsewhere it is the side opposite to yielding. **Realistic race** sets **Automatic**.
  - In the race, with **Automatic**, when the car ahead is almost on the same line and a real corner comes within about 4 s, the AI attacks on the inside of that corner if the track leaves room there; a side already taken, a car that has moved aside, or no room still decide as before. The session log notes each attack started on the inside.
  - The Track day, Practice and Qualifying defaults are **Left**, matching yielding to the right.
- **When to overtake.**
  - A slower car within **Forward detection (m)** (60 / 50 / 50 m) that the AI will catch within 6 s, with at least **Speed advantage to overtake (km/h)** (8 / 10 / 3). The advantage is adjusted to the driver's confidence, and halved against a slower class.
  - **Held up**: below 93–95% of its own usual pace at that point for **Held-up confirmation (s)**, the AI tries even without a large speed difference.
  - In the race (Beta 2.0.7), an attack started only because the AI is closing in also needs a real gain in time on the car ahead: the time since that car passed the AI's current spot must have shrunk by about 6 m' worth at the AI's speed (about 0.1 s at 220 km/h) over the last few seconds. The gap in metres that shrinks when the car ahead brakes first is no longer enough. Held up, yielding, invitations, slow cars and blue flags are not affected.
  - In the race, the AI pulls out at **Pull-out distance (m)** plus **Pull-out gain (s)** × speed, at most 22 m (at 180 km/h: 8 + 12.5 m).
  - **Slow car ahead** (race): an AI right behind a car running abnormally slowly goes round it at once (log `voiture lente devant: …`). Since Beta 2.0.8, never against an AI it would reach in less than 1 s: at that point the app takes no decision and leaves the AI to AC's own driving.
- **Completing and aborting.**
  - **Chain overtakes** passes a second slower car in the same move if the lane stays clear.
  - **Pause after overtaking (s)** lets the AI settle before the next attempt.
  - An overtake is aborted when the side closes, the target is faster, a fast car arrives behind, the AI stops closing in, or a yellow flag comes out.
  - Outside the race, before the cars are side by side: an attempt that gains less than 3 m on the target in 8 s is aborted (`sans progres`), and an attempt is capped at 15 s unless it gained ground in the last 4 s (`tentative trop longue`). An attempt that keeps gaining, like a slow pass on a long straight, is never cut. Both count as a failure on that car for the wait below. Never against you, unchanged in the race.
  - A target lost from sight for a moment (wheels off the track) no longer cancels the move (1 s tolerance).
  - **Target faster** (and, outside the race, **no progress** and **attempt too long**): when the target pulls away again, the AI leaves it alone for 45 s, then 3 min after a second failure on the same car, then 10 min. Outside the race it no longer flashes that car during the wait, and from the second failure on a quicker usual pace is no longer enough to try again: only a damaged, abnormally slow target or an invitation (the target yielding, or you moving aside) restarts an attempt. The session log notes `depassement suspendu` when that stricter wait starts.
- **Attack push** (race, between AI; Beta 1.63): an AI attacking a car less than about 1 s ahead pushes on the straight and under braking (level +3 %, normal caution) for at most 10 s per attempt, 20 s while it is still in the tow (within 12 m) or alongside; never on the careful first lap, under a flag or against you. Since Beta 2.0.8, under braking (its own or its target's) the normal caution applies only once it is out of its target's line: right behind, it brakes like any follower.
- **No hesitation** (race, Beta 1.63): a car less than about 1 s ahead with room on a side is attacked after 0.2 s, also at a corner exit; an attempt at equal speed carries on, it is dropped only if the gap really grows.
- **Slipstream**: on a fast straight (over 150 km/h) behind a car, the AI lowers its caution after 1 s to use the tow.
  - **Slipstream push** (race, between AI; Beta 2.0.8): the game's slipstream help does not act on AI cars, so the app gives an AI in the tow of another AI a small forward push: up to 0.7 m/s², full within 20 m, none beyond 35 m, kept for 3 s after it pulls out. It works from 130 km/h (200 km/h on a wet track) and stops 2.6 s before the next known braking point (between 120 and 250 m), under braking, in corners, under a flag, and closer than 5 m right behind the car ahead. On the first lap, only once the first corner is behind the car. Never behind you or behind the Safety Car.
  - **No needless lift** (race): an AI does not keep extra distance behind another car when neither of them brakes, no contact is close and the next braking point is at least 2.5 s away. Every other caution stays whole: braking, flags, wet track, pit exit, after a contact, behind you.
  - **Slipstream seeking** (race, practice and qualifying, not track day): on a long straight, behind a car sitting at least 1 m off its lane within about 2 s, the AI moves in behind it, stays in the tow and pulls out late enough to get alongside before the next known braking point, then goes back to its line before the corner. Never towards an occupied side, under a flag, at the start, during the careful first lap, while yielding or braking; in qualifying only on a flying lap, never with a flying car just behind.
- **Defending** (race only).
  - Against a close attacker (within **Defending distance (m)**, 12 m), an AI may cover its line once per attacker and per lap. The probability is tied to its confidence.
  - The move is a single one of at most **Maximum defending offset** (0.35 of the half-width), at least 8 s apart (**Pause between defences (s)**).
  - Never against a car lapping it or from a faster class, never weaving and never under braking.
  - A defence ends as soon as the cars overlap, and an AI never moves towards a car alongside it.
  - Beta 2.0.8: a defence (an ordinary one or covering the inside early) starts only after a real straight (0.3 s at least, never on the brief straight moment between two linked corners), and it ends as soon as the car turns into a real corner: the AI then drifts back to its line instead of holding the defending side through a fast corner. Log: `defense rendue en virage: <name> reprend sa ligne (…)`.
- **Passing aid** (Beta 1.60, off by default; idea from Artood2s). Once an attacker is alongside or about to be, with room, the defender holds its line: it no longer moves across or starts a defence. Between two AI, the attacker also gets a small, short level bonus, and its attempt is not ended by « no progress » for 6 s, so a pass that has room gets finished. Corner-entry priority still decides at the corner. When you are the attacker, the AI holds its line for you in the same way.
- **Room to pass** (Beta 1.60). No attempt starts where the track leaves the AI less than 1.2 m of lateral room (a narrow street section). A slow car and your own invitation are not affected.
- **After failed attempts** (outside the race). Two failures on the same car still suspend further attempts on it for 180 s, but the wait is lifted when that car is caught again at 25 km/h or more (`depassement rejuge` in the log).
- **In the race** (Beta 1.60): the wait after failed attempts is 180 s at most (it was up to 600 s), and a pair is judged again once when the car behind closes at 25 km/h or more.
- **Room.** No attempt starts where the track leaves no room beside the car ahead; when neither side has room now, the attempt may start on the side that opens within 2 s, if that side is free and the straight is long enough to get alongside before the next braking point.
- **Why no attempt.** The minute summary counts the refused starts by reason, once per target: no room, straight too short, pair suspended, first lap, zone, flag, start, corner or braking, direction budget, side taken, corridor taken, not closing, not enough advantage.

**Breaking the tow, dirty air and the last laps** (sidebar **Overtaking**, subgroups *Tow and dirty air* and *End of race*):
- **Breaking the tow** (race): on a long straight (relearnt each session from the AI's own laps, braking zones excluded; nothing on the race's first lap), a leader followed in its slipstream by a direct rival (same lap, same class) makes one move away from the follower, never towards the overtaking side forced by **Overtaking side**, and no move at all if the follower is already clearly on that side. It returns to its line before the braking zone, and ends the move as soon as the follower pulls out. Never when the follower is more than 12 km/h faster, already overtaking or is you; never under a flag, under braking, with a car alongside, near the pit exit (100 m before to 500 m after it), in front of a car that laps it or of another class, and never without room in the anti-weaving budget. Breaking the tow and a defence never both happen on the same straight.
- **Dirty air**: in a corner, within the set distance behind another car and in its wake, the AI lifts the throttle slightly (at most the set percentage) and its usual line variation becomes faster micro-corrections, never towards an occupied side and never counted as a change of side. Off in track day by default.
- **Last-laps urgency** (race): in each car's own last laps (**Last laps concerned**, 3 by default; Beta 1.59: at most 20% of the race and at least one lap, so 2 laps in a 10-lap race; a timed race uses its estimated number of laps; held until it finishes; a timed race includes the lap after the time ends), with a direct rival close ahead or behind, aggression rises step by step (still capped, never above the base under braking or in corners) and the defence triggers from further away. No extra aggression with a lapped car, another class or you just ahead, no defence boost against you, never under a flag.

### Lateral movement, lane holding and anti-weaving

Section **Lines** (sidebar **DRIVING**).

- **How lateral moves are made.**
  - Every lateral move (yield, overtake, defence, avoidance) follows **Lateral movement speed**, **Lateral acceleration** and **Lateral smoothing (s)**, within **Maximum offset** (0.85 / 0.85 / 0.8 of the half-width) and the real track width.
  - Manoeuvres only start where the track is straight enough (**Straight threshold**, with **Yaw rate reference (rad/s)**).
- **Side occupancy always comes first.** If a car occupies the side an AI was moving towards, the AI returns to its line at **Release factor** times the normal speed (2×). Returns to the centre are checked for occupancy too.
- **Anti-zigzag cap**: a manoeuvre changes side (left, line, right) at most 6 times a minute, then the AI drives straight for 20 s. The side counted is the one the manoeuvre aims for, not the target narrowed by the track width in a corner.
- **Caution kept in braking zones and corners**: slipstream, overtaking and following lower an AI's caution on the straights. As soon as the AI brakes itself, or in a corner, its caution is never below its usual level and its aggressiveness never above it; caution comes back within a fraction of a second instead of being carried into the braking zone.
- **Braking added by the app** (front radar) is not the driver's braking: it never stops an AI from pulling out to overtake. The AI's own braking still does.
- **No change of direction under braking** (common racing rule): no lateral manoeuvre starts or continues with the brake pedal beyond 20%, except avoidance and recovery.
- **Anti-weaving.**
  - An AI may change its targeted side (left, line, right) at most six times a minute to manoeuvre. Beyond that, it goes 20 s without manoeuvres, and a single warning is logged.
  - Avoidance of a stopped car, recovery after contact and emergency release are never limited.
  - Following an offset that shrinks in a corner on the same side does not count, and neither does the slow line variation.
- **Left/right reference.**
  - **Track width.** An offset is a fraction of the side it goes to (−1 is the left edge, +1 the right edge). Towards
    the narrow side of the track it is bounded by that side. Towards the wide side (Beta 1.60) the bound is the real
    room there: at most 4 m off the racing line, never closer to the edge than half a car plus 0.5 m, and it closes
    two seconds before the racing line crosses the track. So a car can really move aside where the line runs along
    an edge. The log shows it at the end of each yield and overtake: the offset wanted, the largest offset reached, in metres and with its side, the track widths at that moment, and the lowest bound met.
  - **The set side is a preference.** When the configured yield side has less than 1 m of room and the other side has room and is free, the car yields on the other side (the line says so: `cote regle sans place, autre cote pris`); a pass goes to the side that has room, and no attempt starts when neither has 1.2 m. A yielding car that cannot move aside does not lift.
  - The app follows the CSP SDK convention (offset +1 = right) whatever the sign measured in game.
  - In Assetto Corsa, **DIAGNOSTICS** normally reads *Offset / side sign: -1 / -1*. That is expected.
  - **The app starts from -1 / -1.** On a new installation, or when the direction was never measured, it uses Assetto Corsa's usual direction as a provisional value, so lateral moves are written from the first session (`sens lateral: -1 / -1 provisoire (…)` in the log).
  - **The measurement confirms it.** While the value is provisional, the calibration waits for an AI on a straight, above 60 km/h, with at least 2.5 m of track on each side, no other car within 100 m and another AI lined up about 100 to 150 m ahead. It makes a native +0.5 offset for three seconds, then returns to zero once the side is free, and reads how far that car itself has moved sideways from the racing line. A move of less than 0.5 m gives no result, and neither does a measurement that was interrupted or could not be read in time (the car left the track or entered the pit lane). Without a result it is tried again every 60 s.
  - A result that agrees with -1 / -1 confirms it at once (`sens lateral provisoire confirme par la mesure: -1 / -1`). A result that disagrees is kept only after three identical results in a row; until then -1 / -1 stays in use (`sens lateral: mesure contraire a la convention d AC (…), n sur 3, non retenue`).
  - **Repair on update.** A stored direction other than -1 / -1 is put back to -1 / -1, provisional, at the first launch after the update (`sens lateral repare: -1 / -1 (enregistre …)`). A direction lost on an older installation is put back to -1 / -1 as well (`sens lateral retabli`).
  - **RERUN** (DIAGNOSTICS › Sign calibration) starts again from -1 / -1 provisional; lateral moves keep being written meanwhile.
- **Alternative lines** (Beta 2.2.0; on in the **Realistic race** preset and in **Multi-class endurance** in a race). For each track the app works out an inside line and an outside line, and lines for rain and snow, in the background when the track opens. An AI attacking, defending or side by side with another car takes the line that fits, at a speed suited to it, and comes back to the track's own line for flags, pit stops and the finish. The track files are never modified; the lines are kept in `Documents\Assetto Corsa\cfg\extension\state\AdvancedIA-lines`. It needs a recent CSP version (0.3 or newer recommended).
- **Rear awareness** (off by default). An AI never moves towards the side where a faster car will be alongside within
  1 to 2 seconds. Outside the race it yields sooner to a much faster car, or keeps its line when it is too late to
  move. In the race it defends in one early move, never once the attacker has pulled out.
- **Track zones**: no-manoeuvre zones can be defined per track. See [Track zones and class patterns](#track-zones-and-class-patterns).

### Race start

Section **Start** (sidebar **DRIVING**). Race only; ticked by **Realistic race**.

- **Start delay (s)** (2 s by default): for this time after the start, the app commands no lateral move, yielding, overtaking or avoidance. The AI follow their native line.
- **Full throttle to the first corner**:
  - On the straight there is no start caution and no following caution, so the AI stay close to the car ahead.
  - **Caution at the start** (×1.3) and **Aggression at the start** (×0.8) apply only under braking and in corners, so at the first corner. They relax gradually over **Settling time after the start (s)** (25 s).
  - No overtaking or yielding is commanded during that settling time.
- **AI start** (Beta 2.0.9; standing start only, from the green light to each AI's first braking; Start section unticked: nothing applies):
  - **Normal** (default): an AI behind a slower car keeps its foot down and pulls out while a side is free, with a little more aggression (×1.15) and a little less caution (×0.9). Never during the careful first lap.
    Beta 2.2.0: from the green light to 2 s before the first braking point, the AI stay flat out right behind the car ahead, and go between two slower starters when there is room, even at the same speed.
  - **Aggressive**: on top of that, the whole field runs at the level of the best AI (+2%), with the lowest caution and the highest aggression, quick reactions with no missed start, and extra grip off the line by each AI's skill (+10% to +25%) up to 100 km/h, the first braking point or 8 s. Each AI gets its own settings back at its first braking.
  - **Soft**: more caution (×1.15), an earlier radar, no pull-out, slower reactions and a little less grip off the line (down to -5%).
  - **Pull-out at the start** (Normal and Aggressive): an AI with a good launch stuck behind a slow one pulls out at once on the widest free side, up to the usable edge of the track (never on the kerb), after checking that nobody is beside it, passing on that side or in its path. It gives up if the path closes or a flag comes out, and stops at its first braking (25 s at most).
- **Careful first lap (start and restarts)** (off by default; Beta 2.0.6: starts are more natural without it, and the
  braking points of the first lap are learnt either way, without changing how the AI drive that lap, then used from
  each AI's second lap): when it is on, at the start and at every restart,
  each AI drives its first lap carefully. Gaps are counted in time (same behaviour for F1, GT and road cars); every
  braking zone of the lap is anticipated (braking points learnt from the leading cars, braking of the car ahead; Beta
  2.0.6: at a standing start, until an AI's first real braking, one that takes at least 25 km/h and 15% off its speed,
  the braking point of a brake released for 0.3 s before that is dropped again, so a light brake at the launch is not
  taken for a corner); the
  radar lifts off before it brakes (a full brake only for a contact less than 0.4 s away); no defence, tow-breaking or
  dirty air; overall caution capped, under a yellow flag too (Beta 1.59). Overtakes are no longer held back (same pass
  thresholds as on later laps, close-range attacks under braking allowed), but without the race's straight-line help (no
  slingshot, closing-in or attack push), and an attack still only half across, with its side closed, is given up before
  a braking point (the attacker drops back behind its target). A stopped, very slow or spun car is avoided; a car merely sliding at the pace
  of the pack is not. While it avoids one with a faster car (closing at 15 km/h or more) within 80 m behind it, the AI
  lowers its level more gently (over about 0.4 s instead of 0.15 s), so that car has time to react (Beta 2.0.6). From the green to its first braking (its own, or the pack's just ahead), each AI keeps its grid
  file, flat out, with the slipstream gain (up to +2% level in the tow above 200 km/h, on a straight already learnt in the session) and no braking anticipation. This switch is the only setting of the careful
  lap: the other Start settings only shape the first corner. Beta 1.59: an AI already slower than 70% of its learnt pace
  is no longer slowed further by the careful lap (a car that kept braking behind a slow one ended up almost stopped), and
  the braking-zone caution is ×1.25 (×1.4 before). It ends at the AI's first crossing of the line, when the pack has spread
  around it, or after 3 minutes, then it is released over 3 s.
  - **On a straight** (driver not braking, car straight, outside the anticipation window of a braking point,
    closing slower than 60 km/h): the AI keeps its foot down in the slipstream. In a corner, in the pack (closing slower than
    60 km/h), the radar lift is graded by the time to contact like on a straight (Beta 1.59: no more 30% throttle at once,
    which made nine cars concertina); a real obstacle still gets the full lift. No time-gap caution and no radar caution
    there; the radar lifts only when contact is less than 0.6 s away and no lane is free alongside, by a graded amount,
    and never when the car behind is closer to hitting it than it is to hitting the car ahead. AC's own following brake
    does not make a straight a corner approach; only a free brake marks the pack's first braking point (Beta 2.0.6: at a
    standing start, not a light one released for 0.3 s before it takes at least 25 km/h and 15% off the speed, so the
    cars behind keep their flat-out launch up to the real first braking zone). Each radar lift
    or brake of the start says why in the log.
- **Hold the grid lane at the start** (off by default):
  - Each AI records its position on the grid. After the green light, while a car runs alongside it (and while braking), it keeps that lane instead of cutting across its neighbours towards the racing line.
  - It then joins the line gradually, never towards an occupied side.
- **The front radar** stays very gentle at the start: it only brakes when contact is imminent (less than 0.8 s away).
- **Log lines.** The log measures each start: `depart: peloton a … km/h en moyenne apres … s, … freinage(s) du radar au lancement` (*field speed after the start delay, number of radar brake applications*). It also writes a start report with the lane hold, multipliers, blue flags, radar and each AI's tyres.

#### Formation lap and rolling start

**Race start** (Beta 1.60; SETTINGS › Start; race only). Three choices; **Standing** is the default in every profile and preset, and the rolling start is never chosen for you.
- **Standing**: AC's own standing start, as before. Nothing changes.
- **Formation, standing**: at AC's lights the field sets off for one formation lap in single file, in grid order, at reduced speed (about 100 km/h on the straights). At the end of the lap every car takes its grid slot again and the race starts at the app's lights.
- **Formation, rolling**: the same formation lap, then a rolling start. The green flag is given as the leader comes up to the line; nobody may overtake before crossing the line. In the last straight the cars close up in two staggered columns, one by one: each car sits in the other column, its nose less than 2 m behind the car beside it, and the whole field accelerates together at the green (Beta 2.2.0). If the field is still cut in two by a hole of more than 40 m, one more formation lap is run; a single car left behind simply starts last.

What you have to do: keep your grid place and do not overtake during the formation lap (the usual flag rules apply to you if your profile has them; a better getaway than the car beside you in the first 8 s after AC's lights is not counted). Then follow the panel: your grid slot and the lights, or the green flag near the line.

Good to know:
- AC counts the formation lap as lap 1 and starts its race clock at its own lights: **add one lap to the race**. Pit windows given in percent follow AC's count.
- AC's own jump-start rule applies at its lights (the formation getaway); the app's jump-start rule applies at the standing start after the formation lap.
- Rolling start: the AI drive their first corner carefully even if **Careful first lap** is off, and the green is postponed by one lap if a car is stopped just after the line.
- Standing start after the formation lap: an incident near the pit entry, or of a car in the pit lane, no longer cancels the start (Beta 2.0.4); elsewhere an incident on the way to the grid cancels it and adds a formation lap.
- Standing start after the formation lap (Beta 2.0.4): each car takes its own starting slot again (read on the grid itself at the green flag); the slot of a car in the pit lane stays empty, and a car that lost its place lines up behind the last slot. The AI move to their column gently (about 1 m/s sideways at most), following the slots of that column. Each AI drives right up to its slot (held 0.3 m from the pose recorded at the green flag); on the way its lateral target overrides the game AI's own avoidance and its native aggression is zero, both given back at lights out. Once stopped (within 4 m and 25°, nobody within 3.5 m), it is set exactly on the pose the game gave it for the start, with its wheels straight, before the lights, usually a matter of centimetres; the pose is read back on the car 0.4 s later and corrected if it is off (the lights wait for these checks, 4 s at most). A car more than 500 m from the pack when the grid forms starts from the back of the grid and is not waited for. Journal: `grille: places …` and `grille aux feux: …` (gaps of each AI at the lights). From the end of the formation lap to lights out nobody overtakes, defends or yields, and an AI stopped a few metres short of its slot keeps creeping forward (held there only after 1.5 s still).
- An incident that neutralises the race during the formation lap ends it: the race starts under Full Course Yellow, then with a rolling start at the green flag.
- Not available online, in a replay, or on a track longer than 7.5 km: AC's standing start is kept (one line in the log). If the grid cannot be formed, the formation lap ends with a rolling start.
- With SpotterEngineer: it must know the new start states (`form`, `roll`) to announce them properly; an older version announces a restart lap instead.

Formation lap and rolling start: ideas from Artood2s.

**Realistic starts (off by default)** (section **Start**, Race profile, Beta 1.61) makes every start less uniform.
- Each AI gets its own reaction time, and a few cars (three at most) make a poor getaway: wheelspin, or bogging down. It happens more often in the rain. No car is ever left standing on the grid.
- Formation lap in strict single file (Beta 2.0.4): an AI never gets closer than 6 m to the car ahead of it on the track, whatever its lateral position, so the grid order is kept all lap (inside that distance it only runs slightly slower than the car ahead, so a queue closing up under braking does not grind to a halt); a weaving car freezes its lateral position while another car is level with it. Not during the two-file call of a rolling start. Journal: `tour de formation: file stricte, … rapprochement(s) …`. A car that stays stopped for 20 s with free track ahead of it (stalled, or you waiting) is no longer waited for: the others drive past it and it never leads the lap; it counts again as soon as it moves (`tour de formation: … immobile piste libre devant elle depuis 20 s, la file ne l attend plus`).
- With a formation lap (**Race start**: formation or rolling), the grid leaves row by row, the leader keeps a slow pace out of the grid and before the line so the pack closes up, and the AI weave on the straights to warm their tyres (Beta 2.0.4: decisive moves over about 90 % of the track width, centred on the middle of the track; never in corners or at the pit entry). Before a standing start, near the end of the lap, they also do one to three burnouts with hard braking, then line up straight on their slot (Beta 2.0.4). Behind the Safety Car they weave only while their tyres are below working temperature.
- In a rolling start the pack forms two files during the regroup at the end of the formation lap (Beta 2.0.4), the cars running in tight pairs side by side with a slight stagger and the pack closing up, and the pole car chooses its moment between 300 m and 100 m before the line. Still no overtaking before the line.
- On the app's own grid (after a red flag or a formation lap), jump starts come in three grades: a small movement gives a warning, a jump start the usual penalty, a flagrant one a doubled penalty. Five seconds after lights out, a car that gained no place is judged one grade lower.
- An AI can jump the start, rarely, and only when the jump-start sanction is on.
- AC's own start lights are judged by AC, as before.

### Pit exit

- For 15 s after leaving the pit lane, an AI with a car ahead within 80 m (you included) may only close in slowly: 7.5 to 15 km/h of closing speed depending on its confidence, reducing with distance and negative under 12 m. It also brakes earlier.
- It makes no manoeuvre for the first few seconds, and its lateral offsets stay limited near the pit lane.
- Inside the pit lane itself, no line, speed or level command is sent: the native pit limiter applies.
- The app learns where the pit lane joins the track. Cars moving near the end of the pit lane are seen by the AI on track (forward radar, avoidance); a car stopped in the pit lane, you included, is not.
- **Track day, Practice and Qualifying:** an AI driving out, past its own pit box, waits at the end of the pit lane (10 s at most) while a car on track will reach the merge within about 5 s. In Practice and Qualifying only a car on a flying lap is waited for (see Yielding, *Flying laps*). It uses the same native stop as the hold in the pit box. The first exit of each session teaches the merge point and is not covered.

### Accidents, yellow flags and recovery

Section **Accidents** (sidebar **RACE & SAFETY**).

**Incident detection** (player included):
- A car counts as stopped below 10 km/h for more than 2 s. A spin is confirmed over 0.6 s, and only with a real loss of speed (25 km/h since the slide began) or a car slower than **Obstacle speed (km/h)** (Beta 1.59: a long slide on a kerb or the grass at pace is no longer a spin). Wrong-way driving is confirmed after 2 s.
- An incident ends after 2 s of normal driving, so a slide that settles stays a single incident. A car stopped off track, more than 8 m from the racing line and fully off (four wheels out, or beyond the track edge), counts as cleared after 15 s (Beta 1.59); it stays cleared until it moves or has been back on track for 2 s. Any other car off track counts as cleared after two minutes.
- A stationary grid is never an incident, but a clash at the first corner is.
- A car moving off at the start of a session or leaving the pits only becomes a stopped incident once it has driven. In a queue behind a slow car, only the head of the queue counts.

**Avoidance** (**Avoid stopped or crashed cars**):
- An AI approaching a stopped, very slow, spinning or crashed car slows down and goes round it on the free side. With no clear lane, it slows hard behind it. A car that is clear of its path (no overlap at all) is passed on its line without lifting, even with a car alongside on the other side (Beta 2.0.6).
- A sliding car is an obstacle once its slide has lasted 0.6 s (Beta 1.59: no more swerves for a one-frame slide).
- A slow car (below **Obstacle speed (km/h)**, 25 km/h, for 2 s) is only avoided if the AI arrives at least 15 km/h faster, or if it is an incident. In a traffic jam the AI simply follows.
- A car whose distance from the AI line differs from the AI's own by more than 4.2 m (for example a car stopped wide on the outside of a corner, seen from the straight before it) is not avoided, even when it looks straight ahead (Beta 2.0.6). When either distance is unknown, it is avoided as before.
- Defaults: detection 150 m, level −25%, caution ×1.5, avoidance offset 0.6. A car sideways on the track is avoided even outside the "same direction" neighbourhood. Avoidance is never subject to the anti-weaving limit.

**After a crash:**
- **Recovery after contact**: after a hit (a sharp loss of speed close to a car), the AI drives more calmly for 4 s. If it is almost stopped, it waits before moving off.
- **Crashed AI stop** (off track only; on the track itself the AI moves off at once):
  - After a heavy deceleration with contact, an off or a spin, the AI stays still for 3 to 8 s, like a driver collecting their thoughts.
  - It then waits until no car at speed is within 120 m behind (at most 10 s more).
- **Restart after a crash** (Beta 1.63): an AI stopped in an incident whose engine, suspension and gearbox still work is asked to restart when the track behind is clear (at most 3 times, every 6 s, within 40 s) and is not towed while it tries; once it has moved away it keeps lapping. It is towed only when it cannot go on (engine dead, suspension or gearbox broken, or no move after its attempts). Since Beta 2.0.8, an intact AI still stopped off the track (or more than 5 m from the racing line) 4 s after its first attempt is put back on the racing line 60 m further on, with a little speed, when nobody is about to arrive: out of your sight only, never a damaged car, never under a neutralisation. In a race, after the first lap, an intact AI stopped on the racing line gets a single attempt, then is put back or towed (about 6 s instead of 20 to 35 s). A car at speed now holds it only if it would reach it within 2 s (4 s before), on the first lap too. It also restarts under a VSC, an FCY or the Safety Car and then follows the neutralisation rules; under a red flag the red-flag procedure applies. Before moving off it waits for the cars arriving behind it; since Beta 2.0.8, another crashed car crawling below **Obstacle speed (km/h)** no longer counts as cars arriving, so a group of crashed cars does not keep each other waiting.
- **A car that can no longer drive** (Beta 2.0.6): once an AI is judged unable to drive, it stays so until it is towed, even if it moves off again or crawls; it is towed to its pit box as soon as no car is about to arrive on it (the same check as for a restart), within 3 s. A broken car (engine, suspension or gearbox) in a race with a neutralisation set starts that neutralisation at once (VSC with the F1 rules) when it stands on the AI line (within 2 m; Beta 2.0.8: off the line it only gets a local yellow, since it is towed within 3 s anyway), and retires and stays parked, as before (Beta 2.0.7: also when AC reports the car in the pits a few frames after the tow); an intact car that could not restart is towed without a neutralisation, repaired, and races again. Outside the race it is towed without a neutralisation and repaired in its box. The session log says `IA hors d etat de rouler: <car> retiree de la piste (VSC, depannee a son stand)`. Without CSP's tow function nothing changes.
- **Parked off track** (Beta 2.0.4): an AI stopped off track, away from the racing line, closes its yellow zone after 15 s and is still towed to its pit box after 30 s without moving away (also when it only spins its wheels on the spot); intact, it is repaired and rejoins.
- **Back on track after a tow** (Beta 2.0.6): an AI towed to its pit box by the app, or back in its box without leaving the pit lane, is kept from CSP's AI retirement until it leaves the pit lane (CSP can retire an AI that has stood still for a while and keep it in its box); an intact AI is also kept from it while it waits for the tow, for at most 60 s of standstill. The app releases it once its repair and any wait it set are over. The session log says `IA de nouveau en piste <n> s apres son depannage, <car>` when a towed AI rejoins, or, if it is still in the pits 90 s after the app's last hold, `IA encore aux stands …` once, with the app's and AC's pit requests, the app's stop pulse, AC's repair and CSP's retirement flag. In a race (Beta 2.0.7), an AI that is still in its box 20 s after the app's last hold, with no pit request or repair under way, is woken up like the released Safety Car (no start delay, no forced braking) every 2 s until it leaves; the log says `IA reveillee a son stand …` at the first wake-up and `IA reveillee: sortie de son stand apres <n> reveil(s), <car>` when it leaves. A broken car retired in a race stays parked, as before.
- **Cool-down lap** (race, Beta 1.63): an AI that has taken the chequered flag drives back to the pits at about 70 % of its usual pace, slowing gently, and moves towards the free side when a car still racing comes up behind; everything is given back to AC in the pit lane. Once the session is over, an AI that the game puts back in its pit box in one go (CSP bringing a stuck car back, for instance) stays parked there until the next session instead of rejoining the track at walking pace; if the game releases it from its box, it is brought back and parked again (`apres l arrivee: <name> sortie de son stand, ramenee et garee`).
- **Pit stop for damage** (Race, Practice and Qualifying; never on a track day or in hotlap; off by default).
  - With the switch on, the app also reads AI damage while they drive: one AI per frame, each at most every 2 s. Before, damage was only read below 25 km/h or in the pit box.
  - An AI is called in when its damage stays over one of these thresholds for 3 s:
    - bodywork 150 km/h;
    - suspension 0.08;
    - engine life 700 or less.
  - Guards on the call:
    - never under a red flag;
    - never under a local yellow, a neutralisation (FCY, VSC, Safety Car) or with the pits closed, unless the car is unsafe (suspension 0.3);
    - in the race, never in the last 2 laps;
    - always within the shared pit-call limit, calls already under way included.
  - At its box it is repaired, in the race even without the rule-set repairs; an AI that reaches its box for another reason with damage over a threshold is repaired too.
  - Gearbox damage cannot be repaired in the pits, so it never calls an AI in; it is only written in the log line.
  - One call per damage episode: after a stop, it is called again only if the damage has grown further.
  - Crashed or broken stopped AI are still towed as before.
  - Log lines:
    - `degats: <name> appelee aux stands (carrosserie …, suspension …, boite …, moteur …)`;
    - `degats: <name> attend la fin du drapeau pour rentrer`.
  - The thresholds are estimates, to be confirmed in game (docs/VALIDATION.md).

**Yellow flags** (**Yellow flags (incident zone)**):

- **A car in trouble is attacked** (Beta 2.2.0, race): when every car involved leaves the AI's line clear, the AI keep their pace through the zone and may overtake the car in trouble. Other cars are still never overtaken under yellow. If the track is really obstructed, or a position is unknown, they slow down as described below.
- **Zone.** It runs from 300 m before to 50 m after the incident and is held 10 s after it clears (Beta 2.0.6: not after a car cleared off the track far from the racing line). Overtaking is forbidden from 150 m before the zone, for the AI and for you.
- **Double waved yellow** (incident on the track within 5 m of the AI line, or off the track just beyond the edge on its side of the track: a car stopped, driving the wrong way, or slower than **Obstacle speed (km/h)**, never counted below 40 km/h; Beta 1.59: a car still rolling at pace on the track is a single yellow, with the same first-lap fallback speed; Beta 2.0.6: so is a car on the track more than 5 m from the AI line):
  - A zone delta applies: the reference time is 15% slower than the usual pace, which is the F1 reference for a double yellow. With the Endurance rules it becomes a **Slow Zone** at a fixed 80 km/h.
  - The delta is reset at the zone entry, including when an overlapping single-yellow zone leads into it.
- Single yellow (any other incident: off the track, or on the track more than 5 m from the AI line): slightly reduced pace, with no delta.
- **What the AI do in a zone.**
  - They follow the same reference as you, with a small margin of their own (2–6%). They brake on the approach at a bounded deceleration (**Approach deceleration (m/s²)**, 5 m/s²) and queue behind the car ahead. When they brake anyway for a slower corner between them and the zone, that approach starts after the corner, not on the straight before it (Beta 2.0.6).
  - No overtaking, no yielding, no blue flag and no defending. A manoeuvre in progress completes, unless the cars are side by side.
  - Where no pace is known yet (first lap), the AI are held to the fallback speed (**Double yellow: fallback speed, unknown pace (km/h)**, 50 km/h) or to 35% of their top speed, whichever is higher.
- **For you.**
  - The overlay and the on-screen messages warn you, once per group of incidents (Beta 1.59: a second incident within the zone length of one already announced gives no new notice; zones, speeds, delta and light panels are unchanged). Assetto Corsa's small native yellow flag on the HUD is optional (**AC native yellow flag on the HUD**, off by default), and it never covers a blue, white, black or chequered flag.
  - On an equipped track, the trackside light panels turn yellow too (see [Track light panels](#track-light-panels)).
  - **Your car is never speed-limited**: the delta time judges your pace.

**Difficult spot** (Beta 1.59): when three different cars have an incident within 100 m of each other in five minutes, the
spot is marked (`point difficile: … m`): the AI drive there with 15% more caution and start no overtake within 100 m of it.
It is forgotten after 10 minutes without an incident in a race, 30 minutes elsewhere. Never armed by the start, a restart or
the first lap (a first-corner pile-up), and at most a quarter of the lap is covered. Beta 2.0.6: cars that stop or
spin behind an incident still in progress (within 100 m of that car, up to 20 s after it began) count with it as one
incident.
**Danger zone** (Beta 1.63, Accidents section): a difficult spot also caps the AI's speed there, from 150 m before it to
100 m after it, at 4 % under the pace each AI learnt at that place (`zone dangereuse: … m`); after two more incidents
close by, 7 % (`zone dangereuse relevee`). Some tracks have an AI line too fast for some cars in one corner; the cap stops
the whole field going off there one after another. Never your car, never elsewhere; with the track memory on, a spot
kept for the track (caution zone) gets the first level from the start.
Beta 2.0.6: no difficult spot and no danger zone is set where the AI are flat out, that is where the pace the field
learnt shows no corner and no braking from 150 m before the spot to 2 s past the capped stretch, and no slower corner
they are still accelerating out of (`zone dangereuse refusee: … m`). A danger zone kept for the track at such a place
is ignored once the AI have learnt the places just before and after it (`zone dangereuse gardee ignoree: … m`): the AI
never learn their pace under the zone's own cap, so the stretch it slows down is judged from those places and from the
speed recorded at the zone (a corner if that speed is more than 10 % under the pace before it). The same goes for a
zone kept after a start, first-lap or restart pile-up, and for a new incident next to a kept zone. An ignored zone no
longer slows anyone, no incident is counted into it, and it leaves the track's file after five launches without an
incident, like any quiet zone.
Beta 2.0.6: a danger zone kept for the track (or after a start, first-lap or restart pile-up) slows the AI only at the
start, on the first lap and at restarts, the same window in which such zones are kept; after it there is no cap at all,
so no more slowdowns at the same places lap after lap. The zone is still counted and kept for the next start, and the
AI still do not learn their pace inside it once it has a recorded speed; just past the zone the cap no longer tightens from car to
car. A difficult spot found during the race still caps its zone as before.
Beta 2.0.6: the speed a kept zone uses at the start is measured on later laps where the AI drive freely past it (the
median of three passes outside the start window, never a car's first pass), never on the lap of the incidents
(`zone dangereuse gardee: … m, vitesse de repli … km/h`); until then it caps only where a pace is known, except at the
start where the zone is born: there it uses the pace of the field at that spot, for that start only (never saved).

**Recovering stopped cars** (consistent with the racing rules):
- **Alone on the track under a local yellow** (no rule can follow from it): the AI is returned to its pit box after 8 s, or after 3 s if it is broken (suspension, engine or gearbox out of use).
- **While race control decides**, it stays put: 20 s, or the major-incident delay plus 5 s. That covers three cases:
  - a neutralisation is chosen for the major incident (VSC, FCY, Safety Car);
  - several cars are involved on the track (red flag or Safety Car escalation possible);
  - a neutralisation is already in progress.
- **Off track** (gravel, wall): returned after 30 s (20 s under a neutralisation), never while it is waiting to rejoin. These 30 s count the time without moving more than 15 m, so a car spinning its wheels and rocking on the spot in a gravel trap is recovered too.
- An AI still rolling and making progress, even at walking pace, is never recovered: it rejoins or drives to the pits.
- A recovery is not counted as a pit stop, except under a red flag where every car goes in. AC resets the car on its return to the pits, which also clears its damage.
- An AI whose stop is requested and that is moved to its box by AC or CSP is serviced there, and that stop counts (Beta 1.58). A recovery by the app is still not the stop: the car is called again once it is back on track.
- Beta 1.59: a pass through the lane is served only once the car has really stopped in its box; a box touched while still rolling is the same arrival (the service is still allowed, the stop never counted twice).
- One service per pass through the pit lane (Beta 1.58): a car back in its box without having left the lane gets no new tyres or repairs, and AC's pit request is lifted inside the lane once it has been serviced. Before, a car could be serviced again and again until the end of the race.
- Safety net for the mandatory stop: an AI serviced twice during its request without the stop counting is no longer called for it in that session (`arret demande abandonne: <name>, servie N fois sans arret compte`).

### Delta time, penalties and AI sanctions

**Delta time** (used under VSC, FCY, Safety Car until you reach the queue, red flag until the pit lane, and double waved yellow):
- The delta compares your time with a reference: your usual pace at each point (the faster of your own and your class's), slower by a percentage that depends on the situation. The defaults are:

| Situation | Reference slower by | Fallback where no pace is known |
|---|---|---|
| Double waved yellow | +15% | 50 km/h |
| VSC | +30% | — |
| FCY (base rules) | +50% | 80 km/h |
| FCY (GT and Endurance rules) | +150% (≈ 80 km/h) | 80 km/h |
| Red flag | +60% | 80 km/h |

- It starts at +1 s when the flag is triggered and never exceeds +3 s, so there is no credit for flooring it afterwards.
- It always allows braking at the approach deceleration from your speed at the signal, after a 2.5 s reaction: braking normally from 250 km/h is never penalised.
- It is judged at each mini-sector (about every 250 m) and at the exit of a double yellow zone. Going a bit faster, then slower, evens out, as with the F1 delta. It is not an 80 km/h limiter.
- The overlay shows it large: green when positive, flashing red when negative. **Delta: beeps** adds F1-style beeps.

**Player penalties** (**Player penalties under flags**; Practice, Qualifying and Race, never on a Track day or in Hotlap):
- **Negative delta**: crossing a mini-sector, or the exit of a double yellow, with a delta below −0.50 s (**Delta: mini-sector tolerance (s)**).
- **Overtaking under flags**: in a yellow zone or the 150 m before it, under a neutralisation or under a red flag.
  - Not counted: passing a car that has crashed or only just moved off again, is stopped or very slow, in the pits, off track, or serving a sanction. Places gained through the pit lane do not count either.
  - An overtake already side by side when the flag comes out may be completed.
- **Giving the place back.**
  - An overtake made within 10 s of the flag (while braking) is forgiven if you give the place back, even after the flag has ended. The overlay shows *GIVE THE POSITION BACK TO … (… s)*, with at least 5 s to do it.
  - In a local yellow zone (Beta 2.0.4), every overtake leaves you at least 5 s to give the place back before the penalty, and the panel shows it inside the zone (journal: `place a rendre: …`). Under a neutralisation or a red flag, an overtake after those first 10 s is penalised at once.
  - The AI you passed does not queue behind you; it comes back past. Retaking a place an AI gives back to you is not an overtake.
  - Any car passed illegally, AI or you, may retake its place without sanction while the flag lasts.
- **After the Safety Car**: no overtaking until you cross the line.
- **Red flag**: restarting outside the pits is penalised.
- **Pit requests ignored by the game** (Beta 2.0.4): an AI that keeps a pit request for 5 laps without entering the pits is reported in the journal (`arret demande ignore par le jeu: …`) and in **HOME › TO CHECK**, and the app stops asking it for the session (no penalty). This comes from the game side (CSP or the track); try a newer CSP version.
- **Mandatory stops**: a stop missing when the window closes is penalised, except when the pits are closed at that moment (neutralisation): you could not stop any more, so there is no penalty (Beta 2.0.4).
- **The sanction.**
  - AC adds no time to the classification, so the penalty is a native **throttle cut** (5 s, **Penalty: throttle cut (s)**). It is announced on screen and on the overlay, and logged. It needs race settings that allow AC's throttle-cut penalty.
  - Beyond **Offences allowed before disqualification** (5), you are disqualified with AC's black flag, in a race only: in practice and qualifying you keep getting the throttle cut. The overlay shows your count, and its black flag says *Disqualified: 6 offences*.

**AI sanctions** (**AI sanctions under flags**; Practice, Qualifying and Race):
- An AI that overtakes under yellow, a neutralisation or a red flag lifts off for a few seconds. There is at most one sanction every 20 s, and a car that went off track during the pass does not count.
- When a neutralisation or a red flag starts, an AI that passes during the braking lifts off clearly to give the place back. It is only sanctioned if it keeps the place.
- Beta 1.63: under a VSC, Safety Car or FCY, an AI that passes is first told to give the place back (up to 16 s, 30 s before Beta 2.2.0) and is only sanctioned if it keeps it. In a local yellow zone the same applies on the careful first lap, or when the car passed is avoiding or much slower (under 70 % of the passer's speed).
- Beyond the allowed number of infringements, the AI is disqualified, returned to its pit box and parked until the end of the session (or of the race, when the next race begins in the same session: it races again, Beta 2.0.6).

**AI sanctions** (sidebar **Sanctions**, section **Sanctions**; everything in Race; in Practice and Qualifying only track limits, wrong way, notices and, with **Collisions and blue flags: AI sanctions** on, warnings for contacts; never on a Track day or in Hotlap; never you, whom AC sanctions itself, unless you choose **Your track limits handled by the app** below). AC cannot give its own penalties to an AI nor change its results: everything below is applied by the app, and time penalties exist only in the app's **corrected classification**.
- **Track limits** (three wheels or more off for 0.3 s, at 40 km/h or more, without a spin, not under a yellow flag, not while the app itself moves the car aside; Beta 1.63: not with another car right beside or within 8 m, nor on the careful first lap): in Practice and Qualifying the lap is invalidated in the app (journal and Diagnostic; AC's lap times and grid do not change), and the next lap too in the last sector. In the race: warnings (3 by default), then a time penalty for each further off; these time penalties never lead to a black flag. A place where three different AI go off within 5 minutes is the AI line itself leaving the limits: it is ignored, the warnings already given there are taken back, and it is forgotten after 30 minutes without an off.
- **Corner cut with a time gain** (race): an AI that gains 0.3 s or more on its learnt pace gets a throttle cut (5 s by default), lowered gradually to 35 % (never to zero), only on a straight (lateral acceleration at most 2 m/s²), without braking, above 80 km/h, not in the 3 s after rejoining or leaving the pits, never with a car behind closer than 30 m or 4 s at its closing speed (then not before 50 m), never under a flag. With no safe moment for 90 s it becomes a time penalty.
- **Procedural offences** (race): jump start at the app's standing start (a held movement of 0.5 s, counted once), pit-lane speeding, crossing the pit-exit line. Penalty: drive-through (default), stop-and-go (a drive-through when the app cannot hold a car at its box) or time penalty.
- **A car in trouble may be passed** (Beta 1.60). Under a yellow flag or a neutralisation, a car that was already a slow obstacle, or that has run for 3 s under half the pace it could hold there with nobody ahead of it, may be passed by the AI and by you without a sanction; the queue does not form behind it. Log: `voiture en difficulte: <name> (N km/h, M km/h permis), depassement permis sous drapeau`. Under a red flag too (Beta 2.0.6), except from 250 m before to 150 m after the pit entry, where every car slows to come in (and not at all when the pit entry is not known); never on a relaunch or formation lap, in a slow corner or when the car's usual pace there is unknown.
- **Serving**: the AI is called in once the race has run 30 s, with the pits open and no red flag or neutralisation, never while another stop is wanted (rule, strategy or weather stop: the penalty waits for it), and within the shared pit-call limit. The penalty pass has no tyres, no repairs, no fuel and no wait (stop-and-go: the stop time) and is neither a mandatory stop nor counted as a stop, and does not restart the maximum-stint clock; AC's AI still stops briefly at its box. Not served within the set laps (the lap of the notice and laps without a chance to serve do not count): black flag; if no AI at all has entered the pits after two laps of calls (a track whose pit lane the AI never take), a time penalty instead. Too few laps left to serve: added to the result.
- **Black flag**: wrong way for 5 s at 20 km/h or more (not off the track nor during a spin), an ignored penalty, or too many penalties. The AI is brought back to its pit box and parked there; it is never parked on the track.
- **Give the place back** (race): an AI that passes a car of the same lap while off the track, or within 3 s of rejoining, lifts off to let it back past within 15 s (never below that car's speed minus 25 km/h nor 70 % of its own pace); otherwise a time penalty. Cancelled under a yellow, red or neutralisation, or if that car pits, crashes, is lapped, has a blue flag or crawls.
- **Corrected classification**: the places of AC's finished cars are redistributed in corrected order (time added); Diagnostic block « AI RACE », the journal line `classement corrige` (written when it changes) and the race recap line « Corrected classification: P<n> » when your place changes. Nothing is shown when nobody has a time penalty.
- **Notices**: penalties, throttle cuts and places owed on the overlay (one every 6 s at most; black flags always, with priority). Each one has its own overlay panel: a badge with its code (DT, SG, +N, CUT, POS; the black flag square for a black flag), the driver's name, the sanction and its reason, and a label on the session line. It takes the band only when none of your flags is shown; otherwise it is written on the session line.
- Unticking the section or the switch of a penalty's source during a session cancels what is under way.

**Your track limits handled by the app (optional, off by default).** For players who find AC's own track-limit penalties too harsh (one off is enough for AC to penalise you).
1. In Content Manager, switch AC's penalties off (**Penalties**), otherwise AC and the app both penalise you. When **Your track limits handled by the app** is on and AC's penalties are still on, the app warns you once per session: a line in the session log, a HOME warning and an overlay notice. It keeps applying its own rule.
2. Tick **Your track limits handled by the app** in the **Sanctions** section of the Practice, Qualifying or Race profile.
- **Same rules as the AI**: at least three wheels off for 0.3 s, at 40 km/h or more, no spin or contact just before, not under your yellow flag, a red flag or a neutralisation, nothing in the first seconds of a race, nothing in the pits. The place where the AI line itself leaves the limits is not ignored for you (you choose your own line), and your offs never count towards finding such a place.
- **Practice and Qualifying** (**Your offs in practice and qualifying**): **Lap invalidated in the app** (default; journal, DIAGNOSTICS and an overlay notice, the next lap too in the last sector) or **Warning only**. AC's lap times and grid never change: CSP cannot do it.
- **Race**: **Warnings before a penalty** (shared with the AI, 3 by default), then on each further off **Your race penalty (track limits, contacts)**:
  - **Time penalty** (default): **Time penalty (s)** added to the app's corrected classification and the race recap; AC's own classification does not change.
  - **AC throttle cut**: AC's native throttle-cut penalty for **Time penalty (s)** seconds. AC only applies it with some race settings; if CSP refuses it or it is not written within 2 s, the app gives a time penalty instead and never writes the throttle cut afterwards.
  - Track-limit penalties never count towards the black flag.
- With you at the wheel, the app never drives your car: the time option writes nothing to it, and the throttle option is AC's own penalty, as for the flag rules.
- Notices are on the overlay's session line (always, even with **AI sanction notices on screen** off). The race recap adds *Track limits: N warning(s), +N s* when you got some.

**Escalating penalties (optional, off by default).** With **Escalating penalties for repeat offences**, each further track-limits time penalty of the same car (AI or you) adds **Increase per repeat (s)** (5 s): 5, 10, 15 s and so on, up to **Maximum penalty per off (s)** (30 s, never below **Time penalty (s)**). It applies to track limits only (not corner cuts, procedural offences or places to give back) and never leads to a black flag. The journal line ends with `, recidive N`.

**Race report (optional, off by default).** With **Race report (CSV file)**, the app writes `Documents/Assetto Corsa/logs/AdvancedIA-race.csv` once per race: when every car still racing has finished, or 90 s after you finish. A session change or unloading the app during a started race writes a partial report (`complete=0`); so does a new race in the same session (AC's restart, or an online server's next race) when the previous one's report was still awaited, and the new race then gets its own report (Beta 2.0.6). The five latest reports are kept (`AdvancedIA-race.csv`, then `.1.csv` to `.4.csv`).
- Comma-separated (RFC 4180: a field holding a comma, a quote or a line break is quoted, quotes doubled), UTF-8.
- First line: `# AdvancedIA <version>, <date>, <track>, <laps or minutes>, complete=<0|1>`. Then a header and one row per car, in corrected order, cars that did not finish last.
- Columns: `corrected_pos`, `ac_pos`, `driver`, `car`, `class` (class rank in multi-class races), `laps`, `finished`, `player`, `track_warnings`, `track_penalties`, `track_time_s`, `laps_invalidated`, `throttle_cuts`, `drive_throughs`, `stop_and_gos`, `served`, `unserved_added_s`, `give_back_owed`, `give_back_given`, `time_added_s`, `black_flag`, `contacts` (contacts where the car was judged at fault, Beta 1.60).

**Collisions** (Beta 1.60, optional, off by default; SETTINGS › Sanctions).
- **Collisions: blame and AI sanctions.** (Beta 1.63: a nudge under 8 km/h of difference, or a first-lap contact under 30 km/h, is nobody's fault unless a car loses control.) In a corner the car whose nose is behind is at fault; on a straight, the car that hits from behind, or the car that moves across. When it is not clear (start, a car already stopped, spun or off the track, a pile-up, a light rub, noses level, red flag or neutralisation, pit lane), it is a racing incident and nobody is penalised. An AI at fault gets warnings, then a time penalty on the corrected classification, or a drive-through when the other car is out. Practice and qualifying: warnings only.
  - A time penalty or a drive-through given to an AI for a contact counts towards its black flag, like its other sanctions (track-limit penalties do not).
- **Collisions: you are judged too** (race only). The same rules for you: two warnings on the overlay, then **Your race penalty (track limits, contacts)**. Never a black flag or a disqualification, nothing else is done to your car, and AC's own classification is never changed.
- A contact is judged six seconds after it happens, so that its consequences count: it is serious when the other car spins, goes off or loses two places. Every verdict is written to the log (`responsabilite:` and `incident de course:` lines; `blame:` and `racing incident:` in English).

### Racing rules and rule sets

Tab **RACING RULES**.

**Choosing the rules.**
- At the top left, **Racing rules on** switches the rules on or off for the profile shown.
- **On HOME** (Beta 1.59), under the built-in presets, **RACING RULES** offers the same rule sets in one click, with the active one named (or *Custom*). The choice is the same as in the RACING RULES tab and is written to the log (`regles de course: … (changement)`). It is locked while a race is running (*locked during the race*).
- Under **CHAMPIONSHIP RULES**, pick a family, then a season or a series: **Base rules**; **F1** (2025, 2026, their Sprint weekends, 2027, 2024, 2018, 2015, 2011, 2010, 2007, 1993–2006 and 1950); **GT** (Sprint, Endurance, GT World Cup); **Endurance** (WEC, Le Mans). A rule set applies to the **Practice**, **Qualifying** and **Race** profiles together. GT and endurance rule sets also set the race start to a formation lap and a rolling start; going back to F1 or the base rules gives the standing start back. The Track day and Hotlap profiles are never changed by a rule set; while one of them is shown, the highlight shows the Race profile's rule set. **Mandatory stop in the race** and **Safety Car** stay off there and ignore clicks, since they only act in the race: set them from the Practice, Qualifying or Race view.
- The values were checked against the official texts: FIA Formula 1 Sporting Regulations (2007, 2010, 2011, 2015, 2018 and 2024 to 2027), FIA WEC 2026 and 2027, FIA GT World Cup 2026, GT World Challenge Europe 2026 and Le Mans 24 Hours 2026. F1 1950 and 1993–2006 are approximations.
- **Qualifying: official format of the rule set** (Qualifying profile, on in the **Flying-lap qualifying** preset; nothing changes with the **Base rules**) runs the session in the real format: Q1/Q2/Q3, sprint qualifying, Hyperpole or the GT formats. It also needs the real AI runs. The session must be long enough: about 15 to 30 minutes for F1 depending on the length of the lap, less for GT. Too short, it stays an open session and the Home page says so.
- The session presets set the rules too when you click them: **Free practice**, **Flying-lap qualifying** and **Realistic race** bring the **Base rules** for the whole weekend, and a custom Practice, Qualifying or Race preset brings its own. **Multi-class endurance** applied to the Race profile sets the **Endurance** rules. Applied by **Built-in preset for the session detected**, they keep the rules already chosen.

| Rule | Base | F1 2025 | F1 2026 | GT | Endurance |
|---|---|---|---|---|---|
| No change of direction under braking | yes | yes | yes | yes | yes |
| Double waved yellow (incident on track) | delta +15% | delta +15% | delta +15% | delta +15% | Slow Zone 80 km/h |
| Neutralisation after a major incident (car stopped 15 s on the AI line, or several cars) | local yellow zone | VSC (delta +30%, end announced 12 s before the green) | VSC (same) | FCY at a fixed 80 km/h | FCY at a fixed 80 km/h |
| Safety Car if the incident escalates (on by default in the race) | yes, from the local yellow zone | yes, after the VSC | yes, after the VSC | yes, after the FCY | yes, after the FCY |
| Pit lane closed under neutralisation | no | no | no | no (open under FCY, SRO rules) | under FCY and for 3 Safety Car laps (2 after an FCY of at least one lap) |
| Red flag on a pile-up (3 cars), real restart (also in practice and qualifying) | yes | yes, tyres changed | yes, tyres changed | yes, no work on the cars | yes, no work on the cars |
| Restart after a red flag in the race | rolling (RS) | standing (SS) from the grid | standing (SS) | rolling (RS) | rolling (RS) |
| DRS one leader lap after the start, a Safety Car or a red flag; off in the rain and under flags | yes | yes | active aero with no wait | yes | yes |
| Mandatory stop in the race | follows the race distance (see below) | in every dry race, whatever the distance (FIA Sporting Regulations): two different dry compounds over the race, no pit window; a stop under VSC, Safety Car or red flag counts, as in real F1 (waived if the race turns wet or lasts fewer than 5 laps) | same | on for races over 100 km (see below), between 25 and 35 min of a one-hour race (42–58%), no minimum time | none imposed; stints of 50 min max |
| Repairs at every stop in the race (3 s plus damage, 60 s max) | yes | yes | yes | yes | yes |
| Fuel at enforced stops | refuel at the stop | race fuel from the start (refuelling banned since 2010) | same | race fuel from the start (no refuelling in GT World Challenge Sprint) | refuel at the stop |
| Overtake Mode (within 1 s at the detection point, end of lap) | — | — | the car’s electric mode, or +2% level on the straights of the next lap | — | — |
| Emulated BoP, Pro-Am ratings | — | — | — | yes | yes |
| Slower class with a predictable line | — | — | — | — | yes |

**Rules that always apply** while the racing rules are on: one defence per straight, never a move towards a car alongside (one car width), and the defence ends as soon as the cars overlap.

**Race-only rules.** Neutralisations, mandatory stops and Overtake Mode only apply in the race. Picking a rule set leaves the mandatory stop at its default: it then applies only to races over 100 km, until you set the switch yourself (Beta 2.0.3). Exceptions: the F1 rule sets, whose two-dry-compound rule applies in every dry race of 5 laps or more, as in the FIA Sporting Regulations; WEC, Le Mans and the GT World Cup, which impose no stop; GT Endurance, with two mandatory stops in a race of three hours or more. The other rules apply in every profile where the racing rules are on (red flags: Practice, Qualifying and Race).

Emulated BoP (**BoP: pace evened out within each class**): within each class, the AI level slowly converges towards the class median pace, by at most ±2%, updated every minute. Car weight and power are never changed.

Pro-Am ratings (**Pro-Am driver ratings (Bronze to Platinum)**): each AI gets a rating (Platinum, Gold, Silver or Bronze) that stays the same all weekend. Lower ratings are up to 4% slower and slightly more careful.

**The two independent switches.**
- **Mandatory stop in the race** and **Safety Car** sit under **Racing rules on**. They are set for Practice, Qualifying and Race at once, and show the Race profile's state.
- Clicking a row's **title** shows its settings on the right without changing anything. Only its pill toggles the option.
- Each rule set gives them their starting state. Changing them keeps the rule set highlighted.

**Reset · …** (the button names the rule set, for example **Reset · Base rules**) re-applies the highlighted rule set (or the closest one if you edited it), switches included. Your preferences and the Safety Car model are kept.

The 50-minute Endurance stint is an approximation: the WEC limits stints through the BoP energy allowance.

### Neutralisations: FCY, VSC and Safety Car

Race only. A car stopped on the AI line for longer than **Major incident: car stopped on track (s)** (15 s), or several cars stopped on the track, is a major incident and triggers the neutralisation set under **Neutralisation after a major incident**:

- **Local yellow zone** (base rules): the yellow zone only.
- **FCY: whole track**: the whole circuit runs to the FCY delta, with no overtaking.
- **VSC: reduced pace**: the whole circuit runs to the VSC delta. The end is announced 12 s before the green (**VSC ENDING**).
- **Safety Car**: the Safety Car comes out straight away, if a car is chosen and on the grid (otherwise FCY).

A broken AI judged unable to drive on the AI line is the exception (Beta 2.0.6; Beta 2.0.8: on the line only): it starts the neutralisation at once and is towed within 3 s (see *A car that can no longer drive*). A car stopped off the AI line only gets a local yellow (double when it is on the track within 5 m of the AI line, or just beyond the edge on its side of the track) while the app tries to restart it or tows it away. If it is still there 30 s after the major-incident delay, it counts as a major incident too. Under a VSC, FCY or Safety Car already running (Beta 2.0.6), such a car still waiting (those 30 s, or the app's restart attempts) keeps the neutralisation going, so the green never comes a few seconds before it counts as a major incident; an announced VSC ending is called off (`fin de VSC annulee: nouvel incident`).

An FCY lasts at least 30 s from its start (**Minimum neutralisation time (s)**) and ends 10 s after the track is clear; a VSC (Beta 2.0.8) ends 10 s after the track is clear, with no minimum length, so a car already towed away gives a short VSC. After an FCY or a VSC, racing resumes immediately, with no DRS wait. The panel and messages announce each phase: *Full Course Yellow*, *Virtual Safety Car*, *Green flag*…

Safety Car escalation (**Safety Car if the incident escalates**, on by default in the race with every rule set):
- The set neutralisation responds first. If the incident escalates, the Safety Car is deployed instead, as race control would decide. Escalation means at least 3 cars stopped on the AI line at the same time (cars stopped off the line still bring the VSC or FCY), or, under a VSC or an FCY, a car stopped for 60 s longer than the major-incident delay (a long recovery).
- With the local yellow zone (base rules), the Safety Car comes out directly when 3 cars are stopped on the AI line at the same time.
- The red flag (3 cars) still takes priority.

**The Safety Car car.**
- **Choosing the model.** Under **RACING RULES › Safety Car** you can pick the model from the car database (**Filter the car database**, **Pick from the car database**, listed as "name (folder)") or type its folder. The default is the **Ferrari 458 Italia Stage 3** from the base game (`ferrari_458_s3`).
- **It must be on the grid.** AC cannot add a car during a session, so add it to the grid in Content Manager. The Racing rules tab warns you during a race if it is missing. Without it, the VSC or FCY carries on.
- **Held when not needed.** It is returned to its pit box in every session and held there by AC's own pit wait (start delay and brake counter, renewed every second), never parked without a driver, so that it can drive out by itself when released. If it leaves its box, it is brought back (at most every 10 s); after two such escapes it is parked without a driver as before. Spare Safety Cars stay parked without a driver.
- **Several cars of that model** (Content Manager's random "Manual" grid):
  - The one in a livery whose name contains "safety" (for example `Safety_Car`) is the Safety Car. Failing that, the first one is, and the app gives it that livery.
  - The others stay parked in the pits and never race, but they appear in the driver list and classification because AC loaded them. A "Custom" grid in Content Manager lets you add just one without reducing the number of opponents.
  - Safeguard: while you have not picked the model yourself, several Ferrari 458 S3 on the grid are competitors, and only one in a safety livery becomes the Safety Car.
- **One-make race** (the model is the whole grid's, or yours): no competitor is removed. Only a car in the safety livery becomes the Safety Car; otherwise the app falls back to FCY.
- **Livery.** A livery applied by the app is given back when the car stops being the Safety Car, and when the app unloads.

**A Safety Car period.**
1. **Called.** The field goes under the FCY delta (never above 90 km/h) while the car stays parked 10 s.
2. **Out of the pits**. Released in its box, it drives down the pit lane and joins the track by itself. When the pit exit is known it is released once the leader is about 20 s from it, so that it emerges just ahead of the leader (at most 90 s after the call); otherwise right after the call time. Log: `voiture de securite: liberee, sort par la voie des stands`, `sortie de son stand`, `sortie en piste devant <name>`, then `en tete de la file` once the queue has formed. After a red flag it leaves first and the AI follow 3 s later, in the frozen order; you are told to wait until then.
   - **Fallback: placed on track**, if it is still standing in its box 10 s after its release (40 s if it is moving) or has not left the pit lane within 45 s, never within your sight (at least 800 m ahead of you, 300 m behind). AC's AI never drove the Safety Car out of its pit box, so the app places it on the track through CSP (the same method as spreading the AI on a track day), 200 m ahead of the leader, on a point with no car within 80 m. The FCY continues until it is on track. If it cannot be placed within 15 s, the neutralisation continues as an FCY (logged).
3. **On track.** It runs at 80 km/h while the first car behind it is more than 120 m back, then **at its own free pace**, as fast as its AI drives (there is no speed setting any more). It is only held back when the field could not follow it: never faster than the pace of the car right behind it, slowed by 25%. A car that is not in the queue yet catches up at its own pace slowed by 10%, then the AI run in single file without overtaking.
   - **Nobody passes the Safety Car.** A car behind it or alongside it is held at its speed (a little below when alongside). An AI that gets ahead of it anyway must give the place back (it runs below the Safety Car's speed until the Safety Car is ahead again, at most 60 s). Beta 2.0.6: it is sanctioned like a pass under neutralisation only if it has not given the place back within those 60 s; a place given back, or left because the Safety Car stays held behind it, is not sanctioned. Log: `voiture de securite: doublee par <name> a X m, place a rendre`, `place rendue par <name>`, `place non rendue par <name> (delai depasse)` (sanctioned), `retenue derriere <name> qui l a doublee, place laissee`. A car that is ahead of it without having passed it (the Safety Car was placed behind it) is only noted: `<name> roule devant elle`.
   - **Bounds of the free pace** (Beta 1.60): when the pace of the car behind is not known yet (first laps), the Safety Car is not capped; the change between 80 km/h and the free pace has a margin (slow above 120 m, free below 80 m) so it does not toggle; near an incident still on the track it is held to 120 km/h. A car catching the queue brakes early enough to stay behind it. You can catch the queue at the catch-up pace without a delta offence.
   - **Bunching** ignores cars that cannot join (stopped off the track, held, in trouble), waits 420 s at most, and the Safety Car always comes in before the time limit of a neutralisation ends it.
   - **Called back before leaving.** When the stopped cars are towed away before the Safety Car has left its box, the neutralisation ends and the log says `voiture de securite: rappelee avant sa sortie`.
4. **In this lap.** Once the incident is cleared, it has been out for at least 60 s **and the field is bunched up behind it** (every car on track within 150 m of the car ahead), the overlay announces *Safety Car in this lap*. It does not wait for ever: after the time of three more laps at 120 km/h (420 s at most) it comes in anyway (`voiture de securite: peloton non regroupe (N / M dans la file)`). On the restart lap after a red flag (Beta 2.0.6), it comes in once the time of one lap at 120 km/h has passed since the last car left the pit lane, bunched up or not (a car still standing in its box 4 s after its turn to leave does not hold it).
   - **Lapped cars between the Safety Car and the leader** (Beta 2.0.8, as in F1, and also in multi-class races, a lap down on the overall leader): an AI a lap down that sits between the Safety Car and the leader is waved past the Safety Car (no place to give back, no penalty) and joins the back of the queue; one already ahead of it does the same. Neither counts for the bunching, so the Safety Car comes in once the rest of the field is queued. Never you. Not while it is off the track, held or in trouble, nor on a restart lap or a neutralised finish. The permission is withdrawn if the car goes into the pits, crashes or falls behind the leader (`… attardee, autorisation retiree (…)`). From the Safety Car's in-lap it is an ordinary car of the queue again: no overtaking before the line at the restart. Log: `voiture de securite: <name> attardee entre elle et le meneur, autorisee a la doubler`, `… attardee l a doublee, rejoint la fin de la file`, `… attardee devant elle, rejoint la fin de la file`.
   - **Lapped cars** (race over a set number of laps or timed, single class, at least 3 laps to go): once the queue has formed, the lapped cars in it are allowed one at a time, by name, to overtake the queue and the Safety Car; the Safety Car then comes in at the end of the following lap. A car that makes no progress within one Safety Car lap loses its turn; the procedure stops after 10 minutes, on a new incident, a red flag or a switch to FCY. While a car unlaps it is not under the Safety Car rules (no delta for you, no penalty for its passes). Log: `voiture de securite: … autorisee a se dedoubler`, `… s est dedoublee`; with several classes recognised in the field, nothing is started and the log says so (`dedoublement non lance (course multi-classe, …)`).
   - **Finish under the Safety Car**: when the last lap starts under the Safety Car, it comes in at the end of that lap with no green flag, and the cars take the chequered flag in queue order with no overtaking, at the pace they had behind it. This also applies on the restart lap after a red flag, once every car has been released from its box (Beta 2.0.6). Called during the last lap, it stays in the pits and the neutralisation holds to the flag. Cars that have finished are free (no penalty); the hold ends once every car has crossed the line (one Safety Car lap at most). If the leader crosses the line without the chequered flag, the usual restart takes over.
5. **Green.** The green flag comes when it enters the pit lane (`voiture de securite: rentree a son stand` once in its box). There is **no overtaking until the line** for the cars queued behind it; a car elsewhere on the track races at once (`reprise: N voiture(s) hors de la file, depassement permis aussitot`). Then it is held in its box again. If it misses the pit entry and crosses the line, the green comes there and it is sent back to its box, but only once out of your sight (it keeps driving towards the pit entry for at most 60 s).
6. **Fallbacks.** If it stops on the track during its intervention, it is returned to its pit box and the neutralisation continues as an FCY. After a VSC, your delta restarts at +1 s when the Safety Car takes over.

**Status:** the Safety Car driving out of the pit lane by itself is still to be confirmed in game (log lines `voiture de securite: liberee, sort par la voie des stands`, then `sortie de son stand apres … s`); see [docs/VALIDATION.md](docs/VALIDATION.md).

### Red flag

**Red flag on a serious accident (practice, qualifying, race)**, on by default.

**In the race:**
- **Pile-up** (Beta 1.63): a red flag also falls when 5 cars have spun, or stopped off the track or damaged, within the same 200 m in less than a minute, even if the track is still passable (debris, barriers); the careful first lap included, never the formation lap. Undamaged cars waiting on the track behind the accident never count. Journal: `drapeau rouge: carnage, …`.
- **Trigger** (otherwise, only when the track is really blocked). At least 3 cars (**Red flag: cars stopped on track**) stopped for 10 s **because of an incident**: damage, a spin, stopped off the racing line or off the track, or stopped alone on the track. Cars that only wait undamaged in the queue behind the accident, on the racing line, never count. And the track must be blocked: where those cars stand, they leave no 2.5 m passage across the width of the track. Otherwise the race goes on under yellow flags, VSC or Safety Car as before, and the journal says why (`pas de drapeau rouge: 5 voitures arretees dont 4 dans la file`). A car still spinning does not count, and neither does yours.
- **The AI.** All AI return to their pit box at the red-flag delta (+60%, 80 km/h fallback) without overtaking, and stay there. Each AI uses its own pit box: there is no queue in the fast lane, a simplification of the real procedure. An AI stopped on the track is recovered to its pit box.
- **You.** Enter the pit lane too, within the delta. The overlay shows **RED FLAG**, flashing, with the *PIT: RETURN TO THE PIT LANE* pill.
  - The restart waits for you, at most until the maximum delay. Refusing to come in holds the AI until that delay.
  - Restarting outside the pits is penalised.
- **The restart** comes once every AI is at its pit box (not just in the pit lane), the track is clear and the minimum suspension (60 s, **Red flag: minimum suspension (s)**) has passed. At the latest, it comes after one and a quarter laps at the return speed plus the pit lane (5 to 30 minutes depending on the track). If AI are still stopped on the track at that point, they are first recovered to their pit box and the restart comes as soon as the track is clear (at most 15 s later). If they cannot be recovered (the CSP function that moves a car is missing or keeps failing) or are still there after those 15 s, the restart comes anyway: restart lap behind the Safety Car, or under VSC or FCY without one, with the yellow flag at the obstacle when yellow flags are on; the log says why (`drapeau rouge: piste non degagee …`). That restart lap keeps its normal length (the car left on the track no longer extends it), and a standing restart becomes a rolling start if that car is still on the track at the end of the lap (`relance arretee indisponible (piste non degagee)`). The restart never waits for you beyond the maximum delay.
- **A real restart** (F1, WEC, GT):
  - **The order is frozen at the red flag**, you included: the classification at that moment, not the order in which cars reach the pits. It sets the pit exit, the grid of a standing restart, the overlay and the overtaking rule below.
  - The cars leave their boxes in that order, one every 2 s, each only once the car before it has left its box and passed its own (at most 20 s of waiting, 45 s behind you). Beta 2.0.6: a car that stays still in its box for 4 s after its turn to leave, you included, no longer holds the next one, which leaves at once. The log notes `sortie des stands: X attend Y`, `X ne part pas, Y sort`, and `X encore a son emplacement N s apres l ouverture de sa sortie (…)` for an AI still in its box 10 s after its turn, with what holds it.
  - **The Safety Car is placed on the track** for the restart lap: 200 m after the pit exit when the app knows where the pit lane rejoins (the AI wait in their boxes until it is placed), otherwise 250 m ahead of the first car out. It comes in once the time of one lap at 120 km/h has passed since the last car left the pit lane, bunched up or not (Beta 2.0.6). If it cannot be placed within 15 s, the restart lap runs under VSC (F1 rules) or FCY. Without a Safety Car, it runs under VSC with the F1 rules, or under FCY otherwise.
  - **The overlay shows your restart position**: in the pits a **RESTART P7** box with *Stay in the pits · restart P7 behind …*, then *Wait: … leaves before you* and *Go: P7 behind …*; on track a green *P7 · BEHIND D. FERRO* pill, or an amber *RETAKE P7: PASS … (ALLOWED)* pill. The session line shows the frozen position.
  - **Retaking your place is not an overtake under the flag**: passing a car classed behind you in the frozen order is allowed (for the AI too) during the pit exit, the restart lap and until the line. Passing a car classed ahead of you, or the Safety Car, is still penalised.
  - There is no overtaking during the restart lap, nor until the line after the green (after a standing start, overtaking is allowed from the lights out).
  - **Restart after a red flag** chooses how the race restarts (the overlay announces it during the restart lap):
    - **Rolling start (RS) behind the Safety Car** (base, GT and Endurance rules): the green comes when the Safety Car pits, as above.
    - **Standing start (SS) from the grid** (F1 2025 and F1 2026 rules): after the restart lap, every car drives to its grid slot, in race order with the slots closed up. A car in the pit lane starts from the pit lane. The AI slow down along the approach (speed cap from the distance to the slot, assist brake in the last metres), take the column of their slot and are held there. The overlay tells you your slot and the distance to it (*Go to your grid slot: P4 · 380 m*, to the metre below 20 m, then **IN POSITION** or **SLOT PASSED**). With the VSC or FCY, the restart lap ends when the leader completes it. Once everyone is in place (or after 2 minutes, whoever is still out is held where they are), five lights come on in the overlay, one per second, and go out after a random hold; every AI leaves at once, with the race-start protections (caution, aggression, front radar, lane holding). Moving forwards once you are in your slot and stopped, before lights out, is a **jump start**, penalised like the other infringements (throttle cut, counted towards disqualification) once you are past the line, never on the grid; starting from the pit lane is never a jump start. The trackside light panels stay yellow during the grid and the lights, then green.
    - The grid slots are the track's `AC_START` nodes when CSP gives them and they make sense (before the line, within 400 m, in order, on the track), otherwise computed: 6 m before the line, 8 m apart, alternating columns. Nobody is ever teleported, so laps stay exact. Without the CSP functions it needs (stop counter, speed cap, lateral offset) or a known lateral direction (anything but `0 / 0`), the restart stays rolling and the log says why.
    - A new incident during the grid or the lights cancels the standing start: the holds are released and the usual yellow flags take over.
  - **Overtaking allowed after the restart** (Safety Car view): **at the control line** (default, the usual rule) or **as soon as the Safety Car pits**, for a red-flag restart lap and for an ordinary Safety Car deployment.
- **Work in the pits.** With the F1 rules, tyres are changed under the red flag and the stop counts (**Red flag: tyres changed in the pits (stop counts)**), even before the pit window opens. With the GT and Endurance rules, no work is done, also for a car that entered the pit lane under the red flag and reaches its box after the restart. With a compulsory compound change, your own stop counts only if you changed compound.
- **DRS** is disabled until one lap after the restart.
- **Limitation:** AC cannot suspend a race, so its race clock keeps running during the suspension.

**In Practice and Qualifying**, the session is suspended the same way: every AI returns to its box at reduced speed. It then resumes at the green flag with no restart lap, the AI leaving the pits one at a time. At the maximum delay the same clear-track rule applies; cars that cannot be recovered keep a local yellow flag (when yellow flags are on) and the session resumes. Never on a Track day.

### DRS and Overtake Mode

- **Player DRS: beep and panel** (on by default):
  - For a DRS-equipped car, a beep sounds when your DRS becomes available, in hotlap too. The overlay shows a **DRS** badge until you open the flap (white outline when available, solid when open).
  - It does not come back under braking in the same zone.
  - Availability is AC's own (the track's DRS zones). With the Formula 1 rules of 2011 to 2025 the app also enforces the one-second rule, for you and for the AI: without the car ahead within one second at the detection line, the DRS stays shut, so the leader never opens it. It needs a track with DRS zones; the log says whether it has any and whether the rule is in force. The app never opens your DRS for you.
  - Nothing about DRS is shown on the grid nor during the first lap of a race.
- **DRS: racing rules (rain, flags, start, Safety Car, red flag)** (on by default in Practice, Qualifying and Race):
  - DRS is disabled for every car, you included, in the rain and under flags (neutralisation, red flag, the car's own yellow zone).
  - In the race it is also disabled for the leader's first laps after the start, after a Safety Car and after a red flag (**DRS: leader laps before enabling**, 1 lap; F1 2026: 0), never after a VSC or an FCY. The app measures the leader's laps on track.
  - Practice and qualifying: rain and flags only. Never on a Track day.
  - The overlay shows the reason: *DRS disabled under flags*, *DRS DISABLED: WET TRACK*, *DRS ENABLED IN … LAP(S)*.
- **AI DRS: opened in the zones** (on by default): AI whose car has DRS open it in the zones as you do, when CSP reports it available, on a straight and not braking. It closes under braking. The log summary counts the openings.
- **F1 2026:**
  - Active aero (Straight Mode) is rendered through AC's DRS on cars that have one, with no wait.
  - **Overtake Mode** is emulated for the AI only, through their level: an AI within 1 s of the car ahead at the detection point (end of the lap) gets +2% level on the straights of the next lap. It is disabled in the rain, under flags, and after the start or a restart until the leader reaches the detection point. AC does not give this boost to the player.
- GT3 and WEC cars have no DRS in reality: the DRS rules only concern cars that have one.

### Pit stops: mandatory stops, tyres, fuel and repairs

The settings are under **RACING RULES › Mandatory stop in the race**. They are the Race profile's settings, the only profile where they apply.

**Mandatory stop in the race** (by default the race distance decides, see below; your own setting is kept) is on or off: one stop is required, and everyone, AI and player, then makes as many stops as their strategy needs (settings saved with 2 or 3 stops become one). Once the window has closed, a stop no longer counts (even under a red flag) and no AI is called for it:
- **By default, the race distance decides** (Beta 2.0.3): as long as you don't set the switch yourself, a race of 100 km or less has no mandatory stop and a longer race has one. Once you set the switch, your choice is kept whatever the distance; picking a championship rule set goes back to the default. The status line of the Mandatory stop view says which applies.
- **The window.** It opens and closes at a percentage of the race (**Window opens (% of race)** 25%, **Window closes (% of race)** 75% by default). The race is measured in leader laps (in the cars' own laps when the game reports none for the leader), or in time for a timed race.
  - A window set to close at 100% closes before the last lap.
  - A window declared by CSP (server, race mode) is used first.
- **Your reminder** (Beta 1.59): when the window opens, the overlay says so for 15 s; after that, the stop reminder shows at most once per lap, for 10 s, just before the pit entry once it is known (otherwise in the last third of the lap), never permanently. With SpotterEngineer, its pit plan is followed (see [Companion apps](#companion-apps-spotterengineer-bridge)).
- **The AI.** Each one stops at its own moment in the window, with at most three called in at once (more when few laps are left in the window for those still to stop, eight at most).
  - Only stops made with the window open count, and reloading the app mid-race does not make them stop again.
  - A recovery to the pits and the Safety Car do not count as stops, except under a red flag.
- **You.** The overlay reminds you when the window opens and towards its end. A stop missing when the window closes means a penalty (throttle cut, counted as an infringement).
- **F1 rules.** **Change dry compound (F1)**: a different dry compound at the stop. It is no longer mandatory if the race turns wet.
- **Mandatory stop and race length.** A mandatory stop you set yourself is always kept, whatever the race length; left at its default, the race distance decides (see above). Only a stop that is impossible in a very short race (no lap left for the window) is lifted, with a message.
- **Pit lane closed** (**Pit lane closed under neutralisation**; GT and Endurance rules):
  - No AI is called in, and a stop made with the pit lane closed does not count.
  - A tyre change for rain is still allowed. The overlay shows **PIT LANE CLOSED**.
- **Maximum stint (min, 0 = free)**: beyond it, the AI is called in, except in the last 5% of the race. Endurance rules: 50 min.
- **Minimum stop time (s, 0 = free)**: useful to mimic refuelling or a driver change.

**Tyres** (**New tyres at every stop (pit rules active)**): at every pit visit in the race, as soon as a pit rule is active, the app fits new tyres. They are wet tyres if the weather requires them, otherwise another dry compound (F1 rule) or a fresh set. With the F1 rule, until the car has raced on two different dry compounds, the app picks one it has not raced on yet (Beta 1.58: never back to the starting compound after a recovery); after that, another compound than the one fitted, as before.

**Repairs** (**Repairs at every stop in the race (bodywork, suspension, engine)**, on with every rule set):
- Whenever a damaged AI visits its pit box (a rules stop or a native fuel stop), bodywork, suspension and engine are repaired.
- It stays there for the repair time: 3 s plus according to the damage, 60 s at most. Under a red flag, repairs follow the rule set's work rule.

**Fuel** (**Fuel at enforced stops**; mandatory stop, maximum stint, weather tyre change, red flag):
- **Refuel at the stop**: just what is needed until the next planned stop or the finish, plus a reserve (base and Endurance rules).
- **Race fuel from the start**: before the start, the AI gets fuel for the whole race (within its tank) and no longer refuels, unless that is not enough to finish (F1 and GT rules).
- **Left to AC**: the app does not touch the fuel.
- **How it is measured.** Consumption is measured lap by lap on each car and remembered per car model and track for the next race; until then, AC's estimate is used. While consumption is unknown, or if fuel use is off in the session, nothing is imposed.
- **Safety net.** Each request also tells AC after how many laps to make an emergency stop, so an AI never runs dry.
- The player is never concerned. The log notes the amount requested and the fuel before and after the stop.

### AI strategy, out-lap, tyre wear and failures

Sidebar **AI strategy** (Race only; out-lap and tyre wear in **Weather**):
- **Individual pit strategy**: each AI is its own strategist, cautious to bold (drawn per session around **Average risk taking**, spread by **Spread between strategists**). It plans its stops from its own tyre wear per lap, its fuel and the laps left, through the usual pit request; a mandatory stop is aligned on the planned stop when that falls later in the window, and refuelling covers the next stint plus the margin. Near the finish the last stint is stretched instead of stopping: no stop when the fuel reaches the flag with the usual reserve and the tyres last to their wear limit, at most two laps (one to three, with the risk taking) past the set wear. Under a new neutralisation, strategists close to their stop pit.
- **Undercut and overcut**: a bold strategist a few laps from its stop undercuts the rival just ahead; a cautious one covers the rival behind that pits (never with fresh tyres); one with good tyres stays out two laps when the rival ahead pits.
  - **This now also works on the mandatory stop.** An AI that still owes it, while the window is open, can:
    - bring it forward by undercutting the rival ahead (bold strategist);
    - bring it forward by covering a rival behind who pits (cautious strategist);
    - delay it by two laps when the rival ahead pits and its tyres are still good, always inside the window.
  - Never in reaction to a car serving a penalty, a disqualified car, a car pitting with a failure, or a car towed to its box.
  - Log lines:
    - `strategie: <name> arret obligatoire avance (undercut)`;
    - `strategie: <name> arret obligatoire avance (couverture de <rival>)`;
    - `strategie: <name> arret obligatoire retarde (overcut sur <rival>)`.
- **Varied starting strategies** (Race, off by default).
  - Before the start, while stopped on the grid on a dry track, part of the AI swap their dry compound for the next softer or harder one.
  - The back of the grid leans harder (and so stops later); the front leans softer.
  - It is one step at most, and it is decided once per car and per session. Their stops then follow their own tyre wear.
  - The app ranks compounds from their names: SuperSoft, Soft, Medium, Hard, and the Pirelli C1–C6. Cars whose compounds it cannot rank, or whose tyre data cannot be read, keep their tyres. The log says `strategie de depart: gommes de <model> non classees` once per model.
  - The weather always comes first: in the wet, or when the weather wants another compound, nothing changes.
  - The mandatory stop, the F1 two-dry-compounds rule and the fuel rules are unchanged.
  - Log: `strategie de depart: <name> part en <tyre> au lieu de <tyre> (<plus tendre|plus dure>, place <n>)`.
- **Out-lap warm-up**: after a real stop at its box (never after a penalty pass, a recovery to the pits, a red-flag recall or at the race start), an AI drives its out-lap a few percent slower until the line or warm tyres, then gets its level back smoothly. It acts through the AI level, so it needs the **General** section ticked (as does the level part of a failure; the throttle part of a failure works either way).
- **Lock-ups and tyre wear**: worn, asymmetric front tyres make lock-ups more frequent at the end of a stint; each lock-up adds a small flat spot (virtual km) to the more worn front tyre, bounded per stint (reset when new tyres are fitted).
- **Tyre wear is used only once its scale is checked in game**: the app waits until it has seen a fresh tyre (low wear) and the wear rising. Until then, and if the values stay implausible (`usure des pneus non fiable ici`), there is no stop for tyres and no wear-linked lock-ups; fuel and the stop rules still apply.
- **Safety of the plan**: whether a stop is needed is decided on the raw fuel and tyre capacity; margins only place a stop that is needed. No tyre stop and a fuel reserve of 0.1 lap in the last 2 laps; critical fuel (under 1.5 laps, cannot finish) is called even with the pits closed or the call limit reached, but never before the after-stop check; strategy stops fit new tyres when **New tyres at every stop** is ticked (none forced in the wet when the app does not manage the weather); a stop that changed nothing (tyres or fuel) is not asked again; one call limit is shared with the stop rules and the penalty passes, a call is never withdrawn (a request not yet called is withdrawn when the plan no longer needs it); a non-critical stop waits for the mandatory window to open; a neutralised lap does not teach fuel use.
- **Progressive failures** (rare): a fluid leak, overheating, a slow puncture or a battery drain lowers the pace gradually (up to **Failure: maximum pace loss**); the AI heads to the pits, is repaired in 8 to 20 s, then gets its pace back. Never parked on the track, never on the first lap nor in the last 10 % of the race, at most once per AI per session, and at least 5 minutes between two failures in the field (Beta 1.59).
- **Pace from tyre wear, compound and fuel load** (Beta 1.60, off by default; section **Weather**; idea from Artood2s). Worn tyres cost pace, a little at first and a lot at the end of their life; a softer compound and a lighter tank push a little harder; overheated tyres cost a little too. On worn tyres the AI brakes with more margin. Needs the wear scale to be verified in the session, as for the pit strategy. Journal: `rythme: …`.
- **Advanced strategy** (Beta 1.60, off by default; needs the individual strategy). The app learns the time lost in the pit lane from the stops it sees. An AI due to stop avoids rejoining behind slower cars, takes a cheap stop under the Safety Car, or stays out for track position if it is a risk-taker. Undercut and overcut are judged on time gaps. Nothing is decided on a formation lap. Journal: `stands: temps perdu appris …`, `strategie: …`.

### Endurance and multi-class

Section **Classes / Endurance** (sidebar **RACE & SAFETY**).

- **Endurance layer** (Track day and Race profiles):
  - The pace varies from one stint to the next (**Variation between stints (%)**, 3%), drawn at each stop.
  - It drops slightly over a stint (**Degradation over a stint (%)**, 1%, reached after 40 min, reset in the pits).
  - Extra caution for 8 s on pit exit.
  - Lapses in focus become more frequent after 1 h 30 without an incident (fatigue).
  - **HOME › TO CHECK** suggests it for sessions longer than one hour.
- **Multi-class**:
  - The AI are split into classes by pace: a new class opens at a gap of **Gap between classes (%)** (8%), with four classes at most. Beta 2.0.6: every car is compared over the same places of the lap, so a car that has only learnt the fast parts no longer looks like a faster class.
  - A slower class yields to a faster one (**Class speed advantage (km/h)**, 4 km/h), which overtakes it more easily. Faster classes get a longer blue-flag range.
  - Beta 2.0.8: an AI catching a car of a slower class no longer sits in its slipstream waiting for the next braking zone (that is for duels within a class): it pulls out as soon as it is within pull-out distance and the straight left lets it get alongside, and passes on the straight. Log: `classe: <name> deboite aussitot derriere <name> (classe plus lente, …)`.
  - A faster class glued behind at the same pace (15 m or less) is let through too, in every session (Beta 2.0.4); in qualifying, a car on a flying lap never yields to one on its out-lap.
  - Each time the recognised classes change, the journal writes one line: `classes reconnues: 1 = … voiture(s), la plus rapide … (… km/h) ; 2 = …` (`motif` for a class set by a pattern) (Beta 2.0.4).
  - Without a large enough gap the grid stays one class, and an AI still learning its pace is compared with no class.
  - **Class patterns** take priority over the automatic split (see [Track zones and class patterns](#track-zones-and-class-patterns)).
- **Slower class: predictable line** (Endurance rules): an AI of a slower class caught by a faster class holds its line instead of moving aside. It is up to the faster car to overtake cleanly.
- On a Track day, endurance keeps its logic without a classification. Lap-based rules apply in qualifying and the race.

With **Lapped cars and classes: nuanced behaviour** on (Blue flags, off by default, Beta 1.61):
- A slower class holds its line once the faster car has chosen a side, and moves aside only on a straight with the faster car straight behind.
- A faster class does not dive at a braking point behind a slower class; it leaves more room to an amateur.
- A group of the faster class passes as one.
- Your blue flag is also shown for a faster class on your own lap.

### Weather and tyres

Section **Weather** (sidebar **RACE & SAFETY**). It is independent of Endurance and ticked by every built-in preset.

- **Detection.** The app watches rain, track wetness and standing water. 15 s of confirmation and separate thresholds avoid constant changes, and a still-wet track keeps the wet strategy even if the sky clears.
- **Adapt pace to the weather**: on a wet track, the AI lower their level (by up to 10%) and their aggression, increase their caution and watch further behind them (+30% rear range).
- **Manage dry and wet tyres**.
  - The compounds come from each car's CSP catalogue (dry, intermediate, wet).
  - In the rain the AI fit intermediates, or wets if the rain is heavy, at their stop. They go back to dry tyres when the track dries out.
  - A dry compound already fitted is kept. An AI leaving wet tyres gets one of its car's own dry compounds.
  - Before a race start, on the grid, and in the first 15 s of any session for a stationary AI, the right compound for the conditions is fitted at once, instead of a stop on lap 1.
  - Otherwise the app requests a pit stop, and only changes the compound at the stop. The request stays active in the pit lane until the change, and is only lifted after the exit: in CSP, a "false" request also blocks the pits for a moment.
  - While the native wet-tyre state already matches the decision, CSP's native wet strategy is not forced.
  - On a dry track, if CSP's own rain-tyre flag of an AI turns back on after the app asked for dry tyres, the request is given again (at most every 10 s; journal `pneus pluie de CSP revenus sur piste seche`, once per car). The minute summary counts the AI whose CSP rain flag is on (`drapeau pluie de CSP`), separately from the compound fitted.
  - At the start of each session the journal lists every AI car model's compounds once, with the class the app gives each (`gommes du modele <model>: <short> (<long>) sec|intermediaire|pluie|non autorise, …`).
- **Rain compensation without wet tyres (%)** (15%, 0–30%): with no wet compound available and no native wet tyre confirmed, the app adds a bounded grip assist, scaled by the conditions.
  - It is not a universal wet-tyre model, and Rain FX stays active.
  - No extra bonus is added when CSP already reports native wet tyres.
- **On-screen message on a weather change** announces the pace and tyre adaptation.
- The section shows the track wetness, the number of AI on wet tyres or compensated, and the tyre lists read. A profile in use without the Weather section gets a warning on **HOME**.

**Live weather (off by default).** With **Live weather** on (SETTINGS › WEATHER › Rain, Beta 1.61), the AI follow the grip as it changes instead of switching at one instant.
- The pace follows the track progressively and depends on the tyres fitted: a car on dry tyres on a wet track, on intermediates in heavy rain or on rain tyres on a drying track is slower than a car on the right tyres, and some drivers are better in the rain than others.
- Each driver has its own crossover point: a bold driver stays on dry tyres a little longer when the rain comes and fits them a little earlier when the track dries.
- A bold driver, or one who was about to stop anyway, takes the coming tyres early when the change is expected within a lap; in a short shower a bold driver on dry tyres stays out.
- The choice between intermediates and rain tyres looks a few minutes ahead, the stops are spread (three cars called at a time, the worst-shod first; a car still on dry tyres in heavy rain is always called at once, on top of them), and a car does not change back within four minutes of a weather stop.
- The forecast of the weather controller is used when CSP provides it; otherwise the trend observed on the track is used alone.
- Pace effects need **Adapt pace to the weather**, tyre effects need **Manage dry and wet tyres**.
- In the pit lane, the tyres adapted to the weather are written once per pit-lane pass for a car.

### Track-day traffic spacing

Section **Spacing** (sidebar **TRAFFIC**). Track day profile only, ticked by **Nordschleife Touristenfahrten**.

- **Counting.** The app counts the AI present and those currently on track, leaving out the player, remote cars, cars in the pits or off track, and invalid data.
- **The target gap** combines three parts:
  - a gap tied to pace (**Base gap (s)**, 2.5 s at the car's speed, plus 15 m);
  - a distance that grows with the number of cars (**Distance added per AI (m)**, 2.8 m per AI);
  - a deterministic variation per car (**Gap variation (%)**, ±45%).
- **Limits.** 50 AI get larger targets than 9 AI on a long enough track. On a short circuit, the available length caps the target while keeping the variation.
- **How a car is held back.**
  - When an AI follows too closely, the app lowers a speed cap (`setAITopSpeed`) gradually, at most 4 km/h per second, by up to **Maximum speed reduction (%)** (14%).
  - The cap is based on the car's highest free speed on a straight since leaving the pits, never a cornering speed. It never goes below the target, so the AI accelerates freely back up to it after a corner.
  - The corrections come in 6 s episodes, staggered between cars, followed by 12 s free. They are suspended below 60 km/h.
- **What spacing never does.** No car is ever teleported and no forced braking is used to space cars. A faster AI is never held back behind a clearly slower car on a straight; it catches it and overtakes.
- **Release.** The cap is lifted once the gap opens, during a priority manoeuvre, outside the Track day profile and when the section is switched off. The restore uses the SDK's "unlimited" value, because CSP offers no way to read the original cap, so a cap set by another app cannot be restored exactly.
- The app never holds AI in their pit box on a Track day: Content Manager already places them on track.

### AI distribution at session start and CSP AI flood

Settings in the **General** section of the profile shown. They also apply with the **General** section unticked, as long as another section is ticked (with every section unticked the app drives nothing): the AI then keep the level and aggression set in Content Manager, and still get the staggered pit exits and the distribution at the session start (on a Track day, CSP's AI flood is then written as these settings say). The qualifying warm-up and cool-down laps still need **General** ticked.

**AI distribution at session start** (Track day, Practice, Qualifying; never in the race, where cars start from the grid):
- **On the whole track** (Track day default).
  - Each AI is placed directly on track, on its line, with gaps drawn at random as in real traffic (**Start gap variation (%)**, 100%; 0 = regular intervals). That can be a few cars almost nose to tail and others more than 2 km apart.
  - Cars are never less than 15 m apart, and 300 m are left free on each side of you.
  - **AI left in the pits at the start (%)** (25%, about 7 or 8 AI out of 30) stay in the pits and leave on their own, as on a real track day.
  - The app first cancels AC's native wait, lets CSP align the car on its line, then launches it at 50 km/h along its axis. An AI only counts as placed once it reaches its spot.
  - The log reports `repartition des IA: … IA posees en piste sur … prevues` (*placed on track out of planned*). Three seconds later it gives `… IA roulent normalement, … en difficulte` (*driving normally / in trouble*).
- **Staggered pit exits** (Practice and Qualifying default).
  - The AI leave the pits one after the other, in a random order, **Staggered pit exits, practice and qualifying** seconds apart (10 s per AI, 0 = free).
  - With many cars the gap shrinks, never below 2 s, so that all are out within 3 minutes at most, or within a quarter of a short session.
  - On a Track day in this mode, the gap follows the circuit length, with all cars out within 10 minutes.
  - Only AC's native start wait is used, so no car is parked. An AI that leaves its box before its turn has its wait cancelled at once, and all waits are cancelled if the app is switched off or unloaded.
  - The log notes the draw (`sorties des stands etalees …`), then each AI's planned turn and actual exit.
- **Native**: the game's own start.
- **When it applies.** It needs at least **Spread from (AI)** AI (10 by default) at the start of the session (first 60 s); below that, the game's start is kept. It never runs online.

**CSP AI flood** (Track day, circuits of 7 km and more):
- **Why.** CSP's AI flood makes the AI appear and disappear around the player, within 1 km by default. While it is active, neither distribution nor spacing is possible.
- **What the app does.** It manages the `[AI_FLOOD]` section of your CSP user settings (`Documents/Assetto Corsa/cfg/extension/new_behaviour.ini`). Only the keys it manages change; the rest of the file is kept as it is.
  - With at least **Spread from (AI)** AI, it switches AI flood **off**.
  - Below that number, it switches AI flood **on**, with the chosen **CSP AI flood range, below the threshold (km)** (1 km = CSP's own setting, up to 5 km). The effect is not guaranteed beyond 2 km, the limit of CSP's settings page.
  - With **Native**, it writes back the original values, saved before its first change.
- **Next launch.** CSP reads this setting when the game starts, so a change takes effect at the **next launch**.
- **Leftover.** CSP's safe file replacement leaves `new_behaviour.ini.bak` next to the file; the app deletes it after each write, and at launch when one was left behind.
  - The overlay announces it (**AI flood (CSP)**, for example *turned off for 45 AI: relaunch from Content Manager to spread them over the whole track*), and the log notes it.
  - If AI flood was active when the game started, that session's AI are placed by CSP and the app does not try to distribute them.
- **In the log at each launch:** `AI flood de CSP au lancement: actif|inactif (circuits d au moins 7.0 km)` (*active or inactive at launch, minimum track length*).

### Front radar and the other global options

**No brake-checking** (Beta 1.60, always on). With a car close behind, the app never slows an AI suddenly: the radar lifts before it brakes, speed caps come down gently, and a loss of focus or a brake lock-up does not start. A real obstacle ahead still gets the full brake. Flags, the Safety Car, the pit lane, the start and the first lap are not affected.

Section **Global options** (sidebar **ADVANCED**). These values are shared by all profiles. Each profile only applies them if its **Global options** section is on; otherwise it uses the defaults below.

- **Front radar (light extra braking)** (on by default, from the starting grid, never in the pits):
  - An AI about to hit the car ahead in its lane (you or an AI) first lifts off, with contact less than 2.5 s away.
  - With contact less than 1.2 s away, it adds light braking: at most 45%, built up over about 0.3 s and released progressively.
  - It is never a stab of the brakes nor a sideways move. The brake only adds to the AI's own, and its throttle, steering, clutch, gear and handbrake stay its own.
  - At the race start it only brakes below 0.8 s to contact. A slipstream or a slow approach does not trigger it.
  - To switch it off, tick **Global options** and set the radar to **OFF**.
- **AI anti-slide** (on by default, Beta 2.0.8.1): when an AI's car starts to slide away (the slide angle growing fast), it gets a little more grip for a moment (+20%, held 0.6 s, then handed back over 0.6 s) to catch it instead of spinning. Normal sliding at the limit is left alone, and so are the player, cars in the pits, slow cars and cars already spinning. Needs CSP's AI grip function. Untick it to keep Assetto Corsa's AI exactly as they are.
- **Requested level mode**: **Automatic**, **Native if confirmed**, **Grip bonus allowed** or **Cap at 100%**. It decides how a level above 100% is applied: **Automatic** writes the native level up to 110% (CSP accepts 0 to 2; the 2% lift of the Level setting is included) and only moves to the grip bonus if the read-back proves a cap and the bonus is allowed (see [General driving](#general-driving-level-aggression-caution-and-spreads)).
- **Allow the grip bonus** (off): gives the AI extra grip in proportion to the part of their level above 100%, on top of the native level (Beta 2.0.6), or in its place when the CSP read-back proves a cap. It changes the AI cars' grip, so switch it on knowingly. **Grip bonus per level point** is 0.004 (0.4% per point).
- **Override native AI awareness** (off): when the app imposes a lateral offset, the AI ignore their native avoidance and strictly follow the target. More precise, but it removes a native safeguard.
- **Detailed log** (off): records every AI state change in the event log.
  - It also adds `entree aux stands sans demande de l app: <name>, demande d arret AC oui/non` (race): an AI entered the pit lane without any app request (no rule, weather, strategy, sanction, slow-car call, penalty pass or tow). It shows when AC's own logic sends a car in.
- Lateral occupancy:
  - **Side threshold (m)** (0.3): below this offset, a nearby car is in the same lane.
  - **Side range (m)** (5.5): beyond it, a car no longer occupies the side.
  - **Margin (m)** (6): longitudinal margin added to the car lengths.
  - **Speed gain (s)** (0.8): extra margin per m/s of closing speed.
- **Personality seed** and **New draw**: see [Personality](#personality-focus-and-driving-mistakes).

### In-game overlay

The app draws its own overlay instead of a CSP app window. Set it in **SETTINGS › ADVANCED › In-game overlay**; its settings are shared by every session. The flag band is switched on per profile by **App flag panel while driving** (**AdvancedIA flag panel while driving** in the settings reference; Accidents section, on by default). With it off, the band only shows the game's own flags and penalties (Beta 1.59: no more lap-line, DRS or update notices there either). The session line and AC messages keep following their own Overlay settings.

Position and size (**SIZE AND BACKGROUND**):
- **UNLOCK · MOVE · SIZE**: drag the overlay to move it, pull its bottom right corner to resize it, and right-click it to lock it again. **LOCK THE POSITION** locks it from the window.
- **Per AC app desktop**: each of AC's four app desktops keeps its own overlay position. Unlock the overlay, switch desktop
  with AC's **Next desktop** control and drag it: the other desktops do not move. Drag the **session line** (the top
  line) to place it on its own on that desktop; the flag panel stays where it is. The overlay can also be shown or
  hidden per desktop (**App desktops**, below), and from the compact view of the window opened in game.
- **Each overlay element, per desktop**: the overlay has four elements: **Session line**, **Flag panel**,
  **Explanation and recap** and **Instruction pills**. Under **Elements on this desktop** (Overlay settings, and the
  compact view of the window opened in game), switch each one on or off for the current desktop only. To place one on
  its own, unlock the overlay and drag it out of the panel (the explanation and pills show an empty frame while the
  overlay is unlocked, so you can grab them even when nothing is displayed): it becomes its own window on that desktop
  and can then be dragged anywhere. **Reset** on an element shows it again at its default place (under the panel).
- **PUT BACK ON SCREEN**: on the current desktop, back to the automatic position (centred at the top of the screen),
  every element shown and attached again, at the default size (0.85x). The other desktops keep their position and elements.
- **Size**: 0.50x to 1.50x (0.85x by default; 1.00x = 600 px wide). The overlay keeps its proportions at every size.

Appearance (**APPEARANCE**):
- **Background**: **OPAQUE**, **DIMMED** or **TRANSPARENT**.
- **Background opacity (%)**: 86% by default; at 0% only the flag, texts and delta remain.
- **Content opacity (%)**: 30–100%.

Interface (**INTERFACE**, same section):
- **Window text size**: 0.5x to 1.5x (0.85x by default). Scales the text of this settings window, the in-game compact view included; a larger size grows the window by itself, and a window shrunk by hand scales everything down with it, text still sharp. The in-game overlay keeps its own **Size**.
- **App sounds (beeps)**: master switch for every sound of the app (the "DRS available" beep and the delta time beeps). Unticked, no beep is played; the DRS panel and the delta keep working. The volume is in **RACING RULES** (**DRS and delta beeps: volume**).
- **Display**:
  - **With information** (default): the overlay appears for a flag, a penalty, DRS or the delta.
  - **Always**: every piece of information is shown, and **TRACK CLEAR** follows for about 4 seconds; then the panel hides until the next one.
- **Information time (s)**: how long non-urgent information stays (green flag, start, DRS available, last lap, chequered flag, slippery surface). 0 = **while they last**. Flags always stay as long as they are active.

Content (**CONTENT**):
- **App overlay** (on, Beta 1.59): off, the app draws no overlay at all (band, session line, summary, DRS, lap-line and sanction notices, AC messages taken over, even unlocked) and gives AC's own displays back: its session box is no longer hidden and the two CSP options below are set back to your values, so AC draws its own flags, penalties and banners. AC's messages are no longer blocked. While CSP still hides AC's flags or system messages (it has not re-read `gui.ini` yet, the session's write limit was reached, or the file is read-only), the overlay keeps drawing only the game's own flags and penalties, and AC's messages, so they are never lost; it disappears once CSP shows them again. Driving, rules, penalties and the SpotterEngineer bridge are unchanged.
- **Session info**: a permanent top line with **POS**, **LAP** (lap of the total) or **LEFT** (time left), **BEST**, **STOP** (mandatory stop done or to do) and **FUEL** (fuel left in laps, orange below two laps).
- **Flag explanation**: under the instruction, an explanation of what is happening. For a yellow flag: *A car is in trouble ahead, near the track (spin, off, stopped)…*. For a double yellow: *A car is stopped or sideways on the track…*. Also for the Safety Car, VSC, FCY, red and blue flags, slippery track and the last lap.
- **End-of-race summary**: at the finish, **RACE OVER**, the chequered flag and a summary, also written to the log (`fin de course: …`). It contains:
  - congratulations for your place (victory, podium, top 5, top 10…);
  - finishing and starting positions, places gained or lost;
  - your best lap compared with the whole field (*the fastest of the race!*);
  - overtakes made on track and times you were overtaken (excluding pit stops and recovered cars), and the number of laps.
  - Beta 1.59: when AC restarts the same race, the summary and the starting place start again (`course relancee: …`); before, the previous race's result stayed, a second empty summary was written and the bridge kept publishing the old finish.
  - Beta 2.0.6: the same when the next race begins in the same session (online servers that run two races in a row, or AC's restart): once the session clock starts again after the finish, **RACE OVER** and the summary are cleared (`course relancee: … (horloge de session revenue de … s a … s)`); before, they could stay through the whole next race. The new race's summary has its own corrected classification, track limits and disqualification, never the previous race's; your offence count and the AI's start again from zero and the AI disqualified or retired in the previous race race again (`sanctions remises a zero: …`, `abandons oublies: …`).
- Lap line message: when you cross the line, the band shows the next lap (**LAP 4/8**), the last lap and the best one, or *new best lap!*.

Assetto Corsa displays (**ASSETTO CORSA DISPLAYS**):
- **Replace the AC session box** (on): hides AC's original session box at the top of the screen while the session line replaces it. It is restored when the app unloads.
- **Take over AC messages** (on): AC's messages (assists, warnings, invalidated lap) are shown on the overlay's top line for as long as they last.
- **Hide the original messages** (on by default).
  - At launch, the app checks that hidden messages still reach the overlay. If not, hiding lifts itself until the next launch, and the log says so.
- **Hide system messages (CSP)** (on by default): CSP's **Hide system messages** while the overlay takes over the messages; it hides AC's top banner for assists and similar messages. AC's red cut and penalty banners (*CUT DETECTED: LAP WILL NOT COUNT*, *PENALTY, SLOW DOWN FOR … SECONDS*, drive-through, disqualification) stay drawn by AC even with this option: CSP offers no way to hide them. The overlay does not show them again, so they are never seen twice; they are still written to the session log. See [CSP display options](#csp-display-options).
- **Hide AC flags (CSP)** (on by default): CSP's **Hide race flags** while the app is active and its flag panel (**App flag panel while driving**) stays ticked in the profile in use.
- A status line under these two switches says whether CSP applies them now, at the next launch, or not at all.
- Other AC HUD elements (fuel, starting lights, damage, leaderboard, proximity, mirror, wrong way, ping) stay: the overlay does not fully replace them.
- **Click-through when locked** (on), **Hide in replays** (on), **Hide in the pits** (off).

<a id="csp-display-options"></a>**CSP display options**:
- **Where.** `[HIDE]` section of your CSP user settings, `Documents/Assetto Corsa/cfg/extension/gui.ini` (the file Content Manager writes for **Custom Shaders Patch › GUI**). Only `HIDE_SYSTEM_MESSAGES` and `HIDE_RACE_FLAGS` change; the rest of the file stays as it is.
- **Never your own choice.** An option you ticked yourself before the app did is left alone. An option the app ticked stays ticked while the app is active: unticking it in Content Manager is undone at the next launch, so use the app's switch instead.
- **Saved first.** The original file and values go to `Documents/Assetto Corsa/cfg/extension/state/ACAdvancedIA-cspgui.ini` before the first write, so they survive a crash. **Given back at every close.** The app gives your values back, byte for byte when nothing else changed the file, when the game closes or the app unloads, and as soon as hiding stops: you switch the option off, you switch the app off (APP button or **Give everything back to AC**), you turn off the app's flag panel in the profile in use (flags), or the overlay stops taking over AC's messages (messages). They stay ticked during **PANIC**. After a crash, the next launch takes them over from the saved file and gives them back at its close (at once if the app is off).
- **When it applies.** If CSP re-reads `gui.ini` during the session (log `options CSP: gui.ini relu par CSP en cours de partie`), at once. Otherwise AC's own display stays as it is (`… affichage natif conserve`), since your values are given back at every close.
- **Red on the light panels** waits until CSP has applied **Hide race flags**, never on the file alone. Otherwise the red value would show as AC's black flag.
- **Safety.** At most 8 writes of `gui.ini` per game session, and no `.bak` left behind. If hidden messages stop reaching the overlay, **Hide system messages** is given back and the window says so; tick the switch again to retry.
- **In the log:** lines starting with `options CSP:`.

**Reading the band:**
- **Left side.** The flag with its code:
  - **SC**, **VSC**, **FCY**;
  - **!** for a single yellow, **!!** for a double yellow;
  - **P** for a mandatory stop;
  - yellow and red stripes for a slippery surface;
  - chequered, black, and the black-and-white penalty flag;
  - white for a slow vehicle ahead, the black-and-white flag for a warning, black with an orange disc for a damaged car;
  - or the **DRS** badge.
- **Middle.** The title in bold, then a short one-line instruction, for example *Ref. +30% · stay in the green*, *Yellow in 200 m · slow down* or *Drive-through · 2 lap(s) to serve it*.
- **Right side.** The **delta time**, large: green when positive, flashing red when negative. The app version sits in a corner.
- **Pills,** shown only when they apply: penalty, *GIVE THE POSITION BACK TO …* with the seconds left, *PIT: RETURN TO THE PIT LANE* under a red flag, the gap of the car lapping you (*… s BEHIND*), **PIT LANE CLOSED**, *No overtaking*, and DRS disabled with its reason.
- **Flashing is kept for what is urgent**: red and blue flags, a negative delta, an overtake committed under flags, a penalty, a place to give back, a call to the pits. A new flag also flashes for a few seconds.

**The game's own flags and penalties** (black flag, drive-through with the laps left, return to the pits, throttle cut, chequered flag, last lap, blue, yellow) are always shown on the overlay, even with the panel off or the app stopped. AC still applies its own penalties.

**FIA signals** (none of them forbids overtaking):
- **SLOW VEHICLE** (white flag): a car on the track ahead of you, within 300 m, has been going below half its usual pace at that spot for 3 s (below the obstacle speed while its pace is not known yet). Not a car already in an incident (that is a yellow flag), in the pit lane or just out of it, nor the grid. Overtaking it is allowed. Only with the app's yellow flags on. Logged (`vehicule lent devant le joueur: …`).
- **WARNING** (black-and-white flag):
  - you overtook under a flag and the place is still to give back once the flag has ended (under the flag itself, the flag stays shown with the *GIVE THE POSITION BACK* pill);
  - your last tolerated infringement: the next one disqualifies you. Shown for 10 s as soon as no flag is up, dropped if you are disqualified. Logged (`avertissement du joueur: …`).
- **CAR DAMAGED** (black flag with an orange disc): for 20 s when your car gets notable mechanical damage: suspension (0.2 of 1), engine (life down to 600 of 1000), gearbox (0.4 of 1), heavy bodywork damage (impacts adding up to 100 km/h) or a blown tyre. Read once a second, never with mechanical damage off, never in the pit lane; a repair re-arms it. Logged (`voiture du joueur endommagee: …`).

### Track light panels

On a track whose CSP configuration lights its trackside light panels (marshal posts, LED boards) from the player's flag, the app lights them with its own flags. Offline only.

The panels have their own section, **SETTINGS › RACE & SAFETY › Track light panels**, set per profile like the other sections and ticked by default in every profile:
- **Active for:** one chip per profile (**TRACK DAY · PRACTICE · QUALI · RACE · HOTLAP**), lit when the section is ticked for that profile; a click ticks or unticks it, like the section's switch. This section never counts as one that drives the AI: with only this section ticked, the app drives no AI.
- **Circuit status:** equipped or not, with the file where the panels were found, and the colour shown right now. On a track that is not equipped, colours and durations stay adjustable, with no effect there.
- **Colours:** yellow (always on, so its switch is no longer shown since Beta 1.59: yellow flag, Safety Car, VSC, FCY), red, blue, white (very slow vehicle ahead), orange (slippery track), green (end of zone, of neutralisation and restart). A colour turned off gives way to the next one by priority; red turned off shows yellow.
- **Durations:** **Green duration (s)**, 0–15, 5 by default (0: no green; the end of a yellow zone keeps three fifths of it, 3 s by default); **Delay before a less important colour (s)**, 0.5–5, 1.5 by default.
- **The legend** of the six colours and, when AC's own flags are shown, the warning that red appears as yellow.
- The Overlay section links to this one.

- **How it works.** CSP track configurations light their panels from the player's race flag (`INPUT=FLAG_TYPE`). The app sets that flag (`physics.overrideRacingFlag`), so all the panels of the track show the same colour at once. It hands the flag back to AC as soon as there is nothing to show, and on every exit (stop, panic, session change, unload, reload).
- **Equipped tracks.** On the first frame at a track, the app reads its configuration, and never writes it:
  - the track's own `extension/ext_config.ini`, its layout's, and the files they include (found as CSP does: from the including file's folder, `..` allowed, `common/…` in CSP's track configurations, `extension/…` from the Assetto Corsa folder; only inside the track's folder or CSP's configuration; 64 files and 8 MB at most);
  - CSP's own `extension/config/tracks/<track>.ini` and `loaded/<track>.ini`.
  - A track counts as equipped when an active section lights up on a condition read from `FLAG_TYPE` (defined there, in an included file, or in CSP's shared `common/conditions.ini`). CSP's choice between the track's file and its own is not known to the app: the window says *found in its configuration*.
  - Many tracks are equipped, through their own configuration or CSP's; it depends on each track's version and configuration.
  - Elsewhere, this section never changes the AC flag.
- **Colours**, by priority (each track's configuration sets the exact colours):

| Panels | When |
| --- | --- |
| Red | Red flag, only when AC's own flags are hidden in CSP (**Hide race flags**): the red value is AC's black flag in its own display. Otherwise yellow. |
| Yellow | A yellow zone ahead of you, Safety Car, VSC, FCY, the relaunch lap after a red flag |
| White | A slow vehicle ahead of you |
| Orange | Slippery track (rain starting, 30 s) |
| Blue | A car lapping you is behind you (race). Only your own blue flag: CSP has a single race flag, the player's, shared by every panel of the track, so a blue flag shown to an AI backmarker cannot appear on the panels (the AI still yield). |
| Green | At the end of a neutralisation and at a restart (5 s by default), at the end of a yellow zone (3 s by default); see **Green duration (s)** |
| AC's own | Nothing to report, your last lap in a lap race (AC's white flag), the finish (AC's chequered flag) |

- **AC's own flags are never covered** when they are up: blue, white, black or chequered; over AC's yellow, only yellow or red. While the app shows a colour, AC's own flags come back when it ends.
- **Changes.** A more important colour is shown at once; a less important one, or handing back to AC, after **Delay before a less important colour (s)**, 1.5 s by default (track configurations ignore shorter states). The track check and every change are logged (`panneaux lumineux du circuit: …`).
- **AC's own display.** If AC's flags are shown (not hidden in CSP), its flag icon also shows the yellow, blue and green of the panels; the window says so. The **AC native yellow flag on the HUD** preference still applies on a track that is not equipped, or with the section unticked for the profile in use (it is greyed otherwise).
- **AC's start flag.** AC keeps its own start flag up for a long time (the whole session in hotlap); it never blocks the panels. Every wanted colour that cannot be written is logged once with its cause (`panneaux lumineux du circuit: jaune voulu, non ecrit (drapeau natif 12)`, `capacite missing`, `echec: …`), and every change of AC's own flag is logged (`drapeau d AC: 1 (depart)`). The track configuration is read even when no section is ticked.
- **Not confirmed in game yet.** The SDK marks the slippery (3) and slow vehicle (6) values as *does not work yet* for AC's own display; whether the panels show them, and red (5), is to be checked in game.

### Companion apps (SpotterEngineer bridge)

AdvancedIA can share its live state with a companion app, today **SpotterEngineer** (voice spotter and race engineer, formerly SpotterEnginer: AdvancedIA recognises both folder names, `apps/lua/SpotterEngineer` first, and reads its keys under both prefixes, `SpotterEngineer.*` first).

- **Two separate apps.** SpotterEngineer is optional, with its own repository ([VincentChevalier44/SpotterEngineer](https://github.com/VincentChevalier44/SpotterEngineer)) and its own update module. It depends on AdvancedIA: without it, it stays silent, and it never works online. Install AdvancedIA alone, or both. SpotterEngineer 1.1.0 needs AdvancedIA Beta 1.46 or later (`REQUIRES_ADVANCEDIA` in its manifest).
- **Its updates, announced on HOME.** SpotterEngineer publishes the state of its own update (`ac.store` key `SpotterEngineer.update`, contract v1). AdvancedIA reads it only when SpotterEngineer is installed, every 10 s at most, so the line appears once SpotterEngineer has made its own check, about 10 s after loading. **HOME › TO CHECK** then shows *SpotterEngineer x.y available (installed: a.b): update it from its own window* or *SpotterEngineer needs AdvancedIA x.y: update AdvancedIA first*; the **SpotterEngineer ›** link opens SpotterEngineer's window, which installs its own update. AdvancedIA never downloads or installs anything for it and makes no GitHub request for it. SpotterEngineer 1.1.0 and 1.1.1 cannot update themselves (their button stays grey): for them HOME says to update it by hand from its GitHub page (Beta 1.59).
- **Its pit plan** (Beta 1.59, read only): SpotterEngineer publishes the player's pit plan (`ac.store` key `SpotterEngineer.pitplan`, contract v1: `v=1;lap=N;compound=-;state=planned|boxnow|done|none;window=a-b;boxcalls=0|1;stamp=s`), read every second while it is installed. A fresh plan (its stamp moved in the last 6 s) is followed: nothing is said before the planned lap, and the stop reminder comes on the planned lap; near the end of the window (the last 20% of it) the app's own reminders come back; *box now* is never shown with the pits closed. A stale, absent, unreadable or *none* plan, a plan lap outside our window, or *done* while the stop is still owed: the app's own reminders apply. Nothing is written for it.

- **Only when a companion app is installed** (SpotterEngineer, or SetupLab below): at launch the app checks once for `apps/lua/SpotterEngineer/manifest.ini`. If none is installed, nothing is opened or computed and the journal says `pont des apps compagnes: SpotterEngineer absent, pont inactif`; AdvancedIA behaves exactly as without the bridge.
- **When it is installed**: two shared structures are opened with `ac.connect` (`ACAdvancedIA.Bridge.Hello` and `ACAdvancedIA.Bridge.Data.v2`, layout in `src/bridge_layout.lua`, identical in both apps) and the engine state is copied into them every frame, read only: flags and neutralisations, the delta, the player's penalties, the pit window, the AI sanctions and stops. Journal: `pont des apps compagnes: ouvert (version 2)`.
- **Bridge v2 (Beta 2.0.0).** The data key is now `ACAdvancedIA.Bridge.Data.v2` and the hello carries
  `bridgeVersion=2`; a reader built for v1 finds no data and stops cleanly. New fields at the end of each car:
  `retired` (an AI towed to its pit box in a race and parked until the end, or until the next race in the same session, Beta 2.0.6; never a disqualification) and
  `lastReason` (reason of the AI's last real sanction: 0 none, 2–13 the codes of `L.reasons` in
  `src/bridge_layout.lua`, 99 other; a simple track-limit warning never writes it). New global fields at the end:
  `trackWarnings` and `serveLaps` (the thresholds in effect). Companion apps need their bridge-v2 update
  (SpotterEngineer Beta 2.1.1 or later).
- **Announcements** (`messageId`, `messageKind`, `messageValue`, `messageExtra`, `messageTitle`, `messageText`): one per event, in the app's language. Silent kinds (never a message at the top of the screen; re-sent on the next frame if another announcement takes their frame): `pitCompound`, `pitPlanSame`, `pitNotCounted`, `pitValidated` (F1 compound change), `pitPlanOk` (strategy fixed after a « same compound » warning; value = fitted compound index, extra = planned one); `scOut` (Safety Car on track, sent in the same frame as `safetyPhase` becoming `out`; value = AC index (0-based) of the first car behind it, -1 if none, extra = gap in m), `scLeading` (queue formed behind it; value = AC index of the first car, extra = gap in m), `restartPlace` (race, at the red flag and when you leave the pit lane on the relaunch lap; value = your frozen place (1-based), extra = AC index of the car to follow, -1 in P1), `restartRetake` (a car classed behind you is ahead; value = its AC index, extra = your place). Shown kind `fastCar` (Practice and Qualifying: a flying AI is coming while you are on an out-lap or cool-down lap; value = its AC index, extra = gap in s). The text names the driver. The internal Safety Car phase `exit` (released, in the pit lane) is published as `call`, as `place` is.
- **Beta 1.60, layout unchanged.**
  - `wrong` is true for a car travelling nose first against the track direction; a reversing car is not wrong way.
  - `standing` can also be `form` (formation lap) or `roll` (rolling start called); announcements `formation`, `rollStart`, `rollGreen`. During the formation lap the neutralisation is published as it is (`neutral`, `neutralMode='fcy'`, `relaunch`), without a delta.
  - `penaltyReason='contact'` and the announcement `playerContact` for a contact where you are judged at fault.
  - AdvancedIA reads `SpotterEngineer.strategy` (the engineer's undercut / overcut advice, contract v1: `v=1;mode=undercut|overcut|cover|none;rival=<AC index|-1>;gain=<s>;lap=<stop lap|0>;stamp=<sim s>`, ignored after 6 s without a new stamp) to show the reason next to your pit-stop reminder and to log it. AdvancedIA's own rules stay authoritative; the AI never use it.
  - Formation lap and rolling start need **SpotterEngineer 1.3.4 or later**: with an older one installed and a **Race start** other than Standing, HOME shows a warning (its version is read once at launch from its `manifest.ini`).
  - With **Advanced strategy** on, in a race, AdvancedIA publishes its learnt pit-lane loss in `AdvancedIA.strategy` (`v=1;pitLoss=s;pitLossNeutral=s;laneTime=s;samples=n;stamp=s`, `-1.0` = not learnt yet).
- **Isolation**: the bridge never writes into the engine, the commands or the settings; an error in it closes the bridge alone (`pont des apps compagnes coupe: …`), and it is closed when the app unloads, so the reader sees AdvancedIA as absent at once.

- Beta 1.61 side keys, written only while SpotterEngineer is installed and their switch is on, when the text changes (`stamp` is the time of the last change, not a heartbeat):
  - `AdvancedIA.traffic` (**Lapped cars and classes: nuanced behaviour**): `v=1;blue=<none|lap|class>;stage=<none|advise|order>;car=<AC index|-1>;gap=<m>;closing=<km/h>;count=<n>;stamp=<s>`.
  - `AdvancedIA.weather` (**Live weather**): `v=1;wet=<0.00-1.00>;rain=<0.00-1.00>;water=<0.00-1.00>;trend=<wetting|steady|drying>;eta=<s|-1>;next=<dry|inter|wet|none>;forecast=<none|light|rain|heavy|unknown>;forecastIn=<s|-1>;aiDry=<n>;aiRain=<n>;stamp=<sim s>`.
- **Companion keys** (Beta 2.0.3): while SpotterEngineer is installed, the app also writes the read-only key `AdvancedIA.tyres`
  (built at most twice a second, written when it changes and at least every 5 s): `v=1;rule=<0|1>;used=<short>,<short>|-;stamp=<s>`.
  `rule=1` in a race where the two-dry-compounds rule applies to you (mandatory stop not waived: wet race, short race or the
  distance default); `used` lists the dry compounds you have run in the race (short names, at most 8 characters each, `-` if none).
  At most 160 bytes, unknown keys to ignore. The bridge does not change.
- **Pit plan** (Beta 2.1.0): while SpotterEngineer is installed, a second read-only structure `ACAdvancedIA.Bridge.Plan.v1`
  (described by `src/plan_layout.lua`, identical in both apps) gives, per car with the bridge's AC index: stops counted for
  the rule, mandatory stops still owed and the lap of the AI call for it, next stop lap, total stops (made and to come,
  never counted twice), fitted and next compound, wear, wear per lap, wear threshold and strategist risk in percent, stint
  laps, and the pit window in the car's own laps (`-1` unknown or not applicable). Laps are the car's own: lap in progress =
  completed laps + 1; a strategy stop's `stopLap` is the bridge's `nextStopLap` + 1. Checked four times a second, written
  at most once a second and at once on any change; `planVersion` goes back to 0 when the app unloads. The bridge does not change.
- **SetupLab** (Beta 1.63): when the SetupLab app is installed (apps/lua/SetupLab), the bridge also opens for it and the app writes a
  read-only key `AdvancedIA.session`, at most twice a second and only when it changes; nothing is shown and nothing changes
  for the AI. Format `k=v` pairs separated by `;`, `v=1` first, unknown keys to ignore:
  `session=<P|Q|C|J|H>` (P practice, Q qualifying, C race, J track day, H hotlap; from AC's session type: 1 practice → P,
  or J when Content Manager declares a Track Day or no race.ini says otherwise; 2 qualifying → Q, or J for a Track Day; 3 race → C;
  4–7 hotlap, time attack, drift, drag → H), `rules=<rule set>`, `playerLapId=<car.lapCount during the lap>`,
  `playerLapClean=<0|1>`, `reason=<red|sc|vsc|fcy|formation|blackflag|slowdown|delta|yellow>` (last event that dirtied a lap),
  `lastLapId`, `lastLapClean` (the lap just completed, set at the very frame you cross the line; -1 and 1 again at a new
  session or when the next race begins in the same session, Beta 2.0.6), `drsAllowed=<0|1>`,
  `compoundChange=<0|1>` (race only, mandatory change still owed), `compoundsAllowed=<CSP compound indices, comma-separated;
  empty: no restriction>`, `wetWaived=<0|1>`, `costMs`, `aiLapMean` (s, clean AI laps of the session) and `aiLapCount`.
  On unload it becomes `v=1;closed=1`.
  - Two message kinds with **Realistic starts**: `jumpWarn` (movement on the grid, value in metres) and `jumpFlagrant` (flagrant jump start, value = penalty seconds).

### Beeps

- **Delta: beeps**: F1-style beeps, closer and closer together as the delta nears zero, and very fast when it is negative.
- **Player DRS: beep and panel**: a beep when your DRS becomes available (see [DRS](#drs-and-overtake-mode)).
- **Beeps (DRS and delta): volume (%)**: 25–400%, 200% by default, on top of the game's master volume. It is the same in the cockpit and exterior views; above 100% the sound may clip slightly.
- The sounds are `sounds/delta-beep.wav` and `sounds/drs-available-beep.wav`.

### Custom presets

- On **HOME › CUSTOM PRESETS**, type a name and click **SAVE**. This saves the profile shown (values, enabled sections) and the global options.
- Click the preset's button (name · profile) to load it back, including after a restart. Saving under an existing name replaces that preset.
- **Delete** removes it permanently. The current settings stay applied.
- Limits: 16 presets, and names of at most 64 bytes in UTF-8 (an accented letter counts as two). Saved text is never executed.
- A custom preset is highlighted when the profile matches it exactly.
- Custom presets live in the same CSP storage as the settings, so they survive updates.

**Export / Import** (two buttons under your custom presets; there is no setting):
- **EXPORT** writes your custom presets and the current settings of the five profiles (Track day, Practice, Qualifying, Race, Hotlap), plus the global driving options that presets carry, to `Documents\Assetto Corsa\AdvancedIA\AdvancedIA-presets.ini`. Use it to keep a copy or to share your settings.
  - Never written: the personality seed, the detailed log, and anything outside presets (update, language, window and overlay position, safety settings).
  - If the file already exists, the app asks before replacing it.
  - If CSP refuses to write to that folder, the file goes to the app folder in CSP (`cfg\extension\state\lua\app\AdvancedIA`). The message and the session log say so.
- **IMPORT** reads `AdvancedIA-presets.ini` back: the one in `Documents\Assetto Corsa\AdvancedIA` first, otherwise the one in the app folder in CSP.
  - Nothing changes until you press **CONFIRM**. The message says how many presets and profiles will be imported.
  - Every value is checked like a saved preset: an unknown key is ignored, an out-of-range value takes the profile's default (counted in the message), and older presets are migrated.
  - A preset with the same name as one of yours replaces it. When the 16 slots are full, the extra presets are ignored (counted).
  - Your seed, detailed log, language and the other settings outside presets are never changed.
  - A damaged or unreadable file is refused as a whole, and nothing changes.
- To share: send the `.ini` file. The other player puts it in their own `Documents\Assetto Corsa\AdvancedIA` folder and presses **IMPORT**.

### Track zones and class patterns

**No-manoeuvre zones** (optional, per track):
- In **DIAGNOSTICS › Track zones**, drive to the start of a narrow section and click **Start**, then **End** at its end. No yielding or overtaking is commanded there.
- **Copy zones** copies the zones to the clipboard. Paste them into `tracks/<trackId>.lua` in the app folder; no track file is ever changed. The format is:

```lua
return { zones = {
  { from=0.123, to=0.131, noYield=true, noOvertake=true,
    maxOffset=0.4, note="Narrow section" },
} }
```

- The loader never executes the file's Lua. It uses a dedicated data grammar with only the allowed fields, at most 64 zones and 64 KiB. A range that crosses zero is accepted.
- Observed pit positions add a cautious limit around their progress. No zone is shipped for any track.

**Class patterns** (**Classes / Endurance › CLASS PATTERNS**):
- Each pattern is part of the car folder name followed by its class, for example `lmp1:1,lmp3:2,gt3:3`. Enter them in eight separate rows (**Edit row by row**) or in compact form.
- Class 1 is the fastest, 4 the slowest.
- Patterns are literal, case-insensitive substrings of at most 32 characters `[a-zA-Z0-9_-]`. They take priority over the automatic split by pace, and are never executed.

**One zone model, five kinds** (Beta 1.61):

| Kind | What the AI do there | Learnt with Track memory? |
|---|---|---|
| No manoeuvre | No yielding, no overtaking, lateral bound (unchanged) | No |
| Caution | Like a difficult spot: more caution, no pass started | Yes, from the difficult spots armed in two sessions |
| Braking point | Known braking point: used by the careful first lap from lap 1 and by the pass test | Yes, where free AI brake from a straight (5 times, 2 cars, in two sessions) |
| Attack | Passes are expected: the pass margin is reduced inside; a pass that is not urgent waits for a zone less than 6 s ahead (never when closing fast, held up for 8 s, lapping, or behind a slower class) | Yes, from clusters of completed passes in races |
| Alternative line | A share of the AI drive offset to one side in the section (a lateral preference, not a new racing line); can be limited to a wet track | No: written by hand in the file |

- Two files: the app's own `tracks/<track>.lua` (read only, all its zones « no manoeuvre », shared by every layout) and `Documents\Assetto Corsa\AdvancedIA\tracks\<track>[__<layout>].ini` (per layout; written by **SAVE**, by **Forget this track**, and by the learners only with **Track memory** on). Both are read; neither is executed.
- The file is checked on load: size, format, track, layout, length (a changed length drops the learnt zones and keeps yours), every field in range; a bad zone is ignored and counted in the log.
- A learnt zone acts after two sessions that confirm it and is forgotten after ten sessions without confirmation. `off=true` on a zone of the file keeps it switched off, and a learnt zone switched off is not learnt again.
- Marking in DIAGNOSTICS: choose the kind (No manoeuvre / Caution / Attack), **Start**, **End**, then **SAVE**. Alternative lines and braking points are typed in the file (`kind=line`, `side=-1…1`, `share`, `wet`; `kind=brake`, `from`). **Copy** still copies the legacy text of the no-manoeuvre zones.
- No list of zones in the window yet (to switch one off, edit `off=true` in the file).

### Track memory

With **Track memory** on (**SETTINGS › Global options**, off by default, Beta 1.61), the app keeps, for each track and layout, the usual pace of each car model at every place of the lap, the player's own pace, and the time lost by a pit stop. The same switch lets the zone learners above keep what they learn.

- Where: `Documents\Assetto Corsa\AdvancedIA\pace\<track>.ini` (one file per track and layout, 262 KB at most, usually a few KB per car model).
- How it is used: only where the session knows nothing yet. From the first corner the classes exist, an AI knows its free pace, and the speeds under flags have a reference. As soon as a car has learnt a place in the session, that value is used; the kept one is never mixed into it.
- What is never kept or used: a wet session (wet for more than a tenth of its time), online, replays.
- A session changes the kept pace by 30 % at most, and ignores values that look like traffic or damage.
- The file is checked on every load and never executed; a damaged or foreign file is ignored and replaced at the next save. **Forget this track** (DIAGNOSTICS) empties it, together with the learnt zones.
- Saved at each session change, and every 5 minutes at most while something new is learnt (the write time is in the log: `memoire du circuit: enregistree (… ms)`); if a write is slow on your disk, the app keeps the session-change save only.
- Nothing is learnt while the app sends no command (a Track day with no section ticked).

### Diagnostics tab

**DIAGNOSTICS**, left column:
- CSP version, track and spline length.
- **Track light panels**: equipped track or not, and the colour shown (*Disabled* when the section is unticked for the profile in use).
- **Sign calibration**: *Offset / side sign*, the state of the measurement, and **RERUN**.
- **Headlight flashes**: the learned signal, and **Learn headlight flashes (6 s)**.
- **Track zones**: kind (**No manoeuvre** / **Caution** / **Attack**), **Start**, **End**, **SAVE**, **Copy zones**, **Forget this track**, and the zone count.
- **UPDATES**, at the top: installed and available versions, the state (for example *You have the latest version (checked at 14:32)*, *Downloading Beta <version> (1.0 MB)…*, *Beta <version> ready: it installs as soon as you stop*, *GitHub unreachable: check the connection*, *GitHub refuses for now (request limit)*), the first lines of the release notes with **Read everything on GitHub**, **Update** (greyed while you drive; **Cancel** until the copy starts; **Try again** after an error), **Check for updates at launch**, then **Check now** (once a minute at most) and **Roll back to Beta X** side by side.
- **SESSION LOG**: its on/off switch (in the heading), with the log's path and size.
- **CSP capabilities**: one row per CSP function the app uses, with its state (*Available, not used yet*, *Call succeeded*, *Missing*, *Disabled after three failures*). Below it: the level mode (with the state of the 1.05 read-back), the braking-zone and grip notes, and **AI functions exposed by CSP**.

**DIAGNOSTICS**, right column:
- **AI CARS DRIVEN**: one row per AI with **CAR**, **STATE**, **OFFSET**, **LVL / AGG. / CAUT.** and **GAP**. When the level written to the car differs from the level the app asks for (cap at 100%, probe, hand-back), the level reads *requested>applied*, for example *1.05>1.00*. Hover a row for the reason of its state, for example *Overtake aborted: side closed*.
- **Performance**: the AI loop's mean and maximum cost per frame, excluding UI drawing, plus cars, engine errors, API errors and rejected data.
- **Event log**: the last 200 events, with a **FILTER** of **ALL**, **ERROR**, **WARN**, **INFO** or **DEBUG**, in the interface language (the session log file itself stays in French). Driver names and texts from CSP or Lua errors are shown as they are.

Each area scrolls with the mouse wheel.

### Safety guards and what the app never does

**The app suspends its commands** (and shows why under the status in the header) in these cases:

| Status | Meaning |
|---|---|
| *Online session: commands suspended* | Real online session |
| *CSP alt-online mode: commands suspended* | Alt-online session: a fake online race run by a CSP New Modes Lua script, reported as online even when you are offline |
| *Cannot read the game state: commands suspended* | The app could not read the game state from CSP (the log gives the error, without folders) |
| *Replay: commands suspended* | Replay |
| *Paused* | Real pause; the garage/setup menu keeps the engine running |
| *Session over* | The session has ended |
| *No AI spline: commands suspended* | No usable AI line on this track |
| *Panic: commands stopped* | **PANIC** pressed |
| *Disabled* | **APP OFF** |
| *Abnormal time step* | A frame took abnormally long |
| *CSP physics access unavailable* | CSP's `physics.allowed()` is false; the app never bypasses a CSP restriction |
| *No section enabled: native AI* | Nothing ticked in this profile |

**Restoring the game.**
- **Panic, switching off or unloading** sets the lateral offset back to zero and restores the original level and aggression.
  - On track, the return to the centre waits for a safe situation if it would cross a car. In the pit lane it is done as below.
  - CSP offers no way to read the original caution or grip, so they are restored to 1 and to the SDK base of 1.2.
- **In the pit lane** (after the finish, during a stop, after the session ends), an AI the app was driving is handed back
  to AC (Beta 1.58): its lateral offset returns to zero over a short ramp (at most one second), then its original level,
  aggression, caution, grip and speed are given back. Before, its last values stayed while it drove to its box, and
  some cars hit the pit wall or each other after the race. A car the app holds on purpose (parked, held at its box,
  Safety Car) is not touched, and a pit stop the app requested stays requested. Log: `voiture rendue a AC apres
  l arrivee: <name>` or `voiture rendue a AC dans la voie des stands: <name>`, once per car and session, only when an
  offset or a speed cap was left.
- **On unload**, everything is restored at once, even in pause, in the pits or off track: level, aggression, caution, grip, speed cap, brake, wet tyres, pit request, forced stop, parked Safety Car, player flag, AC session box and messages.
- **In a replay**, AC does not simulate the cars, so nothing can be commanded to them. An unload during a replay leaves the values in place until the app is next loaded in the same session, which restores them through a temporary recovery store.
- The lateral offset is never judged from replay positions.

**Errors.**
- Three consecutive failures disable a CSP function.
- An error on one car isolates that car for 5 s; three failed attempts in a row exclude it until the next session.
- A display error is logged once and never stops the engine.

**What the app never does:**
- With you at the wheel, it never drives **your** car: no steering, throttle or braking. When the game's own autopilot drives it (Ctrl+C) for more than 1.5 s offline, the app treats it like the other AI: pace, overtaking, flags, delta times, Safety Car, pit stops. Take the wheel and everything is given back in the same frame; nothing the autopilot did is held against you. The front radar only acts on AI. The only things it can do to your car are AC's own native penalties (throttle cut, black flag; also for your track limits if you choose the AC throttle cut option), disabling DRS under the racing rules, and AC's native yellow HUD flag if you ask for it.
- It never changes a track, car or `surfaces.ini` file, and needs no script installed on the tracks.
- It contacts no server but GitHub: one request per launch to `api.github.com` (turn it off with **Check for updates at launch**), and the release files on `github.com` only when you click **Update**. When updating it only writes inside its own update folder, `Documents/Assetto Corsa/cfg/extension/state/AdvancedIA-update/` (download, checked copy, `current/` and `backup/`), and into its own app folder for the files the update replaces.
- **The only CSP settings it changes** are two display options of `[HIDE]` in `Documents/Assetto Corsa/cfg/extension/gui.ini` while it is active (see [CSP display options](#csp-display-options)), and the `[AI_FLOOD]` section of `Documents/Assetto Corsa/cfg/extension/new_behaviour.ini`, on Track days with an AI distribution other than **Native**. It saves the original values first and writes them back in **Native** mode, when you switch the app off, or with **Give everything back to AC**. Otherwise it writes only its own CSP state file, its session log and, if you switch it on, the race report.
- It never teleports or force-brakes cars to space them. It does return stopped, disqualified or parked AI to their pit box, and it places AI on track at the session start when **On the whole track** is chosen.
- It never drives Traffic Planner's kinematic cars, nor anything in alt-online modes.
- It never tries to arbitrate another AI app. Known windows of other AI controllers only raise a warning (*Another AI app detected*).
- It never executes text it stores or loads: preset names, class patterns and zone files are parsed as data.

## Settings overview

The settings window is described in [The settings window](#the-settings-window).
- It has no title bar: drag an empty area to move it.
- It follows the pause menu and the app's icon, and scales with its width (765 × 595 by default).
- Changes made from the menu are saved at once, without having to drive again.
- Changing a setting in the garage brings the AI's ongoing manoeuvres back to their base line, with an occupancy check.

### Header

- **ADVANCED**·**IA** with the version chip and, when a newer version is published, the **UPDATE** button.
- The track and the profile in use, the number of AI driven and the state chip (**ACTIVE · RACE**, **NO AI · RACE**, **PAUSED · RACE**, **SUSPENDED**, **APP OFF**, **PANIC**, **ONLINE**, **ALT-ONLINE**, **READ ERROR**, **WAITING**, **NATIVE AI**); the reason for a stop is under **HOME** (see [Safety guards](#safety-guards-and-what-the-app-never-does)).
- The **APP** switch, **PANIC** / **RESUME**.
- The **PROFILE** selector (**TRACK DAY**, **PRACTICE**, **QUALI**, **RACE**, **HOTLAP**): the profile shown and edited, on every tab.
- **FR** | **EN** language buttons.

### Tabs

| Tab | Contents |
|---|---|
| **HOME** | **SESSION** (detected session and its source), **BUILT-IN PRESETS**, the recognised preset, **RESTORE DEFAULTS: <profile>**. On the right: **LIVE STATUS** (AI cars driven by the app, incidents, yellow zones, neutralisation), **TO CHECK** (warnings, each with a link to the section concerned, **SpotterEngineer ›** for a SpotterEngineer update) and **CUSTOM PRESETS**. The page scrolls with the mouse wheel |
| **SETTINGS** | The sidebar of sections (below). On the right, the chosen section: its title, profile buttons, description, live status lines, **RESET SECTION**, then its settings in two columns |
| **RACING RULES** | On the left: **Racing rules on**, **Mandatory stop in the race**, **Safety Car**, then **CHAMPIONSHIP RULES** (**Base rules**, **F1 2025**, **F1 2026**, **GT**, **Endurance**; *Applied together to Practice, Qualifying and Race*) and **Reset · …** (named after the rule set). On the right, the settings of the selected row |
| **DIAGNOSTICS** | See [Diagnostics tab](#diagnostics-tab) |

### Sidebar of the SETTINGS tab

Each entry except **In-game overlay** has its own on/off pill for the profile shown.

| Group | Sidebar entry | Section title | What it covers |
|---|---|---|---|
| **DRIVING** | **General** | **General settings** | Level, aggression, caution, braking zone, spreads, AI distribution at session start, CSP AI flood range, staggered pit exits |
| | **Personality** | **Personality and focus** | Reactions, awareness, pace drift, line variation, lapses in focus, pace-based line, driving mistakes |
| | **Lines** | **Lateral movement** | Lateral speed, acceleration, smoothing, maximum offset, straight threshold, anti-weaving pause, release factor |
| | **Start** | **Race start** | Start delay, start caution and aggression, settling time, grid lane hold |
| **TRAFFIC** | **Yielding** | **Yielding** | Standard yielding, side, offsets, detection, holds, invitation, pressure |
| | **Blue flags** | **Blue flags** | Blue flags, range, side |
| | **Headlights** | **Headlight flashes** | Your flashes, AI-to-AI flashes, horn |
| | **Overtaking** | **Overtaking and defending** | Overtaking, side, margins, chaining, held-up logic, pull-out, slipstream, defending |
| | **Spacing** | **Traffic spacing** | Track-day spacing |
| **RACE & SAFETY** | **Accidents** | **Accidents and incidents** | Avoidance, crashed AI stop, yellow flags, double yellow, player flags, messages and beeps, penalties and sanctions |
| | **Sanctions** | **Sanctions** | AI track limits, corner cuts, jump start, pit-lane speeding and exit line, wrong way, penalties to serve, places to give back, notices; optionally your own track limits, escalating penalties and the race report |
| | **Strategy** | **AI strategy** | Race only: individual pit-stop strategy, tyre wear and fuel margin, undercut and overcut, risk taking, progressive failures |
| | **Track light panels** | **Track light panels** | Circuit status, colours sent to the panels, durations, profiles it is active for |
| | **Classes / Endurance** | **Endurance and classes** | Endurance layer, multi-class, class patterns |
| | **Weather** | **Weather and tyres** | Pace and tyres in the rain, rain compensation |
| **ADVANCED** | **Global options** | **Global options** | Level mode, grip bonus, front radar, native awareness, detailed log, occupancy, personality seed |
| | **In-game overlay** | **In-game overlay** | Position, size and content of the overlay, AC displays taken over |

### Using the controls

- **Slider**: drag it, or use the **−** and **+** buttons for one step.
- **Choice**: segments (up to three values), or a **‹ value ›** button that goes to the next value at each click.
- **Switch**: a pill, lit when on.
- **Right-click** a setting to set it back to the default of the profile shown.
- The mouse wheel scrolls a long section.
- **Tooltips.** Every control has one, in the chosen language: what it does, the default for the profile and the range. The decimal mark is a point in English and a comma in French.
- **Settings that do nothing in a profile are hidden**, with a note instead:
  - penalties on a Track day and in Hotlap;
  - the Endurance layer in Practice and Qualifying;
  - the AI distribution in the Race and in Hotlap;
  - the CSP AI flood range outside the Track day;
  - the staggered pit exits in the Race and in Hotlap;
  - the flying-lap rules outside Practice and Qualifying (cool-down laps: Qualifying only);
  - the AI strategy outside the Race.
- The **Mandatory stop in the race** and **Safety Car** views of **RACING RULES** always show the Race profile's settings, the only profile where they act.

### Settings reference

- **Columns.** Practice and Qualifying share the same defaults, except where a row shows both (cool-down laps); Hotlap uses the Track day defaults. "n/a" means the setting is hidden in that profile.
- **Racing rules values** are the profile defaults, which are the **Base rules**. The other rule sets change them, as shown in [Racing rules and rule sets](#racing-rules-and-rule-sets).
- **Sections.** A value only applies when its section is ticked for the profile.
- **Lateral offsets** are fractions of the track half-width.

#### General settings (sidebar: **General**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Level (%)** | 40 – 110 | 95 | 100 | 100 |
| **Realistic pace without automatic bonuses** | on / off | off | off | off |
| **Aggression (%)** | 0 – 105 | 55 | 45 | 80 |
| **Caution** | 0.5 – 8 | 1.6 | 2.2 | 1.2 |
| **Emulated braking zone (%)** | 50 – 150 | 100 | 100 | 100 |
| **Level spread (%)** | 0 – 20 | 8 | 3 | 2 |
| **Aggression spread (%)** | 0 – 30 | 12 | 8 | 10 |
| **Caution spread (%)** | 0 – 30 | 12 | 8 | 8 |
| **Staggered pit exits, practice and qualifying (s per AI, 0 = free)** | 0 – 30 | 0 | 10 | n/a |
| **AI distribution at session start** | Native / Staggered pit exits / On the whole track | On the whole track | Staggered pit exits | n/a |
| **Spread from (AI)** | 2 – 60 | 10 | 10 | n/a |
| **AI left in the pits at the start (%)** | 0 – 50 | 25 | 25 | n/a |
| **Start gap variation (%)** | 0 – 100 | 100 | 100 | n/a |
| **CSP AI flood range, below the threshold (km)** | 1 – 5 | 1 | n/a | n/a |

#### Personality and focus (sidebar: **Personality**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Minimum reaction (s)** | 0.1 – 2 | 0.25 | 0.2 | 0.2 |
| **Maximum reaction (s)** | 0.1 – 2 | 0.9 | 0.6 | 0.6 |
| **Minimum awareness delay (s)** | 0.2 – 5 | 0.6 | 0.4 | 0.4 |
| **Maximum awareness delay (s)** | 0.2 – 5 | 2 | 1.2 | 1.2 |
| **Slow pace drift (%)** | 0 – 6 | 2 | 1 | 1 |
| **Line variation** | 0 – 0.15 | 0.05 | 0.03 | 0.02 |
| **Brief lapses in focus** | on / off | on | off | off |
| **Minimum interval (s)** | 20 – 900 | 60 | 120 | 120 |
| **Maximum interval (s)** | 20 – 900 | 300 | 600 | 600 |
| **Minimum duration (s)** | 0.5 – 8 | 1.5 | 1 | 1 |
| **Maximum duration (s)** | 0.5 – 8 | 3 | 2 | 2 |
| **Minimum pace loss (%)** | 0 – 25 | 6 | 3 | 3 |
| **Maximum pace loss (%)** | 0 – 25 | 12 | 7 | 7 |
| **Pace-based line** | on / off | on | off | off |
| **Maximum line bias** | 0 – 0.4 | 0.25 | 0.25 | 0.25 |
| **AI driving mistakes (lock-ups, wheelspin)** | on / off | on | on | on |
| **Mistakes: rate (per hour per AI)** | 0 – 6 | 1 | 0.5 | 0.5 |
| **Finer driving (progressive throttle, mistakes at the limit)** | on / off | off | off | off |
| **Dynamic personalities (race phase, fatigue, pressure)** | on / off | off | off | off |

#### Lateral movement (sidebar: **Lines**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Lateral movement speed** | 0.1 – 1 | 0.3 | 0.3 | 0.45 |
| **Lateral acceleration** | 0.5 – 4 | 1.5 | 1.5 | 2 |
| **Lateral smoothing (s)** | 0.05 – 1 | 0.25 | 0.25 | 0.2 |
| **Maximum offset** | 0.3 – 0.95 | 0.85 | 0.85 | 0.8 |
| **Straight threshold** | 0 – 1 | 0.35 | 0.35 | 0.5 |
| **Yaw rate reference (rad/s)** | 0.2 – 1.2 | 0.5 | 0.5 | 0.5 |
| **Pause between direction changes (s)** | 0.3 – 5 | 1.2 | 1.2 | 1 |
| **Release factor** | 1 – 4 | 2 | 2 | 2 |
| **Rear awareness** | on / off | off | off | off |
| **AI turn signals** | on / off | on | on | on |
| **Alternative lines** | on / off | off | off | on |

#### Race start (sidebar: **Start**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Start delay (s)** | 0 – 30 | 0 | 0 | 2 |
| **Caution at the start** | 1 – 3 | 1 | 1 | 1.3 |
| **Aggression at the start** | 0.2 – 1 | 1 | 1 | 0.8 |
| **Settling time after the start (s)** | 2 – 30 | 12 | 12 | 25 |
| **Hold the grid lane at the start** | on / off | off | off | off |
| **Careful first lap (start and restarts)** | on / off | off | off | off |
| **Race start** | Standing / Formation, standing / Formation, rolling | n/a | n/a | Standing |
| **Realistic starts (reactions, formation lap, graded jump starts)** | on / off | n/a | n/a | off |
| **AI start** | Soft / Normal / Aggressive | n/a | n/a | Normal |

#### Yielding (sidebar: **Yielding**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Standard yielding** | on / off | on | on | off |
| **Yield side** | Left / Right / Automatic / Keep line | Right | Right | Right |
| **Yield offset** | 0.2 – 0.95 | 0.65 | 0.8 | 0.6 |
| **Rear detection (m)** | 30 – 400 | 100 | 200 | 80 |
| **Follower speed advantage (km/h)** | 1 – 30 | 6 | 4 | 6 |
| **Rear horizon (s)** | 3 – 30 | 10 | 12 | 8 |
| **Confirmation (s)** | 0.1 – 2 | 0.6 | 0.4 | 0.5 |
| **Minimum hold (s)** | 0.3 – 5 | 1 | 1 | 1 |
| **Hold after the pass, min. (s)** | 0.2 – 6 | 0.8 | 0.6 | 0.8 |
| **Hold after the pass, max. (s)** | 0.2 – 6 | 2.2 | 1.6 | 1.8 |
| **Slowdown while yielding (%)** | 0 – 20 | 6 | 8 | 6 |
| **Extra slowdown to invite a pass (%)** | 0 – 25 | 10 | 10 | 10 |
| **Maximum yield duration (s)** | 8 – 60 | 25 | 25 | 25 |
| **Reaction to pressure** | on / off | on | on | off |
| **Pressure distance (m)** | 5 – 30 | 15 | 15 | 15 |
| **Pressure duration (s)** | 1 – 15 | 4 | 3 | 4 |
| **Practice and qualifying: flying laps first** | on / off | n/a | on | n/a |
| **Qualifying: AI cool-down laps** | on / off | n/a | n/a (Practice) / on (Qualifying) | n/a |
| **Practice and qualifying: real AI runs** | on / off | n/a | off | n/a |

#### Blue flags (sidebar: **Blue flags**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Blue flags** | on / off | off | on | on |
| **Blue flag range (m)** | 50 – 400 | 150 | 200 | 150 |
| **Lapped cars and classes: nuanced behaviour** | on / off | off | off | off |
| **Side under blue flag** | Automatic / Left / Right | Automatic | Automatic | Automatic |

#### Headlight flashes (sidebar: **Headlights**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Headlight flashes** | Never / Lapped cars / Always | Always | Always | Lapped cars |
| **Flash range (m)** | 40 – 250 | 200 | 200 | 150 |
| **Speed advantage for a flash (km/h)** | 3 – 40 | 12 | 8 | 15 |
| **Close-range advantage (km/h)** | −10 – 15 | −5 | −5 | 6 |
| **Request lifetime (s)** | 3 – 20 | 8 | 8 | 8 |
| **First flash missed (%)** | 0 – 40 | 10 | 5 | 10 |
| **Cars reacting** | 1 – 3 | 3 | 3 | 3 |
| **Horn counts as a flash** | on / off | off | off | off |
| **AI-to-AI headlight flashes** | on / off | on | on | on |

#### Overtaking and defending (sidebar: **Overtaking**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Overtaking** | on / off | on | on | on |
| **Overtaking side** | Opposite to yield side / Automatic / Left / Right | Left | Left | Left |
| **Overtaking offset** | 0.2 – 0.95 | 0.7 | 0.65 | 0.6 |
| **Forward detection (m)** | 20 – 200 | 60 | 50 | 50 |
| **Speed advantage to overtake (km/h)** | 1 – 30 | 8 | 10 | 3 |
| **Forward horizon (s)** | 2 – 20 | 6 | 6 | 6 |
| **Clearance after overtaking (m)** | 8 – 40 | 18 | 20 | 10 |
| **Pause after overtaking (s)** | 0 – 10 | 2 | 3 | 1 |
| **Chain overtakes** | on / off | on | off | on |
| **Held-up confirmation (s)** | 0.5 – 10 | 2 | 3 | 1.2 |
| **Held-up pace threshold** | 0.8 – 0.99 | 0.93 | 0.93 | 0.95 |
| **Pull-out distance (m)** | 4 – 15 | 8 | 8 | 8 |
| **Pull-out gain (s)** | 0 – 0.5 | 0.25 | 0.25 | 0.25 |
| **Slipstream** | on / off | on | on | on |
| **Passing aid (the defender holds its line)** | on / off | off | off | off |
| **Defending** (race only) | on / off | n/a | n/a | on |
| **Maximum defending offset** | 0.1 – 0.5 | n/a | n/a | 0.35 |
| **Pause between defences (s)** | 2 – 30 | n/a | n/a | 8 |
| **Defending distance (m)** | 5 – 25 | n/a | n/a | 12 |
| **Break the tow on straights** | on / off | n/a | n/a | on |
| **Tow to break: distance (m)** | 10 – 60 | n/a | n/a | 30 |
| **Minimum straight (m)** | 200 – 1500 | n/a | n/a | 400 |
| **Dirty air behind a car** | on / off | off | on | on |
| **Dirty air: distance (m)** | 5 – 40 | 20 | 20 | 20 |
| **Dirty air: throttle lift in corners (%)** | 0 – 10 | 3 | 3 | 3 |
| **Last-laps urgency** | on / off | n/a | n/a | on |
| **Last laps concerned** | 1 – 10 | n/a | n/a | 3 |
| **Extra aggression (%)** | 0 – 50 | n/a | n/a | 15 |
| **Stronger defence (%)** | 0 – 100 | n/a | n/a | 40 |

#### Traffic spacing (sidebar: **Spacing**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Base gap (s)** | 0.5 – 5 | 2.5 | 2.5 | 2.5 |
| **Distance added per AI (m)** | 0.5 – 5 | 2.8 | 2.8 | 2.8 |
| **Gap variation (%)** | 0 – 50 | 45 | 45 | 45 |
| **Maximum speed reduction (%)** | 2 – 20 | 14 | 14 | 14 |

#### Accidents and incidents (sidebar: **Accidents**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Avoid stopped or crashed cars** | on / off | on | on | on |
| **Obstacle speed (km/h)** | 5 – 50 | 25 | 25 | 25 |
| **Obstacle detection (m)** | 50 – 300 | 150 | 150 | 150 |
| **Level drop near an obstacle (%)** | 0 – 50 | 25 | 25 | 25 |
| **Caution near an obstacle** | 1 – 3 | 1.5 | 1.5 | 1.5 |
| **Avoidance offset** | 0.3 – 0.9 | 0.6 | 0.6 | 0.6 |
| **Recovery after contact** | on / off | on | on | on |
| **Crashed AI stop** | on / off | on | on | on |
| **Pit stop for damage** | on / off | n/a | off | off |
| **Minimum stop (s)** | 1 – 15 | 3 | 3 | 3 |
| **Maximum stop (s)** | 1 – 30 | 8 | 8 | 8 |
| **Clear track behind to rejoin (m)** | 30 – 300 | 120 | 120 | 120 |
| **Yellow flags (incident zone)** | on / off | on | on | on |
| **Zone start before the incident (m)** | 50 – 800 | 300 | 300 | 300 |
| **Zone end after the incident (m)** | 0 – 300 | 50 | 50 | 50 |
| **Hold after clearing (s)** | 0 – 60 | 10 | 10 | 10 |
| **Approach deceleration (m/s²)** | 2 – 10 | 5 | 5 | 5 |
| **Double yellow: reference time slower by (%)** | 5 – 200 | 15 | 15 | 15 |
| **Double yellow: Slow Zone speed (km/h, 0 = delta time)** | 0 – 150 | 0 | 0 | 0 |
| **Double yellow: fallback speed, unknown pace (km/h)** | 30 – 200 | 50 | 50 | 50 |
| **AC native yellow flag on the HUD** | on / off | off | off | off |
| **AdvancedIA flag panel while driving** | on / off | on | on | on |
| **On-screen incident messages** | on / off | on | on | on |
| **Delta: beeps** | on / off | on | on | on |
| **Player penalties under flags** | on / off | n/a | on | on |
| **Delta: mini-sector tolerance (s)** | 0 – 1 | n/a | 0.5 | 0.5 |
| **Penalty: throttle cut (s)** | 2 – 15 | n/a | 5 | 5 |
| **Offences allowed before disqualification** | 1 – 20 | n/a | 5 | 5 |
| **AI sanctions under flags** | on / off | n/a | on | on |

#### AI strategy (sidebar: **AI strategy**, Race only)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Individual pit-stop strategy** | on / off | n/a | n/a | on |
| **Tyre wear before stopping (%)** | 10 – 95 | n/a | n/a | 30 |
| **Fuel margin (laps)** | 0 – 3 | n/a | n/a | 1 |
| **Undercut and overcut (reacting to rivals’ stops)** | on / off | n/a | n/a | on |
| **Varied starting strategies** | on / off | n/a | n/a | off |
| **Average risk taking (%)** | 0 – 100 | n/a | n/a | 50 |
| **Spread between strategists (%)** | 0 – 100 | n/a | n/a | 60 |
| **Progressive mechanical failures** | on / off | n/a | n/a | on |
| **Failures: rate (per hour and per AI)** | 0 – 2 | n/a | n/a | 0.05 |
| **Failure: maximum pace loss (%)** | 3 – 30 | n/a | n/a | 12 |
| **Advanced strategy (pit-loss time, clean air, Safety Car)** | on / off | n/a | n/a | off |

#### Sanctions (sidebar: **Sanctions**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Track limits (at least three wheels off)** | on / off | n/a | on | on |
| **Warnings before a penalty (race)** | 0 – 5 | n/a | n/a | 3 |
| **Corner cut with a time gain: throttle cut** | on / off | n/a | n/a | on |
| **Throttle cut (s)** | 2 – 15 | n/a | n/a | 5 |
| **Jump start** | on / off | n/a | n/a | on |
| **Pit-lane speeding** | on / off | n/a | n/a | on |
| **Pit-exit line crossed** | on / off | n/a | n/a | on |
| **Penalty for procedural offences** | Drive-through / Stop-and-go / Time penalty (added to the result) | n/a | n/a | Drive-through |
| **Wrong way: black flag** | on / off | n/a | on | on |
| **Wrong way tolerated (s)** | 2 – 15 | n/a | 5 | 5 |
| **Laps to serve a penalty (then black flag)** | 1 – 5 | n/a | n/a | 3 |
| **Stop-and-go: stop (s)** | 5 – 30 | n/a | n/a | 10 |
| **Time penalty (s)** | 1 – 30 | n/a | n/a | 5 |
| **Unserved penalty added to the result** | on / off | n/a | n/a | on |
| **Give the place back after an off-track overtake** | on / off | n/a | n/a | on |
| **Time to give the place back (s)** | 5 – 30 | n/a | n/a | 15 |
| **AI sanction notices on screen** | on / off | n/a | on | on |
| **Your track limits handled by the app** | on / off | n/a | off | off |
| **Your offs in practice and qualifying** | Lap invalidated in the app / Warning only | n/a | Lap invalidated in the app | n/a |
| **Your race penalty (track limits, contacts)** | Time penalty (added to the result) / AC throttle cut | n/a | n/a | Time penalty |
| **Escalating penalties for repeat offences** | on / off | n/a | n/a | off |
| **Increase per repeat (s)** | 1 – 30 | n/a | n/a | 5 |
| **Maximum penalty per off (s)** | 5 – 60 | n/a | n/a | 30 |
| **Race report (CSV file)** | on / off | n/a | n/a | off |
| **Collisions and blue flags: AI sanctions** | on / off | n/a | off | off |
| **Collisions: you are judged too** | on / off | n/a | n/a | off |

#### Endurance and classes (sidebar: **Classes / Endurance**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Endurance layer** | on / off | off | n/a | off |
| **Multi-class** | on / off | off | off | off |
| **Gap between classes (%)** | 3 – 25 | 8 | 8 | 8 |
| **Class speed advantage (km/h)** | 1 – 15 | 4 | 4 | 4 |
| **Variation between stints (%)** | 0 – 8 | 3 | n/a | 3 |
| **Degradation over a stint (%)** | 0 – 5 | 1 | n/a | 1 |

#### Weather and tyres (sidebar: **Weather**)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Adapt pace to the weather** | on / off | on | on | on |
| **Manage dry and wet tyres** | on / off | on | on | on |
| **Live weather (progressive pace, anticipated tyres)** | on / off | off | off | off |
| **On-screen message on a weather change** | on / off | on | on | on |
| **Rain compensation without wet tyres (%)** | 0 – 30 | 15 | 15 | 15 |
| **Out-lap: tyre warm-up** | on / off | off | on | on |
| **Out-lap: level lowered by (%)** | 0 – 15 | 7 | 7 | 7 |
| **Lock-ups linked to tyre wear** | on / off | off | on | on |
| **Lock-ups: gain at the end of a stint** | 0 – 3 | 1.5 | 1.5 | 1.5 |
| **Flat spot: wear added per lock-up (km)** | 0 – 5 | 1 | 1 | 1 |
| **Pace from tyre wear, compound and fuel load** | on / off | off | off | off |

#### Track light panels (sidebar: **Track light panels**)

Ticked by default in every profile, Hotlap included. The yellow panels (yellow flag, Safety Car, VSC, FCY) are always on and have no switch. See [Track light panels](#track-light-panels).

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Red · red flag** | on / off | on | on | on |
| **Blue · blue flag shown to you** | on / off | on | on | on |
| **White · very slow vehicle ahead** | on / off | on | on | on |
| **Orange · slippery track** | on / off | on | on | on |
| **Green · end of zone, neutralisation and restart** | on / off | on | on | on |
| **Green duration (s)** | 0 – 15 (0: no green) | 5 | 5 | 5 |
| **Delay before a less important colour (s)** | 0.5 – 5 | 1.5 | 1.5 | 1.5 |

#### Racing rules: **Racing rules on** view

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **No change of direction under braking** | on / off | on | on | on |
| **Neutralisation after a major incident** | Local yellow zone / FCY: whole track / VSC: reduced pace / Safety Car | Local yellow zone | Local yellow zone | Local yellow zone |
| **Major incident: car stopped on track (s)** | 5 – 60 | 15 | 15 | 15 |
| **FCY: fallback speed, unknown pace (km/h)** | 40 – 150 | 80 | 80 | 80 |
| **FCY: reference time slower by (%)** | 10 – 150 | 50 | 50 | 50 |
| **VSC: reference time slower by (%)** | 10 – 80 | 30 | 30 | 30 |
| **Minimum neutralisation time (s)** | 10 – 180 | 30 | 30 | 30 |
| **Red flag on a serious accident (practice, qualifying, race)** | on / off | on | on | on |
| **Red flag: cars stopped on track** | 2 – 10 | 3 | 3 | 3 |
| **Red flag: fallback speed, unknown pace (km/h)** | 40 – 150 | 80 | 80 | 80 |
| **Red flag: reference time slower by (%)** | 10 – 200 | 60 | 60 | 60 |
| **Red flag: minimum suspension (s)** | 20 – 600 | 60 | 60 | 60 |
| **Red flag: tyres changed in the pits (stop counts)** | on / off | off | off | off |
| **Restart after a red flag** | Rolling start (RS) behind the Safety Car / Standing start (SS) from the grid | rolling | rolling | rolling |
| **Overtake Mode (F1 2026, within one second at detection)** | on / off | off | off | off |
| **Overtake Mode: detection gap (s)** | 0.3 – 2 | 1 | 1 | 1 |
| **Overtake Mode: level gain (%)** | 0 – 5 | 2 | 2 | 2 |
| **Player DRS: beep and panel** | on / off | on | on | on |
| **DRS: racing rules (rain, flags, start, Safety Car, red flag)** | on / off | off | on | on |
| **DRS: leader laps before enabling (start, SC, red flag)** | 0 – 5 | 1 | 1 | 1 |
| **AI DRS: opened in the zones** | on / off | on | on | on |
| **Beeps (DRS and delta): volume (%)** | 25 – 400 | 200 | 200 | 200 |
| **BoP: pace evened out within each class** | on / off | off | off | off |
| **BoP: maximum correction (%)** | 0 – 5 | 2 | 2 | 2 |
| **Pro-Am driver ratings (Bronze to Platinum)** | on / off | off | off | off |
| **Slower class: predictable line** | on / off | off | off | off |

#### Racing rules: **Mandatory stop in the race** view (Race profile)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Mandatory stop in the race** | on / off | off | off | by race distance until you set it (100 km or less: off; longer: on) |
| **Window opens (% of race)** | 5 – 95 | 25 | 25 | 25 |
| **Window closes (% of race)** | 5 – 100 | 75 | 75 | 75 |
| **New tyres at every stop (pit rules active)** | on / off | on | on | on |
| **Repairs at every stop in the race (bodywork, suspension, engine)** | on / off | on | on | on |
| **Change dry compound (F1)** | on / off | off | off | off |
| **Minimum stop time (s, 0 = free)** | 0 – 120 | 0 | 0 | 0 |
| **Maximum stint (min, 0 = free)** | 0 – 240 | 0 | 0 | 0 |
| **Fuel at enforced stops** | Refuel at the stop / Race fuel from the start / Left to AC | Refuel at the stop | Refuel at the stop | Refuel at the stop |
| **Pit lane closed under neutralisation** | Always open / Closed under FCY / Closed under FCY and for 3 Safety Car laps | Always open | Always open | Always open |
| **Pit window opening message** | on / off | on | on | on |

#### Racing rules: **Safety Car** view (Race profile)

| Setting | Range | Track day | Practice / Qualifying | Race |
|---|---|---|---|---|
| **Safety Car if the incident escalates** | on / off | off | on | on |
| **Overtaking allowed after the restart** | At the control line / As soon as the Safety Car pits | At the control line | At the control line | At the control line |

#### Global options (sidebar: **Global options**, shared by all profiles)

| Setting | Range | Default |
|---|---|---|
| **Requested level mode** | **Automatic** / **Native if confirmed** / **Grip bonus allowed** / **Cap at 100%** | **Automatic** |
| **Allow the grip bonus** | on / off | off |
| **Front radar (light extra braking)** | on / off | on |
| **Track memory** | on / off | off |
| **Override native AI awareness** | on / off | off |
| **Detailed log** | on / off | off |
| **Side threshold (m)** | 0.1 – 1 | 0.3 |
| **Side range (m)** | 2 – 8 | 5.5 |
| **Margin (m)** | 2 – 15 | 6 |
| **Speed gain (s)** | 0 – 2 | 0.8 |
| **Grip bonus per level point** | 0 – 0.01 | 0.004 |
| **Personality seed** (**New draw**) | 0 – 2147483647 | 19731019 |

#### In-game overlay (sidebar: **In-game overlay**, shared by all sessions)

| Setting | Range | Default |
|---|---|---|
| **UNLOCK · MOVE · SIZE** / **LOCK THE POSITION** | locked / unlocked | locked |
| **PUT BACK ON SCREEN** | button | centred at the top, 0.85x |
| **Size** | 0.50x – 1.50x | 0.85x |
| **Background** | **OPAQUE** / **DIMMED** / **TRANSPARENT** | **OPAQUE** |
| **Background opacity (%)** | 0 – 100% | 86% |
| **Display** | **With information** / **Always** | **With information** |
| **Information time (s)** | 0 (**while they last**) – 60 | **while they last** |
| **Content opacity (%)** | 30 – 100% | 100% |
| **Window text size** | 0.5x – 1.5x | 0.85x |
| **App sounds (beeps)** | on / off | on |
| **App overlay** | on / off | on |
| **Session info** | on / off | on |
| **Flag explanation** | on / off | on |
| **End-of-race summary** | on / off | on |
| **Replace the AC session box** | on / off | on |
| **Take over AC messages** | on / off | on |
| **Hide the original messages** | on / off | on |
| **Hide system messages (CSP)** | on / off | on |
| **Hide AC flags (CSP)** | on / off | on |
| **Click-through when locked** | on / off | on |
| **Hide in replays** | on / off | on |
| **Hide in the pits** | on / off | off |
| **App desktops**: **Desktop 1** to **Desktop 4** (overlay shown on that AC app desktop) | on / off | on |
| **Elements on this desktop**: **Session line**, **Flag panel**, **Explanation and recap**, **Instruction pills** (per AC app desktop) | on / off | on |

## Session log

**Where it is.** Every launch of the game writes `Documents/Assetto Corsa/logs/AdvancedIA.log`. **DIAGNOSTICS › SESSION LOG** shows its exact path and size.

**Rotation and size.**
- Reloading the app within the same launch carries on in the same file.
- At each new launch the previous files shift: the three previous launches are kept as `AdvancedIA.1.log` (the most recent) to `AdvancedIA.3.log`.
- If a previous log cannot be moved at launch (held open by another program), no recent log is overwritten (at most the oldest one is dropped): the new launch carries on in `AdvancedIA.log`.
- When the file reaches 4 MB, the log goes on in a new `AdvancedIA.log` and the older files shift the same way, so the end of a long race is logged too; at most four files are kept in all.
- If an older log is held open by another program when the switch is due, no recent log is overwritten (at most the oldest one is dropped): the log stops at 4 MB with a notice.
- Rarely, if Windows refuses that switch halfway (a log file held open by another program), the part set aside stays as `AdvancedIA.next.log`, a fifth file. It is never overwritten: while it is there, the log stops at 4 MB with a notice. Move or delete it once you no longer need it.
- The switch in the **SESSION LOG** heading (Diagnostics, on by default) switches it off. **Detailed log** (Global options) adds every AI state change.

**What it contains.**
- New lines are added every two seconds and at shutdown. Each one has the real date and time, the engine time in seconds, the level (INFO, WARN, ERROR, and DEBUG with **Detailed log**), the car index (-1 when no car is concerned) and the event.
- Events cover the session and profile, incidents and yellow zones, crashed AI, neutralisations, the Safety Car, pit stops, tyres, fuel and repairs, headlight flashes between AI, contacts, blue flags, the weather, your flags and penalties, lost CSP capabilities and errors.
- A summary is written every minute: the AI states at that moment, plus the counters of the past minute (overtakes attempted, completed and aborted with their reasons, yields, yields where nobody passed, defences, avoidances, contacts, recoveries after a contact, flashes, anti-weaving blocks, incidents, stopped AI, AI tyres, AI DRS openings).

**The log file is written in French**, even with the English interface, and without accents (the DIAGNOSTICS window shows the same lines in English when the interface is in English). The most useful lines to search for:

| Line starts with | Meaning |
|---|---|
| `=== AdvancedIA Beta … : lancement` | Start of a game launch, with the app version |
| `compilateur JIT:` | Whether the enlarged JIT cache is in use (all cars driven in one protected call) or not (one by one) |
| `AI flood de CSP au lancement:` | CSP AI flood state as loaded by CSP at this launch (`actif` / `inactif`) and its minimum track length |
| `session:` | Detected session: index, CSP type, race.ini type, `(Track Day)`, track, number of cars, spline length |
| `profil:` | Profile in use (`J` Track day, `P` Practice, `Q` Qualifying, `C` Race, `H` Hotlap), `(automatique)` or `(manuel)` |
| `onglets:` … `; regles:` | Sections ticked in this profile, and the rule set recognised (`base`, `F1`, `F1_2026`, `GT`, `Endurance`, `personnalisees` = custom, `decochees` = off) |
| `sens lateral:` | Lateral direction in use. `-1 / -1` is expected. With `provisoire (convention d AC, pas encore confirme par la mesure)` the usual direction is assumed and still being measured; lateral moves are written with it. `0 / 0 (en attente de mesure, aucun deplacement lateral)`: unknown, nothing lateral is written (no longer expected since Beta 2.0.4). Related lines: `sens lateral mesure: a / b`, `sens lateral provisoire confirme par la mesure: -1 / -1`, `sens lateral: mesure contraire a la convention d AC (a / b), n sur 3, non retenue`, `sens lateral repare: -1 / -1 (enregistre a / b ; …)`, `sens lateral retabli: -1 / -1` |
| `repartition des IA` | AI distribution at session start: plan, cars placed (`posees en piste sur … prevues`), check after 3 s (`roulent normalement` / `en difficulte`); each car in trouble is named with its model and the reason (`aux stands` in the pits, `hors piste` off track, `lente` slow, `glissade` sliding) |
| `cession finie` / `cession:` | End of each yield: `cession finie: A -> B : reason apres … s (decalage voulu …, atteint … soit … m vers la droite/gauche, piste alors … m a gauche, … m a droite ; borne la plus basse …)`; reasons `suiveur passe`, `duree maximale`, `drapeau jaune` and others, and for a lost follower the test that lost it (Beta 2.0.6): `suiveur perdu (absent de la perception)`, `(au-dela de la detection)`, `(ne se rapproche plus)` or `(bloque derriere)`. In the race, `cession: A garde son ecart, B arrive derriere (… m, +… km/h)` when a yielding AI waits before coming back to its line (Beta 2.0.6) |
| `depassement` / `depassement fini` | Each overtaking attempt the app starts (`depassement: A -> B (trigger, gap, speed difference)`; trigger `rapprochement` closing, `retenue` held up, `invitation`, `cession` the car ahead yields, `cible lente` an abnormally slow AI ahead) and how it ended (`reussi`, `cible plus rapide`, `cote ferme`, `sans rapprochement`, `suiveur rapide`, `cible perdue`, `drapeau jaune`…; also `rendue a AC` handed back to AC: pits, off track or not driven, `cede a son suiveur` yielded to its follower, `evitement d un obstacle`, `contact, reprise au calme`, `tete-a-queue`), after how long and the minimum gap. After a `cible plus rapide` the app leaves that target alone for 45 s, then 180 s, then 600 s (180 s at most in a race), except for a real closing move or an abnormally slow target |
| `evitement:` | Each avoidance episode (Beta 2.0.6): `evitement: X evite Y (d m, l m de cote dans son cap, a a / b m de la trajectoire, part s, cote libre)` (or `cote bloque`): the AI, the car it avoids, the gap, the side gap in the AI's heading, both cars' distances from the AI line (`?` when unknown), the share of the avoidance effect and whether its side is free. At most one line every 5 s per AI and 3 per second for the whole field |
| `tete-a-queue, contexte` | What the app was commanding an AI just before it spun: state and for how long, time since its last manoeuvre, lateral offset, caution and aggressiveness against their usual values, level, slipstream, app braking |
| `drapeau d AC:` | Every change of AC's own race flag while the app does not set it (`1 (depart)`, `2 (jaune)`, `12 (bleu)`…), to check the track light panels in game |
| `capacite <name>: echec (…)` / `capacite <name>: coupee apres 3 echecs` | The first failure of a CSP function the app uses, with CSP's error text, and when the app stops using it after three failures (once per launch) |
| `relance:` / `grille:` / `feux:` | How a race restarts after a red flag (`relance: depart arrete (SS)`, `relance arretee indisponible (<reason>): depart lance`), the grid (`grille: formation, 12 voitures, 24 places (AC_START)` or `places calculees`, `grille: delai maximal`), the lights (`feux: allumage`, `feux eteints apres 6.4 s: depart`), `faux depart du joueur`, `depart arrete annule: nouvel incident` |
| `panneaux lumineux du circuit:` | Light panels found in the track configuration or not (`detectes (extension\ext_config.ini)`, `non detectes`, followed by how many files were read and how many includes were not read: not found, outside the track and CSP folders, beyond the limit), then each colour the app shows on them and why (`jaune (drapeau jaune)`, `bleu (drapeau bleu)`, `rendus a AC`); `drapeau 5 de l app encore affiche apres restitution, restitution renvoyee` when CSP keeps showing the app's last flag after handing it back, then `… remplace par le drapeau de depart d AC` after 3 restores (INFO for the yellow, WARN for any other flag) |
| `vehicule lent devant le joueur` | White flag; the slow car, its speed and how far ahead of you |
| `avertissement du joueur` | Your last tolerated infringement (black-and-white flag) |
| `voiture du joueur endommagee` | Black flag with an orange disc, with the damage read |
| `mise a jour` | The launch check (`mise a jour disponible: Beta … (publiee le …, … octets)`, `… est la derniere version`, `aucune version publiee sur GitHub`), each install step (`telechargement de la …`, `… prete, empreinte et contenu verifies ; copie a l arret`, `… installee (…), commandes des IA rendues a AC et redemarrage de l app`), refusals and errors (`refusee en conduite`, `echec reseau (statut …)`, `empreinte SHA-256 differente`, `contenu du paquet refuse`, `ecriture impossible`, with `version actuelle conservee`), rollback (`version precedente … non proposee` when it was kept for another version), recovery at launch (`copie interrompue (A -> B), A remise en place au lancement`, `installation interrompue rattrapee: A remise en place, B a refaire`) and, after the restart, `mise a jour reussie: A -> B` |
| `invitation du joueur non suivie` | You moved aside right in front of an AI (at least 2 m, within 40 m) and it has not started to pass after 3 s. The line gives the distance, the lateral gap, the speed difference, both yaw rates and the reason (yellow flag, braking, corner, rest after a manoeuvre, anti-zigzag cap, car alongside, too slow, `joueur plus rapide` you were pulling away, `virage` a corner tighter than 0.4 g outside the race…) |
| `appel de phares du joueur` | Each of your headlight flashes, with the AI targeted within the flash range, the nearest one (distance, your speed advantage), how many saw it and how many understood it; `cede sur appel de phares du joueur` is logged when an AI yields to it |
| `IA anormalement lente` | The AI at the head of a slow queue, running below 60% of its own usual pace at that spot (its class's learned pace corrected by its usual relative pace, `habituelle de l IA`; a slow road car among GT cars is never reported), for 20 s with a car stuck behind it (within 60 m). A car alongside it is never taken for the car ahead (the nearest car ahead that is not alongside is), and no time is counted while it accelerates by more than 2 m/s², for example when it pulls away from a hold-up (Beta 2.0.6). After 5 s it is an obstacle the cars behind drive around (line `IA lente a contourner:`). Damaged (suspension 0.2 or body 150) and slow for 30 s: `endommagee …, ramenee a son stand (le deplacement la repare)` (track day, practice, qualifying: brought back to its pit, the move repairs it) or `arret aux stands demande` (race: pit stop requested; once per session when the Rules tab is unticked). While the AI's own usual pace is still unknown (its first 20 s of free driving), the line is written from its class pace (`habituelle de l IA inconnue, diagnostic seulement`) and nothing is commanded in a race; outside the race it is judged against its class pace instead, below 50% of it (`habituelle de l IA inconnue, allure de la classe`). The line gives the driver, the car model, the speed, the class pace, the cars queued behind, the AI state, whether the app commands it, any speed limit the app imposes, the damage (body, suspension, engine, gearbox), its position, its pedals, the app's brake and pit request, and whether CSP has retired the AI (`retraite CSP oui` / `non`, Beta 2.0.6). The end line gives the real reason: `roule de nouveau normalement` (back to its pace) or `ne retient plus le trafic … (rentree aux stands, hors piste, roule au pas, plus aucune voiture derriere…)` |
| `IA lente a contourner` | The moment an abnormally slow AI becomes an obstacle for the cars behind (its speed, its usual pace, the cars queued behind) |
| `sorties des stands etalees` / `sortie des stands:` | Staggered pit exits: the draw, then each AI's planned turn and actual exit (`attente annulee` = left early). After a red flag, the release in the frozen order (`X attend Y`, `X attente maximale (Y)`, `X ne part pas, Y sort`) and, for an AI still in its box 10 s after its turn (Beta 2.0.6), `X encore a son emplacement N s apres l ouverture de sa sortie (V km/h ; commandes de l app: … ; demande d arret AC: … ; reparation AC: …)`: the app commands holding it (`pitHold`, `rulePit`, `stopHold`, `scPark`, `pitRepair`, `minPitTime`, `laneGuard`, or `aucune`), then `oui` or `non` for AC's pit request and AC's repair |
| `AI flood de CSP:` | The app changed CSP's AI flood (`desactive` = off, `active` = on, `reglage d origine rendu` = original restored), effective at the next launch |
| `resume:` | Summary every minute. `abouties` counts only yields where a follower really passed, `cessions sans passage` the others, `contacts` real contacts between cars (once per pair every 10 s) and `reprises au calme` the recoveries after a contact |
| `cout par image mesure par:` | The clock used for the cost per frame shown in the summary (`compteur Windows`, `os.preciseClock`, or `os.clock (1 ms)`, whose maximum is rounded to the millisecond) |
| `jonction des stands:` | The pit exit merge point learned from the first car leaving the pit lane (`relevee a … m`), each AI held at the end of the pit lane while a car on track arrives (`X attend Y (a la jonction dans … s, … m avant elle)`) and its release (`repart apres … s (piste libre / attente maximale)`, 10 s at most). The hold is for track day only |
| `depart: peloton a` | Race start measurement: field speed after the start delay, radar brake applications |
| `incident:` / `neutralisation:` / `drapeau rouge:` | Incidents, neutralisations (FCY, VSC, Safety Car, with the reason; Beta 2.0.6: the rule and the car(s) that started it, `neutralisation: vsc (sur la trajectoire : <name>)`, `(arretee longtemps hors de la trajectoire : <name>)` or `(plusieurs voitures immobilisees en piste : <names>)`) and red flags |
| `voiture de securite:` | Safety Car phases: parked, released, `sortie de son stand apres … s`, `en piste`, `rentre ce tour` |
| `drapeau bleu:` | Blue flags given to you |
| `contact:` | Contacts between cars (at most 3 lines per second between AI; always those involving you). A pair still touching at under 3 km/h difference is not logged again every 10 s (Beta 2.0.6) |
| `zone jaune` | Yellow zones (yellow flags on): `zone jaune ouverte: X a … m (simple)` or `(double)`, then `zone jaune: X passe en double` or `zone jaune: X redevient simple` (Beta 2.0.6) when it changes (at most one such line every 3 s per car), and `zone jaune fermee: X apres … s` |
| `erreur de pilotage:` | An AI driving mistake |
| `pneus poses:` / `reparations` / `carburant` | Tyres fitted (compound and previous one), repairs made, fuel requested and fuel before/after the stop |
| `penalite du joueur:` / `disqualification du joueur:` | Your penalties and disqualification |
| `abandons oublies:` | The next race began in the same session: the AI retired in the previous race race again (never a car that left the session or the Safety Car; Beta 2.0.6) |
| `sanctions remises a zero:` | The next race began in the same session: your offences of the previous race are forgotten and the AI it disqualified race again (Beta 2.0.6) |
| `messages d AC:` | Whether hiding AC's original messages works at this launch |
| `profils mis a jour` / `premiere installation` | Settings migrated after an update / first installation defaults |
| `fin de course:` | Your end-of-race summary |
| `course relancee:` | The race restarted or the next race began in the same session: your summary and starting place start again; `(horloge de session revenue de … s a … s)` when the session clock starting again after the finish gave it (Beta 2.0.6) |

**Sharing it when reporting an issue:**
1. Reproduce the problem, then note the approximate time (each log line carries the real clock time).
2. Close the game, or at least end the session, so the last lines are written. If you have restarted the game since, the session you want is in `AdvancedIA.1.log` (or `.2`, `.3`).
3. Open an issue on this repository and attach the log file (zip it if it is large). Add:
   - the app version, your CSP version (shown in **DIAGNOSTICS**), the track, the cars;
   - the Content Manager mode and session type, the number of AI;
   - what you expected and what happened.

**AI strategy, sanctions and race lines**:

| Line | Meaning |
|---|---|
| `strategie: X plan n arret(s), prochain vers le tour l (pneus\|carburant), risque r %` | X's plan to the finish and what limits its stint. |
| `strategie: X arret demande (cause)` / `strategie: X reste dehors (overcut sur Y)` | The strategist calls X in (tyres, fuel, undercut, covering an undercut, neutralisation, failure), or keeps it out. |
| `strategie: X arret obligatoire avance (undercut)` / `… avance (couverture de Y)` / `… retarde (overcut sur Y)` | The mandatory stop brought forward or delayed by the undercut, the cover or the overcut, inside the window. |
| `strategie de depart: X part en <pneu> au lieu de <pneu> (plus tendre\|plus dure, place n)` / `strategie de depart: gommes de <modele> non classees` | **Varied starting strategies**: X starts on another dry compound, or a model whose compounds cannot be ranked keeps its tyres. |
| `degats: X appelee aux stands (carrosserie …, suspension …, boite …, moteur …)` / `degats: X attend la fin du drapeau pour rentrer` | **Pit stop for damage**: X is called in for repairs, or waits for the flag to end. |
| `passage en piste: X, <programme>, n tour(s) prevu(s), pneu P, carburant n L, attente n s` / `… reste aux stands …` / `… second tour rapide …` / `carburant du passage: n L` | **Practice and qualifying: real AI runs**: the run X starts, a run not started for lack of time, a second flying lap, the run fuel. |
| `prereglages exportes:` / `prereglages importes:` | Export or import of the preset file: number of presets and profiles, where (Documents or the app folder in CSP), values corrected and items ignored on import. `export des prereglages impossible` / `import des prereglages refuse: <reason>, rien n a change` when it fails. |
| `tour de sortie: X pneus a chauffer (niveau -x %)` | X's out-lap after a stop, slightly slower. |
| `usure: X blocage, pneu … +km km (usure w %, asymetrie a %)` | A lock-up added a flat spot to that tyre. |
| `panne: X kind (perte x % sur t s), retour aux stands` / `panne: X reparee aux stands` | A progressive failure, and its repair. |
| `aspiration: X casse l aspiration de Y (gap m, ligne droite len m)` | A leader breaks a direct rival's tow with one move. |
| `usure des pneus: echelle verifiee sur X (a % a b % en n tour(s))` / `usure des pneus non fiable ici (X : w % apres n tours) : ni arret pour les pneus, ni blocages lies a l usure` | Tyre wear scale checked in game, or judged unreliable on this car/track. |
| `strategie: X arret retenu jusqu a l ouverture de la fenetre obligatoire` | A non-critical stop waits for the mandatory window. |
| `strategie: X pneus non changes a l arret (usure w %) : plus d arret pour les pneus` / `strategie: X pas de carburant ajoute a l arret : plus d arret pour le carburant` | A stop changed nothing: that cause is not asked again. |
| `resume: … \| aspiration cassee n (finies n), air sale n` | Minute summary, written only when not zero. |
| `meilleur tour: X 1:39.312 (niveau moyen en virage l, grip g, prudence moyenne en virage c)` / `resume: … \| meilleur tour reel : 1:39.312, X` | Beta 2.0.6, practice, qualifying and race: a new personal best lap of an AI, with the mean level, grip and caution the app wrote in corners on that lap; only laps really driven while the app was running count (both line crossings seen, no pit visit, AC's lap time matching the time the app measured), so the laps AC fills in when a session is left early never do. The minute summary gives the field's best real lap. |
| `IA de nouveau en piste n s apres son depannage, X` / `IA encore aux stands n s apres son depannage (…)` | Beta 2.0.6: an AI towed to its pit box by the app (or back in its box without leaving the pit lane) is back on track; or it is still in the pits 90 s after the app's last hold, once, with what is seen: the app's and AC's pit requests, the app's stop pulse, AC's repair and CSP's retirement flag. |
| `fin de course: n derniers tours, agressivite +x %, defense +y %` | Last-laps urgency has started (once per session). |
| `tour invalide IA: X (secteur n[, dernier secteur : tour suivant aussi])` | Practice or qualifying: X's lap invalidated by the app. |
| `limites de piste IA: X avertissement k / n` / `… zone ignoree a m m …` / `… X, sanction annulee (zone ignoree)` | Track-limit warning; a place where the AI line leaves the limits; a warning taken back. |
| `sanction IA: X a double Y sous drapeau jaune (infraction k / n), pied leve s s` / `IA disqualifiee: X, n depassements sous drapeau jaune (dernier : Y)` | An AI pass under a yellow flag or a neutralisation: lift-off, then disqualification beyond the offences allowed. Under a red flag (Beta 2.0.6): `… sous drapeau rouge …` and `IA disqualifiee: X, n depassements sous drapeau (dernier sous drapeau rouge : Y)`. |
| `sanction IA: X penalite de temps +s s (reason), total +s s` | Time penalty in the corrected classification. |
| `sanction IA: X coupure des gaz s s (virage coupe, gain g s)` | Throttle cut for a corner cut with a gain. |
| `sanction IA: X drive-through\|stop-and-go (reason), a purger en n tours` / `sanction IA purgee: X …` | Penalty to serve in the pits, and served. |
| `sanction IA: X drapeau noir (contresens\|penalite non purgee\|trop d infractions)` | Black flag: the AI is parked at its box. |
| `limites de piste joueur: avertissement n / N` / `limites de piste joueur: penalite de temps +s s, total +s s` / `limites de piste joueur: coupure des gaz s s demandee a AC` | Your track limits handled by the app (optional): warning, time penalty (`, coupure des gaz refusee par AC` when AC did not apply the throttle cut), AC throttle cut requested. |
| `tour invalide joueur (app): secteur n` / `limites de piste joueur: sortie au secteur n (avertissement seulement)` | Your lap invalidated in the app, or a warning only (practice and qualifying, optional). |
| `limites de piste joueur: penalites d AC actives (…)` / `limites de piste joueur: AC sanctionne encore les coupes (…)` | AC's own penalties are still on while the app handles your track limits: switch them off in Content Manager. |
| `rapport de course ecrit: AdvancedIA-race.csv (n voitures)` / `rapport de course: ecriture impossible (…)` | Race report written, or not (optional). |
| `bilan de course (arrivee): …` / `bilan des contacts: …` / `bilan des incidents: …` / `bilan zone n (a-b m): …` / `bilan des fins de tentative: …` | Race summary at the end of the race (Beta 2.0.8): real overtakes between AI cars, contacts by kind, incidents, cars put back on track, tows, retirements, slipstream push time and gap at the braking points, overall and per twelfth of the lap; how the app's own overtaking attempts ended. |
| `bilan de course ajoute au fichier: AdvancedIA-courses.csv` | One line per race added to the summary file in the game's logs folder. |
| `IA accidentee: X immobile hors piste apres n essai(s), repose en piste demandee` / `IA accidentee: X reposee en piste a m m, …` | An intact AI stopped off the track is put back on the racing line (Beta 2.0.8). |
| `stands IA: X a v km/h dans la voie (limite l km/h)` / `stands IA: X sortie de la voie m m avant la jonction` | Pit-lane speeding; pit-exit line crossed. |
| `passage de penalite a l emplacement: X, non compte comme arret` | A penalty pass at the box: not a stop. |
| `place a rendre IA: X doit rendre la place a Y (s s)` / `place rendue IA: …` / `… annulee (cause)` | Place to give back after an off-track overtake. |
| `faux depart IA: X, m m, v km/h, s s avant l extinction` | AI jump start at the app's standing start. |
| `classement corrige (le classement d AC reste inchange): …` | The app's corrected classification (only with a time penalty). |

## Compatibility and known limitations

**What the app drives.**
- The classic physical AI opponents exposed by CSP (`ac.getCar`), in offline sessions.
- Traffic Planner's kinematic cars and alt-online modes are not driven. Earlier links to Traffic Planner were removed.
- **Older CSP versions** are read field by field (Beta 1.57). A session or car field that an older CSP does not have is tried once, remembered as missing for the whole launch, and then read as absent with a neutral value (not online, not a replay, no DRS…), with no extra cost per frame. The log lists them once (`champs de CSP absents (version plus ancienne, lus comme absents): session … | voitures …`), and so does **DIAGNOSTICS › CSP capabilities**. Only a missing car count or session index stops the app, with *Cannot read the game state* and the field name. The reference version is still **CSP 0.3.0-preview675**; features that need a newer CSP stay listed as missing in DIAGNOSTICS.
- **Alt-online modes** (`isAltOnlineRace`: a fake online race run by a CSP New Modes Lua script) are reported by CSP as online even when you are offline. The app suspends its commands there, as online, because such a script may drive the AI itself. Since Beta 1.57 the status, the HOME banner and the log name this mode instead of saying "online".
- There is no dependency on or integration with RARE. Pure is not a code dependency either: weather data comes from CSP. Real-world testing with Pure is still listed as open in [docs/VALIDATION.md](docs/VALIDATION.md).
- **Other AI apps**: known windows of other AI controllers raise a warning (*Another AI app detected*). Their presence does not prove they actually drive the AI, and the app does not try to arbitrate their commands.
- **CSP access**: what the app can do is whatever `physics.allowed()` grants. It never bypasses a CSP restriction.
- Tracks need no script and no file is changed. Per-track no-manoeuvre zones are optional.
- **Profiles** are chosen automatically from `race.ini` for every Content Manager mode (Track day, hotlap, time attack, drift, drag, Practice, race weekends); the CSP session type is the fallback.
- **Recognised cars and tracks** (car signatures, tyre compounds, track configurations) are no driving validation: each track and car still has to be seen in game.

**Known limitations.**
- **AI turn signals depend on the car model:** the app drives them through CSP's target car, but some car mods have no turn signals, or have them swapped left and right in their model.
- **Red flag and penalties.**
  - AC has no native red flag; AdvancedIA shows its own on the overlay. AC cannot suspend a race, so its clock keeps running during a red flag.
  - AC adds no time to the classification, so penalties are native throttle cuts (no drive-through or stop-and-go imposed by the app). They need race settings that allow that penalty.
- **Your track limits handled by the app** (optional): AC's lap times, grid and classification never change; time penalties exist only in the app's corrected classification. The AC throttle cut option depends on the race settings (to be checked in game with Content Manager's penalties off). If you use another track-limits app for your own car (for example Mavil Track Limit Manager), use one app or the other for your track limits, and switch off the **Sanctions** section if that app also penalises the AI.
- **FCY and Slow Zone** are judged on the delta time (average over each mini-sector of about 250 m), as with the F1 delta. They are not an 80 km/h limiter.
- **F1 2026**:
  - Active aero is rendered through AC's DRS on cars that have one, with no wait.
  - Overtake Mode is emulated for the AI only, through their level.
  - Parc fermé, track limits and the pit exit line remain AC's.
- **DRS** is disabled and restored by the app according to the rules (`physics.allowCarDRS`), and opened for the AI in the zones (`physics.setCarDRS`). GT3 and WEC cars have no DRS in reality.
- **AI driving mistakes.** CSP does not document the exact effect of the wheelspin "severity" (`physics.setAITractionMistake`). Its value (1.4) and the default rate are still to be confirmed in game.
- **The braking zone is emulated** through caution: the CSP SDK exposes no AI braking distance, and `setAIBrakeHint` is not a distance API.
- **A level above 100%** is written natively in **Automatic** mode (`physics.setAILevel` accepts 0 to 2). CSP documents the value it reads back (`aiLevel`) from 0 to 1 only, so the 1.05 read-back may come back capped at 1.00; it is logged, and the effect beyond 100% then depends on how AC uses the value. The grip bonus (opt-in) adds grip on top of it, and replaces it only when the read-back proves a cap; **Native if confirmed** caps at 100% in that case.
- **Left/right sign.** Until it is measured, the app uses Assetto Corsa's usual direction (-1 / -1) provisionally, so lateral moves are written from the first session. The measurement confirms it, or corrects it only after three identical contrary measurements in a row (see [Troubleshooting](#troubleshooting)).
- **Tyres.** A real compound is only changed in the pits (stopped, or driving in the pit lane) or on the grid before the start. The rain grip compensation is suspended when the native wet-tyre state cannot be confirmed.
- **Spacing** needs `physics.setAITopSpeed` and only acts in the Track day profile.
- **The Safety Car never leads the field through the pit lane**: the queue always stays on the track behind it.
- **The Safety Car must be on the Content Manager grid.** Extra copies of its model appear in the driver list and classification, even though they never race. Its exit through the pit lane is still to be confirmed in game.
- **The spacing speed cap** is restored to "unlimited": a cap set by another app cannot be restored exactly. How quickly the distances converge depends on the native driving and remains to be observed in game.
- **CSP AI flood changes** only take effect at the next launch of the game.
- **Several CSP functions have only been verified offline** (HUD flag, forced stop, AI headlight flashes, parked car, return to pits, among others). See [docs/VALIDATION.md](docs/VALIDATION.md).
- **Performance.**
  - The app enlarges the JIT compiler cache of its virtual machine and then drives all cars in one protected call. If CSP does not expose that option, it drives them one by one, as before (`compilateur JIT` line in the log).
  - The offline benchmark of the current version is in [docs/MESURES.md](docs/MESURES.md). That bench does not replace an in-game measurement and is no FPS or physics guarantee.
- **Language.** The session log file is written in French (without accents), whatever the interface language; the DIAGNOSTICS window translates its lines into English with the English interface. The documentation is in English.

## Troubleshooting

**The status says "Online session", "CSP alt-online mode" or "Cannot read the game state", and the app does nothing.**
- **Online session**: CSP reports a real online race. The app never drives AI online.
- **CSP alt-online mode**: the session was started by a CSP New Modes script that CSP reports as online, even with your connection off. Start a normal offline session from Content Manager instead (Practice, Race, Race weekend, Track day). The log line is `suspension: mode alt-online de CSP …`.
- **Cannot read the game state**: CSP did not answer the app's read of the session state. The log line `suspension: lecture de l etat du jeu impossible (<error>)` gives the error. Check your CSP version and send the log (`Documents\Assetto Corsa\logs\AdvancedIA.log`) with a screenshot of **DIAGNOSTICS** when you report it.
- In all three cases the app sends no command and gives the AI back to the game, exactly as before Beta 1.57; only the texts differ.
- **With an older CSP** (before Beta 1.57, one missing field could make the app look "online" for ever): the log line `champs de CSP absents …` lists the fields your CSP lacks, and the app runs without them. If the status still says *Cannot read the game state*, the log names the essential field that is missing: updating CSP fixes it.

**The settings window does not appear.**
- It opens by itself in the pause menu (Esc) or the setup/pits screen, and closes itself when you drive again. While you
  drive, open it from AC's apps bar if you want it.
- Check that the folder is exactly `assettocorsa/apps/lua/AdvancedIA` (with `manifest.ini` directly inside, not `AdvancedIA-main` or a nested folder), and that CSP is enabled.
- The app also has an icon among the setup screen's settings apps.

**The status says "No section enabled: native AI".** The profile in use has no section ticked. On a Track day this happens when **Built-in preset for the session detected** is off or the profile is chosen by hand. Load a built-in preset on **HOME** (for example **Nordschleife Touristenfahrten**) or tick sections in **SETTINGS**.

**The AI never move aside, pull out or avoid anything.**
- Check **DIAGNOSTICS › Sign calibration**: *Offset / side sign* should read **-1 / -1**. The log line `sens lateral:` gives the same information; `provisoire` means it is assumed and still being measured, which blocks nothing.
- Any other stored value is put back to -1 / -1 at the first launch after the update (`sens lateral repare:` in the log). If the AI still move to the wrong side, click **RERUN**: the app goes back to -1 / -1 at once and measures again; a different direction is kept only after three identical measurements in a row.
- Also check that the sections concerned (**Yielding**, **Overtaking**, **Accidents**, **Lines**) are ticked for the profile in use.

**On a track day, all the AI are bunched around me, or appear and disappear.**
- That is CSP's AI flood (tracks of 7 km and more). The app switches it off from 10 AI, but CSP only reads the setting at launch: **restart the game from Content Manager**.
- Check the log lines `AI flood de CSP au lancement:` and `repartition des IA`.
- **AI distribution at session start** must be **On the whole track**, with the Track day profile active and at least one section ticked.

**The AI on a track day hold each other up in queues.**
- Tick **Spacing** (or load **Nordschleife Touristenfahrten**).
- An AI right behind another only yields to a car at least 15 km/h faster; your own headlight flash is always honoured.

**An AI I am lapping will not let me by.** Blue flags only act in a race with the **Blue flags** section ticked (it is in **Realistic race**). Sit within 40 m behind it: the blue flag stays waved even at equal speed, and the AI moves over at a corner exit. A slower car on the same lap is not shown a blue flag; overtake it.

**My headlight flashes are ignored.** Learn them first (**DIAGNOSTICS › Learn headlight flashes (6 s)**), or use **Horn counts as a flash**. Then check the **Headlight flashes** mode (**Lapped cars** in the race by default) and the speed advantage required.

**AC's own flags appear on top of the overlay.** The app ticks CSP's **Hide race flags** for you (**Hide AC flags (CSP)**, Overlay section); CSP may only apply it at the next game launch. If the status line says the options cannot be changed, tick "Hide race flags in the top left corner" yourself (Content Manager › Custom Shaders Patch › GUI).

**The overlay is off screen or the wrong size.** **SETTINGS › ADVANCED › In-game overlay › PUT BACK ON SCREEN**.

**The settings window text is too small or too large.** **SETTINGS › ADVANCED › In-game overlay › Window text size** (0.5x to 1.5x), or resize the window: everything scales with it.

**I want no beep at all.** Untick **SETTINGS › ADVANCED › In-game overlay › App sounds (beeps)**.

**AC messages appear twice, or not at all.**
- **Hide the original messages** and **Hide system messages (CSP)** (Overlay section) hide the original display; both are on by default. AC's red cut and penalty banners (*CUT DETECTED*, *PENALTY…*) cannot be hidden through CSP: AC keeps drawing them, and the overlay does not duplicate them (log `messages d AC: penalites et coupes laissees a l affichage d AC`).
- If hiding would also remove them from the overlay, the app lifts it until the next launch (log line `messages d AC:`).

**The Safety Car never comes out.**
- Its model must be on the grid (by default the **Ferrari 458 Italia Stage 3**, `ferrari_458_s3`). The Racing rules tab warns you during the race when it is missing.
- **Safety Car** must be on in **RACING RULES**.
- Without it, the VSC or FCY carries on.

**I am never penalised.**
- Penalties never apply on a Track day or in Hotlap.
- Check **Player penalties under flags** (Accidents section, which must be ticked) and that your race settings allow AC's throttle-cut penalty.

**Practice takes long before all the AI are out.** **Staggered pit exits** sends them out one by one. Set **Staggered pit exits, practice and qualifying** to 0, or **AI distribution at session start** to **Native**.

**The AI do not change tyres in the rain.** Tick **Weather** for the profile and check **Manage dry and wet tyres**. Cars whose catalogue has no wet compound get the bounded **Rain compensation without wet tyres (%)** instead.

**A mandatory stop was not counted.** Stops made with the pit lane closed, or outside the window, do not count. A recovery to the pits does not count either, except under a red flag.

**I want the original AI back right now.** **PANIC**, or switch **APP** off.

**I changed many things and want a clean start.** See [Resetting the settings](#resetting-the-settings).

## Development and tests

### Project structure

```
AdvancedIA.lua          entry point: per-frame update, settings window, IN_GAME overlay callback, restore on unload
AdvancedIA_tow.lua      physics worker of the slipstream push between AI cars (Beta 2.0.8), started by src/towpush.lua
manifest.ini            CSP app manifest (name, version, settings window, overlay callback)
icon.png                app icon (64×64; the 512×512 original is docs/icon-512.png)
whk.png                 WHK Racing logo (128×128), shown in the WHK Racing block of HOME
README.md               this guide
CHANGELOG.md            changes from Beta 1.40, newest first (older entries: docs/HISTORY.md)
LICENSE                 MIT license
HumanAI_PDR_v1.0.md     product design requirements (frozen); the test bench checks its catalogued cases
.gitignore              local bench packages, generated test results, update backup
src/                    the HumanAI engine and its interface
  snapshot.lua            reads the game state (the only module reading ac/physics, with applier)
  applier.lua             writes the commands to CSP, storage, session log, restore (the only writer)
  engine.lua              orchestration of a frame: profiles, guards, traffic, incidents, pits, weather, overlay data
  director.lua            per-car state machine (drive, yield, overtake, defend, avoid, recover)
  perception.lua          neighbours and side occupancy
  persona.lua             deterministic driver personalities
  firstlap.lua            careful first lap at the start and at every restart
  quali.lua               flying laps, out-laps and cool-down laps in practice and qualifying
  merge.lua               pit exit merge point and the hold at the end of the pit lane
  traffic.lua             track-day spacing, AI distribution at session start, staggered pit exits
  flood.lua               CSP AI flood settings ([AI_FLOOD] of new_behaviour.ini), pure text handling
  cspgui.lua              CSP display options held by the app ([HIDE] of gui.ini), pure text handling
  incidents.lua           incidents, yellow flags, neutralisations, Safety Car, red flag
  grid.lua                standing restart after a red flag: grid slots, lights
  penalties.lua           player penalties, places to give back
  sanctions.lua           AI sanctions (track limits, cuts, jump start, pit lane, wrong way)
  delta.lua               delta time
  pits.lua                mandatory stop, tyres, fuel, repairs
  pitplan.lua             the player's Quick Pitstop strategy (F1 compound change)
  strategy.lua            AI pit-stop strategy, out-lap, progressive failures
  weather.lua             rain detection and tyre decisions
  classes.lua             laps, classes, multi-class
  mistakes.lua            AI driving mistakes
  flash.lua               headlight flash detection and learning
  calibration.lua         left/right sign calibration
  caps.lua                CSP capability detection and failure handling
  zones.lua               no-manoeuvre zone data grammar
  formation.lua, convoy.lua, antics.lua   formation lap, strict single file, weaving and burnouts
  cooldown.lua            cool-down lap after the chequered flag
  runs.lua                real AI runs in practice and qualifying
  startvar.lua            varied starting strategies
  damagepit.lua           pit stop for damage
  pitloss.lua, wear.lua   learned pit-lane time loss; pace from tyre wear, compound and fuel
  blame.lua, priority.lua contact responsibility; corner priority
  rear.lua, nuance.lua    rear awareness; nuanced lapped cars and classes
  mood.lua                dynamic personalities and fine inputs
  wx.lua                  live weather: trend and forecast
  towpush.lua             slipstream push between AI cars: shared structure and start of the physics worker (Beta 2.0.8)
  racestats.lua           race summary: real overtakes, contacts by kind, incidents, per zone of the lap (log only, Beta 2.0.8)
  trackfile.lua, pacemap.lua, zonelearn.lua, dangerfile.lua   per-track files: codec, pace memory, learned zones, danger zones
  presetfile.lua          export and import of presets
  desktops.lua            overlay per AC app desktop
  signals.lua             AI turn signals
  sessionkey.lua, tyreskey.lua   read-only keys for companion apps
  plan.lua, plan_layout.lua   pit plan for SpotterEngineer (shared structure, read only, Beta 2.1.0)
  ails.lua                companion apps: track zones reloaded on request and kept on save
  hudinfo.lua, panel.lua  overlay decisions (session line, lap line, recap, flags), no drawing
  lights.lua              track light panels, slow vehicle ahead, player damage, track configuration parsing (files read by applier.lua)
  bridge.lua              companion-app bridge (SpotterEngineer): engine state copied each frame, read only
  bridge_layout.lua       the bridge's shared layout, identical in both apps
  update.lua              in-app update from GitHub: pure logic
  remote.lua              the update's port: network, digest, zips, files and restart
  oldinstall.lua          inert app while an old ACAdvancedIA is still installed
  ui.lua, widgets.lua     settings window and overlay drawing
  groups.lua              sub-groups of every settings section, in display order
  config.lua              every setting: range, per-profile defaults, rule sets, presets, migrations
  presets.lua             custom presets
  lang.lua, lang_en.lua   French and English interface texts
  tips.lua, tips_en.lua   French and English tooltips
  locale.lua, journal.lua, util.lua
  journal_en.lua          English rendering of the session log lines for the DIAGNOSTICS window (the file stays French)
fonts2/                 Barlow, Barlow Condensed and JetBrains Mono, with their OFL licences
sounds/                 delta-beep.wav, drs-available-beep.wav
tracks/                 optional per-track zone files (<trackId>.lua); none shipped
tests/                  offline test bench (Python + LuaJIT through lupa); never loaded by the game
docs/                   CSP API notes, measurements, validation status, settings inventory, changelog archive,
                        official icon (icon-512.png) and banner (banner.gif, still: banner.jpg)
dist/                   the current release package and its .sha256 (built by tests/package.py)
```

Only `src/snapshot.lua` and `src/applier.lua` touch `ac`/`physics` directly (the update port `src/remote.lua`, the old-install notice `src/oldinstall.lua`, and the slipstream push `src/towpush.lua` with its physics worker `AdvancedIA_tow.lua` aside). Everything else is pure decision code, which is what makes the offline bench possible.

### Setting up the bench

You need Python 3 and the two packages pinned in `tests/requirements.txt` (`lupa==2.8`, `luaparser==4.2.0`). The scripts look in `tests/_vendor` first, then in your Python installation, so either works. From the repository (app) root:

```sh
python -m pip install -r tests/requirements.txt                       # into Python
python -m pip install --target tests/_vendor -r tests/requirements.txt  # or local to the bench (ignored by git)
```

The scripts locate the app folder from their own path, so run them from the root as `python tests/<script>.py`. They never modify game files.

### The suites

| Script | What it does | Output |
|---|---|---|
| `python tests/lint.py` | Static analysis of every Lua file with luaparser: forbidden globals, unused locals, duplicate definitions, and every field read from CSP structures checked against the installed SDK (`tests/sdk-fields.json`), since a missing field raises an error in game | `tests/lint-results.json` |
| `python tests/test_pdr.py` | Compiles every source file with LuaJIT, then runs the scenario suites (`tests/scenarios.lua`, `tests/extended.lua` and the files it loads) with strict globals. It checks that every case catalogued in `HumanAI_PDR_v1.0.md` has its test. Prints `PASS`/`FAIL` per check and a total | `tests/results.json` |
| `python tests/integration.py` | Runs the real entry point `AdvancedIA.lua` against a simulated host (`tests/integration_cases.lua`). It also checks the manifest (callbacks, flags, version equal to `src/config.lua`). Set `INT_FILTER` to run matching cases only: nothing is written then | `tests/integration-results.json` |
| `python tests/journal_coverage.py` | Collects every session-log line written by the PDR, extended, integration, golden and race suites, and checks that each one is recognised by a pattern of `src/journal_en.lua` and that its English rendering (driver names masked) keeps no accented letter and no common French word. ERROR lines (Lua or CSP text) and DEBUG state codes are kept as they are | `tests/journal-coverage-results.json` |
| `python tests/golden.py`, `python tests/golden142.py` | Reference fingerprints: track day with 30 AI, ruled race with 30 and with 60 AI; the complete 12-AI race of `tests/race142.lua`. Run them in two versions and compare the files: a pure clean-up must leave them identical | `tests/golden-results.txt`, `tests/golden142-results.txt` (tracked) |
| `python tests/audit.py` | Inventory of every profile parameter and global option with the runtime modules that read it (it makes no claim about CSP physics) | `docs/PARAMETER_AUDIT.md` |
| `python tests/performance.py [--frames N] [--profile]` | Reproducible cost of the engine core with 9, 30 and 60 AI (default 20,000 frames after warm-up; the release uses `--frames 30000`). `--profile` adds the top stacks | `tests/performance-current-results.json` |
| `python tests/run_soak.py` | Endurance run: 1,728,000 frames (eight hours at 60 Hz with 40 AI), memory tracked, then a 30-AI benchmark. Fails if the memory or time criteria are not met | `tests/soak-results.json` |
| `python tests/mutate.py [app folder] [--jobs N] [--only text]` | Mutation testing. Each important rule is altered, and the named test (`INT:` = integration case) must pass on the clean code and fail on the mutant. The useful tree (`src/`, `AdvancedIA.lua`, `manifest.ini`, `tests/`) is copied once per process and each mutated file is restored byte for byte; `--only` keeps the mutations whose label or test contains the text. Prints `DÉTECTÉE` / `NON DÉTECTÉE` per mutation, the count and `TOUTES DÉTECTÉES` at the end | console |
| `python tests/report.py` | Factual release report; open criteria are never turned into successes. Reads the scenario, integration, lint, soak and performance results (the soak and the measurement must come from the current sources) and compares with the previous version's measurement kept in `docs/RELEASE_STATUS.json`. Checks that this README shows the manifest version and that no page links into `dist/` | `docs/MESURES.md`, `docs/RELEASE_STATUS.json` |
| `python tests/package.py` | Reproducible distribution archive under `apps/lua/AdvancedIA/`: only what the game loads (entry point, manifest, icon, `src/`, `sounds/`, `tracks/`, `fonts2/`) plus the README (without its banner), the changelog and the license. Runs the same README checks as the report. Older packages in `dist/` are removed | `dist/AdvancedIA-<version>.zip` and `.sha256` |

`tests/devtools.py` holds the maintainer's tools: tree comparison, and installation with the game closed after a backup. The game folder and the CSP settings folder come from `ADVANCEDIA_GAME` and `ADVANCEDIA_SETTINGS` (by default, the author's paths).

**Recommended order:** `lint`, `test_pdr`, `journal_coverage`, `integration`, `audit`, `mutate`, `run_soak`, `performance --frames 30000`, `report`, `package`. The report only accepts soak and performance results obtained on the current sources.

**Generated files.** The results in `tests/` are ignored by git, except the two golden references. `audit.py` and `report.py` rewrite the tracked pages `docs/PARAMETER_AUDIT.md`, `docs/MESURES.md` and `docs/RELEASE_STATUS.json`: commit them with the release they describe.

**Never run the performance or soak suites while the game is running**: they are CPU-heavy, and measurements are only valid with the game closed.

The kinematic bench does not replace an in-game validation of collisions or of the real cost of CSP calls. The open in-game checks are listed in [docs/VALIDATION.md](docs/VALIDATION.md) and [docs/MESURES.md](docs/MESURES.md).

## Changelog, license and credits

- **Changelog:** [CHANGELOG.md](CHANGELOG.md), newest first; Beta 1.39 and older in [docs/HISTORY.md](docs/HISTORY.md). Each entry lists what changed, why (often from the author's own sessions and logs), and the verification run (checks, integration cases, mutations, soak, benchmark).
- **License:** MIT. See [LICENSE](LICENSE).
- **Author:** VincentChevalier44 (Vincent Chevalier / LHK Informatique).
- **Support:** the app stays free; optional support on Patreon: https://www.patreon.com/cw/WHKRacing.
- **Credits.**
  - Built on the Custom Shaders Patch Lua SDK. The CSP function signatures come from the local SDK and the CSP documentation.
  - No code from any other AI controller is imported.
