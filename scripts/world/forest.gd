extends Node3D
## FORÊT au sud-ouest de la ville (plan : forest_layout.gd ; relief et eau : world.gd).
##
## Style voxel (comme l'image de référence) : chaque arbre, buisson ou rocher est
## un petit modèle en cubes généré au lancement, puis répété avec des MultiMesh.
##   - Arbres : chênes, pins, érables rouges, bouleaux, vieux arbres géants.
##     Découpage en morceaux de 160 m ; modèle détaillé de près, silhouette
##     simplifiée au loin (visibility_range). Troncs solides (et escaladables).
##   - Buissons, rochers, troncs couchés : par morceaux, visibles de près.
##   - Herbes, fougères, fleurs, champignons : tapis de sol régénéré autour de la
##     caméra (déterministe, rien n'est stocké).
##   - Clairières (bûcheron, autel, étang), ponton du lac, panneaux aux croisements,
##     BELVÉDÈRE au bord de la falaise.

const Kit := preload("res://scripts/city/kit.gd")
const L := preload("res://scripts/world/layout.gd")
const FL := preload("res://scripts/world/forest_layout.gd")
const Wet := preload("res://scripts/world/wet.gd")

const TREE_CHUNK := 160.0
const SPACING := 9.0          # espacement moyen des arbres (grille perturbée)
const NEAR_END := 130.0       # modèle détaillé
const MID_END := 420.0        # modèle à voxels doubles ; au-delà : silhouettes simplifiées
const FAR_END := 3400.0
const PROP_END := 180.0       # buissons, rochers, troncs couchés
const COVER_R := 64.0         # rayon du tapis de sol autour de la caméra
const COVER_STEP := 2.2

const ZONE_LABELS := {
	"foret": "Forêt du Sud-Ouest",
	"falaise_panorama": "Falaise du Panorama",
	"cascade_falaise": "Cascade de la falaise",
	"clairiere_bucheron": "Clairière du bûcheron",
	"clairiere_autel": "Clairière de l'autel",
	"clairiere_etang": "Clairière de l'étang",
	"ponton_lac": "Ponton du lac",
}

var world
var k
var models := {}          # nom -> {"near": Mesh, "mid": Mesh, "far": Mesh, "trunk": Vector2 (largeur, hauteur)}
var tree_count := 0
var prop_count := 0
var trees: Array = []     # [Vector3 position, nom du modèle, échelle] (tests, quêtes)
var _blocked := PackedByteArray()
var _mat: StandardMaterial3D
var _cover := {}          # nom -> MultiMeshInstance3D (tapis de sol)
var _cover_center := Vector2(INF, INF)
var _rng := RandomNumberGenerator.new()

# --- Construction ---------------------------------------------------------------------

func build(w) -> void:
	world = w
	k = Kit.new(self)
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 1.0
	_build_models()
	_block_areas()
	_clearings_and_viewpoint()
	_place_trees_and_props()
	_ground_cover_setup()
	_zones()

# --- Modèles voxel ----------------------------------------------------------------------

const DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const SHADE := [0.90, 0.86, 1.06, 0.62, 0.95, 0.82]

## Ajoute les faces visibles d'un ensemble de voxels (clé Vector3i -> couleur).
static func _emit(st: SurfaceTool, vox: Dictionary, vs: float, off: Vector3) -> void:
	for key in vox:
		var col: Color = vox[key]
		var b: Vector3 = off + Vector3(key) * vs
		for d in 6:
			var dir: Vector3i = DIRS[d]
			if vox.has(key + dir):
				continue
			var n := Vector3(dir)
			var c := Color(col.r * SHADE[d], col.g * SHADE[d], col.b * SHADE[d])
			var q := _face(b, vs, d)
			Kit._tri(st, q[0], q[1], q[2], n, c)
			Kit._tri(st, q[0], q[2], q[3], n, c)

static func _face(b: Vector3, s: float, d: int) -> Array:
	match d:
		0: return [b + Vector3(s, 0, 0), b + Vector3(s, s, 0), b + Vector3(s, s, s), b + Vector3(s, 0, s)]
		1: return [b, b + Vector3(0, 0, s), b + Vector3(0, s, s), b + Vector3(0, s, 0)]
		2: return [b + Vector3(0, s, 0), b + Vector3(0, s, s), b + Vector3(s, s, s), b + Vector3(s, s, 0)]
		3: return [b, b + Vector3(s, 0, 0), b + Vector3(s, 0, s), b + Vector3(0, 0, s)]
		4: return [b + Vector3(0, 0, s), b + Vector3(s, 0, s), b + Vector3(s, s, s), b + Vector3(0, s, s)]
		_: return [b, b + Vector3(0, s, 0), b + Vector3(s, s, 0), b + Vector3(s, 0, 0)]

## Version grossière (voxels deux fois plus gros) d'un modèle, pour la distance moyenne.
func _mesh_mid(parts: Array) -> Mesh:
	var out := []
	for p in parts:
		var acc := {}
		for key in p[0]:
			var k2 := Vector3i(floori(key.x / 2.0), floori(key.y / 2.0), floori(key.z / 2.0))
			if not acc.has(k2):
				acc[k2] = [0, Color(0, 0, 0)]
			acc[k2][0] += 1
			acc[k2][1] += p[0][key]
		var vox := {}
		var need := 1 if p[0].size() < 60 else 3
		for k2 in acc:
			if acc[k2][0] >= need:
				vox[k2] = acc[k2][1] / float(acc[k2][0])
		out.append([vox, p[1] * 2.0, p[2]])
	return _mesh(out)

var _last_parts: Array = []

## Modèle = liste de [voxels, taille du voxel, décalage]. Renvoie un maillage.
func _mesh(parts: Array) -> Mesh:
	_last_parts = parts
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		_emit(st, p[0], p[1], p[2])
	var m := st.commit()
	m.surface_set_material(0, _mat)
	return m

func _vary(c: Color, amount: float) -> Color:
	var f := 1.0 + _rng.randf_range(-amount, amount)
	return Color(c.r * f, c.g * f, c.b * f)

