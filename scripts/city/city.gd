extends Node3D
## Ville (maquette), disposition ORGANIQUE.
##
## Les rues sont des courbes ; les maisons se placent automatiquement le long
## des rues (tournées vers elles, tailles et orientations variées), puis
## comblent les espaces libres. Le quartier populaire, le marché et la place
## se mélangent sans frontière visible.
##
##   Ville basse (y=0) : Porte Sud, Place de la Fontaine (0, 30), rue du marché
##     vers l'est, Auberge (taverne + chambres), Caserne avec prison, postes de garde.
##   Quartier des Nobles (y=7) : résidences à cour carrée et, à l'est, le
##     DOMAINE DE L'EST — la famille la plus puissante : grand pavillon sur podium
##     (le plus haut de la ville), étang, terrain d'entraînement, terrasse à thé.
##   Sommet (y=15) : pavillon modeste.
##
## Les ZONES (Area3D invisibles) servent uniquement aux quêtes : le jeu sait où
## est le joueur. Elles peuvent se chevaucher ; la plus petite l'emporte.

const Kit := preload("res://scripts/city/kit.gd")

const MID_Y := 7.0
const UP_Y := 15.0
const BASE_Y := -2.5
const FOUNTAIN := Vector3(0, 0, 30)

const WALL := [
	Vector2(8, 122), Vector2(46, 118), Vector2(78, 102), Vector2(96, 66), Vector2(100, 28),
	Vector2(90, -8), Vector2(84, -40), Vector2(78, -80), Vector2(60, -108), Vector2(25, -118),
	Vector2(-25, -118), Vector2(-60, -106), Vector2(-80, -78), Vector2(-86, -36), Vector2(-92, -6),
	Vector2(-100, 30), Vector2(-94, 70), Vector2(-74, 104), Vector2(-40, 120), Vector2(-8, 122),
]
const GATE_Z := 122.0
const NOBLE := [
	Vector2(-80, -10), Vector2(-58, -16), Vector2(-34, -12), Vector2(-14, -18), Vector2(14, -18),
	Vector2(30, -10), Vector2(48, -3), Vector2(66, -12), Vector2(81, -16), Vector2(80, -40),
	Vector2(76, -80), Vector2(58, -106), Vector2(25, -115), Vector2(-25, -115), Vector2(-58, -104),
	Vector2(-78, -78), Vector2(-82, -36),
]
const NOBLE_FRONT := 9   # les 9 premiers sommets forment le rebord avant (côté ville)
const SUMMIT := [
	Vector2(-20, -62), Vector2(0, -58.5), Vector2(20, -62), Vector2(26, -80),
	Vector2(18, -97), Vector2(-18, -97), Vector2(-26, -80),
]
## Rues de la ville basse : [points de contrôle, largeur].
const STREETS := [
	[[Vector2(0, 124), Vector2(-3, 104), Vector2(3, 84), Vector2(-2, 64), Vector2(0, 45)], 7.0],   # rue principale
	[[Vector2(0, 15), Vector2(-3, 8), Vector2(0, -2)], 7.0],                                        # vers le grand escalier
	[[Vector2(13, 26), Vector2(24, 20), Vector2(36, 22), Vector2(48, 14), Vector2(58, 2), Vector2(70, -4), Vector2(84, 4)], 6.0],  # rue du marché
	[[Vector2(-12, 38), Vector2(-28, 46), Vector2(-48, 46), Vector2(-70, 36), Vector2(-88, 30)], 4.0],
	[[Vector2(-10, 18), Vector2(-22, 8), Vector2(-42, 2), Vector2(-66, -2)], 4.0],
	[[Vector2(-2, 84), Vector2(-24, 80), Vector2(-46, 86), Vector2(-70, 80)], 4.0],
	[[Vector2(3, 52), Vector2(16, 46), Vector2(22, 36), Vector2(24, 26)], 4.0],
	[[Vector2(2, 90), Vector2(16, 89), Vector2(26, 88)], 4.0],                                       # ruelle de la caserne
	[[Vector2(-48, 46), Vector2(-44, 24), Vector2(-42, 2)], 3.5],
	[[Vector2(36, 22), Vector2(46, 34), Vector2(62, 40), Vector2(80, 52)], 3.5],
	[[Vector2(-2, 104), Vector2(-26, 100), Vector2(-50, 104), Vector2(-66, 96)], 4.0],
	[[Vector2(3, 76), Vector2(18, 70), Vector2(24, 60)], 3.5],
	[[Vector2(62, 40), Vector2(68, 62), Vector2(78, 76)], 3.5],
	[[Vector2(-70, 80), Vector2(-72, 58), Vector2(-70, 36)], 3.5],
]

