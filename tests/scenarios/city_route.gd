extends RefCounted
## Grand parcours à pied de Windgaze et de ses abords (sans rendu : HEADLESS=1).
## Chaque étape doit être atteinte (sinon "bloqué") avec la bonne zone détectée.

const L := preload("res://scripts/world/layout.gd")
var t
var min_y := 1e9

func step(label: String, target: Vector3, zone := "", check_y := NAN, radius := 1.2) -> bool:
	var ok: bool = await t.walk_to(target, true, -1, radius)
	var s: Dictionary = t.state()
	min_y = minf(min_y, s.position[1])
	if label == "":
		if not ok:
			t.check(false, "passage vers %s (bloqué en %s)" % [target, s.position])
		return ok
	t.check(ok, "%s (arrivé en %s)" % [label, s.position])
	if zone != "":
		t.check(s.zone == zone, "    zone = %s (attendu %s)" % [s.zone, zone])
	if not is_nan(check_y):
		t.check(absf(s.position[1] - check_y) < 0.7, "    hauteur %.2f (attendu ~%.1f)" % [s.position[1], check_y])
	return ok

func path(points: Array) -> void:
	for p in points:
		await step("", Vector3(p.x, 0, p.y))

## Suit la rue n°si (sa courbe réelle) du point le plus proche de a jusqu'à b.
func street(si: int, a: Vector2, b: Vector2) -> void:
	var pts: PackedVector2Array = t.get_tree().current_scene.get_node("City")._streets[si][0]
	var ia := 0
	var ib := 0
	for i in pts.size():
		if pts[i].distance_to(a) < pts[ia].distance_to(a): ia = i
		if pts[i].distance_to(b) < pts[ib].distance_to(b): ib = i
	var stp := 2 if ib >= ia else -2
	var i := ia
	while (stp > 0 and i < ib) or (stp < 0 and i > ib):
		await step("", Vector3(pts[i].x, 0, pts[i].y))
		i += stp
	await step("", Vector3(pts[ib].x, 0, pts[ib].y))

func circle(r: float, a0: float, a1: float) -> void:
	var F: Vector3 = L.FOUNTAIN
	var n := int(absf(a1 - a0) / deg_to_rad(20.0)) + 1
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		await step("", F + Vector3(cos(a) * r, 0, sin(a) * r))

## Entre dans un bâtiment par sa porte (repères locaux) puis ressort.
func visit(b: Node3D, label: String, zone: String, inside := Vector3(0, 0, 2.0)) -> void:
	await step("", b.to_global(Vector3(0, 0, 9.0)), "", NAN, 0.5)
	await step("", b.to_global(Vector3(0, 0, 6.0)), "", NAN, 0.4)
	await step(label, b.to_global(inside), zone, 0.3, 0.4)
	await step("", b.to_global(Vector3(0, 0, 6.0)), "", NAN, 0.4)
	await step("", b.to_global(Vector3(0, 0, 9.0)), "", NAN, 0.5)

