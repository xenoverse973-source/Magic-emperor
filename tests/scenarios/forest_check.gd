extends RefCounted
## Forêt du sud-ouest : végétation, sentiers praticables et dégagés, belvédère avec
## vue sur la ville, eau. Écrit aussi un plan vu de dessus (tests/output/forest_check/plan.png).
## HEADLESS=1 tools/run_test.sh forest_check
const FL := preload("res://scripts/world/forest_layout.gd")
const L := preload("res://scripts/world/layout.gd")

func run(t) -> void:
	await t.wait(10)
	var root = t.get_tree().current_scene
	var world = root.get_node("World")
	var forest = world.get_node("Forest")
	t.check(forest != null, "la forêt existe")
	t.log_line("arbres : %d   buissons/rochers/troncs : %d   modèles : %d" % [forest.tree_count, forest.prop_count, forest.models.size()])
	t.check(forest.tree_count > 15000, "forêt dense (%d arbres)" % forest.tree_count)
	# Distance lisière - porte sud.
	var gate := Vector2(0, L.GATE_Z)
	var nearest := INF
	for tr in forest.trees:
		nearest = minf(nearest, Vector2(tr[0].x, tr[0].z).distance_to(gate))
	t.log_line("arbre le plus proche de la porte sud : %.0f m" % nearest)
	t.check(nearest > 150.0 and nearest < 320.0, "lisière à ~200 m de la porte sud (%.0f m)" % nearest)
	# Étendue.
	var xs := []
	var zs := []
	for tr in forest.trees:
		xs.append(tr[0].x)
		zs.append(tr[0].z)
	var ext := Vector2(xs.max() - xs.min(), zs.max() - zs.min())
	t.log_line("étendue : %.0f m (est-ouest) x %.0f m (nord-sud), centre (%.0f, %.0f)" % [ext.x, ext.y, (xs.max() + xs.min()) * 0.5, (zs.max() + zs.min()) * 0.5])
	t.check(ext.x > 1700.0 and ext.y > 1700.0, "la forêt s'étend sur ~2 km")
	t.check((xs.max() + xs.min()) * 0.5 < -300.0 and (zs.max() + zs.min()) * 0.5 > 600.0, "forêt au sud-ouest de la ville")
	# Sentiers : aucun tronc dessus, pente praticable, rien de solide en travers.
	var grid := {}
	for tr in forest.trees:
		var key := Vector2i(int(tr[0].x / 20.0), int(tr[0].z / 20.0))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(tr)
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	var names := ["principal", "ouest", "sud", "lac"]
	for ti in world.trails.size():
		var pts: PackedVector2Array = world.trails[ti][0]
		var w: float = world.trails[ti][1]
		var on_path := 0
		var max_grade := 0.0
		var blocked := []
		var length := 0.0
		var worst := Vector2.ZERO
		for i in pts.size():
			var p := pts[i]
			var key := Vector2i(int(p.x / 20.0), int(p.y / 20.0))
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for tr in grid.get(key + Vector2i(dx, dz), []):
						if Vector2(tr[0].x, tr[0].z).distance_to(p) < w * 0.5 + 0.6:
							on_path += 1
							if on_path == 1:
								t.log_line("  arbre sur le sentier : %s %s" % [tr[1], tr[0]])
			if i > 0:
				var d := pts[i - 1].distance_to(p)
				length += d
				if d > 0.5:
					var g: float = absf(world.height_at(p.x, p.y) - world.height_at(pts[i - 1].x, pts[i - 1].y)) / d
					if g > max_grade:
						max_grade = g
						worst = p
			if i % 2 == 0:
				q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, world.height_at(p.x, p.y) + 1.4, p.y))
				for hit in space.intersect_shape(q, 4):
					var n: Node = hit.collider
					if n is StaticBody3D and n.get_parent() == forest:
						blocked.append(p)
		t.log_line("sentier %s : %.0f m, pente max %.0f %% en %s" % [names[ti], length, max_grade * 100.0, worst])
		t.check(on_path == 0, "  aucun arbre sur le sentier %s (%d)" % [names[ti], on_path])
		t.check(blocked.is_empty(), "  rien de solide en travers du sentier %s %s" % [names[ti], blocked.slice(0, 3)])
		t.check(max_grade < 0.9, "  pente praticable (< 42°) sur le sentier %s" % names[ti])
	# Belvédère : hauteur, vue dégagée sur la ville.
	var vp: Vector3 = forest.get_meta("viewpoint")
	var foot: Vector3 = world.get_meta("cliff_waterfall_foot")
	t.log_line("belvédère : %s, %.0f m au-dessus du pied de la falaise, %.0f m de la ville" % [vp, vp.y - foot.y, Vector2(vp.x, vp.z).length()])
	t.check(vp.y - foot.y > 60.0, "la falaise domine la forêt (%.0f m)" % (vp.y - foot.y))
	var vdir: Vector3 = forest.get_meta("viewpoint_dir")
	var eye := vp + Vector3(0, 1.7, 0) + vdir * 5.0
	var seen := 0
	var targets := [Vector3(0, 9, L.GATE_Z), Vector3(0, 4, 40), Vector3(0, 32, -200), Vector3(-200, 8, 150), Vector3(150, 8, 150)]
	for target in targets:
		var rq := PhysicsRayQueryParameters3D.create(eye, target)
		var hit := space.intersect_ray(rq)
		var ok: bool = hit.is_empty() or hit.position.distance_to(target) < 40.0
		if ok:
			seen += 1
		else:
			t.log_line("  vue bloquée vers %s par %s à %s" % [target, hit.collider, hit.position])
	t.check(seen >= 4, "vue dégagée sur la ville depuis le belvédère (%d/%d points)" % [seen, targets.size()])
	# Eau.
	var mono := true
	for i in range(1, world.creek_lvl.size()):
		if world.creek_lvl[i] > world.creek_lvl[i - 1] + 0.001:
			mono = false
	t.check(mono, "le ruisseau descend jusqu'au lac")
	t.check(absf(world.creek_lvl[world.creek_lvl.size() - 1] - world.lake_level) < 0.01, "le ruisseau rejoint le lac")
	t.log_line("cascade : du plateau (%.1f m) au bassin (%.1f m)" % [world.brook_lvl[world.brook_lvl.size() - 1], world.pool_level])
	t.check(world.brook_lvl[world.brook_lvl.size() - 1] - world.pool_level > 50.0, "la cascade tombe du haut de la falaise")
	# Le joueur marche sur le sentier principal (entrée de la forêt).
	var player = t.player()
	var start: Vector2 = world.trails[0][0][300]
	player.global_position = Vector3(start.x, world.height_at(start.x, start.y) + 1.0, start.y)
	await t.wait(30)
	t.check(player.is_on_floor(), "le joueur tient debout sur le sentier")
	t.log_line("zone : %s" % player.current_zone)
	t.check(player.current_zone == "foret", "zone « foret » détectée (%s)" % player.current_zone)
	player.global_position = vp + Vector3(0, 1.0, 0)
	await t.wait(30)
	t.check(player.current_zone == "falaise_panorama", "zone du belvédère détectée (%s)" % player.current_zone)
	# Escalade de la falaise (loin de la cascade).
	var cd := FL.cliff_dir()
	var base := FL.cliff_point(FL.edge_u(-90.0) + FL.FACE + 7.0, -90.0)
	var y_start: float = world.height_at(base.x, base.y)
	player.global_position = Vector3(base.x, y_start + 0.6, base.y)
	player.cam_pivot.rotation.y = atan2(cd.x, cd.y)
	await t.wait(20)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	var top_reached := false
	for f in range(0, 3000, 10):
		await t.wait(10)
		if f % 120 == 0 and OS.get_environment("TRACE") != "":
			t.log_line("  t=%d y=%.1f grimpe=%s sol=%s n=%s" % [f, player.global_position.y, player.climbing, player.is_on_floor(), player.wall_normal])
		if not player.climbing and player.is_on_floor() and player.global_position.y > y_start + 50.0:
			top_reached = true
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await t.wait(10)
	t.log_line("escalade : de %.0f m à %.0f m (a grimpé : %s)" % [y_start, player.global_position.y, player.has_climbed])
	t.check(player.has_climbed and top_reached, "on peut escalader la falaise jusqu'au plateau")
	_plan(t, world, forest)

