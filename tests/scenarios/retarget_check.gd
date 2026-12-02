extends RefCounted
## Vérifie le reciblage sans fichier externe : on fabrique un squelette « étranger »
## (noms Mixamo, axes locaux différents, tourné de 180°) qui joue la marche
## procédurale, puis on recible et on compare avec l'original.

const Retarget := preload("res://scripts/characters/retarget.gd")
const Rig := preload("res://scripts/characters/rig.gd")
const MIX := {"Hips": "mixamorig_Hips", "Spine": "mixamorig_Spine", "Chest": "mixamorig_Spine1", "UpperChest": "mixamorig_Spine2",
	"Neck": "mixamorig_Neck", "Head": "mixamorig_Head", "LeftShoulder": "mixamorig_LeftShoulder", "LeftUpperArm": "mixamorig_LeftArm",
	"LeftLowerArm": "mixamorig_LeftForeArm", "LeftHand": "mixamorig_LeftHand", "RightShoulder": "mixamorig_RightShoulder",
	"RightUpperArm": "mixamorig_RightArm", "RightLowerArm": "mixamorig_RightForeArm", "RightHand": "mixamorig_RightHand",
	"LeftUpperLeg": "mixamorig_LeftUpLeg", "LeftLowerLeg": "mixamorig_LeftLeg", "LeftFoot": "mixamorig_LeftFoot",
	"RightUpperLeg": "mixamorig_RightUpLeg", "RightLowerLeg": "mixamorig_RightLeg", "RightFoot": "mixamorig_RightFoot"}

func run(t) -> void:
	await t.wait(10)
	var ch = t.player().character
	var ours := Rig.build()
	var rest := Retarget._rest_globals(ours)
	# Squelette source : uniquement les os principaux, axes locaux perturbés, tourné de 180°.
	var root := Node3D.new()
	var src := Skeleton3D.new()
	src.name = "Skel"
	root.add_child(src)
	var flip := Basis(Vector3.UP, PI)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ids := {}
	var qg := {}
	var gl := {}
	for i in ours.get_bone_count():
		var nm := ours.get_bone_name(i)
		if not MIX.has(nm):
			continue
		var q := Basis(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(), rng.randf_range(-2, 2))
		qg[nm] = q
		var g: Transform3D = Transform3D(flip, Vector3.ZERO) * rest[i] * Transform3D(q, Vector3.ZERO)
		gl[nm] = g
		var p := ours.get_bone_parent(i)
		while p >= 0 and not MIX.has(ours.get_bone_name(p)):
			p = ours.get_bone_parent(p)
		var bi := src.add_bone(MIX[nm])
		ids[nm] = bi
		var pn := ours.get_bone_name(p) if p >= 0 else ""
		if pn != "":
			src.set_bone_parent(bi, ids[pn])
			src.set_bone_rest(bi, gl[pn].affine_inverse() * g)
		else:
			src.set_bone_rest(bi, g)
		src.reset_bone_pose(bi)
	# Animation source : la marche procédurale exprimée dans ce squelette.
	var a := Animation.new()
	a.length = 1.0
	var trk := {}
	for nm in ids:
		var tr := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(tr, "Skel:" + MIX[nm])
		trk[nm] = tr
	var hip_tr := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(hip_tr, "Skel:" + MIX["Hips"])
	for f in 17:
		var u := f / 16.0
		var raw: Dictionary = ch._pose("walk", u)
		var G := {}
		for nm in ids:
			var D: Basis = Basis.IDENTITY
			# Rotation absolue effective = celle de l'ancêtre le plus proche présent dans la pose.
			var b := ours.find_bone(nm)
			while b >= 0:
				if raw.has(ours.get_bone_name(b)):
					D = raw[ours.get_bone_name(b)]
					break
				b = ours.get_bone_parent(b)
			G[nm] = Transform3D(flip * D * rest[ours.find_bone(nm)].basis * qg[nm], gl[nm].origin)
		for nm in ids:
			var p := src.get_bone_parent(ids[nm])
			var local: Transform3D = G[nm] if p < 0 else (G[src.get_bone_name(p).replace("mixamorig_", "")] if false else _find(G, MIX, src.get_bone_name(p))).affine_inverse() * G[nm]
			a.rotation_track_insert_key(trk[nm], u, local.basis.get_rotation_quaternion())
		a.position_track_insert_key(hip_tr, u, gl["Hips"].origin + flip * Vector3(0, raw["_hips_y"], 0))
	var player := AnimationPlayer.new()
	root.add_child(player)
	var lib := AnimationLibrary.new()
	lib.add_animation("walk", a)
	player.add_animation_library("", lib)
	t.get_tree().root.add_child(root)
	var map := Retarget.map_bones(src)
	t.check(map.size() == MIX.size(), "noms Mixamo reconnus : %d / %d" % [map.size(), MIX.size()])
	var out := Retarget.convert(root, "walk", ours, "Skeleton3D", 16.0, false)
	# Comparaison avec la marche PROCÉDURALE d'origine (l'animation « walk » du
	# personnage peut être un clip importé : on recalcule la pose attendue).
	var worst := 0.0
	for nm in ["LeftUpperLeg", "RightLowerLeg", "LeftUpperArm", "RightLowerArm", "Chest", "Spine"]:
		var to := out.find_track(NodePath("Skeleton3D:" + nm), Animation.TYPE_ROTATION_3D)
		for u in [0.1, 0.35, 0.6, 0.85]:
			var raw: Dictionary = ch._pose("walk", u)
			var expected: Dictionary = Retarget.to_local(ours, rest, raw)
			var q1: Quaternion = out.rotation_track_interpolate(to, u)
			var q2: Quaternion = expected[nm] if expected.has(nm) else Quaternion.IDENTITY
			worst = maxf(worst, q1.angle_to(q2))
	t.check(worst < 0.08, "pose reciblée = pose d'origine (écart max %.3f rad)" % worst)
	var hy := out.find_track(NodePath("Skeleton3D:Hips"), Animation.TYPE_POSITION_3D)
	var hp: Vector3 = out.position_track_interpolate(hy, 0.25) - ours.get_bone_rest(ours.find_bone("Hips")).origin
	t.check(absf(hp.y - ch._pose("walk", 0.25)["_hips_y"]) < 0.01 and absf(hp.x) < 0.01, "bassin : décalage vertical conservé (%.3f)" % hp.y)
	root.queue_free()
	ours.free()

func _find(G: Dictionary, mix: Dictionary, src_name: String) -> Transform3D:
	for k in mix:
		if mix[k] == src_name:
			return G[k]
	return Transform3D()
