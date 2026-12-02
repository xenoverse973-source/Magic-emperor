# Clips d'animation bruts (Higgsfield / Meshy / Mixamo)

## Clips Higgsfield déjà générés (69, voir ../jobs.txt et ../clip_urls.txt)
Depuis la racine du projet :
`python tools/anim/fetch_clips.py`
→ télécharge les 69 clips et les dépose ici sous les noms de `../plan.py`
(75 animations : un même clip peut servir à plusieurs noms, ex. charge_start/hold/release).
`--dry-run` affiche la correspondance sans rien télécharger. Si un lien a expiré
(erreur 403), régénérer les URL avec l'outil Higgsfield `jobs_wait` (id dans jobs.txt).

## Ajouter un clip à la main

Déposer ici les GLB animés, nommés d'après l'animation du jeu qu'ils remplacent :
`walk.glb`, `run.glb`, `idle.glb`, `climb.glb`, `swim.glb`, `jump.glb`, `fall.glb`, `crouch.glb`…
(n'importe quel autre nom crée une nouvelle animation du même nom).

Puis lancer : `tools/run_test.sh import_anims`
→ chaque clip est reciblé sur le squelette commun et enregistré dans
`assets/animations/<nom>.res`, utilisé automatiquement par tous les personnages.

Le dossier `tools/anim` est ignoré par l'importeur de Godot (`.gdignore`) :
les GLB sont lus tels quels par `scripts/characters/retarget.gd`.
