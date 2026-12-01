extends Node3D
## Monde ouvert autour de la ville : 1,6 km x 1,6 km.
## Tout ce qu'on voit est réel et accessible : collines, montagnes, vallée,
## rivière (descend des montagnes du nord, longe la ville à l'est, passe au sud)
## et lac (sud-ouest). Les bords du monde sont des sommets très hauts.
##
## Le terrain est une grille de hauteurs (cellules de 4 m) découpée en morceaux
## (chunks) de 200 m, chacun avec son maillage et sa collision.

const Kit := preload("res://scripts/city/kit.gd")

const HALF := 800.0          # demi-taille du monde
const CELL := 4.0            # taille d'une cellule de terrain
const CHUNK := 50            # cellules par côté de morceau
const RIVER_HW := 7.0        # demi-largeur de la rivière
## Tracé de la rivière, de la source (nord) à l'embouchure (lac).
const RIVER_CTRL := [
	Vector2(165, -560), Vector2(140, -470), Vector2(128, -400), Vector2(124, -250),
	Vector2(130, -110), Vector2(136, 10), Vector2(124, 110), Vector2(80, 175),
	Vector2(0, 198), Vector2(-70, 212), Vector2(-120, 232), Vector2(-165, 262),
]
const LAKE_C := Vector2(-205, 285)
const LAKE_R := 78.0

var N := int(HALF * 2.0 / CELL)   # 400 cellules par côté
var heights := PackedFloat32Array()
var river_pts := PackedVector2Array()
var river_lvl := PackedFloat32Array()
var lake_level := 0.0
var _rdist := PackedFloat32Array()   # distance à la rivière par sommet
var _ridx := PackedInt32Array()      # échantillon de rivière le plus proche
var _noise_a := FastNoiseLite.new()
var _noise_b := FastNoiseLite.new()
var _noise_c := FastNoiseLite.new()
var k

func _ready() -> void:
	k = Kit.new(self)
	_noise_a.seed = 11
	_noise_a.frequency = 0.004
	_noise_b.seed = 23
	_noise_b.frequency = 0.0022
	_noise_b.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_noise_b.fractal_octaves = 4
	_noise_c.seed = 5
	_noise_c.frequency = 0.02
	_sky_and_light()
	_river_path()
	_river_distance_field()
	_heightfield()
	_terrain_chunks()
	_water()
	_roads_and_bridge()
	_viewpoint_shrine()

# --- Ambiance -------------------------------------------------------------------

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
	# Brume de distance uniquement (perspective atmosphérique) : ne touche pas le premier plan.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 350.0
	env.fog_depth_end = 2400.0
	env.fog_depth_curve = 2.0
	env.fog_density = 0.55
	env.fog_light_color = Color(0.86, 0.70, 0.70)
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24, 28, 0)
	sun.light_color = Color(1.0, 0.80, 0.58)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)

# --- Rivière ----------------------------------------------------------------------

func _river_path() -> void:
	var c := RIVER_CTRL
	for i in c.size() - 1:
		var p0: Vector2 = c[maxi(i - 1, 0)]
		var p1: Vector2 = c[i]
		var p2: Vector2 = c[i + 1]
		var p3: Vector2 = c[mini(i + 2, c.size() - 1)]
		var steps := int(p1.distance_to(p2) / 6.0) + 1
		for s in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			river_pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	river_pts.append(c[c.size() - 1])

## Distance de chaque sommet à la rivière, par "tampons" autour des échantillons.
func _river_distance_field() -> void:
	var cnt := (N + 1) * (N + 1)
	_rdist.resize(cnt)
	_rdist.fill(1e9)
	_ridx.resize(cnt)
	_ridx.fill(-1)
	var reach := 150.0
	var rc := int(reach / CELL)
	for si in river_pts.size():
		var p := river_pts[si]
		var ci := int((p.x + HALF) / CELL)
		var cj := int((p.y + HALF) / CELL)
		for i in range(maxi(ci - rc, 0), mini(ci + rc, N) + 1):
			var x := -HALF + i * CELL
			for j in range(maxi(cj - rc, 0), mini(cj + rc, N) + 1):
				var z := -HALF + j * CELL
				var d := Vector2(x, z).distance_to(p)
				var idx := i * (N + 1) + j
				if d < _rdist[idx]:
					_rdist[idx] = d
					_ridx[idx] = si

