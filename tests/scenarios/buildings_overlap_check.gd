extends RefCounted
## Contrôle du placement de TOUTES les constructions du monde (ville, abords, forêt) :
##   1. chevauchements : deux constructions dont les volumes s'interpénètrent ;
##   2. doublons (clones) : même type au même endroit, à 0,5 m près ;
##   3. constructions posées sur une rue, une allée, une route ou un sentier.
## HEADLESS=1 tools/run_test.sh buildings_overlap_check
##
## Recensement : chaque construction est marquée à sa création (méta "bati" + groupe
## "batiments", voir Kit._tag et les poses de world.gd / forest.gd). Seule la racine
## compte : une pièce marquée à l'intérieur d'une autre (hall d'une résidence, pavillon
## au sommet d'une tour, portail d'une caserne...) fait partie de son bâtiment.
##
## Emprise : rectangle orienté dans le repère du bâtiment, boîte englobante RÉELLE de
## tous ses maillages (murs, socles, colonnes, auvents, toits et avant-toits compris),
## plus sa plage de hauteur. Les maillages plats (< 10 cm : dallages, parquets, tapis,
## sable des cours, plans d'eau) sont ignorés : ce sont des revêtements de sol.
## Pour les voies, on prend l'emprise AU SOL : les pièces qui descendent à moins de
## 2,2 m du pied du bâtiment (socle, marches, murs, colonnes, comptoirs). Un avant-toit
## ou un auvent qui surplombe la rue en hauteur ne gêne personne et n'est pas compté.
##
## Tolérance et exceptions (documentées) :
##   - TOL = 5 cm : deux pièces volontairement accolées peuvent se toucher.
##   - Jonctions d'enceinte : muraille / tour / porte fortifiée / mur d'enceinte se
##     raccordent par construction (chaque pan de muraille s'arrête au centre de sa tour,
##     les murs d'un domaine viennent s'appuyer sur leur porte, les tours d'angle de la
##     porte sud la flanquent). Ces paires ne sont pas des erreurs ; on les compte à part.
##   - Escalier / podium : le grand escalier du palais des Long monte SUR son podium ;
##     ses pilastres d'arrivée sont posés sur le rebord (raccord voulu).
##   - Passages : un pont, un portique, une porte fortifiée ou un escalier est fait pour
##     qu'une rue ou une allée passe dessus / dessous : pas de contrôle « sur la route ».
##   - Aboutissements : un sentier qui SE TERMINE sur le belvédère de la falaise ou sur
##     le sanctuaire de la clairière de l'autel y mène (c'est sa destination) : le bout
##     du sentier sous la construction n'est pas compté. Un sentier qui la traverse l'est.

const TOL := 0.05
const DUP_DIST := 0.5
const FLAT := 0.1
const CELL := 40.0
const ENCEINTE := ["muraille", "tour", "porte", "mur"]
const PASSAGES := ["pont", "portique", "porte", "escalier"]
const GROUND_H := 2.2
const SUPPORTS := [["escalier", "podium"]]
const DESTINATIONS := ["belvedere", "sanctuaire"]
const L := preload("res://scripts/world/layout.gd")

var t
var items: Array = []     # {node, type, src, c, ax, az, hx, hz, y0, y1, r}

