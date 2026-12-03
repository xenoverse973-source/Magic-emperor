extends Node3D
## La ville (maquette), d'après la carte de référence. Plan : scripts/world/layout.gd.
##
## Ville basse (quartier populaire) : avenue sud bordée d'étals, Place de la
##   Fontaine au centre, boutiques visitables autour de la place (commerce
##   général, alchimiste, soigneur, taverne) et auberges, artisans à l'ouest
##   (forge visitable, ateliers qui fument, moulin à eau), champs au nord-ouest,
##   maisons serrées partout ailleurs, canal avec quais et ponts rouges, caserne.
## Partie haute (nobles) : résidences, jardins (cerisiers, saules, bassins),
##   belvédères ; à l'est le PAVILLON DU DRAGON (famille Long, Long Jiu).
## Sommet : DOMAINE DES CAI, qui domine la ville.
##
## Les ZONES (Area3D invisibles) servent aux quêtes : la plus petite l'emporte.

const Kit := preload("res://scripts/city/kit.gd")
const L := preload("res://scripts/world/layout.gd")
const World := preload("res://scripts/world/world.gd")

const ZONES := {
	"ville_basse": "Ville basse",
	"porte_sud": "Porte Sud",
	"avenue_marche": "Avenue du marché",
	"place_fontaine": "Place de la Fontaine",
	"commerce_general": "Commerce général",
	"alchimiste": "Alchimiste",
	"soigneur": "Soigneur",
	"forgeron": "Forgeron",
	"taverne": "Taverne",
	"forgeron_est": "Forgeron de l'est",
	"alchimiste_est": "Alchimiste de l'est",
	"soigneur_sud": "Soigneur de la porte sud",
	"commerce_sud": "Commerce général de la porte sud",
	"taverne_ouest": "Taverne de l'ouest",
	"auberge": "Auberge",
	"auberge_taverne": "Salle de l'auberge",
	"auberge_chambres": "Chambres de l'auberge",
	"auberge_sud": "Auberge des remparts",
	"quartier_artisans": "Quartier des artisans",
	"moulin": "Moulin à eau",
	"champs_ville": "Potagers",
	"canal": "Canal",
	"caserne": "Caserne",
	"caserne_prison": "Prison de la caserne",
	"quartier_nobles": "Quartier des Nobles",
	"jardins_nobles": "Jardins des Nobles",
	"belvedere": "Belvédère",
	"pavillon_dragon": "Pavillon du Dragon",
	"pavillon_dragon_salle": "Palais du Pavillon du Dragon",
	"palais_long_cour": "Cour intérieure du palais",
	"palais_long_salle_bal": "Salle de bal",
	"palais_long_trone": "Salle du trône du patriarche",
	"palais_long_tresor": "Salle du trésor",
	"palais_long_guet": "Chemin de guet",
	"cour_honneur": "Grande cour du Pavillon du Dragon",
	"caserne_long": "Caserne des Long",
	"logements_long": "Logements de la famille Long",
	"etang_dragon": "Étang du Dragon",
	"terrain_entrainement": "Terrain d'entraînement",
	"cour_luo": "Cour des Luo",
	"terrasse_the": "Terrasse à thé",
	"domaine_cai": "Domaine des Cai",
	"riviere": "Rivière",
	"lac": "Lac",
	"bassin_cascade": "Bassin de la cascade",
	"quais": "Quais",
	"champs": "Champs",
}

var k
var rng := RandomNumberGenerator.new()
## Emprises : [centre, axe x, axe z, demi-x, demi-z, rayon]. C'est la liste PARTAGÉE du
## monde (world.gd : footprints) : ville, abords et forêt y inscrivent toutes leurs
## constructions, et chaque pose la vérifie.
var _occ: Array = []
var _grid := {}             # index spatial de _occ (cases de GRID m) : Vector2i -> [emprises]
const GRID := 32.0
var _streets: Array = []    # [PackedVector2Array, largeur]
var _street_boxes: Array = []   # boîte englobante de chaque rue (Rect2)
var _canal := PackedVector2Array()
var _wall := PackedVector2Array(L.WALL)
var _upper := PackedVector2Array(L.UPPER)
var bridges: Array = []     # ponts du canal (pour les PNJ)
var shops := {}             # kind -> Node3D (première série, autour de la place)
var shops2 := {}            # id -> Node3D (deuxième série, répartie dans la ville)

## Deuxième série de boutiques : [id, métier, point visé (près d'une rue)].
const SHOPS2 := [
	["forgeron_est", "forge", Vector2(176, 42)],
	["alchimiste_est", "alchimiste", Vector2(122, 108)],
	["soigneur_sud", "soigneur", Vector2(48, 196)],
	["commerce_sud", "commerce", Vector2(4, 214)],
	["taverne_ouest", "taverne", Vector2(-150, 104)],
]
var inn_node: Node3D
var inn2_node: Node3D
var barracks_node: Node3D
var mill_wheel: Node3D
var dragon_hall: Node3D
var luo_court: Node3D
var long_barracks: Node3D
var tea_house: Node3D
var house_count := 0
var stalls: Array = []      # positions des étals (marchands)
var _rej := {}

func _ready() -> void:
	seed(7)
	rng.seed = 2024
	k = Kit.new(self)
	var w = get_parent().get_node_or_null("World")
	if w and "footprints" in w:
		_occ = w.footprints     # une seule liste d'emprises pour tout le monde
	for r in _occ:
		_grid_add(r)
	for s in L.STREETS:
		_streets.append([L.smooth(s[0]), s[1]])
		var box := Rect2(_streets[-1][0][0], Vector2.ZERO)
		for p in _streets[-1][0]:
			box = box.expand(p)
		_street_boxes.append(box)
	_canal = L.smooth(L.CANAL, 3.0)
	# Après chaque étape, l'emprise RÉELLE (maillages) de tout ce qui vient d'être posé
	# rejoint la liste : les étapes suivantes ne peuvent plus empiéter dessus.
	_ramparts()
	_reserve_all_built()
	_terraces()
	_reserve_all_built()
	_streets_and_canal()
	_reserve_all_built()
	_plaza_and_shops()
	_reserve_all_built()
	_market()
	_reserve_all_built()
	_artisans_and_fields()
	_reserve_all_built()
	_barracks_and_inns()
	_reserve_all_built()
	_district_shops()
	_reserve_all_built()
	_organic_houses()
	_reserve_all_built()
	_street_life()
	_reserve_all_built()
	_noble_quarter()
	_reserve_all_built()
	_dragon_pavilion()
	_reserve_all_built()
	_cai_domain()
	_reserve_all_built()
	_zones()
	var crowd := Node3D.new()
	crowd.name = "Crowd"
	crowd.set_script(preload("res://scripts/city/crowd.gd"))
	add_child(crowd)
	crowd.setup(self)

