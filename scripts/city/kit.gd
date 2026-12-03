extends RefCounted
## Kit de construction de la maquette (blockout) : formes architecturales
## réutilisables. Chaque pièce sera remplacée plus tard par un modèle final,
## sans toucher à la disposition de la ville.

const STONE := Color(0.80, 0.74, 0.66)
const STONE_DARK := Color(0.58, 0.52, 0.47)
const PAVING := Color(0.74, 0.69, 0.62)
const PLASTER := Color(0.93, 0.88, 0.80)
const LACQUER := Color(0.62, 0.12, 0.10)
const GOLD := Color(0.86, 0.64, 0.26)
const WOOD := Color(0.36, 0.22, 0.14)
const ROOF_TEAL := Color(0.16, 0.34, 0.36)
const ROOF_RED := Color(0.48, 0.16, 0.13)
const ROOF_GOLD := Color(0.72, 0.50, 0.20)
const DOOR := Color(0.22, 0.10, 0.08)
const GRASS := Color(0.36, 0.52, 0.22)
const WATER := Color(0.20, 0.45, 0.55, 0.78)

const Wet := preload("res://scripts/world/wet.gd")

var root: Node3D
var _mats := {}

func _init(parent: Node3D) -> void:
	root = parent

# --- Matériaux ---------------------------------------------------------------

## Matériau d'une couleur. Les surfaces opaques éclairées utilisent le matériau
## météo (humidité, flaques : voir scripts/world/wet.gd).
func mat(c: Color, unshaded := false) -> Material:
	if not unshaded and c.a >= 1.0:
		return Wet.material(c)
	var key := [c, unshaded]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.92
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.1
		m.metallic_specular = 0.8
	_mats[key] = m
	return m

# --- Primitives ----------------------------------------------------------------

func node(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	(parent if parent else root).add_child(n)
	return n

## Emprise réelle d'une construction posée : rectangle orienté (repère du nœud) qui
## englobe tous ses maillages, avant-toits compris ; les maillages plats (< 10 cm :
## dallages, tapis, plans d'eau) sont ignorés. Renvoie [centre, axe x, axe z, demi-x,
## demi-z, rayon] (format des listes d'emprises de city.gd / world.gd), ou [] si vide.
## max_bottom : ne garder que les pièces qui descendent sous cette hauteur (emprise AU
## SOL : socle, marches, murs, colonnes ; sans les avant-toits ni les auvents).
static func footprint(b: Node3D, max_bottom := INF) -> Array:
	var gt: Transform3D = b.global_transform
	var inv := gt.affine_inverse()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var stack: Array = [b]
	while not stack.is_empty():
		var n = stack.pop_back()
		for c in n.get_children():
			stack.push_back(c)
		if not (n is MeshInstance3D) or n.mesh == null:
			continue
		var ab: AABB = n.get_aabb()
		if ab.size.y < 0.1:
			continue
		var xf: Transform3D = inv * n.global_transform
		if max_bottom < INF:
			var bottom := INF
			for e in 8:
				bottom = minf(bottom, (n.global_transform * ab.get_endpoint(e)).y)
			if bottom > max_bottom:
				continue
		for e in 8:
			var q := xf * ab.get_endpoint(e)
			lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.z))
			hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.z))
	if lo.x == INF:
		return []
	var cl := (lo + hi) * 0.5
	var cw: Vector3 = gt * Vector3(cl.x, 0, cl.y)
	var half := (hi - lo) * 0.5
	return [Vector2(cw.x, cw.z), Vector2(gt.basis.x.x, gt.basis.x.z).normalized(),
		Vector2(gt.basis.z.x, gt.basis.z.z).normalized(), half.x, half.y, half.length()]

## Recensement des constructions (contrôle de placement, voir
## tests/scenarios/buildings_overlap_check.gd) : type de la construction + groupe.
## N'influe ni sur la forme ni sur la position.
func tag(n: Node3D, kind: String) -> Node3D:
	n.set_meta("bati", kind)
	n.add_to_group("batiments")
	return n

func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid := true, unshaded := false) -> Node3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat(color, unshaded)
	if not solid:
		mi.position = pos
		(parent if parent else root).add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	body.add_child(mi)
	body.add_child(col)
	(parent if parent else root).add_child(body)
	return body

func cylinder(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, color: Color, segments := 10, solid := false) -> Node3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segments
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat(color)
	mi.position = pos
	(parent if parent else root).add_child(mi)
	if solid:
		mi.create_convex_collision()
	return mi

## Collision seule (invisible) : rampe sous les escaliers, etc.
func collider(parent: Node3D, pos: Vector3, size: Vector3, rot_x := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.x = rot_x
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	body.add_child(col)
	(parent if parent else root).add_child(body)
	return body

# --- Toit chinois courbé -------------------------------------------------------

## Toit en croupe au profil concave (pente forte en haut, quasi plate aux
## avant-toits) avec coins relevés. Centré sur sa base.
func roof(parent: Node3D, pos: Vector3, sx: float, sz: float, height: float, color: Color, lift := 1.0) -> MeshInstance3D:
	var hx := sx * 0.5
	var hz := sz * 0.5
	var short := minf(hx, hz)
	var n := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for i in n + 1:
		var row := []
		for j in n + 1:
			var x := lerpf(-hx, hx, float(i) / n)
			var z := lerpf(-hz, hz, float(j) / n)
			var t := clampf(minf(hx - absf(x), hz - absf(z)) / short, 0.0, 1.0)
			var y := height * pow(t, 1.7)
			var cx := absf(x) / hx
			var cz := absf(z) / hz
			y += lift * pow(cx, 5.0) * pow(cz, 5.0) * 1.6   # coins relevés
			y += lift * 0.25 * pow(1.0 - t, 6.0)            # léger retroussé des bords
			row.append(Vector3(x, y, z))
		pts.append(row)
	for i in n:
		for j in n:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i + 1][j]
			var c: Vector3 = pts[i + 1][j + 1]
			var d: Vector3 = pts[i][j + 1]
			for v in [a, c, b, a, d, c]:
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Wet.material(color, {"cull_off": true, "puddles": false})
	mi.add_to_group("roofs")
	mi.position = pos
	(parent if parent else root).add_child(mi)
	# Faîtage + ornements d'extrémité.
	var ridge_len := maxf(sx - sz, 0.0) + 0.6
	if ridge_len > 0.7:
		box(parent, pos + Vector3(0, height + 0.15, 0), Vector3(ridge_len, 0.35, 0.45), GOLD, false)
		for s in [-1, 1]:
			box(parent, pos + Vector3(s * ridge_len * 0.5, height + 0.45, 0), Vector3(0.3, 0.9, 0.3), GOLD, false)
	else:
		cylinder(parent, pos + Vector3(0, height + 0.5, 0), 0.05, 0.25, 1.2, GOLD, 6)
	return mi

# --- Bâtiments -----------------------------------------------------------------

## Hall à colonnade. `tiers` > 1 empile des étages qui rétrécissent (pagode).
## Façade principale vers +Z local.
func hall(pos: Vector3, rot_y: float, w: float, d: float, h: float, roof_color: Color, tiers := 1, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "hall")
	box(n, Vector3(0, 0.4, 0), Vector3(w + 2.4, 0.8, d + 2.4), STONE)            # socle
	box(n, Vector3(0, 0.8, d * 0.5 + 1.6), Vector3(3.0, 0.4, 1.2), STONE, false)  # marche
	var y := 0.8
	var cw := w
	var cd := d
	var ch := h
	for t in tiers:
		box(n, Vector3(0, y + ch * 0.5, 0), Vector3(cw, ch, cd), PLASTER)
		# Colonnes rouges en façade et à l'arrière (véranda).
		var cols := maxi(2, int(cw / 2.6) + 1)
		for k in cols:
			var x := lerpf(-cw * 0.5 - 0.5, cw * 0.5 + 0.5, float(k) / (cols - 1))
			for zs in [1, -1]:
				cylinder(n, Vector3(x, y + ch * 0.5, zs * (cd * 0.5 + 0.7)), 0.24, 0.28, ch, LACQUER, 8)
		box(n, Vector3(0, y + ch - 0.25, 0), Vector3(cw + 1.8, 0.5, cd + 1.8), LACQUER, false)   # linteau
		box(n, Vector3(0, y + ch - 0.6, 0), Vector3(cw + 1.85, 0.12, cd + 1.85), GOLD, false)
		if t == 0:
			box(n, Vector3(0, y + ch * 0.38, cd * 0.5 + 0.02), Vector3(minf(3.0, cw * 0.4), ch * 0.76, 0.1), DOOR, false)
		# Fenêtres de chaque côté de la porte.
		for xs in [-1, 1]:
			if cw > 6:
				box(n, Vector3(xs * cw * 0.3, y + ch * 0.55, cd * 0.5 + 0.02), Vector3(1.4, 1.4, 0.08), GOLD.darkened(0.3), false)
		var rh := cd * 0.32 + 0.8
		roof(n, Vector3(0, y + ch, 0), cw + 3.6, cd + 3.6, rh, roof_color, 1.0 + cw * 0.05)
		n.set_meta("ridge_y", y + ch + rh)
		n.set_meta("ridge_len", maxf(cw - cd, 2.0) + 0.6)
		y += ch + rh * 0.45
		cw *= 0.72
		cd *= 0.72
		ch *= 0.7
	return n

func pagoda(pos: Vector3, base: float, tiers: int, roof_color: Color, parent: Node3D = null) -> Node3D:
	return tag(hall(pos, 0.0, base, base, 4.2, roof_color, tiers, parent), "pagode")

## Pavillon ouvert (colonnes + toit) : kiosques, portiques de jardin.
func pavilion(pos: Vector3, rot_y: float, w: float, d: float, h: float, roof_color: Color, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "kiosque")
	box(n, Vector3(0, 0.25, 0), Vector3(w + 1.0, 0.5, d + 1.0), STONE)
	for xs in [-1, 1]:
		for zs in [-1, 1]:
			cylinder(n, Vector3(xs * w * 0.5, 0.5 + h * 0.5, zs * d * 0.5), 0.22, 0.26, h, LACQUER, 8)
	box(n, Vector3(0, 0.5 + h - 0.2, 0), Vector3(w + 0.6, 0.4, d + 0.6), LACQUER, false)
	roof(n, Vector3(0, 0.5 + h, 0), w + 2.6, d + 2.6, minf(w, d) * 0.45 + 0.6, roof_color, 0.9)
	return n

