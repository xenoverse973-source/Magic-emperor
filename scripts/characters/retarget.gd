extends RefCounted
## Reciblage d'animations : lit un fichier GLB animé (Higgsfield/Meshy, Mixamo…)
## et recopie le MOUVEMENT sur le squelette commun du jeu (rig.gd).
##
## Principe : pour chaque os, on mesure de combien il a tourné par rapport à sa
## pose de repos, dans le repère du personnage, puis on applique la même
## rotation à l'os correspondant de notre squelette. Les axes locaux des deux
## squelettes peuvent être différents : seule la rotation « vue du monde » est
## transférée. Les poses de repos peuvent aussi différer (source en A, bras à
## demi baissés ; cible en T) : chaque os est d'abord aligné sur la direction de
## repos de la source (rest_align), sinon les bras resteraient levés de ~45°. Le bassin reçoit aussi son déplacement vertical,
## remis à l'échelle de la taille de notre personnage.

const Rig := preload("res://scripts/characters/rig.gd")
const Poses := preload("res://scripts/characters/poses.gd")

## --- Finitions (les clips Meshy n'animent que 24 os) ------------------------------
## Doigts : repli par clip [main gauche, main droite] (0 = ouverte, 1 = poing).
const HAND_DEFAULT := [0.35, 0.35]
const HANDS := {
	"fist": [["light_1", "light_2", "light_3", "heavy_1", "heavy_2", "taunt", "run_attack", "kick_front",
		"combat_stance", "block_hit", "guard", "counter"], [0.95, 0.95]],
	"epee": [["sword_air", "sword_combo", "sword_counter", "sword_horizontal", "sword_idle", "sword_parry",
		"sword_thrust", "sword_vertical", "dagger"], [0.35, 0.85]],
	"deux_mains": [["forge", "perfect_parry", "sword_charged"], [0.85, 0.85]],
	"paumes": [["absorb_qi", "artifact", "blood_worm", "breakthrough", "charge_start", "charge_hold", "charge_release",
		"defense_technique", "demon_aura", "demon_technique", "heal", "palm_charge", "pressure_release", "puppet",
		"qi_blast", "remote_control", "soul_absorb", "spirit_flame", "push", "give", "receive", "follow_me"], [0.12, 0.12]],
}
## Tête : la bibliothèque Meshy garde la tête penchée (~20°) ; on retire ce biais,
## sauf là où le regard vers le bas fait partie du geste.
const HEAD_KEEP := ["pick_up", "campfire", "open_chest", "sleep", "wake_up", "death", "knock_down", "roll", "salute",
	"injured_idle", "sit_down", "sit_stand", "sit_idle", "forge", "charge_start", "charge_hold", "charge_release", "nod"]
## Clavicules : les clips Meshy les font pivoter jusqu'à ±80° (l'humain : ~15-20°),
## ce qui écrase ou tord l'épaule. On garde une fraction du mouvement, plafonnée ;
## la direction du bras (rotation absolue de l'humérus) reste exacte.
const CLAVICLE_GAIN := 0.35
const CLAVICLE_MAX := 0.30      # rad (~17°)
const HEAD_RESIDUAL := 0.09     # rad (~5°) : légère inclinaison naturelle conservée
const HEAD_MAX_FIX := 0.35      # rad (~20°)

static func hand_curl(clip_name: String) -> Array:
	for k in HANDS:
		if clip_name in HANDS[k][0]:
			return HANDS[k][1]
	return HAND_DEFAULT

static func _twist(q: Quaternion, axis: Vector3) -> Quaternion:
	var v := Vector3(q.x, q.y, q.z).project(axis)
	var t := Quaternion(v.x, v.y, v.z, q.w)
	return t.normalized() if t.length() > 0.000001 else Quaternion.IDENTITY

## Pente de la tête vers l'avant (rad) par rapport à la verticale (regard baissé > 0).
static func head_pitch(pose: Dictionary) -> float:
	if not pose.has("Head"):
		return 0.0
	var up: Vector3 = (pose["Head"] as Basis) * Vector3.UP
	return atan2(up.z, up.y)

