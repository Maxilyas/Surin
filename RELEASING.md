# Publier une version

Une version = une étiquette git (tag). La pousser déclenche `.github/workflows/release.yml` : tests, construction du zip, envoi sur CurseForge, release GitHub.

## À faire une seule fois

1. Dans `Surin.toc`, la ligne `## X-Curse-Project-ID: 1887200` (identifiant du projet CurseForge) : déjà en place.
2. Sur GitHub : Settings → Secrets and variables → Actions → New repository secret, nom `CF_API_KEY`, valeur = un jeton d'API créé dans le compte auteur CurseForge.

## Pour chaque version

1. Ajouter en haut de `CHANGELOG.md` une section `## X.Y.Z` avec les changements.
2. Fusionner les changements dans `main`.
3. Créer et pousser le tag :
   - `1.4.0` → fichier de type Release sur CurseForge ;
   - `1.4.0-beta1` → Beta ; `1.4.0-alpha1` → Alpha.

Le numéro de version affiché en jeu vient du tag : la ligne `## Version: @project-version@` de `Surin.toc` est remplacée au moment de la construction du zip. Une copie de travail affiche « dev ».

## Quand le jeu change de version

Mettre à jour `## Interface:` dans `Surin.toc` (16001 = 1.60.1), puis régénérer la liste d'API des tests avec `tests/tools/gen_apidata.py` et relancer `sh tests/run_all.sh`.

## Tests

`sh tests/run_all.sh` exécute l'addon sur un faux client WoW (Lua 5.1). Ils tournent aussi à chaque push (workflow Tests) et avant chaque release.
