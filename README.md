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
| `/surin layout` | Ouvre les options sur le rangement des icônes, en deux clics |
| `/surin share` | Copier ses réglages, ou utiliser ceux de quelqu'un |
| `/surin unlock` / `lock` | Mode édition à la souris : déplacer le HUD et chaque icône (voir plus bas) |
| `/surin test` | Essai de 25 s sur le vrai HUD : camouflé, un combat simulé, puis les rappels. Un bandeau en haut de l'écran l'annonce et l'arrête |
| `/surin scale 1.2` | Échelle (0.5 à 2.5) |
| `/surin auras auto` / `native` / `model` | Source des timers de buffs et débuffs (voir plus bas) |
| `/surin keys` | Liste, pour chaque sort, les emplacements de barre où il se trouve et le raccourci retenu |
| `/surin reset` | Réglages par défaut |
| `/surin diag` | État de l'addon et erreurs éventuelles |

## Ce que le HUD affiche

De haut en bas :

1. **Incantation de la cible** (au-dessus du HUD, ou où vous la posez) : barre rouge si Kick est prêt, grise sinon ou si l'incantation ne peut pas être interrompue ; Kick ne s'allume que pour celles qui peuvent l'être. En option : seulement quand la cible est à portée.
2. **Buffs actifs et contrôles** : Blade Flurry, Adrenaline Rush, Cold Blood, Evasion, Sprint, Ghostly Strike, Boot Knife, Remorseless à gauche ; Kidney Shot, Cheap Shot, Gouge, Blind, Sap, silence de Kick à droite. Visibles seulement tant qu'ils durent.
3. **Tuiles d'entretien** : une case fixe par effet à maintenir (Slice and Dice, Venom, Rupture, Garrote, Hemorrhage, Death Mark, Expose Armor, poison sur la cible). Grisée si l'effet est absent, pulsation rouge s'il manque en combat. Slice and Dice et Rupture s'entourent d'orange dans leurs 3 dernières secondes si vous avez un point de combo pour les relancer (désactivable en cliquant sur les tuiles dans `/surin`). La tuile de poison n'apparaît que si une arme porte un poison qui laisse un effet sur la cible (pas le poison instantané).
4. **Points de combo** : s'embrasent au seuil du coup de grâce.
5. **Énergie** : valeur, repère blanc au coût du builder, repère doré au coût du finisher (coût réel en combat, talents compris, sans la réduction passagère de Poised), lueur rouge avant de plafonner (en combat uniquement, et pas sur une monture).
6. **Swing** main droite et main gauche.
7. **Rotation et burst** : Shank, Ghostly Strike, Death Mark, Riposte, Cold Blood, Blade Flurry, Adrenaline Rush, Premeditation, Preparation, Vanish — uniquement ceux que vous connaissez. En leveling, tant que vous n'avez ni Shank, ni Ghostly Strike, ni Death Mark, ni Riposte, la rangée montre Sinister Strike (ou votre builder) et Eviscerate. En option (désactivé par défaut), Blade Flurry, Adrenaline Rush et Cold Blood s'entourent d'une lueur discrète s'ils restent prêts 8 secondes en combat.
8. **Utilitaires** : Kick, Gouge, Kidney Shot, Blind, Evasion, Sprint, Feint, Redirect. Pendant la fenêtre de Ghostly Strike, Garrote et Ambush s'ajoutent à la suite. En camouflage, la ligne passe aux ouvertures : Premeditation, Garrote, Ambush (avec une dague en main droite), Cheap Shot, Sap, Distract.
9. **Bijoux et consommables** : vos bijoux utilisables (n'importe quel bijou avec un effet « Utiliser : » ; les bijoux passifs sont ignorés), puis ce que vous avez dans les sacs, avec le nombre restant : la meilleure potion de soins, la pierre de soins, le meilleur bandage, Thé de chardon, potions de libre action, d'invulnérabilité limitée, de rapidité et de restauration.
10. **Rappels entre les combats** (à gauche de la barre d'énergie). Avec « Déplacer à la souris », la poignée les déplace tous ensemble, et chaque icône peut aussi être posée seule où vous voulez, comme un sort. Lâchée sur les autres rappels, elle prend sa place dans l'ordre. Le bijou à changer a sa propre page : avant le poison, après la pierre ou tout seul. Un clic gauche met ce qui est proposé ; Surin retient le poison et la pierre que vous mettez sur chaque main et propose les mêmes ; passez la souris sur l'icône pour voir tous ceux de vos sacs et cliquer celui que vous voulez, pour cette arme (un clic droit passe simplement au suivant). Poison et pierre : ce qui manque sur chaque arme, ou qui s'arrête dans moins de 5 minutes. Sur Forever, un poison et une pierre tiennent ensemble sur la même arme. Le rappel de pierre n'apparaît que si vous en portez une qui va sur l'arme (pierre à aiguiser pour les lames, contrepoids pour les masses et armes de pugilat, pierre à aiguiser élémentaire pour toutes) ; il peut être limité aux donjons et raids, ou coupé. Bijou à changer : quand un bijou a servi et qu'il lui reste plus d'une minute de recharge, Surin en propose un autre qui est prêt dans vos sacs, puis le premier dès qu'il est de nouveau prêt. Clic droit : ne plus jamais le proposer. Aucune liste à remplir : si vous mettez vous-même un autre bijou à la place, même passif, c'est lui qui sera proposé la fois suivante.

Les icônes sont grisées en recharge, bleutées si l'énergie manque, rouges hors de portée. Le raccourci lié au sort s'affiche en petit en haut à droite de son icône (lu sur vos barres d'action, macros comprises ; désactivable dans Apparence).

Bijoux et consommables : l'icône est celle de l'objet, avec sa recharge. Si le jeu cache la recharge des objets en combat, Surin la reprend de votre utilisation et de la durée lue la fois précédente (apprise une fois par objet, pour tous vos personnages) ; toutes les potions partagent la même recharge. Pour masquer un objet ou toute la rangée : `/surin`, puis cliquez sur cette rangée. Pour en suivre d'autres : Avancé, « Objets à ajouter ».

### Alertes à activer

Éteintes tant que vous ne les demandez pas. Cliquez sur la partie concernée dans `/surin` :

| Partie | Alerte |
|---|---|
| Incantation de la cible, utilitaires | Kick seulement quand la cible est à portée |
| Rotation | Ghostly Strike quand il reste 4 secondes ou moins à Garrote ; Cold Blood quand vous avez assez de points pour le coup de grâce ; une grosse recharge oubliée depuis 8 secondes |
| Utilitaires | en groupe, Feint quand vous allez prendre la cible au tank |
| Bijoux et consommables | Thistle Tea quand l'énergie est presque vide ; l'icône des potions d'attaque (Frenzy) |
| Rappels | un poison à qui il reste 20 charges ou moins |
| Effets à maintenir, rappels | avec Mutilate, aucun poison durable sur la cible ou sur vos armes |

### Le bloc PvP

Éteint par défaut. « PvP », dans la liste sous le dessin de `/surin`, ouvre ses réglages. Il se place au-dessus de l'incantation de la cible, et se déplace à la souris. De bas en haut :

- **le focus** (`/focus`, ou clic droit sur un portrait) : ce qu'il incante, en gris si on ne peut pas l'interrompre, et vos propres contrôles sur lui, dessinés par le jeu ;
- **vos contrôles en cours sur un autre que votre cible** : Sap, Blind, Gouge, Cheap Shot, Kidney Shot, avec le temps restant. Aussi sur les monstres.

Et sur les icônes de Gouge, Sap, Cheap Shot et Kidney Shot : **1/2**, **1/4** ou **0** quand le prochain sur ce joueur durerait moins. Le chiffre pâlit quand le compte est peut-être déjà revenu à zéro (15 à 20 secondes après la fin). Gouge et Sap comptent ensemble, chaque étourdissement à part ; Blind ne diminue pas (tables du client 1.60.1).

Le jeu cache ces informations aux addons : Surin compte à partir de vos propres sorts. Il ne voit ni les contrôles de votre groupe, ni un contrôle brisé par quelqu'un d'autre. En champ de bataille, où l'identité des joueurs est cachée, le compte ne tient que jusqu'au changement de cible.

## La fenêtre des options

`/surin` ouvre la fenêtre. Trois pages :

- **Mon HUD** : votre HUD est dessiné à gauche. Cliquez sur une partie (énergie, rotation, incantation de la cible...), sur le dessin ou dans la liste en dessous, et tout ce qui la concerne s'ouvre à droite : affichée ou non, taille, place, icônes, alertes. Chaque alerte est une carte qui montre ce qu'elle change ; la souris dessus l'explique. Tout tient sans défiler. Sous le dessin, trois boutons le montrent au repos, en combat ou en camouflage. En combat, la partie choisie montre ses alertes ; la page Apparence les montre toutes. Le HUD est toujours au milieu du dessin. Une partie désactivée reste dessinée, en pâle, pour pouvoir la réactiver. Une rangée posée loin du HUD est dessinée du bon côté ; si elle est trop loin, seule la distance est raccourcie, et la fenêtre le dit. Le focus et les contrôles ne servent qu'en combat, les rappels qu'entre les combats : posés au même endroit, seuls ceux de l'état choisi sont dessinés. La liste ouvre toutes les parties, même celle qui est cachée sous une autre ou éteinte ; son point dit si elle est allumée. La molette zoome là où se trouve le curseur ; les boutons **+** et **−** au-dessus du dessin zooment sur la partie choisie.
- **Apparence** : taille, largeur, couleurs, opacité, quand afficher le HUD, sur une monture, décompte et raccourcis sur les icônes. Chaque réglage est montré sur un petit HUD à vos couleurs.
- **Avancé** : suivre d'autres sorts, buffs ou objets par leur numéro, source des timers, langue, outils et réinitialisations.

Au premier lancement sur un personnage, une page d'accueil propose trois modèles : **Essentiel** (énergie, points de combo, effets à maintenir), **Équilibré** (plus la rotation, l'incantation de la cible et le rappel de poison) et **Complet** (tout). Un modèle choisit seulement les parties affichées. Pour y revenir : Avancé, « Choisir un modèle ».

### Copier ou partager ses réglages

Avancé, « Copier ou partager mes réglages » (ou `/surin share`). Tous vos réglages tiennent dans un texte : « Sélectionner le texte », puis Ctrl + C. Sur un autre de vos voleurs, ou chez un ami, collez-le dans la case de droite et cliquez deux fois sur « Utiliser ces réglages ». « Revenir à mes réglages d'avant » annule. La langue n'est pas copiée. Un texte abîmé ou inconnu est refusé sans rien changer.

### Choisir les icônes d'une rangée

Cliquez sur la rangée. Sa page montre les icônes qui s'y trouvent, et rien d'autre.

- **Retirer** : la souris sur une icône montre un **×**, un clic la retire du HUD.
- **Ajouter** : la case **+**, après la dernière icône, propose d'abord les sorts disponibles, qui ne sont dans aucune rangée, puis les icônes des autres rangées, puis le reste de votre grimoire. Un clic l'ajoute. Un sort n'est que dans une rangée à la fois : ajouté ici, il quitte l'autre. « Terminé » revient aux réglages.

Une icône retirée puis remise dans sa rangée d'origine reprend sa place ; venue d'ailleurs, elle se met à la fin. Tant que vous n'y touchez pas, Surin décide d'après vos talents ; « Revenir au choix automatique » efface vos choix pour cette rangée. Les effets à maintenir n'ont un **+** que si l'un d'eux est retiré.

### Ranger les icônes

Dans une rangée, passez de « Choisir » à « Ranger » (ou `/surin layout`) :

1. Cliquez l'icône à déplacer, dans la liste ou dans le dessin (elle s'entoure de doré).
2. Cliquez l'icône **devant** laquelle la placer, ou le **+** pour la mettre à la fin de la rangée.

L'icône peut changer de rangée au passage : cliquez une icône de l'autre rangée dans le dessin, ou ouvrez cette rangée et cliquez son **+**. Les tuiles d'entretien se rangent entre elles. Le HUD se met à jour aussitôt (à la fin du combat si vous êtes en combat).

### Sortir une rangée du HUD, nombre d'icônes par ligne

Pour la rotation, les utilitaires et les bijoux et consommables, « Où la mettre » propose :

- **Dans le HUD** (par défaut) : la rangée reste empilée sous la barre d'énergie.
- **Ligne à part** : la rangée quitte le HUD et se place où vous voulez.
- **Colonne à part** : pareil, de haut en bas.

Une rangée à part apparaît d'abord à côté du HUD (utilitaires à droite, rotation à gauche, bijoux et consommables en dessous). Déplacez-la ensuite avec « Déplacer à la souris » (voir plus bas). Elle suit le HUD : déplacer le HUD ou changer sa taille l'emporte avec lui. Les ouvertures suivent les utilitaires. Ce choix vaut pour le personnage, quel que soit le build.

Les boutons **−** et **+** fixent le nombre d'icônes par ligne, ou par colonne ; le reste passe à la suivante. « Auto » : autant que la largeur du HUD le permet, ou tout sur une ligne (ou colonne) si la rangée est à part.

« Les icônes s'ajoutent » choisit de quel côté une rangée à part continue : vers la droite ou vers la gauche. Le bord de départ ne bouge pas quand une icône s'ajoute. « Auto » garde la disposition de toujours.

## Déplacer les icônes à la souris (mode édition)

`/surin unlock`, ou « Déplacer à la souris » dans les options. Hors combat uniquement ; le mode se coupe tout seul quand un combat commence. Ouvert depuis les options, il y revient quand vous cliquez « Terminé ».

- **Barre verte au-dessus du HUD** : glisser pour déplacer tout le HUD, molette pour l'échelle, clic droit pour verrouiller.
- **Glisser une icône sur une autre de la même ligne** : les deux échangent leur place, sans rien décaler. **Entre deux icônes, ou sur une autre ligne** (rotation, utilitaires, bijoux) : elle s'y range à l'endroit où vous la lâchez. Un repère doré montre ce qui va se passer. Vous pouvez ainsi changer l'ordre ou passer un sort d'une ligne à l'autre.
- **Lâcher une icône ailleurs** : position libre, mémorisée par rapport au HUD. Molette dessus pour changer sa taille.
- **Clic droit sur une icône** : retour à sa place automatique.
- Les **tuiles d'entretien** se réordonnent et se détachent de la même façon.
- En camouflage, la ligne des ouvertures se réordonne aussi.
- **Incantation de la cible et bloc PvP** : glisser pour les poser où vous voulez, molette pour leur taille, clic droit pour les remettre au-dessus du HUD. Posés à part, ils ont chacun une poignée à leur nom ; deux poignées ne se recouvrent jamais, et la souris sur l'une d'elles estompe ce qui se trouve au même endroit.
- **Barre verte au-dessus d'une ligne détachée** : glisser pour déplacer la ligne, clic droit pour passer de ligne à colonne (et inversement), molette pour la taille de ses icônes, Maj + molette pour le nombre d'icônes par ligne ou par colonne. Pour la remettre dans le HUD : `/surin`, cliquez la rangée, « Dans le HUD ».

Les places sont enregistrées par build. « Replacer les icônes », dans Avancé, remet tout par défaut.

## Builds reconnus

| Build détecté | Condition | Tuiles par défaut | Builder / seuil |
|---|---|---|---|
| Subtlety – Death Mark | talent Death Mark | SnD, Rupture, Garrote, Hemorrhage, Death Mark | Hemorrhage (ou Backstab) / 5 |
| Assassination – Mutilate | talent Mutilate | SnD, Venom, Garrote, poison (+ Rupture avec Blood Splatter) | Mutilate / 5 |
| Combat – Venom | Venom + talents Combat | SnD, Venom, Garrote, poison | Sinister Strike (Backstab avec dagues et Puncturing Wounds) / 5 |
| Subtlety – Hemorrhage / Seal Fate | Hemorrhage sans Death Mark | SnD, Rupture, Garrote, Hemorrhage | Hemorrhage / 5 |
| Combat – Backstab | dague + Puncturing Wounds | SnD, Garrote | Backstab / 4 |
| Combat – Sinister Strike | Blade Flurry ou Adrenaline Rush | SnD, Garrote | Sinister Strike / 5 |

Chaque build garde ses propres choix d'icônes et leur ordre.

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

Contrôles posés par les autres joueurs (cachés par le jeu), conseil « prochain sort » unique.
