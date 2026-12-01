extends Node3D
## Maquette de la ville (blockout), sur 3 niveaux, dans une vallée.
##
##   Niveau 1 — Ville basse (y=0)
##     Porte sud (z=+70), canal + pont, Place de la Fontaine au centre (0, 30),
##     Grand Marché à l'est de la place, quartier résidentiel à l'ouest.
##   Niveau 2 — Quartier des Nobles (y=7)
##     Résidences à cour carrée à l'ouest ; à l'est, le Domaine de l'Est :
##     grand pavillon, étang, terrain d'entraînement des gardes, terrasse à thé
##     en balcon au-dessus de la ville basse.
##   Niveau 3 — Palais (y=15)
##
## Chaque lieu important est une ZONE nommée (Area3D, groupe "zones") :
## le joueur sait toujours où il est -> base des déclencheurs de quêtes.

const Kit := preload("res://scripts/city/kit.gd")

const LOWER_Y := 0.0
const MID_Y := 7.0
const UP_Y := 15.0
const BASE_Y := -2.5      # fond de la cuvette sous les pavés
const HALF_W := 66.0      # demi-largeur de la ville (murs est/ouest)
const GATE_Z := 70.0
const CANAL_Z := 55.0     # canal : z 52..58
const FOUNTAIN := Vector3(0, 0, 30)

## Identifiants des lieux (utilisés par les quêtes) -> nom affiché.
const ZONES := {
	"ville_basse": "Ville basse",
	"porte_sud": "Porte Sud",
	"place_fontaine": "Place de la Fontaine",
	"grand_marche": "Grand Marché",
	"quartier_nobles": "Quartier des Nobles",
	"domaine_est": "Domaine de l'Est",
	"grand_pavillon": "Grand Pavillon",
	"etang_est": "Étang du Domaine",
	"terrain_entrainement": "Terrain d'entraînement des gardes",
	"terrasse_the": "Terrasse à thé",
	"palais": "Palais du Clan",
}

var k

func _ready() -> void:
	seed(7)  # décor reproductible (tests)
	k = Kit.new(self)
	_sky_and_light()
	_terrain()
	_far_mountains()
	_ramparts()
	_lower_city()
	_fountain_square()
	_market()
	_noble_quarter()
	_east_estate()
	_palace_terrace()
	_zones()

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
	sun.directional_shadow_max_distance = 160.0
	add_child(sun)

# --- Terrain en cuvette ------------------------------------------------------

func _terrain_height(x: float, z: float, noise: FastNoiseLite) -> float:
	var dx := x / 82.0
	var dz := (z + 17.0) / 100.0
	var r := sqrt(dx * dx + dz * dz)
	var rise := smoothstep(1.0, 2.5, r)
	var north_boost := 1.0 + 0.8 * clampf(-(z + 105.0) / 120.0, 0.0, 1.0)
	var n1 := noise.get_noise_2d(x, z) * 0.5 + 0.5
	var h := BASE_Y + rise * 80.0 * north_boost * (0.55 + 0.9 * n1)
	h += noise.get_noise_2d(x * 4.0, z * 4.0) * 3.5 * smoothstep(1.0, 1.4, r)
	return h

func _terrain() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.006
	var size := 720.0
	var res := 144
	var cell := size / res
	var heights := []
	for i in res + 1:
		var row := []
		for j in res + 1:
			var x := -size * 0.5 + i * cell
			var z := -17.0 - size * 0.5 + j * cell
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
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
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
		var r := rng.randf_range(400, 500)
		var h := rng.randf_range(130, 240) * (1.4 if sin(a) < -0.3 else 1.0)
		var c := Color(0.52, 0.48, 0.66).lerp(Color(0.85, 0.62, 0.62), rng.randf() * 0.4)
		var cm := CylinderMesh.new()
		cm.top_radius = rng.randf_range(2, 14)
		cm.bottom_radius = rng.randf_range(90, 150)
		cm.height = h
		cm.radial_segments = 7
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = k.mat(c, true)
		mi.position = Vector3(cos(a) * r, h * 0.5 - 10.0, sin(a) * r - 17.0)
		mi.rotation.y = rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

# --- Enceinte --------------------------------------------------------------------

