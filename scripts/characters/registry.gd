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
	# PNJ pilote (Higgsfield : image 1,75 cr. + modèle 3D 38 cr.), squelette commun
	# posé par tools/anim/rig_npc.py. Variantes : voir npc_look.gd.
	"garde": {
		"nom": "Garde de la ville",
		"modele": "res://assets/characters/garde/garde.glb",
		"taille": 1.90,
		"variantes": [
			{},                                                          # garde impérial (rouge et bleu nuit)
			{"accent": [0.36, 0.75, 0.85], "tenue": [0.08, 1.3, 1.1]},   # garde du clan : vert, tenue brun sombre
			{"accent": [0.11, 1.05, 1.35], "tenue": [-1.0, 0.15, 0.85]}, # garde du palais : ocre doré, tenue anthracite
		],
	},
	# Corps de référence masculin (P2) : MPFB 2 / MakeHuman (CC0), squelette commun,
	# poids MPFB, zones d'équipement par matériau. Voir assets/characters/corps_reference/LISEZMOI.md.
	"corps_homme": {
		"nom": "Corps de référence (homme)",
		"modele": "res://assets/characters/corps_reference/homme.glb",
		"taille": 1.78,
	},
}

static func get_def(id: String) -> Dictionary:
	return CHARACTERS.get(id, CHARACTERS["heros_provisoire"])