## Plan vu de dessus (relief ombré, eau, sentiers, arbres).
func _plan(t, world, forest) -> void:
	var x0 := -2000.0
	var z0 := 200.0
	var size := 2200.0
	var px := 1100
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var sc := size / px
	for i in px:
		for j in px:
			var x := x0 + i * sc
			var z := z0 + j * sc
			var h: float = world.height_at(x, z)
			var hx: float = world.height_at(x + 2.0, z)
			var hz: float = world.height_at(x, z + 2.0)
			var shade := clampf(0.75 + (h - hx) * 0.08 + (h - hz) * 0.08, 0.35, 1.2)
			var c := Color(0.55, 0.62, 0.40).lerp(Color(0.80, 0.78, 0.72), clampf(h / 160.0, 0.0, 1.0))
			if world.forest_weight(x, z) > 0.4:
				c = c.lerp(Color(0.30, 0.45, 0.22), 0.6)
			c = Color(c.r * shade, c.g * shade, c.b * shade)
			img.set_pixel(i, j, c)
	var water := Color(0.25, 0.50, 0.75)
	for pts_lv in [[world.creek_pts, 3], [world.brook_pts, 2], [world.river_pts, 6]]:
		for p in pts_lv[0]:
			_dot(img, p, x0, z0, sc, pts_lv[1], water)
	for i in px:
		for j in px:
			var x := x0 + i * sc
			var z := z0 + j * sc
			if Vector2(x, z).distance_to(world.LAKE_C) < world.LAKE_R * 1.3 and world.height_at(x, z) < world.lake_level:
				img.set_pixel(i, j, water)
	for tr in forest.trees:
		_dot(img, Vector2(tr[0].x, tr[0].z), x0, z0, sc, 0, Color(0.10, 0.24, 0.08) if not str(tr[1]).begins_with("erable") else Color(0.65, 0.18, 0.08))
	for tl in world.trails:
		for p in tl[0]:
			_dot(img, p, x0, z0, sc, 1, Color(0.85, 0.70, 0.45))
	for r in world.roads:
		for p in r[0]:
			_dot(img, p, x0, z0, sc, 2, Color(0.75, 0.62, 0.45))
	var vp: Vector3 = forest.get_meta("viewpoint")
	_dot(img, Vector2(vp.x, vp.z), x0, z0, sc, 6, Color(0.9, 0.1, 0.1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/output/forest_check"))
	img.save_png("res://tests/output/forest_check/plan.png")
	t.log_line("plan écrit : tests/output/forest_check/plan.png")

func _dot(img: Image, p: Vector2, x0: float, z0: float, sc: float, r: int, c: Color) -> void:
	var ci := int((p.x - x0) / sc)
	var cj := int((p.y - z0) / sc)
	for i in range(ci - r, ci + r + 1):
		for j in range(cj - r, cj + r + 1):
			if i >= 0 and j >= 0 and i < img.get_width() and j < img.get_height():
				img.set_pixel(i, j, c)
