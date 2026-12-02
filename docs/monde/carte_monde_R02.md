# Carte du monde R02 : Empire de Tianyu (référence de conception)

Image : `carte_monde_R02.png` (réalisée avec ChatGPT, 2 déc. 2026).
Référence pour le développement du monde, **pas** un plan à reproduire tel quel
pour l'instant. Les positions ci-dessous sont lues sur l'image : elles sont
approximatives (± 2-3 km).

## Données générales
- Monde ouvert de 100 km × 100 km (10 000 km²), sans chargement.
- Trajet entre grandes villes : 10 à 20 min. Traversée ouest-est : plusieurs jours.
- Dangers mixtes : fixes, progressifs, présents dès le début.
- Ville de départ : **Windgaze City** (la ville du prototype actuel).
- **Forêt de départ** (~2 km), à 200 m au sud / sud-ouest de Windgaze : zone
  d'introduction et premiers événements (réveil de Zhuo Fan). C'est la forêt du
  prototype (`scripts/world/forest_layout.gd`).

## Correspondance avec les coordonnées du jeu
Carte : x = km depuis le bord ouest, y = km depuis le bord sud (nord en haut).
Jeu (Godot) : Windgaze au centre (0, 0), +X = est, +Z = sud, en mètres.

Windgaze ≈ (45, 42) km sur la carte, donc :
- `x_jeu = (x_carte − 45) × 1000`
- `z_jeu = (42 − y_carte) × 1000`
- Bornes du monde complet : x de −45 000 à +55 000, z de −58 000 à +42 000.

## Lieux (position sur la carte, en km)
| Lieu | Type | Position (x, y) | Note |
|---|---|---|---|
| Windgaze City | grande ville (départ) | (45, 42) | prototype actuel |
| Forêt de départ | forêt (~2 km) | (44, 38) | prototype actuel |
| Cité de Qinghe | ville importante | (25, 47) | 18 km (10-15 min) |
| Cité de Hanbei | ville importante | (18, 78) | |
| Cité de Longyin | ville, littoral sud | (45, 6) | 40 km (15-20 min) |
| Secte de Mingyue | secte | (62, 29) | 22 km (12-18 min) |
| Secte Feiyun | secte | (83, 73) | |
| Monts Célestes de Tianyu | chaîne centrale, sectes, cascades | (50, 70) | 40-50 km (15-20 min) |
| Terres Spirituelles du Nord | énergie spirituelle, formations | (50, 85) | |
| Chaîne du Givre | montagnes enneigées, sectes de glace | (15, 90) | |
| Îles Célestes de Xuanming | îles flottantes | (70, 95) | accès avancé |
| Domaine de Lianhua | îles flottantes | (85, 82) | |
| Marais de Lian | marais, plantes spirituelles | (16, 62) | |
| Falaises de l'Ouest | falaises, grottes, passages secrets | (10, 50) | |
| Plaines de Yun | plaines agricoles, routes commerciales | (70, 47) | |
| Désert de Juhuo | désert, ruines | (88, 60) | |
| Canyon de Yanchi | canyon | (85, 37) | |
| Misty Forest (Forêt Brumeuse) | forêt | (33, 30) | |
| Monts du Dragon | montagnes | (15, 25) | |
| Lac Tianmu | grand lac | (45, 22) | ~20 km au sud de Windgaze |
| Blackwind Mountain | montagne volcanique, dangereuse | (83, 24) | 35-45 km (15-20 min) |
| Forêt de Ming | forêt | (35, 15) | |
| Archipel de Qinglan | archipel, côte sud-ouest | (15, 8) | |
| Côte de Nan | côte, ports, archipel | (83, 10) | |

## Biomes prévus
Forêt tempérée, forêt ancienne, bambouseraie, plaine/steppe, terres agricoles,
marécage, canyon/falaise, montagne, région enneigée, désert, littoral, îles flottantes.

## Principes de conception (repris de la carte)
- Lieux canoniques du récit prioritaires, complétés par des lieux inventés cohérents.
- Géographie naturelle et cohérente : bassins versants, reliefs, climats.
- Régions variées, territoires sauvages et grandes zones d'exploration.
- Réseaux de grottes, ruines et passages secrets reliés entre eux.
- Îles flottantes réparties dans plusieurs régions.

## Points techniques pour plus tard
- Le terrain actuel est une grille unique de 3,4 × 3,6 km générée au lancement.
  Pour 100 km, il faudra un terrain par morceaux chargé autour du joueur, avec
  plusieurs niveaux de détail.
- À 50 km de l'origine, la précision des float 32 bits tombe à quelques mm.
  Il faudra une origine flottante (recentrer le monde sur le joueur) ou une
  compilation de Godot en double précision.
- Les temps de trajet indiqués (18 km en 10-15 min, soit ~80 km/h) supposent
  des déplacements rapides : techniques de cultivation, montures, vol.
