extends RefCounted
## Grand parcours à pied (sans rendu : HEADLESS=1).
## Ville : porte -> Place de la Fontaine -> Auberge (taverne, escalier, chambre)
## -> Grand Marché -> Caserne (prison, cellule) -> Quartier des Nobles ->
## Domaine de l'Est (podium du grand pavillon, étang, entraînement, terrasse à thé)
## -> Pavillon du Sommet.
## Monde : porte sud -> pont -> lac (nage) -> traversée de la rivière à la nage
## -> belvédère sur la colline.
## Chaque étape : on doit l'atteindre (sinon "bloqué") et la zone doit être la bonne.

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
		t.check(absf(s.position[1] - check_y) < 0.6, "    hauteur %.2f (attendu ~%.1f)" % [s.position[1], check_y])
	return ok

func circle(center: Vector3, r: float, a0: float, a1: float) -> void:
	var n := int(absf(a1 - a0) / deg_to_rad(25.0)) + 1
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		if not await step("", center + Vector3(cos(a) * r, 0, sin(a) * r)):
			return

func run(runner) -> void:
	t = runner
	await t.wait(45)
	var root = t.get_tree().current_scene
	var city = root.get_node("City")
	var world = root.get_node("World")
	var inn: Node3D = city.inn_node
	var bar: Node3D = city.barracks_node
	var F: Vector3 = city.FOUNTAIN
	t.check(t.state().zone == "porte_sud", "départ à la Porte Sud (zone=%s)" % t.state().zone)

	# --- Rue principale et place
	for p in [Vector3(-2, 0, 104), Vector3(3, 0, 84), Vector3(-1, 0, 64), Vector3(0, 0, 46)]:
		await step("", p)
	await step("arrivée sur la Place de la Fontaine", F + Vector3(-3, 0, 11), "place_fontaine")
	await circle(F, 11.0, deg_to_rad(105), deg_to_rad(175))

	# --- Auberge : taverne, escalier, chambre
	await step("devant l'auberge", inn.to_global(Vector3(0, 0, 9.5)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(0, 0, 6.2)), "", NAN, 0.4)
	await step("dans la taverne", inn.to_global(Vector3(0, 0, 3.5)), "auberge_taverne", 0.3, 0.4)
	await step("", inn.to_global(Vector3(-6.6, 0, 1.6)), "", NAN, 0.4)
	await step("pied de l'escalier intérieur", inn.to_global(Vector3(-6.6, 0, -4.6)), "auberge_taverne", NAN, 0.4)
	await step("haut de l'escalier (étage)", inn.to_global(Vector3(4.6, 0, -4.6)), "auberge_chambres", 4.6, 0.4)
	await step("", inn.to_global(Vector3(5.2, 0, -2.6)), "", NAN, 0.4)
	await step("dans une chambre", inn.to_global(Vector3(5.2, 0, 1.5)), "auberge_chambres", 4.6, 0.4)
	await step("", inn.to_global(Vector3(5.2, 0, -2.6)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(4.6, 0, -4.6)), "", NAN, 0.4)
	await step("redescendu", inn.to_global(Vector3(-6.6, 0, -4.6)), "auberge_taverne", 0.3, 0.4)
	await step("", inn.to_global(Vector3(-6.6, 0, 1.6)), "", NAN, 0.4)
	await step("", inn.to_global(Vector3(0, 0, 3.5)), "", NAN, 0.4)
	await step("sorti de l'auberge", inn.to_global(Vector3(0, 0, 9.5)), "", NAN, 0.4)

	# --- Marché (par le nord de la place)
	await step("", F + Vector3(-11, 0, -1))
	await circle(F, 11.0, deg_to_rad(185), deg_to_rad(345))
	for p in [Vector3(13, 0, 26), Vector3(24, 0, 20), Vector3(36, 0, 22)]:
		await step("", p)
	await step("au cœur du Grand Marché", Vector3(48, 0, 14), "grand_marche")

	# --- Caserne et prison
	for p in [Vector3(36, 0, 22), Vector3(24, 0, 20), Vector3(24, 0, 27), Vector3(22, 0, 36), Vector3(16, 0, 46), Vector3(3, 0, 52), Vector3(-1, 0, 64), Vector3(3, 0, 84), Vector3(2, 0, 90), Vector3(16, 0, 89)]:
		await step("", p)
	await step("portail de la caserne", bar.to_global(Vector3(0, 0, 13)), "", NAN, 0.4)
	await step("dans la cour de la caserne", bar.to_global(Vector3(0, 0, 8.5)), "caserne", NAN, 0.4)
	await step("", bar.to_global(Vector3(-4.6, 0, 8.8)), "", NAN, 0.4)
	await step("couloir de la prison", bar.to_global(Vector3(-4.6, 0, 6.2)), "caserne_prison", NAN, 0.4)
	await step("dans la cellule ouverte", bar.to_global(Vector3(-4.6, 0, 2.6)), "caserne_prison", NAN, 0.4)
	await step("", bar.to_global(Vector3(-4.6, 0, 6.2)), "", NAN, 0.4)
	await step("", bar.to_global(Vector3(-4.6, 0, 8.8)), "", NAN, 0.4)
	await step("", bar.to_global(Vector3(0, 0, 8.5)), "", NAN, 0.4)
	await step("ressorti de la caserne", bar.to_global(Vector3(0, 0, 13)), "", NAN, 0.4)

	# --- Vers le Quartier des Nobles
	for p in [Vector3(16, 0, 89), Vector3(2, 0, 90), Vector3(3, 0, 84), Vector3(-1, 0, 64), Vector3(0, 0, 46)]:
		await step("", p)
	await circle(F, 11.0, deg_to_rad(95), deg_to_rad(-90))
	for p in [Vector3(0, 0, 15), Vector3(-3, 0, 8), Vector3(0, 0, 0)]:
		await step("", p)
	await step("monté au Quartier des Nobles", Vector3(0, 0, -21), "quartier_nobles", 7.0)

	# --- Domaine de l'Est
	for p in [Vector3(2, 0, -29), Vector3(12, 0, -38), Vector3(17, 0, -40)]:
		await step("", p)
	await step("entrée du Domaine de l'Est", Vector3(27, 0, -40.5), "domaine_est")
	await step("", Vector3(36, 0, -38))
	await step("", Vector3(46, 0, -32))
	await step("", Vector3(50, 0, -31), "", NAN, 0.4)
	await step("sur le podium du Grand Pavillon", Vector3(50, 0, -46), "grand_pavillon", 10.0, 0.6)
	await step("", Vector3(50, 0, -31))
	await step("", Vector3(46, 0, -32))
	await step("", Vector3(36, 0, -38))
	await step("au bord de l'étang", Vector3(30, 0, -35.5), "etang_est")
	await step("terrain d'entraînement", Vector3(59.5, 0, -31), "terrain_entrainement")
	await step("", Vector3(56, 0, -18))
	await step("à la terrasse à thé", Vector3(50, 0, -11), "terrasse_the")
	for p in [Vector3(56, 0, -18), Vector3(46, 0, -32), Vector3(36, 0, -38), Vector3(27, 0, -40.5), Vector3(17, 0, -40), Vector3(12, 0, -33), Vector3(2, 0, -31), Vector3(0, 0, -39.5)]:
		await step("", p)
	await step("monté au Pavillon du Sommet", Vector3(0, 0, -64), "pavillon_sommet", 15.0)

	# --- Sortie de la ville
	for p in [Vector3(0, 0, -39.5), Vector3(-2, 0, -30), Vector3(0, 0, -19), Vector3(0, 0, -1), Vector3(-3, 0, 8), Vector3(0, 0, 16)]:
		await step("", p)
	await circle(F, 11.0, deg_to_rad(-90), deg_to_rad(-270))
	for p in [Vector3(0, 0, 46), Vector3(-1, 0, 64), Vector3(3, 0, 84), Vector3(-2, 0, 104)]:
		await step("", p)
	await step("franchi la Porte Sud", Vector3(0, 0, 135))
	var bc: Vector3 = world.get_meta("bridge_center")
	await step("", world.get_meta("bridge_north"))
	await step("sur le pont", bc)
	await step("traversé le pont", world.get_meta("bridge_south"))

	# --- Lac : nage
	var lc: Vector2 = world.LAKE_C
	await step("", Vector3(-110, 0, 265))
	await step("", Vector3(lc.x + 70, 0, lc.y - 15))
	await step("nage dans le lac", Vector3(lc.x + 30, 0, lc.y), "lac")
	t.check(t.state().swimming, "    le personnage nage (ne coule pas)")
	t.check(t.state().position[1] > world.lake_level - 1.6, "    flotte à la surface (y=%.2f, surface=%.2f)" % [t.state().position[1], world.lake_level])
	await step("ressorti du lac", Vector3(-100, 0, 268))
	t.check(not t.state().swimming, "    marche de nouveau sur la rive")

	# --- Traversée de la rivière à la nage (aller-retour) puis colline
	var shrine: Vector3 = world.get_meta("hill_shrine")
	var best := 0
	for i in world.river_pts.size():
		if world.river_pts[i].distance_to(Vector2(110, 140)) < world.river_pts[best].distance_to(Vector2(110, 140)):
			best = i
	var rp: Vector2 = world.river_pts[best]
	var tan: Vector2 = (world.river_pts[best + 1] - world.river_pts[best - 1]).normalized()
	var nrm := Vector2(-tan.y, tan.x)
	if nrm.dot(Vector2(60, 250) - rp) < 0:
		nrm = -nrm
	var bank_a := rp + nrm * 24.0
	var bank_b := rp - nrm * 24.0
	await step("", Vector3(60, 0, 250))
	await step("berge de la rivière", Vector3(bank_a.x, 0, bank_a.y))
	t.player().has_swum = false
	await step("traversé la rivière à la nage", Vector3(bank_b.x, 0, bank_b.y))
	t.check(t.player().has_swum, "    a nagé pendant la traversée")
	t.check(not t.state().swimming, "    ressorti sur l'autre berge")
	await step("retraversé la rivière", Vector3(bank_a.x, 0, bank_a.y))
	await step("", Vector3(200, 0, 150))
	await step("au belvédère sur la colline", shrine + Vector3(-6, 0, -6))
	t.check(t.state().position[1] > 30.0, "    en hauteur sur la colline (y=%.1f)" % t.state().position[1])

	t.check(min_y > -6.0, "jamais tombé sous le monde (y min = %.1f)" % min_y)
	var visited: Dictionary = t.player().visited_zones
	for id in city.ZONES:
		t.check(visited.has(id), "zone visitée : %s" % city.ZONES[id])