## Applique les finitions à toutes les images d'un clip (poses absolues, repère personnage).
static func finish(poses: Array, clip_name: String, target: Skeleton3D, trest: Array) -> void:
	# 1. Tête redressée (biais moyen retiré, mouvement conservé).
	var fix := 0.0
	if clip_name != "" and not clip_name in HEAD_KEEP:
		var pitches := []
		for e in poses:
			pitches.append(head_pitch(e[1]))
		pitches.sort()
		var med: float = pitches[pitches.size() / 2] if pitches.size() > 0 else 0.0
		fix = clampf(med - HEAD_RESIDUAL, 0.0, HEAD_MAX_FIX)
	var curl := hand_curl(clip_name)
	var axis := {}
	for side in ["Left", "Right"]:
		var lo := target.find_bone(side + "LowerArm")
		var ha := target.find_bone(side + "Hand")
		axis[side] = (trest[ha].origin - trest[lo].origin).normalized() if lo >= 0 and ha >= 0 else Vector3.RIGHT
	for e in poses:
		var pose: Dictionary = e[1]
		if fix > 0.0:
			for pair in [["Neck", 0.4], ["Head", 1.0]]:
				if pose.has(pair[0]):
					pose[pair[0]] = Basis(Vector3.RIGHT, -fix * pair[1]) * pose[pair[0]]
		for i in 2:
			var side: String = ["Left", "Right"][i]
			if pose.has(side + "Shoulder"):
				var qc := (pose[side + "Shoulder"] as Basis).get_rotation_quaternion()
				qc = Quaternion.IDENTITY.slerp(qc, CLAVICLE_GAIN)
				var ang := qc.get_angle()
				if ang > CLAVICLE_MAX:
					qc = Quaternion.IDENTITY.slerp(qc, CLAVICLE_MAX / ang)
				pose[side + "Shoulder"] = Basis(qc)
			if not (pose.has(side + "Hand") and pose.has(side + "LowerArm")):
				continue
			# 2. Torsion du poignet répartie sur l'avant-bras (plus de poignet « vrillé »).
			var lower: Basis = pose[side + "LowerArm"]
			var rel := (lower.inverse() * (pose[side + "Hand"] as Basis)).get_rotation_quaternion()
			var tw := _twist(rel, axis[side])
			if target.find_bone(side + "LowerArmTwist") >= 0:
				pose[side + "LowerArmTwist"] = lower * Basis(Quaternion.IDENTITY.slerp(tw, 0.5))
			# 3. Doigts (absents des clips) : main naturelle, poing ou prise d'arme.
			if not pose.has(side + "IndexProximal"):
				Poses.fingers(pose, side, curl[i])

