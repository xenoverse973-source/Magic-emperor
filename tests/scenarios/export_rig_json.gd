extends RefCounted
## Exporte le squelette commun (noms, parents, repos globaux) en JSON pour Blender.
const Rig := preload("res://scripts/characters/rig.gd")
func run(t) -> void:
	var sk := Rig.build()
	var out := []
	for i in sk.get_bone_count():
		var g := sk.get_bone_global_rest(i)
		var p := sk.get_bone_parent(i)
		out.append({"name": sk.get_bone_name(i), "parent": sk.get_bone_name(p) if p >= 0 else "",
			"head": [g.origin.x, g.origin.y, g.origin.z],
			"y": [g.basis.y.x, g.basis.y.y, g.basis.y.z], "z": [g.basis.z.x, g.basis.z.y, g.basis.z.z]})
	var f := FileAccess.open("res://tools/anim/rig.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	t.log_line("%d os exportés" % out.size())
	sk.free()