const ZONES := {
	"ville_basse": "Ville basse",
	"porte_sud": "Porte Sud",
	"place_fontaine": "Place de la Fontaine",
	"grand_marche": "Grand Marché",
	"auberge": "Auberge",
	"auberge_taverne": "Taverne de l'auberge",
	"auberge_chambres": "Chambres de l'auberge",
	"caserne": "Caserne",
	"caserne_prison": "Prison de la caserne",
	"quartier_nobles": "Quartier des Nobles",
	"domaine_est": "Domaine de l'Est",
	"grand_pavillon": "Grand Pavillon",
	"etang_est": "Étang du Domaine",
	"terrain_entrainement": "Terrain d'entraînement des gardes",
	"terrasse_the": "Terrasse à thé",
	"pavillon_sommet": "Pavillon du Sommet",
	"riviere": "Rivière",
	"lac": "Lac",
}

var k
var rng := RandomNumberGenerator.new()
var _occ: Array = []          # emprises réservées : rectangles orientés [centre, axe x, axe z, demi-x, demi-z]
var _streets: Array = []      # [PackedVector2Array lissée, largeur]
var inn_node: Node3D
var barracks_node: Node3D

func _ready() -> void:
	seed(7)
	rng.seed = 2024
	k = Kit.new(self)
	for s in STREETS:
		_streets.append([Kit.smooth(s[0]), s[1]])
	_ramparts()
	_terraces()
	_landmarks_lower()
	_market()
	_organic_houses()
	_street_life()
	_noble_quarter()
	_east_estate()
	_summit()
	_zones()

# --- Géométrie utilitaire ---------------------------------------------------------

func _poly(a: Array) -> PackedVector2Array:
	return PackedVector2Array(a)

func _dist_poly_edges(c: Vector2, poly: Array) -> float:
	var best := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(c, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, c.distance_to(q))
	return best

## Distance au bord de rue le plus proche (négatif = sur la chaussée).
func _street_clearance(c: Vector2) -> float:
	var best := INF
	for s in _streets:
		var pts: PackedVector2Array = s[0]
		for i in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(c, pts[i], pts[i + 1])
			best = minf(best, c.distance_to(q) - s[1] * 0.5)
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

func _reserve(c: Vector2, r: float) -> void:
	_occ.append([c, Vector2(1, 0), Vector2(0, 1), r * 0.9, r * 0.9])

func _reserve_rect(c: Vector2, rot: float, sx: float, sz: float) -> void:
	_occ.append([c, Vector2(cos(rot), -sin(rot)), Vector2(sin(rot), cos(rot)), sx * 0.5, sz * 0.5])

## Deux rectangles orientés se chevauchent-ils (marge comprise) ? Test des axes séparateurs.
func _overlaps(a: Array, b: Array, margin: float) -> bool:
	var d: Vector2 = b[0] - a[0]
	for axis in [a[1], a[2], b[1], b[2]]:
		var ra: float = a[3] * absf(a[1].dot(axis)) + a[4] * absf(a[2].dot(axis))
		var rb: float = b[3] * absf(b[1].dot(axis)) + b[4] * absf(b[2].dot(axis))
		if absf(d.dot(axis)) > ra + rb + margin:
			return false
	return true