## Portique d'entrée (paifang).
func gateway(pos: Vector3, rot_y: float, w: float, h: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "portique")
	for xs in [-1, 1]:
		box(n, Vector3(xs * w * 0.5, 0.4, 0), Vector3(1.2, 0.8, 1.2), STONE)
		cylinder(n, Vector3(xs * w * 0.5, h * 0.5, 0), 0.35, 0.4, h, LACQUER, 8, true)
	box(n, Vector3(0, h - 0.8, 0), Vector3(w + 1.6, 0.6, 0.6), LACQUER, false)
	box(n, Vector3(0, h - 1.6, 0.0), Vector3(w * 0.4, 0.9, 0.3), GOLD, false)     # panneau
	roof(n, Vector3(0, h - 0.5, 0), w + 3.5, 2.4, 1.0, ROOF_TEAL, 1.2)
	return n

## Escalier monumental : marches visibles + rampe de collision invisible
## (le CharacterBody3D ne gravit pas les marches seul). Monte vers -Z local.
func stairs(pos: Vector3, rot_y: float, width: float, run: float, rise: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "escalier")
	var steps := int(ceil(rise / 0.32))
	var depth := run / steps
	for i in steps:
		var top := rise * float(i + 1) / steps
		box(n, Vector3(0, top * 0.5, -depth * (i + 0.5)), Vector3(width, top, depth + 0.02), STONE if i % 2 == 0 else STONE.darkened(0.04), false)
	var slope := atan2(rise, run)
	collider(n, Vector3(0, rise * 0.5, -run * 0.5), Vector3(width, 0.1, sqrt(run * run + rise * rise) + 0.2), slope)
	# Limons (rampes latérales) avec collision.
	for xs in [-1, 1]:
		var lim := box(n, Vector3(xs * (width * 0.5 + 0.4), rise * 0.5 + 0.45, -run * 0.5), Vector3(0.8, 0.9, sqrt(run * run + rise * rise)), STONE_DARK)
		lim.rotation.x = slope
		box(n, Vector3(xs * (width * 0.5 + 0.4), rise + 0.9, -run - 0.3), Vector3(0.9, 1.8, 0.9), STONE_DARK)
		cylinder(n, Vector3(xs * (width * 0.5 + 0.4), 2.2, 0.3), 0.3, 0.3, 0.4, GOLD, 8)
		box(n, Vector3(xs * (width * 0.5 + 0.4), 0.9, 0.3), Vector3(0.9, 1.8, 0.9), STONE_DARK)
	return n

## Balustrade le long d'un segment (au sol, hauteur 1,1 m), avec collision.
func balustrade(a: Vector3, b: Vector3, parent: Node3D = null) -> void:
	var len := a.distance_to(b)
	if len < 0.2:
		return
	var mid := (a + b) * 0.5
	var ang := atan2(b.x - a.x, b.z - a.z)
	var n := node(parent, mid, ang)
	box(n, Vector3(0, 0.55, 0), Vector3(0.35, 1.1, len), STONE_DARK)
	box(n, Vector3(0, 1.15, 0), Vector3(0.5, 0.12, len), STONE, false)
	var posts := int(len / 3.0)
	for i in posts + 1:
		box(n, Vector3(0, 0.7, lerpf(-len * 0.5, len * 0.5, float(i) / maxi(posts, 1))), Vector3(0.55, 1.4, 0.55), STONE, false)

## Muraille avec chemin de ronde et créneaux, de a vers b (au sol).
func rampart(a: Vector3, b: Vector3, h := 9.0, thick := 4.0, parent: Node3D = null) -> void:
	var len := a.distance_to(b)
	var mid := (a + b) * 0.5
	var ang := atan2(b.x - a.x, b.z - a.z)
	var n := tag(node(parent, mid, ang), "muraille")
	box(n, Vector3(0, h * 0.5, 0), Vector3(thick, h, len), STONE_DARK)
	box(n, Vector3(0, h + 0.05, 0), Vector3(thick + 0.4, 0.3, len), STONE, false)
	var merlons := int(len / 2.0)
	for i in merlons:
		var z := lerpf(-len * 0.5 + 1.0, len * 0.5 - 1.0, float(i) / maxi(merlons - 1, 1))
		for xs in [-1, 1]:
			box(n, Vector3(xs * (thick * 0.5 - 0.2), h + 0.8, z), Vector3(0.4, 1.2, 1.1), STONE, false)

func tower(pos: Vector3, size: float, h: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos), "tour")
	box(n, Vector3(0, h * 0.5, 0), Vector3(size, h, size), STONE_DARK)
	box(n, Vector3(0, h + 0.3, 0), Vector3(size + 1.0, 0.6, size + 1.0), STONE, false)
	pavilion(Vector3(0, h + 0.6, 0), 0.0, size - 1.5, size - 1.5, 3.2, ROOF_RED, n)
	return n

# --- Végétation, eau, accessoires ---------------------------------------------

func tree_round(pos: Vector3, s: float, leaf: Color, parent: Node3D = null) -> void:
	var n := node(parent, pos)
	cylinder(n, Vector3(0, 1.6 * s, 0), 0.22 * s, 0.4 * s, 3.2 * s, WOOD, 7, true)
	var blobs := [[Vector3(0, 3.8, 0), 2.0], [Vector3(0.9, 3.4, 0.5), 1.4], [Vector3(-0.8, 3.5, -0.4), 1.5], [Vector3(0.1, 4.9, 0.2), 1.3]]
	for b in blobs:
		var sp := SphereMesh.new()
		sp.radius = b[1] * s
		sp.height = b[1] * s * 1.7
		sp.radial_segments = 9
		sp.rings = 5
		var mi := MeshInstance3D.new()
		mi.mesh = sp
		mi.material_override = mat(leaf.lightened(randf_range(-0.05, 0.08)))
		mi.position = b[0] * s
		n.add_child(mi)

## Cyprès élancé (silhouette verticale, comme dans les références).
func tree_tall(pos: Vector3, s: float, leaf: Color, parent: Node3D = null) -> void:
	var n := node(parent, pos)
	cylinder(n, Vector3(0, 0.8 * s, 0), 0.2 * s, 0.3 * s, 1.6 * s, WOOD, 6, true)
	cylinder(n, Vector3(0, 4.2 * s, 0), 0.05, 1.3 * s, 6.5 * s, leaf, 9)
	cylinder(n, Vector3(0, 3.0 * s, 0), 0.6 * s, 1.5 * s, 2.6 * s, leaf.darkened(0.08), 9)

func lantern_post(pos: Vector3, parent: Node3D = null) -> void:
	var n := node(parent, pos)
	n.add_to_group("lantern_posts")
	box(n, Vector3(0, 0.3, 0), Vector3(0.7, 0.6, 0.7), STONE_DARK)
	cylinder(n, Vector3(0, 1.6, 0), 0.12, 0.15, 2.4, WOOD, 6, true)
	box(n, Vector3(0, 3.05, 0), Vector3(0.7, 0.8, 0.7), Color(1.0, 0.72, 0.36), false, true)
	roof(n, Vector3(0, 3.45, 0), 1.1, 1.1, 0.35, ROOF_RED, 0.15)

func banner(pos: Vector3, rot_y: float, h: float, color: Color, parent: Node3D = null) -> void:
	var n := node(parent, pos, rot_y)
	box(n, Vector3(0, -h * 0.5, 0), Vector3(1.2, h, 0.06), color, false)
	box(n, Vector3(0, -h * 0.5, 0.04), Vector3(0.5, h * 0.7, 0.02), GOLD, false)
	box(n, Vector3(0, 0.05, 0), Vector3(1.5, 0.12, 0.12), WOOD, false)

func water(pos: Vector3, size: Vector2) -> void:
	var pm := PlaneMesh.new()
	pm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat(WATER)
	mi.position = pos
	root.add_child(mi)

# --- Lieux de vie : place, marché, domaines ------------------------------------

const SAND := Color(0.74, 0.60, 0.42)
const CLOTH := [Color(0.70, 0.22, 0.16), Color(0.86, 0.66, 0.30), Color(0.22, 0.42, 0.46), Color(0.92, 0.86, 0.74), Color(0.45, 0.25, 0.42)]

## Fontaine monumentale : bassin, vasque haute, gardiens aux quatre coins.
func fountain(pos: Vector3, r: float) -> Node3D:
	var n := tag(node(null, pos), "fontaine")
	cylinder(n, Vector3(0, 0.03, 0), r + 9.0, r + 9.0, 0.06, PAVING.darkened(0.12), 32)   # dallage circulaire
	cylinder(n, Vector3(0, 0.05, 0), r + 2.5, r + 2.5, 0.06, STONE.lightened(0.05), 32)
	cylinder(n, Vector3(0, 0.45, 0), r, r + 0.3, 0.9, STONE, 24, true)                     # bassin
	cylinder(n, Vector3(0, 0.92, 0), r - 0.35, r - 0.35, 0.06, WATER, 24)
	cylinder(n, Vector3(0, 2.0, 0), 0.7, 1.0, 2.4, STONE_DARK, 12)                       # fût
	cylinder(n, Vector3(0, 3.25, 0), 2.4, 1.2, 0.5, STONE, 16)                           # vasque
	cylinder(n, Vector3(0, 3.52, 0), 2.1, 2.1, 0.05, WATER, 16)
	cylinder(n, Vector3(0, 4.3, 0), 0.35, 0.5, 1.6, GOLD, 10)
	cylinder(n, Vector3(0, 5.3, 0), 0.05, 0.45, 0.8, GOLD, 8)
	# Rideaux d'eau (simplifiés) tombant de la vasque.
	for i in 8:
		var a := TAU * i / 8.0
		cylinder(n, Vector3(cos(a) * 2.15, 2.25, sin(a) * 2.15), 0.12, 0.25, 1.4, Color(0.78, 0.92, 0.98, 0.6), 6)
	# Gardiens (statues provisoires) sur socles.
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var p := Vector3(cos(a) * (r + 1.6), 0, sin(a) * (r + 1.6))
		box(n, p + Vector3(0, 0.5, 0), Vector3(1.2, 1.0, 1.2), STONE_DARK)
		box(n, p + Vector3(0, 1.6, 0), Vector3(0.8, 1.2, 1.0), GOLD.darkened(0.25), false)
		box(n, p + Vector3(0, 2.4, 0.15), Vector3(0.7, 0.6, 0.7), GOLD.darkened(0.25), false)
	return n

