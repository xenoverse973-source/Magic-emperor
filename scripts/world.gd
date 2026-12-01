extends Node3D
## Zone de test provisoire : une cour de clan en style stylisé/peint.
## Éléments en formes simples, à remplacer par les décors glTF.

const C_GROUND := Color(0.62, 0.42, 0.24)
const C_STONE := Color(0.62, 0.58, 0.52)
const C_PILLAR := Color(0.66, 0.16, 0.12)
const C_ROOF := Color(0.2, 0.32, 0.3)
const C_WOOD := Color(0.42, 0.27, 0.16)
const C_LEAF := Color(0.36, 0.55, 0.2)
const C_ROCK := Color(0.55, 0.4, 0.3)

var _mats := {}

func _ready() -> void:
	_environment()
	_ground()
	_plaza()
	_pavilion(Vector3(0, 0.3, -16))
	_walls()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7  # décor reproductible pour les tests
	for i in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(20, 38)
		_tree(Vector3(cos(a) * r, 0, sin(a) * r), rng.randf_range(0.8, 1.4))
	for i in 10:
		var a := rng.randf() * TAU
		var r := rng.randf_range(12, 40)
		_rock(Vector3(cos(a) * r, 0, sin(a) * r), rng.randf_range(0.6, 2.0), rng.randf() * TAU)
	_ramp(Vector3(10, 0, 6))

func _environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.5, 0.85)
	sky_mat.sky_horizon_color = Color(0.62, 0.8, 0.92)
	sky_mat.ground_horizon_color = Color(0.7, 0.6, 0.45)
	sky_mat.ground_bottom_color = Color(0.45, 0.35, 0.25)
	var sky := Sky.new(); sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	# Brouillard désactivé : en GL Compatibility il délavait toute l'image.
	var we := WorldEnvironment.new(); we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	add_child(sun)

func _ground() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var tex := NoiseTexture2D.new()
	tex.noise = noise; tex.seamless = true; tex.width = 256; tex.height = 256
	var grad := Gradient.new()
	grad.set_color(0, C_GROUND.darkened(0.12))
	grad.set_color(1, C_GROUND.lightened(0.1))
	tex.color_ramp = grad
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = Vector3(12, 12, 1)
	m.roughness = 1.0
	_static_box(Vector3(0, -0.5, 0), Vector3(120, 1, 120), m)

func _plaza() -> void:
	_static_box(Vector3(0, 0.15, -6), Vector3(18, 0.3, 26), _mat(C_STONE))
	for x in [-7, 7]:  # lanternes
		_static_box(Vector3(x, 0.9, 2), Vector3(0.5, 1.5, 0.5), _mat(C_STONE.darkened(0.2)))
		_box(Vector3(x, 1.9, 2), Vector3(0.8, 0.6, 0.8), _mat(Color(1, 0.75, 0.35)), true)

func _pavilion(o: Vector3) -> void:
	_static_box(o + Vector3(0, 0.4, 0), Vector3(12, 0.8, 8), _mat(C_STONE.darkened(0.1)))
	for x in [-5, -1.7, 1.7, 5]:
		for z in [-3, 3]:
			_static_box(o + Vector3(x, 2.8, z), Vector3(0.6, 4.0, 0.6), _mat(C_PILLAR))
	_static_box(o + Vector3(0, 2.8, -3.4), Vector3(10, 4.0, 0.3), _mat(C_WOOD))  # mur du fond
	_box(o + Vector3(0, 5.0, 0), Vector3(12.5, 0.5, 8.6), _mat(C_WOOD), false)
	# Toit en prisme, débordant fortement (silhouette massive).
	var roof := PrismMesh.new(); roof.size = Vector3(15, 2.6, 11)
	var mi := MeshInstance3D.new(); mi.mesh = roof; mi.material_override = _mat(C_ROOF)
	mi.position = o + Vector3(0, 6.5, 0); add_child(mi)
	_box(o + Vector3(0, 7.85, 0), Vector3(15.6, 0.4, 0.6), _mat(C_PILLAR), false)
	for x in [-7.8, 7.8]:  # pointes relevées aux extrémités du faîte
		var tip := _box(o + Vector3(x, 8.3, 0), Vector3(0.5, 1.2, 0.5), _mat(C_PILLAR), false)
		tip.rotation.z = -0.5 * sign(x)

func _walls() -> void:
	var m := _mat(Color(0.85, 0.78, 0.66))
	var cap := _mat(C_ROOF)
	for spec in [[Vector3(0, 1.5, -26), Vector3(40, 3, 1)], [Vector3(-20, 1.5, -10), Vector3(1, 3, 32)], [Vector3(20, 1.5, -10), Vector3(1, 3, 32)]]:
		_static_box(spec[0], spec[1], m)
		_box(spec[0] + Vector3(0, 1.7, 0), spec[1] + Vector3(0.8, -2.6, 0.8), cap, false)

func _tree(p: Vector3, s: float) -> void:
	var trunk := CylinderMesh.new(); trunk.top_radius = 0.35 * s; trunk.bottom_radius = 0.6 * s; trunk.height = 3.5 * s
	_mesh_with_collision(trunk, p + Vector3(0, 1.75 * s, 0), _mat(C_WOOD))
	for k in 3:
		var sp := SphereMesh.new(); sp.radius = (2.2 - k * 0.4) * s; sp.height = sp.radius * 1.6
		sp.radial_segments = 8; sp.rings = 4
		var mi := MeshInstance3D.new(); mi.mesh = sp
		mi.material_override = _mat(C_LEAF.lightened(k * 0.08))
		mi.position = p + Vector3(0.4 * k - 0.4, (3.6 + k * 1.1) * s, 0.3 * k)
		add_child(mi)

func _rock(p: Vector3, s: float, rot: float) -> void:
	var b := _static_box(p + Vector3(0, 0.4 * s, 0), Vector3(1.6, 1.1, 1.3) * s, _mat(C_ROCK))
	b.rotation = Vector3(0.15, rot, 0.1)

func _ramp(p: Vector3) -> void:
	var b := _static_box(p + Vector3(0, 1.0, 0), Vector3(4, 0.4, 8), _mat(C_STONE))
	b.rotation.x = 0.28
	_static_box(p + Vector3(0, 1.0, -6.0), Vector3(4, 2.0, 4), _mat(C_STONE))

# --- utilitaires -----------------------------------------------------------

func _mat(c: Color) -> StandardMaterial3D:
	if _mats.has(c): return _mats[c]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	_mats[c] = m
	return m

func _box(pos: Vector3, size: Vector3, mat: Material, unshaded_glow: bool) -> MeshInstance3D:
	var bm := BoxMesh.new(); bm.size = size
	var mi := MeshInstance3D.new(); mi.mesh = bm; mi.position = pos
	if unshaded_glow:
		var g: StandardMaterial3D = mat.duplicate()
		g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = g
	else:
		mi.material_override = mat
	add_child(mi)
	return mi

func _static_box(pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new(); body.position = pos
	var bm := BoxMesh.new(); bm.size = size
	var mi := MeshInstance3D.new(); mi.mesh = bm; mi.material_override = mat
	var col := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = size; col.shape = sh
	body.add_child(mi); body.add_child(col)
	add_child(body)
	return body

func _mesh_with_collision(mesh: Mesh, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.position = pos; mi.material_override = mat
	add_child(mi)
	mi.create_convex_collision()
