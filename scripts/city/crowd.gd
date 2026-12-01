extends Node3D
## Foule de PNJ (maquette) : silhouettes simples qui donnent vie à la ville.
##   - passants : marchent le long des rues (et franchissent les ponts du canal),
##   - promeneurs autour de la fontaine,
##   - marchands à leurs étals, gardes aux postes, artisans dans les boutiques,
##   - nobles dans les allées de la partie haute.
## Pour l'instant les PNJ n'ont pas de collision (le joueur les traverse) ;
## ils seront remplacés par de vrais personnages animés avec leurs routines.

const L := preload("res://scripts/world/layout.gd")

@export var walkers := 260
@export var nobles := 50
@export var strollers := 30

var city
var _agents: Array = []   # {node, path, width, s, dir, off, speed, y, kind}
var _time := 0.0
var _meshes := {}
var _mats := {}
var rng := RandomNumberGenerator.new()

const ROBES := [Color(0.55, 0.42, 0.30), Color(0.40, 0.44, 0.50), Color(0.62, 0.58, 0.50), Color(0.35, 0.40, 0.32),
	Color(0.58, 0.30, 0.24), Color(0.30, 0.32, 0.42), Color(0.70, 0.66, 0.58)]
const NOBLE_ROBES := [Color(0.85, 0.80, 0.70), Color(0.55, 0.18, 0.20), Color(0.25, 0.35, 0.55), Color(0.50, 0.30, 0.55), Color(0.86, 0.70, 0.35)]

func setup(c) -> void:
	city = c
	rng.seed = 77
	var streets: Array = city._streets
	var lengths := []
	var total := 0.0
	for s in streets:
		var len := _length(s[0])
		lengths.append(len)
		total += len
	# Passants : répartis selon la longueur des rues.
	for i in walkers:
		var pick := rng.randf() * total
		var si := 0
		while si < lengths.size() - 1 and pick > lengths[si]:
			pick -= lengths[si]
			si += 1
		var w: float = streets[si][1]
		_add_agent(streets[si][0], w, "passant", L.LOWER_Y, ROBES)
	var lanes := []
	for lane in L.UPPER_LANES:
		lanes.append([L.smooth(lane[0]), lane[1]])
	for i in nobles:
		var lane: Array = lanes[rng.randi() % lanes.size()]
		_add_agent(lane[0], lane[1], "noble", L.UPPER_Y + 0.03, NOBLE_ROBES)
	# Promeneurs autour de la fontaine (cercle).
	for i in strollers:
		var ring := PackedVector2Array()
		var r := rng.randf_range(10.0, 20.0)
		for a in 33:
			var ang := TAU * a / 32.0
			ring.append(Vector2(L.FOUNTAIN.x, L.FOUNTAIN.z) + Vector2(cos(ang), sin(ang)) * r)
		_add_agent(ring, 1.5, "promeneur", L.LOWER_Y, ROBES, true)
	# PNJ immobiles : marchands, gardes, artisans.
	for p in city.stalls:
		_static_npc(p, _face_from(p), "marchand", ROBES)
	for gp in get_tree().get_nodes_in_group("guard_posts"):
		var g: Node3D = gp
		var pos := g.to_global(Vector3(0, 0.25, 2.4))
		_static_npc(pos, g.global_rotation.y, "garde", [Color(0.45, 0.12, 0.10)])
	for dict in [city.shops, city.shops2]:
		for key in dict:
			var shop: Node3D = dict[key]
			_static_npc(shop.to_global(Vector3(0, 0.3, -3.6)), shop.global_rotation.y, "artisan_" + str(shop.get_meta("kind")), ROBES)
	for inn in [city.inn_node, city.inn2_node]:
		_static_npc(inn.to_global(Vector3(5.6, 0.3, -0.5)), inn.global_rotation.y - PI * 0.5, "aubergiste", ROBES)

