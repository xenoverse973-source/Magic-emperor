# Licences des ressources du corps de référence (`homme.glb`)

Toutes les ressources utilisées sont **CC0 1.0** (domaine public). Aucune ressource
NC / ND, aucun service payant. Le fichier `homme.glb` ne contient que des données
(maillage, poids, morphs, textures) dérivées de ces ressources CC0 et du travail du
projet (scripts de tools/personnages/) : il est utilisable commercialement sans
attribution.

## 1. MPFB 2 (MakeHuman pour Blender) : maillage de base, cibles, squelette, poids, pose

- Source : https://github.com/makehumancommunity/mpfb2 (copie locale /home/claude/work/mpfb2,
  installée comme extension Blender).
- Utilisé : maillage de base hm08, cibles « macro » (sexe, âge, muscle, poids, taille,
  proportions, origine asiatique) et de détail (torso-vshape, torso-scale-depth,
  measure-upperarm-length, hand-scale, hand-fingers-distance), squelette
  « game_engine » et ses poids, pose `game_engine_fk/t-pose.json`.
- Licence (LICENSE.md du dépôt, section « C. The license for the bundled assets ») :
  > « The assets are defined as any data contributing to the output from MPFB. This
  > includes: The base mesh and proxies, Targets and modifiers, Textures, … Rigs, poses
  > and expressions, JSON data with mesh information »
  > et (section D) : « As the assets have been released under CC0, there is no
  > limitation on what you can do with this combined output. »
- Texte complet : LICENSE.ASSETS.md du dépôt (Creative Commons CC0 1.0 Universal).
- Le code de MPFB (GPLv3) n'est pas distribué : il sert seulement d'outil.

## 2. Ressources « système » MakeHuman : peau, yeux, sourcils, cils

| Ressource | Fichier(s) dans tools/personnages/sources/ | Utilisation |
|---|---|---|
| Peau « young_asian_male » | `young_lightskinned_male_diffuse3.png`, `young_asian_male.json` | texture de peau (agrandie à 2048 px par `peau.py`) |
| Yeux « HighPolyEyes », iris « brown » | `HighPolyEyes.json`, `brown_eye.png` | globes oculaires (cornée retirée) |
| Sourcils « eyebrow009 » | `eyebrow009.json`, `eyebrow009.png` | sourcils (teinte foncée) |
| Cils « eyelashes02 » | `eyelashes02.json`, `eyelashes02.png` | cils |

- Ce sont des ressources système de MakeHuman (le pack « MakeHuman system assets »).
  Licence : CC0. Dépôt officiel MakeHuman, https://github.com/makehumancommunity/makehuman ,
  LICENSE.md, section « C. The license for the bundled assets » :
  > « The assets are defined as any data contributing to the graphical output of
  > MakeHuman. This includes: The base mesh and proxies, Targets and modifiers,
  > Textures, Clothes (any MHCLO-based asset), Poses and expressions. These assets have
  > been released under CC0 1.0 Universal. »
- Page des packs (https://static.makehumancommunity.org/assets/assetpacks.html) :
  « System assets and materials for system assets, shared under CC0 » ; la page du pack
  (assetpacks/makehuman_system_assets.html) liste ses ressources (par ex. eyebrow001 à
  eyebrow012) avec, pour chacune, la licence « CC0 ».
- Confirmation indépendante : le projet https://github.com/kblood/CharacterCreator
  (blender/tools/fetch_mh_assets.py) relève que chaque ressource du pack est déclarée
  CC0 dans `packs/makehuman_system_assets.json` et dans l'en-tête de chaque
  .mhclo/.mhmat (« explicitly released as CC0 in september 2020 »).
- La texture de peau porte elle-même la marque « PUBLICDOMAIN MAKEHUMAN.ORG ».
- **Provenance de la copie** : le terminal n'atteint que GitHub et les registres de
  paquets ; le serveur du pack (files.makehumancommunity.org) est bloqué et le dépôt
  `makehumancommunity/makehuman-assets` n'est plus public. Les fichiers viennent du
  paquet npm **`makehuman-data` 0.0.2** (https://www.npmjs.com/package/makehuman-data,
  auteur wassname, 2017) : simple conversion en JSON (format three.js) et en PNG 512 px
  des ressources système MakeHuman 1.1. Point d'attention honnête : ce paquet et les
  en-têtes de ses fichiers (datant de 2016) mentionnent encore l'ancienne licence
  « AGPL3 » de MakeHuman ; l'équipe MakeHuman a depuis déclaré ces mêmes ressources
  CC0 (en-têtes « explicitly released as CC0 in september 2020 » du pack actuel, et
  LICENSE.md ci-dessus). La conversion du paquet est mécanique (aucun apport créatif).
  Pour lever tout doute, on peut remplacer ces copies par celles du pack officiel
  `makehuman_system_assets_cc0.zip` (mêmes noms, mêmes UV) dès qu'il est accessible.

## 3. Textures de masques MPFB

Non utilisées dans le GLB (seulement présentes dans MPFB).

## 4. Travail du projet

- Scripts `tools/personnages/corps_reference.py`, `peau.py`, `mesures_bras_baisses.py` :
  code du projet.
- Sous-vêtement : faces du corps lui-même (matériau uni sombre), aucune ressource externe.
- Matériaux : couleurs et réglages définis dans le script.