## Étal de marché : poteaux, auvent en toile incliné, comptoir, marchandises.
func stall(pos: Vector3, rot_y: float, cloth: Color, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "etal")
	for xs in [-1, 1]:
		for zs in [-1, 1]:
			cylinder(n, Vector3(xs * 1.6, 1.3 + (0.3 if zs < 0 else 0.0), zs * 1.1), 0.07, 0.08, 2.6 + (0.6 if zs < 0 else 0.0), WOOD, 6)
	var roof_cloth := box(n, Vector3(0, 2.85, 0), Vector3(3.8, 0.08, 2.9), cloth, false)
	roof_cloth.rotation.x = -0.22
	box(n, Vector3(0, 0.5, 0.75), Vector3(3.0, 1.0, 0.8), WOOD.lightened(0.15))           # comptoir
	for i in 3:
		box(n, Vector3(-0.9 + i * 0.9, 1.15, 0.75), Vector3(0.6, 0.3, 0.5), CLOTH[(i + int(pos.x)) % CLOTH.size()].lightened(0.1), false)
	box(n, Vector3(1.9, 0.35, -0.4), Vector3(0.7, 0.7, 0.7), WOOD)                         # caisse
	return n

## Résidence à cour carrée (siheyuan) : enceinte, portail, hall principal, ailes.
func compound(pos: Vector3, rot_y: float, w: float, d: float, roof_color: Color, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "residence")
	var hw := w * 0.5
	var hd := d * 0.5
	wall_line(Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), 3.0, n)
	wall_line(Vector3(-hw, 0, -hd), Vector3(-hw, 0, hd), 3.0, n)
	wall_line(Vector3(hw, 0, -hd), Vector3(hw, 0, hd), 3.0, n)
	wall_line(Vector3(-hw, 0, hd), Vector3(-2.5, 0, hd), 3.0, n)
	wall_line(Vector3(2.5, 0, hd), Vector3(hw, 0, hd), 3.0, n)
	gateway(Vector3(0, 0, hd), 0.0, 4.4, 5.0, n)
	hall(Vector3(0, 0, -hd + 4.5), 0.0, w * 0.55, 5.0, 4.5, roof_color, 1, n)
	for xs in [-1, 1]:
		hall(Vector3(xs * (hw - 3.6), 0, 1.0), -xs * PI * 0.5, d * 0.32, 3.6, 3.6, roof_color, 1, n)
	tree_round(Vector3(2.5, 0, 2.5), 0.8, Color(0.86, 0.60, 0.22), n)
	return n

## Mur bas couvert de tuiles, de a vers b (repère local du parent).
func wall_line(a: Vector3, b: Vector3, h := 3.0, parent: Node3D = null) -> void:
	var len := a.distance_to(b)
	if len < 0.3:
		return
	var n := tag(node(parent, (a + b) * 0.5, atan2(b.x - a.x, b.z - a.z)), "mur")
	box(n, Vector3(0, h * 0.5, 0), Vector3(0.7, h, len), PLASTER)
	box(n, Vector3(0, h + 0.15, 0), Vector3(1.3, 0.3, len + 0.3), ROOF_TEAL, false)
	box(n, Vector3(0, 0.3, 0), Vector3(0.8, 0.6, len), STONE_DARK, false)

## Bassin d'agrément : margelle solide (on ne peut pas y entrer), eau, nénuphars.
func pond(center: Vector3, size: Vector2, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, center), "bassin")
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	box(n, Vector3(0, 0.05, 0), Vector3(size.x, 0.1, size.y), Color(0.15, 0.25, 0.25), false)
	for s in [-1, 1]:
		box(n, Vector3(0, 0.35, s * hz), Vector3(size.x + 0.8, 0.7, 0.8), STONE)
		box(n, Vector3(s * hx, 0.35, 0), Vector3(0.8, 0.7, size.y), STONE)
	var pm := PlaneMesh.new()
	pm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat(WATER)
	mi.position = Vector3(0, 0.45, 0)
	n.add_child(mi)
	for i in 6:
		cylinder(n, Vector3(randf_range(-hx + 1, hx - 1), 0.48, randf_range(-hz + 1, hz - 1)), 0.5, 0.5, 0.03, Color(0.35, 0.55, 0.25), 8)
	return n

## Mannequin d'entraînement en bois (avec collision).
func dummy(pos: Vector3, parent: Node3D = null) -> void:
	var n := node(parent, pos, randf() * TAU)
	cylinder(n, Vector3(0, 1.0, 0), 0.15, 0.18, 2.0, WOOD, 8, true)
	box(n, Vector3(0, 1.45, 0), Vector3(1.4, 0.15, 0.15), WOOD, false)
	cylinder(n, Vector3(0, 1.2, 0), 0.32, 0.32, 0.6, SAND.darkened(0.15), 8)
	box(n, Vector3(0, 2.15, 0), Vector3(0.35, 0.4, 0.35), SAND.darkened(0.1), false)

## Râtelier d'armes (lances).
func weapon_rack(pos: Vector3, rot_y: float, parent: Node3D = null) -> void:
	var n := node(parent, pos, rot_y)
	box(n, Vector3(0, 0.15, 0), Vector3(3.0, 0.3, 0.8), WOOD)
	box(n, Vector3(0, 1.6, -0.25), Vector3(3.0, 0.12, 0.12), WOOD, false)
	for xs in [-1, 1]:
		box(n, Vector3(xs * 1.45, 1.0, -0.25), Vector3(0.15, 2.0, 0.15), WOOD, false)
	for i in 6:
		var x := -1.1 + i * 0.44
		var shaft := cylinder(n, Vector3(x, 1.3, 0.0), 0.03, 0.03, 2.6, WOOD.lightened(0.2), 5)
		shaft.rotation.x = 0.18
		cylinder(n, Vector3(x, 2.65, -0.24), 0.0, 0.07, 0.35, Color(0.75, 0.75, 0.78), 5)

# --- Formes organiques ---------------------------------------------------------

## Ajoute un triangle orienté vers `nrm` (Godot : faces avant dans le sens horaire).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, nrm: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(nrm) > 0.0:
		var tmp := b
		b = c
		c = tmp
	for v in [a, b, c]:
		st.set_color(col)
		st.set_normal(nrm)
		st.add_vertex(v)

## Terrasse à contour libre : polygone (x, z) extrudé de `base` à `top`.
func terrace(poly: PackedVector2Array, top: float, base: float, top_color: Color = PAVING, side_color: Color = STONE_DARK) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(poly)
	for i in range(0, tris.size(), 3):
		var a := poly[tris[i]]
		var b := poly[tris[i + 1]]
		var c := poly[tris[i + 2]]
		_tri(st, Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), Vector3(c.x, top, c.y), Vector3.UP, top_color)
	var center := Vector2.ZERO
	for p in poly:
		center += p
	center /= poly.size()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := (b - a).normalized()
		var out := Vector2(e.y, -e.x)
		if out.dot((a + b) * 0.5 - center) < 0:
			out = -out
		var nrm := Vector3(out.x, 0, out.y)
		var a0 := Vector3(a.x, base, a.y)
		var b0 := Vector3(b.x, base, b.y)
		var a1 := Vector3(a.x, top, a.y)
		var b1 := Vector3(b.x, top, b.y)
		_tri(st, a0, b0, b1, nrm, side_color)
		_tri(st, a0, b1, a1, nrm, side_color)
		# Bandeau laqué sous le rebord.
		var a2 := Vector3(a.x, top - 0.5, a.y) + nrm * 0.03
		var b2 := Vector3(b.x, top - 0.5, b.y) + nrm * 0.03
		var a3 := Vector3(a.x, top - 0.9, a.y) + nrm * 0.03
		var b3 := Vector3(b.x, top - 0.9, b.y) + nrm * 0.03
		_tri(st, a3, b3, b2, nrm, LACQUER)
		_tri(st, a3, b2, a2, nrm, LACQUER)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Wet.material(Color.WHITE, {"vertex_color": true, "roughness": 0.95})
	root.add_child(mi)
	mi.create_trimesh_collision()
	return mi

## Ruban plat (rue pavée, allée) le long d'une polyligne, sans collision.
func ribbon(pts: PackedVector2Array, width: float, y: float, color: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var ta := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var tb := (pts[mini(i + 2, pts.size() - 1)] - pts[i]).normalized()
		var na := Vector2(-ta.y, ta.x) * width * 0.5
		var nb := Vector2(-tb.y, tb.x) * width * 0.5
		_tri(st, Vector3(a.x + na.x, y, a.y + na.y), Vector3(b.x + nb.x, y, b.y + nb.y), Vector3(b.x - nb.x, y, b.y - nb.y), Vector3.UP, color)
		_tri(st, Vector3(a.x + na.x, y, a.y + na.y), Vector3(b.x - nb.x, y, b.y - nb.y), Vector3(a.x - na.x, y, a.y - na.y), Vector3.UP, color)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Wet.material(Color.WHITE, {"vertex_color": true, "roughness": 0.95})
	root.add_child(mi)

## Lissage d'une polyligne (Catmull-Rom), pour des rues courbes.
static func smooth(ctrl: Array, spacing := 3.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in ctrl.size() - 1:
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, ctrl.size() - 1)]
		var steps := int(p1.distance_to(p2) / spacing) + 1
		for s in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[ctrl.size() - 1])
	return out

# --- Garde, auberge, caserne ----------------------------------------------------