## Emplacement libre pour un bâtiment rectangulaire (emprise sx * sz, tourné de rot) ?
## Vérifie les coins et milieux de côtés contre les rues, les murs et la terrasse,
## et le chevauchement (avec marge) contre les emprises déjà posées.
func _free_rect(c: Vector2, rot: float, sx: float, sz: float, margin: float, gap := 0.5) -> bool:
	var ax := Vector2(cos(rot), -sin(rot))    # axe x local
	var az := Vector2(sin(rot), cos(rot))     # axe z local (façade)
	var me := [c, ax, az, sx * 0.5, sz * 0.5]
	for o in _occ:
		if _overlaps(me, o, margin):
			_rej["occupé"] = _rej.get("occupé", 0) + 1
			return false
	var wall := _poly(WALL)
	var noble := _poly(NOBLE)
	for u in [-0.5, 0.0, 0.5]:
		for v in [-0.5, 0.0, 0.5]:
			var p: Vector2 = c + ax * sx * u + az * sz * v
			if not Geometry2D.is_point_in_polygon(p, wall) or _dist_poly_edges(p, WALL) < 3.0:
				_rej["mur"] = _rej.get("mur", 0) + 1
				return false
			if Geometry2D.is_point_in_polygon(p, noble) or _dist_poly_edges(p, NOBLE) < 1.0:
				_rej["terrasse"] = _rej.get("terrasse", 0) + 1
				return false
			if p.y > GATE_Z - 4.0 or _street_clearance(p) < gap:
				_rej["rue"] = _rej.get("rue", 0) + 1
				return false
	return true

## Emplacement libre dans la ville basse pour un objet de rayon r ?
func _free_lower(c: Vector2, r: float, street_gap := 0.6) -> bool:
	if not Geometry2D.is_point_in_polygon(c, _poly(WALL)) or _dist_poly_edges(c, WALL) < r + 3.0:
		return false
	if Geometry2D.is_point_in_polygon(c, _poly(NOBLE)) or _dist_poly_edges(c, NOBLE) < r + 1.0:
		return false
	if c.y > GATE_Z - 4.0 - r:
		return false
	if _street_clearance(c) < r + street_gap:
		return false
	var me := [c, Vector2(1, 0), Vector2(0, 1), r * 0.9, r * 0.9]
	for o in _occ:
		if _overlaps(me, o, 0.2):
			return false
	return true

# --- Enceinte et terrasses ----------------------------------------------------------

func _ramparts() -> void:
	for i in WALL.size():
		var a: Vector2 = WALL[i]
		var b: Vector2 = WALL[(i + 1) % WALL.size()]
		if a == Vector2(-8, GATE_Z) and b == Vector2(8, GATE_Z):
			continue  # porte
		var h := 11.5 if minf(a.y, b.y) > -15.0 else 13.5
		k.rampart(Vector3(a.x, BASE_Y, a.y), Vector3(b.x, BASE_Y, b.y), h)
		k.tower(Vector3(a.x, BASE_Y, a.y), 6.5, h + 3.0)
	k.box(null, Vector3(0, 8.0, GATE_Z), Vector3(18, 2.0, 4.0), Kit.STONE_DARK)
	k.hall(Vector3(0, 9.0, GATE_Z), 0.0, 14, 3.5, 3.6, Kit.ROOF_RED)
	for x in [-9.5, 9.5]:
		k.banner(Vector3(x, 8.6, GATE_Z + 2.3), 0.0, 5.0, Kit.LACQUER)

func _terraces() -> void:
	k.terrace(_poly(NOBLE), MID_Y, BASE_Y)
	k.terrace(_poly(SUMMIT), UP_Y, MID_Y - 0.5, Kit.STONE)
	# Balustrades sur les rebords visibles (ouvertures pour les escaliers).
	_balustrade_edges(NOBLE, NOBLE_FRONT - 1, MID_Y, 7.0, Vector2(0, -18))
	_balustrade_edges(SUMMIT, SUMMIT.size(), UP_Y, 4.8, Vector2(0, -58.5))
	# Escaliers monumentaux.
	k.stairs(Vector3(0, 0, -2.0), 0.0, 12.0, 16.0, MID_Y)
	k.stairs(Vector3(0, MID_Y, -42.0), 0.0, 8.0, 17.0, UP_Y - MID_Y)
	k.gateway(Vector3(0, 0, 3.5), 0.0, 9.0, 7.0)