func _ramparts() -> void:
	var g := GATE_Z
	k.rampart(Vector3(-HALF_W, 0, g), Vector3(-7, 0, g))
	k.rampart(Vector3(7, 0, g), Vector3(HALF_W, 0, g))
	k.box(null, Vector3(0, 8.0, g), Vector3(14, 2.0, 4.0), Kit.STONE_DARK)    # linteau de la porte
	k.hall(Vector3(0, 9.0, g), 0.0, 12, 3.5, 3.6, Kit.ROOF_RED)                # corps de garde
	for x in [-9.5, 9.5]:
		k.banner(Vector3(x, 8.6, g + 2.3), 0.0, 5.0, Kit.LACQUER)
	# Murs latéraux qui montent avec les terrasses : la ville forme une citadelle.
	for xs in [-1, 1]:
		var x: float = xs * HALF_W
		k.tower(Vector3(x, 0, g), 7.0, 12.0)
		k.rampart(Vector3(x, BASE_Y, g), Vector3(x, BASE_Y, -12), 11.5)
		k.rampart(Vector3(x, BASE_Y, -12), Vector3(x, BASE_Y, -104), 13.5)
		k.tower(Vector3(x, BASE_Y, -12), 7.0, 17.0)
		k.tower(Vector3(x, BASE_Y, -104), 7.0, 26.0)
	k.rampart(Vector3(-HALF_W, BASE_Y, -104), Vector3(HALF_W, BASE_Y, -104), 21.0)

# --- Niveau 1 : ville basse --------------------------------------------------

func _lower_city() -> void:
	var t := LOWER_Y - BASE_Y
	var w := HALF_W * 2.0 + 4.0
	# Pavage en deux blocs séparés par le canal (z 52..58).
	k.box(null, Vector3(0, BASE_Y + t * 0.5, 64), Vector3(w, t, 12), Kit.PAVING)
	k.box(null, Vector3(0, BASE_Y + t * 0.5, 20), Vector3(w, t, 64), Kit.PAVING)
	k.box(null, Vector3(0, -1.9, CANAL_Z), Vector3(w, 1.2, 6), Kit.STONE_DARK.darkened(0.3))
	k.water(Vector3(0, -0.55, CANAL_Z), Vector2(w, 6))

	# Pont en dos d'âne (tablier + rampes de collision).
	var c := CANAL_Z
	k.box(null, Vector3(0, 0.85, c), Vector3(8, 0.3, 3.2), Kit.STONE)
	var s := atan2(1.0, 2.5)
	for side in [[c + 2.75, s], [c - 2.75, -s]]:
		k.collider(null, Vector3(0, 0.5, side[0]), Vector3(8, 0.1, 2.75), side[1])
		var deck: Node3D = k.box(null, Vector3(0, 0.45, side[0]), Vector3(8, 0.25, 2.75), Kit.STONE, false)
		deck.rotation.x = side[1]
	for xs in [-1, 1]:
		k.box(null, Vector3(xs * 4.3, 1.2, c), Vector3(0.4, 1.0, 8.5), Kit.STONE_DARK)
		for z in [c - 4.0, c + 4.0]:
			k.lantern_post(Vector3(xs * 5.5, 0, z))
	for x in [-36, 36]:  # passerelles secondaires
		k.box(null, Vector3(x, 0.15, c), Vector3(4, 0.3, 7), Kit.STONE)

	# Entre la porte et le canal : échoppes d'accueil.
	for xs in [-1, 1]:
		k.hall(Vector3(xs * 11.0, 0, 63.5), xs * PI * 0.5, 6, 6, 4.0, Kit.ROOF_RED)
		k.lantern_post(Vector3(xs * 5.6, 0, 64))
		for x in [25.0, 39.0, 53.0]:
			k.hall(Vector3(xs * x, 0, 63.5), 0.0, 9, 5, 4.0, Kit.ROOF_TEAL, 1)
	# Rue entre le canal et la place.
	for xs in [-1, 1]:
		k.hall(Vector3(xs * 11.0, 0, 47.5), xs * PI * 0.5, 5, 5, 4.0, Kit.ROOF_TEAL)
		k.banner(Vector3(xs * 7.0, 4.4, 48.5), xs * PI * 0.5, 2.6, Kit.LACQUER)

	# Quartier résidentiel ouest (maisons à étage).
	for z in [46.0, 36.0, 24.0, 12.0, 0.0]:
		for x in [-26.0, -41.0, -56.0]:
			if x == -26.0 and z > 15.0 and z < 45.0:
				continue  # laisse la place respirer
			k.hall(Vector3(x, 0, z), 0.0, 9, 6, 4.5, [Kit.ROOF_RED, Kit.ROOF_TEAL][int(absf(x + z)) % 2], 2)
	for p in [Vector3(-24, 0, 30), Vector3(-33, 0, 18), Vector3(-48, 0, 6)]:
		k.tree_round(p, 1.0, Color(0.85, 0.62, 0.20))

	# Rue vers le grand escalier, portique au pied.
	for xs in [-1, 1]:
		k.hall(Vector3(xs * 11.0, 0, 9.5), xs * PI * 0.5, 6, 6, 4.0, Kit.ROOF_RED)
	k.gateway(Vector3(0, 0, 8.0), 0.0, 9.0, 7.0)
	k.stairs(Vector3(0, LOWER_Y, 4.0), 0.0, 12.0, 16.0, MID_Y - LOWER_Y)
	# Sous la terrasse à thé : jardinet et maison de quartier.
	k.tree_round(Vector3(24, 0, 2), 1.1, Color(0.42, 0.58, 0.26))
	k.hall(Vector3(56, 0, 2), 0.0, 9, 6, 4.5, Kit.ROOF_RED, 2)

