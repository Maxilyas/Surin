# Surin — HUD Voleur pour WoW Forever

HUD modulaire à placer entre votre personnage et la cible : énergie, points de combo, timers de swing, effets à entretenir, recharges, alertes. Le contenu s'adapte à vos talents (et à votre double spécialisation) sans réglage.

Client visé : WoW Forever 1.60.x (interface 16001).

## Installation

1. Copier le dossier `Surin` dans `World of Warcraft/_forever_/Interface/AddOns/`.
2. Redémarrer le jeu complètement (un nouvel addon n'est pas pris en compte par `/reload`).
3. En jeu : `/surin` ouvre les options, `/surin unlock` permet de déplacer le HUD.

## Commandes

| Commande | Effet |
|---|---|
| `/surin` | Ouvre ou ferme les options |
| `/surin layout` | Ouvre l'onglet Disposition : ranger les icônes en deux clics |
| `/surin unlock` / `lock` | Mode édition à la souris : déplacer le HUD et chaque icône (voir plus bas) |
| `/surin test` | Aperçu de 20 s avec de faux timers |
| `/surin scale 1.2` | Échelle (0.5 à 2.5) |
| `/surin auras auto` / `native` / `model` | Source des timers de buffs et débuffs (voir plus bas) |
| `/surin keys` | Liste, pour chaque sort, les emplacements de barre où il se trouve et le raccourci retenu |
| `/surin reset` | Réglages par défaut |
| `/surin diag` | État de l'addon et erreurs éventuelles |

## Ce que le HUD affiche

De haut en bas :

1. **Incantation de la cible** (au-dessus du HUD) : barre rouge si Kick est prêt, grise sinon ou si l'incantation ne peut pas être interrompue ; Kick ne s'allume que pour celles qui peuvent l'être.
2. **Buffs actifs et contrôles** : Blade Flurry, Adrenaline Rush, Cold Blood, Evasion, Sprint, Ghostly Strike, Boot Knife, Remorseless à gauche ; Kidney Shot, Cheap Shot, Gouge, Blind, Sap, silence de Kick à droite. Visibles seulement tant qu'ils durent.
3. **Tuiles d'entretien** : une case fixe par effet à maintenir (Slice and Dice, Venom, Rupture, Garrote, Hemorrhage, Death Mark, Expose Armor, poison sur la cible). Grisée si l'effet est absent, pulsation rouge s'il manque en combat. Slice and Dice et Rupture s'entourent d'orange dans leurs 3 dernières secondes si vous avez un point de combo pour les relancer (désactivable dans Alertes). La tuile de poison n'apparaît que si une arme porte un poison qui laisse un effet sur la cible (pas le poison instantané).
4. **Points de combo** : s'embrasent au seuil du coup de grâce.
5. **Énergie** : valeur, repère blanc au coût du builder, repère doré au coût du finisher (coût réel en combat, talents compris, sans la réduction passagère de Poised), lueur rouge avant de plafonner (en combat uniquement, et pas sur une monture).
6. **Swing** main droite et main gauche.
7. **Rotation et burst** : Shank, Ghostly Strike, Death Mark, Riposte, Cold Blood, Blade Flurry, Adrenaline Rush, Premeditation, Preparation, Vanish — uniquement ceux que vous connaissez.
8. **Utilitaires** : Kick, Gouge, Kidney Shot, Blind, Evasion, Sprint, Feint, Redirect. En camouflage, ou pendant la fenêtre de Ghostly Strike, la ligne passe aux ouvertures : Premeditation, Garrote, Ambush (avec une dague en main droite), Cheap Shot, Sap, Distract.
9. **Bijoux et consommables** : vos bijoux utilisables (n'importe quel bijou avec un effet « Utiliser : » ; les bijoux passifs sont ignorés), puis ce que vous avez dans les sacs, avec le nombre restant : la meilleure potion de soins, la pierre de soins, le meilleur bandage, Thé de chardon, potions de libre action, d'invulnérabilité limitée, de rapidité et de restauration.
10. **Rappel de poison** (à gauche de la barre d'énergie, hors combat) : arme sans poison, ou poison à moins de 5 minutes.

Les icônes sont grisées en recharge, bleutées si l'énergie manque, rouges hors de portée. Le raccourci lié au sort s'affiche en petit en haut à droite de son icône (lu sur vos barres d'action, macros comprises ; désactivable dans Modules).

Bijoux et consommables : l'icône est celle de l'objet, avec sa recharge. Si le jeu cache la recharge des objets en combat, Surin la reprend de votre utilisation et de la durée lue la fois précédente (apprise une fois par objet, pour tous vos personnages) ; toutes les potions partagent la même recharge. Dans l'onglet Sorts, la colonne « Bijoux et consommables » masque un objet, et le champ « Objets à ajouter » en suit d'autres par leur identifiant. La rangée entière se désactive dans l'onglet Modules.

## Ranger les icônes : onglet Disposition

`/surin layout` (ou `/surin` puis l'onglet Disposition). Les lignes du HUD y sont dessinées telles quelles, de gauche à droite.

1. Cliquez l'icône à déplacer (elle s'entoure de doré).
2. Cliquez l'icône **devant** laquelle la placer, ou le **+** en bout de ligne pour la mettre à la fin.

L'icône peut changer de ligne au passage (rotation, utilitaires, ouvertures, bijoux et consommables). Les tuiles d'entretien se rangent entre elles de la même façon. Le HUD se met à jour aussitôt (à la fin du combat si vous êtes en combat).

### Nombre d'icônes par ligne

Sur les bandes « Rotation / burst », « Utilitaires » et « Bijoux et consommables », les boutons **−** et **+** fixent le nombre d'icônes par ligne ; le reste passe à la ligne suivante. Pour une colonne détachée, c'est le nombre d'icônes par colonne ; le reste forme une colonne de plus à droite. « Auto » : autant que la largeur du HUD le permet, ou tout sur une ligne (ou colonne) si la rangée est détachée.

### Sortir une ligne du HUD

Sur ces mêmes bandes, un bouton à droite choisit où va la ligne ; chaque clic passe au choix suivant :

- **Dans le HUD** (par défaut) : la ligne reste empilée sous la barre d'énergie, comme avant.
- **Ligne détachée** : la ligne quitte le HUD et se place où vous voulez, sur une seule rangée.
- **Colonne détachée** : pareil, mais les icônes s'empilent de haut en bas.

Une ligne détachée apparaît d'abord à côté du HUD (utilitaires à droite, rotation à gauche, bijoux et consommables en dessous). Déplacez-la ensuite en mode édition (voir plus bas). Elle suit le HUD : déplacer le HUD ou changer son échelle l'emporte avec lui. La ligne des ouvertures suit celle des utilitaires. Ce choix vaut pour le personnage, quel que soit le build.

## Déplacer les icônes à la souris (mode édition)

`/surin unlock`, ou décocher « Verrouiller le HUD » dans les options. Hors combat uniquement ; le mode se coupe tout seul quand un combat commence.

- **Barre verte au-dessus du HUD** : glisser pour déplacer tout le HUD, molette pour l'échelle, clic droit pour verrouiller.
- **Glisser une icône sur une ligne** (rotation ou utilitaires) : elle s'y range à l'endroit où vous la lâchez. Vous pouvez ainsi changer l'ordre ou passer un sort d'une ligne à l'autre.
- **Lâcher une icône ailleurs** : position libre, mémorisée par rapport au HUD. Molette dessus pour changer sa taille.
- **Clic droit sur une icône** : retour à sa place automatique.
- Les **tuiles d'entretien** se réordonnent et se détachent de la même façon.
- En camouflage, la ligne des ouvertures se réordonne aussi.
- **Barre verte au-dessus d'une ligne détachée** : glisser pour déplacer la ligne, clic droit pour passer de ligne à colonne (et inversement), molette pour la taille de ses icônes, Maj + molette pour le nombre d'icônes par ligne ou par colonne. Pour la remettre dans le HUD : onglet Disposition.

Les places sont enregistrées par build. « Réinitialiser la place des icônes (ce build) » dans l'onglet Général remet tout par défaut.

## Builds reconnus

| Build détecté | Condition | Tuiles par défaut | Builder / seuil |
|---|---|---|---|
| Subtlety – Death Mark | talent Death Mark | SnD, Rupture, Garrote, Hemorrhage, Death Mark | Hemorrhage (ou Backstab) / 5 |
| Assassination – Mutilate | talent Mutilate | SnD, Venom, Garrote, poison (+ Rupture avec Blood Splatter) | Mutilate / 5 |
| Combat – Venom | Venom + talents Combat | SnD, Venom, Garrote, poison | Sinister Strike (Backstab avec dagues et Puncturing Wounds) / 5 |
| Subtlety – Hemorrhage / Seal Fate | Hemorrhage sans Death Mark | SnD, Rupture, Garrote, Hemorrhage | Hemorrhage / 5 |
| Combat – Backstab | dague + Puncturing Wounds | SnD, Garrote | Backstab / 4 |
| Combat – Sinister Strike | Blade Flurry ou Adrenaline Rush | SnD, Garrote | Sinister Strike / 5 |

Chaque build garde ses propres choix de sorts (onglet Sorts des options) : coche = toujours affiché, vide = masqué, coche grise = automatique.

### Rappel des priorités (guides Method, patch 1.60.1)

- **Combat Venom** : Slice and Dice toujours actif avec le moins de points possible ; Shank dès qu'il est prêt sans gaspiller d'énergie (il ouvre 6 s de Venom) ; Sinister Strike ; Eviscerate à 5 points ; Vanish pour reposer Garrote ; Cold Blood avant Eviscerate.
- **Subtlety Death Mark** : Slice and Dice ; Garrote reposé via Ghostly Strike (Vanish s'il rate) ; Rupture à 3 points ; Death Mark à 5 points ; Shank dès que possible ; Hemorrhage comme builder.
- **Assassination Mutilate** : Slice and Dice à 1 point ; Mutilate ; Shank ; Eviscerate à 5 points.

## Les limites du client, et comment l'addon fait avec

Comme sur Midnight, WoW Forever masque aux addons la plupart des valeurs de combat (énergie, auras, durées de recharge) : un addon peut les faire afficher par le jeu, pas les lire. Conséquences :

- L'énergie, la barre d'incantation et les balayages de recharge sont dessinés par le jeu à partir de valeurs que l'addon ne voit pas. La lueur « énergie presque pleine » est décidée par le jeu lui-même.
- Les points de combo, le camouflage, l'état prêt / en recharge et « assez d'énergie pour ce sort » restent lisibles : ce sont eux qui pilotent les surbrillances.
- **Buffs et débuffs** : par défaut (`auras auto`), c'est le conteneur d'auras du jeu qui affiche l'icône, le temps et les charges dans les cases du HUD — exact, y compris quand un coup rate ou que vous changez de cible. Si ce conteneur ne répond pas, l'addon bascule seul sur des **timers estimés d'après vos sorts** (`auras model`) : durées calculées avec vos talents et vos points de combo, coup de grâce raté détecté par les points de combo restés en place. En instance, ces timers estimés ne suivent pas un changement de cible.
- Il n'y a pas de journal de combat pour les addons : les swings viennent de l'événement dédié du client.

## Dépannage

- **Pas de chiffres sur les icônes** : activer « Afficher les chiffres des temps de recharge » dans les options du jeu (Barres d'action).
- **Une tuile reste grise alors que l'effet est actif** : `/surin auras model`, puis `/surin diag` et me transmettre ce qui s'affiche.
- **Un message d'erreur rouge de Surin** : `/surin diag` donne le module et le texte ; le reste du HUD continue de fonctionner.
- **Changement de réglage en combat** : il est appliqué à la fin du combat.

## Non couvert pour l'instant

Thé de chardon et autres objets, bijoux, sorts raciaux (ajoutables par identifiant de sort dans l'onglet Sorts), conseil « prochain sort » unique.