## Masse de feuillage : union d'ellipsoïdes bruitées, voxels de taille vs.
## blobs : [[centre (m), rayons (m)], ...]
func _foliage(blobs: Array, vs: float, palette: Array, holes := 0.12) -> Dictionary:
	var vox := {}
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for b in blobs:
		lo = lo.min(b[0] - b[1])
		hi = hi.max(b[0] + b[1])
	for x in range(int(floor(lo.x / vs)), int(ceil(hi.x / vs)) + 1):
		for y in range(int(floor(lo.y / vs)), int(ceil(hi.y / vs)) + 1):
			for z in range(int(floor(lo.z / vs)), int(ceil(hi.z / vs)) + 1):
				var p := (Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5)) * vs
				var inside := false
				var top := 0.0
				for b in blobs:
					var q: Vector3 = (p - b[0]) / b[1]
					var dd := q.length_squared()
					if dd < 1.0 + _rng.randf_range(-0.22, 0.12):
						inside = true
						top = maxf(top, q.y)
				if inside:
					var t := clampf(top * 0.5 + 0.5, 0.0, 1.0)
					var col: Color = palette[0].lerp(palette[1], t)
					if _rng.randf() < 0.18:
						col = palette[2]
					vox[Vector3i(x, y, z)] = _vary(col, 0.07)
	# Trous seulement en surface (à l'intérieur ils ne créent que des faces cachées).
	if holes > 0.0:
		var drop := []
		for key in vox:
			for dir in DIRS:
				if not vox.has(key + dir):
					if _rng.randf() < holes:
						drop.append(key)
					break
		for key in drop:
			vox.erase(key)
	return vox

## Tronc vertical (carré de w voxels) + évasement au pied + branches.
func _trunk(h: float, vs: float, w: int, bark: Color, branches := 2, flare := true, birch := false) -> Dictionary:
	var vox := {}
	var n := int(h / vs)
	for y in n:
		for x in w:
			for z in w:
				var c := _vary(bark, 0.08)
				if birch:
					c = Color(0.88, 0.86, 0.80) if _rng.randf() > 0.22 else Color(0.15, 0.14, 0.13)
				vox[Vector3i(x - w / 2, y, z - w / 2)] = c
	if flare:
		for y in 2:
			for x in range(-1, w + 1):
				for z in range(-1, w + 1):
					if (x == -1 or x == w or z == -1 or z == w) and _rng.randf() < 0.7 - y * 0.3:
						vox[Vector3i(x - w / 2, y, z - w / 2)] = _vary(bark.darkened(0.15), 0.08)
	for i in branches:
		var dir := Vector2.from_angle(_rng.randf() * TAU)
		var y0 := int(n * _rng.randf_range(0.55, 0.85))
		for s in range(1, 4 + w):
			var p := dir * s
			vox[Vector3i(int(round(p.x)), y0 + s / 2, int(round(p.y)))] = _vary(bark, 0.08)
	return vox

## Silhouette lointaine : tronc + quelques gros cubes.
func _far_model(trunk_h: float, trunk_w: float, canopy: Array, col: Color) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, trunk_h * 0.5, 0), Vector3(trunk_w, trunk_h, trunk_w), Color(0.30, 0.20, 0.13))
	for b in canopy:
		_box(st, b[0], b[1] * 2.0, col.lerp(Color.BLACK, 0.05 * canopy.find(b)))
	var m := st.commit()
	m.surface_set_material(0, _mat)
	return m

static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	var b := c - size * 0.5
	for d in 6:
		if d == 3:
			continue
		var q := _face(Vector3.ZERO, 1.0, d)
		var pts := []
		for v in q:
			pts.append(b + v * size)
		var c2 := Color(col.r * SHADE[d], col.g * SHADE[d], col.b * SHADE[d])
		Kit._tri(st, pts[0], pts[1], pts[2], Vector3(DIRS[d]), c2)
		Kit._tri(st, pts[0], pts[2], pts[3], Vector3(DIRS[d]), c2)

const LEAF_OAK := [Color(0.13, 0.30, 0.10), Color(0.36, 0.55, 0.16), Color(0.22, 0.42, 0.12)]
const LEAF_PINE := [Color(0.08, 0.22, 0.12), Color(0.18, 0.36, 0.16), Color(0.11, 0.27, 0.13)]
const LEAF_MAPLE := [Color(0.50, 0.08, 0.06), Color(0.86, 0.30, 0.10), Color(0.70, 0.16, 0.08)]
const LEAF_BIRCH := [Color(0.30, 0.46, 0.14), Color(0.62, 0.72, 0.26), Color(0.46, 0.60, 0.20)]
const BARK := Color(0.33, 0.22, 0.14)

func _add(name: String, near: Mesh, far: Mesh, trunk: Vector2) -> void:
	var mid: Mesh = null
	if far != null:
		var parts := _last_parts
		mid = _mesh_mid(parts)
		_last_parts = parts
	models[name] = {"near": near, "mid": mid, "far": far, "trunk": trunk}
	# Matériau météo : humidité + balancement dans le vent selon la famille.
	var m := _mat_for(name)
	for mesh in [near, mid, far]:
		if mesh != null:
			mesh.surface_set_material(0, m)

## Arbres : sommet qui bouge de ~0,5 m par vent fort ; buissons et herbes moins.
func _mat_for(name: String) -> Material:
	var opts := {"vertex_color": true, "roughness": 1.0, "puddles": false}
	if name.begins_with("chene") or name.begins_with("erable") or name.begins_with("bouleau"):
		opts.merge({"sway": 0.55, "sway_height": 11.0})
	elif name.begins_with("pin"):
		opts.merge({"sway": 0.45, "sway_height": 13.0})
	elif name == "geant":
		opts.merge({"sway": 0.5, "sway_height": 18.0})
	elif name.begins_with("buisson") or name.begins_with("fougere"):
		opts.merge({"sway": 0.18, "sway_height": 2.0})
	elif name == "herbe" or name.begins_with("fleur"):
		opts.merge({"sway": 0.12, "sway_height": 0.6})
	return Wet.material(Color.WHITE, opts)