func _cumulative(pts: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for i in pts.size() - 1:
		out.append(out[i] + pts[i].distance_to(pts[i + 1]))
	return out

func _length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	return l

func _face_from(p: Vector3) -> float:
	var q: Vector2 = city._nearest_street_point(Vector2(p.x, p.z))
	var f := (q - Vector2(p.x, p.z)).normalized()
	return atan2(f.x, f.y)

func _body(colors: Array, kind: String) -> Node3D:
	var n := Node3D.new()
	var robe: Color = colors[rng.randi() % colors.size()]
	var h := rng.randf_range(0.92, 1.06)
	_part(n, "robe", Vector3(0, 0.62 * h, 0), robe)
	_part(n, "torso", Vector3(0, 1.25 * h, 0), robe.darkened(0.1))
	_part(n, "head", Vector3(0, 1.68 * h, 0), Color(0.93, 0.76, 0.62))
	_part(n, "hair", Vector3(0, 1.78 * h, 0.04), Color(0.12, 0.10, 0.10))
	if kind == "garde":
		_part(n, "hat", Vector3(0, 1.95, 0), Color(0.25, 0.25, 0.28))
		_part(n, "spear", Vector3(0.35, 1.2, 0), Color(0.42, 0.30, 0.18))
	elif kind == "passant" and rng.randf() < 0.3:
		_part(n, "straw", Vector3(0, 1.92 * h, 0), Color(0.80, 0.68, 0.40))
	n.name = kind
	add_child(n)
	return n

func _part(parent: Node3D, shape: String, pos: Vector3, color: Color) -> void:
	if not _meshes.has(shape):
		var m: Mesh
		match shape:
			"robe":
				m = CylinderMesh.new(); m.top_radius = 0.26; m.bottom_radius = 0.38; m.height = 1.2; m.radial_segments = 8
			"torso":
				m = CylinderMesh.new(); m.top_radius = 0.24; m.bottom_radius = 0.26; m.height = 0.5; m.radial_segments = 8
			"head":
				m = SphereMesh.new(); m.radius = 0.2; m.height = 0.42; m.radial_segments = 8; m.rings = 5
			"hair":
				m = SphereMesh.new(); m.radius = 0.21; m.height = 0.3; m.radial_segments = 8; m.rings = 4
			"hat":
				m = CylinderMesh.new(); m.top_radius = 0.12; m.bottom_radius = 0.3; m.height = 0.25; m.radial_segments = 8
			"straw":
				m = CylinderMesh.new(); m.top_radius = 0.02; m.bottom_radius = 0.45; m.height = 0.22; m.radial_segments = 10
			"spear":
				m = CylinderMesh.new(); m.top_radius = 0.025; m.bottom_radius = 0.025; m.height = 2.4; m.radial_segments = 4
		_meshes[shape] = m
	var key := color.to_html()
	if not _mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.95
		_mats[key] = mat
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[shape]
	mi.material_override = _mats[key]
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _add_agent(path: PackedVector2Array, width: float, kind: String, y: float, colors: Array, loop := false) -> void:
	var n := _body(colors, kind)
	var a := {
		"node": n, "path": path, "s": rng.randf() * _length(path), "dir": 1.0 if rng.randf() < 0.5 else -1.0,
		"off": rng.randf_range(-maxf(width * 0.5 - 0.8, 0.0), maxf(width * 0.5 - 0.8, 0.0)),
		"speed": rng.randf_range(1.0, 1.6) * (0.8 if kind == "noble" else 1.0), "y": y, "kind": kind,
		"len": _length(path), "loop": loop, "phase": rng.randf() * TAU, "cum": _cumulative(path), "seg": 0,
	}
	_agents.append(a)
	_place(a)

func _static_npc(pos: Vector3, rot: float, kind: String, colors: Array) -> void:
	var n := _body(colors, kind)
	n.position = pos
	n.rotation.y = rot
	n.add_to_group("npc_static")

func _process(delta: float) -> void:
	_time += delta
	for a in _agents:
		a.s += a.speed * a.dir * delta
		if a.loop:
			a.s = fposmod(a.s, a.len)
		elif a.s > a.len:
			a.s = a.len
			a.dir = -1.0
		elif a.s < 0.0:
			a.s = 0.0
			a.dir = 1.0
		_place(a)

## Position sur la polyligne à l'abscisse s, décalée latéralement, hauteur des ponts.
func _place(a: Dictionary) -> void:
	var pts: PackedVector2Array = a.path
	var cum: PackedFloat32Array = a.cum
	var i: int = a.get("seg", 0)
	# Avance/recule l'indice de segment (incrémental : pas de reparcours complet).
	while i < pts.size() - 2 and a.s > cum[i + 1]:
		i += 1
	while i > 0 and a.s < cum[i]:
		i -= 1
	a.seg = i
	var s: float = a.s - cum[i]
	var seg := pts[i + 1] - pts[i]
	var t := seg.normalized()
	var p: Vector2 = pts[i] + t * minf(s, seg.length()) + Vector2(-t.y, t.x) * a.off
	var y: float = a.y
	if a.kind != "noble":
		y += _bridge_height(p)
	var n: Node3D = a.node
	n.position = Vector3(p.x, y + absf(sin(_time * 7.0 + a.phase)) * 0.04, p.y)
	var f: Vector2 = t * float(a.dir)
	n.rotation.y = atan2(f.x, f.y)

func _bridge_height(p: Vector2) -> float:
	for br in city.bridges:
		var c: Vector2 = br[0]
		var d: Vector2 = br[1]
		var rel := p - c
		var along := absf(rel.dot(d))
		var across := absf(rel.dot(Vector2(-d.y, d.x)))
		if across < br[4] * 0.5 + 0.6 and along < br[2]:
			var deck_half: float = br[2] - 6.0
			return br[3] if along <= deck_half else br[3] * (br[2] - along) / 6.0
	return 0.0

## Positions des passants (pour les tests).
func walker_positions() -> Array:
	var out := []
	for a in _agents:
		out.append([a.kind, Vector2(a.node.position.x, a.node.position.z), a.node.position.y])
	return out
