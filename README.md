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
- `movement` : déplacement, sprint, caméra, saut
- `city_route` : grand parcours à pied (sans rendu : `HEADLESS=1 tools/run_test.sh city_route`) — ville, intérieurs de l'auberge et de la prison, domaine de l'Est, sommet, puis pont, lac (nage), traversée de la rivière à la nage, belvédère sur la colline. Vérifie la zone détectée à chaque étape.
- `city_tour` : captures de la ville, des intérieurs et du monde
- `snapshot` : chargement + statistiques (nombre de maisons…)

## Monde (`scripts/world/world.gd`)
Terrain 1,6 km × 1,6 km (cellules de 4 m, morceaux de 200 m avec collision). Tout ce qui est visible est accessible : collines, montagnes, rivière (creusée dans le terrain), lac. Le joueur nage dans l'eau (zones d'eau en groupe `water`).

## Ville (`scripts/city/`)
`kit.gd` : pièces réutilisables (toits courbés, halls, pagodes, escaliers, murailles, terrasses à contour libre, rues, étals, auberge visitable, caserne avec prison, postes de garde…).
`city.gd` : disposition organique — les maisons se placent le long des rues courbes puis comblent les espaces (rectangles orientés, sans chevauchement).

### Zones nommées (pour les quêtes)
Area3D invisibles (groupe `zones`), elles peuvent se chevaucher : la plus petite l'emporte. Le joueur expose `current_zone`, `visited_zones` et le signal `zone_changed(zone_id)`. Liste dans `ZONES` (city.gd).