func _process(delta: float) -> void:
	if mill_wheel:
		mill_wheel.rotate_x(-0.6 * delta)

# --- Géométrie ------------------------------------------------------------------------

func _dist_poly_edges(c: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(c, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, c.distance_to(q))
	return best

func _street_clearance(c: Vector2) -> float:
	var best := INF
	for s in _streets:
		var pts: PackedVector2Array = s[0]
		for i in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(c, pts[i], pts[i + 1])
			best = minf(best, c.distance_to(q) - s[1] * 0.5)
	return best

func _canal_dist(c: Vector2) -> float:
	var best := INF
	for i in _canal.size() - 1:
		best = minf(best, c.distance_to(Geometry2D.get_closest_point_to_segment(c, _canal[i], _canal[i + 1])))
	return best

func _nearest_street_point(c: Vector2) -> Vector2:
	var best := INF
	var bp := c
	for s in _streets:
		var pts: PackedVector2Array = s[0]
		for i in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(c, pts[i], pts[i + 1])
			if c.distance_to(q) < best:
				best = c.distance_to(q)
				bp = q
	return bp

func _face_street(c: Vector2) -> float:
	var f := (_nearest_street_point(c) - c).normalized()
	return atan2(f.x, f.y)

func _face_point(c: Vector2, target: Vector2) -> float:
	var f := (target - c).normalized()
	return atan2(f.x, f.y)

func _reserve(c: Vector2, r: float) -> void:
	_occ_add(World.rect(c, 0.0, r * 0.9, r * 0.9))

func _reserve_rect(c: Vector2, rot: float, sx: float, sz: float) -> void:
	_occ_add(World.rect(c, rot, sx * 0.5, sz * 0.5))

func _overlaps(a: Array, b: Array, margin: float) -> bool:
	return World.overlaps(a, b, margin)

## Ajoute une emprise à la liste partagée (et à son index spatial).
func _occ_add(r: Array) -> void:
	_occ.append(r)
	_grid_add(r)

func _grid_add(r: Array) -> void:
	for key in _grid_keys(r, 0.0):
		if not _grid.has(key):
			_grid[key] = []
		_grid[key].append(r)

func _grid_keys(r: Array, margin: float) -> Array:
	var c: Vector2 = r[0]
	var e: float = r[5] + margin
	var out := []
	for i in range(floori((c.x - e) / GRID), floori((c.x + e) / GRID) + 1):
		for j in range(floori((c.y - e) / GRID), floori((c.y + e) / GRID) + 1):
			out.append(Vector2i(i, j))
	return out

## La liste contient-elle une emprise qui touche r (à la marge près) ?
func _occ_hit(r: Array, margin: float) -> bool:
	for key in _grid_keys(r, margin):
		for o in _grid.get(key, []):
			if World.overlaps(r, o, margin):
				return true
	return false

## Ajoute à la liste l'emprise RÉELLE (maillages, avant-toits compris) d'une construction.
func _reserve_built(n: Node3D) -> Node3D:
	var r: Array = Kit.footprint(n)
	if not r.is_empty():
		_occ_add(r)
	n.set_meta("emprise", true)
	return n

## Inscrit toutes les constructions de la ville qui ne sont pas encore dans la liste.
func _reserve_all_built() -> void:
	for c in get_children():
		if c.has_meta("bati") and not c.has_meta("emprise"):
			_reserve_built(c)

## Pose vérifiée sur MESURE : l'emprise réelle de la construction qu'on vient de bâtir
## (toit, marches, auvents compris) ne doit toucher aucune emprise de la liste, et son
## emprise au sol aucune rue. Sinon elle est retirée (renvoie false).
func _commit(n: Node3D, margin := 0.0, street_gap := 0.0) -> bool:
	var full: Array = Kit.footprint(n)
	var ground: Array = Kit.footprint(n, n.global_position.y + 2.2)
	var ok := not full.is_empty() and not _occ_hit(full, margin)
	if ok and not ground.is_empty() and _street_gap(ground, street_gap) < street_gap:
		ok = false
	if not ok:
		_rej["mesure"] = _rej.get("mesure", 0) + 1
		n.get_parent().remove_child(n)
		n.free()
		return false
	_occ_add(full)
	n.set_meta("emprise", true)
	return true

## Plus petit écart entre un rectangle orienté et les rues (négatif : il empiète).
## Les rues dont la boîte est à plus de `limit` du rectangle sont ignorées (seul compte
## de savoir si l'écart est inférieur à limit).
func _street_gap(r: Array, limit := 50.0) -> float:
	var best := INF
	for si in _streets.size():
		var box: Rect2 = _street_boxes[si]
		var c: Vector2 = r[0]
		var d := Vector2(maxf(maxf(box.position.x - c.x, c.x - box.end.x), 0.0), maxf(maxf(box.position.y - c.y, c.y - box.end.y), 0.0)).length()
		if d - r[5] - _streets[si][1] * 0.5 > limit:
			continue
		best = minf(best, World.polyline_gap(r, _streets[si][0], _streets[si][1]))
	return best

## Bâtiment rectangulaire posable dans la ville basse ?
func _free_rect(c: Vector2, rot: float, sx: float, sz: float, margin: float, gap := 0.5) -> bool:
	return _free_rect2(World.rect(c, rot, sx * 0.5, sz * 0.5), World.rect(c, rot, sx * 0.5, sz * 0.5), margin, gap)

## Idem avec deux rectangles : `full` (emprise complète, comparée à la liste avec la
## marge) et `ground` (emprise au sol : écart aux rues, au mur d'enceinte, à la
## terrasse et au canal).
func _free_rect2(full: Array, ground: Array, margin: float, gap: float) -> bool:
	if _occ_hit(full, margin):
		_rej["occupé"] = _rej.get("occupé", 0) + 1
		return false
	if _street_gap(ground, gap) < gap:
		_rej["rue"] = _rej.get("rue", 0) + 1
		return false
	var c: Vector2 = ground[0]
	for u in [-1.0, 0.0, 1.0]:
		for v in [-1.0, 0.0, 1.0]:
			var p: Vector2 = c + ground[1] * ground[3] * u + ground[2] * ground[4] * v
			if not Geometry2D.is_point_in_polygon(p, _wall) or _dist_poly_edges(p, _wall) < 3.5:
				_rej["mur"] = _rej.get("mur", 0) + 1
				return false
			if Geometry2D.is_point_in_polygon(p, _upper) or _dist_poly_edges(p, _upper) < 1.5:
				_rej["terrasse"] = _rej.get("terrasse", 0) + 1
				return false
			if _canal_dist(p) < L.CANAL_HW + 10.0:
				_rej["canal"] = _rej.get("canal", 0) + 1
				return false
	return true

## Hall (maison, atelier) de w x d posable en c ? Son emprise complète est celle du toit
## (débord de 1,8 m) et de la marche d'entrée (2,2 m devant le mur) ; au sol : socle +
## marche. (Kit.hall : socle w+2,4 ; toit w+3,6 ; marche jusqu'à d/2+2,2 vers +Z local.)
func _free_hall(c: Vector2, rot: float, w: float, d: float, margin: float, gap: float) -> bool:
	var az := Vector2(sin(rot), cos(rot))
	var full := World.rect(c + az * 0.2, rot, w * 0.5 + 1.8, d * 0.5 + 2.0)
	var ground := World.rect(c + az * 0.5, rot, w * 0.5 + 1.2, d * 0.5 + 1.7)
	return _free_rect2(full, ground, margin, gap)

## Réserve un passage libre devant la porte d'un bâtiment visitable.
func _reserve_door(b: Node3D, depth := 7.0) -> void:
	var front: Vector3 = b.to_global(Vector3(0, 0, 7.0 + depth * 0.5))
	_reserve_rect(Vector2(front.x, front.z), b.rotation.y, 4.5, depth)

func _free_small(c: Vector2, r: float, street_gap := 0.6) -> bool:
	return _free_rect(c, 0.0, r * 2.0, r * 2.0, 0.2, street_gap)

# --- Enceinte, terrasses -------------------------------------------------------------------

func _ramparts() -> void:
	for i in L.WALL.size():
		var a: Vector2 = L.WALL[i]
		var b: Vector2 = L.WALL[(i + 1) % L.WALL.size()]
		var h := 12.0 if minf(a.y, b.y) > -40.0 else 16.0
		k.tower(Vector3(a.x, -2.5, a.y), 8.0, h + 4.0)
		if a == Vector2(-10, L.GATE_Z) and b == Vector2(10, L.GATE_Z):
			continue
		# Ouvertures (grilles d'eau) là où le canal traverse le mur.
		var cuts := []
		for j in _canal.size() - 1:
			var hit = Geometry2D.segment_intersects_segment(a, b, _canal[j], _canal[j + 1])
			if hit != null:
				cuts.append(a.distance_to(hit))
		var dir := (b - a).normalized()
		var start := 0.0
		cuts.sort()
		for cd in cuts:
			var cdist: float = cd
			var p0: Vector2 = a + dir * start
			var p1: Vector2 = a + dir * (cdist - 8.0)
			k.rampart(Vector3(p0.x, -2.5, p0.y), Vector3(p1.x, -2.5, p1.y), h)
			var mid: Vector2 = a + dir * cdist
			var arch: Node3D = k.box(null, Vector3(mid.x, h - 2.5 - 1.5, mid.y), Vector3(4.0, 3.0, 16.4), Kit.STONE_DARK)
			arch.rotation.y = atan2(dir.x, dir.y)
			start = cdist + 8.0
		var pe: Vector2 = a + dir * start
		k.rampart(Vector3(pe.x, -2.5, pe.y), Vector3(b.x, -2.5, b.y), h)
	# Porte sud.
	k.gatehouse(Vector3(0, -0.01, L.GATE_Z), 0.0, 22.0, 11.0)

func _terraces() -> void:
	k.terrace(_upper, L.UPPER_Y, -3.0)
	k.terrace(PackedVector2Array(L.SUMMIT), L.SUMMIT_Y, L.UPPER_Y - 0.5, Kit.STONE)
	_balustrade_edges(L.UPPER, L.UPPER_FRONT_EDGES, L.UPPER_Y, 8.5, Vector2(0, -54))
	_balustrade_edges(L.SUMMIT, L.SUMMIT.size(), L.SUMMIT_Y, 7.5, Vector2(0, -166))
	var su: Array = L.STAIRS_UP
	k.stairs(su[0], 0.0, su[1], su[2], su[3])
	var ss: Array = L.STAIRS_SUMMIT
	k.stairs(ss[0], 0.0, ss[1], ss[2], ss[3])
	k.gateway(Vector3(0, 0, -24), 0.0, 13.0, 8.0)
	for xs in [-1, 1]:
		k.guard_post(Vector3(xs * 13.0, 0, -20), -xs * PI * 0.5)
		k.guard_post(Vector3(xs * 12.0, L.UPPER_Y, -73), -xs * PI * 0.5)
	_reserve_rect(Vector2(0, -16), 0.0, 22.0, 30.0)     # portique + gardes
	_reserve_rect(Vector2(0, -42), 0.0, 20.0, 28.0)     # grand escalier

func _balustrade_edges(poly: Array, count: int, y: float, gap: float, opening: Vector2) -> void:
	var pp := PackedVector2Array(poly)
	for i in mini(count, poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var segs := [[a, b]]
		var q := Geometry2D.get_closest_point_to_segment(opening, a, b)
		if q.distance_to(opening) < 3.0:
			segs = []
			var lo := a if a.x < b.x else b
			var hi := b if a.x < b.x else a
			if lo.x < opening.x - gap:
				segs.append([lo, lo.lerp(hi, (opening.x - gap - lo.x) / (hi.x - lo.x))])
			if hi.x > opening.x + gap:
				segs.append([lo.lerp(hi, (opening.x + gap - lo.x) / (hi.x - lo.x)), hi])
		for sg in segs:
			var p: Vector2 = sg[0]
			var r: Vector2 = sg[1]
			var dir := (r - p).normalized()
			var inward := Vector2(-dir.y, dir.x) * 0.4
			if not Geometry2D.is_point_in_polygon((p + r) * 0.5 + inward, pp):
				inward = -inward
			k.balustrade(Vector3(p.x + inward.x, y, p.y + inward.y), Vector3(r.x + inward.x, y, r.y + inward.y))

# --- Rues, canal, quais, ponts -------------------------------------------------------

func _streets_and_canal() -> void:
	for s in _streets:
		k.ribbon(s[0], s[1], 0.03, Kit.PAVING.darkened(0.06))
	# Quais de pierre le long du canal (dans les murs) : couvrent la tranchée.
	var hw := L.CANAL_HW
	for i in range(0, _canal.size() - 1, 2):
		var a := _canal[i]
		var b := _canal[mini(i + 2, _canal.size() - 1)]
		var mid := (a + b) * 0.5
		if not Geometry2D.is_point_in_polygon(mid, _wall) or _dist_poly_edges(mid, _wall) < 4.0:
			continue
		var t := (b - a).normalized()
		var nrm := Vector2(-t.y, t.x)
		for side in [-1, 1]:
			var c: Vector2 = mid + nrm * side * (hw + 4.5)
			var q: Node3D = k.box(null, Vector3(c.x, -1.5, c.y), Vector3(9.0, 3.0, a.distance_to(b) + 1.2), Kit.STONE)
			q.rotation.y = atan2(t.x, t.y)
			var cap: Node3D = k.box(null, Vector3(mid.x + nrm.x * side * (hw + 0.3), 0.15, mid.y + nrm.y * side * (hw + 0.3)), Vector3(0.6, 0.3, a.distance_to(b) + 1.2), Kit.STONE_DARK, false)
			cap.rotation.y = atan2(t.x, t.y)
	# Ponts rouges : là où une rue croise le canal.
	for s in _streets:
		var pts: PackedVector2Array = s[0]
		for i in pts.size() - 1:
			for j in _canal.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(pts[i], pts[i + 1], _canal[j], _canal[j + 1])
				if hit == null:
					continue
				var dup := false
				for br in bridges:
					if br[0].distance_to(hit) < 4.0:
						dup = true
				if dup:
					continue
				var dir := (pts[i + 1] - pts[i]).normalized()
				var cdir := (_canal[j + 1] - _canal[j]).normalized()
				var span := (hw * 2.0 + 2.0) / maxf(absf(dir.cross(cdir)), 0.5)
				bridges.append(k.canal_bridge(hit, dir, s[1] + 0.6, span))
	for br in bridges:
		_reserve(br[0], br[2])

# --- Place, boutiques ---------------------------------------------------------------

func _plaza_and_shops() -> void:
	var F := L.FOUNTAIN
	k.cylinder(null, Vector3(F.x, 0.02, F.z), L.PLAZA_R, L.PLAZA_R, 0.04, Kit.PAVING.lightened(0.04), 48)
	k.fountain(F, 6.0)
	_reserve(Vector2(F.x, F.z), L.PLAZA_R + 1.0)
	# Lanternes de part et d'autre de chaque façade (laissent les portes libres).
	for i in 8:
		for d in [-12.0, 12.0]:
			var a := deg_to_rad(22.5 + 45.0 * i + d)
			k.lantern_post(F + Vector3(cos(a) * (L.PLAZA_R - 2.0), 0, sin(a) * (L.PLAZA_R - 2.0)))
	# Bâtiments entre les rues rayonnantes (tous les 45°) : boutiques visitables.
	var ring := [
		[deg_to_rad(-22.5), "commerce"], [deg_to_rad(202.5), "alchimiste"],
		[deg_to_rad(157.5), "soigneur"], [deg_to_rad(247.5), "taverne"],
	]
	for r in ring:
		var a: float = r[0]
		var c := Vector2(F.x, F.z) + Vector2(cos(a), sin(a)) * (L.PLAZA_R + 9.0)
		var rot := _face_point(c, Vector2(F.x, F.z))
		shops[r[1]] = k.shop(Vector3(c.x, 0, c.y), rot, r[1])
		_reserve_rect(c, rot, 14.0, 13.0)
	# Auberge principale, porte sur la place.
	var a2 := deg_to_rad(22.5)
	var ic := Vector2(F.x, F.z) + Vector2(cos(a2), sin(a2)) * (L.PLAZA_R + 11.0)
	var irot := _face_point(ic, Vector2(F.x, F.z))
	inn_node = k.inn(Vector3(ic.x, 0, ic.y), irot)
	_reserve_rect(ic, irot, 18.0, 16.0)
	# Maisons à étage aux autres angles de la place.
	for deg in [67.5, 112.5, 292.5]:
		var a3 := deg_to_rad(deg)
		var c3 := Vector2(F.x, F.z) + Vector2(cos(a3), sin(a3)) * (L.PLAZA_R + 9.0)
		var rot3 := _face_point(c3, Vector2(F.x, F.z))
		k.tag(k.hall(Vector3(c3.x, 0, c3.y), rot3, 10, 7, 4.5, Kit.ROOF_SLATE, 2), "maison")
		_reserve_rect(c3, rot3, 12.4, 9.4)

## Étals : le long de l'avenue (entre la place et le canal) et autour de la place.
func _market() -> void:
	var s: PackedVector2Array = _streets[0][0]
	var w: float = _streets[0][1]
	var ci := 0
	var acc := 0.0
	for i in s.size() - 1:
		acc += s[i].distance_to(s[i + 1])
		if acc < 4.6:
			continue
		acc = 0.0
		if s[i].y < 72.0 or s[i].y > 155.0:
			continue
		var t := (s[i + 1] - s[i]).normalized()
		var nrm := Vector2(-t.y, t.x)
		for side in [-1, 1]:
			var c: Vector2 = s[i] + nrm * side * (w * 0.5 + 2.0)
			if not _free_small(c, 1.9, 0.2):
				continue
			var face: Vector2 = -nrm * side
			k.stall(Vector3(c.x, 0, c.y), atan2(face.x, face.y), Kit.CLOTH[ci % Kit.CLOTH.size()])
			stalls.append(Vector3(c.x, 0, c.y) + Vector3(-face.x, 0, -face.y) * 1.4)
			ci += 1
			_reserve(c, 2.1)
	# Étals en arc sur le pourtour de la place (laissent libres les rues).
	var F := L.FOUNTAIN
	for i in 32:
		if i % 4 == 2:
			continue   # passage devant chaque boutique / auberge
		var a := TAU * i / 32.0
		var c := Vector2(F.x, F.z) + Vector2(cos(a), sin(a)) * (L.PLAZA_R - 6.0)
		if _street_clearance(c) < 3.0:
			continue
		var rot := _face_point(c, Vector2(F.x, F.z))
		k.stall(Vector3(c.x, 0, c.y), rot, Kit.CLOTH[i % Kit.CLOTH.size()])
		stalls.append(Vector3(c.x, 0, c.y) - Vector3(sin(rot), 0, cos(rot)) * 1.4)

## Artisans à l'ouest (forge visitable + ateliers), moulin sur le canal, potagers.
func _artisans_and_fields() -> void:
	var forge_c := Vector2(-150, 56)
	var frot := PI   # façade vers la grande rue ouest
	shops["forge"] = k.shop(Vector3(forge_c.x, 0, forge_c.y), frot, "forge")
	_reserve_rect(forge_c, frot, 14.0, 13.0)
	_reserve_door(shops["forge"], 4.0)
	for c in [Vector2(-178, 72), Vector2(-128, 140), Vector2(-160, 150), Vector2(-190, 132), Vector2(-136, 82)]:
		var rot := _face_street(c)
		if _free_hall(c, rot, 9.0, 6.0, 0.6, 0.5):
			_commit(k.workshop(Vector3(c.x, 0, c.y), rot), 0.0, 0.0)
	# Moulin à eau au bord du canal : on cherche une place libre près de (-123, 30).
	var mi := 0
	for i in _canal.size():
		if _canal[i].distance_to(Vector2(-123, 30)) < _canal[mi].distance_to(Vector2(-123, 30)):
			mi = i
	var mc := Vector2.ZERO
	var mrot := 0.0
	var found := false
	for di in range(0, 40):
		for sgn in [1, -1]:
			var ci: int = clampi(mi + di * sgn, 1, _canal.size() - 2)
			var t := (_canal[ci + 1] - _canal[ci - 1]).normalized()
			for side in [1, -1]:
				var nrm: Vector2 = Vector2(-t.y, t.x) * side      # pointe à l'opposé du canal
				var c: Vector2 = _canal[ci] + nrm * (L.CANAL_HW + 7.5)
				var rot := atan2(nrm.y, -nrm.x)                  # roue (+X local) face au canal
				var ok := true
				for o in _occ:
					if _overlaps(World.rect(c, rot, 6.0, 5.5), o, 0.8):
						ok = false
						break
				var sc := _street_clearance(c)
				if ok and sc > 7.0 and sc < 14.0 and Geometry2D.is_point_in_polygon(c, _wall):
					mc = c
					mrot = rot
					found = true
					break
			if found: break
		if found: break
	var mill: Node3D = k.watermill(Vector3(mc.x, 0, mc.y), mrot)
	mill_wheel = mill.get_meta("wheel")
	_reserve_rect(mc, mrot, 12.0, 11.0)
	_reserve_built(mill)
	set_meta("mill", Vector3(mc.x, 0, mc.y))
	# Potagers des cultivateurs (nord-ouest).
	var crops := [Color(0.45, 0.62, 0.22), Color(0.86, 0.72, 0.30), Color(0.55, 0.66, 0.28)]
	for c in [Vector2(-212, 64), Vector2(-212, 86), Vector2(-188, 86)]:
		var n: Node3D = k.node(null, Vector3(c.x, 0, c.y), 0.05)
		for row in range(-8, 9, 2):
			k.box(n, Vector3(0, 0.22, row), Vector3(18, 0.45, 0.9), crops[rng.randi() % 3], false)
		_reserve_rect(c, 0.05, 20.0, 19.0)
	set_meta("garden", Vector3(-212, 0, 75))

func _barracks_and_inns() -> void:
	barracks_node = k.barracks(Vector3(180, 0, 136), -PI * 0.5)
	_reserve_rect(Vector2(180, 136), -PI * 0.5, 31.0, 26.0)
	var c2 := Vector2(-120, 210)
	inn2_node = k.inn(Vector3(c2.x, 0, c2.y), PI)
	_reserve_rect(c2, PI, 18.0, 16.0)
	_reserve_door(inn2_node, 6.0)
	for gp in [[Vector3(-16, 0, L.GATE_Z - 12), PI * 0.5], [Vector3(16, 0, L.GATE_Z - 12), -PI * 0.5],
			[Vector3(-12, 0, 160), PI * 0.5]]:
		k.guard_post(gp[0], gp[1])
		_reserve(Vector2(gp[0].x, gp[0].z), 3.3)

## Place une boutique face à la rue la plus proche du point visé (cherche un
## emplacement libre de part et d'autre, en glissant le long de la rue).
func _district_shops() -> void:
	for entry in SHOPS2:
		var target: Vector2 = entry[2]
		var placed := false
		var best_s := -1
		var best_d := INF
		for si in _streets.size():
			var pts: PackedVector2Array = _streets[si][0]
			for i in pts.size():
				if pts[i].distance_to(target) < best_d:
					best_d = pts[i].distance_to(target)
					best_s = si
		var pts2: PackedVector2Array = _streets[best_s][0]
		var w: float = _streets[best_s][1]
		var i0 := 0
		for i in pts2.size():
			if pts2[i].distance_to(target) < pts2[i0].distance_to(target):
				i0 = i
		for di in range(0, 14):
			for sgn in [1, -1]:
				var i: int = clampi(i0 + di * sgn, 1, pts2.size() - 2)
				var t := (pts2[i + 1] - pts2[i - 1]).normalized()
				var nrm := Vector2(-t.y, t.x)
				for side in [1, -1]:
					var c: Vector2 = pts2[i] + nrm * side * (w * 0.5 + 7.8)
					var face: Vector2 = -nrm * side
					var rot := atan2(face.x, face.y)
					if _free_rect(c, rot, 14.0, 13.0, 0.6, 0.3):
						var node: Node3D = k.shop(Vector3(c.x, 0, c.y), rot, entry[1])
						if not _commit(node, 0.3, 0.3):
							continue
						shops2[entry[0]] = node
						_reserve_rect(c, rot, 14.0, 13.0)
						_reserve_door(node, 3.0)
						placed = true
						break
				if placed: break
			if placed: break
		if not placed:
			push_warning("Boutique non placée : %s" % entry[0])

## Maisons le long des rues, puis remplissage (ruelles naturelles).
func _organic_houses() -> void:
	var roofs := [Kit.ROOF_SLATE, Kit.ROOF_SLATE.lightened(0.08), Kit.ROOF_RED, Kit.ROOF_TEAL, Color(0.30, 0.30, 0.34)]
	for s in _streets:
		var pts: PackedVector2Array = s[0]
		var w: float = s[1]
		var acc := 0.0
		var next := rng.randf_range(2.0, 6.0)
		for i in pts.size() - 1:
			acc += pts[i].distance_to(pts[i + 1])
			if acc < next:
				continue
			next = acc + rng.randf_range(6.0, 9.0)
			var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var nrm := Vector2(-t.y, t.x)
			for side in [-1, 1]:
				var hw := rng.randf_range(6.0, 10.0)
				var hd := rng.randf_range(5.0, 7.0)
				# Recul : la marche d'entrée (1 m devant le socle) s'arrête de 0,15 à 0,75 m
				# du bord de la rue (avant : socle à 0,4-1,4 m, la marche mordait sur le pavé).
				var c: Vector2 = pts[i] + nrm * side * (w * 0.5 + (hd + 2.4) * 0.5 + 1.15 + 0.6 * rng.randf_range(0.0, 1.0))
				var face: Vector2 = -nrm * side
				var rot := atan2(face.x, face.y) + rng.randf_range(-0.1, 0.1)
				# Toits voisins à 0,2 m au moins (avant : socles à 0,6 m, avant-toits imbriqués).
				if not _free_hall(c, rot, hw, hd, 0.2, 0.05):
					continue
				_house(c, rot, hw, hd, roofs)
	# Remplissage : plus d'essais qu'avant (6000), pour garder la densité malgré les
	# emprises réelles (avant-toits et marches), plus grandes que les socles d'avant.
	for attempt in 12000:
		var c := Vector2(rng.randf_range(-235, 235), rng.randf_range(-40, 235))
		var hw := rng.randf_range(5.0, 8.5)
		var hd := rng.randf_range(4.5, 6.5)
		var rot := _face_street(c) + rng.randf_range(-0.3, 0.3)
		# Ruelles : toits à 0,4 m au moins (= socles à 1,6 m, comme avant).
		if not _free_hall(c, rot, hw, hd, 0.4, 1.2):
			continue
		_house(c, rot, hw, hd, roofs)

## Maison (hall) posée puis vérifiée sur son emprise mesurée (retirée si elle déborde).
func _house(c: Vector2, rot: float, hw: float, hd: float, roofs: Array) -> void:
	var tiers := 2 if rng.randf() < 0.3 else 1
	var n: Node3D = k.tag(k.hall(Vector3(c.x, 0, c.y), rot, hw, hd, rng.randf_range(3.6, 4.6), roofs[rng.randi() % roofs.size()], tiers), "maison")
	if _commit(n):
		house_count += 1

func _street_life() -> void:
	for si in [0, 1, 2, 3, 4, 5, 6, 7, 8]:
		var pts: PackedVector2Array = _streets[si][0]
		var w: float = _streets[si][1]
		var acc := 0.0
		var side := 1
		for i in pts.size() - 1:
			acc += pts[i].distance_to(pts[i + 1])
			if acc < 14.0:
				continue
			acc = 0.0
			side = -side
			var t := (pts[i + 1] - pts[i]).normalized()
			var c := pts[i] + Vector2(-t.y, t.x) * side * (w * 0.5 + 0.7)
			if _free_small(c, 0.5, -2.0):
				k.lantern_post(Vector3(c.x, 0, c.y))
				_reserve(c, 0.8)
	for attempt in 500:
		var c := Vector2(rng.randf_range(-235, 235), rng.randf_range(-40, 235))
		if _free_small(c, 2.2, 0.8):
			var roll := rng.randf()
			if roll < 0.35:
				k.tree_cherry(Vector3(c.x, 0, c.y), rng.randf_range(0.8, 1.2))
			elif roll < 0.55:
				k.tree_willow(Vector3(c.x, 0, c.y), rng.randf_range(0.8, 1.1))
			else:
				k.tree_round(Vector3(c.x, 0, c.y), rng.randf_range(0.8, 1.2), Color(0.42, 0.58, 0.26))
			_reserve(c, 2.4)
	# Saules le long des quais.
	for i in range(6, _canal.size() - 6, 9):
		var t := (_canal[i + 1] - _canal[i - 1]).normalized()
		var c := _canal[i] + Vector2(-t.y, t.x) * (L.CANAL_HW + 7.5) * (1 if i % 2 == 0 else -1)
		if Geometry2D.is_point_in_polygon(c, _wall) and _street_clearance(c) > 2.0:
			var ok := true
			for br in bridges:
				if br[0].distance_to(c) < br[2] + 3.0:
					ok = false
			if ok:
				k.tree_willow(Vector3(c.x, 0, c.y), 0.9)

# --- Partie haute : nobles ------------------------------------------------------------

func _noble_quarter() -> void:
	var y := L.UPPER_Y
	for lane in L.UPPER_LANES:
		k.ribbon(L.smooth(lane[0]), lane[1], y + 0.03, Kit.STONE)
	for z in range(-62, -132, -8):
		for xs in [-1, 1]:
			k.tree_tall(Vector3(xs * 7.5, y, z), 1.0, Color(0.30, 0.48, 0.28))
	k.gateway(Vector3(0, y, -100), 0.0, 10.0, 8.0)
	var compounds := [
		[Vector3(-45, y, -118), 0.06, 26, 22, Kit.ROOF_RED], [Vector3(-100, y, -120), -0.05, 26, 22, Kit.ROOF_SLATE],
		# (-205, -150) -> (-202, -149) : son mur ouest entrait de 1,5 m dans la muraille.
		[Vector3(-155, y, -118), 0.08, 24, 22, Kit.ROOF_TEAL], [Vector3(-202, y, -149), -0.1, 20, 20, Kit.ROOF_RED],
		[Vector3(-120, y, -175), 0.04, 24, 20, Kit.ROOF_SLATE], [Vector3(-160, y, -180), -0.06, 20, 18, Kit.ROOF_TEAL],
		[Vector3(-55, y, -150), 0.0, 22, 16, Kit.ROOF_RED], [Vector3(36, y, -120), 0.05, 24, 22, Kit.ROOF_SLATE],
		# (-200, -100) -> (-201, -102.5) : son angle nord-est était posé sur le bout de l'allée.
		[Vector3(-201, y, -102.5), 0.12, 18, 18, Kit.ROOF_SLATE],
	]
	for c in compounds:
		k.compound(c[0], c[1], c[2], c[3], c[4])
	# Jardins : bassins, cerisiers, saules, entre la promenade et les résidences.
	k.pond(Vector3(-75, y, -98), Vector2(16, 9))
	k.pond(Vector3(-160, y, -76), Vector2(14, 8))
	k.pavilion(Vector3(-75, y, -106), 0.0, 4.0, 3.5, 3.0, Kit.ROOF_RED)
	for p in [Vector3(-30, y, -70), Vector3(-90, y, -70), Vector3(-130, y, -66), Vector3(-200, y, -70), Vector3(30, y, -70), Vector3(-45, y, -94), Vector3(-110, y, -98)]:
		k.tree_cherry(p, rng.randf_range(1.0, 1.3))
	for p in [Vector3(-60, y, -76), Vector3(-175, y, -68), Vector3(48, y, -96)]:
		k.tree_willow(p, 1.0)
	# Belvédères au bord de la terrasse : vues sur la ville basse.
	# (-150, -52) -> (-150, -49.5) : le socle débordait de 2 m sur l'allée haute.
	for b in [Vector3(-150, y, -49.5), Vector3(-90, y, -48), Vector3(40, y, -56)]:
		k.pavilion(b, 0.0, 4.5, 4.5, 3.2, Kit.ROOF_TEAL)
	set_meta("belvedere", Vector3(-90, y, -48))

## Pavillon du Dragon (famille Long, Long Jiu) : le domaine le plus prestigieux.
##   Porte fortifiée à l'ouest -> allée -> GRANDE COUR d'honneur -> PALAIS sur
##   podium (visitable sur 3 niveaux). Autour : caserne des soldats et terrain
##   d'entraînement (est), jardins (ouest), étang, pavillon de thé octogonal
##   (avancée sur la ville), logements de la famille (nord), cour des Luo.
func _dragon_pavilion() -> void:
	var y := L.UPPER_Y
	k.wall_line(Vector3(72, y, -46), Vector3(72, y, -84), 4.0)
	k.wall_line(Vector3(72, y, -96), Vector3(72, y, -172), 4.0)
	k.wall_line(Vector3(72, y, -172), Vector3(208, y, -172), 4.0)
	k.gatehouse(Vector3(72, y, -90), -PI * 0.5, 16.0, 7.0)
	for z in [-80.0, -100.0]:
		k.guard_post(Vector3(62, y, z), -PI * 0.5)
	# Allée d'honneur et grande cour devant le palais.
	k.ribbon(PackedVector2Array([Vector2(76, -90), Vector2(126, -90)]), 8.0, y + 0.03, Kit.PAVING.lightened(0.06))
	k.box(null, Vector3(150, y + 0.03, -88), Vector3(56, 0.06, 26), Kit.PAVING.lightened(0.08), false)
	for x in [128.0, 140.0, 160.0, 172.0]:
		k.cylinder(null, Vector3(x, y + 5.0, -78), 0.12, 0.14, 10.0, Kit.WOOD.darkened(0.2), 6, true)   # mâts
		k.banner(Vector3(x, y + 9.6, -77.85), 0.0, 4.0, Kit.ROOF_GOLD)
	for x in [124.0, 176.0]:
		for z in [-80.0, -96.0]:
			k.lantern_post(Vector3(x, y, z))
	for xs in [-1, 1]:
		k.guard_post(Vector3(150 + xs * 14.0, y, -99.5), PI if xs > 0 else PI)
	# Podium et palais.
	k.tag(k.box(null, Vector3(150, y + 1.5, -128), Vector3(52, 3.0, 42), Kit.STONE), "podium")
	k.box(null, Vector3(150, y + 2.6, -106.95), Vector3(52, 0.5, 0.15), Kit.LACQUER, false)
	k.stairs(Vector3(150, y, -101), 0.0, 12.0, 6.0, 3.0)
	for seg in [[Vector2(124.4, -107.4), Vector2(142.6, -107.4)], [Vector2(157.4, -107.4), Vector2(175.6, -107.4)],
			[Vector2(124.4, -107.4), Vector2(124.4, -148.6)], [Vector2(175.6, -107.4), Vector2(175.6, -148.6)]]:
		k.balustrade(Vector3(seg[0].x, y + 3, seg[0].y), Vector3(seg[1].x, y + 3, seg[1].y))
	for xs in [-1, 1]:
		k.box(null, Vector3(150 + xs * 9.0, y + 1.0, -99.0), Vector3(1.6, 2.0, 2.6), Kit.GOLD.darkened(0.15))   # lions d'or
	dragon_hall = k.long_palace(Vector3(150, y + 3.0, -130), 0.0)
	k.dragon_ridge(dragon_hall, Vector3(0, dragon_hall.get_meta("ridge_y"), -10.0), dragon_hall.get_meta("ridge_len") + 4.0)
	# Étang et pavillon d'eau (ouest).
	k.pond(Vector3(100, y, -128), Vector2(18, 26))
	k.pavilion(Vector3(113, y, -128), PI * 0.5, 4.5, 4.5, 3.4, Kit.ROOF_RED)
	# Jardins (ouest et sud-ouest) : cerisiers, saules, rochers, lanternes de pierre.
	for p in [Vector3(86, y, -58), Vector3(98, y, -66), Vector3(112, y, -56), Vector3(90, y, -104), Vector3(118, y, -110),
			Vector3(84, y, -140), Vector3(130, y, -66), Vector3(108, y, -78)]:
		k.tree_cherry(p, rng.randf_range(1.0, 1.3))
	for p in [Vector3(92, y, -114), Vector3(116, y, -144), Vector3(100, y, -50)]:
		k.tree_willow(p, 1.0)
	for p in [Vector3(96, y, -60), Vector3(104, y, -70), Vector3(88, y, -118)]:
		var rock: Node3D = k.box(null, p + Vector3(0, 0.6, 0), Vector3(1.8, 1.2, 1.4), Kit.STONE_DARK.darkened(0.1))
		rock.rotation = Vector3(0.2, rng.randf() * TAU, 0.15)
	# Caserne des soldats Long (avec cachot) et terrain d'entraînement (est).
	long_barracks = k.barracks(Vector3(205, y, -115), -PI * 0.5)
	k.box(null, Vector3(205, y + 0.03, -78), Vector3(24, 0.06, 28), Kit.SAND, false)
	for p in [Vector3(198, y, -70), Vector3(204, y, -70), Vector3(210, y, -70), Vector3(201, y, -80), Vector3(207, y, -80)]:
		k.dummy(p)
	k.weapon_rack(Vector3(215.5, y, -88), -PI * 0.5)
	# Pavillon de thé octogonal sur l'avancée : vue sur toute la ville.
	tea_house = k.tea_pavilion(Vector3(172, y, -31), 0.2)
	# Logements de la famille Long (nord), cour des Luo.
	for c in [[Vector3(166, y, -161), 12.0], [Vector3(186, y, -161), 12.0], [Vector3(128, y, -162), 10.0]]:
		k.hall(c[0], 0.0, c[1], 6.0, 4.2, Kit.ROOF_SLATE, 2)
	luo_court = k.compound(Vector3(100, y, -158), 0.0, 22, 16, Kit.ROOF_SLATE)

## Domaine des Cai, au sommet : il domine la ville.
func _cai_domain() -> void:
	var y := L.SUMMIT_Y
	k.wall_line(Vector3(-66, y, -176), Vector3(-9, y, -176), 5.0)
	k.wall_line(Vector3(9, y, -176), Vector3(66, y, -176), 5.0)
	k.wall_line(Vector3(-66, y, -176), Vector3(-84, y, -200), 5.0)
	k.wall_line(Vector3(66, y, -176), Vector3(84, y, -200), 5.0)
	k.wall_line(Vector3(-84, y, -200), Vector3(-66, y, -230), 5.0)
	k.wall_line(Vector3(84, y, -200), Vector3(66, y, -230), 5.0)
	k.wall_line(Vector3(-66, y, -230), Vector3(66, y, -230), 5.0)
	k.gatehouse(Vector3(0, y, -176), 0.0, 18.0, 7.0)
	for xs in [-1, 1]:
		k.guard_post(Vector3(xs * 13.0, y, -170.5), 0.0)
	k.box(null, Vector3(0, y + 0.02, -200), Vector3(100, 0.04, 40), Kit.PAVING.lightened(0.05), false)
	k.hall(Vector3(0, y, -213), 0.0, 40, 18, 9.0, Kit.ROOF_SLATE.darkened(0.1), 2)
	for xs in [-1, 1]:
		k.hall(Vector3(xs * 52, y, -196), -xs * PI * 0.5, 16, 7, 5.0, Kit.ROOF_SLATE, 1)
		k.pagoda(Vector3(xs * 58, y, -222), 7.0, 4, Kit.ROOF_SLATE)
		k.banner(Vector3(xs * 10, y + 9.0, -200), 0.0, 6.0, Color(0.18, 0.26, 0.45))
		k.lantern_post(Vector3(xs * 8, y, -186))
		k.tree_tall(Vector3(xs * 24, y, -186), 1.1, Color(0.28, 0.45, 0.26))

# --- Zones ------------------------------------------------------------------------------

func _zones() -> void:
	var F := L.FOUNTAIN
	_zone("ville_basse", Vector3(0, 0, 98), Vector3(480, 14, 290))
	_zone("porte_sud", Vector3(0, 0, L.GATE_Z - 12), Vector3(34, 10, 20))
	_zone("avenue_marche", Vector3(0, 0, 112), Vector3(24, 10, 86))
	_zone("place_fontaine", F, Vector3(L.PLAZA_R * 2, 10, L.PLAZA_R * 2))
	for kind in shops:
		var id: String = {"commerce": "commerce_general", "forge": "forgeron"}.get(kind, kind)
		_zone(id, Vector3(0, 0.3, 0), Vector3(11.2, 4.2, 9.2), shops[kind])
	for id in shops2:
		_zone(id, Vector3(0, 0.3, 0), Vector3(11.2, 4.2, 9.2), shops2[id])
	_zone("auberge", Vector3(0, 0, 0.4), Vector3(17, 9, 13.6), inn_node)
	_zone("auberge_taverne", Vector3(0, 0.3, 0), Vector3(15, 3.9, 11), inn_node)
	_zone("auberge_chambres", Vector3(0, 4.6, 0), Vector3(15, 3.6, 11), inn_node)
	_zone("auberge_sud", Vector3(0, 0, 0.4), Vector3(17, 9, 13.6), inn2_node)
	_zone("quartier_artisans", Vector3(-160, 0, 85), Vector3(90, 12, 110))
	_zone("moulin", get_meta("mill"), Vector3(44, 10, 44))
	_zone("champs_ville", get_meta("garden") + Vector3(0, 0, -7), Vector3(52, 10, 62))
	_zone("cour_luo", Vector3(0, 0, 0), Vector3(22, 8, 16), luo_court)
	_zone("caserne", Vector3(0, 0, 0), Vector3(30, 8, 22), barracks_node)
	_zone("caserne_prison", Vector3(-8, 0.3, 4), Vector3(10.6, 2.8, 6.6), barracks_node)
	_zone("quartier_nobles", Vector3(0, L.UPPER_Y, -140), Vector3(480, 12, 200))
	_zone("jardins_nobles", Vector3(-110, L.UPPER_Y, -82), Vector3(190, 10, 50))
	_zone("belvedere", get_meta("belvedere"), Vector3(12, 10, 12))
	_zone("pavillon_dragon", Vector3(150, L.UPPER_Y, -108), Vector3(156, 14, 130))
	_zone("pavillon_dragon_salle", Vector3(0, 0, 0), Vector3(40, 22, 30), dragon_hall)
	_zone("palais_long_cour", Vector3(0, 0, 4), Vector3(24, 6.5, 12), dragon_hall)
	_zone("palais_long_salle_bal", Vector3(0, 0, -8.5), Vector3(39, 6.8, 12.5), dragon_hall)
	_zone("palais_long_trone", Vector3(0, 7.3, -8.5), Vector3(39, 4.8, 12.5), dragon_hall)
	_zone("palais_long_guet", Vector3(0, 12.6, -8.5), Vector3(40, 5, 13), dragon_hall)
	_zone("palais_long_tresor", Vector3(-4, 12.6, -10), Vector3(15.5, 3.8, 9.5), dragon_hall)
	_zone("cour_honneur", Vector3(150, L.UPPER_Y, -88), Vector3(56, 10, 26))
	_zone("caserne_long", Vector3(0, 0, 0), Vector3(30, 8, 22), long_barracks)
	_zone("logements_long", Vector3(160, L.UPPER_Y, -161), Vector3(80, 10, 18))
	_zone("etang_dragon", Vector3(104, L.UPPER_Y, -128), Vector3(26, 10, 32))
	_zone("terrain_entrainement", Vector3(205, L.UPPER_Y, -78), Vector3(24, 10, 28))
	_zone("terrasse_the", Vector3(0, 0, 0), Vector3(13, 8, 13), tea_house)
	_zone("domaine_cai", Vector3(0, L.SUMMIT_Y, -202), Vector3(180, 16, 72))
	var w = get_parent().get_node_or_null("World")
	if w and w.has_meta("docks"):
		_zone("quais", w.get_meta("docks"), Vector3(40, 10, 50))
		_zone("champs", w.get_meta("fields"), Vector3(80, 14, 60))

func _zone(id: String, center: Vector3, size: Vector3, parent: Node3D = null) -> void:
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
	area.body_entered.connect(_on_zone_entered.bind(id, volume))
	area.body_exited.connect(_on_zone_exited.bind(id))
	(parent if parent else self).add_child(area)

func _on_zone_entered(b: Node3D, id: String, volume: float) -> void:
	if b.has_method("enter_zone"):
		b.enter_zone(id, volume)

func _on_zone_exited(b: Node3D, id: String) -> void:
	if b.has_method("exit_zone"):
		b.exit_zone(id)
