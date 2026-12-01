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
- `city_route` : parcours à pied de tous les lieux de quête, vérifie la zone détectée à chaque étape. Rapide sans rendu : `HEADLESS=1 tools/run_test.sh city_route`
- `city_tour` : 8 captures des lieux de la ville

## Ville (maquette)
`scripts/city/kit.gd` = pièces réutilisables (toits courbés, halls, pagodes, escaliers, murailles…).
`scripts/city/city.gd` = disposition de la ville sur 3 niveaux (y=0, 7, 15) dans une vallée :
- Niveau 1, ville basse : Porte Sud, canal, **Place de la Fontaine** (centre), **Grand Marché** (à l'est de la place), quartier résidentiel (ouest)
- Niveau 2, **Quartier des Nobles** : résidences à cour carrée ; à l'est le **Domaine de l'Est** (grand pavillon, étang, terrain d'entraînement des gardes, terrasse à thé en balcon sur la ville)
- Niveau 3 : Palais du Clan

### Zones nommées (pour les quêtes)
Chaque lieu est une `Area3D` (groupe `zones`). Le joueur expose `current_zone`, `visited_zones` et le signal `zone_changed(zone_id)`.
Identifiants : `ville_basse`, `porte_sud`, `place_fontaine`, `grand_marche`, `quartier_nobles`, `domaine_est`, `grand_pavillon`, `etang_est`, `terrain_entrainement`, `terrasse_the`, `palais` (voir `ZONES` dans city.gd).
Les pièces seront remplacées par des modèles finaux sans changer la disposition.
