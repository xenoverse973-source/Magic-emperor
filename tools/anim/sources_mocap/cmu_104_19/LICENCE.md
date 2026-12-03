# Source de la marche : CMU Graphics Lab Motion Capture Database, essai 104_19

- **Fichier** : `104_19.bvh` (sujet 104, essai 19, « CasualWalk » : marche décontractée,
  en ligne droite, sol plat ; capture Vicon 120 images/s).
- **Base d'origine** : Carnegie Mellon University Graphics Lab Motion Capture Database —
  http://mocap.cs.cmu.edu/
- **Conversion BVH utilisée** : conversion de Bruce Hahne (cgspeed), miroir GitHub
  https://github.com/sfd158/cmu-mocap — fichier
  https://raw.githubusercontent.com/sfd158/cmu-mocap/master/data/104/104_19.bvh
  (téléchargé le 3 décembre 2026, non modifié).
- **Index des mouvements** : https://raw.githubusercontent.com/sfd158/cmu-mocap/master/cmu-mocap-index-text.txt

## Licence (extraits exacts)

Page d'accueil de la base (http://mocap.cs.cmu.edu/, consultée le 3 décembre 2026) :

> This dataset of motions is free for all uses.
>
> This data is free for use in research projects. You may include this data in
> commercially-sold products, but you may not resell this data directly, even in
> converted form.

FAQ de la base (http://mocap.cs.cmu.edu/faqs.php) :

> The motion capture data may be copied, modified, or redistributed without permission.

Fichier READMEFIRST.txt de la conversion BVH (https://raw.githubusercontent.com/sfd158/cmu-mocap/master/READMEFIRST.txt), section « USAGE RIGHTS » :

> CMU places no restrictions on the use of the original dataset, and I
> (Bruce) place no additional restrictions on the use of this particular
> BVH conversion.

## Ce que cela permet pour Magic Emperor

- Usage commercial : oui (la donnée peut être incluse dans un produit vendu, ici le jeu).
- Modification : oui (reciblage, découpe, bouclage, verrouillage des pieds).
- Seule interdiction : revendre la donnée elle-même (par exemple vendre un pack d'animations
  tiré de cette base). Le jeu n'est pas concerné.
- Remerciement demandé (facultatif, pour les publications) : « The data used in this project
  was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF
  EIA-0196217. » — à mettre dans les crédits du jeu.

## Utilisation dans le projet

`tools/anim/bvh_vers_glb.py` découpe un cycle (images 365 à 512), le recible sur notre
squelette et écrit `tools/anim/clips/walk.glb`, importé par
`HEADLESS=1 CLIPS=walk tools/run_test.sh import_anims` vers `assets/animations/walk.res`.

Commande exacte :

    python3 tools/anim/bvh_vers_glb.py tools/anim/sources_mocap/cmu_104_19/104_19.bvh \
        tools/anim/clips/walk.glb --debut 360 --fin 504

## Autres clips du même sujet (repérés, non intégrés)

Même miroir, dossier `data/104/` :
- course : `104_37.bvh` (« RunThrough », 3,6 m/s, 1,26 s) et `104_48.bvh` (4,0 m/s, 1,0 s) :
  environ un cycle et demi chacun (volume de capture court) ; petite foulée : `104_04.bvh`
  (« JogThrough » ; `104_01.bvh` contient des images aberrantes, à écarter) ;
- attente debout : début de `104_19.bvh` lui-même (images 1 à ~80, environ 0,7 s debout
  immobile avant le départ ; l'image 0 est une pose de référence, pas une pose réelle).
  Autres sujets : `077/77_02.bvh` (« standing »), `111/111_28.bvh`, `113/113_21.bvh`
  (« Standing still »).