func _city_r(x: float, z: float) -> float:
	var dx := x / 108.0
	var dz := (z - 2.0) / 128.0
	return sqrt(dx * dx + dz * dz)

## Relief naturel, vallée de la rivière et cuvette du lac déjà "ouvertes".
func _natural(x: float, z: float, river_d: float) -> float:
	var r := _city_r(x, z)
	var lake_d := Vector2(x, z).distance_to(LAKE_C)
	var valley := minf(smoothstep(12.0, 110.0, river_d), smoothstep(LAKE_R, LAKE_R + 140.0, lake_d))
	var n1 := _noise_a.get_noise_2d(x, z) * 0.5 + 0.5
	var n2 := _noise_b.get_noise_2d(x, z) * 0.5 + 0.5
	var hills := smoothstep(1.25, 3.0, r) * 48.0 * (0.35 + 1.0 * n1)
	var mountains := smoothstep(3.0, 7.5, r) * 210.0 * (0.25 + 0.9 * n2)
	var edge := smoothstep(600.0, 795.0, maxf(absf(x), absf(z))) * 200.0
	var small := _noise_c.get_noise_2d(x, z) * 2.2 * smoothstep(1.05, 1.5, r)
	var h := (hills + mountains) * lerpf(0.12, 1.0, valley) + edge + small
	return lerpf(0.0, h, smoothstep(1.0, 1.22, r))   # ville aplanie à y=0

func _heightfield() -> void:
	var cnt := (N + 1) * (N + 1)
	heights.resize(cnt)
	for i in N + 1:
		var x := -HALF + i * CELL
		for j in N + 1:
			var z := -HALF + j * CELL
			heights[i * (N + 1) + j] = _natural(x, z, _rdist[i * (N + 1) + j])
	# Niveau d'eau : fond de vallée - 1,3 m, toujours décroissant vers l'aval.
	river_lvl.resize(river_pts.size())
	for si in river_pts.size():
		var p := river_pts[si]
		river_lvl[si] = _natural(p.x, p.y, 0.0) - 1.3
		if si > 0:
			river_lvl[si] = minf(river_lvl[si], river_lvl[si - 1] - 0.02)
	lake_level = river_lvl[river_lvl.size() - 1]
	# Creusement : lit de la rivière + berges, cuvette du lac + rives.
	for i in N + 1:
		var x := -HALF + i * CELL
		for j in N + 1:
			var z := -HALF + j * CELL
			var idx := i * (N + 1) + j
			var h := heights[idx]
			var d := _rdist[idx]
			if _ridx[idx] >= 0 and d < RIVER_HW + 14.0:
				var lvl := river_lvl[_ridx[idx]]
				if d < RIVER_HW:
					h = minf(h, lvl - 2.2 * (1.0 - pow(d / RIVER_HW, 2.0)) - 0.2)
				else:
					h = lerpf(minf(h, lvl + 0.4), h, smoothstep(RIVER_HW, RIVER_HW + 14.0, d))
			var ld := Vector2(x, z).distance_to(LAKE_C)
			var ang := atan2(z - LAKE_C.y, x - LAKE_C.x)
			var lr := LAKE_R * (1.0 + 0.16 * sin(3.0 * ang + 1.0) + 0.08 * sin(5.0 * ang))
			if ld < lr:
				h = minf(h, lake_level - 0.3 - 6.0 * (1.0 - pow(ld / lr, 2.0)))
			elif ld < lr + 30.0:
				h = lerpf(minf(h, lake_level + 0.4), h, smoothstep(lr, lr + 30.0, ld))
			heights[idx] = h

