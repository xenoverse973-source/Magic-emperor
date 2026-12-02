extends Node3D
## MÉTÉO RÉGIONALE.
##
## Le temps n'est pas le même partout : des CELLULES d'averse ou d'orage se
## forment, dérivent avec le vent puis se dissipent. Tout en découle :
##   - Nuages voxel à 320-470 m d'altitude (petits cumulus par beau temps, masses
##     sombres sur les cellules). Vus d'en haut (vol), on voit la pluie dessous :
##     rideaux de pluie, éclairs, sol mouillé, flaques.
##   - Pluie autour de la caméra (sauf au-dessus des nuages ou sous un toit),
##     inclinée par le vent, éclaboussures au sol.
##   - CARTE D'HUMIDITÉ du monde (1 pixel = 32 m) : r = humidité du sol (monte
##     sous la pluie, sèche ensuite), g = pluie actuelle, b = eau accumulée
##     (flaques, seulement après une forte pluie qui dure). Lue par le shader wet.gd.
##   - VENT : direction et force qui varient lentement, rafales ; plus fort près
##     des orages. Fait bouger vêtements et cheveux (character.gd), arbres et herbes.
##   - LUMIÈRE : sous les nuages le soleil faiblit, le ciel grisaille, le brouillard
##     se resserre ; les lanternes s'allument quand il fait sombre ; éclairs.
##
## API : Weather.current, rain_at(p), wind_at(p), is_sheltered(p), wetness_at(p),
## set_preset("clair" | "venteux" | "pluie" | "averse" | "orage", centre),
## simulate(secondes). Touche F6 : fait défiler les préréglages autour du joueur.

const Wet := preload("res://scripts/world/wet.gd")

static var current: Node3D = null

const CLOUD_BASE := 320.0
const CLOUD_TOP := 470.0
const CLOUD_BLOCK := 26.0
const MAP_CELL := 32.0
const RAIN_BOX := Vector3(70, 40, 70)

var world
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var auto := true                  ## météo qui évolue seule (cellules aléatoires)
var time_scale := 1.0

var cells: Array = []             # {pos, vel, r, peak, age, life, storm, node}
var wind_dir := Vector2(1, 0.3).normalized()
var wind_base := 0.25             ## 0..1 (1 = vent fort, ~14 m/s)
var wind := Vector3.ZERO          ## vent actuel (m/s, rafales comprises) près de la caméra
var gust := 0.0

var local_rain := 0.0             ## pluie sur la caméra (0..1), lissée
var overcast := 0.0               ## couverture sur la caméra (0..1), lissée
var darkness := 0.0               ## 0 = plein jour, 1 = très sombre (lanternes)
var lightning_count := 0

var _t := 0.0
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _mw := 0
var _mh := 0
var _wet := PackedFloat32Array()
var _water := PackedFloat32Array()
var _rain := PackedFloat32Array()
var _row_t := PackedFloat32Array()
var _row := 0
var _img: Image
var _bytes := PackedByteArray()
var _tex: ImageTexture
var _rain_fx: GPUParticles3D
var _splash_fx: GPUParticles3D
var _cumulus: Array = []          # nuages de beau temps : [noeud, vitesse propre]
var _cloud_mat: StandardMaterial3D
var _curtain_mat: ShaderMaterial
var _flash := 0.0
var _flash_light: DirectionalLight3D
var _next_bolt := 4.0
var _lamps: Array = []            # lumières réutilisées pour les lanternes proches
var _lantern_pos: Array = []
var _lamp_timer := 0.0
var _roofs := {}                  # cellule de 16 m -> [AABB]
var _base := {}                   # réglages d'ambiance par beau temps
var _preset_i := 0

# --- Mise en place ---------------------------------------------------------------------

