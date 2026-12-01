# Magic Emperor (Godot 4.7.2, GL Compatibility)

## Jouer
Ouvrir le dossier dans Godot 4.7.2, puis F5.
Déplacement : ZQSD/flèches (touches physiques, AZERTY et QWERTY) · Saut : Espace · Sprint : Maj
Caméra : souris (Échap pour libérer le curseur) ou A/E sur AZERTY.

## Tests automatiques
`tools/run_test.sh <scenario>`. Les scénarios sont dans `tests/scenarios/`.
Le harnais (`tests/test_runner.gd`) ne s'active qu'avec l'argument `-- --test=<scenario>` :
il simule les touches, prend des captures et vérifie l'état du jeu.
Résultats : `tests/output/<scenario>/` (captures + report.json).
