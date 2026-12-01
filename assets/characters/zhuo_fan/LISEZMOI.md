# Emplacement du modèle de Zhuo Fan

Déposer ici `zhuo_fan.glb` (ou .fbx converti), puis dans Godot :
1. Sélectionner le fichier > onglet **Import** > ouvrir les réglages avancés.
2. Skeleton3D > **Retarget** > Bone Map : profil **SkeletonProfileHumanoid**, vérifier l'association des os.
3. Cocher **Rest Fixer > Overwrite Axis**, puis **Réimporter**.

Le personnage du joueur (`character_id = "zhuo_fan"`) utilisera alors automatiquement ce modèle,
avec les animations du squelette commun, les ressorts (si ses os de cheveux/vêtements suivent les
noms des chaînes de `scripts/characters/rig.gd` : HairBack_1…5, Cape_1…5, SkirtFront_1…4, etc.)
et le démembrement (si le modèle est découpé par membre).
