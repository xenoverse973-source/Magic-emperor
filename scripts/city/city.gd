extends Node3D
## Maquette de la ville (blockout), sur 3 niveaux :
##   1. Ville basse (y=0)     : porte sud, rue marchande, canal + pont, place
##   2. Terrasse des jardins (y=7)  : allée de cyprès, bassin, pagode
##   3. Terrasse du palais (y=15)   : palais du clan, pavillons latéraux
## La ville est posée dans une cuvette entourée de montagnes.
## Axe principal : la rue part de la porte (z=+46) et monte vers le palais (-Z).

const Kit := preload("res://scripts/city/kit.gd")

const LOWER_Y := 0.0
const MID_Y := 7.0
const UP_Y := 15.0
const BASE_Y := -2.5   # fond de la cuvette sous les pavés

var k

func _ready() -> void:
	seed(7)  # décor reproductible (tests)
	k = Kit.new(self)
	_sky_and_light()
	_terrain()
	_far_mountains()
	_lower_city()
	_middle_terrace()
	_upper_terrace()

# --- Ambiance ------------------------------------------------------------------

func _sky_and_light() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.30, 0.58)
	sky_mat.sky_horizon_color = Color(0.98, 0.70, 0.52)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.85, 0.62, 0.50)
	sky_mat.ground_bottom_color = Color(0.30, 0.25, 0.30)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24, 28, 0)   # soleil bas, éclaire les façades sud
	sun.light_color = Color(1.0, 0.80, 0.58)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)

# --- Terrain en cuvette ------------------------------------------------------

func _terrain_height(x: float, z: float, noise: FastNoiseLite) -> float:
	var dx := x / 62.0
	var dz := (z + 27.0) / 82.0
	var r := sqrt(dx * dx + dz * dz)
	var rise := smoothstep(1.0, 2.6, r)
	var north_boost := 1.0 + 0.8 * clampf(-(z + 95.0) / 120.0, 0.0, 1.0)
	var n1 := noise.get_noise_2d(x, z) * 0.5 + 0.5
	var h := BASE_Y + rise * 75.0 * north_boost * (0.55 + 0.9 * n1)
	h += noise.get_noise_2d(x * 4.0, z * 4.0) * 3.5 * smoothstep(1.0, 1.4, r)
	return h

func _terrain() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.006
	var size := 640.0
	var res := 128
	var cell := size / res
	var heights := []
	for i in res + 1:
		var row := []
		for j in res + 1:
			var x := -size * 0.5 + i * cell
			var z := -30.0 - size * 0.5 + j * cell
			row.append(Vector3(x, _terrain_height(x, z, noise), z))
		heights.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in res:
		for j in res:
			var quad := [heights[i][j], heights[i + 1][j], heights[i + 1][j + 1], heights[i][j + 1]]
			for idx in [0, 1, 2, 0, 2, 3]:  # sens de rotation : faces visibles vers le haut
				var v: Vector3 = quad[idx]
				st.set_color(_terrain_color(v.y))
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	add_child(mi)
	mi.create_trimesh_collision()

func _terrain_color(y: float) -> Color:
	var low := Color(0.40, 0.50, 0.24)
	var mid := Color(0.58, 0.46, 0.32)
	var high := Color(0.78, 0.70, 0.62)
	if y < 12.0:
		return low
	if y < 45.0:
		return low.lerp(mid, (y - 12.0) / 33.0)
	return mid.lerp(high, clampf((y - 45.0) / 60.0, 0.0, 1.0))

## Silhouettes lointaines bleutées (perspective atmosphérique simulée).
func _far_mountains() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 16:
		var a := TAU * i / 16.0 + rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(360, 470)
		var h := rng.randf_range(120, 230) * (1.4 if sin(a) < -0.3 else 1.0)
		var c := Color(0.52, 0.48, 0.66).lerp(Color(0.85, 0.62, 0.62), rng.randf() * 0.4)
		var cm := CylinderMesh.new()
		cm.top_radius = rng.randf_range(2, 14)
		cm.bottom_radius = rng.randf_range(90, 150)
		cm.height = h
		cm.radial_segments = 7
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = k.mat(c, true)
		mi.position = Vector3(cos(a) * r, h * 0.5 - 10.0, sin(a) * r - 30.0)
		mi.rotation.y = rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

# --- Niveau 1 : ville basse --------------------------------------------------