func _build_models() -> void:
	# Chênes (3 variantes).
	for v in 3:
		_rng.seed = 100 + v
		var th := _rng.randf_range(4.5, 6.5)
		var r := _rng.randf_range(3.6, 4.6)
		var blobs := [[Vector3(0, th + 2.2, 0), Vector3(r, r * 0.72, r)]]
		for i in 3:
			var a := _rng.randf() * TAU
			blobs.append([Vector3(cos(a) * r * 0.65, th + _rng.randf_range(1.0, 3.4), sin(a) * r * 0.65), Vector3.ONE * r * _rng.randf_range(0.5, 0.7)])
		var near := _mesh([[_trunk(th + 2.0, 1.0, 1, BARK, 3), 1.0, Vector3(0, 0, 0)], [_foliage(blobs, 1.1, LEAF_OAK), 1.1, Vector3.ZERO]])
		_add("chene%d" % v, near, _far_model(th, 1.0, [[Vector3(0, th + 2.2, 0), Vector3(r, r * 0.75, r)]], LEAF_OAK[2]), Vector2(1.0, th))
	# Pins (3 variantes) : étages carrés décroissants.
	for v in 3:
		_rng.seed = 200 + v
		var h := _rng.randf_range(11.0, 15.0)
		var vox := {}
		var vs := 0.9
		var y := 2.6
		var r0 := _rng.randf_range(3.0, 3.8)
		while y < h:
			var t := (y - 2.6) / (h - 2.6)
			var r := r0 * (1.0 - t) + 0.5
			var ri := int(r / vs)
			for x in range(-ri, ri + 1):
				for z in range(-ri, ri + 1):
					if Vector2(x, z).length() * vs <= r + _rng.randf_range(-0.4, 0.3):
						var col: Color = LEAF_PINE[0].lerp(LEAF_PINE[1], t)
						if _rng.randf() < 0.15:
							col = LEAF_PINE[2]
						vox[Vector3i(x, int(y / vs), z)] = _vary(col, 0.06)
						if Vector2(x, z).length() * vs < r * 0.6:
							vox[Vector3i(x, int(y / vs) + 1, z)] = _vary(col, 0.06)
			y += vs * 2.0
		var near := _mesh([[_trunk(h * 0.75, 1.0, 1, BARK.darkened(0.1), 0, false), 1.0, Vector3.ZERO], [vox, vs, Vector3.ZERO]])
		_add("pin%d" % v, near, _far_model(3.0, 0.9, [[Vector3(0, 4.5, 0), Vector3(r0, 2.0, r0)], [Vector3(0, 8.0, 0), Vector3(r0 * 0.65, 2.0, r0 * 0.65)], [Vector3(0, 11.0, 0), Vector3(r0 * 0.35, 2.0, r0 * 0.35)]], LEAF_PINE[0]), Vector2(0.9, 3.0))
	# Érables rouges (2 variantes).
	for v in 2:
		_rng.seed = 300 + v
		var th := _rng.randf_range(3.5, 5.0)
		var r := _rng.randf_range(2.8, 3.6)
		var blobs := [[Vector3(0, th + 1.8, 0), Vector3(r, r * 0.8, r)], [Vector3(r * 0.5, th + 2.6, 0.3), Vector3.ONE * r * 0.6]]
		var near := _mesh([[_trunk(th + 1.5, 1.0, 1, BARK, 2), 1.0, Vector3.ZERO], [_foliage(blobs, 1.0, LEAF_MAPLE), 1.0, Vector3.ZERO]])
		_add("erable%d" % v, near, _far_model(th, 1.0, [[Vector3(0, th + 1.8, 0), Vector3(r, r * 0.8, r)]], LEAF_MAPLE[2]), Vector2(1.0, th))
	# Bouleaux (2 variantes) : troncs clairs, feuillage haut et étroit.
	for v in 2:
		_rng.seed = 400 + v
		var th := _rng.randf_range(6.0, 8.0)
		var blobs := [[Vector3(0, th + 2.0, 0), Vector3(2.4, 3.6, 2.4)], [Vector3(0.6, th + 0.6, 0.2), Vector3(1.6, 1.6, 1.6)]]
		var near := _mesh([[_trunk(th + 3.0, 0.5, 1, BARK, 1, false, true), 0.5, Vector3.ZERO], [_foliage(blobs, 0.9, LEAF_BIRCH, 0.2), 0.9, Vector3.ZERO]])
		_add("bouleau%d" % v, near, _far_model(th, 0.5, [[Vector3(0, th + 2.0, 0), Vector3(2.2, 3.4, 2.2)]], LEAF_BIRCH[1]), Vector2(0.5, th))
	# Vieil arbre géant (clairières, belvédère).
	_rng.seed = 500
	var gblobs := [[Vector3(0, 13.0, 0), Vector3(8.5, 4.5, 8.5)]]
	for i in 5:
		var a := i * TAU / 5.0 + 0.3
		gblobs.append([Vector3(cos(a) * 6.5, 11.5 + _rng.randf_range(-1.0, 2.5), sin(a) * 6.5), Vector3.ONE * _rng.randf_range(3.5, 4.5)])
	var gt := _trunk(12.0, 0.5, 4, BARK.darkened(0.05), 6)
	_add("geant", _mesh([[gt, 0.5, Vector3.ZERO], [_foliage(gblobs, 1.4, LEAF_OAK), 1.4, Vector3.ZERO]]), _far_model(11.0, 2.0, [[Vector3(0, 13, 0), Vector3(9, 5, 9)]], LEAF_OAK[2]), Vector2(2.0, 10.0))
	# Buissons.
	for v in 3:
		_rng.seed = 600 + v
		var r := _rng.randf_range(0.9, 1.5)
		var pal := LEAF_OAK if v < 2 else LEAF_BIRCH
		_add("buisson%d" % v, _mesh([[_foliage([[Vector3(0, r * 0.6, 0), Vector3(r * 1.3, r, r * 1.3)], [Vector3(r * 0.6, r * 0.5, 0.2), Vector3.ONE * r * 0.7]], 0.45, pal, 0.05), 0.45, Vector3.ZERO]]), null, Vector2.ZERO)
	# Rochers moussus.
	for v in 3:
		_rng.seed = 700 + v
		var r := _rng.randf_range(1.0, 2.2)
		var rock := _foliage([[Vector3(0, r * 0.4, 0), Vector3(r * 1.2, r * 0.8, r)], [Vector3(r * 0.4, r * 0.7, 0.2), Vector3.ONE * r * 0.6]], 0.5, [Color(0.36, 0.35, 0.34), Color(0.55, 0.53, 0.50), Color(0.30, 0.42, 0.18)], 0.0)
		_add("rocher%d" % v, _mesh([[rock, 0.5, Vector3.ZERO]]), null, Vector2(r * 2.0, r))
	# Blocs de paroi (gris-brun, mousse au sommet).
	for v in 3:
		_rng.seed = 750 + v
		var blk := _foliage([[Vector3(0, 1.0, 0), Vector3(1.6, 1.3, 1.4)], [Vector3(0.7, 1.6, 0.3), Vector3(0.9, 0.8, 0.9)]], 0.55, [Color(0.36, 0.34, 0.32), Color(0.50, 0.44, 0.37), Color(0.30, 0.40, 0.18)], 0.0)
		_add("paroi%d" % v, _mesh([[blk, 0.55, Vector3.ZERO]]), null, Vector2(2.4, 2.0))
	# Troncs couchés.
	for v in 2:
		_rng.seed = 800 + v
		var lv := {}
		var len := _rng.randi_range(9, 14)
		for x in len:
			for y in 2:
				for z in 2:
					var c := _vary(BARK, 0.1)
					if y == 1 and _rng.randf() < 0.35:
						c = _vary(Color(0.28, 0.45, 0.16), 0.1)
					lv[Vector3i(x - len / 2, y, z - 1)] = c
		_add("tronc%d" % v, _mesh([[lv, 0.5, Vector3.ZERO]]), null, Vector2(len * 0.5, 1.0))
	# Tapis de sol : herbes, fougères, fleurs, champignons.
	_rng.seed = 900
	var grass := {}
	for i in 7:
		var x := _rng.randi_range(-2, 2)
		var z := _rng.randi_range(-2, 2)
		for y in _rng.randi_range(1, 3):
			grass[Vector3i(x, y, z)] = _vary(Color(0.36, 0.56, 0.18), 0.12)
	_add("herbe", _mesh([[grass, 0.18, Vector3.ZERO]]), null, Vector2.ZERO)
	var fern := {}
	for a in 5:
		var d := Vector2.from_angle(a * TAU / 5.0)
		for s in 4:
			fern[Vector3i(int(round(d.x * s)), 1 + int(s < 2), int(round(d.y * s)))] = _vary(Color(0.20, 0.42, 0.14), 0.1)
	_add("fougere", _mesh([[fern, 0.25, Vector3.ZERO]]), null, Vector2.ZERO)
	for v in 3:
		var fl := {}
		var petal: Color = [Color(0.92, 0.85, 0.35), Color(0.85, 0.40, 0.55), Color(0.92, 0.92, 0.95)][v]
		for i in 4:
			var x := _rng.randi_range(-2, 2)
			var z := _rng.randi_range(-2, 2)
			fl[Vector3i(x, 0, z)] = Color(0.28, 0.50, 0.18)
			fl[Vector3i(x, 1, z)] = _vary(petal, 0.08)
		_add("fleur%d" % v, _mesh([[fl, 0.16, Vector3.ZERO]]), null, Vector2.ZERO)
	var mush := {Vector3i(0, 0, 0): Color(0.92, 0.88, 0.80)}
	for x in range(-1, 2):
		for z in range(-1, 2):
			mush[Vector3i(x, 1, z)] = Color(0.78, 0.14, 0.10) if (x + z) % 2 == 0 else Color(0.95, 0.92, 0.88)
	_add("champignon", _mesh([[mush, 0.14, Vector3.ZERO]]), null, Vector2.ZERO)