## Balustrade le long des `count` premières arêtes du polygone, avec une
## ouverture de demi-largeur `gap` (en x) là où l'arête passe près de `opening`.
func _balustrade_edges(poly: Array, count: int, y: float, gap: float, opening: Vector2) -> void:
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
			if not Geometry2D.is_point_in_polygon((p + r) * 0.5 + inward, _poly(poly)):
				inward = -inward
			k.balustrade(Vector3(p.x + inward.x, y, p.y + inward.y), Vector3(r.x + inward.x, y, r.y + inward.y))

# --- Ville basse : lieux importants ------------------------------------------------

func _landmarks_lower() -> void:
	for s in _streets:
		k.ribbon(s[0], s[1], 0.03, Kit.PAVING.darkened(0.06))
	# Place de la Fontaine.
	k.fountain(FOUNTAIN, 5.0)
	_reserve(Vector2(FOUNTAIN.x, FOUNTAIN.z), 15.5)
	for i in 7:
		var a := TAU * i / 7.0 + 0.4
		k.lantern_post(FOUNTAIN + Vector3(cos(a) * 13.5, 0, sin(a) * 13.5))
	for i in 3:
		var a := TAU * i / 3.0 + 1.0
		var b: Node3D = k.box(null, FOUNTAIN + Vector3(cos(a) * 9.5, 0.25, sin(a) * 9.5), Vector3(3.0, 0.5, 0.8), Kit.WOOD)
		b.rotation.y = -a + PI * 0.5
	# Auberge (porte tournée vers la place).
	inn_node = k.inn(Vector3(-25, 0, 27), PI * 0.5 + 0.06)
	_reserve_rect(Vector2(-25, 27), PI * 0.5 + 0.06, 18.0, 15.0)
	# Caserne avec prison (portail vers la rue principale, à l'ouest).
	barracks_node = k.barracks(Vector3(42, 0, 88), -PI * 0.5 + 0.12)
	_reserve_rect(Vector2(42, 88), -PI * 0.5 + 0.12, 31.0, 26.0)
	# Postes de garde : porte, place, pied du grand escalier.
	for gp in [[Vector3(-11, 0, GATE_Z - 7), PI * 0.5], [Vector3(11, 0, GATE_Z - 7), -PI * 0.5],
			[Vector3(14, 0, 40), atan2(-14.0, -10.0)], [Vector3(-11, 0, 2), PI * 0.5], [Vector3(11, 0, 2), -PI * 0.5]]:
		k.guard_post(gp[0], gp[1])
		_reserve(Vector2(gp[0].x, gp[0].z), 3.2)
	_reserve_rect(Vector2(0, -6), 0.0, 16.0, 22.0)   # escalier + portique

