# Corps de référence masculin (`homme.glb`)

Personnage du registre : `"corps_homme"` (scripts/characters/registry.gd). Ce n'est
**pas** Zhuo Fan : c'est le corps nu de référence sur lequel viendront les tenues,
armes et accessoires interchangeables.

- Homme asiatique, ~25 ans, **1,78 m**, silhouette athlétique fine.
- Généré par `tools/personnages/corps_reference.py` (MPFB 2 / MakeHuman, CC0) ;
  peau préparée par `tools/personnages/peau.py`. Le résultat est reproductible
  (deux constructions donnent un fichier identique à l'octet).
- Mesures : `tools/personnages/mesures_homme.json` (+ `mesures_bras_baisses.py`).
- Licences : voir `LICENCES.md`.

Reconstruire :

    python3 tools/personnages/peau.py
    python3 tools/personnages/corps_reference.py
    # puis réimporter dans Godot (ouverture de l'éditeur ou --import)

## Squelette

Les **135 os du squelette commun** (tools/anim/rig.json), mêmes noms et **mêmes
orientations de repos** (test `rig_rest_check` : écart 0,0°). Les positions des
articulations sont celles du squelette MPFB « game_engine » ajusté à ce corps :

- bras, avant-bras, mains, doigts, pouces, cuisses et jambes du maillage sont d'abord
  tournés (avec les poids MPFB) jusqu'aux directions exactes du squelette commun, pour
  que chaque articulation soit dans l'axe de son os ;
- colonne : Spine, Chest, UpperChest placés aux mêmes proportions que dans le squelette
  commun entre le bassin et la base du cou (flexion du haut du dos à la base du cou) ;
- yeux au centre des globes MPFB, mâchoire sur l'articulation MPFB ;
- os du visage, chaînes (Hair, Skirt, Sash, Cape, Scarf, Sleeve) et points d'attache :
  même décalage que dans le squelette commun par rapport à leur parent.

## Poids

Poids **repris de MPFB** (squelette game_engine, doigts compris), renommés vers nos os :

| MPFB | squelette commun |
|---|---|
| pelvis, spine_01..03 | Hips, Spine, Chest, UpperChest (répartis par hauteur, fondus de ±5 cm) |
| neck_01, head | Neck, Head |
| clavicle / upperarm / hand | Shoulder / UpperArm / Hand |
| lowerarm | LowerArm + LowerArmTwist (de 0 au coude à 1 au poignet : torsion du poignet répartie) |
| thumb_01..03, index/middle/ring/pinky_01..03 | Thumb Metacarpal/Proximal/Distal, Index/Middle/Ring/Little Proximal/Intermediate/Distal |
| thigh, calf, foot, ball | UpperLeg, LowerLeg, Foot, Toes |

Autour des épaules, les poids sont lissés (rayon 15 cm) pour arrondir l'épaule bras
baissés. Yeux, sourcils et cils : 100 % Head. **Aucun poids** sur les os du visage,
des chaînes et sur UpperArmTwist / UpperLegTwist / LowerLegTwist (non animés).
Au plus 4 influences par sommet (glTF).

## Zones pour l'équipement

Un seul maillage (normales continues aux limites), une **surface par zone**, repérée
par le nom de son matériau :

| matériau | zone |
|---|---|
| `peau_tete` | tête et cou (le cou reste visible sous un col) |
| `peau_torse` | buste, dos, clavicules, ventre au-dessus de la ceinture |
| `peau_bras` | bras et avant-bras |
| `peau_mains` | mains et doigts |
| `sous_vetement` | short sombre (bassin) : de la ceinture (8,5 cm au-dessus des hanches) à l'ourlet (8,5 cm sous l'entrejambe) |
| `peau_jambes` | cuisses (sous le short) et jambes |
| `peau_pieds` | pieds (sous la cheville) |
| `yeux`, `sourcils`, `cils` | visage (proxys MakeHuman) |

Les limites ceinture et ourlet du short sont des découpes horizontales nettes du
maillage. Les autres limites suivent l'os dominant de chaque face.

Masquer une zone sous un vêtement (exemple) :

    for mi in personnage.find_children("*", "MeshInstance3D", true, false):
        for i in mi.mesh.get_surface_count():
            var m := mi.mesh.surface_get_material(i)
            if m and m.resource_name in ["peau_torse", "peau_bras"]:
                mi.set_surface_override_material(i, MASQUE)   # matériau invisible

(`MASQUE` : StandardMaterial3D transparent d'alpha 0, ou mieux, découper la surface
au chargement si l'on veut gagner les sommets.)

## Morphs de corpulence

Cibles de morph glTF (formes de mélange Godot), **à 0 par défaut** :
`plus_mince` (poids 0,15, muscle 0,55), `plus_muscle` (muscle 1,0), `plus_lourd`
(poids 0,85). Elles déplacent le maillage (yeux, sourcils et cils suivent) mais pas les
articulations : rester entre 0 et 1.

## Limites connues

- **Pas de cheveux** : crâne nu (cheveux traités à part).
- **Peau 512 px d'origine** (agrandie en 2048) : seule copie de la peau CC0 MakeHuman
  joignable depuis le terminal ; pas de carte normale ni de pores. À remplacer par la
  version pleine résolution du pack MakeHuman (même UV) dès qu'elle est disponible.
- Épaules bras baissés : léger angle au sommet de l'épaule (limite du skinning
  linéaire, atténuée par le lissage des poids).
