# Surin – Rogue HUD for WoW Forever

**Everything a rogue watches in a fight, in one place between your character and your target.** Energy, combo points, swing timers, the effects you have to keep up, your cooldowns and the alerts that matter. The HUD builds itself from your talents: nothing to import, nothing to script.

Made for **WoW Forever** (1.60.x), where WeakAuras is not available.

## What you see

- **Energy bar** with the cost of your builder and of your finisher marked on it, and a red halo when you are about to cap.
- **Combo points** that light up when you reach your finisher threshold.
- **Swing timers** for main hand and off hand.
- **Maintenance tiles**, one fixed slot per effect to keep up: Slice and Dice, Venom, Rupture, Garrote, Hemorrhage, Death Mark, Expose Armor, poison on the target. Greyed out when missing, pulsing red when missing in combat.
- **Active buffs and crowd control**: Blade Flurry, Adrenaline Rush, Cold Blood, Evasion, Sprint... and your stuns on the target, shown only while they last.
- **Rotation and burst icons**: Shank, Ghostly Strike, Death Mark, Riposte, Cold Blood, Blade Flurry, Adrenaline Rush, Premeditation, Preparation, Vanish. Only the ones you know.
- **Utility icons**: Kick, Gouge, Kidney Shot, Blind, Evasion, Sprint, Feint, Redirect. While stealthed the row switches to your openers.
- **Trinkets and consumables**: on-use trinkets, potions, healthstone, bandages, Thistle Tea, with their cooldown and how many are left.
- **Target cast bar**, with Kick lighting up in red while the target casts.
- **Missing poison reminder** out of combat.
- **Key bindings** in the corner of each icon, read from your action bars (macros included).

## Follows your talents

Six builds are recognised and each one gets the right tiles, builder and finisher threshold:

- Subtlety – Death Mark
- Subtlety – Hemorrhage / Seal Fate
- Assassination – Mutilate
- Combat – Venom
- Combat – Backstab
- Combat – Sinister Strike

Switching talents or dual spec rebuilds the HUD on its own. Each build keeps its own layout and its own choice of spells.

## Make it yours

- **Click your HUD** (`/surin`): it is drawn in the options window. One click on a part opens all its settings: size, place, icons, alerts. See it at rest, in combat or stealthed.
- **Three models to start from**: Essential, Balanced or Complete.
- **Sorting in two clicks** (`/surin layout`): click an icon, click its new place. Any order, any row.
- **Mouse edit mode** (`/surin unlock`): drag the whole HUD, or drag any single icon onto a row or anywhere on screen.
- **Rows or columns**: rotation, utility and items stay in the HUD or detach as a row or a column, anywhere, with as many icons per line as you like.
- Every row can be switched off or resized. Scale, width, opacity in and out of combat, colour theme, highlight colour and size.
- Show or hide any spell per build. Add your own spell ids (racials) or item ids.
- English and French interface.

## Commands

- `/surin` : options
- `/surin layout` : arrange the icons
- `/surin unlock` and `/surin lock` : mouse edit mode
- `/surin test` : 20-second preview with fake timers
- `/surin keys` : where each spell sits on your bars and which key is shown
- `/surin diag` : status and errors, to paste in a bug report

## How it works on Forever

In combat, WoW Forever hides energy, auras and cooldown durations from addons, as Midnight does. Surin lets the game draw those values itself (bars, sweeps, aura timers) and drives its alerts from what stays readable: combo points, stealth, ready / on cooldown, "enough energy for this spell".

Buff and debuff timers come from the game's own aura display, so they follow misses, refreshes and target swaps. If that display does not answer on your client, Surin falls back to timers estimated from your casts.

## Good to know

- Rogue only: the addon stays idle on other classes.
- Layout changes made in combat are applied when combat ends.
- No numbers on the cooldown icons? Enable "Show Numbers for Cooldowns" in the game's Action Bars options.
- Not covered yet: trinket procs, a single "next spell" suggestion.

## Feedback

This is a young addon. If something looks wrong, type `/surin diag` and post the lines it prints with your report.
