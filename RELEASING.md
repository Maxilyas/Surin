# Publier une version

Une version se publie en **fusionnant une pull request** qui change le fichier `VERSION`. Personne n'a de tag à créer à la main.

## Choisir le numéro

Avancer doucement : après la 1.9.0 viennent 1.9.1, 1.9.2, 1.9.3..., pour les corrections comme pour les nouveautés. On ne passe à 1.10.0 ou 2.0.0 que si l'auteur le demande.

## Ne rien casser chez ceux qui l'utilisent

Le comportement actuel reste toujours celui par défaut. Un nouveau réglage part sur une valeur qui ne change rien à ce que voient les joueurs déjà installés : c'est à eux de choisir la nouveauté.

## Pour chaque version

Dans une pull request :

1. Mettre le numéro dans `VERSION` :
   - `1.4.0` → fichier de type Release sur CurseForge ;
   - `1.4.0-beta1` → Beta ; `1.4.0-alpha1` → Alpha.
2. Ajouter en haut de `CHANGELOG.md` une section `## 1.4.0` avec les changements (sans le suffixe beta).
3. Fusionner la pull request dans `main`.

À la fusion, le workflow « Publish on merge » vérifie qu'aucun tag de ce nom n'existe, lance les tests, crée le tag, puis démarre le workflow « Release » : construction du zip, envoi sur CurseForge, release GitHub.

Une fusion qui ne change pas `VERSION` ne publie rien.

Le numéro de version affiché en jeu vient du tag : la ligne `## Version: @project-version@` de `Surin.toc` est remplacée au moment de la construction du zip. Une copie de travail affiche « dev ».

## Réglages faits une fois

1. Dans `Surin.toc`, la ligne `## X-Curse-Project-ID: 1887200` (identifiant du projet CurseForge).
2. Sur GitHub : Settings → Secrets and variables → Actions, le secret `CF_API_KEY` (jeton d'API du compte auteur CurseForge).

## À la main, si besoin

Créer un tag depuis GitHub (Releases → Create a new release → nouveau tag sur `main`) démarre aussi le workflow « Release ».

## Quand le jeu change de version

Mettre à jour `## Interface:` dans `Surin.toc` (16001 = 1.60.1), puis régénérer la liste d'API des tests avec `tests/tools/gen_apidata.py` et relancer `sh tests/run_all.sh`.

## Tests

`sh tests/run_all.sh` exécute l'addon sur un faux client WoW (Lua 5.1). Ils tournent aussi à chaque push (workflow Tests) et avant chaque release.
