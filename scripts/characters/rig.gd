extends RefCounted
## SQUELETTE COMMUN à tous les personnages.
##
## Base : les 56 os du profil humanoïde standard de Godot (SkeletonProfileHumanoid),
## mis à l'échelle d'un adulte de ~1,78 m. Grâce à ce profil, n'importe quelle
## animation de capture de mouvement (Mixamo, bibliothèques mocap, Higgsfield…)
## et n'importe quel modèle humanoïde importé (glTF/FBX, option « Retarget » de
## l'import Godot) se branchent automatiquement sur ce squelette.
##
## Extensions (≈ 90 os de plus) pour un jeu immersif :
##   - os de torsion (bras, avant-bras, cuisses, jambes) pour des déformations propres ;
##   - visage complet : sourcils, paupières, joues, nez, lèvres, coins de bouche, langue ;
##   - chaînes de cheveux : frange, mèches latérales, mèches arrière, mèche du dessus ;
##   - chaînes de vêtements : pans de robe (avant, arrière, côtés), manches, ceinture,
##     cape/capelet dans le dos, foulard ;
##   - points d'attache : mains (armes), dos (épée/fourreau), hanches.
## Points de démembrement : voir CUTS.

const SCALE := 1.25

## Hauteur des vertèbres (m, repère personnage). Le profil Godot les place trop
## bas (haut du buste à 1,31 m, base du cou à 1,44 m) : une flexion du haut du dos
## pliait alors tout le buste au milieu de la poitrine (dos voûté, épaules en
## avant). On les cale sur les proportions des squelettes de capture
## (Meshy / Mixamo) : la flexion se fait à la base du cou, comme chez l'humain.
const SPINE_Y := {"Spine": 1.12, "Chest": 1.26, "UpperChest": 1.39, "Neck": 1.47}

## [nom, parent, position globale (avant échelle), direction de l'os (Y local)]
## Les positions sont exprimées dans le repère « profil » (y = 0 aux pieds, face +Z).
static func extensions(g: Dictionary) -> Array:
	var head: Vector3 = g["Head"]
	var eye_y: float = g["LeftEye"].y
	var hips: Vector3 = g["Hips"]
	var uchest: Vector3 = g["UpperChest"]
	var neck: Vector3 = g["Neck"]
	var ext := []
	# Torsions (au milieu des segments).
	for side in ["Left", "Right"]:
		for seg in [["UpperArm", "LowerArm"], ["LowerArm", "Hand"], ["UpperLeg", "LowerLeg"], ["LowerLeg", "Foot"]]:
			var a: Vector3 = g[side + seg[0]]
			var b: Vector3 = g[side + seg[1]]
			ext.append([side + seg[0] + "Twist", side + seg[0], (a + b) * 0.5, (b - a).normalized()])
	# Visage.
	var fwd := Vector3(0, 0, 1)
	for s in [["Left", 1.0], ["Right", -1.0]]:
		var sx: float = s[1]
		var side: String = s[0]
		var eye: Vector3 = g[side + "Eye"]
		ext.append([side + "BrowInner", "Head", Vector3(sx * 0.03, eye_y + 0.032, 0.10), fwd])
		ext.append([side + "BrowOuter", "Head", Vector3(sx * 0.075, eye_y + 0.030, 0.088), fwd])
		ext.append([side + "UpperLid", "Head", eye + Vector3(0, 0.012, 0.098), fwd])
		ext.append([side + "LowerLid", "Head", eye + Vector3(0, -0.012, 0.098), fwd])
		ext.append([side + "Cheek", "Head", Vector3(sx * 0.065, eye_y - 0.045, 0.085), fwd])
		ext.append([side + "LipCorner", "Jaw", Vector3(sx * 0.025, eye_y - 0.088, 0.098), fwd])
	ext.append(["Nose", "Head", Vector3(0, eye_y - 0.03, 0.115), fwd])
	ext.append(["UpperLip", "Head", Vector3(0, eye_y - 0.075, 0.105), fwd])
	ext.append(["LowerLip", "Jaw", Vector3(0, eye_y - 0.095, 0.10), fwd])
	ext.append(["Tongue1", "Jaw", Vector3(0, eye_y - 0.085, 0.06), fwd])
	ext.append(["Tongue2", "Tongue1", Vector3(0, eye_y - 0.085, 0.08), fwd])
	# Cheveux (chaînes).
	_chain(ext, "HairBack", "Head", head + Vector3(0, 0.12, -0.085), Vector3(0, -0.9, -0.4), 5, 0.06)
	_chain(ext, "HairSideL", "Head", head + Vector3(0.08, 0.10, 0.03), Vector3(0.1, -1, 0.05), 3, 0.05)
	_chain(ext, "HairSideR", "Head", head + Vector3(-0.08, 0.10, 0.03), Vector3(-0.1, -1, 0.05), 3, 0.05)
	_chain(ext, "HairFront", "Head", head + Vector3(0, 0.235, 0.085), Vector3(0, -0.9, 0.35), 3, 0.03)
	_chain(ext, "HairTop", "Head", head + Vector3(0, 0.205, 0.0), Vector3(0, 0.8, 0.6), 2, 0.035)
	# Vêtements (chaînes).
	_chain(ext, "SkirtFront", "Hips", hips + Vector3(0, -0.04, 0.10), Vector3(0, -1, 0.12), 4, 0.13)
	_chain(ext, "SkirtBack", "Hips", hips + Vector3(0, -0.04, -0.10), Vector3(0, -1, -0.12), 4, 0.13)
	_chain(ext, "SkirtLeft", "Hips", hips + Vector3(0.12, -0.04, 0), Vector3(0.12, -1, 0), 4, 0.13)
	_chain(ext, "SkirtRight", "Hips", hips + Vector3(-0.12, -0.04, 0), Vector3(-0.12, -1, 0), 4, 0.13)
	_chain(ext, "Sash", "Hips", hips + Vector3(0.06, 0.03, 0.10), Vector3(0.05, -1, 0.1), 4, 0.07)
	_chain(ext, "Cape", "UpperChest", uchest + Vector3(0, 0.07, -0.10), Vector3(0, -1, -0.15), 5, 0.12)
	_chain(ext, "Scarf", "Neck", neck + Vector3(0.03, 0.02, 0.07), Vector3(0.05, -1, 0.25), 3, 0.06)
	for side in ["Left", "Right"]:
		var la: Vector3 = g[side + "LowerArm"]
		var hd: Vector3 = g[side + "Hand"]
		_chain(ext, "Sleeve" + side, side + "LowerArm", la.lerp(hd, 0.35) + Vector3(0, -0.02, 0), Vector3(0, -1, 0), 3, 0.05)
	# Points d'attache.
	ext.append(["LeftHandSocket", "LeftHand", g["LeftHand"] + Vector3(0.05, 0, 0.02), Vector3(1, 0, 0)])
	ext.append(["RightHandSocket", "RightHand", g["RightHand"] + Vector3(-0.05, 0, 0.02), Vector3(-1, 0, 0)])
	ext.append(["BackSocket", "UpperChest", uchest + Vector3(0, 0.0, -0.14), Vector3(0, 1, 0)])
	ext.append(["HipSocketL", "Hips", hips + Vector3(0.15, 0.0, 0.03), Vector3(0, -1, 0)])
	return ext

