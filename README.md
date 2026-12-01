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

Scénarios actuels :
- `movement` : déplacement, sprint, caméra, saut, rampe
- `city_walk` : parcours porte sud → palais (pont, 2 escaliers). Rapide sans rendu : `HEADLESS=1 tools/run_test.sh city_walk`
- `city_tour` : 6 captures de la ville sous différents angles

## Ville (maquette)
`scripts/city/kit.gd` = pièces réutilisables (toits courbés, halls, pagodes, escaliers, murailles…).
`scripts/city/city.gd` = disposition de la ville sur 3 niveaux (y=0, 7, 15) dans une vallée.
Les pièces seront remplacées par des modèles finaux sans changer la disposition.