func _lower_city() -> void:
	var t := LOWER_Y - BASE_Y
	# Pavage en deux blocs, séparés par le canal (z 14..20).
	k.box(null, Vector3(0, BASE_Y + t * 0.5, 33), Vector3(100, t, 26), Kit.PAVING)
	k.box(null, Vector3(0, BASE_Y + t * 0.5, 1), Vector3(100, t, 26), Kit.PAVING)
	k.box(null, Vector3(0, -1.9, 17), Vector3(100, 1.2, 6), Kit.STONE_DARK.darkened(0.3))
	k.water(Vector3(0, -0.55, 17), Vector2(100, 6))

	# Enceinte sud avec porte monumentale, murs est/ouest, tours d'angle.
	k.rampart(Vector3(-50, 0, 47), Vector3(-7, 0, 47))
	k.rampart(Vector3(7, 0, 47), Vector3(50, 0, 47))
	# Murs latéraux qui montent avec les terrasses : la ville forme une citadelle.
	for xs in [-1, 1]:
		k.rampart(Vector3(xs * 50, BASE_Y, 47), Vector3(xs * 50, BASE_Y, -12), 11.5)
		k.rampart(Vector3(xs * 50, BASE_Y, -12), Vector3(xs * 50, BASE_Y, -58), 13.0)
		k.rampart(Vector3(xs * 50, BASE_Y, -58), Vector3(xs * 50, BASE_Y, -104), 21.0)
		k.tower(Vector3(xs * 50, BASE_Y, -58), 7.0, 25.0)
		k.tower(Vector3(xs * 50, BASE_Y, -104), 7.0, 25.0)
	k.rampart(Vector3(-50, BASE_Y, -104), Vector3(50, BASE_Y, -104), 21.0)
	k.box(null, Vector3(0, 8.0, 47), Vector3(14, 2.0, 4.0), Kit.STONE_DARK)          # linteau de la porte
	k.hall(Vector3(0, 9.0, 47), 0.0, 12, 3.5, 3.6, Kit.ROOF_RED)                      # corps de garde
	for x in [-50, 50]:
		k.tower(Vector3(x, 0, 47), 7.0, 12.0)
	for x in [-9.5, 9.5]:
		k.banner(Vector3(x, 8.6, 49.3), 0.0, 5.0, Kit.LACQUER)

	# Pont en dos d'âne sur le canal (collision par rampes).
	k.box(null, Vector3(0, 0.85, 17), Vector3(8, 0.3, 3.2), Kit.STONE)  # tablier (collision)
	var s := atan2(1.0, 2.5)
	for side in [[19.75, s], [14.25, -s]]:
		k.collider(null, Vector3(0, 0.5, side[0]), Vector3(8, 0.1, 2.75), side[1])
		var deck: Node3D = k.box(null, Vector3(0, 0.45, side[0]), Vector3(8, 0.25, 2.75), Kit.STONE, false)
		deck.rotation.x = side[1]
	for xs in [-1, 1]:
		k.box(null, Vector3(xs * 4.3, 1.2, 17), Vector3(0.4, 1.0, 8.5), Kit.STONE_DARK)
		for z in [13.0, 21.0]:
			k.lantern_post(Vector3(xs * 5.5, 0, z))
	for x in [-30, 30]:  # passerelles secondaires
		k.box(null, Vector3(x, 0.15, 17), Vector3(4, 0.3, 7), Kit.STONE)

	# Rue marchande : échoppes de part et d'autre, enseignes, lanternes.
	for z in [37.5, 28.5, 9.0]:
		for xs in [-1, 1]:
			var col: Color = [Kit.ROOF_TEAL, Kit.ROOF_RED][int(z) % 2]
			k.hall(Vector3(xs * 11.0, LOWER_Y, z), xs * PI * 0.5, 6, 6, 4.0, col)
			k.banner(Vector3(xs * 6.6, 4.4, z + 2.0), xs * PI * 0.5, 2.6, Kit.LACQUER if xs < 0 else Kit.ROOF_TEAL)
	for z in range(42, 20, -8):
		for xs in [-1, 1]:
			k.lantern_post(Vector3(xs * 5.6, 0, z))
	# Deuxième rangée de maisons, plus hautes (étage), et quartier est/ouest.
	for z in [36.0, 26.0, 6.0, -4.0]:
		for xs in [-1, 1]:
			k.hall(Vector3(xs * 25.0, LOWER_Y, z), 0.0, 9, 6, 4.5, Kit.ROOF_TEAL if xs > 0 else Kit.ROOF_RED, 2)
	for z in [38.0, 24.0, 4.0]:
		for xs in [-1, 1]:
			k.hall(Vector3(xs * 39.0, LOWER_Y, z), 0.0, 10, 7, 5.0, Kit.ROOF_RED, 1)
	for z in [30.0, 2.0]:
		for xs in [-1, 1]:
			k.tree_round(Vector3(xs * 32.0, 0, z + 1.0), 1.0, Color(0.85, 0.62, 0.20))

	# Place et portique au pied du grand escalier.
	k.gateway(Vector3(0, 0, 8.5), 0.0, 9.0, 7.0)
	k.stairs(Vector3(0, LOWER_Y, 4.0), 0.0, 12.0, 16.0, MID_Y - LOWER_Y)

# --- Niveau 2 : terrasse des jardins --------------------------------------------

