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
- `city_route` : grand parcours à pied de Windgaze et de ses abords (sans rendu : `HEADLESS=1 tools/run_test.sh city_route`, ~2 min) — boutiques, auberges, prison, moulin, partie haute, Pavillon du Dragon, cour des Luo, domaine des Cai, quais, rivière, lac, champs, cascade ; chute dans le canal et sortie en se hissant.
- `crowd_check` : les PNJ en mouvement restent dans les rues et franchissent les ponts
- `city_tour` : 16 captures (ville, intérieurs, abords)
- `snapshot` / `perf` : chargement, statistiques, coût par image

## Plan partagé (`scripts/world/layout.gd`)
Murs, rues, canal, terrasses, rivière, lac… utilisés à la fois par le monde et par la ville.

## Monde (`scripts/world/world.gd`)
Terrain 2,4 km × 2,4 km (cellules de 4 m, morceaux de 200 m avec collision) : collines, montagnes, falaise et cascade, rivière, canal, lac, champs, quais, pont. Tout ce qui est visible est accessible. Nage ; on se hisse hors de l'eau sur un rebord.

## Ville de Windgaze (`scripts/city/`)
- `kit.gd` : pièces réutilisables (toits courbés, halls, pagodes, escaliers, murailles, terrasses à contour libre, rues, étals, boutiques visitables, auberge, caserne/prison, ponts rouges, moulin, dragon de faîte, porte fortifiée…)
- `city.gd` : ville basse populaire (place, marché, boutiques, artisans, potagers, canal), partie haute des nobles (jardins, belvédères, Pavillon du Dragon des Long, cour des Luo), sommet (domaine des Cai). Maisons placées de façon organique le long des rues.
- `crowd.gd` : foule de PNJ (passants, marchands, gardes, artisans, nobles) — sans collision pour l'instant.

### Zones nommées (pour les quêtes)
Area3D invisibles (groupe `zones`), elles peuvent se chevaucher : la plus petite l'emporte. Le joueur expose `current_zone`, `visited_zones` et le signal `zone_changed(zone_id)`. Liste dans `ZONES` (city.gd).

## Personnages (`scripts/characters/`)
- `rig.gd` : **squelette commun** (135 os) = les 56 os du profil humanoïde standard de Godot (compatibilité avec toute animation mocap retargetée) + torsions, visage complet, doigts, chaînes de cheveux et de vêtements, points d'attache, points de démembrement (`CUTS`).
- `character.gd` : personnage animé — modèle importé s'il existe, sinon corps provisoire original ; animations (repos, marche, course, saut, chute, escalade, nage, accroupi) ; ressorts des cheveux/vêtements ; clignement ; `detach("bras_gauche")` pour le démembrement.
- `registry.gd` : registre des personnages et emplacement des modèles (ex. Zhuo Fan : `assets/characters/zhuo_fan/`, voir LISEZMOI).
Tests : `skeleton_check` (structure, animations, ressorts, démembrement), `character_tour` (captures).