## Noms d'os courants (Meshy, Mixamo, Unreal, Blender…) -> profil humanoïde Godot.
const ALIASES := {
	"Hips": ["hips", "pelvis", "mixamorig:hips", "root_hips"],
	"Spine": ["spine", "spine01", "spine_01", "mixamorig:spine"],
	"Chest": ["chest", "spine1", "spine02", "spine_02", "mixamorig:spine1"],
	"UpperChest": ["upperchest", "spine2", "spine03", "spine_03", "mixamorig:spine2"],
	"Neck": ["neck", "neck01", "neck_01", "mixamorig:neck"],
	"Head": ["head", "mixamorig:head"],
	"LeftShoulder": ["leftshoulder", "shoulder_l", "clavicle_l", "l_clavicle", "mixamorig:leftshoulder"],
	"LeftUpperArm": ["leftupperarm", "leftarm", "upperarm_l", "l_upperarm", "mixamorig:leftarm"],
	"LeftLowerArm": ["leftlowerarm", "leftforearm", "lowerarm_l", "forearm_l", "l_forearm", "mixamorig:leftforearm"],
	"LeftHand": ["lefthand", "hand_l", "l_hand", "mixamorig:lefthand"],
	"RightShoulder": ["rightshoulder", "shoulder_r", "clavicle_r", "r_clavicle", "mixamorig:rightshoulder"],
	"RightUpperArm": ["rightupperarm", "rightarm", "upperarm_r", "r_upperarm", "mixamorig:rightarm"],
	"RightLowerArm": ["rightlowerarm", "rightforearm", "lowerarm_r", "forearm_r", "r_forearm", "mixamorig:rightforearm"],
	"RightHand": ["righthand", "hand_r", "r_hand", "mixamorig:righthand"],
	"LeftUpperLeg": ["leftupperleg", "leftupleg", "thigh_l", "l_thigh", "mixamorig:leftupleg"],
	"LeftLowerLeg": ["leftlowerleg", "leftleg", "calf_l", "shin_l", "l_calf", "mixamorig:leftleg"],
	"LeftFoot": ["leftfoot", "foot_l", "l_foot", "mixamorig:leftfoot"],
	"LeftToes": ["lefttoes", "lefttoebase", "toe_l", "ball_l", "mixamorig:lefttoebase"],
	"RightUpperLeg": ["rightupperleg", "rightupleg", "thigh_r", "r_thigh", "mixamorig:rightupleg"],
	"RightLowerLeg": ["rightlowerleg", "rightleg", "calf_r", "shin_r", "r_calf", "mixamorig:rightleg"],
	"RightFoot": ["rightfoot", "foot_r", "r_foot", "mixamorig:rightfoot"],
	"RightToes": ["righttoes", "righttoebase", "toe_r", "ball_r", "mixamorig:righttoebase"],
}
## Doigts : mêmes noms côté Mixamo / profil (Thumb, Index, Middle, Ring, Little).
const FINGERS := {"Thumb": ["thumb"], "Index": ["index"], "Middle": ["middle"], "Ring": ["ring"], "Little": ["pinky", "little"]}

static func _norm(s: String) -> String:
	var n := s.to_lower()
	for pre in ["mixamorig", "armature", "def"]:
		if n.begins_with(pre):
			n = n.substr(pre.length())
	for ch in [" ", ".", "-", "_", ":", "|"]:
		n = n.replace(ch, "")
	return n

## Associe chaque os du profil à un os de la source (dictionnaire profil -> index source).
static func map_bones(src: Skeleton3D) -> Dictionary:
	var by_name := {}
	for i in src.get_bone_count():
		by_name[_norm(src.get_bone_name(i))] = i
	var out := {}
	for target in ALIASES:
		var cands: Array = [_norm(target)] + ALIASES[target]
		for c in cands:
			c = _norm(c)
			if by_name.has(c):
				out[target] = by_name[c]
				break
	# Colonne : on suit la hiérarchie (Hips -> … -> Neck) plutôt que les noms, car
	# selon l'outil « Spine » désigne la vertèbre du bas (Mixamo) ou du haut (Meshy).
	if out.has("Hips") and out.has("Neck"):
		var chain := []
		var a := src.get_bone_parent(out["Neck"])
		while a >= 0 and a != out["Hips"]:
			chain.push_front(a)
			a = src.get_bone_parent(a)
		if a == out["Hips"] and chain.size() > 0:
			for t in ["Spine", "Chest", "UpperChest"]:
				out.erase(t)
			var names := ["Spine", "Chest", "UpperChest"]
			for k in mini(chain.size(), 3):
				# 1 os -> Spine ; 2 -> Spine, Chest ; 3+ -> les 3 premiers (le haut est porté par UpperChest)
				out[names[k]] = chain[k] if chain.size() <= 3 else chain[int(round(k * (chain.size() - 1) / 2.0))]
	# Doigts : LeftIndexProximal / LeftHandIndex1 / index_01_l…
	for side in ["Left", "Right"]:
		for f in FINGERS:
			var seg_names := ["Proximal", "Intermediate", "Distal"]
			for k in 3:
				var target: String = "%s%s%s" % [side, f, seg_names[k]]
				if by_name.has(_norm(target)):
					out[target] = by_name[_norm(target)]
					continue
				for alias in FINGERS[f]:
					var s1 := _norm("%shand%s%d" % [side, alias, k + 1])          # Mixamo
					var s2 := "%s_%02d_%s" % [alias, k + 1, side.substr(0, 1).to_lower()]  # Unreal
					for cand in [s1, _norm(s2)]:
						if by_name.has(cand):
							out[target] = by_name[cand]
	return out

