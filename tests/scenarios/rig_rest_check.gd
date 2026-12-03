extends RefCounted
## Les modèles riggés doivent avoir EXACTEMENT les repos du squelette commun
## (positions et orientations) : les animations sont calculées pour lui.
const Rig := preload("res://scripts/characters/rig.gd")
const Retarget := preload("res://scripts/characters/retarget.gd")
func run(t) -> void:
	var rig := Rig.build()
	var rr := Retarget._rest_globals(rig)
	for path in ["res://assets/characters/zhuo_fan/zhuo_fan.glb", "res://assets/characters/garde/garde.glb",
			"res://assets/characters/corps_reference/homme.glb"]:
		var sc: Node = load(path).instantiate()
		var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
		var mr := Retarget._rest_globals(sk)
		var bad := []
		var worst := 0.0
		for i in rig.get_bone_count():
			var nm := rig.get_bone_name(i)
			var j := sk.find_bone(nm)
			if j < 0:
				bad.append(nm + "(absent)"); continue
			var a: float = rad_to_deg((rr[i].basis.get_rotation_quaternion().inverse() * mr[j].basis.get_rotation_quaternion()).get_angle())
			a = minf(a, 360.0 - a)
			var d: float = (rr[i].origin - mr[j].origin).length()
			worst = maxf(worst, a)
			if a > 2.0 and not (nm.begins_with("Hair") or nm.begins_with("Skirt")):
				bad.append("%s %.0f°" % [nm, a])
		t.check(bad.is_empty() and worst < 2.0, "%s : %d os, orientation de repos identique au squelette commun (écart max %.1f°) %s" % [path.get_file(), sk.get_bone_count(), worst, bad.slice(0, 20)])
		sc.free()
	rig.free()