func run(runner) -> void:
	t = runner
	await t.wait(10)
	var root = t.get_tree().current_scene
	var city = root.get_node("City")
	var world = root.get_node("World")
	# --- Recensement
	var counts := {}
	var srcs := {}
	for n in t.get_tree().get_nodes_in_group("batiments"):
		if not _is_root(n):
			continue
		var it := _footprint(n)
		if it.is_empty():
			continue
		items.append(it)
		counts[it.type] = counts.get(it.type, 0) + 1
		srcs[it.src] = srcs.get(it.src, 0) + 1
	t.log_line("constructions recensées : %d" % items.size())
	var keys := counts.keys()
	keys.sort()
	var parts := []
	for k in keys:
		parts.append("%s %d" % [k, counts[k]])
	t.log_line("  par type : " + ", ".join(parts))
	t.log_line("  par source : %s" % [srcs])
	t.check(counts.get("maison", 0) > 200, "les maisons de la ville sont recensées (%d)" % counts.get("maison", 0))
	for need in ["boutique", "auberge", "caserne", "muraille", "tour", "porte", "residence", "palais", "ferme", "champ", "cabane", "moulin", "atelier"]:
		t.check(counts.get(need, 0) > 0, "type recensé : %s (%d)" % [need, counts.get(need, 0)])

	# --- Chevauchements et doublons (recherche par grille)
	var grid := {}
	for i in items.size():
		for key in _cells(items[i].c, items[i].r):
			if not grid.has(key):
				grid[key] = []
			grid[key].append(i)
	var seen := {}
	var overlaps := []
	var dups := []
	var joints := 0
	for key in grid:
		var lst: Array = grid[key]
		for a in lst.size():
			for b in range(a + 1, lst.size()):
				var i: int = mini(lst[a], lst[b])
				var j: int = maxi(lst[a], lst[b])
				var pk := i * 100000 + j
				if seen.has(pk):
					continue
				seen[pk] = true
				var A: Dictionary = items[i]
				var B: Dictionary = items[j]
				if A.type == B.type and A.c.distance_to(B.c) < DUP_DIST:
					dups.append([A, B])
					continue
				var depth := _penetration(A, B)
				var ydepth: float = minf(A.y1, B.y1) - maxf(A.y0, B.y0)
				if depth <= TOL or ydepth <= TOL:
					continue
				if A.type in ENCEINTE and B.type in ENCEINTE:
					joints += 1
					continue
				if [A.type, B.type] in SUPPORTS or [B.type, A.type] in SUPPORTS:
					joints += 1
					continue
				overlaps.append([A, B, depth])
	overlaps.sort_custom(func(p, q): return p[2] > q[2])

	# --- Sur une rue / une allée / une route / un sentier
	var roads := []
	for si in city._streets.size():
		roads.append([city._streets[si][0], city._streets[si][1], "rue %d" % si])
	for li in L.UPPER_LANES.size():
		roads.append([L.smooth(L.UPPER_LANES[li][0]), L.UPPER_LANES[li][1], "allée haute %d" % li])
	for ri in world.roads.size():
		var name := "route %d" % ri if ri < 4 else "sentier %d" % (ri - 4)
		roads.append([world.roads[ri][0], world.roads[ri][1], name])
	var seg_grid := {}
	var nseg := 0
	for ri in roads.size():
		var pts: PackedVector2Array = roads[ri][0]
		for s in pts.size() - 1:
			var mid: Vector2 = (pts[s] + pts[s + 1]) * 0.5
			var rr: float = pts[s].distance_to(pts[s + 1]) * 0.5 + roads[ri][1] * 0.5
			for key in _cells(mid, rr):
				if not seg_grid.has(key):
					seg_grid[key] = []
				seg_grid[key].append([ri, s])
			nseg += 1
	t.log_line("rues, allées, routes et sentiers : %d tracés, %d segments" % [roads.size(), nseg])
	var on_road := []
	var ends := 0
	for it0 in items:
		if it0.type in PASSAGES or it0.ground.is_empty():
			continue
		var it: Dictionary = it0.ground
		var worst := 0.0
		var wname := ""
		var done := {}
		for key in _cells(it.c, it.r):
			for sg in seg_grid.get(key, []):
				var sk: int = sg[0] * 100000 + sg[1]
				if done.has(sk):
					continue
				done[sk] = true
				var pts: PackedVector2Array = roads[sg[0]][0]
				var a: Vector2 = pts[sg[1]]
				var b: Vector2 = pts[sg[1] + 1]
				var hw: float = roads[sg[0]][1] * 0.5
				if Geometry2D.get_closest_point_to_segment(it.c, a, b).distance_to(it.c) > it.r + hw:
					continue
				var pen: float = hw - _seg_box_dist(it, a, b)
				if pen > TOL and it0.type in DESTINATIONS and (_seg_box_dist(it, pts[0], pts[0]) < hw + 1.0 or _seg_box_dist(it, pts[pts.size() - 1], pts[pts.size() - 1]) < hw + 1.0):
					ends += 1   # le sentier aboutit à cette construction
					continue
				if pen > worst:
					worst = pen
					wname = roads[sg[0]][2]
		if worst > TOL:
			on_road.append([it0, wname, worst])
	on_road.sort_custom(func(p, q): return p[2] > q[2])

	# --- Rapport
	t.log_line("jonctions d'enceinte et escalier/podium (exceptions documentées, non comptées) : %d" % joints)
	t.log_line("bouts de sentier aboutissant à leur destination (exception documentée) : %d segment(s)" % ends)
	t.log_line("CHEVAUCHEMENTS : %d   DOUBLONS : %d   SUR UNE RUE/ROUTE/SENTIER : %d" % [overlaps.size(), dups.size(), on_road.size()])
	var shown := 0
	var limit := 100000 if OS.get_environment("BATI_TOUT") == "1" else 20   # BATI_TOUT=1 : tout afficher
	for d in dups:
		if shown >= limit: break
		t.log_line("  doublon      %s" % _desc(d[0]))
		shown += 1
	for o in overlaps:
		if shown >= limit: break
		t.log_line("  chevauche    %s  <->  %s  (%.2f m)" % [_desc(o[0]), _desc(o[1]), o[2]])
		shown += 1
	for r in on_road:
		if shown >= limit: break
		t.log_line("  sur la voie  %s  sur %s  (%.2f m)" % [_desc(r[0]), r[1], r[2]])
		shown += 1
	# Résumé par paire de types (pour trouver les sources qui se marchent dessus).
	var by_pair := {}
	for o in overlaps:
		var names := [o[0].src + "/" + o[0].type, o[1].src + "/" + o[1].type]
		names.sort()
		var k2 := " x ".join(names)
		by_pair[k2] = by_pair.get(k2, 0) + 1
	if not by_pair.is_empty():
		t.log_line("  chevauchements par paire de types : %s" % [by_pair])
	var by_road := {}
	for r in on_road:
		var k3: String = r[0].src + "/" + r[0].type
		by_road[k3] = by_road.get(k3, 0) + 1
	if not by_road.is_empty():
		t.log_line("  sur la voie par type : %s" % [by_road])
	var total := overlaps.size() + dups.size() + on_road.size()
	t.check(total == 0, "aucun chevauchement, aucun doublon, rien sur les voies (total %d)" % total)

