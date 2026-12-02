extends RefCounted
## Triangles par modèle de la forêt (proche / lointain).
func run(t) -> void:
	await t.wait(5)
	var forest = t.get_tree().current_scene.get_node("World/Forest")
	for n in forest.models:
		var m: Dictionary = forest.models[n]
		var line := "%-12s" % n
		for lod in ["near", "mid", "far"]:
			if m.get(lod) != null:
				line += "  %s=%d" % [lod, m[lod].surface_get_array_len(0) / 3]
		t.log_line(line)