## Marché : étals le long de la rue du marché, des deux côtés, irréguliers.
func _market() -> void:
	var s: PackedVector2Array = _streets[2][0]
	var w: float = _streets[2][1]
	var acc := 0.0
	var next := 2.0
	var ci := 0
	for i in s.size() - 1:
		acc += s[i].distance_to(s[i + 1])
		if acc < next:
			continue
		next = acc + rng.randf_range(4.2, 5.5)
		var t := (s[mini(i + 1, s.size() - 1)] - s[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-t.y, t.x)
		for side in [-1, 1]:
			if rng.randf() < 0.18:
				continue
			var c: Vector2 = s[i] + nrm * side * (w * 0.5 + 1.9 + rng.randf_range(0.0, 0.6))
			if not _free_lower(c, 2.0, 0.3):
				continue
			var face: Vector2 = -nrm * side
			k.stall(Vector3(c.x, 0, c.y), atan2(face.x, face.y) + rng.randf_range(-0.15, 0.15), Kit.CLOTH[ci % Kit.CLOTH.size()])
			ci += 1
			_reserve(c, 2.2)
	k.pavilion(Vector3(40, 0, 6), 0.4, 9.0, 6.0, 4.0, Kit.ROOF_RED)   # halle couverte
	_reserve_rect(Vector2(40, 6), 0.4, 11.0, 8.0)

## Maisons placées le long des rues puis en remplissage.
func _organic_houses() -> void:
	var roofs := [Kit.ROOF_RED, Kit.ROOF_TEAL, Color(0.36, 0.30, 0.30), Kit.ROOF_RED.darkened(0.15)]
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
				var c: Vector2 = pts[i] + nrm * side * (w * 0.5 + (hd + 2.4) * 0.5 + 0.4 + rng.randf_range(0.0, 1.0))
				var face: Vector2 = -nrm * side
				var rot := atan2(face.x, face.y) + rng.randf_range(-0.12, 0.12)
				if not _free_rect(c, rot, hw + 2.4, hd + 2.4, 0.6, 0.2):
					continue
				_house(c, rot, hw, hd, roofs)
				_reserve_rect(c, rot, hw + 2.4, hd + 2.4)
	# Remplissage des espaces restants (ruelles naturelles entre les maisons).
	for attempt in 2500:
		var c := Vector2(rng.randf_range(-100, 100), rng.randf_range(-14, 120))
		var hw := rng.randf_range(5.0, 8.5)
		var hd := rng.randf_range(4.5, 6.5)
		var face := (_nearest_street_point(c) - c).normalized()
		var rot := atan2(face.x, face.y) + rng.randf_range(-0.3, 0.3)
		if not _free_rect(c, rot, hw + 2.4, hd + 2.4, 1.6, 1.2):
			continue   # marge 1,6 m : ruelles étroites entre les maisons
		_house(c, rot, hw, hd, roofs)
		_reserve_rect(c, rot, hw + 2.4, hd + 2.4)

var house_count := 0
var _rej := {}   # statistiques de rejet du placement (diagnostic)

func _house(c: Vector2, rot: float, hw: float, hd: float, roofs: Array) -> void:
	house_count += 1
	var tiers := 2 if rng.randf() < 0.3 else 1
	var h := rng.randf_range(3.6, 4.6)
	k.hall(Vector3(c.x, 0, c.y), rot, hw, hd, h, roofs[rng.randi() % roofs.size()], tiers)

## Lanternes, arbres et caisses dans les espaces libres.
func _street_life() -> void:
	for si in [0, 1, 2, 3, 4]:
		var pts: PackedVector2Array = _streets[si][0]
		var w: float = _streets[si][1]
		var acc := 0.0
		var side := 1
		for i in pts.size() - 1:
			acc += pts[i].distance_to(pts[i + 1])
			if acc < 12.0:
				continue
			acc = 0.0
			side = -side
			var t := (pts[i + 1] - pts[i]).normalized()
			var c := pts[i] + Vector2(-t.y, t.x) * side * (w * 0.5 + 0.7)
			if _free_lower(c, 0.6, -2.0):
				k.lantern_post(Vector3(c.x, 0, c.y))
				_reserve(c, 0.8)
	var leaf := [Color(0.85, 0.62, 0.20), Color(0.42, 0.58, 0.26), Color(0.70, 0.40, 0.20)]
	for attempt in 160:
		var c := Vector2(rng.randf_range(-100, 100), rng.randf_range(-14, 120))
		if _free_lower(c, 2.2, 0.8):
			k.tree_round(Vector3(c.x, 0, c.y), rng.randf_range(0.8, 1.2), leaf[rng.randi() % 3])
			_reserve(c, 2.4)

# --- Quartier des Nobles ------------------------------------------------------------

func _noble_quarter() -> void:
	var y := MID_Y + 0.03
	k.ribbon(Kit.smooth([Vector2(0, -19), Vector2(-2, -30), Vector2(0, -41)]), 6.0, y, Kit.STONE)
	k.ribbon(Kit.smooth([Vector2(-2, -26), Vector2(-16, -48), Vector2(-26, -54), Vector2(-44, -54)]), 4.5, y, Kit.STONE)
	k.ribbon(Kit.smooth([Vector2(2, -29), Vector2(12, -38), Vector2(22, -40)]), 5.0, y, Kit.STONE)
	for z in [-22.0, -28.0, -34.0]:
		for xs in [-1, 1]:
			k.tree_tall(Vector3(xs * 6.5 - 1.5, MID_Y, z), 1.0, Color(0.30, 0.48, 0.28))
	for c in [[Vector3(-34, MID_Y, -36), 0.12, 22, 18, Kit.ROOF_RED], [Vector3(-62, MID_Y, -42), -0.15, 18, 20, Kit.ROOF_TEAL],
			[Vector3(-40, MID_Y, -68), 0.08, 20, 18, Kit.ROOF_TEAL], [Vector3(-60, MID_Y, -88), -0.1, 16, 16, Kit.ROOF_RED],
			[Vector3(-38, MID_Y, -100), 0.05, 16, 12, Kit.ROOF_RED], [Vector3(36, MID_Y, -90), -0.1, 20, 16, Kit.ROOF_TEAL],
			[Vector3(60, MID_Y, -88), 0.1, 12, 12, Kit.ROOF_RED]]:
		k.compound(c[0], c[1], c[2], c[3], c[4])
	for p in [Vector3(-14, MID_Y, -24), Vector3(-50, MID_Y, -24), Vector3(-20, MID_Y, -64), Vector3(-70, MID_Y, -62)]:
		k.tree_round(p, 1.1, Color(0.85, 0.60, 0.22))
	for xs in [-1, 1]:
		k.guard_post(Vector3(xs * 7.5, MID_Y, -37.5), -xs * PI * 0.5)

## Domaine de l'Est : le lieu le plus imposant de la ville.
func _east_estate() -> void:
	var y := MID_Y
	k.wall_line(Vector3(22, y, -14), Vector3(22, y, -36), 3.6)
	k.wall_line(Vector3(22, y, -44), Vector3(22, y, -72), 3.6)
	k.wall_line(Vector3(22, y, -72), Vector3(79, y, -72), 3.6)
	k.gateway(Vector3(22, y, -40), PI * 0.5, 6.5, 7.0)
	for z in [-34.0, -46.0]:
		k.guard_post(Vector3(17, y, z), -PI * 0.5)
	# Podium + grand pavillon à trois niveaux, toit doré.
	k.box(null, Vector3(50, y + 1.5, -54), Vector3(32, 3.0, 20), Kit.STONE)
	k.box(null, Vector3(50, y + 2.6, -43.95), Vector3(32, 0.5, 0.15), Kit.LACQUER, false)
	k.stairs(Vector3(50, y, -38.0), 0.0, 10.0, 6.0, 3.0)
	k.balustrade(Vector3(34.4, y + 3, -44.4), Vector3(43.8, y + 3, -44.4))
	k.balustrade(Vector3(56.2, y + 3, -44.4), Vector3(65.6, y + 3, -44.4))
	k.balustrade(Vector3(34.4, y + 3, -44.4), Vector3(34.4, y + 3, -63.6))
	k.balustrade(Vector3(65.6, y + 3, -44.4), Vector3(65.6, y + 3, -63.6))
	k.hall(Vector3(50, y + 3, -56), 0.0, 22, 12, 6.5, Kit.ROOF_GOLD, 3)
	for xs in [-1, 1]:
		k.box(null, Vector3(50 + xs * 6.8, y + 0.9, -36.0), Vector3(1.4, 1.8, 2.2), Kit.GOLD.darkened(0.2))   # lions
		k.banner(Vector3(50 + xs * 9.0, y + 9.5, -45.0), 0.0, 6.0, Kit.ROOF_GOLD)
		k.lantern_post(Vector3(50 + xs * 13.0, y, -35.5))
	# Étang et pavillon d'eau.
	k.pond(Vector3(32, y, -28), Vector2(13, 12))
	k.pavilion(Vector3(41, y, -28), PI * 0.5, 4.0, 4.0, 3.2, Kit.ROOF_RED)
	for p in [Vector3(26, y, -18), Vector3(26, y, -48)]:
		k.tree_round(p, 1.0, Color(0.88, 0.62, 0.22))
	# Terrain d'entraînement.
	k.box(null, Vector3(67, y + 0.03, -31), Vector3(18, 0.06, 18), Kit.SAND, false)
	for z in [-22.5, -39.5]:
		for x in range(59, 76, 3):
			k.cylinder(null, Vector3(x, y + 0.5, z), 0.08, 0.1, 1.0, Kit.WOOD, 6)
		k.box(null, Vector3(67, y + 0.85, z), Vector3(16, 0.1, 0.1), Kit.WOOD, false)
	for p in [Vector3(63, y, -28), Vector3(67, y, -28), Vector3(71, y, -28), Vector3(65, y, -34), Vector3(69, y, -34)]:
		k.dummy(p)
	k.weapon_rack(Vector3(75.5, y, -27), -PI * 0.5)
	k.weapon_rack(Vector3(75.5, y, -35), -PI * 0.5)
	k.guard_post(Vector3(60, y, -44.5), PI)
	# Terrasse à thé sur l'avancée du rebord, vue sur toute la ville basse.
	k.pavilion(Vector3(48, y, -8.5), 0.1, 6.0, 4.5, 3.2, Kit.ROOF_GOLD)
	k.box(null, Vector3(48, y + 0.8, -8.5), Vector3(1.6, 0.35, 1.0), Kit.WOOD)
	for o in [Vector3(-1.4, 0, 0), Vector3(1.4, 0, 0), Vector3(0, 0, -1.1)]:
		k.box(null, Vector3(48, y + 0.6, -8.5) + o, Vector3(0.7, 0.12, 0.7), Kit.LACQUER, false)
	k.cylinder(null, Vector3(48, y + 1.05, -8.5), 0.12, 0.15, 0.2, Kit.PLASTER, 8)

func _summit() -> void:
	var y := UP_Y
	k.hall(Vector3(0, y, -82), 0.0, 12, 8, 4.5, Kit.ROOF_RED, 1)
	for xs in [-1, 1]:
		k.pavilion(Vector3(xs * 14, y, -76), 0.0, 3.5, 3.5, 3.0, Kit.ROOF_TEAL)
		k.tree_tall(Vector3(xs * 9, y, -66), 1.0, Color(0.28, 0.45, 0.26))
		k.lantern_post(Vector3(xs * 5.5, y, -63))

# --- Zones (quêtes) -------------------------------------------------------------------

func _zones() -> void:
	_zone("ville_basse", Vector3(0, 0, 52), Vector3(204, 14, 144))
	_zone("porte_sud", Vector3(0, 0, GATE_Z - 6), Vector3(26, 10, 14))
	_zone("place_fontaine", FOUNTAIN, Vector3(30, 10, 30))
	_zone("grand_marche", Vector3(42, 0, 14), Vector3(56, 10, 32))
	_zone("quartier_nobles", Vector3(0, MID_Y, -62), Vector3(180, 10, 112))
	_zone("domaine_est", Vector3(50, MID_Y, -42), Vector3(58, 10, 62))
	_zone("grand_pavillon", Vector3(50, MID_Y + 3, -54), Vector3(32, 10, 20))
	_zone("etang_est", Vector3(34, MID_Y, -28), Vector3(20, 10, 16))
	_zone("terrain_entrainement", Vector3(67, MID_Y, -31), Vector3(18, 10, 18))
	_zone("terrasse_the", Vector3(48, MID_Y, -8), Vector3(22, 10, 12))
	_zone("pavillon_sommet", Vector3(0, UP_Y, -80), Vector3(54, 12, 42))
	_zone("auberge", Vector3(0, 0, 0.4), Vector3(17, 9, 13.6), inn_node)
	_zone("auberge_taverne", Vector3(0, 0.3, 0), Vector3(15, 3.9, 11), inn_node)
	_zone("auberge_chambres", Vector3(0, 4.6, 0), Vector3(15, 3.6, 11), inn_node)
	_zone("caserne", Vector3(0, 0, 0), Vector3(30, 8, 22), barracks_node)
	_zone("caserne_prison", Vector3(-8, 0.3, 4), Vector3(10.6, 2.8, 6.6), barracks_node)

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
