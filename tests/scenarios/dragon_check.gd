extends RefCounted
## Visite complète du Pavillon du Dragon (famille Long), à pied.

var t
func step(label: String, target: Vector3, zone := "", check_y := NAN, radius := 0.5) -> bool:
	var ok: bool = await t.walk_to(target, true, -1, radius)
	var s: Dictionary = t.state()
	if label == "":
		if not ok: t.check(false, "passage vers %s (bloqué en %s)" % [target, s.position])
		return ok
	t.check(ok, "%s (arrivé en %s)" % [label, s.position])
	if zone != "": t.check(s.zone == zone, "    zone = %s (attendu %s)" % [s.zone, zone])
	if not is_nan(check_y): t.check(absf(s.position[1] - check_y) < 0.7, "    hauteur %.2f (attendu ~%.1f)" % [s.position[1], check_y])
	return ok

func run(runner) -> void:
	t = runner
	await t.wait(30)
	var city = t.get_tree().current_scene.get_node("City")
	var pal: Node3D = city.dragon_hall
	var P: Dictionary = pal.get_meta("pts")
	var g := func(key: String) -> Vector3: return pal.to_global(P[key])
	t.player().global_position = Vector3(60, 10.5, -90)
	await t.wait(30)
	await step("franchi la porte du Pavillon du Dragon", Vector3(84, 0, -90), "pavillon_dragon", NAN, 1.0)
	await step("", Vector3(126, 0, -90), "", NAN, 1.0)
	await step("dans la grande cour", Vector3(150, 0, -88), "cour_honneur", NAN, 1.0)
	await step("", Vector3(150, 0, -96))
	await step("sur le podium", Vector3(150, 0, -109), "", 13.0)
	await step("", g.call("dehors"))
	await step("", g.call("porte"))
	await step("cour intérieure du palais", g.call("cour"), "palais_long_cour", 13.0)
	await step("salle de bal", g.call("salle_bal"), "palais_long_salle_bal", 13.0)
	await step("", g.call("esc1_approche"))
	await step("", g.call("esc1_bas"))
	await step("monté au 1er étage", g.call("esc1_haut"), "palais_long_trone", 20.3)
	await step("", g.call("conseil"))
	await step("devant le trône du patriarche", g.call("trone"), "palais_long_trone", 20.3)
	await step("", g.call("conseil_sud"))
	await step("", pal.to_global(Vector3(19.0, 7.3, -5.75)))
	await step("", g.call("esc2_approche"))
	await step("", g.call("esc2_bas"))
	await step("monté au dernier étage", g.call("esc2_haut"), "", 25.6)
	await step("", g.call("esc2_sortie"))
	await step("antichambre de garde", g.call("antichambre"))
	await step("dans la salle du trésor", g.call("tresor"), "palais_long_tresor", 25.6)
	await step("", g.call("antichambre"))
	await step("", g.call("sortie_guet"))
	await step("sur le chemin de guet", g.call("guet"), "palais_long_guet", 25.6)
	await step("guérite d'angle (vue tout autour)", g.call("guet_coin"), "palais_long_guet", 25.6)
	# Redescendre et sortir.
	for key in ["guet", "sortie_guet", "antichambre", "esc2_sortie", "esc2_haut", "esc2_bas", "esc2_approche"]:
		await step("", g.call(key))
	await step("", pal.to_global(Vector3(19.0, 7.3, -5.75)))
	await step("", g.call("conseil_sud"))
	await step("", g.call("conseil"))
	await step("", g.call("esc1_haut"))
	await step("redescendu à la salle de bal", g.call("esc1_bas"), "", 13.0)
	for key in ["esc1_approche", "salle_bal", "cour", "porte", "dehors"]:
		await step("", g.call(key))
	await step("", Vector3(150, 0, -96))
	# Pavillon de thé.
	var tea: Node3D = city.tea_house
	await step("", Vector3(160, 0, -70), "", NAN, 1.0)
	await step("", Vector3(160, 0, -26), "", NAN, 1.0)
	await step("", tea.to_global(tea.get_meta("entry")))
	await step("dans le pavillon de thé", tea.to_global(tea.get_meta("inside")), "terrasse_the", 11.0)
	await step("", tea.to_global(tea.get_meta("entry")))
	# Caserne des Long, entraînement, logements.
	await step("", Vector3(160, 0, -30), "", NAN, 1.0)
	await step("", Vector3(160, 0, -60), "", NAN, 1.0)
	await step("terrain d'entraînement", Vector3(196, 0, -88), "terrain_entrainement", NAN, 1.0)
	var bar: Node3D = city.long_barracks
	await step("", Vector3(186, 0, -104), "", NAN, 1.0)
	await step("", bar.to_global(Vector3(0, 0, 13)))
	await step("dans la caserne des Long", bar.to_global(Vector3(0, 0, 8.5)), "caserne_long")
	await step("", bar.to_global(Vector3(0, 0, 13)))
	await step("", Vector3(184, 0, -140), "", NAN, 1.0)
	await step("logements de la famille", Vector3(176, 0, -153), "logements_long", NAN, 1.0)