## Poste de garde : abri ouvert, comptoir, brasero, râtelier, bannière.
func guard_post(pos: Vector3, rot_y: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "poste_garde")
	box(n, Vector3(0, 0.12, 0), Vector3(3.6, 0.25, 3.2), STONE)
	for xs in [-1, 1]:
		for zs in [-1, 1]:
			cylinder(n, Vector3(xs * 1.5, 1.6, zs * 1.3), 0.12, 0.14, 2.8, LACQUER, 6, true)
	box(n, Vector3(0, 0.75, 1.3), Vector3(2.6, 1.0, 0.25), WOOD)            # comptoir
	box(n, Vector3(0, 1.3, -1.3), Vector3(3.0, 2.2, 0.2), WOOD.darkened(0.1))   # fond
	roof(n, Vector3(0, 3.0, 0), 4.6, 4.2, 1.1, ROOF_TEAL, 0.35)
	cylinder(n, Vector3(2.4, 0.45, 1.6), 0.35, 0.25, 0.9, STONE_DARK, 8, true)  # brasero
	box(n, Vector3(2.4, 1.0, 1.6), Vector3(0.45, 0.3, 0.45), Color(1.0, 0.55, 0.15), false, true)
	cylinder(n, Vector3(-2.3, 2.5, 1.5), 0.06, 0.06, 5.0, WOOD, 6)
	banner(Vector3(-2.3, 4.8, 1.5), 0.0, 2.4, LACQUER, n)
	weapon_rack(Vector3(0, 0.25, -0.8), 0.0, n)
	n.add_to_group("guard_posts")
	return n

func _lamp(parent: Node3D, pos: Vector3, energy := 1.2, rng := 9.0) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = energy
	l.omni_range = rng
	parent.add_child(l)
	box(parent, pos + Vector3(0, 0.3, 0), Vector3(0.45, 0.55, 0.45), Color(1.0, 0.75, 0.4), false, true)

## Auberge sur deux niveaux, ENTIÈREMENT VISITABLE.
## Rez-de-chaussée : taverne (comptoir, tables, âtre). Étage : couloir + 3 chambres.
## Escalier intérieur le long du mur du fond. Façade/porte vers +Z local.
## Repères locaux renvoyés en méta : "door", "stairs_bottom", "stairs_top", "rooms".
func inn(pos: Vector3, rot_y: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "auberge")
	var G := 0.3          # sol du rez-de-chaussée
	var U := 4.6          # sol de l'étage
	var TOP := 8.3        # haut des murs
	box(n, Vector3(0, 0.15, 0.4), Vector3(17, 0.3, 13.6), STONE)
	box(n, Vector3(0, G + 0.01, 0), Vector3(15.2, 0.02, 11.2), WOOD.lightened(0.18), false)   # parquet
	# Murs extérieurs du rez-de-chaussée (porte en façade : x -1.2..1.2).
	var gh := U - 0.3 - G
	var gy := G + gh * 0.5
	box(n, Vector3(-4.6, gy, 5.8), Vector3(6.8, gh, 0.4), PLASTER)
	box(n, Vector3(4.6, gy, 5.8), Vector3(6.8, gh, 0.4), PLASTER)
	box(n, Vector3(0, G + 3.4, 5.8), Vector3(2.4, gh - 3.1, 0.4), PLASTER)
	box(n, Vector3(0, gy, -5.8), Vector3(16, gh, 0.4), PLASTER)
	for xs in [-1, 1]:
		box(n, Vector3(xs * 7.8, gy, 0), Vector3(0.4, gh, 12), PLASTER)
	for xs in [-1, 1]:  # colonnes et fenêtres de façade
		cylinder(n, Vector3(xs * 8.2, TOP * 0.5, 6.3), 0.25, 0.28, TOP, LACQUER, 8, true)
		cylinder(n, Vector3(xs * 1.6, G + 1.6, 6.15), 0.18, 0.2, 3.2, LACQUER, 8, true)
		box(n, Vector3(xs * 4.6, G + 2.0, 6.02), Vector3(2.0, 1.2, 0.06), GOLD.darkened(0.35), false)
		box(n, Vector3(xs * 4.6, U + 1.6, 6.02), Vector3(2.0, 1.2, 0.06), GOLD.darkened(0.35), false)
	box(n, Vector3(0, U + 0.1, 6.15), Vector3(16.6, 0.35, 0.5), LACQUER, false)              # bandeau d'étage
	box(n, Vector3(0, G + 3.6, 6.25), Vector3(3.6, 0.9, 0.12), GOLD, false)                 # enseigne
	# Plancher de l'étage, avec trémie d'escalier (x -5..3, z -5.6..-3.6).
	var sy := U - 0.15
	box(n, Vector3(0, sy, 1.0), Vector3(15.2, 0.3, 9.2), WOOD)
	box(n, Vector3(-6.3, sy, -4.6), Vector3(2.6, 0.3, 2.0), WOOD)
	box(n, Vector3(5.3, sy, -4.6), Vector3(4.6, 0.3, 2.0), WOOD)
	stairs(Vector3(-5.0, G, -4.6), -PI * 0.5, 1.9, 8.0, U - G, n)
	# Taverne : comptoir, tonneaux, tables, âtre.
	box(n, Vector3(5.6, G + 0.55, 1.6), Vector3(1.0, 1.1, 5.0), WOOD.lightened(0.1))
	box(n, Vector3(5.6, G + 1.12, 1.6), Vector3(1.2, 0.06, 5.2), WOOD.darkened(0.2), false)
	for z in [0.0, 1.4, 2.8]:
		cylinder(n, Vector3(7.1, G + 0.5, z), 0.4, 0.4, 1.0, WOOD.darkened(0.1), 10, true)
	for t in [Vector2(-4.5, 3.0), Vector2(-1.0, 0.0), Vector2(2.0, 3.2), Vector2(-4.5, -0.6)]:
		box(n, Vector3(t.x, G + 0.45, t.y), Vector3(1.4, 0.9, 0.9), WOOD)
		for zs in [-1, 1]:
			box(n, Vector3(t.x, G + 0.22, t.y + zs * 0.8), Vector3(1.4, 0.44, 0.35), WOOD.darkened(0.15), false)
		cylinder(n, Vector3(t.x + 0.3, G + 1.0, t.y), 0.08, 0.1, 0.2, PLASTER, 6)
	box(n, Vector3(6.4, G + 0.7, -3.9), Vector3(2.0, 1.4, 1.2), STONE_DARK)                 # âtre
	box(n, Vector3(6.4, G + 0.6, -3.25), Vector3(1.0, 0.5, 0.1), Color(1.0, 0.5, 0.15), false, true)
	_lamp(n, Vector3(-2.5, G + 3.0, 1.5))
	_lamp(n, Vector3(3.0, G + 3.0, 1.5))
	# Étage : couloir (z -3.6..-1.6), cloison avec 3 portes, 3 chambres.
	var uh := TOP - U
	var uy := U + uh * 0.5
	box(n, Vector3(0, uy, 5.8), Vector3(16, uh, 0.4), PLASTER)
	box(n, Vector3(0, uy, -5.8), Vector3(16, uh, 0.4), PLASTER)
	for xs in [-1, 1]:
		box(n, Vector3(xs * 7.8, uy, 0), Vector3(0.4, uh, 12), PLASTER)
	var ch := 2.9
	for seg in [[-7.6, -5.9], [-4.5, -0.7], [0.7, 4.5], [5.9, 7.6]]:
		box(n, Vector3((seg[0] + seg[1]) * 0.5, U + ch * 0.5, -1.4), Vector3(seg[1] - seg[0], ch, 0.2), WOOD.lightened(0.25))
	for x in [-2.6, 2.6]:
		box(n, Vector3(x, U + ch * 0.5, 2.2), Vector3(0.2, ch, 6.8), WOOD.lightened(0.25))
	var rooms := []
	for x in [-5.2, 0.0, 5.2]:
		box(n, Vector3(x + 0.8, U + 0.28, 3.8), Vector3(1.3, 0.55, 2.2), WOOD)            # lit
		box(n, Vector3(x + 0.8, U + 0.6, 4.6), Vector3(1.1, 0.12, 0.5), PLASTER, false)   # oreiller
		box(n, Vector3(x + 0.8, U + 0.58, 3.4), Vector3(1.32, 0.06, 1.4), CLOTH[int(x + 5.2) % CLOTH.size()], false)
		box(n, Vector3(x - 1.4, U + 0.4, 4.4), Vector3(0.7, 0.8, 0.7), WOOD.darkened(0.1))   # coffre
		rooms.append(Vector3(x, U, 1.5))
	_lamp(n, Vector3(0, U + 2.6, -2.6), 0.9, 8.0)
	for x in [-5.2, 5.2]:
		_lamp(n, Vector3(x, U + 2.6, 2.5), 0.7, 6.0)
	roof(n, Vector3(0, TOP, 0), 19.5, 15.5, 3.2, ROOF_RED, 1.4)
	n.set_meta("door", Vector3(0, 0, 7.5))
	n.set_meta("stairs_bottom", Vector3(-6.6, G, -4.6))
	n.set_meta("stairs_top", Vector3(4.6, U, -4.6))
	n.set_meta("corridor", Vector3(4.6, U, -2.6))
	n.set_meta("rooms", rooms)
	return n

