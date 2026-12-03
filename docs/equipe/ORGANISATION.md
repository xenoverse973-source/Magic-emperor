# Organisation de l'équipe Magic Emperor

**Directeur :** Ludovick. Il donne les objectifs et valide les livrables.
**Assistant (coordination) :** Claude. Il transforme les objectifs en missions,
les confie aux équipes, vérifie chaque livrable et rend compte au directeur.
Le suivi des tâches est tenu dans le tableau « Magic Emperor — Suivi des équipes ».

## Pôles

| Pôle | Périmètre |
|---|---|
| Animation | marche, course, attente, transitions, combats, reciblage des clips |
| Personnages | squelette commun, rig des modèles, corps de référence, PNJ, équipement |
| Monde | ville, bâtiments, forêt, montagnes, terrain, placement |
| Rendu | moteur de rendu, matériaux, lumière, météo, eau |
| Interface | minicarte, menus, paramètres, touches |
| Qualité | tests, mesures, vidéos de contrôle (transversal) |

## Règles communes à toutes les équipes (non négociables)

1. **Aucune dépense de crédits** (Higgsfield ou autre service payant). Seul le
   directeur décide, après un devis.
2. **Tâche complète ou rien.** Une mission n'est rendue que lorsque son critère
   de « terminé » est atteint et prouvé (test qui passe, mesure, capture, vidéo).
   Si c'est impossible, l'équipe le dit clairement, avec la raison et ce qu'il
   faudrait : jamais de livrable partiel présenté comme fini.
3. **Pas de régression.** Avant de rendre : `HEADLESS=1 tools/run_test.sh` pour
   `locomotion_check`, `retarget_check`, `skeleton_check`, `rig_rest_check`,
   `city_route` (et les tests du pôle). Tous à 0 échec.
4. **Périmètre strict.** On ne modifie que ce que la mission demande. Pas de
   refonte au passage.
5. **Traçabilité.** Chaque changement est commité (message en français, qui dit
   quoi et pourquoi). Le rapport liste les fichiers modifiés et les preuves.
6. **Licences.** Toute ressource externe (modèle, animation, texture) doit être
   utilisable commercialement (CC0, CC-BY, domaine public, licence explicite).
   Pas de licence « non commerciale » (NC) ni « pas de modification » (ND).
   La preuve de licence (lien + extrait) figure dans le rapport.
7. **Langue.** Code commenté, commits et rapports en français.

## Outils du projet

- Godot : `/home/claude/godot/godot` (4.7). Tests : `tools/run_test.sh <scénario>`
  (rendu, écran virtuel) ou `HEADLESS=1 tools/run_test.sh <scénario>` (sans rendu).
  Scénarios : `tests/scenarios/*.gd`, captures dans `tests/output/<scénario>/`.
- Blender en Python : `python3 -c "import bpy"` (bpy 5.3).
- Réseau : seuls GitHub et les registres de paquets (pip, npm) sont joignables
  depuis le terminal. La recherche web passe par les outils WebSearch / WebFetch.
