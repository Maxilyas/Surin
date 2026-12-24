# Fiche du projet CurseForge – à recopier dans le formulaire

| Champ | Valeur proposée |
|---|---|
| Nom | Surin (si le nom est pris : Surin HUD) |
| Résumé (anglais) | Keep your eyes on the fight: energy, combo points, timers, cooldowns and alerts, right under your character. Sets itself up from your talents, then click your HUD to make it yours. |
| Jeu / type | World of Warcraft → Addons |
| Catégories | Class (Rogue), Combat, Buffs & Debuffs |
| Licence | MIT License |
| Langue principale | English |
| Logo | `logo.png` (512 × 512) |
| Description | contenu de `curseforge-description-en.md`, puis celui de `curseforge-description-fr.md` à la suite |
| Fichier | `Surin.zip` |
| Version de jeu du fichier | WoW Forever 1.60.1 |
| Type de fichier | Release (choisi tout seul par la publication automatique) |
| Notes de version | la section la plus récente de `CHANGELOG.md` |

## Images

**Galerie** (onglet Images) : `gallery/`, dans l'ordre des numéros, 1920 × 1080. Carrousel activé en haut de la page.

**Description** : `images/`, à insérer là où le texte anglais les appelle (l'éditeur de CurseForge ne peut pas les prendre dans ce dépôt, qui est privé). 840 px de large au plus : l'éditeur refuse à partir de 850.

| Où | Fichier |
|---|---|
| Tout en haut | `top.jpg` |
| Après « Nothing to import, nothing to script. » | `combat.gif` (1,2 Mo) |
| À la fin de « It tells you when to act » | `alerts.jpg` |
| Sous « Everything in one look » | `look.jpg` |
| Dans « Made for PvP too » | `pvp.jpg` |
| Dans « Click your HUD to set it up » | `click.jpg` |
| Sous « It knows your build » | `builds.jpg` |

Pour tout refaire : `source/build.py` (images et galerie) et `source/film.py` (animation) ; le début de chaque fichier dit comment.

Le dossier `screenshots/` garde les captures de la 1.3.2, à ne plus utiliser.
