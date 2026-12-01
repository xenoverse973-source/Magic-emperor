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

var root: Node3D
var _mats := {}

func _init(parent: Node3D) -> void:
	root = parent

# --- Matériaux ---------------------------------------------------------------

func mat(c: Color, unshaded := false) -> StandardMaterial3D:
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
	var m: StandardMaterial3D = mat(color).duplicate()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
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
	var n := node(parent, pos, rot_y)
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
		y += ch + rh * 0.45
		cw *= 0.72
		cd *= 0.72
		ch *= 0.7
	return n

func pagoda(pos: Vector3, base: float, tiers: int, roof_color: Color, parent: Node3D = null) -> Node3D:
	return hall(pos, 0.0, base, base, 4.2, roof_color, tiers, parent)

## Pavillon ouvert (colonnes + toit) : kiosques, portiques de jardin.
func pavilion(pos: Vector3, rot_y: float, w: float, d: float, h: float, roof_color: Color, parent: Node3D = null) -> Node3D:
	var n := node(parent, pos, rot_y)
	box(n, Vector3(0, 0.25, 0), Vector3(w + 1.0, 0.5, d + 1.0), STONE)
	for xs in [-1, 1]:
		for zs in [-1, 1]:
			cylinder(n, Vector3(xs * w * 0.5, 0.5 + h * 0.5, zs * d * 0.5), 0.22, 0.26, h, LACQUER, 8)
	box(n, Vector3(0, 0.5 + h - 0.2, 0), Vector3(w + 0.6, 0.4, d + 0.6), LACQUER, false)
	roof(n, Vector3(0, 0.5 + h, 0), w + 2.6, d + 2.6, minf(w, d) * 0.45 + 0.6, roof_color, 0.9)
	return n

## Portique d'entrée (paifang).
func gateway(pos: Vector3, rot_y: float, w: float, h: float, parent: Node3D = null) -> Node3D:
	var n := node(parent, pos, rot_y)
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
	var n := node(parent, pos, rot_y)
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
	var n := node(parent, mid, ang)
	box(n, Vector3(0, h * 0.5, 0), Vector3(thick, h, len), STONE_DARK)
	box(n, Vector3(0, h + 0.05, 0), Vector3(thick + 0.4, 0.3, len), STONE, false)
	var merlons := int(len / 2.0)
	for i in merlons:
		var z := lerpf(-len * 0.5 + 1.0, len * 0.5 - 1.0, float(i) / maxi(merlons - 1, 1))
		for xs in [-1, 1]:
			box(n, Vector3(xs * (thick * 0.5 - 0.2), h + 0.8, z), Vector3(0.4, 1.2, 1.1), STONE, false)

func tower(pos: Vector3, size: float, h: float, parent: Node3D = null) -> Node3D:
	var n := node(parent, pos)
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
	var n := node(null, pos)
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
	var n := node(parent, pos, rot_y)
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
	var n := node(parent, pos, rot_y)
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
	var n := node(parent, (a + b) * 0.5, atan2(b.x - a.x, b.z - a.z))
	box(n, Vector3(0, h * 0.5, 0), Vector3(0.7, h, len), PLASTER)
	box(n, Vector3(0, h + 0.15, 0), Vector3(1.3, 0.3, len + 0.3), ROOF_TEAL, false)
	box(n, Vector3(0, 0.3, 0), Vector3(0.8, 0.6, len), STONE_DARK, false)

## Bassin d'agrément : margelle solide (on ne peut pas y entrer), eau, nénuphars.
func pond(center: Vector3, size: Vector2, parent: Node3D = null) -> Node3D:
	var n := node(parent, center)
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
