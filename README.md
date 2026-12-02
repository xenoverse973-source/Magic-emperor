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
- `poses.gd` : animations procédurales du plan marquées `None` dans `tools/anim/plan.py` (méditation, lévitation, vol, sceaux, dégainer/rengainer, anneau de stockage, alchimie, gravure de formation, manger, lire, gestes…).
- `anim_names.gd` : animations qui bouclent et postures (partagé avec l'import des clips).
- Clips Higgsfield : `python tools/anim/fetch_clips.py` puis `tools/run_test.sh import_anims` (voir `tools/anim/clips/LISEZMOI.md`). Un clip importé remplace l'animation procédurale du même nom.
- Actions : `character.play_action("light_1")`, `play_action("meditate")` (posture tenue jusqu'à `stop_action()` ou un déplacement), signal `action_finished`. `set_locomotion` choisit marche / course / sprint, pas chassés, recul, saut / phase aérienne / chute / atterrissage, nage / surplace, escalade / suspension, accroupi (`crouching`), avec `run_start` / `run_stop` quand ils existent.

Tests : `skeleton_check` (structure, animations, ressorts, démembrement), `locomotion_check` (allures et actions, sans rendu), `character_tour` et `anim_tour` (captures ; `ANIMS=meditate,fly FRACS=0.3,0.6`), `pose_diag` (positions des mains/pieds, `ANIMS=… FRAC=0.3`).

## Forêt du sud-ouest (prototype)
- `scripts/world/forest_layout.gd` : plan partagé (lisière à ~200 m de la porte sud, ~2 km de large ; Falaise du Panorama, pitons, ruisseau, clairières, sentiers).
- `scripts/world/world.gd` : monde agrandi à 3,4 x 3,6 km (x de -2200 à 1200, z de -1200 à 2400) ; relief de la forêt, ruisseau et cascade de la falaise, bassin, étang, sentiers terrassés.
- `scripts/world/forest.gd` : arbres voxel (chênes, pins, érables rouges, bouleaux, vieux arbres) en MultiMesh par morceaux de 160 m, 3 niveaux de détail (proche < 130 m, voxels doubles < 420 m, silhouettes au-delà) ; troncs solides et escaladables ; sous-bois ; tapis de sol autour de la caméra ; clairières du bûcheron, de l'autel et de l'étang ; ponton du lac ; belvédère.
- Escalade (`player.gd`) : toute pente trop raide pour marcher (> 45°) s'escalade ; si la montée bloque sur un rebord arrondi, le personnage tente de se hisser plus loin.
- Tests : `forest_check` (sentiers dégagés et praticables, vue sur la ville, eau, escalade de la falaise, plan `tests/output/forest_check/plan.png`), `forest_tour` (captures, `ONLY=08` pour une seule vue), `forest_models` (triangles par modèle).


## Monde complet
Carte de référence du monde (100 x 100 km) et correspondance avec les coordonnées du jeu : `docs/monde/carte_monde_R02.md`.

## Météo (régionale)
- `scripts/world/weather.gd` : cellules d'averse / d'orage qui naissent, dérivent avec le vent et se dissipent (toutes les ~4 min en moyenne). Nuages voxel à 320-470 m (cumulus par beau temps, masses avec trouées et tours sur les orages), rideaux de pluie visibles de loin et d'en haut, éclairs, pluie autour de la caméra (pas au-dessus des nuages, pas sous un toit).
- Carte d'humidité du monde (1 px = 32 m) : le sol se mouille vite sous la pluie et sèche en quelques minutes ; les flaques n'apparaissent qu'après ~5 min de forte pluie (jamais sous une pluie fine) et ondulent sous les gouttes.
- `scripts/world/wet.gd` : shader commun à toutes les surfaces opaques (terrain, ville, forêt) : humidité, flaques avec reflet du ciel, balancement de la végétation dans le vent. Les surfaces sous un toit sont repérées au lancement et restent sèches.
- Personnages (`character.gd`) : le vent pousse vêtements et cheveux (rafales) ; la pluie les mouille (plus sombres, plus brillants, plus lourds : ils bougent moins), la baignade trempe d'un coup, ils sèchent en ~4 min.
- Lumière : soleil voilé, ciel gris, brouillard plus proche sous la pluie ; lanternes allumées quand il fait sombre (20 lumières réattribuées aux lanternes proches) ; éclairs qui illuminent la scène et les nuages. Au-dessus des nuages : plein soleil.
- Touche F6 : clair -> venteux -> pluie -> averse -> orage autour du joueur. API : `Weather.current.set_preset(...)`, `rain_at`, `wind_at`, `wetness_at`, `is_sheltered`, `simulate(s)`, `snap()`.
- Tests : `weather_check` (sans rendu), `weather_tour` (captures ; `ONLY=05,11` pour quelques vues).