# --- Zones réservées (pas d'arbres) ---------------------------------------------------------

func _cell(x: float, z: float) -> int:
	var i := clampi(int(round((x - world.X0) / world.CELL)), 0, world.NX)
	var j := clampi(int(round((z - world.Z0) / world.CELL)), 0, world.NZ)
	return i * (world.NZ + 1) + j

func _mark_circle(c: Vector2, r: float) -> void:
	var rc := int(r / world.CELL) + 1
	var ci := int(round((c.x - world.X0) / world.CELL))
	var cj := int(round((c.y - world.Z0) / world.CELL))
	for i in range(maxi(ci - rc, 0), mini(ci + rc, world.NX) + 1):
		for j in range(maxi(cj - rc, 0), mini(cj + rc, world.NZ) + 1):
			if Vector2(world.X0 + i * world.CELL, world.Z0 + j * world.CELL).distance_to(c) <= r:
				_blocked[i * (world.NZ + 1) + j] = 1

func _mark_line(pts: PackedVector2Array, r: float) -> void:
	for p in pts:
		_mark_circle(p, r)

func is_blocked(x: float, z: float) -> bool:
	return _blocked[_cell(x, z)] == 1

func _block_areas() -> void:
	_blocked.resize((world.NX + 1) * (world.NZ + 1))
	_blocked.fill(0)
	for t in world.trails:
		_mark_line(t[0], t[1] * 0.5 + 4.5)   # + demi-diagonale de cellule
	for r in world.roads:
		_mark_line(r[0], r[1] * 0.5 + 3.0)
	_mark_line(world.creek_pts, FL.CREEK_HW + 2.5)
	_mark_line(world.brook_pts, FL.BROOK_HW + 2.0)
	_mark_circle(FL.pool(), FL.POOL_R + 4.0)
	for c in FL.CLEARINGS:
		_mark_circle(c[1], c[2])
	_mark_circle(FL.viewpoint(), 24.0)
	for i in 10:   # vue dégagée devant le belvédère
		_mark_circle(FL.viewpoint() + FL.cliff_dir() * (i * 6.0), 14.0 + i * 2.0)

# --- Placement des arbres et du décor -----------------------------------------------------

func _slope_ny(x: float, z: float) -> float:
	var hl: float = world.height_at(x - 2.0, z)
	var hr: float = world.height_at(x + 2.0, z)
	var hd: float = world.height_at(x, z - 2.0)
	var hu: float = world.height_at(x, z + 2.0)
	return Vector3(hl - hr, 4.0, hd - hu).normalized().y

func _is_wet(x: float, z: float, h: float) -> bool:
	var idx := _cell(x, z)
	if world._ridx[idx] >= 0 and world._rdist[idx] < world.RIVER_HW + 6.0:
		return true
	if Vector2(x, z).distance_to(world.LAKE_C) < world.LAKE_R * 1.6 and h < world.lake_level + 1.0:
		return true
	if Vector2(x, z).distance_to(FL.CLEARINGS[2][1]) < FL.ETANG_R + 3.0:
		return true
	return false

func _pick_tree(x: float, z: float, h: float, n: float) -> String:
	var roll := _rng.randf()
	var high := FL.plateau(x, z) > 25.0 or h > 36.0
	var near_water := Vector2(x, z).distance_to(world.LAKE_C) < 220.0 or _near_creek(x, z)
	if n > 0.55 and roll < 0.7:
		return "erable%d" % (_rng.randi() % 2)
	if high and roll < 0.65:
		return "pin%d" % (_rng.randi() % 3)
	if near_water and roll < 0.45:
		return "bouleau%d" % (_rng.randi() % 2)
	if roll < 0.14:
		return "pin%d" % (_rng.randi() % 3)
	if roll < 0.2:
		return "bouleau%d" % (_rng.randi() % 2)
	return "chene%d" % (_rng.randi() % 3)

func _near_creek(x: float, z: float) -> bool:
	for i in range(0, world.creek_pts.size(), 4):
		if world.creek_pts[i].distance_to(Vector2(x, z)) < 40.0:
			return true
	return false