## Place de la Fontaine : cœur de la ville basse.
func _fountain_square() -> void:
	k.fountain(FOUNTAIN, 5.0)
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		k.lantern_post(FOUNTAIN + Vector3(cos(a) * 13.0, 0, sin(a) * 13.0))
	for p in [Vector3(-12, 0, 41), Vector3(12, 0, 19)]:
		k.tree_round(p, 1.1, Color(0.42, 0.58, 0.26))
	# Bancs.
	for i in 4:
		var a := TAU * i / 4.0
		var b: Node3D = k.box(null, FOUNTAIN + Vector3(cos(a) * 9.5, 0.25, sin(a) * 9.5), Vector3(3.0, 0.5, 0.8), Kit.WOOD)
		b.rotation.y = -a + PI * 0.5

## Grand Marché : à l'est de la place, allée centrale (z=30) et rangées d'étals.
func _market() -> void:
	# Sol de terre battue du marché.
	k.box(null, Vector3(40, 0.02, 30), Vector3(46, 0.04, 34), Kit.SAND, false)
	k.gateway(Vector3(17.5, 0, 30), PI * 0.5, 8.0, 6.5)    # entrée côté place
	var i := 0
	for x in [23.0, 30.0, 37.0, 44.0, 51.0]:
		for row in [[25.0, 0.0], [35.0, PI], [16.5, PI], [43.5, 0.0]]:
			k.stall(Vector3(x, 0, row[0]), row[1], Kit.CLOTH[i % Kit.CLOTH.size()])
			i += 1
	# Halle couverte au bout de l'allée.
	k.pavilion(Vector3(59, 0, 30), PI * 0.5, 10.0, 6.0, 4.0, Kit.ROOF_RED)
	for x in [21.0, 33.5, 47.5]:
		for zs in [-1, 1]:
			k.lantern_post(Vector3(x, 0, 30 + zs * 2.6))
	for x in [28.0, 42.0]:
		k.banner(Vector3(x, 5.5, 30), PI * 0.5, 3.0, Kit.CLOTH[int(x) % 5])

# --- Niveau 2 : Quartier des Nobles ----------------------------------------------

func _noble_quarter() -> void:
	var y := MID_Y
	var w := HALF_W * 2.0 - 4.0
	k.box(null, Vector3(0, (BASE_Y + y) * 0.5, -58), Vector3(w, y - BASE_Y, 92), Kit.STONE_DARK)
	k.box(null, Vector3(0, y + 0.02, -58), Vector3(w - 1, 0.05, 91), Kit.PAVING, false)
	k.box(null, Vector3(0, y - 0.6, -11.95), Vector3(w, 0.5, 0.2), Kit.LACQUER, false)
	k.box(null, Vector3(0, y - 1.0, -11.9), Vector3(w, 0.15, 0.2), Kit.GOLD, false)
	# Balustrade avant : interrompue par l'escalier et par la terrasse à thé.
	k.balustrade(Vector3(-w * 0.5, y, -12.3), Vector3(-7.0, y, -12.3))
	k.balustrade(Vector3(7.0, y, -12.3), Vector3(28.0, y, -12.3))
	k.balustrade(Vector3(44.0, y, -12.3), Vector3(w * 0.5, y, -12.3))

	# Allée centrale de cyprès et portique.
	for z in range(-16, -40, -6):
		for xs in [-1, 1]:
			k.tree_tall(Vector3(xs * 8.0, y, z), 1.0, Color(0.30, 0.48, 0.28))
	k.gateway(Vector3(0, y, -38.0), 0.0, 9.0, 7.5)
	# Résidences nobles à cour carrée (ouest et arrière).
	k.compound(Vector3(-23, y, -27), 0.0, 22, 20, Kit.ROOF_RED)
	k.compound(Vector3(-48, y, -27), 0.0, 22, 20, Kit.ROOF_TEAL)
	k.compound(Vector3(-23, y, -50), 0.0, 20, 14, Kit.ROOF_TEAL)
	k.compound(Vector3(-50, y, -62), 0.0, 22, 20, Kit.ROOF_RED)
	k.compound(Vector3(-50, y, -88), 0.0, 22, 22, Kit.ROOF_TEAL)
	# Pagode-repère (arrière est), visible depuis toute la ville basse.
	k.pagoda(Vector3(50, y, -84), 8.0, 6, Kit.ROOF_TEAL)

	# Escalier vers le palais.
	k.stairs(Vector3(0, y, -42.0), 0.0, 10.0, 16.0, UP_Y - MID_Y)

