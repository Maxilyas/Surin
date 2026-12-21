# Surin – HUD Voleur pour WoW Forever

**Tout ce qu'un voleur surveille en combat, au même endroit, entre votre personnage et votre cible.** Énergie, points de combo, timers de swing, effets à entretenir, recharges et alertes utiles. Le HUD se construit tout seul d'après vos talents : rien à importer, rien à programmer.

Conçu pour **WoW Forever** (1.60.x), où WeakAuras n'est pas disponible.

## Ce que vous voyez

- **Barre d'énergie** avec le coût de votre builder et de votre finisher repérés dessus, et un halo rouge quand elle va plafonner.
- **Points de combo** qui s'embrasent au seuil du coup de grâce.
- **Timers de swing** main droite et main gauche.
- **Tuiles d'entretien**, une case fixe par effet à maintenir : Slice and Dice, Venom, Rupture, Garrote, Hemorrhage, Death Mark, Expose Armor, poison sur la cible. Grisées si l'effet est absent, pulsation rouge s'il manque en combat.
- **Buffs actifs et contrôles** : Blade Flurry, Adrenaline Rush, Cold Blood, Evasion, Sprint... et vos étourdissements sur la cible, visibles seulement tant qu'ils durent.
- **Icônes de rotation et de burst** : Shank, Ghostly Strike, Death Mark, Riposte, Cold Blood, Blade Flurry, Adrenaline Rush, Premeditation, Preparation, Vanish. Uniquement ceux que vous connaissez.
- **Icônes utilitaires** : Kick, Gouge, Kidney Shot, Blind, Evasion, Sprint, Feint, Redirect. En camouflage, la ligne passe à vos ouvertures.
- **Bijoux et consommables** : bijoux utilisables, potions, pierre de soins, bandages, Thé de chardon, avec leur recharge et le nombre restant.
- **Barre d'incantation de la cible**, avec Kick qui s'illumine en rouge pendant l'incantation.
- **Rappel de poison manquant** hors combat.
- **Raccourcis clavier** dans le coin de chaque icône, lus sur vos barres d'action (macros comprises).

## Suit vos talents

Six builds sont reconnus ; chacun reçoit les bonnes tuiles, le bon builder et le bon seuil de coup de grâce :

- Subtlety – Death Mark
- Subtlety – Hemorrhage / Seal Fate
- Assassination – Mutilate
- Combat – Venom
- Combat – Backstab
- Combat – Sinister Strike

Un changement de talents ou de double spécialisation reconstruit le HUD tout seul. Chaque build garde sa disposition et son choix de sorts.

## À votre main

- **Cliquez sur votre HUD** (`/surin`) : il est dessiné dans la fenêtre des options. Un clic sur une partie ouvre tous ses réglages : taille, place, icônes, alertes. Voyez-le au repos, en combat ou en camouflage.
- **Trois modèles pour commencer** : Essentiel, Équilibré ou Complet.
- **Rangement en deux clics** (`/surin layout`) : cliquez une icône, cliquez sa nouvelle place. N'importe quel ordre, n'importe quelle ligne.
- **Mode édition à la souris** (`/surin unlock`) : déplacez tout le HUD, ou glissez une icône sur une ligne ou n'importe où à l'écran.
- **Lignes ou colonnes** : la rotation, les utilitaires et les objets restent dans le HUD ou se détachent en ligne ou en colonne, où vous voulez, avec le nombre d'icônes par ligne de votre choix.
- Chaque ligne se désactive ou se redimensionne. Échelle, largeur, opacité en combat et au repos, thème de couleur, couleur et taille des surbrillances.
- Affichez ou masquez chaque sort par build. Ajoutez vos propres identifiants de sort (raciaux) ou d'objet.
- Interface en français et en anglais.

## Commandes

- `/surin` : options
- `/surin layout` : ranger les icônes
- `/surin unlock` et `/surin lock` : mode édition à la souris
- `/surin test` : aperçu de 20 secondes avec de faux timers
- `/surin keys` : emplacement de chaque sort sur vos barres et raccourci affiché
- `/surin diag` : état et erreurs, à coller dans un rapport de bug

## Comment ça marche sur Forever

En combat, WoW Forever masque aux addons l'énergie, les auras et les durées de recharge, comme Midnight. Surin laisse le jeu dessiner ces valeurs lui-même (barres, balayages, timers d'auras) et pilote ses alertes avec ce qui reste lisible : points de combo, camouflage, prêt / en recharge, « assez d'énergie pour ce sort ».

Les timers de buffs et de débuffs viennent de l'affichage d'auras du jeu : ils suivent les coups ratés, les rafraîchissements et les changements de cible. Si cet affichage ne répond pas sur votre client, Surin bascule sur des timers estimés d'après vos sorts.

## Bon à savoir

- Voleur uniquement : l'addon reste inactif sur les autres classes.
- Un changement de disposition fait en combat est appliqué à la fin du combat.
- Pas de chiffres sur les icônes de recharge ? Activez « Afficher les chiffres des temps de recharge » dans les options du jeu (Barres d'action).
- Pas encore couvert : procs de bijoux, conseil unique « prochain sort ».

## Retours

C'est un addon jeune. Si quelque chose cloche, tapez `/surin diag` et joignez les lignes affichées à votre message.