## Caserne : enceinte, portail, bâtiment des gardes, cour d'exercice,
## et bloc PRISON visitable (couloir + 3 cellules à barreaux, une ouverte).
## Portail vers +Z local. Repères en méta : "gate", "prison_door", "open_cell".
func barracks(pos: Vector3, rot_y: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "caserne")
	var hw := 15.0
	var hd := 11.0
	wall_line(Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), 4.0, n)
	wall_line(Vector3(-hw, 0, -hd), Vector3(-hw, 0, hd), 4.0, n)
	wall_line(Vector3(hw, 0, -hd), Vector3(hw, 0, hd), 4.0, n)
	wall_line(Vector3(-hw, 0, hd), Vector3(-3.2, 0, hd), 4.0, n)
	wall_line(Vector3(3.2, 0, hd), Vector3(hw, 0, hd), 4.0, n)
	gateway(Vector3(0, 0, hd), 0.0, 5.4, 6.0, n)
	box(n, Vector3(0, 0.02, 0), Vector3(29, 0.04, 21), SAND.darkened(0.08), false)
	hall(Vector3(4, 0, -6.2), 0.0, 14, 5, 4.2, ROOF_TEAL, 2, n)                          # dortoir des gardes
	for p in [Vector3(9, 0, 4), Vector3(11.5, 0, 6.5)]:
		dummy(p, n)
	weapon_rack(Vector3(13.5, 0, 2), -PI * 0.5, n)
	guard_post(Vector3(5.5, 0, 8.2), 0.0, n)
	# Bloc prison : x -13.5..-2.5, z 0.5..7.5. Porte en façade (+Z) à x -4.6.
	var px := -8.0
	var pz := 4.0
	var G := 0.3
	var H := 3.0
	box(n, Vector3(px, 0.15, pz), Vector3(11.6, 0.3, 7.6), STONE)
	box(n, Vector3(px, G + H * 0.5, pz - 3.5), Vector3(11, H, 0.4), STONE_DARK)          # fond
	box(n, Vector3(px - 5.3, G + H * 0.5, pz), Vector3(0.4, H, 7), STONE_DARK)
	box(n, Vector3(px + 5.3, G + H * 0.5, pz), Vector3(0.4, H, 7), STONE_DARK)
	box(n, Vector3(-9.4, G + H * 0.5, pz + 3.5), Vector3(8.2, H, 0.4), STONE_DARK)       # façade gauche
	box(n, Vector3(-3.0, G + H * 0.5, pz + 3.5), Vector3(1.4, H, 0.4), STONE_DARK)       # façade droite
	box(n, Vector3(-4.6, G + H - 0.35, pz + 3.5), Vector3(1.8, 0.7, 0.4), STONE_DARK)    # linteau
	box(n, Vector3(px, G + H + 0.15, pz), Vector3(11.4, 0.3, 7.4), STONE_DARK, false)    # plafond
	roof(n, Vector3(px, G + H + 0.3, pz), 13.5, 9.5, 2.0, ROOF_TEAL, 0.6)
	# Cellules (z 0.9..5) séparées par des murs ; barreaux à z = 5.
	for x in [-9.8, -6.2]:
		box(n, Vector3(x, G + H * 0.5, 2.7), Vector3(0.3, H, 3.8), STONE_DARK)
	var bar_z := 4.9
	var open := Vector2(-5.2, -4.0)    # porte de la cellule de droite, ouverte
	for seg in [[-13.1, -9.95], [-9.65, -6.35], [-6.05, open.x], [open.y, -2.9]]:
		collider(n, Vector3((seg[0] + seg[1]) * 0.5, G + 1.4, bar_z), Vector3(seg[1] - seg[0], 2.8, 0.15))
		var x: float = seg[0] + 0.12
		while x < seg[1]:
			cylinder(n, Vector3(x, G + 1.4, bar_z), 0.035, 0.035, 2.8, Color(0.25, 0.25, 0.28), 5)
			x += 0.24
		box(n, Vector3((seg[0] + seg[1]) * 0.5, G + 2.75, bar_z), Vector3(seg[1] - seg[0], 0.1, 0.12), Color(0.25, 0.25, 0.28), false)
	var door := box(n, Vector3(open.x - 0.1, G + 1.4, bar_z + 0.55), Vector3(0.1, 2.8, 1.2), Color(0.25, 0.25, 0.28), false)
	door.rotation.y = 0.35
	for x in [-11.5, -8.0, -4.6]:   # paillasses
		box(n, Vector3(x, G + 0.15, 1.8), Vector3(1.6, 0.3, 1.0), SAND, false)
	_lamp(n, Vector3(-8.0, G + 2.3, 6.2), 0.6, 7.0)
	n.set_meta("gate", Vector3(0, 0, hd + 2.0))
	n.set_meta("prison_door", Vector3(-4.6, 0, pz + 4.6))
	n.set_meta("prison_corridor", Vector3(-4.6, G, 6.2))
	n.set_meta("open_cell", Vector3(-4.6, G, 2.6))
	return n

# --- Boutiques visitables -----------------------------------------------------------

const ROOF_SLATE := Color(0.24, 0.28, 0.34)   # tuiles gris-bleu (planches de référence)

## Boutique à un niveau, VISITABLE, avec intérieur selon `kind` :
## "forge", "alchimiste", "soigneur", "commerce", "taverne".
## Porte vers +Z local. Méta : "door" (devant la porte), "inside" (centre), "counter".
func shop(pos: Vector3, rot_y: float, kind: String, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "boutique")
	var G := 0.3
	var H := 4.4
	var hw := 6.0
	var hd := 5.0
	box(n, Vector3(0, 0.15, 0.5), Vector3(hw * 2 + 1.0, 0.3, hd * 2 + 2.0), STONE)
	box(n, Vector3(0, G + 0.01, 0), Vector3(hw * 2 - 0.4, 0.02, hd * 2 - 0.4), WOOD.lightened(0.15), false)
	var gy := G + H * 0.5
	box(n, Vector3(-(hw + 1.3) * 0.5, gy, hd - 0.2), Vector3(hw - 1.3, H, 0.4), PLASTER)
	box(n, Vector3((hw + 1.3) * 0.5, gy, hd - 0.2), Vector3(hw - 1.3, H, 0.4), PLASTER)
	box(n, Vector3(0, G + 3.3, hd - 0.2), Vector3(2.6, H - 3.0, 0.4), PLASTER)
	box(n, Vector3(0, gy, -hd + 0.2), Vector3(hw * 2, H, 0.4), PLASTER)
	for xs in [-1, 1]:
		box(n, Vector3(xs * (hw - 0.2), gy, 0), Vector3(0.4, H, hd * 2), PLASTER)
		cylinder(n, Vector3(xs * (hw + 0.3), G + H * 0.5, hd + 0.3), 0.22, 0.25, H, LACQUER, 8, true)
		cylinder(n, Vector3(xs * 1.5, G + 1.6, hd + 0.1), 0.16, 0.18, 3.2, LACQUER, 8, true)
		box(n, Vector3(xs * 3.6, G + 2.0, hd + 0.02), Vector3(2.0, 1.4, 0.06), GOLD.darkened(0.35), false)
	box(n, Vector3(0, G + H - 0.3, hd + 0.35), Vector3(hw * 2 + 1.2, 0.5, 0.4), LACQUER, false)
	box(n, Vector3(0, G + 3.6, hd + 0.3), Vector3(3.0, 0.8, 0.1), GOLD, false)          # enseigne
	box(n, Vector3(0, G + H + 0.1, 0), Vector3(hw * 2, 0.2, hd * 2), WOOD.darkened(0.2), false)   # plafond
	roof(n, Vector3(0, G + H + 0.2, 0), hw * 2 + 3.0, hd * 2 + 3.0, 2.8, ROOF_SLATE, 1.0)
	_lamp(n, Vector3(0, G + 3.3, 0))
	var awning := box(n, Vector3(0, G + 2.9, hd + 1.4), Vector3(hw * 2 - 1.0, 0.08, 2.0), CLOTH[kind.length() % CLOTH.size()], false)
	awning.rotation.x = 0.25
	match kind:
		"forge":
			box(n, Vector3(-3.6, G + 0.6, -3.2), Vector3(2.6, 1.2, 2.2), STONE_DARK)                  # foyer
			box(n, Vector3(-3.6, G + 1.25, -3.2), Vector3(1.6, 0.1, 1.2), Color(1.0, 0.45, 0.1), false, true)
			box(n, Vector3(-3.6, G + 4.0, -3.6), Vector3(1.4, 9.0, 1.4), STONE_DARK, false)            # cheminée
			smoke(n, Vector3(-3.6, G + 8.8, -3.6))
			box(n, Vector3(-1.0, G + 0.45, -1.0), Vector3(0.8, 0.9, 0.5), STONE_DARK.darkened(0.3))     # enclume
			box(n, Vector3(-1.0, G + 0.95, -1.0), Vector3(1.1, 0.15, 0.4), Color(0.3, 0.3, 0.33), false)
			cylinder(n, Vector3(1.2, G + 0.45, -1.2), 0.45, 0.45, 0.9, WOOD.darkened(0.2), 10, true)    # bac de trempe
			weapon_rack(Vector3(4.6, G, -2.0), -PI * 0.5, n)
			weapon_rack(Vector3(4.6, G, 1.8), -PI * 0.5, n)
			box(n, Vector3(-4.9, G + 0.5, 0.5), Vector3(1.0, 1.0, 2.2), WOOD)                           # soufflet
		"alchimiste":
			for z in [-3.2, -1.2, 0.8, 2.8]:
				_shelf(n, Vector3(-5.3, G, z), PI * 0.5, true)
			_shelf(n, Vector3(3.0, G, -4.4), 0.0, true)
			cylinder(n, Vector3(0.5, G + 0.5, -1.2), 0.9, 0.7, 1.0, Color(0.25, 0.25, 0.28), 12, true)   # chaudron
			cylinder(n, Vector3(0.5, G + 1.02, -1.2), 0.75, 0.75, 0.04, Color(0.3, 0.95, 0.45), 12)
			box(n, Vector3(0.5, G + 1.05, -1.2), Vector3(0.1, 0.1, 0.1), Color(0.4, 1.0, 0.5), false, true)
			box(n, Vector3(3.4, G + 0.45, 1.0), Vector3(2.4, 0.9, 1.2), WOOD)                           # établi
			for i in 6:
				cylinder(n, Vector3(-2.0 + i * 0.8, G + 3.6, -2.5), 0.1, 0.18, 0.9, Color(0.5, 0.6, 0.3), 5)   # herbes séchées
		"soigneur":
			for x in [-3.0, 0.0, 3.0]:
				box(n, Vector3(x, G + 0.06, 1.2), Vector3(1.6, 0.12, 1.6), Color(0.55, 0.30, 0.20), false)   # nattes de méditation
			box(n, Vector3(0, G + 2.2, -4.7), Vector3(3.4, 3.0, 0.08), Color(0.92, 0.86, 0.72), false)        # planche des méridiens
			box(n, Vector3(0, G + 2.6, -4.65), Vector3(0.9, 1.9, 0.04), Color(0.80, 0.70, 0.60), false)
			for i in 9:
				box(n, Vector3(-0.3 + (i % 3) * 0.3, G + 1.9 + (i / 3) * 0.55, -4.62), Vector3(0.08, 0.08, 0.02), Color(0.85, 0.1, 0.1), false)
			box(n, Vector3(-4.2, G + 0.4, -2.6), Vector3(1.2, 0.8, 2.4), WOOD)                           # lit de soins
			_shelf(n, Vector3(4.6, G, -2.6), -PI * 0.5, true)
			cylinder(n, Vector3(4.2, G + 0.9, 2.6), 0.12, 0.15, 0.3, GOLD, 6)                              # encens
		"commerce":
			for z in [-3.0, -0.5, 2.0]:
				_shelf(n, Vector3(-5.3, G, z), PI * 0.5, false)
				_shelf(n, Vector3(5.3, G, z), -PI * 0.5, false)
			box(n, Vector3(0, G + 0.55, -2.4), Vector3(4.0, 1.1, 1.0), WOOD.lightened(0.1))             # comptoir
			for i in 4:
				box(n, Vector3(-1.8 + i * 1.2, G + 0.35, 1.8), Vector3(0.8, 0.7, 0.8), WOOD.darkened(0.1))   # caisses et sacs
		"taverne":
			box(n, Vector3(3.8, G + 0.55, -1.5), Vector3(1.0, 1.1, 5.0), WOOD.lightened(0.1))
			for z in [-3.5, -2.3]:
				cylinder(n, Vector3(5.2, G + 0.5, z), 0.4, 0.4, 1.0, WOOD.darkened(0.1), 10, true)
			for t in [Vector2(-3.5, 2.0), Vector2(-3.5, -2.0), Vector2(0.0, 0.3)]:
				box(n, Vector3(t.x, G + 0.45, t.y), Vector3(1.4, 0.9, 0.9), WOOD)
				for zs in [-1, 1]:
					box(n, Vector3(t.x, G + 0.22, t.y + zs * 0.8), Vector3(1.4, 0.44, 0.35), WOOD.darkened(0.15), false)
	# Bannière haute aux couleurs du métier : repérable de loin au-dessus des toits.
	var c: Color = SHOP_COLORS.get(kind, GOLD)
	cylinder(n, Vector3(hw + 0.9, 4.5, hd + 1.2), 0.09, 0.11, 9.0, WOOD.darkened(0.2), 6, true)
	box(n, Vector3(hw + 0.9, 7.2, hd + 1.75), Vector3(0.9, 3.6, 0.06), c, false, true)
	box(n, Vector3(hw + 0.9, 9.1, hd + 1.2), Vector3(0.25, 0.25, 0.25), GOLD, false)
	n.set_meta("door", Vector3(0, 0, hd + 2.5))
	n.set_meta("inside", Vector3(0, G, 2.0))
	n.set_meta("kind", kind)
	return n