func _place_trees_and_props() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.006
	var dense := FastNoiseLite.new()
	dense.seed = 78
	dense.frequency = 0.004
	_rng.seed = 4242
	var inst := {}        # [morceau, modèle] -> Array[Transform3D]
	var shapes := {}      # morceau -> Array[[Transform3D, Vector3 taille]]
	var lo: Vector2 = FL.C - Vector2.ONE * (FL.R + 120.0)
	var hi: Vector2 = FL.C + Vector2.ONE * (FL.R + 120.0)
	var x := lo.x
	while x < hi.x:
		var z := lo.y
		while z < hi.y:
			var p := Vector2(x + _rng.randf_range(-0.42, 0.42) * SPACING, z + _rng.randf_range(-0.42, 0.42) * SPACING)
			z += SPACING
			var fw: float = world.forest_weight(p.x, p.y)
			var density := 0.62 + 0.38 * (dense.get_noise_2d(p.x, p.y) * 0.5 + 0.5)
			var r := _rng.randf()
			if r > fw * density or is_blocked(p.x, p.y):
				continue
			var h: float = world.height_at(p.x, p.y)
			if _is_wet(p.x, p.y, h):
				continue
			var ny := _slope_ny(p.x, p.y)
			if ny < 0.72:
				if ny > 0.45:
					if _rng.randf() < 0.25:
						_add_inst(inst, shapes, "rocher%d" % (_rng.randi() % 3), Vector3(p.x, h - 0.4, p.y), _rng.randf_range(1.0, 2.2))
				else:
					_cliff_rocks(inst, shapes, p)
				continue
			var name := _pick_tree(p.x, p.y, h, noise.get_noise_2d(p.x, p.y))
			var s := _rng.randf_range(0.8, 1.3)
			if _rng.randf() < 0.008:
				name = "geant"
				s = _rng.randf_range(0.8, 1.0)
			_add_inst(inst, shapes, name, Vector3(p.x, h - 0.5, p.y), s)
			trees.append([Vector3(p.x, h, p.y), name, s])
			tree_count += 1
			# Sous-bois autour de l'arbre.
			var q := _rng.randf()
			var off := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(3.0, 4.5)
			var pp := p + off
			if is_blocked(pp.x, pp.y):
				continue
			var hp: float = world.height_at(pp.x, pp.y)
			if q < 0.30:
				_add_inst(inst, shapes, "buisson%d" % (_rng.randi() % 3), Vector3(pp.x, hp - 0.2, pp.y), _rng.randf_range(0.8, 1.5))
			elif q < 0.36:
				_add_inst(inst, shapes, "rocher%d" % (_rng.randi() % 3), Vector3(pp.x, hp - 0.3, pp.y), _rng.randf_range(0.6, 1.3))
			elif q < 0.385:
				_add_inst(inst, shapes, "tronc%d" % (_rng.randi() % 2), Vector3(pp.x, hp - 0.15, pp.y), 1.0)
		x += SPACING
	# Arbres et décor placés à la main (clairières, belvédère).
	for e in _manual:
		_add_inst(inst, shapes, e[0], e[1], e[2], e[3])
		if e[0] == "geant":
			trees.append([e[1], e[0], e[2]])
			tree_count += 1
	_build_instances(inst, shapes)

var _manual: Array = []   # [modèle, position, échelle, rotation]

## Parois (falaise, pitons) : blocs de roche voxel incrustés à différentes hauteurs.
func _cliff_rocks(inst: Dictionary, shapes: Dictionary, p: Vector2) -> void:
	var gx: float = world.height_at(p.x + 2.0, p.y) - world.height_at(p.x - 2.0, p.y)
	var gz: float = world.height_at(p.x, p.y + 2.0) - world.height_at(p.x, p.y - 2.0)
	var down := -Vector2(gx, gz).normalized()   # vers le bas de la paroi
	for i in 5:
		var q := p + down * _rng.randf_range(-6.0, 8.0) + Vector2(-down.y, down.x) * _rng.randf_range(-4.0, 4.0)
		if _slope_ny(q.x, q.y) > 0.5:
			continue
		var hq: float = world.height_at(q.x, q.y)
		var s := _rng.randf_range(1.3, 2.6)
		var into := Vector3(-down.x, 0, -down.y) * s * 0.6   # enfoncé dans la paroi
		_add_inst(inst, shapes, "paroi%d" % (_rng.randi() % 3), Vector3(q.x, hq - s * 0.9, q.y) + into, s)

func _add_inst(inst: Dictionary, shapes: Dictionary, name: String, pos: Vector3, s: float, rot := NAN) -> void:
	var ck := Vector2i(int(floor(pos.x / TREE_CHUNK)), int(floor(pos.z / TREE_CHUNK)))
	var key := [ck, name]
	if not inst.has(key):
		inst[key] = []
	var ry := _rng.randf() * TAU if is_nan(rot) else rot
	var b := Basis(Vector3.UP, ry).scaled(Vector3.ONE * s)
	inst[key].append(Transform3D(b, pos))
	var tr: Vector2 = models[name]["trunk"]
	if tr.x > 0.0:
		if not shapes.has(ck):
			shapes[ck] = []
		if name.begins_with("tronc"):
			shapes[ck].append([Transform3D(Basis(Vector3.UP, ry), pos + Vector3(0, 0.5, 0)), Vector3(tr.x * s, 1.0, 1.0)])
		elif name.begins_with("paroi"):
			pass   # décor de paroi : on escalade la falaise elle-même, sans buter sur les blocs
		elif name.begins_with("rocher"):
			shapes[ck].append([Transform3D(Basis(Vector3.UP, ry), pos + Vector3(0, tr.y * s * 0.5, 0)), Vector3(tr.x * s * 0.8, tr.y * s, tr.x * s * 0.7)])
		else:
			var w := tr.x * s
			shapes[ck].append([Transform3D(Basis.IDENTITY, pos + Vector3(0, tr.y * s * 0.5, 0)), Vector3(w, tr.y * s, w)])

