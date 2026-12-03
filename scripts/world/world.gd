extends Node3D
## Monde ouvert autour de la ville : 3,4 km x 3,6 km (première tranche du monde),
## agrandi au sud-ouest pour la forêt (forest_layout.gd / forest.gd).
## Tout ce qu'on voit est réel et accessible : collines, montagnes, falaises et
## cascades, rivière, canal, lac, ruisseau, champs, quais, forêt.
##
## Terrain = grille de hauteurs (cellules de 4 m) découpée en morceaux de 200 m,
## chacun avec son maillage et sa collision. Cette découpe est la base du futur
## chargement progressif (monde de 100 km).

const Kit := preload("res://scripts/city/kit.gd")
const L := preload("res://scripts/world/layout.gd")
const FL := preload("res://scripts/world/forest_layout.gd")
const Forest := preload("res://scripts/world/forest.gd")
const Weather := preload("res://scripts/world/weather.gd")

## Bornes du terrain (multiples de 200 m = un morceau).
const X0 := -2200.0
const X1 := 1200.0
const Z0 := -1200.0
const Z1 := 2400.0
const CELL := 4.0
const CHUNK := 50
const RIVER_HW := 9.0
const LAKE_C := L.LAKE
const LAKE_R := L.LAKE_R

var NX := int((X1 - X0) / CELL)
var NZ := int((Z1 - Z0) / CELL)
var heights := PackedFloat32Array()
var river_pts := PackedVector2Array()
var river_lvl := PackedFloat32Array()
var canal_pts := PackedVector2Array()
var lake_level := 0.0
var _rdist := PackedFloat32Array()
var _ridx := PackedInt32Array()
var _cdist := PackedFloat32Array()
var _noise_a := FastNoiseLite.new()
var _noise_b := FastNoiseLite.new()
var _noise_c := FastNoiseLite.new()
var _wall := PackedVector2Array(L.WALL)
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
	river_pts = L.smooth(L.RIVER, 6.0)
	canal_pts = L.smooth(L.CANAL, 3.0)
	_sky_and_light()
	_rdist = _distance_field(river_pts, 160.0)
	_cdist = _distance_field(canal_pts, 24.0)
	_heightfield()
	_terrain_chunks()
	_river_and_lake()
	_canal_and_waterfall()
	_roads_and_bridge()
	_docks()
	_fields()
	_viewpoint_shrine()
	_forest()
	weather = Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(self, environment, sun, sky_material)

# --- Ambiance -------------------------------------------------------------------

var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var weather: Node3D

func _sky_and_light() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.34, 0.60)
	sky_mat.sky_horizon_color = Color(0.98, 0.74, 0.56)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.85, 0.66, 0.52)
	sky_mat.ground_bottom_color = Color(0.30, 0.25, 0.30)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 450.0
	env.fog_depth_end = 3200.0
	env.fog_depth_curve = 2.0
	env.fog_density = 0.55
	env.fog_light_color = Color(0.86, 0.72, 0.72)
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	environment = env
	sky_material = sky_mat
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 28, 0)
	sun.light_color = Color(1.0, 0.84, 0.64)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)

# --- Champs de distance (rivière, canal) ------------------------------------------

func _distance_field(pts: PackedVector2Array, reach: float) -> PackedFloat32Array:
	var cnt := (NX + 1) * (NZ + 1)
	var dist := PackedFloat32Array()
	dist.resize(cnt)
	dist.fill(1e9)
	var idxs := PackedInt32Array()
	idxs.resize(cnt)
	idxs.fill(-1)
	var rc := int(reach / CELL)
	for si in pts.size():
		var p := pts[si]
		var ci := int((p.x - X0) / CELL)
		var cj := int((p.y - Z0) / CELL)
		for i in range(maxi(ci - rc, 0), mini(ci + rc, NX) + 1):
			var x := X0 + i * CELL
			for j in range(maxi(cj - rc, 0), mini(cj + rc, NZ) + 1):
				var z := Z0 + j * CELL
				var d := Vector2(x, z).distance_to(p)
				var idx := i * (NZ + 1) + j
				if d < dist[idx]:
					dist[idx] = d
					idxs[idx] = si
	if pts == river_pts:
		_ridx = idxs
	return dist

func _city_r(x: float, z: float) -> float:
	return Vector2(x, z).length() / L.CITY_RADIUS

## Relief naturel (avant creusement de l'eau).
func _natural(x: float, z: float, river_d: float) -> float:
	var r := _city_r(x, z)
	var lake_d := Vector2(x, z).distance_to(LAKE_C)
	var valley := minf(smoothstep(14.0, 120.0, river_d), smoothstep(LAKE_R, LAKE_R + 150.0, lake_d))
	var n1 := _noise_a.get_noise_2d(x, z) * 0.5 + 0.5
	var n2 := _noise_b.get_noise_2d(x, z) * 0.5 + 0.5
	var hills := smoothstep(1.25, 2.6, r) * 55.0 * (0.35 + 1.0 * n1)
	var mountains := smoothstep(2.6, 5.5, r) * 230.0 * (0.25 + 0.9 * n2)
	# Forêt (sud-ouest) : sol vallonné de 6 à 34 m au lieu des montagnes.
	var fm := FL.relief_mask(x, z, _noise_a.get_noise_2d(x * 1.7 + 500.0, z * 1.7))
	var forest_ground := 6.0 + 22.0 * n1 + 6.0 * (_noise_c.get_noise_2d(x * 0.35, z * 0.35) * 0.5 + 0.5)
	var relief := lerpf(hills + mountains, forest_ground, fm)
	var bd := minf(minf(x - X0, X1 - x), minf(z - Z0, Z1 - z))
	var edge := (1.0 - smoothstep(5.0, 200.0, bd)) * 220.0
	var small := _noise_c.get_noise_2d(x, z) * 2.2 * smoothstep(1.05, 1.5, r)
	var h := relief * lerpf(0.12, 1.0, valley) + edge + small
	h = lerpf(0.0, h, smoothstep(1.0, 1.18, r))       # ville aplanie à y = 0
	# Falaise du Panorama et pitons rocheux.
	h += FL.plateau(x, z, cliff_jitter(x, z))
	h += FL.pillars(x, z)
	# Falaise de la cascade (nord-ouest, hors les murs).
	var cd := Vector2(x, z).distance_to(L.CLIFF)
	h += 48.0 * (1.0 - smoothstep(30.0, 50.0, cd)) + 8.0 * (1.0 - smoothstep(50.0, 110.0, cd))
	return h