static func _chain(ext: Array, base: String, parent: String, start: Vector3, dir: Vector3, count: int, seg: float) -> void:
	var d := dir.normalized()
	var p := parent
	for i in count:
		var nm := "%s_%d" % [base, i + 1]
		ext.append([nm, p, start + d * seg * i, d])
		p = nm

## Chaînes animées par ressorts (cheveux, vêtements).
const CHAINS := ["HairBack", "HairSideL", "HairSideR", "HairFront", "HairTop", "SkirtFront", "SkirtBack",
	"SkirtLeft", "SkirtRight", "Sash", "Cape", "Scarf", "SleeveLeft", "SleeveRight"]

## Points de démembrement : nom -> os racine du morceau détaché.
const CUTS := {
	"tete": "Head",
	"bras_gauche": "LeftUpperArm", "avant_bras_gauche": "LeftLowerArm", "main_gauche": "LeftHand",
	"bras_droit": "RightUpperArm", "avant_bras_droit": "RightLowerArm", "main_droite": "RightHand",
	"cuisse_gauche": "LeftUpperLeg", "jambe_gauche": "LeftLowerLeg", "pied_gauche": "LeftFoot",
	"cuisse_droite": "RightUpperLeg", "jambe_droite": "RightLowerLeg", "pied_droit": "RightFoot",
}

static func _basis_from_y(y: Vector3) -> Basis:
	var up := y.normalized()
	var ref := Vector3(0, 0, 1) if absf(up.z) < 0.9 else Vector3(1, 0, 0)
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	return Basis(x, up, z)

## Construit le Skeleton3D complet.
static func build() -> Skeleton3D:
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	var prof := SkeletonProfileHumanoid.new()
	var global := {}      # nom -> Transform3D global (repère personnage)
	for i in prof.bone_size:
		var nm := prof.get_bone_name(i)
		var parent := prof.get_bone_parent(i)
		var local: Transform3D = prof.get_reference_pose(i)
		local.origin *= SCALE
		sk.add_bone(nm)
		var gt := local
		if parent != &"":
			sk.set_bone_parent(i, sk.find_bone(parent))
			gt = global[String(parent)] * local
		global[nm] = gt
	# Vertèbres replacées ; les autres os gardent leur position (repos recalculés).
	for nm in SPINE_Y:
		global[nm].origin.y = SPINE_Y[nm]
	for i in prof.bone_size:
		var nm := prof.get_bone_name(i)
		var parent := prof.get_bone_parent(i)
		var gt: Transform3D = global[nm]
		sk.set_bone_rest(i, gt if parent == &"" else global[String(parent)].affine_inverse() * gt)
	var gpos := {}
	for nm in global:
		gpos[nm] = global[nm].origin
	for e in extensions(gpos):
		var nm: String = e[0]
		var parent: String = e[1]
		var gt := Transform3D(_basis_from_y(e[3]), e[2])
		var idx := sk.get_bone_count()
		sk.add_bone(nm)
		sk.set_bone_parent(idx, sk.find_bone(parent))
		var local: Transform3D = global[parent].affine_inverse() * gt
		sk.set_bone_rest(idx, local)
		global[nm] = gt
	sk.reset_bone_poses()
	return sk