## Hauteur du terrain (interpolée) en un point du monde.
func height_at(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0.0, N - 0.001)
	var fz := clampf((z + HALF) / CELL, 0.0, N - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[i * (N + 1) + j]
	var h10 := heights[(i + 1) * (N + 1) + j]
	var h01 := heights[i * (N + 1) + j + 1]
	var h11 := heights[(i + 1) * (N + 1) + j + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

# --- Maillage du terrain par morceaux ---------------------------------------------

func _terrain_chunks() -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	var chunks := N / CHUNK
	for ci in chunks:
		for cj in chunks:
			_chunk(ci * CHUNK, cj * CHUNK, m)

func _chunk(i0: int, j0: int, mat: Material) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idxs := PackedInt32Array()
	var faces := PackedVector3Array()
	var w := CHUNK + 1
	for a in w:
		var i := i0 + a
		for b in w:
			var j := j0 + b
			var h := heights[i * (N + 1) + j]
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			verts.append(Vector3(x, h, z))
			var hl := heights[maxi(i - 1, 0) * (N + 1) + j]
			var hr := heights[mini(i + 1, N) * (N + 1) + j]
			var hd := heights[i * (N + 1) + maxi(j - 1, 0)]
			var hu := heights[i * (N + 1) + mini(j + 1, N)]
			var nrm := Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			norms.append(nrm)
			cols.append(_ground_color(x, z, h, nrm.y, i * (N + 1) + j))
	for a in CHUNK:
		for b in CHUNK:
			var v0 := a * w + b
			var v1 := (a + 1) * w + b
			var v2 := (a + 1) * w + b + 1
			var v3 := a * w + b + 1
			idxs.append_array([v0, v1, v2, v0, v2, v3])
			faces.append_array([verts[v0], verts[v1], verts[v2], verts[v0], verts[v2], verts[v3]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idxs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	col.shape = sh
	body.add_child(col)
	add_child(body)

func _ground_color(x: float, z: float, h: float, ny: float, idx: int) -> Color:
	var grass := Color(0.38, 0.52, 0.22).lerp(Color(0.48, 0.55, 0.24), _noise_c.get_noise_2d(x * 0.5, z * 0.5) * 0.5 + 0.5)
	var dirt := Color(0.55, 0.46, 0.33)
	var rock := Color(0.55, 0.47, 0.40)
	var snow := Color(0.80, 0.78, 0.80)
	var sand := Color(0.72, 0.63, 0.46)
	if _city_r(x, z) < 1.03:
		return dirt
	var c := grass
	if (_ridx[idx] >= 0 and _rdist[idx] < RIVER_HW + 4.0) or (Vector2(x, z).distance_to(LAKE_C) < LAKE_R * 1.3 and h < lake_level + 1.2):
		c = sand
	if ny < 0.78:
		c = c.lerp(rock, smoothstep(0.78, 0.6, ny))
	if h > 170.0:
		c = c.lerp(snow, smoothstep(170.0, 260.0, h) * 0.85)
	return c

# --- Eau : rivière et lac (+ zones d'eau pour la nage) --------------------------

func _water() -> void:
	var wm: Material = k.mat(Kit.WATER)
	# Ruban de la rivière.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := RIVER_HW + 2.0
	for si in river_pts.size() - 1:
		var a := river_pts[si]
		var b := river_pts[si + 1]
		var ta := (river_pts[mini(si + 1, river_pts.size() - 1)] - river_pts[maxi(si - 1, 0)]).normalized()
		var tb := (river_pts[mini(si + 2, river_pts.size() - 1)] - river_pts[si]).normalized()
		var na := Vector2(-ta.y, ta.x) * hw
		var nb := Vector2(-tb.y, tb.x) * hw
		var ya := river_lvl[si]
		var yb := river_lvl[si + 1]
		var al := Vector3(a.x + na.x, ya, a.y + na.y)
		var ar := Vector3(a.x - na.x, ya, a.y - na.y)
		var bl := Vector3(b.x + nb.x, yb, b.y + nb.y)
		var br := Vector3(b.x - nb.x, yb, b.y - nb.y)
		Kit._tri(st, al, bl, br, Vector3.UP, Color.WHITE)
		Kit._tri(st, al, br, ar, Vector3.UP, Color.WHITE)
	var river := MeshInstance3D.new()
	river.mesh = st.commit()
	river.material_override = wm
	add_child(river)
	# Zones d'eau de la rivière (boîtes par tronçon).
	var step := 4
	for si in range(0, river_pts.size() - 1, step):
		var a := river_pts[si]
		var b := river_pts[mini(si + step, river_pts.size() - 1)]
		var lvl := (river_lvl[si] + river_lvl[mini(si + step, river_pts.size() - 1)]) * 0.5
		var mid := (a + b) * 0.5
		_water_area("riviere", Vector3(mid.x, lvl, mid.y), Vector3(RIVER_HW * 2.0, 8.0, a.distance_to(b) + 2.0), atan2(b.x - a.x, b.y - a.y), lvl)
	# Lac.
	var lake := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = LAKE_R * 1.35
	cm.bottom_radius = LAKE_R * 1.35
	cm.height = 0.02
	cm.radial_segments = 48
	lake.mesh = cm
	lake.material_override = wm
	lake.position = Vector3(LAKE_C.x, lake_level, LAKE_C.y)
	add_child(lake)
	_water_area("lac", Vector3(LAKE_C.x, lake_level, LAKE_C.y), Vector3(LAKE_R * 2.6, 12.0, LAKE_R * 2.6), 0.0, lake_level, true)

func _water_area(id: String, surface_center: Vector3, size: Vector3, rot_y: float, level: float, round := false) -> void:
	var area := Area3D.new()
	area.position = surface_center - Vector3(0, size.y * 0.5 - 0.3, 0)
	area.rotation.y = rot_y
	area.monitorable = false
	area.add_to_group("water")
	area.set_meta("zone_id", id)
	var col := CollisionShape3D.new()
	if round:
		var cs := CylinderShape3D.new()
		cs.radius = size.x * 0.5
		cs.height = size.y
		col.shape = cs
	else:
		var bs := BoxShape3D.new()
		bs.size = size
		col.shape = bs
	area.add_child(col)
	var vol := size.x * size.y * size.z
	var key := "%s_%d" % [id, get_child_count()]
	area.body_entered.connect(_on_water_entered.bind(key, level, id, vol))
	area.body_exited.connect(_on_water_exited.bind(key, id))
	add_child(area)

func _on_water_entered(b: Node3D, key: String, level: float, id: String, vol: float) -> void:
	if b.has_method("enter_water"):
		b.enter_water(key, level)
	if b.has_method("enter_zone"):
		b.enter_zone(id, vol)

func _on_water_exited(b: Node3D, key: String, id: String) -> void:
	if b.has_method("exit_water"):
		b.exit_water(key)
	if b.has_method("exit_zone"):
		b.exit_zone(id)

# --- Route et pont hors les murs ------------------------------------------------

## Point de la rivière le plus proche de x = 0 au sud de la ville (passage du pont).
func _bridge_site() -> Dictionary:
	var best := 0
	var best_ax := INF
	for si in river_pts.size():
		if river_pts[si].y > 150.0 and absf(river_pts[si].x) < best_ax:
			best_ax = absf(river_pts[si].x)
			best = si
	var t := (river_pts[mini(best + 1, river_pts.size() - 1)] - river_pts[maxi(best - 1, 0)]).normalized()
	return {"pos": river_pts[best], "tangent": t, "level": river_lvl[best]}

func _roads_and_bridge() -> void:
	var site := _bridge_site()
	var p: Vector2 = site.pos
	var tan: Vector2 = site.tangent
	var across := Vector2(-tan.y, tan.x)
	if across.y < 0:
		across = -across   # orienté vers le sud
	var lvl: float = site.level
	var deck_y := lvl + 3.2
	var half_len := RIVER_HW + 5.0
	var n: Node3D = k.node(null, Vector3(p.x, 0, p.y), atan2(across.x, across.y))
	# Tablier (collision) + rampes vers les berges.
	k.box(n, Vector3(0, deck_y - 0.2, 0), Vector3(7, 0.4, half_len * 2.0), Kit.STONE)
	var run := 14.0
	for s in [-1, 1]:
		var end: Vector2 = p + across * (half_len + run) * s
		var ground := height_at(end.x, end.y)
		var rise := deck_y - ground
		var mid_z: float = s * (half_len + run * 0.5)
		var ang: float = atan2(rise, run) * s
		var slope_len := sqrt(run * run + rise * rise) + 0.3
		k.collider(n, Vector3(0, ground + rise * 0.5 - 0.15, mid_z), Vector3(7, 0.3, slope_len), ang)  # dessus = ligne de pente
		var vis: Node3D = k.box(n, Vector3(0, ground + rise * 0.5 - 0.15, mid_z), Vector3(7, 0.3, slope_len), Kit.STONE, false)
		vis.rotation.x = ang
		# Remblai plein sous la rampe (on ne peut pas passer dessous).
		k.box(n, Vector3(0, (ground - 0.05 + lvl - 3.0) * 0.5, mid_z), Vector3(7, ground - 0.05 - (lvl - 3.0), run), Kit.STONE_DARK)
		for xs in [-1, 1]:   # parapets le long de la rampe
			var par: Node3D = k.box(n, Vector3(xs * 3.7, ground + rise * 0.5 + 0.5, mid_z), Vector3(0.4, 1.0, slope_len), Kit.STONE_DARK)
			par.rotation.x = ang
		k.lantern_post(Vector3(4.6, ground, s * (half_len + run + 1.0)), n)
		k.lantern_post(Vector3(-4.6, ground, s * (half_len + run + 1.0)), n)
	for xs in [-1, 1]:
		k.box(n, Vector3(xs * 3.7, deck_y + 0.5, 0), Vector3(0.4, 1.0, half_len * 2.0), Kit.STONE_DARK)
	for zs in [-1, 1]:  # piles dans l'eau
		k.box(n, Vector3(0, lvl - 1.0, zs * (RIVER_HW - 1.5)), Vector3(7.4, deck_y - lvl + 2.0, 2.0), Kit.STONE_DARK, false)
	set_meta("bridge_center", Vector3(p.x, deck_y, p.y))
	set_meta("bridge_south", Vector3(p.x, 0, p.y) + Vector3(across.x, 0, across.y) * (half_len + run + 4.0))
	set_meta("bridge_north", Vector3(p.x, 0, p.y) - Vector3(across.x, 0, across.y) * (half_len + run + 4.0))
	# Route : porte sud -> pont -> vers le lac.
	var road := [Vector2(0, 124), Vector2(0, 150), p - across * (half_len + run + 2.0)]
	_road(PackedVector2Array(road), 6.0)
	var south := p + across * (half_len + run + 2.0)
	_road(PackedVector2Array([south, south + Vector2(-30, 30), Vector2(-110, 265), LAKE_C + Vector2(60, -25)]), 5.0)

func _road(pts: PackedVector2Array, width: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var samples := PackedVector2Array()
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var steps := int(a.distance_to(b) / 3.0) + 1
		for s in steps:
			samples.append(a.lerp(b, float(s) / steps))
	samples.append(pts[pts.size() - 1])
	for i in samples.size() - 1:
		var a := samples[i]
		var b := samples[i + 1]
		var t := (b - a).normalized()
		var nn := Vector2(-t.y, t.x) * width * 0.5
		var ya := height_at(a.x, a.y) + 0.06
		var yb := height_at(b.x, b.y) + 0.06
		var al := Vector3(a.x + nn.x, ya, a.y + nn.y)
		var ar := Vector3(a.x - nn.x, ya, a.y - nn.y)
		var bl := Vector3(b.x + nn.x, yb, b.y + nn.y)
		var br := Vector3(b.x - nn.x, yb, b.y - nn.y)
		Kit._tri(st, al, bl, br, Vector3.UP, Color.WHITE)
		Kit._tri(st, al, br, ar, Vector3.UP, Color.WHITE)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = k.mat(Color(0.60, 0.52, 0.40))
	add_child(mi)

## Petit pavillon-belvédère sur une colline à l'est : un but visible et atteignable.
func _viewpoint_shrine() -> void:
	var best := Vector2(180, 60)
	var best_h := -1e9
	for x in range(175, 290, 8):
		for z in range(-40, 140, 8):
			var d := Vector2(x, z)
			var hh := height_at(d.x, d.y)
			if hh > best_h and hh < 60.0 and _rdist[int((x + HALF) / CELL) * (N + 1) + int((z + HALF) / CELL)] > 30.0:
				best_h = hh
				best = d
	k.pavilion(Vector3(best.x, height_at(best.x, best.y) - 0.2, best.y), 0.6, 5.0, 5.0, 3.4, Kit.ROOF_RED)
	set_meta("hill_shrine", Vector3(best.x, height_at(best.x, best.y), best.y))
