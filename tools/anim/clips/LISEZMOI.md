# Clips d'animation bruts (Higgsfield / Meshy / Mixamo)

Déposer ici les GLB animés, nommés d'après l'animation du jeu qu'ils remplacent :
`walk.glb`, `run.glb`, `idle.glb`, `climb.glb`, `swim.glb`, `jump.glb`, `fall.glb`, `crouch.glb`…
(n'importe quel autre nom crée une nouvelle animation du même nom).

Puis lancer : `tools/run_test.sh import_anims`
→ chaque clip est reciblé sur le squelette commun et enregistré dans
`assets/animations/<nom>.res`, utilisé automatiquement par tous les personnages.

Le dossier `tools/anim` est ignoré par l'importeur de Godot (`.gdignore`) :
les GLB sont lus tels quels par `scripts/characters/retarget.gd`.