## Couleur de bannière par métier (repérage dans la ville).
const SHOP_COLORS := {
	"forge": Color(0.85, 0.35, 0.12), "alchimiste": Color(0.25, 0.75, 0.35),
	"soigneur": Color(0.80, 0.95, 0.92), "commerce": Color(0.95, 0.75, 0.20), "taverne": Color(0.85, 0.12, 0.12),
}

func _shelf(parent: Node3D, pos: Vector3, rot_y: float, jars: bool) -> void:
	var n := node(parent, pos, rot_y)
	box(n, Vector3(0, 1.4, 0), Vector3(1.8, 2.8, 0.5), WOOD.darkened(0.1))
	for lvl in 3:
		for i in 4:
			var c: Color = CLOTH[(i + lvl) % CLOTH.size()]
			if jars:
				cylinder(n, Vector3(-0.6 + i * 0.4, 0.7 + lvl * 0.8, 0.28), 0.1, 0.13, 0.3, c.lightened(0.2), 6)
			else:
				box(n, Vector3(-0.6 + i * 0.4, 0.7 + lvl * 0.8, 0.28), Vector3(0.3, 0.3, 0.2), c, false)

## Fumée qui monte (cheminées des forges).
func smoke(parent: Node3D, pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 14
	p.lifetime = 4.0
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0.4, 0.3, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.2
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.55, 0.58, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	p.mesh = q
	parent.add_child(p)

## Forge d'artisan (non visitable) : atelier ouvert, cheminée qui fume.
func workshop(pos: Vector3, rot_y: float, parent: Node3D = null) -> Node3D:
	var n := tag(hall(pos, rot_y, 9, 6, 4.0, ROOF_SLATE, 1, parent), "atelier")
	box(n, Vector3(3.2, 6.0, -1.5), Vector3(1.2, 8.0, 1.2), STONE_DARK, false)
	smoke(n, Vector3(3.2, 10.2, -1.5))
	box(n, Vector3(-2.0, 0.9, 4.6), Vector3(1.6, 0.8, 1.0), STONE_DARK)
	box(n, Vector3(-2.0, 1.35, 4.6), Vector3(0.9, 0.1, 0.6), Color(1.0, 0.45, 0.1), false, true)
	return n

# --- Canal, moulin, arbres --------------------------------------------------------

## Pont rouge en dos d'âne au-dessus du canal. `dir` = sens de la rue.
## Renvoie [centre, dir, demi-portée totale, hauteur du tablier, largeur].
func canal_bridge(c: Vector2, dir: Vector2, width: float, span: float) -> Array:
	var n := tag(node(null, Vector3(c.x, 0, c.y), atan2(dir.x, dir.y)), "pont")
	var deck_y := 1.4
	var ramp := 6.0
	box(n, Vector3(0, deck_y - 0.2, 0), Vector3(width, 0.4, span), STONE)
	for s in [-1, 1]:
		var ang: float = atan2(deck_y, ramp) * s
		var mz: float = s * (span * 0.5 + ramp * 0.5)
		var L := sqrt(ramp * ramp + deck_y * deck_y) + 0.3
		collider(n, Vector3(0, deck_y * 0.5 - 0.15, mz), Vector3(width, 0.3, L), ang)
		var v := box(n, Vector3(0, deck_y * 0.5 - 0.15, mz), Vector3(width, 0.3, L), STONE, false)
		v.rotation.x = ang
		for xs in [-1, 1]:
			var r := box(n, Vector3(xs * (width * 0.5 + 0.15), deck_y * 0.5 + 0.55, mz), Vector3(0.25, 0.9, L), LACQUER)
			r.rotation.x = ang
	for xs in [-1, 1]:
		box(n, Vector3(xs * (width * 0.5 + 0.15), deck_y + 0.55, 0), Vector3(0.3, 1.1, span), LACQUER)
		for zs in [-1, 1]:
			cylinder(n, Vector3(xs * (width * 0.5 + 0.15), deck_y + 0.9, zs * span * 0.5), 0.2, 0.2, 1.8, LACQUER, 8)
	box(n, Vector3(0, deck_y - 1.0, 0), Vector3(width + 0.4, 1.2, span - 2.0), STONE_DARK, false)   # arche (visuel)
	return [c, dir, span * 0.5 + ramp, deck_y, width]

func tree_cherry(pos: Vector3, s: float, parent: Node3D = null) -> void:
	tree_round(pos, s, Color(0.96, 0.64, 0.76), parent)

## Saule pleureur : couronne + branches tombantes.
func tree_willow(pos: Vector3, s: float, parent: Node3D = null) -> void:
	var n := node(parent, pos)
	cylinder(n, Vector3(0, 1.8 * s, 0), 0.25 * s, 0.45 * s, 3.6 * s, WOOD, 7, true)
	var leaf := Color(0.55, 0.66, 0.30)
	var sp := SphereMesh.new()
	sp.radius = 2.4 * s
	sp.height = 2.6 * s
	var mi := MeshInstance3D.new()
	mi.mesh = sp
	mi.material_override = mat(leaf)
	mi.position = Vector3(0, 4.2 * s, 0)
	n.add_child(mi)
	for i in 10:
		var a := TAU * i / 10.0
		cylinder(n, Vector3(cos(a) * 2.1 * s, 2.7 * s, sin(a) * 2.1 * s), 0.35 * s, 0.12 * s, 2.8 * s, leaf.darkened(0.08), 5)

## Moulin à eau : maison + roue à aubes (renvoyée pour l'animer).
func watermill(pos: Vector3, rot_y: float) -> Node3D:
	var n := tag(hall(pos, rot_y, 8, 7, 4.5, ROOF_SLATE, 1), "moulin")
	var wheel := node(n, Vector3(6.2, 0.6, 0))
	var rim := CylinderMesh.new()
	rim.top_radius = 3.2
	rim.bottom_radius = 3.2
	rim.height = 1.0
	rim.radial_segments = 16
	var mi := MeshInstance3D.new()
	mi.mesh = rim
	mi.material_override = mat(WOOD)
	mi.rotation.z = PI * 0.5
	wheel.add_child(mi)
	for i in 8:
		var paddle := box(wheel, Vector3(0, 0, 0), Vector3(1.3, 0.15, 7.2), WOOD.darkened(0.2), false)
		paddle.rotation.x = PI * i / 8.0
	n.set_meta("wheel", wheel)
	return n

## Dragon doré ondulant le long d'un faîtage (emblème de la famille Long).
func dragon_ridge(parent: Node3D, center: Vector3, length: float) -> void:
	var segs := 22
	for i in segs:
		var t := float(i) / (segs - 1)
		var x := lerpf(-length * 0.5, length * 0.5, t)
		var y := sin(t * TAU * 2.0) * 0.6 + 0.9
		var sp := SphereMesh.new()
		sp.radius = 0.42 - absf(t - 0.5) * 0.3
		sp.height = sp.radius * 2.0
		var mi := MeshInstance3D.new()
		mi.mesh = sp
		mi.material_override = mat(GOLD.lightened(0.1))
		mi.position = center + Vector3(x, y, 0)
		parent.add_child(mi)
	for s in [-1, 1]:
		var head := box(parent, center + Vector3(s * (length * 0.5 + 0.6), 1.5, 0), Vector3(1.4, 0.9, 0.8), GOLD.lightened(0.1), false)
		head.rotation.z = -0.35 * s
		for zs in [-1, 1]:
			var horn := cylinder(parent, center + Vector3(s * (length * 0.5 + 0.4), 2.2, zs * 0.25), 0.02, 0.1, 0.8, GOLD, 5)
			horn.rotation.z = 0.5 * s

## Porte fortifiée : deux massifs de pierre, passage voûté, pavillon au-dessus.
func gatehouse(pos: Vector3, rot_y: float, w: float, h: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "porte")
	var side := (w - 6.0) * 0.5
	for xs in [-1, 1]:
		box(n, Vector3(xs * (3.0 + side * 0.5), h * 0.5, 0), Vector3(side, h, 7.0), STONE_DARK)
		box(n, Vector3(xs * 4.6, 1.6, 4.4), Vector3(1.3, 1.6, 2.0), STONE)      # lions de pierre
	box(n, Vector3(0, h - 1.0, 0), Vector3(6.2, 2.0, 7.0), STONE_DARK)
	box(n, Vector3(0, h + 0.15, 0), Vector3(w + 0.6, 0.3, 7.6), STONE, false)
	hall(Vector3(0, h + 0.3, 0), 0.0, w - 6.0, 4.0, 4.2, ROOF_SLATE, 1, n)
	for xs in [-1, 1]:
		banner(Vector3(xs * 4.0, h - 2.2, 3.6), 0.0, 5.0, LACQUER, n)
	return n

# --- Pavillon de thé octogonal (référence photo) ------------------------------------

## Toit octogonal courbé : profil concave, coins relevés aux 8 arêtes.
func roof_octagon(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, lift := 0.8) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	var rings := 10
	var pts := []
	for r in rings + 1:
		var rr := float(r) / rings
		var ring := []
		for sgi in segs:
			var ang := TAU * sgi / segs
			var local := fposmod(ang + PI / 8.0, PI / 4.0) - PI / 8.0
			var rad := radius / cos(local) * rr
			var corner := pow(absf(cos(local * 4.0)), 10.0)
			var y := height * pow(1.0 - rr, 1.7) + lift * pow(rr, 5.0) * corner
			ring.append(Vector3(cos(ang) * rad, y, sin(ang) * rad))
		pts.append(ring)
	for r in rings:
		for sgi in segs:
			var a: Vector3 = pts[r][sgi]
			var b: Vector3 = pts[r][(sgi + 1) % segs]
			var c: Vector3 = pts[r + 1][(sgi + 1) % segs]
			var d: Vector3 = pts[r + 1][sgi]
			_tri(st, a, b, c, Vector3.UP, color)
			_tri(st, a, c, d, Vector3.UP, color)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Wet.material(Color.WHITE, {"vertex_color": true, "roughness": 0.8, "cull_off": true, "puddles": false})
	mi.add_to_group("roofs")
	mi.position = pos
	(parent if parent else root).add_child(mi)

## Pavillon de thé : socle octogonal en pierre, 8 colonnes, garde-corps ouvragé,
## double toit octogonal et épi doré. Entrée vers +Z local.
func tea_pavilion(pos: Vector3, rot_y: float, r := 4.5, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "pavillon_the")
	var base_h := 1.0
	cylinder(n, Vector3(0, base_h * 0.5, 0), r + 0.9, r + 1.1, base_h, STONE, 8, true)
	box(n, Vector3(0, 0.25, r + 1.6), Vector3(2.4, 0.5, 1.2), STONE)            # marche
	var col_h := 3.6
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		var p := Vector3(cos(a) * r, base_h + col_h * 0.5, sin(a) * r)
		cylinder(n, p, 0.17, 0.2, col_h, Color(0.18, 0.16, 0.15), 8, true)
		cylinder(n, Vector3(p.x, base_h + col_h - 0.5, p.z), 0.24, 0.24, 0.3, GOLD, 8)
		# Garde-corps entre les colonnes (sauf l'entrée, côté +Z).
		var a2 := TAU * (i + 1) / 8.0 + PI / 8.0
		var mid := Vector3((cos(a) + cos(a2)) * 0.5 * r, 0, (sin(a) + sin(a2)) * 0.5 * r)
		if mid.z > r * 0.8:
			continue
		var rail := box(n, Vector3(mid.x, base_h + 0.5, mid.z), Vector3(r * 0.76, 1.0, 0.12), Color(0.20, 0.17, 0.14))
		rail.rotation.y = atan2(mid.x, mid.z)   # axe X local = tangent au cercle
		var orn := box(n, Vector3(mid.x * 1.01, base_h + 0.5, mid.z * 1.01), Vector3(r * 0.5, 0.5, 0.14), GOLD.darkened(0.2), false)
		orn.rotation.y = rail.rotation.y
	cylinder(n, Vector3(0, base_h + col_h, 0), r + 0.25, r + 0.25, 0.35, Color(0.22, 0.20, 0.18), 8)
	box(n, Vector3(0, base_h + 0.45, 0), Vector3(1.4, 0.45, 1.0), WOOD)          # table basse
	for o in [Vector3(-1.2, 0, 0), Vector3(1.2, 0, 0), Vector3(0, 0, -1.0)]:
		box(n, Vector3(0, base_h + 0.08, 0) + o, Vector3(0.7, 0.12, 0.7), LACQUER, false)
	cylinder(n, Vector3(0.2, base_h + 0.78, 0), 0.12, 0.15, 0.2, PLASTER, 8)
	var slate := Color(0.26, 0.30, 0.30)
	roof_octagon(n, Vector3(0, base_h + col_h + 0.15, 0), r + 1.9, 1.7, slate, 1.0)
	cylinder(n, Vector3(0, base_h + col_h + 1.9, 0), 1.6, 1.8, 1.3, Color(0.22, 0.18, 0.14), 8)
	roof_octagon(n, Vector3(0, base_h + col_h + 2.5, 0), 2.9, 1.3, slate, 0.6)
	cylinder(n, Vector3(0, base_h + col_h + 4.1, 0), 0.25, 0.35, 0.6, GOLD, 8)
	cylinder(n, Vector3(0, base_h + col_h + 4.7, 0), 0.05, 0.22, 0.9, GOLD, 8)
	n.set_meta("inside", Vector3(0, base_h, 1.5))
	n.set_meta("entry", Vector3(0, 0, r + 3.0))
	return n

# --- Palais de la famille Long (Pavillon du Dragon), VISITABLE ---------------------

## Palais sur 3 niveaux (façade +Z local, sol à y = 0 local) :
##   RDC   : vestibule à colonnes, COUR INTÉRIEURE à ciel ouvert entourée de
##           galeries, SALLE DE BAL au fond (7 m sous plafond).
##   1er   : SALLE DU CONSEIL avec le TRÔNE DU PATRIARCHE, balcon sur la cour.
##   2e    : SALLE DU TRÉSOR, antichambre de garde, CHEMIN DE GUET à ciel ouvert
##           tout autour (guérites d'angle) pour surveiller le domaine.
## Méta : points de passage pour les tests et les quêtes.
func long_palace(pos: Vector3, rot_y: float, parent: Node3D = null) -> Node3D:
	var n := tag(node(parent, pos, rot_y), "palais")
	var H0 := 7.0           # hauteur du rez-de-chaussée
	var F1 := 7.3           # sol du 1er étage
	var H1 := 5.0
	var F2 := 12.6          # sol du 2e étage (= toit-terrasse du 1er)
	var H2 := 4.0
	var wallc := PLASTER
	var dark := Color(0.20, 0.17, 0.15)
	box(n, Vector3(0, 0.01, 0), Vector3(39.5, 0.02, 29.5), Color(0.55, 0.50, 0.46), false)
	# --- Rez-de-chaussée : murs extérieurs (porte en façade x ±2.5).
	box(n, Vector3(0, H0 * 0.5, -14.75), Vector3(40, H0, 0.5), wallc)
	for xs in [-1, 1]:
		box(n, Vector3(xs * 19.75, H0 * 0.5, 0), Vector3(0.5, H0, 30), wallc)
		box(n, Vector3(xs * 11.25, H0 * 0.5, 14.75), Vector3(17.5, H0, 0.5), wallc)
		cylinder(n, Vector3(xs * 3.2, 2.6, 15.3), 0.35, 0.38, 5.2, LACQUER, 8, true)
		banner(Vector3(xs * 6.0, 6.0, 15.1), 0.0, 4.0, GOLD, n)
	box(n, Vector3(0, 6.0, 14.75), Vector3(5.0, 2.0, 0.5), wallc)
	box(n, Vector3(0, 5.6, 15.05), Vector3(5.6, 1.0, 0.12), GOLD, false)          # plaque d'entrée
	# Vestibule (z 10..15) : rangée de colonnes ouvrant sur la cour.
	for x in [-16, -12, -8, -4, 4, 8, 12, 16]:
		cylinder(n, Vector3(x, H0 * 0.5, 10), 0.3, 0.33, H0, LACQUER, 8, true)
	roof(n, Vector3(0, H0, 12.5), 42.0, 7.0, 2.0, ROOF_SLATE, 1.2)
	# Galeries latérales (x ±12..20, z -2..10), ouvertes sur la cour.
	for xs in [-1, 1]:
		for z in [-1.0, 2.5, 6.0]:
			cylinder(n, Vector3(xs * 12.0, H0 * 0.5, z), 0.28, 0.3, H0, LACQUER, 8, true)
		roof(n, Vector3(xs * 16.0, H0, 4.0), 10.0, 14.0, 1.8, ROOF_SLATE, 0.8)
	# Cour intérieure : dallage, bassin, arbre, lanternes.
	box(n, Vector3(0, 0.03, 4), Vector3(23, 0.04, 11.5), PAVING.lightened(0.05), false)
	cylinder(n, Vector3(0, 0.3, 4), 2.2, 2.4, 0.6, STONE, 16, true)
	cylinder(n, Vector3(0, 0.58, 4), 1.9, 1.9, 0.04, WATER, 16)
	tree_cherry(Vector3(-7, 0, 6), 0.9, n)
	tree_cherry(Vector3(7, 0, 6), 0.9, n)
	# Mur entre cour/galeries et salle de bal (ouverture centrale x ±4, portes latérales).
	box(n, Vector3(-12.0, H0 * 0.5, -2.25), Vector3(16.0, H0, 0.5), wallc)
	box(n, Vector3(12.0, H0 * 0.5, -2.25), Vector3(16.0, H0, 0.5), wallc)
	box(n, Vector3(0, 6.0, -2.25), Vector3(8.0, 2.0, 0.5), wallc)
	# Salle de bal (z -15..-2).
	box(n, Vector3(0, 0.03, -8.5), Vector3(30, 0.04, 9.0), Color(0.55, 0.12, 0.12), false)   # tapis
	for x in [-12.0, 0.0, 12.0]:
		_lamp(n, Vector3(x, H0 - 1.2, -8.5), 1.4, 12.0)
	for x in [-14, -7, 7, 14]:
		cylinder(n, Vector3(x, H0 * 0.5, -5.0), 0.32, 0.35, H0, LACQUER, 8, true)
	box(n, Vector3(14.5, 0.3, -12.5), Vector3(6.0, 0.6, 3.0), WOOD)                     # estrade des musiciens
	# Plancher du 1er (trémie d'escalier x -19.5..-5, z -14.5..-12.4).
	box(n, Vector3(0, F1 - 0.15, -7.2), Vector3(40, 0.3, 10.4), WOOD)
	box(n, Vector3(7.5, F1 - 0.15, -13.7), Vector3(25.0, 0.3, 2.6), WOOD)
	stairs(Vector3(-18.5, 0, -13.5), -PI * 0.5, 2.0, 13.0, F1, n)
	# --- 1er étage : salle du conseil et trône du patriarche.
	box(n, Vector3(0, F1 + H1 * 0.5, -14.75), Vector3(40, H1, 0.5), wallc)
	for xs in [-1, 1]:
		box(n, Vector3(xs * 19.75, F1 + H1 * 0.5, -8.5), Vector3(0.5, H1, 13.0), wallc)
	balustrade(Vector3(-19.5, F1, -2.4), Vector3(19.5, F1, -2.4), n)                   # balcon sur la cour
	box(n, Vector3(0, F1 + 0.2, -12.5), Vector3(8.0, 0.4, 4.0), STONE.darkened(0.1))   # estrade
	box(n, Vector3(0, F1 + 0.6, -13.3), Vector3(5.0, 0.4, 2.4), STONE.darkened(0.15))
	box(n, Vector3(0, F1 + 1.05, -13.6), Vector3(1.8, 0.5, 1.2), GOLD)                 # trône
	box(n, Vector3(0, F1 + 2.2, -14.15), Vector3(1.9, 2.4, 0.3), GOLD, false)
	for xs in [-1, 1]:
		box(n, Vector3(xs * 0.95, F1 + 1.5, -13.6), Vector3(0.2, 0.5, 1.2), GOLD, false)
		banner(Vector3(xs * 3.5, F1 + 4.6, -14.4), 0.0, 3.8, ROOF_GOLD, n)
		for z in [-10.0, -7.0, -4.5]:
			box(n, Vector3(xs * 7.0, F1 + 0.25, z), Vector3(1.0, 0.5, 1.0), WOOD)         # sièges du conseil
	box(n, Vector3(0, F1 + 0.02, -7.0), Vector3(3.0, 0.04, 8.0), Color(0.55, 0.12, 0.12), false)
	_lamp(n, Vector3(-6, F1 + H1 - 1.0, -9), 1.0, 10.0)
	_lamp(n, Vector3(6, F1 + H1 - 1.0, -9), 1.0, 10.0)
	# Plancher du 2e = toit-terrasse (trémie x 7.6..19.5, z -14.5..-12.4).
	box(n, Vector3(0, F2 - 0.15, -7.2), Vector3(40, 0.3, 10.4), STONE)
	box(n, Vector3(-6.0, F2 - 0.15, -13.7), Vector3(28.0, 0.3, 2.6), STONE)
	stairs(Vector3(18.5, F1, -13.5), PI * 0.5, 2.0, 10.6, F2 - F1, n)
	balustrade(Vector3(12.2, F2, -12.2), Vector3(19.5, F2, -12.2), n)                  # garde-corps de la trémie
	# Avant-toits décoratifs autour du 1er étage.
	for spec in [[Vector3(0, F2 - 0.4, -1.4), Vector3(42, 0.25, 2.2)], [Vector3(0, F2 - 0.4, -15.8), Vector3(42, 0.25, 2.2)],
			[Vector3(-21.0, F2 - 0.4, -8.5), Vector3(2.2, 0.25, 15.0)], [Vector3(21.0, F2 - 0.4, -8.5), Vector3(2.2, 0.25, 15.0)]]:
		box(n, spec[0], spec[1], ROOF_SLATE, false)
	# --- 2e étage : trésor (x -12..4), antichambre de garde (x 4..12), guet tout autour.
	var y2 := F2 + H2 * 0.5
	box(n, Vector3(0, y2, -14.75), Vector3(24, H2, 0.5), wallc)
	box(n, Vector3(-11.75, y2, -10.0), Vector3(0.5, H2, 10.0), wallc)
	box(n, Vector3(11.75, y2, -8.7), Vector3(0.5, H2, 7.4), wallc)                      # côté est (passage de l'escalier)
	box(n, Vector3(11.75, F2 + 3.2, -13.4), Vector3(0.5, 1.6, 2.6), wallc)
	box(n, Vector3(-4.0, y2, -5.25), Vector3(16.0, H2, 0.5), wallc)                     # façade du trésor
	box(n, Vector3(5.6, y2, -5.25), Vector3(3.2, H2, 0.5), wallc)                       # façade antichambre (porte x 7.2..8.8)
	box(n, Vector3(10.4, y2, -5.25), Vector3(3.2, H2, 0.5), wallc)
	box(n, Vector3(8.0, F2 + 3.3, -5.25), Vector3(1.6, 1.4, 0.5), wallc)
	box(n, Vector3(4.0, y2, -12.0), Vector3(0.5, H2, 6.0), wallc)                       # cloison (porte z -9..-7.4)
	box(n, Vector3(4.0, y2, -6.2), Vector3(0.5, H2, 1.9), wallc)
	box(n, Vector3(4.0, F2 + 3.3, -8.2), Vector3(0.5, 1.4, 1.6), wallc)
	box(n, Vector3(0, F2 + H2 + 0.1, -10.0), Vector3(24, 0.2, 10.0), dark, false)        # plafond
	for x in [-9.5, -7.0, -4.5, -2.0]:
		box(n, Vector3(x, F2 + 0.4, -13.6), Vector3(1.6, 0.8, 1.0), WOOD.darkened(0.2))    # coffres
		box(n, Vector3(x, F2 + 0.85, -13.6), Vector3(1.7, 0.1, 1.1), GOLD, false)
	for p in [Vector3(-9, 0, -7.5), Vector3(-6, 0, -8.5), Vector3(-1, 0, -7.5)]:
		cylinder(n, p + Vector3(0, F2 + 0.35, 0), 0.2, 0.7, 0.7, GOLD.lightened(0.1), 10)  # tas d'or
	cylinder(n, Vector3(1.8, F2 + 0.9, -11.5), 0.3, 0.4, 1.8, Color(0.35, 0.70, 0.50), 8)  # statue de jade
	weapon_rack(Vector3(-10.8, F2, -10.0), PI * 0.5, n)
	_lamp(n, Vector3(-4, F2 + 3.0, -10), 0.8, 9.0)
	_lamp(n, Vector3(8, F2 + 3.0, -9), 0.6, 7.0)
	roof(n, Vector3(0, F2 + H2 + 0.2, -10.0), 28.0, 14.0, 3.6, ROOF_GOLD, 1.6)
	# Chemin de guet : garde-corps extérieurs + guérites d'angle + braseros.
	balustrade(Vector3(-19.6, F2, -2.4), Vector3(19.6, F2, -2.4), n)
	balustrade(Vector3(-19.6, F2, -14.6), Vector3(-19.6, F2, -2.4), n)
	balustrade(Vector3(19.6, F2, -14.6), Vector3(19.6, F2, -2.4), n)
	balustrade(Vector3(-19.6, F2, -14.6), Vector3(-12.2, F2, -14.6), n)
	for xs in [-1, 1]:
		pavilion(Vector3(xs * 17.0, F2, -4.4), 0.0, 2.0, 2.0, 2.4, ROOF_SLATE, n)
		cylinder(n, Vector3(xs * 15.0, F2 + 0.45, -12.0), 0.35, 0.25, 0.9, STONE_DARK, 8, true)
		box(n, Vector3(xs * 15.0, F2 + 1.0, -12.0), Vector3(0.45, 0.3, 0.45), Color(1.0, 0.55, 0.15), false, true)
	n.set_meta("ridge_y", F2 + H2 + 0.2 + 3.6)
	n.set_meta("ridge_len", 16.0)
	n.set_meta("pts", {
		"dehors": Vector3(0, 0, 18.5), "porte": Vector3(0, 0, 13.0), "cour": Vector3(0, 0, 0.5),
		"salle_bal": Vector3(0, 0, -7.5), "esc1_approche": Vector3(-19.0, 0, -10.0), "esc1_bas": Vector3(-19.0, 0, -13.5),
		"esc1_haut": Vector3(-4.8, F1, -13.5), "conseil": Vector3(-4.8, F1, -9.0), "conseil_sud": Vector3(0, F1, -5.75), "trone": Vector3(0, F1, -9.6),
		"esc2_approche": Vector3(19.0, F1, -9.0), "esc2_bas": Vector3(19.0, F1, -13.5), "esc2_haut": Vector3(7.0, F2, -13.5), "esc2_sortie": Vector3(5.4, F2, -13.5),
		"antichambre": Vector3(6.5, F2, -8.2), "tresor": Vector3(-1.0, F2, -9.5), "sortie_guet": Vector3(8.0, F2, -6.2),
		"guet": Vector3(8.0, F2, -3.6), "guet_coin": Vector3(-14.0, F2, -3.6),
	})
	return n