func _mm(mesh: Mesh, xforms: Array, center: Vector3, begin: float, end: float, shadows: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var t: Transform3D = xforms[i]
		mm.set_instance_transform(i, Transform3D(t.basis, t.origin - center))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = center
	mi.visibility_range_begin = begin
	mi.visibility_range_end = end
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _build_instances(inst: Dictionary, shapes: Dictionary) -> void:
	var far := {}   # [morceau, famille] -> transforms (silhouettes regroupées par famille)
	for key in inst:
		var ck: Vector2i = key[0]
		var name: String = key[1]
		var center := Vector3((ck.x + 0.5) * TREE_CHUNK, 0, (ck.y + 0.5) * TREE_CHUNK)
		var xf: Array = inst[key]
		var m: Dictionary = models[name]
		var is_tree: bool = m["far"] != null
		var end := NEAR_END if is_tree else PROP_END
		if name.begins_with("paroi"):
			end = 1800.0   # les blocs font la texture des parois : visibles de loin
		if is_tree:
			_mm(m["near"], xf, center, 0.0, NEAR_END, true)
			_mm(m["mid"], xf, center, NEAR_END - 5.0, MID_END, true)
			far[[ck, name]] = xf
		else:
			_mm(m["near"], xf, center, 0.0, end, not name.begins_with("buisson"))
			prop_count += xf.size()
	for fk in far:
		var ck: Vector2i = fk[0]
		var center := Vector3((ck.x + 0.5) * TREE_CHUNK, 0, (ck.y + 0.5) * TREE_CHUNK)
		_mm(models[fk[1]]["far"], far[fk], center, MID_END - 10.0, FAR_END, false)
	# Collisions : un corps statique par morceau.
	for ck in shapes:
		var body := StaticBody3D.new()
		body.name = "Troncs_%d_%d" % [ck.x, ck.y]
		for s in shapes[ck]:
			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = s[1]
			col.shape = bs
			col.transform = s[0]
			body.add_child(col)
		add_child(body)

# --- Tapis de sol autour de la caméra --------------------------------------------------------

const COVER_KINDS := ["herbe", "fougere", "fleur0", "fleur1", "fleur2", "champignon"]

func _ground_cover_setup() -> void:
	for n in COVER_KINDS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = models[n]["near"]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_cover[n] = mi

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := Vector2(cam.global_position.x, cam.global_position.z)
	if p.distance_to(_cover_center) > 12.0:
		update_ground_cover(p)

## Régénère herbes, fougères, fleurs et champignons autour de c (déterministe).
func update_ground_cover(c: Vector2) -> void:
	_cover_center = c
	var lists := {}
	for n in COVER_KINDS:
		lists[n] = []
	if world.forest_weight(c.x, c.y) <= 0.0 and c.distance_to(FL.C) > FL.R + 200.0:
		for n in COVER_KINDS:
			_cover[n].multimesh.instance_count = 0
		return
	var i0 := int(floor((c.x - COVER_R) / COVER_STEP))
	var i1 := int(ceil((c.x + COVER_R) / COVER_STEP))
	var j0 := int(floor((c.y - COVER_R) / COVER_STEP))
	var j1 := int(ceil((c.y + COVER_R) / COVER_STEP))
	for i in range(i0, i1):
		for j in range(j0, j1):
			var hsh := hash(Vector2i(i, j))
			var r1 := float(hsh & 1023) / 1023.0
			var r2 := float((hsh >> 10) & 1023) / 1023.0
			var r3 := float((hsh >> 20) & 1023) / 1023.0
			var x := (i + r1) * COVER_STEP
			var z := (j + r2) * COVER_STEP
			if Vector2(x, z).distance_squared_to(c) > COVER_R * COVER_R:
				continue
			var fw: float = world.forest_weight(x, z)
			if r3 > fw * 0.9:
				continue
			var trail := is_blocked(x, z)
			var kind := ""
			if r3 < 0.42:
				kind = "herbe"
			elif r3 < 0.62:
				kind = "fougere"
			elif r3 < 0.70:
				kind = "fleur%d" % (hsh % 3)
			elif r3 < 0.72:
				kind = "champignon"
			else:
				continue
			if trail and not (kind == "herbe" and r1 < 0.3):
				continue
			var h: float = world.height_at(x, z)
			if h < world.lake_level + 0.3 and Vector2(x, z).distance_to(world.LAKE_C) < world.LAKE_R * 1.5:
				continue
			var s := 0.8 + r1 * 0.6
			lists[kind].append(Transform3D(Basis(Vector3.UP, r2 * TAU).scaled(Vector3.ONE * s), Vector3(x, h - 0.05, z)))
	for n in COVER_KINDS:
		var mm: MultiMesh = _cover[n].multimesh
		var l: Array = lists[n]
		mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i])

# --- Clairières, ponton, panneaux, belvédère --------------------------------------------------

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, world.height_at(p.x, p.y), p.y)