func setup(w, environment: Environment, sun_light: DirectionalLight3D, sky: ProceduralSkyMaterial) -> void:
	world = w
	env = environment
	sun = sun_light
	sky_mat = sky
	current = self
	_rng.seed = 2026
	_noise.seed = 9
	_noise.frequency = 0.05
	_base = {
		"sun": sun.light_energy, "sun_col": sun.light_color, "amb": env.ambient_light_energy,
		"top": sky_mat.sky_top_color, "hor": sky_mat.sky_horizon_color, "ghor": sky_mat.ground_horizon_color,
		"fog_b": env.fog_depth_begin, "fog_e": env.fog_depth_end, "fog_c": env.fog_light_color,
		"sat": env.adjustment_saturation,
	}
	_setup_map()
	_setup_rain()
	_setup_clouds()
	_flash_light = DirectionalLight3D.new()
	_flash_light.rotation_degrees = Vector3(-80, 0, 0)
	_flash_light.light_color = Color(0.85, 0.88, 1.0)
	_flash_light.light_energy = 0.0
	_flash_light.visible = false
	add_child(_flash_light)
	_setup_lanterns()
	_find_shelters.call_deferred()

func _setup_map() -> void:
	_mw = int(ceil((world.X1 - world.X0) / MAP_CELL))
	_mh = int(ceil((world.Z1 - world.Z0) / MAP_CELL))
	for a in [_wet, _water, _rain]:
		a.resize(_mw * _mh)
		a.fill(0.0)
	_row_t.resize(_mh)
	_row_t.fill(0.0)
	_bytes.resize(_mw * _mh * 3)
	_bytes.fill(0)
	_img = Image.create_from_data(_mw, _mh, false, Image.FORMAT_RGB8, _bytes)
	_tex = ImageTexture.create_from_image(_img)
	RenderingServer.global_shader_parameter_set("wet_map", _tex)
	RenderingServer.global_shader_parameter_set("wet_bounds", Vector4(world.X0, world.Z0, 1.0 / (_mw * MAP_CELL), 1.0 / (_mh * MAP_CELL)))

## Pluie : gouttes étirées autour de la caméra + éclaboussures au sol.
func _setup_rain() -> void:
	var drop := QuadMesh.new()
	drop.size = Vector2(0.035, 1.0)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.86, 0.89, 0.95, 0.55)
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	dm.billboard_keep_scale = true
	drop.material = dm
	_rain_fx = GPUParticles3D.new()
	_rain_fx.amount = 9000
	_rain_fx.lifetime = 1.6
	_rain_fx.draw_pass_1 = drop
	_rain_fx.visibility_aabb = AABB(-RAIN_BOX, RAIN_BOX * 2.0)
	_rain_fx.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(RAIN_BOX.x * 0.5, 1.0, RAIN_BOX.z * 0.5)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 2.0
	pm.initial_velocity_min = 22.0
	pm.initial_velocity_max = 26.0
	pm.gravity = Vector3(0, -6, 0)
	_rain_fx.process_material = pm
	_rain_fx.amount_ratio = 0.0
	_rain_fx.preprocess = 1.6      # déjà en train de tomber quand la pluie commence
	_rain_fx.emitting = false
	add_child(_rain_fx)
	var sp := QuadMesh.new()
	sp.size = Vector2(0.18, 0.12)
	var sm := dm.duplicate() as StandardMaterial3D
	sm.albedo_color = Color(0.85, 0.88, 0.95, 0.45)
	sp.material = sm
	_splash_fx = GPUParticles3D.new()
	_splash_fx.amount = 1600
	_splash_fx.lifetime = 0.22
	_splash_fx.draw_pass_1 = sp
	_splash_fx.local_coords = false
	_splash_fx.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 10, 60))
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spm.emission_box_extents = Vector3(24, 0.05, 24)
	spm.direction = Vector3(0, 1, 0)
	spm.spread = 35.0
	spm.initial_velocity_min = 0.8
	spm.initial_velocity_max = 1.6
	spm.gravity = Vector3(0, -9.8, 0)
	spm.scale_min = 0.6
	spm.scale_max = 1.3
	_splash_fx.process_material = spm
	_splash_fx.amount_ratio = 0.0
	_splash_fx.emitting = false
	add_child(_splash_fx)