## Os suivant dans la chaîne : sert à mesurer la direction de repos d'un os.
## Bras seulement : les poses de repos diffèrent vraiment (source en A, cible en T).
## Jambes et pieds : les deux repos sont « debout, jambe droite, pied à plat », mais
## les outils placent le genou devant la jambe et la cheville en hauteur ; aligner
## ces directions pliait nos genoux (~30°) et pointait nos pieds vers le bas (~56°).
## On ne transfère donc que le mouvement des jambes.
const CHILD := {
	"LeftShoulder": "LeftUpperArm", "LeftUpperArm": "LeftLowerArm", "LeftLowerArm": "LeftHand",
	"RightShoulder": "RightUpperArm", "RightUpperArm": "RightLowerArm", "RightLowerArm": "RightHand",
}

## Rotation (repère personnage) qui amène la direction de repos de l'os cible sur
## celle de l'os source. Identité si la chaîne n'est pas complète des deux côtés.
static func rest_align(nm: String, map: Dictionary, srest: Array, target: Skeleton3D, trest: Array, C: Basis) -> Basis:
	var child: String = CHILD.get(nm, "")
	if child == "" and nm.ends_with("Hand"):
		child = nm.replace("Hand", "MiddleProximal")
	if child == "" or not map.has(nm) or not map.has(child):
		return Basis.IDENTITY
	var ti := target.find_bone(nm)
	var tc := target.find_bone(child)
	if ti < 0 or tc < 0:
		return Basis.IDENTITY
	var sd: Vector3 = C * (srest[map[child]].origin - srest[map[nm]].origin)
	var td: Vector3 = trest[tc].origin - trest[ti].origin
	if sd.length() < 0.0001 or td.length() < 0.0001:
		return Basis.IDENTITY
	var q := Quaternion(td.normalized(), sd.normalized())
	return Basis(q)

static func _rest_globals(sk: Skeleton3D) -> Array:
	var g := []
	g.resize(sk.get_bone_count())
	for i in sk.get_bone_count():
		var p := sk.get_bone_parent(i)
		var r := sk.get_bone_rest(i)
		g[i] = (g[p] * r) if p >= 0 else r
	return g

## Correction d'orientation : fait coïncider la source avec notre repère
## (X = gauche du personnage, Y = haut, Z = avant).
static func _facing_fix(src: Skeleton3D, map: Dictionary, rest: Array) -> Basis:
	if not (map.has("LeftUpperLeg") and map.has("RightUpperLeg") and map.has("Head") and map.has("Hips")):
		return Basis.IDENTITY
	var left: Vector3 = rest[map["LeftUpperLeg"]].origin - rest[map["RightUpperLeg"]].origin
	var up: Vector3 = rest[map["Head"]].origin - rest[map["Hips"]].origin
	var x := left.normalized()
	var y := (up - x * up.dot(x)).normalized()
	var z := x.cross(y)
	# Base source (x, y, z) -> base cible (X, Y, Z).
	return Basis(x, y, z).transposed()