## Poids de la forêt (0..1), lisière découpée par le bruit.
func forest_weight(x: float, z: float) -> float:
	return FL.mask(x, z, _noise_a.get_noise_2d(x * 1.7 + 500.0, z * 1.7))

## Bruit qui découpe le rebord et les flancs de la falaise.
func cliff_jitter(x: float, z: float) -> float:
	return _noise_c.get_noise_2d(x * 0.6, z * 0.6) * 14.0

func _heightfield() -> void:
	var cnt := (NX + 1) * (NZ + 1)
	heights.resize(cnt)
	for i in NX + 1:
		var x := X0 + i * CELL
		for j in NZ + 1:
			var z := Z0 + j * CELL
			heights[i * (NZ + 1) + j] = _natural(x, z, _rdist[i * (NZ + 1) + j])
	river_lvl.resize(river_pts.size())
	for si in river_pts.size():
		var p := river_pts[si]
		river_lvl[si] = _natural(p.x, p.y, 0.0) - 1.4
		if si > 0:
			river_lvl[si] = minf(river_lvl[si], river_lvl[si - 1] - 0.02)
	lake_level = river_lvl[river_lvl.size() - 1]
	for i in NX + 1:
		var x := X0 + i * CELL
		for j in NZ + 1:
			var z := Z0 + j * CELL
			var idx := i * (NZ + 1) + j
			var h := heights[idx]
			# Rivière : lit + berges.
			var d := _rdist[idx]
			if _ridx[idx] >= 0 and d < RIVER_HW + 14.0:
				var lvl := river_lvl[_ridx[idx]]
				if d < RIVER_HW:
					h = minf(h, lvl - 2.4 * (1.0 - pow(d / RIVER_HW, 2.0)) - 0.2)
				else:
					h = lerpf(minf(h, lvl + 0.4), h, smoothstep(RIVER_HW, RIVER_HW + 14.0, d))
			# Lac.
			var ld := Vector2(x, z).distance_to(LAKE_C)
			var ang := atan2(z - LAKE_C.y, x - LAKE_C.x)
			var lr := LAKE_R * (1.0 + 0.16 * sin(3.0 * ang + 1.0) + 0.08 * sin(5.0 * ang))
			if ld < lr:
				h = minf(h, lake_level - 0.3 - 6.0 * (1.0 - pow(ld / lr, 2.0)))
			elif ld < lr + 30.0:
				h = lerpf(minf(h, lake_level + 0.4), h, smoothstep(lr, lr + 30.0, ld))
			# Canal : tranchée (les quais de pierre recouvrent les bords en ville).
			var cdist := _cdist[idx]
			var inside := Geometry2D.is_point_in_polygon(Vector2(x, z), _wall)
			if inside and cdist < L.CANAL_HW + 5.0:
				h = minf(h, L.CANAL_LEVEL - 1.8)
			elif not inside and cdist < L.CANAL_HW + 10.0:
				h = lerpf(minf(h, L.CANAL_LEVEL - 1.8), h, smoothstep(L.CANAL_HW - 1.0, L.CANAL_HW + 10.0, cdist))
			# Bassin de la cascade.
			var pd := Vector2(x, z).distance_to(L.POOL)
			if pd < 22.0:
				h = lerpf(minf(h, L.CANAL_LEVEL - 2.5), h, smoothstep(12.0, 22.0, pd))
			heights[idx] = h
	_carve_forest_water()
	_plan_roads()
	_flatten_plots()

## Parcelles cultivées et fermes hors les murs : [centre, rotation, demi-taille, couleur].
## Calculées une fois (même tirage que l'ancien placement) : le terrain est aplani
## dessous en terrasses, puis _fields() y pose les cultures.
## Chaque parcelle / ferme est VÉRIFIÉE avant d'être retenue (liste d'emprises partagée,
## routes, sentiers, enceinte de la ville, eau) : si sa place est prise, on la décale
## (au plus près), puis on la réduit ; une ferme qui ne trouve pas de place n'est pas posée.
var plots: Array = []

## Emprises de TOUTES les constructions (monde, ville, forêt) : une seule liste,
## partagée avec la ville (city.gd la reprend comme sa liste _occ) et vérifiée avant
## chaque pose. Format : [centre, axe x, axe z, demi-x, demi-z, rayon].
var footprints: Array = []

const FARM_HALF := Vector2(6.3, 5.2)     # emprise d'une ferme (hall 9 x 6, toit et marche compris)

func _plan_plots() -> void:
	_reserve_city_enceinte()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var crops := [Color(0.45, 0.62, 0.22), Color(0.86, 0.72, 0.30), Color(0.55, 0.66, 0.28), Color(0.78, 0.62, 0.26)]
	for origin in [Vector2(-210, 262), Vector2(-130, 268), Vector2(60, 262), Vector2(140, 258), Vector2(-280, 130)]:
		for px in 2:
			for pz in 2:
				var c: Vector2 = origin + Vector2(px * 34.0, pz * 26.0)
				var col: Color = crops[rng.randi() % crops.size()]
				var rot := rng.randf_range(-0.08, 0.08)
				var spot := _find_site(c, rot, Vector2(15.5, 12.0), 12, [1.0, 0.85, 0.7])
				if not spot.is_empty():
					plots.append([spot[0], rot, spot[1], col])
					reserve(rect(spot[0], rot, spot[1].x, spot[1].y))
		var fc: Vector2 = origin + Vector2(-26, -16)
		var fspot := _find_site(fc, 0.3, FARM_HALF, 45, [1.0])
		if not fspot.is_empty():
			plots.append([fspot[0], 0.3, Vector2(5.5, 4.0), null])   # ferme
			reserve(rect(fspot[0], 0.3, FARM_HALF.x, FARM_HALF.y))

# --- Liste d'emprises partagée --------------------------------------------------------