func _middle_terrace() -> void:
	var y := MID_Y
	k.box(null, Vector3(0, (BASE_Y + y) * 0.5, -35), Vector3(84, y - BASE_Y, 46), Kit.STONE_DARK)
	k.box(null, Vector3(0, y + 0.02, -35), Vector3(83, 0.05, 45), Kit.PAVING, false)
	# Bandeau décoratif sur la face du mur de soutènement.
	k.box(null, Vector3(0, y - 0.6, -11.95), Vector3(84, 0.5, 0.2), Kit.LACQUER, false)
	k.box(null, Vector3(0, y - 1.0, -11.9), Vector3(84, 0.15, 0.2), Kit.GOLD, false)
	# Balustrades (bord avant interrompu par l'escalier, côtés).
	k.balustrade(Vector3(-42, y, -12.3), Vector3(-7.0, y, -12.3))
	k.balustrade(Vector3(7.0, y, -12.3), Vector3(42, y, -12.3))
	k.balustrade(Vector3(-41.7, y, -12.3), Vector3(-41.7, y, -57.7))
	k.balustrade(Vector3(41.7, y, -12.3), Vector3(41.7, y, -57.7))

	# Allée centrale bordée de cyprès.
	for z in range(-16, -42, -6):
		for xs in [-1, 1]:
			k.tree_tall(Vector3(xs * 8.0, y, z), 1.0, Color(0.30, 0.48, 0.28))
	# Jardins de part et d'autre (pelouses surélevées).
	for xs in [-1, 1]:
		k.box(null, Vector3(xs * 25, y + 0.15, -27), Vector3(28, 0.3, 26), Kit.GRASS, false)
	for p in [Vector3(-30, y, -18), Vector3(-16, y, -36), Vector3(18, y, -16), Vector3(34, y, -20), Vector3(14, y, -38)]:
		k.tree_round(p, randf_range(0.9, 1.3), Color(0.88, 0.66, 0.22) if randf() < 0.6 else Color(0.42, 0.58, 0.26))
	# Bassin et pavillon d'eau (ouest).
	k.box(null, Vector3(-24, y + 0.2, -27), Vector3(14, 0.4, 11), Kit.STONE, false)
	k.water(Vector3(-24, y + 0.42, -27), Vector2(12.5, 9.5))
	k.pavilion(Vector3(-24, y + 0.3, -27), 0.0, 4.0, 4.0, 3.2, Kit.ROOF_RED)
	# Pagode-repère (est), visible depuis toute la ville basse.
	k.pagoda(Vector3(26, y, -30), 8.0, 5, Kit.ROOF_TEAL)
	# Halls latéraux contre le mur du palais.
	for xs in [-1, 1]:
		k.hall(Vector3(xs * 29, y, -50), 0.0, 16, 7, 5.0, Kit.ROOF_RED)
	k.gateway(Vector3(0, y, -38), 0.0, 9.0, 7.5)

	# Escalier vers le palais.
	k.stairs(Vector3(0, y, -42.0), 0.0, 10.0, 16.0, UP_Y - MID_Y)

# --- Niveau 3 : terrasse du palais ------------------------------------------------

func _upper_terrace() -> void:
	var y := UP_Y
	k.box(null, Vector3(0, (BASE_Y + y) * 0.5, -80), Vector3(68, y - BASE_Y, 44), Kit.STONE_DARK)
	k.box(null, Vector3(0, y + 0.02, -80), Vector3(67, 0.05, 43), Kit.STONE, false)
	k.box(null, Vector3(0, y - 0.6, -57.95), Vector3(68, 0.5, 0.2), Kit.LACQUER, false)
	k.box(null, Vector3(0, y - 1.0, -57.9), Vector3(68, 0.15, 0.2), Kit.GOLD, false)
	k.balustrade(Vector3(-34, y, -58.3), Vector3(-6.0, y, -58.3))
	k.balustrade(Vector3(6.0, y, -58.3), Vector3(34, y, -58.3))
	k.balustrade(Vector3(-33.7, y, -58.3), Vector3(-33.7, y, -101.7))
	k.balustrade(Vector3(33.7, y, -58.3), Vector3(33.7, y, -101.7))

	# Palais du clan : deux niveaux, toit doré.
	k.hall(Vector3(0, y, -84), 0.0, 26, 14, 7.0, Kit.ROOF_GOLD, 2)
	for xs in [-1, 1]:
		k.hall(Vector3(xs * 22, y, -73), -xs * PI * 0.5, 12, 6, 4.5, Kit.ROOF_RED)
		k.pagoda(Vector3(xs * 26, y, -95), 6.0, 3, Kit.ROOF_RED)
		k.banner(Vector3(xs * 4.5, y + 6.4, -68.0), 0.0, 5.0, Kit.LACQUER)
		k.tree_tall(Vector3(xs * 12, y, -64), 1.2, Color(0.28, 0.45, 0.26))
		k.lantern_post(Vector3(xs * 6.5, y, -62))
	k.gateway(Vector3(0, y, -64), 0.0, 8.0, 8.0)