## Domaine de l'Est : grand pavillon, étang, entraînement des gardes,
## terrasse à thé en balcon sur la ville.
func _east_estate() -> void:
	var y := MID_Y
	# Enceinte du domaine (porte à l'ouest, face à l'allée des cyprès).
	k.wall_line(Vector3(14, y, -14), Vector3(14, y, -27))
	k.wall_line(Vector3(14, y, -35), Vector3(14, y, -62))
	k.wall_line(Vector3(14, y, -62), Vector3(62, y, -62))
	k.wall_line(Vector3(62, y, -14), Vector3(62, y, -62))
	k.gateway(Vector3(14, y, -31), PI * 0.5, 6.0, 6.5)

	# Grand pavillon (deux niveaux) au fond du domaine.
	k.hall(Vector3(40, y, -51), 0.0, 22, 12, 6.0, Kit.ROOF_TEAL, 2)
	for xs in [-1, 1]:
		k.lantern_post(Vector3(40 + xs * 6.0, y, -41.5))

	# Étang avec pavillon d'eau.
	k.pond(Vector3(26, y, -26), Vector2(13, 14))
	k.pavilion(Vector3(36.0, y, -24), PI * 0.5, 4.0, 4.0, 3.2, Kit.ROOF_RED)
	k.tree_round(Vector3(19, y, -36), 1.0, Color(0.88, 0.62, 0.22))
	k.tree_tall(Vector3(34, y, -34), 0.9, Color(0.30, 0.48, 0.28))

	# Terrain d'entraînement des gardes.
	k.box(null, Vector3(52, y + 0.03, -27), Vector3(16, 0.06, 20), Kit.SAND, false)
	for z in [-17.5, -36.5]:
		for x in range(45, 60, 3):
			k.cylinder(null, Vector3(x, y + 0.5, z), 0.08, 0.1, 1.0, Kit.WOOD, 6)
		k.box(null, Vector3(52, y + 0.85, z), Vector3(14, 0.1, 0.1), Kit.WOOD, false)
	for p in [Vector3(49, y, -24), Vector3(53, y, -24), Vector3(57, y, -24), Vector3(51, y, -30), Vector3(55, y, -30)]:
		k.dummy(p)
	k.weapon_rack(Vector3(60.0, y, -22), -PI * 0.5)
	k.weapon_rack(Vector3(60.0, y, -32), -PI * 0.5)
	k.banner(Vector3(45.0, y + 5.0, -17.5), 0.0, 3.5, Kit.LACQUER)
	k.cylinder(null, Vector3(45.0, y + 2.6, -17.5), 0.08, 0.08, 5.2, Kit.WOOD, 6)

	# Terrasse à thé : balcon en surplomb de la ville basse, sur colonnes.
	var bx := 36.0
	k.box(null, Vector3(bx, y - 0.25, -7.5), Vector3(16, 0.5, 9), Kit.WOOD.lightened(0.1))
	k.box(null, Vector3(bx, y - 0.6, -3.0), Vector3(16.4, 0.3, 0.4), Kit.LACQUER, false)
	for x in [-7.5, -2.5, 2.5, 7.5]:
		k.cylinder(null, Vector3(bx + x, (y - 0.5) * 0.5, -3.5), 0.3, 0.35, y - 0.5, Kit.LACQUER, 8, true)
	k.balustrade(Vector3(bx - 8, y, -3.3), Vector3(bx + 8, y, -3.3))
	k.balustrade(Vector3(bx - 7.8, y, -3.3), Vector3(bx - 7.8, y, -12.3))
	k.balustrade(Vector3(bx + 7.8, y, -3.3), Vector3(bx + 7.8, y, -12.3))
	k.pavilion(Vector3(bx, y, -7.5), 0.0, 6.0, 4.5, 3.2, Kit.ROOF_GOLD)
	k.box(null, Vector3(bx, y + 0.8, -7.5), Vector3(1.6, 0.35, 1.0), Kit.WOOD)          # table basse
	for o in [Vector3(-1.4, 0, 0), Vector3(1.4, 0, 0), Vector3(0, 0, -1.1)]:
		k.box(null, Vector3(bx, y + 0.6, -7.5) + o, Vector3(0.7, 0.12, 0.7), Kit.LACQUER, false)  # coussins
	k.cylinder(null, Vector3(bx, y + 1.05, -7.5), 0.12, 0.15, 0.2, Kit.PLASTER, 8)       # théière

