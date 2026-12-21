# Changelog

## 1.3.2

- Battlegrounds: the HUD no longer breaks when entering a match. The game closes its aura buttons to addons for the whole match; Surin now leaves them alone until the match ends instead of failing while laying itself out.
- If the interface is loaded inside a match (login or /reload), buff and debuff timers are estimated until the match ends, then the game's own display is attached.
- An error in one row of the HUD no longer stops the other rows from being placed.
- `/surin diag` also reports the active restriction, the HUD's position and visibility, and what each row holds.
- The "energy about to cap" glow no longer pulses while mounted: energy is full after a ride and cannot be spent until you dismount. It comes back as soon as you are on foot.

## 1.3.1

- The CurseForge app now recognises the installed addon (project id added to the TOC).
- First version built and uploaded automatically from the repository. No change in game.

## 1.3.0

- Highlights rebuilt so they stand out on any background: thick bright border, solid-colour halo, expanding ring.
- Same treatment for the other alerts: missing maintenance effect, combo points at the finisher threshold, energy about to cap, Kick while the target casts.
- New options: highlight colour and highlight size (Alerts tab).

## 1.2.0

- New Layout tab (`/surin layout`): the HUD rows are shown as strips of icons; two clicks move an icon to an exact place, in the same row or another one.
- "Done" button next to the green bar in mouse edit mode.

## 1.1.1

- Key labels only use a key that really reaches the spell at that moment (a spell sitting on a bar page that is not on screen no longer borrows the main bar's key).
- `/surin keys` lists where each tracked spell sits and which key was kept.

## 1.1.0

- The key bound to each spell is shown in the top right corner of its icon (read from the action bars, macros included).
- Mouse edit mode (`/surin unlock`): drag any icon or tile onto a row, or drop it anywhere for a free position; places are saved per build.
- Energy cost marks show the real in-fight cost (talents included), without the temporary discount of Poised.

## 1.0.0

- First version: energy bar with cost marks, combo points, main-hand and off-hand swing timers, maintenance tiles (Slice and Dice, Venom, Rupture, Garrote, Hemorrhage, Death Mark, Expose Armor, poison), active buffs and crowd control, rotation and utility icons with cooldowns, openers while stealthed, target cast bar with interrupt alert, missing poison reminder.
- Content follows the talents: six builds detected, with per-build settings.
- English and French interface.