func _setup_clouds() -> void:
	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.vertex_color_use_as_albedo = true
	_cloud_mat.roughness = 1.0
	_cloud_mat.emission_enabled = true
	_cloud_mat.emission = Color(0.0, 0.0, 0.0)
	_curtain_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CURTAIN_SHADER
	_curtain_mat.shader = sh
	# Cumulus de beau temps dispersés sur tout le monde.
	for i in 46:
		var p := Vector2(_rng.randf_range(world.X0, world.X1), _rng.randf_range(world.Z0, world.Z1))
		var n := _cloud_mass(_rng.randf_range(60.0, 150.0), 0.0, _rng.randi())
		n.position = Vector3(p.x, CLOUD_BASE + _rng.randf_range(0.0, 60.0), p.y)
		add_child(n)
		_cumulus.append([n, _rng.randf_range(0.7, 1.3)])

## Masse nuageuse en cubes (voxel), rayon r. storm = 0 (blanc) .. 1 (orage).
func _cloud_mass(r: float, storm: float, seed_v: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 0.012
	var xf := []
	var cols := []
	var n := int(r / CLOUD_BLOCK) + 1
	var layers := 2 + int(storm * 3.0)
	var towers := FastNoiseLite.new()
	towers.seed = seed_v + 1
	towers.frequency = 0.008
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var p := Vector2(i, j) * CLOUD_BLOCK
			var d := p.length() / r + noise.get_noise_2d(p.x, p.y) * 0.45
			if d > 1.0:
				continue
			# Trouées : on voit le sol et la pluie à travers (surtout au bord).
			if noise.get_noise_2d(p.x * 2.3 + 500.0, p.y * 2.3) > 0.42 - d * 0.25:
				continue
			var tower := maxf(0.0, towers.get_noise_2d(p.x, p.y)) * (4.0 + storm * 5.0) * (1.0 - d)
			var h := int(round((1.0 - d) * layers + tower + rng.randf_range(-0.6, 0.6)))
			var top := maxi(h, 1)
			for k in range(0, top):
				var y := k * CLOUD_BLOCK * 0.8
				var t := float(k) / maxf(top - 1, 1.0)
				# Dessous gris (sombre sous l'orage), sommets blancs.
				var under := Color(0.62, 0.64, 0.70).lerp(Color(0.28, 0.29, 0.33), storm)
				var c := under.lerp(Color(0.97, 0.97, 1.0), clampf(t * 1.3, 0.0, 1.0))
				var s := CLOUD_BLOCK * rng.randf_range(0.9, 1.6)
				xf.append(Transform3D(Basis().scaled(Vector3(s, s * 0.8, s)), Vector3(p.x + rng.randf_range(-4, 4), y, p.y + rng.randf_range(-4, 4))))
				cols.append(c)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.material = _cloud_mat
	mm.mesh = bm
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

const CURTAIN_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float intensity = 1.0;
uniform float height = 320.0;
global uniform float weather_time;
global uniform vec4 weather_wind;
varying vec3 lpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { lpos = VERTEX; }
void fragment() {
	float a = atan(lpos.z, lpos.x) * 60.0;
	float col = floor(a);
	float speed = 0.6 + hash(vec2(col, 1.0)) * 0.5;
	float v = fract(lpos.y / 40.0 + weather_time * speed + hash(vec2(col, 2.0)));
	float streak = smoothstep(0.0, 0.25, v) * (1.0 - smoothstep(0.35, 0.55, v));
	float h = clamp(lpos.y / height + 0.5, 0.0, 1.0);
	float fade = smoothstep(0.0, 0.12, h) * (1.0 - smoothstep(0.85, 1.0, h));
	ALBEDO = vec3(0.62, 0.65, 0.72);
	float edge = pow(abs(dot(NORMAL, VIEW)), 1.5);   // bords du rideau estompés
	ALPHA = intensity * fade * edge * (0.22 + 0.25 * streak);
}
"""

## Lanternes : quelques vraies lumières, réattribuées aux lanternes les plus proches.
func _setup_lanterns() -> void:
	for i in 20:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.70, 0.38)
		l.omni_range = 11.0
		l.light_energy = 0.0
		l.visible = false
		l.shadow_enabled = false
		add_child(l)
		_lamps.append(l)

## Toits : une surface sous un toit n'est jamais mouillée (intérieurs).
func _find_shelters() -> void:
	for n in get_tree().get_nodes_in_group("lantern_posts"):
		_lantern_pos.append((n as Node3D).global_position + Vector3(0, 3.05, 0))
	for r in get_tree().get_nodes_in_group("roofs"):
		var mi := r as MeshInstance3D
		var bb: AABB = mi.global_transform * mi.get_aabb()
		for cx in range(int(floor(bb.position.x / 16.0)), int(floor(bb.end.x / 16.0)) + 1):
			for cz in range(int(floor(bb.position.z / 16.0)), int(floor(bb.end.z / 16.0)) + 1):
				var key := Vector2i(cx, cz)
				if not _roofs.has(key):
					_roofs[key] = []
				_roofs[key].append(bb)
	var count := 0
	for mi in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
		var m = mi.material_override
		if not (m is ShaderMaterial) or mi.is_in_group("roofs"):
			continue
		var bb: AABB = mi.global_transform * mi.get_aabb()
		if _under_roof(bb.get_center() * Vector3(1, 0, 1) + Vector3(0, bb.end.y, 0)):
			mi.material_override = Wet.sheltered_twin(m)
			count += 1
	set_meta("sheltered_meshes", count)

func _under_roof(p: Vector3) -> bool:
	for bb in _roofs.get(Vector2i(int(floor(p.x / 16.0)), int(floor(p.z / 16.0))), []):
		if p.x > bb.position.x + 0.3 and p.x < bb.end.x - 0.3 and p.z > bb.position.z + 0.3 and p.z < bb.end.z - 0.3 and bb.end.y > p.y - 0.1:
			return true
	return false

## Abrité de la pluie (toit, plafond, pont…) au point p ?
func is_sheltered(p: Vector3) -> bool:
	if _under_roof(p):
		return true
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3(0, 60, 0))
	q.collision_mask = 1
	return not space.intersect_ray(q).is_empty()

# --- Requêtes ---------------------------------------------------------------------------

func _cell_rain(c: Dictionary, p: Vector2) -> float:
	var d := p.distance_to(c.pos)
	if d > c.r:
		return 0.0
	var env_t := clampf(c.age / 25.0, 0.0, 1.0) * clampf((c.life - c.age) / 40.0, 0.0, 1.0)
	return c.peak * env_t * (1.0 - smoothstep(c.r * 0.55, c.r, d))

## Intensité de la pluie (0..1) au sol en p (x, z).
func rain_at(p: Vector2) -> float:
	var r := 0.0
	for c in cells:
		r = maxf(r, _cell_rain(c, p))
	return r

## Couverture nuageuse (0..1) : déborde un peu de la zone de pluie.
func cover_at(p: Vector2) -> float:
	var o := 0.0
	for c in cells:
		var d := p.distance_to(c.pos)
		var env_t := clampf(c.age / 25.0, 0.0, 1.0) * clampf((c.life - c.age) / 40.0, 0.0, 1.0)
		o = maxf(o, env_t * (0.45 + 0.55 * c.peak) * (1.0 - smoothstep(c.r * 0.8, c.r * 1.35, d)))
	return o

## Vent (m/s) en p, rafales comprises.
func wind_at(p: Vector2) -> Vector3:
	var storm := 0.0
	for c in cells:
		if c.storm:
			storm = maxf(storm, _cell_rain(c, p))
	var s := clampf(wind_base + storm * 0.45, 0.0, 1.0)
	var g := clampf(_noise.get_noise_2d(_t * 4.0 + p.x * 0.01, p.y * 0.01) * 0.5 + 0.5, 0.0, 1.0)
	var speed := (s * 0.75 + s * g * 0.6) * 14.0
	return Vector3(wind_dir.x, 0, wind_dir.y) * speed

## Humidité du sol (0..1) en p.
func wetness_at(p: Vector2) -> float:
	var i := clampi(int((p.x - world.X0) / MAP_CELL), 0, _mw - 1)
	var j := clampi(int((p.y - world.Z0) / MAP_CELL), 0, _mh - 1)
	return _wet[j * _mw + i]

func puddles_at(p: Vector2) -> float:
	var i := clampi(int((p.x - world.X0) / MAP_CELL), 0, _mw - 1)
	var j := clampi(int((p.y - world.Z0) / MAP_CELL), 0, _mh - 1)
	return _water[j * _mw + i]

# --- Contrôle ---------------------------------------------------------------------------

## Fait naître une cellule de pluie (peak 0..1) de rayon r autour de p.
func add_cell(p: Vector2, r: float, peak: float, storm := false, life := 600.0, grown := false) -> Dictionary:
	var c := {"pos": p, "vel": wind_dir * (2.0 + wind_base * 6.0), "r": r, "peak": peak, "age": 30.0 if grown else 0.0,
		"life": life, "storm": storm, "node": null}
	var n := Node3D.new()
	n.position = Vector3(p.x, 0, p.y)
	var cloud := _cloud_mass(r * 1.15, clampf(peak * (1.0 if storm else 0.7), 0.0, 1.0), _rng.randi())
	cloud.position.y = CLOUD_BASE
	n.add_child(cloud)
	for k in [0.72, 0.45]:
		var cm := CylinderMesh.new()
		cm.top_radius = r * k
		cm.bottom_radius = r * k
		cm.height = CLOUD_BASE
		cm.cap_top = false
		cm.cap_bottom = false
		cm.radial_segments = 48
		cm.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = _curtain_mat.duplicate()
		mi.position.y = CLOUD_BASE * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("curtain", true)
		n.add_child(mi)
	add_child(n)
	c.node = n
	cells.append(c)
	return c

func clear_cells() -> void:
	for c in cells:
		c.node.queue_free()
	cells.clear()

const PRESETS := ["clair", "venteux", "pluie", "averse", "orage"]

## Change le temps autour de centre (x, z). Les cellules sont déjà formées.
func set_preset(name: String, centre: Vector2) -> void:
	clear_cells()
	auto = false
	match name:
		"clair":
			wind_base = 0.15
		"venteux":
			wind_base = 0.8
		"pluie":
			wind_base = 0.3
			add_cell(centre, 900.0, 0.5, false, 900.0, true)
		"averse":
			wind_base = 0.45
			add_cell(centre, 750.0, 0.85, false, 900.0, true)
		"orage":
			wind_base = 0.6
			add_cell(centre, 850.0, 1.0, true, 900.0, true)
	for c in cells:
		c.vel = Vector2.ZERO        # le préréglage reste centré là où on l'a demandé

## Avance la météo de s secondes d'un coup (tests, débogage).
func simulate(seconds: float, step := 6.0) -> void:
	var t := 0.0
	while t < seconds:
		_step_cells(step)
		_t += step
		for j in _mh:
			_update_row(j, step)
		t += step
	_upload()

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_F6:
		_preset_i = (_preset_i + 1) % PRESETS.size()
		var cam := get_viewport().get_camera_3d()
		var p := Vector2(cam.global_position.x, cam.global_position.z) if cam else Vector2.ZERO
		set_preset(PRESETS[_preset_i], p)
		print("[Météo] ", PRESETS[_preset_i])

# --- Évolution ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if world == null:
		return
	var dt := delta * time_scale
	_t += dt
	RenderingServer.global_shader_parameter_set("weather_time", _t)
	# Vent : la direction tourne lentement, la force ondule.
	var drift := _noise.get_noise_1d(_t * 0.002) * 0.6
	wind_dir = Vector2.from_angle(0.3 + drift)
	if auto:
		wind_base = clampf(0.3 + _noise.get_noise_1d(_t * 0.004 + 100.0) * 0.5, 0.05, 1.0)
	_step_cells(dt)
	if auto:
		_auto_spawn(dt)
	# Carte d'humidité : quelques lignes par image.
	for k in 8:
		var j := _row
		_update_row(j, _t - _row_t[j])
		_row_t[j] = _t
		_row = (_row + 1) % _mh
	_upload()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var c2 := Vector2(cp.x, cp.z)
	wind = wind_at(c2)
	gust = clampf(_noise.get_noise_2d(_t * 4.0 + c2.x * 0.01, c2.y * 0.01) * 0.5 + 0.5, 0.0, 1.0)
	var w2 := Vector2(wind.x, wind.z)
	RenderingServer.global_shader_parameter_set("weather_wind", Vector4(wind_dir.x, wind_dir.y, clampf(w2.length() / 14.0, 0.0, 1.0), gust))
	_update_local(cp, delta)
	_update_rain_fx(cp)
	_update_light(delta)
	_update_lightning(delta, cp)
	_update_clouds(dt)
	_lamp_timer -= delta
	if _lamp_timer <= 0.0:
		_lamp_timer = 0.5
		_update_lanterns(cp)

func _step_cells(dt: float) -> void:
	for c in cells.duplicate():
		c.age += dt
		c.pos += c.vel * dt
		c.node.position = Vector3(c.pos.x, 0, c.pos.y)
		var env_t := clampf(c.age / 25.0, 0.0, 1.0) * clampf((c.life - c.age) / 40.0, 0.0, 1.0)
		for ch in c.node.get_children():
			if ch.has_meta("curtain"):
				ch.material_override.set_shader_parameter("intensity", c.peak * env_t)
				ch.visible = env_t > 0.02
			else:
				ch.scale = Vector3.ONE * lerpf(0.4, 1.0, clampf(c.age / 25.0, 0.0, 1.0))
		if c.age > c.life:
			c.node.queue_free()
			cells.erase(c)

func _auto_spawn(dt: float) -> void:
	if cells.size() >= 3:
		return
	if _rng.randf() < dt / 240.0:     # une nouvelle cellule toutes les ~4 min en moyenne
		var p := Vector2(_rng.randf_range(world.X0, world.X1), _rng.randf_range(world.Z0, world.Z1))
		var storm := _rng.randf() < 0.25
		var c := add_cell(p, _rng.randf_range(500.0, 1000.0), _rng.randf_range(0.35, 1.0), storm, _rng.randf_range(300.0, 900.0))
		c.vel = wind_dir * (2.0 + wind_base * 6.0)

func _update_row(j: int, dt: float) -> void:
	if dt <= 0.0:
		return
	var z: float = world.Z0 + (j + 0.5) * MAP_CELL
	# Colonnes touchées par une cellule sur cette ligne (ailleurs : pas de pluie).
	var i_lo := _mw
	var i_hi := -1
	for c in cells:
		var dz := absf(z - c.pos.y)
		if dz < c.r:
			var dx := sqrt(c.r * c.r - dz * dz)
			i_lo = mini(i_lo, int((c.pos.x - dx - world.X0) / MAP_CELL))
			i_hi = maxi(i_hi, int((c.pos.x + dx - world.X0) / MAP_CELL) + 1)
	for i in _mw:
		var idx := j * _mw + i
		var r := 0.0
		if i >= i_lo and i <= i_hi:
			r = rain_at(Vector2(world.X0 + (i + 0.5) * MAP_CELL, z))
		elif _wet[idx] == 0.0 and _water[idx] == 0.0 and _rain[idx] == 0.0:
			continue
		_rain[idx] = r
		var w := _wet[idx]
		if r > 0.02:
			w = minf(1.0, w + r * dt / 12.0)                   # mouillé en ~12 s de forte pluie
		else:
			w = maxf(0.0, w - dt / 420.0 * (0.6 + wind_base))  # sèche en quelques minutes
		_wet[idx] = w
		var wa := _water[idx]
		if r > 0.55:
			wa = minf(1.0, wa + (r - 0.55) * dt / 90.0)         # flaques : forte pluie qui dure (~5 min)
		elif r < 0.2:
			wa = maxf(0.0, wa - dt / 600.0)
		_water[idx] = wa
		_bytes[idx * 3] = int(w * 255.0)
		_bytes[idx * 3 + 1] = int(r * 255.0)
		_bytes[idx * 3 + 2] = int(wa * 0.38 * 255.0)   # flaques : au plus ~1/3 du sol

func _upload() -> void:
	_img.set_data(_mw, _mh, false, Image.FORMAT_RGB8, _bytes)
	_tex.update(_img)

## Passe immédiatement à la météo du moment (pas de transition) : tests, téléportation.
func snap() -> void:
	_snap = true

var _snap := false

func _update_local(cp: Vector3, delta: float) -> void:
	var c2 := Vector2(cp.x, cp.z)
	var above := smoothstep(CLOUD_BASE - 10.0, CLOUD_TOP + 20.0, cp.y)   # au-dessus des nuages : soleil
	var target_rain := rain_at(c2) * (1.0 - smoothstep(CLOUD_BASE - 40.0, CLOUD_BASE, cp.y))
	var target_cover := cover_at(c2) * (1.0 - above)
	var k := 1.0 if _snap else clampf(delta * 0.8, 0.0, 1.0)
	_snap = false
	local_rain = lerpf(local_rain, target_rain, k)
	overcast = lerpf(overcast, target_cover, k)
	darkness = smoothstep(0.35, 0.95, overcast)

func _update_rain_fx(cp: Vector3) -> void:
	var sheltered := _under_roof(cp)
	var r := 0.0 if sheltered else local_rain
	_rain_fx.emitting = r > 0.01
	_rain_fx.amount_ratio = r
	var pm: ParticleProcessMaterial = _rain_fx.process_material
	pm.gravity = Vector3(wind.x * 0.9, -6.0, wind.z * 0.9)
	_rain_fx.global_position = cp + Vector3(-wind.x * 0.6, RAIN_BOX.y * 0.5, -wind.z * 0.6)
	var ground: float = world.height_at(cp.x, cp.z)
	_splash_fx.emitting = false     # les impacts sont rendus par les ondes dans les flaques
	_splash_fx.amount_ratio = r
	_splash_fx.global_position = Vector3(cp.x, ground + 0.05, cp.z)

func _update_light(_delta: float) -> void:
	var o := overcast
	sun.light_energy = lerpf(_base.sun, 0.42, o)
	sun.light_color = (_base.sun_col as Color).lerp(Color(0.72, 0.78, 0.88), o)
	sun.shadow_opacity = lerpf(1.0, 0.35, o)
	env.ambient_light_energy = lerpf(_base.amb, 0.62, o) + _flash * 1.2
	RenderingServer.global_shader_parameter_set("weather_sky", sky_mat.sky_horizon_color.lerp(sky_mat.sky_top_color, 0.35))
	var gray_top := Color(0.30, 0.33, 0.38)
	var gray_hor := Color(0.50, 0.52, 0.56)
	sky_mat.sky_top_color = (_base.top as Color).lerp(gray_top, o).lerp(Color(0.75, 0.78, 0.9), _flash * 0.7)
	sky_mat.sky_horizon_color = (_base.hor as Color).lerp(gray_hor, o).lerp(Color(0.85, 0.88, 0.95), _flash * 0.6)
	sky_mat.ground_horizon_color = (_base.ghor as Color).lerp(gray_hor.darkened(0.1), o)
	env.fog_depth_begin = lerpf(_base.fog_b, 60.0, local_rain)
	env.fog_depth_end = lerpf(_base.fog_e, 1100.0, maxf(local_rain, o * 0.4))
	env.fog_light_color = (_base.fog_c as Color).lerp(Color(0.52, 0.55, 0.60), o)
	env.adjustment_saturation = lerpf(_base.sat, 0.78, o)
	_cloud_mat.emission = Color(0.55, 0.58, 0.75) * _flash * 0.8

func _update_lightning(delta: float, cp: Vector3) -> void:
	_flash = maxf(0.0, _flash - delta * 6.0)
	_flash_light.visible = _flash > 0.01
	_flash_light.light_energy = _flash * 2.2
	var storm: Dictionary = {}
	for c in cells:
		if c.storm and c.age > 20.0 and (storm.is_empty() or c.peak > storm.peak):
			storm = c
	if storm.is_empty():
		return
	_next_bolt -= delta
	if _next_bolt > 0.0:
		return
	_next_bolt = _rng.randf_range(5.0, 16.0)
	var p: Vector2 = storm.pos + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, storm.r * 0.6)
	strike(p)
	var d := Vector2(cp.x, cp.z).distance_to(p)
	_flash = clampf(1.4 - d / 2500.0, 0.25, 1.0)

## Éclair entre la base des nuages et le sol en p.
func strike(p: Vector2) -> void:
	lightning_count += 1
	var ground: float = world.height_at(p.x, p.y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(p.x, CLOUD_BASE, p.y)]
	var y := CLOUD_BASE
	while y > ground:
		y -= _rng.randf_range(12.0, 28.0)
		var prev: Vector3 = pts[-1]
		pts.append(Vector3(prev.x + _rng.randf_range(-9, 9), maxf(y, ground), prev.z + _rng.randf_range(-9, 9)))
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		for side in [Vector3(1.2, 0, 0), Vector3(0, 0, 1.2)]:
			st.add_vertex(a - side)
			st.add_vertex(a + side)
			st.add_vertex(b + side)
			st.add_vertex(a - side)
			st.add_vertex(b + side)
			st.add_vertex(b - side)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.92, 0.94, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	get_tree().create_timer(0.18).timeout.connect(mi.queue_free)

func _update_clouds(dt: float) -> void:
	var v := wind_dir * (2.0 + wind_base * 6.0) * dt
	for e in _cumulus:
		var n: Node3D = e[0]
		n.position.x += v.x * e[1]
		n.position.z += v.y * e[1]
		if n.position.x > world.X1 + 200.0:
			n.position.x = world.X0 - 200.0
		elif n.position.x < world.X0 - 200.0:
			n.position.x = world.X1 + 200.0
		if n.position.z > world.Z1 + 200.0:
			n.position.z = world.Z0 - 200.0
		elif n.position.z < world.Z0 - 200.0:
			n.position.z = world.Z1 + 200.0

func _update_lanterns(cp: Vector3) -> void:
	var on := darkness > 0.05
	if not on:
		for l in _lamps:
			l.visible = false
		return
	var near := _lantern_pos.duplicate()
	near.sort_custom(func(a, b): return a.distance_squared_to(cp) < b.distance_squared_to(cp))
	for i in _lamps.size():
		var l: OmniLight3D = _lamps[i]
		if i < near.size() and near[i].distance_to(cp) < 140.0:
			l.global_position = near[i]
			l.light_energy = darkness * 1.8
			l.visible = true
		else:
			l.visible = false