# --- Niveau 3 : terrasse du palais ------------------------------------------------

func _palace_terrace() -> void:
	var y := UP_Y
	k.box(null, Vector3(0, (BASE_Y + y) * 0.5, -80), Vector3(68, y - BASE_Y, 44), Kit.STONE_DARK)
	k.box(null, Vector3(0, y + 0.02, -80), Vector3(67, 0.05, 43), Kit.STONE, false)
	k.box(null, Vector3(0, y - 0.6, -57.95), Vector3(68, 0.5, 0.2), Kit.LACQUER, false)
	k.box(null, Vector3(0, y - 1.0, -57.9), Vector3(68, 0.15, 0.2), Kit.GOLD, false)
	k.balustrade(Vector3(-34, y, -58.3), Vector3(-6.0, y, -58.3))
	k.balustrade(Vector3(6.0, y, -58.3), Vector3(34, y, -58.3))
	k.balustrade(Vector3(-33.7, y, -58.3), Vector3(-33.7, y, -101.7))
	k.balustrade(Vector3(33.7, y, -58.3), Vector3(33.7, y, -101.7))

	k.hall(Vector3(0, y, -84), 0.0, 26, 14, 7.0, Kit.ROOF_GOLD, 2)
	for xs in [-1, 1]:
		k.hall(Vector3(xs * 22, y, -73), -xs * PI * 0.5, 12, 6, 4.5, Kit.ROOF_RED)
		k.pagoda(Vector3(xs * 26, y, -95), 6.0, 3, Kit.ROOF_RED)
		k.banner(Vector3(xs * 4.5, y + 6.4, -68.0), 0.0, 5.0, Kit.LACQUER)
		k.tree_tall(Vector3(xs * 12, y, -64), 1.2, Color(0.28, 0.45, 0.26))
		k.lantern_post(Vector3(xs * 6.5, y, -62))
	k.gateway(Vector3(0, y, -64), 0.0, 8.0, 8.0)

# --- Zones nommées (quêtes) ----------------------------------------------------

func _zones() -> void:
	_zone("ville_basse", Vector3(0, 0, 29), Vector3(HALF_W * 2, 14, 82))
	_zone("porte_sud", Vector3(0, 0, 64), Vector3(16, 10, 12))
	_zone("place_fontaine", FOUNTAIN, Vector3(28, 10, 28))
	_zone("grand_marche", Vector3(40, 0, 30), Vector3(46, 10, 34))
	_zone("quartier_nobles", Vector3(0, MID_Y, -58), Vector3(HALF_W * 2, 10, 92))
	_zone("domaine_est", Vector3(38, MID_Y, -37), Vector3(48, 10, 50))
	_zone("grand_pavillon", Vector3(40, MID_Y, -49), Vector3(28, 10, 18))
	_zone("etang_est", Vector3(28, MID_Y, -26), Vector3(18, 10, 18))
	_zone("terrain_entrainement", Vector3(52, MID_Y, -27), Vector3(16, 10, 20))
	_zone("terrasse_the", Vector3(36, MID_Y, -7.5), Vector3(16, 10, 9))
	_zone("palais", Vector3(0, UP_Y, -80), Vector3(68, 12, 44))

func _zone(id: String, center: Vector3, size: Vector3) -> void:
	var area := Area3D.new()
	area.name = "Zone_" + id
	area.position = center + Vector3(0, size.y * 0.5, 0)
	area.monitorable = false
	area.set_meta("zone_id", id)
	area.set_meta("label", ZONES[id])
	area.add_to_group("zones")
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	area.add_child(col)
	var volume := size.x * size.y * size.z
	area.body_entered.connect(func(b): if b.has_method("enter_zone"): b.enter_zone(id, volume))
	area.body_exited.connect(func(b): if b.has_method("exit_zone"): b.exit_zone(id))
	add_child(area)