## Rectangle orienté (rotation y = rot, comme Node3D.rotation.y) de demi-tailles hx, hz.
static func rect(c: Vector2, rot: float, hx: float, hz: float) -> Array:
	return [c, Vector2(cos(rot), -sin(rot)), Vector2(sin(rot), cos(rot)), hx, hz, Vector2(hx, hz).length()]

static func overlaps(a: Array, b: Array, margin: float) -> bool:
	var d: Vector2 = b[0] - a[0]
	if d.length() > a[5] + b[5] + margin:
		return false
	for axis in [a[1], a[2], b[1], b[2]]:
		var ra: float = a[3] * absf(a[1].dot(axis)) + a[4] * absf(a[2].dot(axis))
		var rb: float = b[3] * absf(b[1].dot(axis)) + b[4] * absf(b[2].dot(axis))
		if absf(d.dot(axis)) > ra + rb + margin:
			return false
	return true

## Distance d'un segment au rectangle orienté r (0 s'ils se coupent).
static func seg_rect_dist(r: Array, a: Vector2, b: Vector2) -> float:
	var la := Vector2((a - r[0]).dot(r[1]), (a - r[0]).dot(r[2]))
	var lb := Vector2((b - r[0]).dot(r[1]), (b - r[0]).dot(r[2]))
	var hx: float = r[3]
	var hz: float = r[4]
	if (absf(la.x) <= hx and absf(la.y) <= hz) or (absf(lb.x) <= hx and absf(lb.y) <= hz):
		return 0.0
	var cs := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(la, lb, cs[i], cs[(i + 1) % 4]) != null:
			return 0.0
	var best := minf(Vector2(maxf(absf(la.x) - hx, 0.0), maxf(absf(la.y) - hz, 0.0)).length(),
		Vector2(maxf(absf(lb.x) - hx, 0.0), maxf(absf(lb.y) - hz, 0.0)).length())
	for cp in cs:
		best = minf(best, Geometry2D.get_closest_point_to_segment(cp, la, lb).distance_to(cp))
	return best

## Plus petit écart entre le rectangle r et une polyligne de largeur w (négatif : dessus).
static func polyline_gap(r: Array, pts: PackedVector2Array, w: float) -> float:
	var best := INF
	for i in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(r[0], pts[i], pts[i + 1])
		if q.distance_to(r[0]) - r[5] - w * 0.5 > best:
			continue
		best = minf(best, seg_rect_dist(r, pts[i], pts[i + 1]) - w * 0.5)
	return best

func reserve(r: Array) -> void:
	footprints.append(r)

## Enregistre l'emprise réelle (maillages) d'une construction posée.
func reserve_node(n: Node3D) -> Node3D:
	var r: Array = Kit.footprint(n)
	if not r.is_empty():
		footprints.append(r)
	return n

## Emplacement libre hors les murs ? (emprises, routes et sentiers, enceinte, eau)
func site_free(r: Array, margin := 1.0, road_gap := 1.0) -> bool:
	if r[0].length() < L.CITY_RADIUS * 0.8:
		return false   # jamais dans la ville
	for o in footprints:
		if overlaps(r, o, margin):
			return false
	for rd in road_plan + trails:
		if polyline_gap(r, rd[0], rd[1]) < road_gap:
			return false
	for i in 4:
		var p: Vector2 = r[0] + r[1] * r[3] * (1 if i % 2 == 0 else -1) + r[2] * r[4] * (1 if i < 2 else -1)
		if Geometry2D.is_point_in_polygon(p, _wall) or p.distance_to(LAKE_C) < LAKE_R * 1.4:
			return false
	return polyline_gap(r, river_pts, RIVER_HW * 2.0) > 6.0 and polyline_gap(r, canal_pts, L.CANAL_HW * 2.0) > 8.0

## Cherche, au plus près de c, une place libre pour un rectangle de demi-taille half ;
## essaie chaque réduction de scales dans l'ordre. Renvoie [centre, demi-taille] ou [].
func _find_site(c: Vector2, rot: float, half: Vector2, reach: int, scales: Array) -> Array:
	var offs := []
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			if dx * dx + dz * dz <= reach * reach:
				offs.append(Vector2(dx, dz))
	offs.sort_custom(func(a, b): return a.length_squared() < b.length_squared())
	for s in scales:
		var h: Vector2 = half * s
		for o in offs:
			if site_free(rect(c + o, rot, h.x, h.y)):
				return [c + o, h]
	return []

## L'enceinte de la ville (tours et murailles, d'après le plan) entre dans la liste dès le
## départ : les fermes et les champs restent à distance des remparts.
func _reserve_city_enceinte() -> void:
	for i in L.WALL.size():
		var a: Vector2 = L.WALL[i]
		var b: Vector2 = L.WALL[(i + 1) % L.WALL.size()]
		footprints.append(rect(a, 0.0, 5.5, 5.5))                         # tour (9,1 m) + 1 m
		var dir := (b - a).normalized()
		footprints.append(rect((a + b) * 0.5, atan2(dir.x, dir.y), 3.2, a.distance_to(b) * 0.5))   # muraille (4,4 m) + 1 m

## Aplanit le terrain sous chaque parcelle (niveau = hauteur moyenne), raccord sur 6 m.
func _flatten_plots() -> void:
	_plan_plots()
	for pl in plots:
		var c: Vector2 = pl[0]
		var rot: float = pl[1]
		var half: Vector2 = pl[2]
		var level := 0.0
		var n := 0
		for sx in [-1.0, 0.0, 1.0]:
			for sz in [-1.0, 0.0, 1.0]:
				var q := c + Vector2(sx * half.x, sz * half.y).rotated(-rot)
				level += height_at(q.x, q.y)
				n += 1
		level /= n
		pl.append(level)
		# Talus praticable : le raccord (6 m, comme avant) s'élargit si la terrasse est
		# haute ou basse par rapport au terrain voisin, pour que sa pente reste sous ~40°
		# (une parcelle déplacée pour libérer une route ne doit pas dresser de mur).
		var drop := 0.0
		for sx in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for sz in [-1.0, 1.0]:
				for q in [c + Vector2(sx * half.x, sz * (half.y + 6.0)).rotated(-rot), c + Vector2(sz * (half.x + 6.0), sx * half.y).rotated(-rot)]:
					drop = maxf(drop, absf(height_at(q.x, q.y) - level))
		var blend := maxf(6.0, drop * 1.8)
		var reach := half.length() + blend + 2.0
		var ci := int((c.x - X0) / CELL)
		var cj := int((c.y - Z0) / CELL)
		var rc := int(reach / CELL) + 1
		for i in range(maxi(ci - rc, 0), mini(ci + rc, NX) + 1):
			for j in range(maxi(cj - rc, 0), mini(cj + rc, NZ) + 1):
				var local := (Vector2(X0 + i * CELL, Z0 + j * CELL) - c).rotated(rot)
				var out := Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.y) - half.y, 0.0)).length()
				if out < blend:
					var idx := i * (NZ + 1) + j
					heights[idx] = lerpf(level, heights[idx], smoothstep(0.0, blend, out))