func _clearings_and_viewpoint() -> void:
	var dirt := Color(0.50, 0.40, 0.28)
	# Clairière du bûcheron : cabane, piles de bûches, souches, billot et hache.
	var cb: Vector2 = FL.CLEARINGS[0][1]
	# Cabane : à sa place prévue si elle est libre, sinon à la première place libre de la
	# clairière (liste d'emprises partagée, sentiers). Prévue en (-12, 10), elle était
	# posée sur le sentier principal qui traverse la clairière ; (-12, -3) la met à 11 m
	# de son axe, à l'écart du feu de camp et des souches.
	var hut_p := cb + Vector2(-12, 10)
	for o in [Vector2(-12, 10), Vector2(-12, -3), Vector2(-14, -8)]:
		if world.site_free(world.rect(cb + o, 0.6, 4.4, 3.5), 1.0, 1.5):
			hut_p = cb + o
			break
	world.reserve_node(_cabin(hut_p, 0.6))
	for i in 3:
		var lp := cb + Vector2(8 + i * 3.2, -6 + i * 1.5)
		var n: Node3D = k.node(self, _ground(lp), 0.6)
		for row in 3:
			for c in 4 - row:
				var cyl = k.cylinder(n, Vector3((c - (3 - row) * 0.5) * 0.55, 0.28 + row * 0.48, 0), 0.26, 0.26, 2.6, Kit.WOOD.lightened(0.1 * (c % 2)), 8)
				cyl.rotation.x = PI * 0.5
		k.collider(n, Vector3(0, 0.75, 0), Vector3(2.4, 1.5, 2.6))
	for i in 5:
		var sp := cb + Vector2.from_angle(i * 1.3 + 0.4) * (14.0 + i * 2.0)
		k.cylinder(self, _ground(sp) + Vector3(0, 0.3, 0), 0.45, 0.55, 0.7, Kit.WOOD.lightened(0.15), 10, true)
	var block := _ground(cb + Vector2(3, 4))
	k.cylinder(self, block + Vector3(0, 0.4, 0), 0.5, 0.55, 0.8, Kit.WOOD.lightened(0.2), 10, true)
	var axe: Node3D = k.node(self, block + Vector3(0, 0.8, 0), 0.4)
	var handle = k.box(axe, Vector3(0, 0.45, 0), Vector3(0.08, 0.9, 0.08), Kit.WOOD, false)
	handle.rotation.z = 0.35
	k.box(axe, Vector3(-0.12, 0.15, 0), Vector3(0.3, 0.2, 0.05), Color(0.55, 0.56, 0.58), false)
	_campfire(cb + Vector2(-4, -6))
	_signpost(cb + Vector2(10, 14), 2.4)
	# Clairière de l'autel : ruine de sanctuaire, piliers brisés, stèle, vieil arbre.
	var ca: Vector2 = FL.CLEARINGS[1][1]
	var base := _ground(ca)
	var shrine: Node3D = k.tag(k.node(self, base - Vector3(0, 0.4, 0), 0.3), "sanctuaire")
	k.box(shrine, Vector3(0, 0.4, 0), Vector3(12, 0.8, 12), Kit.STONE_DARK)
	k.box(shrine, Vector3(0, 1.0, 0), Vector3(8, 0.4, 8), Kit.STONE)
	k.box(shrine, Vector3(0, 0.6, 6.6), Vector3(4, 0.4, 1.4), Kit.STONE, false)
	for xs in [-1, 1]:
		for zs in [-1, 1]:
			var ph := 2.0 + absf(xs + zs * 2) * 0.9
			k.cylinder(shrine, Vector3(xs * 3.2, 1.2 + ph * 0.5, zs * 3.2), 0.35, 0.42, ph, Kit.LACQUER.darkened(0.35), 8, true)
	k.box(shrine, Vector3(0, 1.8, 0), Vector3(2.2, 1.2, 1.4), Kit.STONE)
	k.cylinder(shrine, Vector3(0, 2.7, 0), 0.35, 0.45, 0.6, Kit.GOLD.darkened(0.2), 10)
	k.box(shrine, Vector3(2.0, 1.6, 4.5), Vector3(1.2, 2.4, 0.35), Kit.STONE_DARK)    # stèle
	k.box(shrine, Vector3(-3.6, 1.4, -1.5), Vector3(1.8, 0.6, 0.6), Kit.STONE_DARK.lightened(0.1), false)   # pilier tombé
	world.reserve_node(shrine)
	_manual.append(["geant", _ground(ca + Vector2(-20, -14)) - Vector3(0, 0.5, 0), 1.0, 0.7])
	_signpost(ca + Vector2(18, 20), 0.6)
	# Clairière de l'étang : camp de chasseurs (tente, feu, séchoir).
	var ce: Vector2 = FL.CLEARINGS[2][1]
	var camp := ce + Vector2(18, -8)
	var tent: Node3D = k.tag(k.node(self, _ground(camp), 0.9), "tente")
	for s in [-1, 1]:
		var panel = k.box(tent, Vector3(s * 0.9, 1.1, 0), Vector3(0.08, 2.6, 3.6), Color(0.62, 0.55, 0.42))
		panel.rotation.z = -s * 0.62
	world.reserve_node(tent)
	_campfire(camp + Vector2(-4, 3))
	var rack: Node3D = k.node(self, _ground(camp + Vector2(4, 4)), 0.2)
	for xs in [-1, 1]:
		k.box(rack, Vector3(xs * 1.2, 1.0, 0), Vector3(0.12, 2.0, 0.12), Kit.WOOD)
	k.box(rack, Vector3(0, 1.9, 0), Vector3(2.6, 0.1, 0.1), Kit.WOOD, false)
	for i in 3:
		k.box(rack, Vector3(-0.7 + i * 0.7, 1.5, 0), Vector3(0.35, 0.7, 0.05), Color(0.55, 0.36, 0.24), false)
	_signpost(ce + Vector2(-16, -22), -2.6)
	# Ponton du lac.
	var shore := Vector2(-330, 575)
	var to_lake: Vector2 = (world.LAKE_C - shore).normalized()
	for s in 80:   # avance jusqu'au bord de l'eau
		var q: Vector2 = Vector2(-330, 575) + to_lake * float(s)
		if world.height_at(q.x, q.y) < world.lake_level + 0.3:
			shore = q - to_lake * 4.0
			break
	var deck_y: float = world.lake_level + 0.7
	var pier: Node3D = k.tag(k.node(self, Vector3(shore.x, 0, shore.y) + Vector3(to_lake.x, 0, to_lake.y) * 9.0, atan2(to_lake.x, to_lake.y)), "ponton")
	k.box(pier, Vector3(0, deck_y - 0.15, 0), Vector3(2.6, 0.3, 22.0), Kit.WOOD)
	for zz in range(-10, 11, 4):
		for xs in [-1, 1]:
			k.cylinder(pier, Vector3(xs * 1.2, deck_y - 1.5, zz), 0.14, 0.14, 3.0, Kit.WOOD.darkened(0.2), 6)
	var boat: Node3D = k.node(pier, Vector3(2.8, world.lake_level + 0.2, 6.0), 0.1)
	k.box(boat, Vector3.ZERO, Vector3(1.8, 0.6, 5.0), Kit.WOOD.darkened(0.1), false)
	world.reserve_node(pier)
	set_meta("pier", Vector3(shore.x, deck_y, shore.y) + Vector3(to_lake.x, 0, to_lake.y) * 12.0)
	_signpost(Vector2(-262, 470), 2.9)
	# Belvédère au bord de la falaise.
	_viewpoint()

## Cabane de bûcheron en rondins.
func _cabin(p: Vector2, rot: float) -> Node3D:
	var g := _ground(p)
	var n: Node3D = k.tag(k.node(self, g - Vector3(0, 0.3, 0), rot), "cabane")
	var log_col := Color(0.42, 0.28, 0.17)
	k.box(n, Vector3(0, 0.25, 0), Vector3(7.4, 0.5, 5.4), Kit.STONE_DARK)
	for row in 7:
		var y := 0.75 + row * 0.42
		var c := log_col.lightened(0.06 * (row % 2))
		k.box(n, Vector3(0, y, 2.5), Vector3(7.0, 0.4, 0.4), c, row == 0)
		k.box(n, Vector3(0, y, -2.5), Vector3(7.0, 0.4, 0.4), c, row == 0)
		k.box(n, Vector3(3.3, y, 0), Vector3(0.4, 0.4, 5.4), c.darkened(0.05), row == 0)
		if row > 4:
			k.box(n, Vector3(-3.3, y, 0), Vector3(0.4, 0.4, 5.4), c.darkened(0.05), false)
		else:
			k.box(n, Vector3(-3.3, y, 1.6), Vector3(0.4, 0.4, 2.2), c.darkened(0.05), false)
			k.box(n, Vector3(-3.3, y, -1.6), Vector3(0.4, 0.4, 2.2), c.darkened(0.05), false)
	k.collider(n, Vector3(0, 1.9, 2.5), Vector3(7.0, 3.0, 0.4))
	k.collider(n, Vector3(0, 1.9, -2.5), Vector3(7.0, 3.0, 0.4))
	k.collider(n, Vector3(3.3, 1.9, 0), Vector3(0.4, 3.0, 5.4))
	k.box(n, Vector3(-3.32, 1.4, 0), Vector3(0.1, 2.0, 1.0), Kit.DOOR, false)    # porte
	k.roof(n, Vector3(0, 3.7, 0), 8.6, 6.8, 2.0, Color(0.25, 0.22, 0.18), 0.4)
	k.box(n, Vector3(1.8, 4.6, 1.2), Vector3(0.7, 2.0, 0.7), Kit.STONE_DARK, false)   # cheminée
	k.smoke(n, Vector3(1.8, 5.8, 1.2))
	return n

