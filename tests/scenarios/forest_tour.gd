extends RefCounted
## Visite caméra de la forêt du sud-ouest (captures dans tests/output/forest_tour).
const FL := preload("res://scripts/world/forest_layout.gd")

func run(t) -> void:
	await t.wait(20)
	var root = t.get_tree().current_scene
	var world = root.get_node("World")
	var forest = world.get_node("Forest")
	var player = t.player()
	var vp: Vector3 = forest.get_meta("viewpoint")
	var d: Vector3 = forest.get_meta("viewpoint_dir")
	var side := Vector3(-d.z, 0, d.x)
	var wf: Vector3 = world.get_meta("cliff_waterfall_foot")
	var g := func(p: Vector2, up: float) -> Vector3: return Vector3(p.x, world.height_at(p.x, p.y) + up, p.y)
	var trail: PackedVector2Array = world.trails[0][0]
	var cb: Vector2 = FL.CLEARINGS[0][1]
	var ca: Vector2 = FL.CLEARINGS[1][1]
	var ce: Vector2 = FL.CLEARINGS[2][1]
	var pier: Vector3 = forest.get_meta("pier")
	var tl: Vector2 = (world.LAKE_C - Vector2(pier.x, pier.z)).normalized()
	var to_lake := Vector3(tl.x, 0, tl.y)
	var side_l := Vector3(-tl.y, 0, tl.x)
	# Le joueur au bord du belvédère, face à la ville.
	player.global_position = vp + d * 3.0 + Vector3(0, 0.5, 0)
	player.visual.rotation.y = atan2(d.x, d.z)
	await t.wait(20)
	player.set_physics_process(false)
	var views := [
		["01_panorama_belvedere", vp + d * -3.0 + side * 3.0 + Vector3(0, 2.6, 0), vp + d * 120.0 + Vector3(0, -22, 0)],
		["01b_panorama_belvedere", vp + d * -3.0 - side * 3.0 + Vector3(0, 2.6, 0), vp + d * 120.0 + Vector3(0, -22, 0)],
		["02_ville_depuis_falaise", vp + d * 4.0 + Vector3(0, 2.0, 0), Vector3(0, 10, 60)],
		["03_falaise_et_cascade", wf + d * 170.0 + side * 60.0 + Vector3(0, 25, 0), wf + Vector3(0, 40, 0)],
		["04_sentier_sous_bois", g.call(trail[180], 1.7), g.call(trail[192], 1.5)],
		["05_clairiere_bucheron", g.call(cb + Vector2(16, 12), 5.0), g.call(cb + Vector2(-8, 2), 1.0)],
		["06_clairiere_autel", g.call(ca + Vector2(24, 26), 7.0), g.call(ca, 1.5)],
		["07_clairiere_etang", g.call(ce + Vector2(-26, 22), 6.0), g.call(ce, 0.0)],
		["08_ponton_lac", pier + to_lake * 30.0 + side_l * 12.0 + Vector3(0, 6, 0), pier - to_lake * 10.0],
		["09_vue_aerienne", Vector3(-150, 260, 150), Vector3(-850, 20, 1050)],
		["10_lisiere_depuis_porte", Vector3(-10, 14, 270), Vector3(-400, 10, 700)],
		["11_pitons", g.call(Vector2(-1250, 1300), 60.0), Vector3(-1460, 70, 1160)],
		["12_sentier_montee", g.call(trail[trail.size() - 120], 2.0), g.call(trail[trail.size() - 100], 1.5)],
	]
	var only := OS.get_environment("ONLY")
	for v in views:
		if only != "" and not v[0].begins_with(only):
			continue
		await t.view(v[1], v[2])
		await t.wait(4)
		await t.shot(v[0])
		var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prim := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		t.log_line("  %s : %d appels de dessin, %.2f M triangles" % [v[0], dc, prim / 1e6])