func _is_root(n: Node) -> bool:
	var p := n.get_parent()
	while p:
		if p.has_meta("bati"):
			return false
		p = p.get_parent()
	return true

func _source(n: Node) -> String:
	var p := n
	while p:
		if p.name == "City": return "ville"
		if p.name == "Forest": return "forêt"
		if p.name == "World": return "monde"
		p = p.get_parent()
	return "?"

## Emprise réelle : boîte englobante des maillages dans le repère du bâtiment
## (complète, et au sol : voir l'en-tête).
func _footprint(b: Node3D) -> Dictionary:
	var it := _box(b, INF)
	if not it.is_empty():
		it["ground"] = _box(b, b.global_position.y + GROUND_H)
	return it

func _box(b: Node3D, max_bottom: float) -> Dictionary:
	var gt: Transform3D = b.global_transform
	var inv := gt.affine_inverse()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var y0 := INF
	var y1 := -INF
	var stack: Array = [b]
	while not stack.is_empty():
		var n = stack.pop_back()
		for c in n.get_children():
			stack.push_back(c)
		if not (n is MeshInstance3D) or n.mesh == null:
			continue
		var ab: AABB = n.get_aabb()
		if ab.size.y < FLAT:
			continue
		var to_local: Transform3D = inv * n.global_transform
		var to_world: Transform3D = n.global_transform
		if max_bottom < INF:
			var bottom := INF
			for e in 8:
				bottom = minf(bottom, (to_world * ab.get_endpoint(e)).y)
			if bottom > max_bottom:
				continue
		for e in 8:
			var p := ab.get_endpoint(e)
			var q := to_local * p
			lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.z))
			hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.z))
			var g := to_world * p
			y0 = minf(y0, g.y)
			y1 = maxf(y1, g.y)
	if lo.x == INF:
		return {}
	var ax := Vector2(gt.basis.x.x, gt.basis.x.z).normalized()
	var az := Vector2(gt.basis.z.x, gt.basis.z.z).normalized()
	var cl := (lo + hi) * 0.5
	var cw: Vector3 = gt * Vector3(cl.x, 0, cl.y)
	var hx := (hi.x - lo.x) * 0.5
	var hz := (hi.y - lo.y) * 0.5
	return {"node": b, "type": String(b.get_meta("bati")), "src": _source(b), "c": Vector2(cw.x, cw.z),
		"ax": ax, "az": az, "hx": hx, "hz": hz, "y0": y0, "y1": y1, "r": Vector2(hx, hz).length()}