func run(runner) -> void:
	t = runner
	await t.wait(45)
	var root = t.get_tree().current_scene
	var city = root.get_node("City")
	var world = root.get_node("World")
	t.check(t.state().zone == "porte_sud", "départ à la Porte Sud (zone=%s)" % t.state().zone)

	# --- Avenue, pont du canal, place
	await step("", Vector3(0, 0, 200))
	await step("pont rouge sur le canal (avenue)", Vector3(0, 0, 165))
	await step("avenue du marché", Vector3(0, 0, 112), "avenue_marche")
	await step("", Vector3(0, 0, 70))
	await step("Place de la Fontaine", Vector3(0, 0, 54), "place_fontaine")

	# --- Boutiques autour de la place (chacune entre deux rues rayonnantes)
	var order := [["commerce", deg_to_rad(-22.5), "commerce_general"], ["taverne", deg_to_rad(247.5), "taverne"],
		["alchimiste", deg_to_rad(202.5), "alchimiste"], ["soigneur", deg_to_rad(157.5), "soigneur"]]
	var cur := deg_to_rad(90.0)
	for o in order:
		var target: float = o[1]
		while target > cur + PI: target -= TAU
		while target < cur - PI: target += TAU
		await circle(14.0, cur, target)
		cur = target
		await visit(city.shops[o[0]], "dans la boutique : %s" % o[0], o[2])
		await step("", L.FOUNTAIN + Vector3(cos(cur) * 14.0, 0, sin(cur) * 14.0))
	# Auberge (taverne + étage)
	var target2 := deg_to_rad(22.5)
	while target2 < cur - PI: target2 += TAU
	while target2 > cur + PI: target2 -= TAU
	await circle(14.0, cur, target2)
	cur = target2
	var inn: Node3D = city.inn_node
	await step("", inn.to_global(Vector3(0, 0, 9.5)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(0, 0, 6.2)), "", NAN, 0.4)
	await step("salle de l'auberge", inn.to_global(Vector3(0, 0, 3.5)), "auberge_taverne", 0.3, 0.4)
	await step("", inn.to_global(Vector3(-6.6, 0, 1.6)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(-6.6, 0, -4.6)), "", NAN, 0.4)
	await step("étage de l'auberge", inn.to_global(Vector3(4.6, 0, -4.6)), "auberge_chambres", 4.6, 0.4)
	await step("", inn.to_global(Vector3(5.2, 0, -2.6)), "", NAN, 0.4)
	await step("dans une chambre", inn.to_global(Vector3(5.2, 0, 1.5)), "auberge_chambres", 4.6, 0.4)
	await step("", inn.to_global(Vector3(5.2, 0, -2.6)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(4.6, 0, -4.6)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(-6.6, 0, -4.6)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(-6.6, 0, 1.6)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(0, 0, 3.5)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(0, 0, 9.5)), "", NAN, 0.4)

	# --- Ouest : artisans, forge, moulin, potagers
	await circle(14.0, cur, deg_to_rad(180.0))
	await street(3, Vector2(-28, 40), Vector2(-170, 44))
	t.check(t.player().visited_zones.has("canal") == false, "    pas tombé dans le canal en traversant le pont")
	await step("quartier des artisans", Vector3(-170, 0, 44), "quartier_artisans")
	await street(3, Vector2(-170, 44), Vector2(-150, 41))
	await visit(city.shops["forge"], "chez le forgeron", "forgeron")
	await street(3, Vector2(-150, 41), Vector2(-205, 42))
	await step("potagers des cultivateurs", Vector3(-205, 0, 42), "champs_ville")
	var mill: Vector3 = city.get_meta("mill")
	var mp: Vector2 = city._nearest_street_point(Vector2(mill.x, mill.z))
	t.log_line("    moulin en %s, rue la plus proche en %s" % [mill, mp])
	await street(3, Vector2(-205, 42), Vector2(-28, 40))
	t.check(t.player().visited_zones.has("moulin"), "    passé près du moulin à eau")

	# --- Tomber dans le canal et s'en sortir (se hisser sur le quai)
	var cpts: PackedVector2Array = city._canal
	var ci := 0
	for i in cpts.size():
		if cpts[i].distance_to(Vector2(-60, 152)) < cpts[ci].distance_to(Vector2(-60, 152)): ci = i
	var ct: Vector2 = (cpts[ci + 1] - cpts[ci - 1]).normalized()
	var cn := Vector2(-ct.y, ct.x)
	t.player().global_position = Vector3(cpts[ci].x, 0.5, cpts[ci].y)
	await t.wait(60)
	t.check(t.state().swimming, "tombé dans le canal : nage")
	var out: Vector2 = cpts[ci] + cn * (L.CANAL_HW + 4.0)
	await step("ressorti du canal en se hissant sur le quai", Vector3(out.x, 0, out.y))
	t.check(t.state().position[1] > -0.2 and not t.state().swimming, "    debout sur le quai (y=%.2f)" % t.state().position[1])
	t.player().global_position = Vector3(0, 0.5, 70)
	await t.wait(30)

	# --- Est : caserne et prison
	await circle(14.0, deg_to_rad(180.0), deg_to_rad(90.0))
	await street(0, Vector2(0, 70), Vector2(0, 118))
	await street(9, Vector2(0, 118), Vector2(170, 100))
	await street(15, Vector2(170, 100), Vector2(162, 136))
	var bar: Node3D = city.barracks_node
	await step("portail de la caserne", bar.to_global(Vector3(0, 0, 13)), "", NAN, 0.5)
	await step("cour de la caserne", bar.to_global(Vector3(0, 0, 8.5)), "caserne", NAN, 0.5)
	await step("", bar.to_global(Vector3(-4.6, 0, 8.8)), "", NAN, 0.4)
	await step("prison", bar.to_global(Vector3(-4.6, 0, 6.2)), "caserne_prison", NAN, 0.4)
	await step("dans la cellule", bar.to_global(Vector3(-4.6, 0, 2.6)), "caserne_prison", NAN, 0.4)
	for p in [Vector3(-4.6, 0, 6.2), Vector3(-4.6, 0, 8.8), Vector3(0, 0, 8.5), Vector3(0, 0, 13)]:
		await step("", bar.to_global(p), "", NAN, 0.5)
	await street(15, Vector2(162, 136), Vector2(170, 100))
	await street(9, Vector2(170, 100), Vector2(0, 118))
	await street(0, Vector2(0, 118), Vector2(0, 70))
	await circle(14.0, deg_to_rad(90.0), deg_to_rad(-90.0))

	# --- Partie haute : nobles, belvédère, Pavillon du Dragon
	await path([Vector2(0, 12), Vector2(0, -12), Vector2(0, -28)])
	await step("monté au Quartier des Nobles", Vector3(0, 0, -58), "quartier_nobles", 10.0)
	await path([Vector2(-10, -62), Vector2(-60, -60)])
	await step("", Vector3(-90, 0, -56))
	await step("au belvédère (vue sur la ville)", Vector3(-90, 0, -49), "belvedere", NAN, 0.6)
	await path([Vector2(-90, -56), Vector2(-60, -60), Vector2(-10, -62), Vector2(0, -84), Vector2(40, -86), Vector2(60, -90)])
	await step("porte du Pavillon du Dragon", Vector3(84, 0, -90), "pavillon_dragon")
	await step("", Vector3(150, 0, -92))
	await step("sur le podium du palais des Long", Vector3(150, 0, -109), "", 13.0, 0.6)
	await step("", Vector3(150, 0, -92))
	await step("", Vector3(120, 0, -92))
	await step("", Vector3(100, 0, -100))
	await step("au bord de l'étang du Dragon", Vector3(100, 0, -113), "etang_dragon")
	await path([Vector2(86, -113), Vector2(86, -147), Vector2(100, -147)])
	await step("dans la cour des Luo", Vector3(100, 0, -153), "cour_luo", NAN, 0.5)
	await path([Vector2(100, -147), Vector2(86, -147), Vector2(86, -113), Vector2(100, -100), Vector2(150, -90)])
	await step("terrain d'entraînement", Vector3(198, 0, -90), "terrain_entrainement")
	await step("", Vector3(186, 0, -60))
	await step("", Vector3(160, 0, -40))
	await step("", Vector3(160, 0, -26))
	var tea: Node3D = city.tea_house
	await step("", tea.to_global(tea.get_meta("entry")), "", NAN, 0.5)
	await step("pavillon de thé", tea.to_global(tea.get_meta("inside")), "terrasse_the", NAN, 0.5)
	await step("", tea.to_global(tea.get_meta("entry")), "", NAN, 0.5)
	await step("", Vector3(160, 0, -26))
	await step("", Vector3(160, 0, -40))
	await path([Vector2(186, -60), Vector2(150, -90), Vector2(84, -90), Vector2(60, -90), Vector2(40, -86), Vector2(0, -84), Vector2(0, -136)])

	# --- Sommet : domaine des Cai
	await step("", Vector3(0, 0, -168))
	await step("dans le domaine des Cai", Vector3(0, 0, -190), "domaine_cai", 24.0)

	# --- Sortie, quais, rivière
	await path([Vector2(0, -168), Vector2(0, -136), Vector2(0, -84), Vector2(0, -56), Vector2(0, -28), Vector2(0, -12), Vector2(0, 12)])
	await circle(14.0, deg_to_rad(-90.0), deg_to_rad(-270.0))
	await street(0, Vector2(0, 70), Vector2(0, 200))
	await street(8, Vector2(0, 200), Vector2(-120, 188))
	await visit(city.inn2_node, "dans l'auberge des remparts", "auberge_sud", Vector3(0, 0, 3.5))
	await street(8, Vector2(-120, 188), Vector2(0, 200))
	await street(0, Vector2(0, 200), Vector2(0, 230))
	await step("hors les murs", Vector3(0, 0, 262))
	await path([Vector2(0, 280), Vector2(150, 262), Vector2(L.DOCKS.x - 30.0, L.DOCKS.y + 40.0)])
	var land: Vector3 = world.get_meta("docks_land")
	var dock: Vector3 = world.get_meta("docks")
	await step("", land)
	await step("sur les quais", dock, "quais")
	var best := 0
	for i in world.river_pts.size():
		if world.river_pts[i].distance_to(L.DOCKS) < world.river_pts[best].distance_to(L.DOCKS):
			best = i
	var rp: Vector2 = world.river_pts[best]
	var tan: Vector2 = (world.river_pts[best + 1] - world.river_pts[best - 1]).normalized()
	var to_bank := (Vector2(land.x, land.z) - rp).normalized()
	t.player().has_swum = false
	await step("plongé dans la rivière", Vector3(rp.x, 0, rp.y), "riviere")
	await t.wait(60)   # laisse le temps de tomber du ponton dans l'eau
	t.check(t.player().has_swum, "    nage dans la rivière")
	var bank: Vector2 = rp + tan * 30.0 + to_bank * (world.RIVER_HW + 16.0)
	await step("remonté sur la berge", Vector3(bank.x, 0, bank.y))
	t.check(not t.state().swimming, "    marche sur la berge")

	# --- Pont, lac, champs, cascade
	await path([Vector2(L.DOCKS.x - 30.0, L.DOCKS.y + 40.0), Vector2(150, 262), Vector2(0, 280)])
	var bn: Vector3 = world.get_meta("bridge_north")
	await step("", bn)
	await step("sur le pont de la rivière", world.get_meta("bridge_center"))
	var bs: Vector3 = world.get_meta("bridge_south")
	await step("", bs)
	var lc: Vector2 = world.LAKE_C
	await path([Vector2(bs.x - 40.0, bs.z + 30.0), Vector2(-200, 410), lc + Vector2(70, -30)])
	await step("nage dans le lac", Vector3(lc.x + 30, 0, lc.y), "lac")
	t.check(t.state().swimming, "    flotte dans le lac")
	await step("ressorti du lac", Vector3(lc.x + 90, 0, lc.y - 40))
	await path([Vector2(-200, 410), Vector2(bs.x - 40.0, bs.z + 30.0), Vector2(bs.x, bs.z)])
	await step("", bn)
	await step("", Vector3(-60, 0, 262))
	await step("dans les champs", world.get_meta("fields"), "champs")
	await path([Vector2(-250, 200), Vector2(-275, 60)])
	var pool: Vector3 = world.get_meta("pool")
	await step("", pool + Vector3(20, 0, 26))
	await step("nage au pied de la cascade", pool, "bassin_cascade")
	t.check(t.state().swimming, "    nage dans le bassin")

	t.check(min_y > -8.0, "jamais tombé sous le monde (y min = %.1f)" % min_y)
	var visited: Dictionary = t.player().visited_zones
	var missing := []
	for id in city.ZONES:
		var other_test: bool = city.shops2.has(id) or id.begins_with("palais_long") or id in ["pavillon_dragon_salle", "caserne_long", "logements_long", "cour_honneur"]
		if not visited.has(id) and not other_test:   # couverts par shops_check / dragon_check
			missing.append(id)
	t.check(missing.is_empty(), "toutes les zones visitées (manquantes : %s)" % [missing])