func height_at(x: float, z: float) -> float:
	var fx := clampf((x - X0) / CELL, 0.0, NX - 0.001)
	var fz := clampf((z - Z0) / CELL, 0.0, NZ - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[i * (NZ + 1) + j]
	var h10 := heights[(i + 1) * (NZ + 1) + j]
	var h01 := heights[i * (NZ + 1) + j + 1]
	var h11 := heights[(i + 1) * (NZ + 1) + j + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

# --- Maillage du terrain par morceaux ---------------------------------------------

func _terrain_chunks() -> void:
	var m := Kit.Wet.material(Color.WHITE, {"vertex_color": true, "roughness": 1.0})
	for ci in NX / CHUNK:
		for cj in NZ / CHUNK:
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
			var h := heights[i * (NZ + 1) + j]
			var x := X0 + i * CELL
			var z := Z0 + j * CELL
			verts.append(Vector3(x, h, z))
			var hl := heights[maxi(i - 1, 0) * (NZ + 1) + j]
			var hr := heights[mini(i + 1, NX) * (NZ + 1) + j]
			var hd := heights[i * (NZ + 1) + maxi(j - 1, 0)]
			var hu := heights[i * (NZ + 1) + mini(j + 1, NZ)]
			var nrm := Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			norms.append(nrm)
			cols.append(_ground_color(x, z, h, nrm.y, i * (NZ + 1) + j))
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
	var dirt := Color(0.56, 0.47, 0.34)
	var rock := Color(0.55, 0.48, 0.42)
	var snow := Color(0.80, 0.78, 0.80)
	var sand := Color(0.72, 0.63, 0.46)
	if Geometry2D.is_point_in_polygon(Vector2(x, z), _wall):
		return dirt
	var c := grass
	var fw := forest_weight(x, z)
	if fw > 0.0:
		var floor_col := Color(0.15, 0.25, 0.10).lerp(Color(0.24, 0.33, 0.13), _noise_c.get_noise_2d(x * 0.8, z * 0.8) * 0.5 + 0.5)
		c = c.lerp(floor_col, fw)
	if _tdist.size() > idx and _tdist[idx] < 1.5:
		c = c.lerp(dirt, 1.0 - smoothstep(-0.5, 1.5, _tdist[idx]))
	if (_ridx[idx] >= 0 and _rdist[idx] < RIVER_HW + 4.0) or (Vector2(x, z).distance_to(LAKE_C) < LAKE_R * 1.3 and h < lake_level + 1.2):
		c = sand
	if ny < 0.78:
		# Roche : strates horizontales gris-brun, mousse sur les parties moins raides.
		var band := sin(h * 0.9 + _noise_c.get_noise_2d(x * 2.0, z * 2.0) * 3.0) * 0.5 + 0.5
		var stone := Color(0.44, 0.42, 0.40).lerp(Color(0.56, 0.47, 0.38), band)
		stone = stone.lerp(Color(0.32, 0.30, 0.29), clampf(_noise_c.get_noise_2d(x * 3.0, h * 3.0), 0.0, 1.0) * 0.6)
		var moss := Color(0.27, 0.38, 0.17)
		var rc := stone.lerp(moss, smoothstep(0.45, 0.72, ny) * 0.55)
		c = c.lerp(rc, smoothstep(0.78, 0.55, ny))
	if h > 170.0:
		c = c.lerp(snow, smoothstep(170.0, 260.0, h) * 0.85)
	return c

# --- Eau ----------------------------------------------------------------------------

func _water_ribbon(pts: PackedVector2Array, levels: PackedFloat32Array, hw: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for si in pts.size() - 1:
		var a := pts[si]
		var b := pts[si + 1]
		var ta := (pts[mini(si + 1, pts.size() - 1)] - pts[maxi(si - 1, 0)]).normalized()
		var tb := (pts[mini(si + 2, pts.size() - 1)] - pts[si]).normalized()
		var na := Vector2(-ta.y, ta.x) * hw
		var nb := Vector2(-tb.y, tb.x) * hw
		var al := Vector3(a.x + na.x, levels[si], a.y + na.y)
		var ar := Vector3(a.x - na.x, levels[si], a.y - na.y)
		var bl := Vector3(b.x + nb.x, levels[si + 1], b.y + nb.y)
		var br := Vector3(b.x - nb.x, levels[si + 1], b.y - nb.y)
		Kit._tri(st, al, bl, br, Vector3.UP, Color.WHITE)
		Kit._tri(st, al, br, ar, Vector3.UP, Color.WHITE)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = k.mat(Kit.WATER)
	add_child(mi)

func _water_strip_areas(id: String, pts: PackedVector2Array, levels: PackedFloat32Array, hw: float, step: int) -> void:
	for si in range(0, pts.size() - 1, step):
		var a := pts[si]
		var e := mini(si + step, pts.size() - 1)
		var b := pts[e]
		var lvl := (levels[si] + levels[e]) * 0.5
		var mid := (a + b) * 0.5
		_water_area(id, Vector3(mid.x, lvl, mid.y), Vector3(hw * 2.0, 8.0, a.distance_to(b) + 2.0), atan2(b.x - a.x, b.y - a.y), lvl)

func _river_and_lake() -> void:
	_water_ribbon(river_pts, river_lvl, RIVER_HW + 2.0)
	_water_strip_areas("riviere", river_pts, river_lvl, RIVER_HW, 4)
	var lake := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = LAKE_R * 1.35
	cm.bottom_radius = LAKE_R * 1.35
	cm.height = 0.02
	cm.radial_segments = 48
	lake.mesh = cm
	lake.material_override = k.mat(Kit.WATER)
	lake.position = Vector3(LAKE_C.x, lake_level, LAKE_C.y)
	add_child(lake)
	_water_area("lac", Vector3(LAKE_C.x, lake_level, LAKE_C.y), Vector3(LAKE_R * 2.6, 12.0, LAKE_R * 2.6), 0.0, lake_level, true)

## Canal (niveau constant) + bassin + cascade sur la falaise.
func _canal_and_waterfall() -> void:
	var lv := PackedFloat32Array()
	lv.resize(canal_pts.size())
	lv.fill(L.CANAL_LEVEL)
	_water_ribbon(canal_pts, lv, L.CANAL_HW + 1.5)
	_water_strip_areas("canal", canal_pts, lv, L.CANAL_HW, 3)
	# Bassin.
	var pool := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 17.0
	cm.bottom_radius = 17.0
	cm.height = 0.02
	cm.radial_segments = 32
	pool.mesh = cm
	pool.material_override = k.mat(Kit.WATER)
	pool.position = Vector3(L.POOL.x, L.CANAL_LEVEL, L.POOL.y)
	add_child(pool)
	_water_area("bassin_cascade", Vector3(L.POOL.x, L.CANAL_LEVEL, L.POOL.y), Vector3(34, 10, 34), 0.0, L.CANAL_LEVEL, true)
	# Cascade : nappe d'eau du rebord de la falaise jusqu'au bassin.
	var dir := (L.POOL - L.CLIFF).normalized()
	var lip := L.CLIFF + dir * 31.0
	var foot := L.CLIFF + dir * 52.0
	var top_y := height_at(lip.x, lip.y) + 0.6
	var side := Vector2(-dir.y, dir.x) * 5.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 10
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for s in steps + 1:
		var t := float(s) / steps
		var p := lip.lerp(foot, pow(t, 1.6))
		var y := lerpf(top_y, L.CANAL_LEVEL, t)
		var l3 := Vector3(p.x + side.x, y, p.y + side.y)
		var r3 := Vector3(p.x - side.x, y, p.y - side.y)
		if s > 0:
			var out := Vector3(dir.x, 0.4, dir.y).normalized()
			Kit._tri(st, prev_l, l3, r3, out, Color.WHITE)
			Kit._tri(st, prev_l, r3, prev_r, out, Color.WHITE)
		prev_l = l3
		prev_r = r3
	var fall := MeshInstance3D.new()
	fall.mesh = st.commit()
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.80, 0.92, 0.98, 0.75)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fall.material_override = fm
	add_child(fall)
	# Écume au pied + ruisseau sur le plateau.
	k.cylinder(null, Vector3(foot.x, L.CANAL_LEVEL + 0.6, foot.y), 5.0, 7.0, 1.4, Color(0.92, 0.96, 1.0, 0.55), 12)
	var src := L.CLIFF + dir * 5.0
	var plv := PackedFloat32Array([top_y - 0.1, top_y - 0.1])
	_water_ribbon(PackedVector2Array([src, lip]), plv, 3.0)
	set_meta("waterfall_foot", Vector3(foot.x, L.CANAL_LEVEL, foot.y))
	set_meta("pool", Vector3(L.POOL.x, 0, L.POOL.y))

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

func _bridge_site() -> Dictionary:
	var best := 0
	var best_ax := INF
	for si in river_pts.size():
		if river_pts[si].y > 300.0 and absf(river_pts[si].x) < best_ax:
			best_ax = absf(river_pts[si].x)
			best = si
	var t := (river_pts[mini(best + 1, river_pts.size() - 1)] - river_pts[maxi(best - 1, 0)]).normalized()
	return {"pos": river_pts[best], "tangent": t, "level": river_lvl[best]}

## Tracé des routes hors les murs, calculé AVANT les champs (qui doivent les éviter).
var road_plan: Array = []   # [PackedVector2Array, largeur]

func _plan_roads() -> void:
	var site := _bridge_site()
	var p: Vector2 = site.pos
	var tan: Vector2 = site.tangent
	var across := Vector2(-tan.y, tan.x)
	if across.y < 0:
		across = -across
	var half_len := RIVER_HW + 5.0
	var run := 14.0
	var south := p + across * (half_len + run + 2.0)
	road_plan = [
		[PackedVector2Array([Vector2(0, 242), Vector2(0, 280), p - across * (half_len + run + 2.0)]), 8.0],
		[PackedVector2Array([south, south + Vector2(-40, 30), Vector2(-200, 410), LAKE_C + Vector2(70, -30)]), 5.0],
		# Chemin vers les quais (est) : le coude passe à 11 m de la tour d'angle (205, 190)
		# (en (150, 262), la route en frôlait le pied).
		[PackedVector2Array([Vector2(0, 280), Vector2(154, 268), Vector2(L.DOCKS.x - 30.0, L.DOCKS.y + 40.0), Vector2(L.DOCKS.x - 26.0, L.DOCKS.y)]), 5.0],
		# Chemin vers la cascade (nord-ouest).
		[PackedVector2Array([Vector2(-60, 262), Vector2(-250, 200), Vector2(-275, 60), L.POOL + Vector2(20, 26)]), 4.5],
	]

func _roads_and_bridge() -> void:
	var site := _bridge_site()
	var p: Vector2 = site.pos
	var tan: Vector2 = site.tangent
	var across := Vector2(-tan.y, tan.x)
	if across.y < 0:
		across = -across
	var lvl: float = site.level
	var deck_y := lvl + 3.2
	var half_len := RIVER_HW + 5.0
	var n: Node3D = k.tag(k.node(null, Vector3(p.x, 0, p.y), atan2(across.x, across.y)), "pont")
	k.box(n, Vector3(0, deck_y - 0.2, 0), Vector3(8, 0.4, half_len * 2.0), Kit.STONE)
	var run := 14.0
	for s in [-1, 1]:
		var end: Vector2 = p + across * (half_len + run) * s
		var ground := height_at(end.x, end.y)
		var rise := deck_y - ground
		var mid_z: float = s * (half_len + run * 0.5)
		var ang: float = atan2(rise, run) * s
		var slope_len := sqrt(run * run + rise * rise) + 0.3
		k.collider(n, Vector3(0, ground + rise * 0.5 - 0.15, mid_z), Vector3(8, 0.3, slope_len), ang)
		var vis: Node3D = k.box(n, Vector3(0, ground + rise * 0.5 - 0.15, mid_z), Vector3(8, 0.3, slope_len), Kit.STONE, false)
		vis.rotation.x = ang
		var fill_top := minf(ground, deck_y) - 0.05   # le remblai reste sous la rampe
		k.box(n, Vector3(0, (fill_top + lvl - 3.0) * 0.5, mid_z), Vector3(8, fill_top - (lvl - 3.0), run), Kit.STONE_DARK)
		for xs in [-1, 1]:
			var par: Node3D = k.box(n, Vector3(xs * 4.2, ground + rise * 0.5 + 0.5, mid_z), Vector3(0.4, 1.0, slope_len), Kit.STONE_DARK)
			par.rotation.x = ang
		k.lantern_post(Vector3(5.2, ground, s * (half_len + run + 1.0)), n)
		k.lantern_post(Vector3(-5.2, ground, s * (half_len + run + 1.0)), n)
	for xs in [-1, 1]:
		k.box(n, Vector3(xs * 4.2, deck_y + 0.5, 0), Vector3(0.4, 1.0, half_len * 2.0), Kit.STONE_DARK)
	for zs in [-1, 1]:
		k.box(n, Vector3(0, lvl - 1.0, zs * (RIVER_HW - 2.0)), Vector3(8.4, deck_y - lvl + 2.0, 2.0), Kit.STONE_DARK, false)
	set_meta("bridge_center", Vector3(p.x, deck_y, p.y))
	set_meta("bridge_south", Vector3(p.x, 0, p.y) + Vector3(across.x, 0, across.y) * (half_len + run + 4.0))
	set_meta("bridge_north", Vector3(p.x, 0, p.y) - Vector3(across.x, 0, across.y) * (half_len + run + 4.0))
	reserve_node(n)
	for rd in road_plan:   # tracés calculés par _plan_roads()
		_road(rd[0], rd[1])

var roads: Array = []   # [PackedVector2Array, largeur] (routes hors les murs)

func _road(pts: PackedVector2Array, width: float) -> void:
	roads.append([pts, width])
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
		Kit._tri(st, Vector3(a.x + nn.x, ya, a.y + nn.y), Vector3(b.x + nn.x, yb, b.y + nn.y), Vector3(b.x - nn.x, yb, b.y - nn.y), Vector3.UP, Color.WHITE)
		Kit._tri(st, Vector3(a.x + nn.x, ya, a.y + nn.y), Vector3(b.x - nn.x, yb, b.y - nn.y), Vector3(a.x - nn.x, ya, a.y - nn.y), Vector3.UP, Color.WHITE)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = k.mat(Color(0.62, 0.54, 0.42))
	add_child(mi)

# --- Quais, champs, belvédère ----------------------------------------------------

## Quais sur la rive ouest de la rivière : pontons, barques, entrepôt.
func _docks() -> void:
	var best := 0
	for si in river_pts.size():
		if river_pts[si].distance_to(L.DOCKS) < river_pts[best].distance_to(L.DOCKS):
			best = si
	var p := river_pts[best]
	var tan := (river_pts[best + 1] - river_pts[best - 1]).normalized()
	var to_bank := Vector2(-tan.y, tan.x)
	if to_bank.dot(L.DOCKS - p) < 0:
		to_bank = -to_bank   # vers la rive ouest
	var lvl := river_lvl[best]
	var deck_y := lvl + 0.9
	for off in [-14.0, 0.0, 14.0]:
		var base: Vector2 = p + tan * off
		var shore: Vector2 = base + to_bank * (RIVER_HW + 14.0)
		var tip: Vector2 = base + to_bank * (RIVER_HW - 4.0)
		var mid: Vector2 = (shore + tip) * 0.5
		var n: Node3D = k.tag(k.node(null, Vector3(mid.x, 0, mid.y), atan2(to_bank.x, to_bank.y)), "ponton")
		var len: float = shore.distance_to(tip)
		k.box(n, Vector3(0, deck_y - 0.15, 0), Vector3(3.2, 0.3, len), Kit.WOOD)
		for zz in range(int(-len * 0.5), int(len * 0.5), 3):
			for xs in [-1, 1]:
				k.cylinder(n, Vector3(xs * 1.5, deck_y - 1.4, zz), 0.15, 0.15, 3.0, Kit.WOOD.darkened(0.2), 6)
		# Barque amarrée.
		var boat: Node3D = k.node(n, Vector3(3.6, lvl + 0.25, -len * 0.25), 0.0)
		k.box(boat, Vector3(0, 0, 0), Vector3(2.0, 0.7, 6.0), Kit.WOOD.darkened(0.1), false)
		k.box(boat, Vector3(0, 0.9, 0.5), Vector3(1.6, 0.1, 2.2), Kit.CLOTH[1], false)
		reserve_node(n)
	# Rampe d'accès pour descendre du talus vers les pontons.
	var shore0 := p + to_bank * (RIVER_HW + 14.0)
	var land := p + to_bank * (RIVER_HW + 26.0)
	var gy := height_at(land.x, land.y)
	var rn: Node3D = k.node(null, Vector3((shore0.x + land.x) * 0.5, 0, (shore0.y + land.y) * 0.5), atan2(to_bank.x, to_bank.y))
	var rise := gy - deck_y
	k.collider(rn, Vector3(0, deck_y + rise * 0.5 - 0.15, 0), Vector3(6, 0.3, sqrt(144.0 + rise * rise) + 0.4), -atan2(rise, 12.0))
	var rv: Node3D = k.box(rn, Vector3(0, deck_y + rise * 0.5 - 0.15, 0), Vector3(6, 0.3, sqrt(144.0 + rise * rise) + 0.4), Kit.WOOD, false)
	rv.rotation.x = -atan2(rise, 12.0)
	var wh := p + to_bank * (RIVER_HW + 40.0)
	reserve_node(k.tag(k.hall(Vector3(wh.x, height_at(wh.x, wh.y), wh.y), atan2(-to_bank.x, -to_bank.y), 14, 8, 4.5, Kit.ROOF_TEAL), "entrepot"))
	set_meta("docks", Vector3(p.x + to_bank.x * (RIVER_HW + 2.0), deck_y, p.y + to_bank.y * (RIVER_HW + 2.0)))
	set_meta("docks_land", Vector3(land.x, gy, land.y))

## Champs cultivés hors les murs (sud-ouest et sud-est) avec fermes.
func _fields() -> void:
	# Parcelles et fermes posées sur les terrasses aplanies par _flatten_plots().
	for pl in plots:
		var c: Vector2 = pl[0]
		var level: float = pl[4]
		if pl[3] == null:
			k.tag(k.hall(Vector3(c.x, level, c.y), pl[1], 9, 6, 3.6, Color(0.35, 0.33, 0.33)), "ferme")
			continue
		var n: Node3D = k.tag(k.node(null, Vector3(c.x, level, c.y), pl[1]), "champ")
		var half: Vector2 = pl[2]   # pleine taille (15,5 ; 12) : 11 rangs de 28 m, clôtures de 30 m à +-11,5 m
		var rows := int(half.y - 2.0)
		for row in range(-rows, rows + 1, 2):
			k.box(n, Vector3(0, 0.25, row), Vector3(half.x * 2.0 - 3.0, 0.5, 0.9), pl[3], false)
		for zs in [-1, 1]:
			k.box(n, Vector3(0, 0.5, zs * (half.y - 0.5)), Vector3(half.x * 2.0 - 1.0, 0.12, 0.12), Kit.WOOD, false)
	set_meta("fields", Vector3(-193, height_at(-193, 275), 275))

## Belvédère sur une colline à l'est : un but visible et atteignable.
func _viewpoint_shrine() -> void:
	var best := Vector2(420, 40)
	var best_h := -1e9
	for x in range(380, 520, 8):
		for z in range(-80, 160, 8):
			var hh := height_at(x, z)
			if hh > best_h and hh < 70.0:
				best_h = hh
				best = Vector2(x, z)
	reserve_node(k.pavilion(Vector3(best.x, height_at(best.x, best.y) - 0.2, best.y), 0.6, 5.0, 5.0, 3.4, Kit.ROOF_RED))
	set_meta("hill_shrine", Vector3(best.x, height_at(best.x, best.y), best.y))

# --- Forêt : ruisseau, cascade de la falaise, bassin, étang, sentiers ----------------

var creek_pts := PackedVector2Array()     # du bassin de la cascade au lac
var creek_lvl := PackedFloat32Array()
var brook_pts := PackedVector2Array()     # sur le plateau, jusqu'au rebord
var brook_lvl := PackedFloat32Array()
var pool_level := 0.0
var pond_level := 0.0
var trails: Array = []                    # [PackedVector2Array, largeur]
var _tdist := PackedFloat32Array()        # distance au sentier le plus proche (couleur du sol)

## Niveaux d'un cours d'eau : sous le terrain, toujours en descente.
func _stream_levels(pts: PackedVector2Array, drop: float, end_level := NAN) -> PackedFloat32Array:
	var lv := PackedFloat32Array()
	lv.resize(pts.size())
	for i in pts.size():
		var h := height_at(pts[i].x, pts[i].y) - drop
		if i > 0:
			h = minf(h, lv[i - 1] - 0.02)
		lv[i] = h
	if not is_nan(end_level):
		for i in pts.size():
			lv[i] = maxf(lv[i], end_level)
		lv[pts.size() - 1] = end_level
	return lv

## Creuse un lit (profondeur depth, demi-largeur hw) et des berges le long de pts.
func _carve_stream(pts: PackedVector2Array, lv: PackedFloat32Array, hw: float, depth: float, bank := 8.0) -> void:
	var best := {}   # idx -> [distance, indice du point]
	var rc := int((hw + bank) / CELL) + 1
	for si in pts.size():
		var p := pts[si]
		var ci := int((p.x - X0) / CELL)
		var cj := int((p.y - Z0) / CELL)
		for i in range(maxi(ci - rc, 0), mini(ci + rc, NX) + 1):
			for j in range(maxi(cj - rc, 0), mini(cj + rc, NZ) + 1):
				var d := Vector2(X0 + i * CELL, Z0 + j * CELL).distance_to(p)
				var idx := i * (NZ + 1) + j
				if d < hw + bank and (not best.has(idx) or d < best[idx][0]):
					best[idx] = [d, si]
	for idx in best:
		var d: float = best[idx][0]
		var lvl: float = lv[best[idx][1]]
		var h := heights[idx]
		if d < hw:
			h = minf(h, lvl - depth * (1.0 - pow(d / hw, 2.0)) - 0.15)
		else:
			h = lerpf(minf(h, lvl + 0.3), h, smoothstep(hw, hw + bank, d))
		heights[idx] = h

## Cuvette circulaire (bassin, étang).
func _carve_basin(c: Vector2, r: float, level: float, depth: float) -> void:
	var rc := int(r * 1.8 / CELL) + 1
	var ci := int((c.x - X0) / CELL)
	var cj := int((c.y - Z0) / CELL)
	for i in range(maxi(ci - rc, 0), mini(ci + rc, NX) + 1):
		for j in range(maxi(cj - rc, 0), mini(cj + rc, NZ) + 1):
			var d := Vector2(X0 + i * CELL, Z0 + j * CELL).distance_to(c)
			var idx := i * (NZ + 1) + j
			if d < r:
				heights[idx] = minf(heights[idx], level - 0.3 - depth * (1.0 - pow(d / r, 2.0)))
			elif d < r * 1.8:
				heights[idx] = lerpf(minf(heights[idx], level + 0.35), heights[idx], smoothstep(r, r * 1.8, d))

func _carve_forest_water() -> void:
	# Ruisseau du plateau (de la source au rebord de la falaise).
	brook_pts = L.smooth(FL.brook_top(), 3.0)
	brook_lvl = _stream_levels(brook_pts, 0.5)
	for i in range(brook_pts.size() - 4, brook_pts.size()):
		brook_lvl[i] = brook_lvl[brook_pts.size() - 5]   # rebord : l'eau reste à niveau jusqu'à la chute
	_carve_stream(brook_pts, brook_lvl, FL.BROOK_HW, 0.9, 4.0)
	# Ruisseau du bassin au lac.
	creek_pts = L.smooth(FL.creek(), 3.0)
	creek_lvl = _stream_levels(creek_pts, 1.2, lake_level)
	pool_level = creek_lvl[0]
	_carve_basin(FL.pool(), FL.POOL_R, pool_level, 2.6)
	_carve_stream(creek_pts, creek_lvl, FL.CREEK_HW, 1.4, 8.0)
	# Étang de la clairière.
	var ec: Vector2 = FL.CLEARINGS[2][1]
	pond_level = height_at(ec.x, ec.y) - 0.6
	_carve_basin(ec, FL.ETANG_R, pond_level, 2.0)
	# Sentiers (distance pour la couleur du sol).
	for t in FL.trails():
		trails.append([L.smooth(t[0], 3.0), t[1]])
	for t in trails:
		_grade_trail(t[0], t[1])
	_tdist.resize((NX + 1) * (NZ + 1))
	_tdist.fill(1e9)
	for t in trails:
		var w: float = t[1]
		for p in t[0]:
			var ci := int((p.x - X0) / CELL)
			var cj := int((p.y - Z0) / CELL)
			for i in range(maxi(ci - 2, 0), mini(ci + 2, NX) + 1):
				for j in range(maxi(cj - 2, 0), mini(cj + 2, NZ) + 1):
					var idx := i * (NZ + 1) + j
					_tdist[idx] = minf(_tdist[idx], Vector2(X0 + i * CELL, Z0 + j * CELL).distance_to(p) - w * 0.5)

## Terrassement d'un sentier : profil en long lissé, pas de dévers.
func _grade_trail(pts: PackedVector2Array, w: float) -> void:
	var n := pts.size()
	var prof := PackedFloat32Array()
	prof.resize(n)
	for i in n:
		prof[i] = height_at(pts[i].x, pts[i].y)
	for _pass in 4:
		var nxt := prof.duplicate()
		for i in n:
			var acc := 0.0
			var cnt := 0
			for o in range(-6, 7):
				acc += prof[clampi(i + o, 0, n - 1)]
				cnt += 1
			nxt[i] = acc / cnt
		prof = nxt
	var best := {}
	var reach := w * 0.5 + 6.0
	var rc := int(reach / CELL) + 1
	for si in n:
		var p := pts[si]
		var ci := int((p.x - X0) / CELL)
		var cj := int((p.y - Z0) / CELL)
		for i in range(maxi(ci - rc, 0), mini(ci + rc, NX) + 1):
			for j in range(maxi(cj - rc, 0), mini(cj + rc, NZ) + 1):
				var d := Vector2(X0 + i * CELL, Z0 + j * CELL).distance_to(p)
				var idx := i * (NZ + 1) + j
				if d < reach and (not best.has(idx) or d < best[idx][0]):
					best[idx] = [d, si]
	for idx in best:
		var d: float = best[idx][0]
		var target: float = prof[best[idx][1]]
		heights[idx] = lerpf(target, heights[idx], smoothstep(w * 0.5 + 1.0, reach, d))

## Nappe d'eau qui tombe de lip (y = top_y) jusqu'à foot (y = bottom_y).
func _waterfall_sheet(lip: Vector2, foot: Vector2, top_y: float, bottom_y: float, half_w: float) -> void:
	var dir := (foot - lip).normalized()
	var side := Vector2(-dir.y, dir.x) * half_w
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for s in steps + 1:
		var t := float(s) / steps
		var p := lip.lerp(foot, pow(t, 1.8))
		var y := lerpf(top_y, bottom_y, t * t * 0.6 + t * 0.4)
		var l3 := Vector3(p.x + side.x, y, p.y + side.y)
		var r3 := Vector3(p.x - side.x, y, p.y - side.y)
		if s > 0:
			var out := Vector3(dir.x, 0.4, dir.y).normalized()
			Kit._tri(st, prev_l, l3, r3, out, Color.WHITE)
			Kit._tri(st, prev_l, r3, prev_r, out, Color.WHITE)
		prev_l = l3
		prev_r = r3
	var fall := MeshInstance3D.new()
	fall.mesh = st.commit()
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.82, 0.93, 0.98, 0.78)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fall.material_override = fm
	add_child(fall)
	k.cylinder(null, Vector3(foot.x, bottom_y + 0.5, foot.y), half_w + 1.0, half_w + 3.0, 1.2, Color(0.92, 0.96, 1.0, 0.55), 12)

func _water_disk(c: Vector2, r: float, level: float, id: String) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.02
	cm.radial_segments = 32
	mi.mesh = cm
	mi.material_override = k.mat(Kit.WATER)
	mi.position = Vector3(c.x, level, c.y)
	add_child(mi)
	_water_area(id, Vector3(c.x, level, c.y), Vector3(r * 2.0, 8.0, r * 2.0), 0.0, level, true)

func _forest() -> void:
	# Eau.
	_water_ribbon(brook_pts, brook_lvl, FL.BROOK_HW + 0.8)
	_water_strip_areas("ruisseau", brook_pts, brook_lvl, FL.BROOK_HW, 4)
	_water_ribbon(creek_pts, creek_lvl, FL.CREEK_HW + 1.2)
	_water_strip_areas("ruisseau", creek_pts, creek_lvl, FL.CREEK_HW, 4)
	_water_disk(FL.pool(), FL.POOL_R * 1.05, pool_level, "bassin_falaise")
	var ec: Vector2 = FL.CLEARINGS[2][1]
	_water_disk(ec, FL.ETANG_R * 1.1, pond_level, "etang")
	var lip: Vector2 = brook_pts[brook_pts.size() - 1]
	var foot := FL.cliff_point(FL.edge_u(60.0) + FL.POOL_U - 6.0, 60.0)
	_waterfall_sheet(lip, foot, brook_lvl[brook_lvl.size() - 1] + 0.05, pool_level, FL.BROOK_HW + 1.6)
	set_meta("cliff_waterfall_foot", Vector3(foot.x, pool_level, foot.y))
	# Sentiers.
	for t in trails:
		_road(t[0], t[1])
	# Végétation, clairières, belvédère.
	var forest := Forest.new()
	forest.name = "Forest"
	add_child(forest)
	forest.build(self)
