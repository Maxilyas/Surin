# Changelog

## 1.9.5

- The page of a row (rotation, utilities, while stealthed, trinkets and consumables, effects) now shows what is in it, and nothing else: no more grey icons.
  - The mouse over an icon shows an "x": a click removes it from the HUD.
  - "+", after the last icon, adds one: what is in no row comes first, then the other rows, then the rest of your spellbook. An ability is in one row at a time: added here, it leaves the other one. Until now this took the mouse mode, or the number of the spell.
  - Your HUD itself does not change until you click.

Fixed:

- With Quick Getaway, two targets can be sapped at once: the second Sap no longer removes the line of the first one (PvP block).
- In combat with no enemy targeted, on the way to the next one, the energy bar and Slice and Dice no longer light up in red.
- No more red flash on the effects when an enemy dies.
- The tooltips of the settings window are opaque: the page no longer shows through their text.
- Death Mark lights up once you have the energy for it, like Shank. It used to light up while its icon was still blue.

## 1.9.4

New, all off until you ask for them in `/surin`:

- Kick only lights up when the target is within its reach. The colour of the cast bar and the sound follow it (the target's cast, or the utilities).
- Cold Blood lights up once you have enough points to finish (rotation).
- In a group, Feint lights up in red when you are about to pull the target (utilities).
- Thistle Tea lights up when your energy is almost empty (trinkets and consumables).
- The poison reminder also comes when a poison has 20 charges or fewer left, with their number (reminders).
- Attack potions (Frenzy), with the trinkets and consumables: click the icon to show it.
- Subtlety: Ghostly Strike lights up when Garrote has 4 seconds or less left, or is missing (rotation).
- Mutilate: a call when there is no lasting poison on the target, and a reminder between fights when none of your weapons has one (effects to keep up, or reminders).
- **PvP**, a block above the target's cast, that you can move. "PvP", in the list under the drawing of `/surin`, opens it:
  - your focus: its cast, and your own controls on it;
  - your Sap, Blind, Gouge and stuns still running on someone else than your target, with their time;
  - "1/2", "1/4" or "0" on Gouge, Sap, Cheap Shot and Kidney Shot when the next one on that player would last less. The game hides this from addons: Surin counts your own controls, not those of your group, and in battlegrounds only until you change target.

The settings window:

- Every page fits without scrolling. The alerts are now cards that show what they change; the mouse over one explains it.
- The Appearance page too: colours, opacity and the rest are shown on a little HUD of yours.
- A list of all the parts under the drawing: any of them opens in one click, even switched off or covered by another one.
- The target's cast can be moved: "Move with the mouse", then drag it, or its page in `/surin`. Right-click: back above the HUD.
- While moving with the mouse, blocks at the same place each keep a handle with their name, one above the other. The mouse over a handle fades what covers its block.
- The drawing no longer piles up what is never there together: the focus and its controls are for fights, the reminders for the time between them. At the same place, only those of the state you look at are drawn.
- "Try the real HUD" plays a whole fight on your HUD: stealth, a target who casts, your energy, your points, your effects, your cooldowns, the PvP block if you use it, then the reminders. The window makes room; a banner at the top says what is going on, the time left, and stops it.

Fixed:

- Kick, Gouge, Kidney Shot and Evasion no longer leave for 7 seconds after Ghostly Strike: Garrote and Ambush now come after them.
- Until you have used another one, the poison offered on the off hand is Deadly. It was Instant on both hands.
- Thistle Tea and healthstones block each other for 2 minutes: Surin now knows it where the game hides cooldowns.
- The time of a low rank Sap: 25 and 35 seconds for ranks 1 and 2.
- Blood Splatter adds 6 seconds to Rupture and 9 to Garrote, and Flash of Steel takes 0.4 second per rank off Shank. The warning before the end of Rupture came too early with Blood Splatter.

## 1.9.3

- A row or a column that stands on its own can go on towards the right or towards the left when icons are added: click it in `/surin`, then "New icons are added". The edge it starts from stays in place. On "Auto", nothing changes from before.

## 1.9.2

- Moving an icon onto another one of the same row now makes the two change places, and nothing else moves. Dropped between two icons, it goes in between, as before. A gold mark shows which of the two will happen while you hold it.
- Racial abilities have their icon: Blood Fury, Berserking, Elune's Light and Eureka! with the rotation; Will to Survive, Stoneform, Will of the Forsaken, Escape Artist, Shatter Curse and Shadowmeld with the utilities. Perception, Rapid Regeneration and Skysight can be ticked.
- A bare weapon for which the game answers nothing now gets its poison and stone reminders.
- With rows standing side by side, an icon goes into the one under the cursor: only the height was looked at.

## 1.9.1

- Trinket to change, with the reminders between fights: once a trinket is used and has more than a minute to wait, Surin offers another one that is ready in your bags; click it to put it on. As soon as the first one is ready again, it is offered back.
- No list to fill in: if you put another trinket on yourself, even a passive one, Surin remembers it and offers it the next time. Right click a trinket to never see it offered again.
- The poison and stone reminders can be clicked too: the click puts it on that weapon. Surin remembers which poison and which stone you use on each hand, and offers the same ones. Mouse over a reminder to see every poison, or every stone, that you carry and that fits: click the one you want for that weapon.
- The reminders can be moved: "Move with the mouse" shows a handle to move them together, and each icon can be dragged on its own like a spell icon (wheel: its size), or before and after the others. Click them in `/surin` for their size, a row or a column. The trinket has its own page there: before the poison, after the stone or on its own, everywhere or only in dungeons and raids, or switched off.
- `/surin diag` lists your trinkets, and what a click on each reminder would use.

## 1.9.0

- Stone reminder, next to the poison reminder: out of combat, Surin shows which weapon has no sharpening stone or weightstone, if you carry one that fits it. Click the reminder in `/surin` to limit it to dungeons and raids, or to switch it off.
- A weapon with a stone but no poison no longer passes for a poisoned one: on Forever both hold together on the same weapon, and Surin now tells them apart. The reminder shows the poison or the stone instead of the weapon.
- `/surin diag` lists what the game sees on each weapon.

## 1.8.0

- Copy your settings: in Advanced, "Copy or share my settings" (or `/surin share`) gives them all as one text, for another of your rogues or for a friend. Pasting a text replaces your settings, after a second click, and one button brings the old ones back. "Reset everything" can be undone the same way.
- While levelling, the rotation row is no longer empty: it shows your builder and Eviscerate until you learn Shank, Ghostly Strike, Death Mark or Riposte. Hide them with a click like any icon.
- New alert, off by default: a quiet glow on Blade Flurry, Adrenaline Rush or Cold Blood when it stays ready for 8 seconds in a fight. Click the rotation row in `/surin` to turn it on.
- Alerts about a spell are only offered to those who know it.
- A new file is included: restart the game after updating, `/reload` is not enough.

## 1.7.1

- Welcome page: a new rogue, who knows almost no spell, now sees what each model gives, with example icons. The three used to look nearly the same, with an empty box. It also waits for the end of the opening cinematic.
- Kick and the target's cast bar follow a cast that becomes impossible to interrupt, or possible again, before it ends.
- `/surin diag` tells how the last cast of the target was sorted.

## 1.7.0

- New options window. Your HUD is drawn in it: click a part (energy, rotation, target's cast...) and everything about it opens beside it: shown or not, size, place, icons, alerts. The drawing can be shown at rest, in combat with its highlights, or stealthed. No setting was removed and yours are kept.
- The drawing keeps the HUD in the middle and your separate rows on their real side. The mouse wheel zooms where the cursor is. "Move with the mouse" leaves room for the HUD, and the window comes back when you click Done.
- Icons are picked by clicking their picture: in colour, shown; in grey, hidden. "Sort" moves them in two clicks, in the list or in the drawing.
- Two more pages: Appearance (size, colours, opacity) and Advanced (extra spells and items, language, resets). Resets now ask for a second click, and the language changes at once.
- First time on a character: a welcome page with three ready-made models, Essential, Balanced and Complete. Also in Advanced.
- Thistle Tea can be shown or hidden in advance, even with none in your bags. An extra spell added by its number can be hidden without deleting the number.
- New textures are included: restart the game after updating, `/reload` is not enough.

## 1.6.0

- New look for every highlight (icons, Kick, energy bar, maintenance tiles, combo points): one soft glow with rounded corners and a thin border, breathing slowly, with nothing drawn over the icon any more. Highlight colour and size still apply. A new texture is included: restart the game after updating, `/reload` is not enough.
- Slice and Dice and Rupture are highlighted in orange during their last 3 seconds, while you have a combo point to refresh them. Can be switched off in the Alerts tab.
- The poison tile only shows when a weapon carries a poison that leaves something on the target: not with Instant Poison, nor without any poison. Ambush hides without a dagger in the main hand. Ticking them in the Spells tab still shows them.
- Target cast bar: a cast that cannot be interrupted (grey with a shield on the game's bar) now shows in grey, and Kick no longer lights up for it. For the others, Kick gets a steady red halo.
- Energy and swing bars: the white light at the tip of a bar no longer stays stuck on its edge when energy is full or no swing is running.
- `/surin diag` also reports the dagger and the poison found.

## 1.5.2

- The red halo of the energy bar no longer flickers: it stays lit as long as energy is at 90 % or more, and goes out below.
- Shank is only highlighted when it can be pressed: not out of range, nor without the energy for it.

## 1.5.1

- The energy bar no longer stays red for the whole fight: the red halo only shows when energy is about to cap (90 %). Part of it ignored the energy level and stayed lit since 1.3.0.

## 1.5.0

- New row for trinkets and consumables, under the utility row: on-use trinkets (moved out of the rotation row), then what you carry, with the number left: best healing potion, healthstone, best bandage, Thistle Tea, Free Action, Limited Invulnerability, Swiftness and Restorative potions. All potions share one cooldown. Hide any of them in the Spells tab, add others by item id, or switch the whole row off in the Modules tab.
- Icons per line: in the Layout tab, the - and + buttons set how many icons the rotation, utility and items rows put on each line, or in each column for a detached column; the rest goes to the next line or column. Shift + wheel on a detached row's green bar does the same.
- The items row can be detached as a row or a column, like the two others.

## 1.4.0

- On-use trinkets: any trinket with a "Use:" effect, in either slot, gets an icon in the rotation / burst row after Vanish, with the item's picture, its cooldown and its key. Passive trinkets are left out. If the game hides item cooldowns in combat, Surin follows your use and the length read the previous time (learned once per trinket, for all your characters). A trinket can be hidden in the Spells tab.
- Rows outside the HUD: in the Layout tab, the rotation / burst row and the utility row can each stay in the HUD (default, unchanged), or be detached as a row or as a column placed anywhere. In mouse edit mode a detached row has its own green bar: drag to move it, right-click to switch row / column, wheel for its icon size. It moves and scales with the HUD.
- `/surin diag` also reports where the spell rows are.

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
