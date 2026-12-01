extends RefCounted
## Registre des personnages : chaque entrée peut pointer vers un modèle importé.
## Si le fichier du modèle n'existe pas encore, le personnage utilise le corps
## provisoire avec les couleurs indiquées ici.
##
## Pour brancher un modèle (ex. Zhuo Fan) :
##   1. Déposer le fichier .glb/.fbx dans le dossier indiqué par "modele".
##   2. Dans Godot : sélectionner le fichier > onglet Import > Skeleton3D >
##      Retarget > Bone Map : choisir le profil « SkeletonProfileHumanoid »,
##      vérifier l'association des os, cocher « Rest Fixer » (Overwrite Axis),
##      puis « Réimporter ». Les os prennent alors les noms du squelette commun.
##   3. Les animations, ressorts et démembrement fonctionnent automatiquement.
##      Les os des cheveux et vêtements du modèle doivent suivre les noms des
##      chaînes de rig.gd (ex. HairBack_1…5, Cape_1…5) pour bénéficier des ressorts.

const CHARACTERS := {
	"heros_provisoire": {
		"nom": "Héros (corps provisoire)",
		"modele": "",
	},
	"zhuo_fan": {
		"nom": "Zhuo Fan",
		"modele": "res://assets/characters/zhuo_fan/zhuo_fan.glb",
		"taille": 1.78,
		"note": "Modèle à fournir. En attendant : corps provisoire générique.",
	},
}

static func get_def(id: String) -> Dictionary:
	return CHARACTERS.get(id, CHARACTERS["heros_provisoire"])