## Échantillonne un clip et renvoie une Animation pour NOTRE squelette.
## `skel_path` : chemin de piste vers le Skeleton3D, relatif au nœud racine de l'AnimationPlayer.
static func convert(src_root: Node, clip: String, target: Skeleton3D, skel_path: String, fps := 30.0, in_place := true, loop := true, clip_name := "") -> Animation:
	var src: Skeleton3D = src_root.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = src_root.find_children("*", "AnimationPlayer", true, false)[0]
	var map := map_bones(src)
	var srest := _rest_globals(src)
	var trest := _rest_globals(target)
	var C := _facing_fix(src, map, srest)
	var Ci := C.inverse()
	var a_src := player.get_animation(clip)
	var anim := Animation.new()
	anim.length = a_src.length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	# Ordre parent -> enfant (pour _to_local).
	var order := []
	for i in target.get_bone_count():
		var nm := target.get_bone_name(i)
		if map.has(nm):
			order.append(nm)
	var align := {}
	for nm in order:
		align[nm] = rest_align(nm, map, srest, target, trest, C)
	# Main sans doigts dans la source : elle reçoit l'alignement de l'avant-bras,
	# sinon le poignet reste plié de l'écart A/T (~40°) dans toutes les animations.
	for side in ["Left", "Right"]:
		if align.has(side + "Hand") and align.has(side + "LowerArm") and not map.has(side + "MiddleProximal"):
			align[side + "Hand"] = align[side + "LowerArm"]
	var tracks := {}
	for nm in order:
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, "%s:%s" % [skel_path, nm])
		tracks[nm] = tr
	var hips_tr := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hips_tr, "%s:Hips" % skel_path)
	var th := target.find_bone("Hips")
	var t_hips_rest := target.get_bone_rest(th).origin
	var s_hips_h: float = absf((srest[map["Hips"]].origin).y) if map.has("Hips") else 1.0
	var t_hips_h: float = trest[th].origin.y
	var scale := t_hips_h / maxf(s_hips_h, 0.01)
	player.play(clip)
	var n := maxi(2, int(ceil(a_src.length * fps)) + 1)
	var hips_offsets := []
	var poses := []
	for f in n:
		var time := minf(a_src.length, f / fps)
		player.seek(time, true)
		src.force_update_all_bone_transforms() if src.has_method("force_update_all_bone_transforms") else null
		var pose := {}
		for nm in order:
			var si: int = map[nm]
			var g := src.get_bone_global_pose(si)
			var d: Basis = g.basis.orthonormalized() * (srest[si].basis.orthonormalized()).inverse()
			pose[nm] = C * d * Ci * align[nm]
		poses.append([time, pose])
		var off := Vector3.ZERO
		if map.has("Hips"):
			off = C * (src.get_bone_global_pose(map["Hips"]).origin - srest[map["Hips"]].origin) * scale
		hips_offsets.append(off)
	# Sur place : retire la dérive horizontale (le contrôleur gère le déplacement).
	if in_place and hips_offsets.size() > 1:
		var first: Vector3 = hips_offsets[0]
		var last: Vector3 = hips_offsets[-1]
		for k in hips_offsets.size():
			# fraction du TEMPS écoulé (la dernière image est raccourcie si la durée n'est
			# pas un multiple de 1/fps : un pas d'index uniforme ferait glisser les pieds)
			var u: float = poses[k][0] / a_src.length if a_src.length > 0.0 else float(k) / (hips_offsets.size() - 1)
			var drift := first.lerp(last, u)
			hips_offsets[k] = Vector3(hips_offsets[k].x - drift.x, hips_offsets[k].y, hips_offsets[k].z - drift.z)
	if clip_name != "":
		finish(poses, clip_name, target, trest)
	for k in poses.size():
		var local := to_local(target, trest, poses[k][1])
		for nm in local:
			if not tracks.has(nm):
				var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(tr, "%s:%s" % [skel_path, nm])
				tracks[nm] = tr
			anim.rotation_track_insert_key(tracks[nm], poses[k][0], local[nm])
		anim.position_track_insert_key(hips_tr, poses[k][0], t_hips_rest + hips_offsets[k])
	return anim

## Rotations absolues (repère personnage) -> rotations locales des os.
static func to_local(sk: Skeleton3D, rest: Array, pose: Dictionary) -> Dictionary:
	var out := {}
	for bone in pose:
		var i := sk.find_bone(bone)
		if i < 0:
			continue
		var p := sk.get_bone_parent(i)
		var Rp := Basis.IDENTITY
		var a := p
		while a >= 0:
			var an := sk.get_bone_name(a)
			if pose.has(an):
				Rp = pose[an]
				break
			a = sk.get_bone_parent(a)
		var P: Basis = rest[p].basis if p >= 0 else Basis.IDENTITY
		var B := sk.get_bone_rest(i).basis
		out[bone] = (P.inverse() * (Rp.inverse() * pose[bone]) * P * B).get_rotation_quaternion()
	return out

## Charge un GLB brut (hors import Godot) et renvoie sa scène.
static func load_glb(path: String) -> Node:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), state)
	if err != OK:
		return null
	return doc.generate_scene(state)