func _campfire(c: Vector2) -> void:
	var g := _ground(c)
	for i in 8:
		var a := i * TAU / 8.0
		k.box(self, g + Vector3(cos(a) * 0.9, 0.15, sin(a) * 0.9), Vector3(0.4, 0.3, 0.4), Kit.STONE_DARK, false)
	for i in 3:
		var lg = k.cylinder(self, g + Vector3(0, 0.25, 0), 0.1, 0.1, 1.2, Kit.WOOD, 6)
		lg.rotation = Vector3(PI * 0.5, i * PI / 3.0, 0)
	k.box(self, g + Vector3(0, 0.45, 0), Vector3(0.45, 0.5, 0.45), Color(1.0, 0.55, 0.15), false, true)
	var light := OmniLight3D.new()
	light.position = g + Vector3(0, 1.0, 0)
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 1.4
	light.omni_range = 7.0
	add_child(light)

## Poteau indicateur aux croisements des sentiers.
func _signpost(p: Vector2, rot: float) -> void:
	var n: Node3D = k.node(self, _ground(p), rot)
	k.box(n, Vector3(0, 1.2, 0), Vector3(0.18, 2.4, 0.18), Kit.WOOD)
	k.box(n, Vector3(0.45, 2.0, 0), Vector3(1.0, 0.28, 0.06), Kit.WOOD.lightened(0.25), false)
	var b2 = k.box(n, Vector3(-0.3, 1.6, 0.1), Vector3(1.0, 0.28, 0.06), Kit.WOOD.lightened(0.2), false)
	b2.rotation.y = 0.8

func _viewpoint() -> void:
	var d := FL.cliff_dir()
	var e := FL.cliff_side()
	var vp := FL.viewpoint()
	var rot := atan2(d.x, d.y)   # +Z local = vers la ville
	# Avance jusqu'au vrai bord du vide : la terrasse s'y appuie.
	var h0: float = world.height_at(vp.x, vp.y)
	for s in range(0, 60):
		var q: Vector2 = vp + d * float(s)
		if world.height_at(q.x, q.y) < h0 - 6.0:
			vp = vp + d * float(s - 8)
			break
	# Hauteur du plateau sous la terrasse.
	var top := -INF
	for su in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		for sv in [-7.0, 0.0, 7.0]:
			var q: Vector2 = vp + d * su + e * sv
			top = maxf(top, world.height_at(q.x, q.y))
	var n: Node3D = k.tag(k.node(self, Vector3(vp.x, top, vp.y), rot), "belvedere")
	k.box(n, Vector3(0, -1.2, 0), Vector3(16, 2.6, 12), Kit.STONE_DARK)
	k.box(n, Vector3(0, 0.12, 0), Vector3(15.4, 0.24, 11.4), Kit.PAVING)
	# Balustrade côté vide (avant) et sur les côtés.
	k.balustrade(Vector3(-7.6, 0.24, 5.6), Vector3(7.6, 0.24, 5.6), n)
	k.balustrade(Vector3(-7.6, 0.24, 5.6), Vector3(-7.6, 0.24, 0.0), n)
	k.balustrade(Vector3(7.6, 0.24, 5.6), Vector3(7.6, 0.24, 0.0), n)
	k.pavilion(Vector3(-5.0, 0.24, -3.2), 0.0, 3.2, 3.2, 2.8, Kit.ROOF_RED, n)
	k.box(n, Vector3(3.2, 0.5, 1.0), Vector3(2.4, 0.5, 0.6), Kit.STONE)    # banc
	k.box(n, Vector3(5.6, 1.4, -3.6), Vector3(1.4, 2.4, 0.4), Kit.STONE_DARK)   # stèle
	# Escalier d'accès depuis le sentier (arrière de la terrasse).
	k.stairs(Vector3(2.5, -1.4, -5.8), 0.0, 3.0, 2.0, 1.6, n)
	world.reserve_node(n)
	_manual.append(["geant", Vector3(vp.x, 0, vp.y) + Vector3(d.x, 0, d.y) * -6.0 + Vector3(e.x, 0, e.y) * -26.0, 1.0, 1.1])
	var g: Vector3 = _manual[_manual.size() - 1][1]
	_manual[_manual.size() - 1][1] = Vector3(g.x, world.height_at(g.x, g.z) - 0.6, g.z)
	set_meta("viewpoint", Vector3(vp.x, top + 0.3, vp.y))
	set_meta("viewpoint_dir", Vector3(d.x, 0, d.y))

# --- Zones (nom affiché quand le joueur y entre) -------------------------------------------

func _zone(id: String, center: Vector3, size: Vector3, rot := 0.0) -> void:
	var area := Area3D.new()
	area.name = "Zone_" + id
	area.position = center
	area.rotation.y = rot
	area.monitorable = false
	area.set_meta("zone_id", id)
	area.set_meta("label", ZONE_LABELS[id])
	area.add_to_group("zones")
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	area.add_child(col)
	var vol := size.x * size.y * size.z
	area.body_entered.connect(_on_zone_entered.bind(id, vol))
	area.body_exited.connect(_on_zone_exited.bind(id))
	add_child(area)

func _on_zone_entered(b: Node3D, id: String, vol: float) -> void:
	if b.has_method("enter_zone"):
		b.enter_zone(id, vol)

func _on_zone_exited(b: Node3D, id: String) -> void:
	if b.has_method("exit_zone"):
		b.exit_zone(id)

func _zones() -> void:
	_zone("foret", Vector3(FL.C.x, 60, FL.C.y), Vector3(FL.R * 1.8, 260, FL.R * 1.8), 0.0)
	var vp: Vector3 = get_meta("viewpoint")
	_zone("falaise_panorama", vp, Vector3(40, 16, 40), atan2(FL.cliff_dir().x, FL.cliff_dir().y))
	var wf: Vector3 = world.get_meta("cliff_waterfall_foot")
	_zone("cascade_falaise", wf + Vector3(0, 4, 0), Vector3(50, 20, 50))
	for c in FL.CLEARINGS:
		_zone(c[0], _ground(c[1]) + Vector3(0, 4, 0), Vector3(c[2] * 2.0, 14, c[2] * 2.0))
	_zone("ponton_lac", get_meta("pier") + Vector3(0, 2, 0), Vector3(14, 8, 26), 0.0)