func _cells(c: Vector2, r: float) -> Array:
	var out := []
	for i in range(int(floor((c.x - r) / CELL)), int(floor((c.x + r) / CELL)) + 1):
		for j in range(int(floor((c.y - r) / CELL)), int(floor((c.y + r) / CELL)) + 1):
			out.append(Vector2i(i, j))
	return out

## Profondeur d'interpénétration de deux rectangles orientés (axes séparateurs) ; <= 0 : disjoints.
func _penetration(A: Dictionary, B: Dictionary) -> float:
	var d: Vector2 = B.c - A.c
	var best := INF
	for axis in [A.ax, A.az, B.ax, B.az]:
		var ra: float = A.hx * absf(A.ax.dot(axis)) + A.hz * absf(A.az.dot(axis))
		var rb: float = B.hx * absf(B.ax.dot(axis)) + B.hz * absf(B.az.dot(axis))
		best = minf(best, ra + rb - absf(d.dot(axis)))
	return best

## Distance entre un segment et le rectangle orienté d'une construction (0 s'ils se coupent).
func _seg_box_dist(it: Dictionary, a: Vector2, b: Vector2) -> float:
	var la := Vector2((a - it.c).dot(it.ax), (a - it.c).dot(it.az))
	var lb := Vector2((b - it.c).dot(it.ax), (b - it.c).dot(it.az))
	var hx: float = it.hx
	var hz: float = it.hz
	var corners := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	if _in_box(la, hx, hz) or _in_box(lb, hx, hz):
		return 0.0
	for k in 4:
		if Geometry2D.segment_intersects_segment(la, lb, corners[k], corners[(k + 1) % 4]) != null:
			return 0.0
	var best := minf(_pt_box(la, hx, hz), _pt_box(lb, hx, hz))
	for cpt in corners:
		best = minf(best, Geometry2D.get_closest_point_to_segment(cpt, la, lb).distance_to(cpt))
	return best

func _in_box(p: Vector2, hx: float, hz: float) -> bool:
	return absf(p.x) <= hx and absf(p.y) <= hz

func _pt_box(p: Vector2, hx: float, hz: float) -> float:
	return Vector2(maxf(absf(p.x) - hx, 0.0), maxf(absf(p.y) - hz, 0.0)).length()

func _desc(it: Dictionary) -> String:
	return "%s/%s en (%.1f, %.1f) [%.1f x %.1f m]" % [it.src, it.type, it.c.x, it.c.y, it.hx * 2.0, it.hz * 2.0]
