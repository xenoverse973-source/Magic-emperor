extends RefCounted
## Météo : pluie régionale, humidité du sol et flaques, vêtements mouillés, vent
## dans les vêtements, abris, lumière, éclairs, lanternes, vue au-dessus des nuages.
## HEADLESS=1 tools/run_test.sh weather_check
const Weather := preload("res://scripts/world/weather.gd")

func run(t) -> void:
	await t.wait(20)
	var world = t.get_tree().current_scene.get_node("World")
	var w = Weather.current
	t.check(w != null, "système météo actif")
	t.log_line("surfaces abritées (intérieurs) : %d   lanternes : %d" % [w.get_meta("sheltered_meshes", 0), w._lantern_pos.size()])
	t.check(w.get_meta("sheltered_meshes", 0) > 50, "les intérieurs sont à l'abri de la pluie")
	var player = t.player()
	var ch = player.character
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	# --- Beau temps.
	w.set_preset("clair", p2)
	await t.wait(200)
	t.check(w.rain_at(p2) == 0.0 and w.overcast < 0.05, "beau temps : pas de pluie, ciel dégagé")
	var sun_clear: float = world.sun.light_energy
	# --- Vent dans les vêtements : écart des ressorts sans / avec vent.
	w.wind_base = 0.0
	await t.wait(120)
	var calm := _spring_amount(ch)
	w.set_preset("venteux", p2)
	await t.wait(120)
	var windy := _spring_amount(ch)
	t.log_line("vêtements : écart moyen %.3f sans vent, %.3f par vent fort (%.1f m/s)" % [calm, windy, w.wind.length()])
	t.check(windy > calm + 0.15, "le vent fait bouger vêtements et cheveux")
	# --- Averse sur le joueur.
	w.set_preset("averse", p2)
	await t.wait(600)
	t.check(w.rain_at(p2) > 0.6, "il pleut sur le joueur (%.2f)" % w.rain_at(p2))
	t.check(w.local_rain > 0.5, "pluie autour de la caméra (%.2f)" % w.local_rain)
	t.log_line("lumière : soleil %.2f -> %.2f, couverture %.2f, obscurité %.2f" % [sun_clear, world.sun.light_energy, w.overcast, w.darkness])
	t.check(world.sun.light_energy < sun_clear * 0.6, "le soleil faiblit sous les nuages")
	t.check(ch.wetness > 0.3, "les vêtements se mouillent (%.2f)" % ch.wetness)
	# Régional : rien à 3 km.
	var far := p2 + Vector2(-2000, 600)
	t.check(w.rain_at(far) == 0.0, "la pluie est régionale (rien à 2 km)")
	# Sol : humidité vite, flaques seulement après une forte pluie qui dure.
	w.simulate(20.0)
	var wet20: float = w.wetness_at(p2)
	var pud20: float = w.puddles_at(p2)
	w.simulate(240.0)
	var pud260: float = w.puddles_at(p2)
	t.log_line("sol : humidité %.2f après 20 s ; flaques %.2f après 20 s, %.2f après 4 min" % [wet20, pud20, pud260])
	t.check(wet20 > 0.8, "le sol est mouillé après une averse")
	t.check(pud20 < 0.12 and pud260 > 0.4, "les flaques se forment seulement si la forte pluie dure")
	t.check(w.wetness_at(far) == 0.0, "le sol reste sec loin de l'averse")
	# Pluie fine : pas de flaques.
	w.set_preset("pluie", far)
	w.simulate(300.0)
	t.check(w.wetness_at(far) > 0.5 and w.puddles_at(far) < 0.01, "pluie fine : sol mouillé mais pas de flaques")
	# --- Abris.
	var roofs: Array = t.get_tree().get_nodes_in_group("roofs")
	var under := 0
	for r in roofs.slice(0, 40):
		var bb: AABB = r.global_transform * r.get_aabb()
		if w.is_sheltered(Vector3(bb.get_center().x, bb.position.y - 1.0, bb.get_center().z)):
			under += 1
	t.check(under >= 36, "sous un toit on est à l'abri (%d/40)" % under)
	t.check(not w.is_sheltered(Vector3(p2.x, 2.0, p2.y + 40.0)), "dehors on n'est pas à l'abri")
	# --- Séchage.
	w.set_preset("clair", p2)
	ch.wetness = 1.0
	await t.wait(600)
	t.check(ch.wetness < 0.97 and ch.wetness > 0.8, "les vêtements sèchent peu à peu (%.2f après 10 s)" % ch.wetness)
	# Baignade.
	ch.wetness = 0.0
	ch.soak()
	t.check(ch.wetness == 1.0, "la baignade trempe le personnage")
	# --- Orage : éclairs, lanternes.
	w.set_preset("orage", p2)
	var n0: int = w.lightning_count
	await t.wait(1500)
	t.log_line("orage : %d éclair(s) en 25 s, obscurité %.2f, lanternes allumées %d" % [w.lightning_count - n0, w.darkness, _lamps_on(w)])
	t.check(w.lightning_count > n0, "des éclairs pendant l'orage")
	t.check(_lamps_on(w) > 0, "les lanternes s'allument quand il fait sombre")
	# --- Au-dessus des nuages : soleil, pas de pluie ; la pluie continue dessous.
	await t.view(Vector3(p2.x, 650.0, p2.y + 900.0), Vector3(p2.x, 0, p2.y))
	await t.wait(300)
	t.log_line("au-dessus des nuages : pluie %.2f, couverture %.2f, soleil %.2f" % [w.local_rain, w.overcast, world.sun.light_energy])
	t.check(w.local_rain < 0.05 and w.overcast < 0.1, "au-dessus des nuages : pas de pluie, plein soleil")
	t.check(w.rain_at(p2) > 0.6, "il pleut toujours en dessous")
	w.set_preset("clair", p2)

func _spring_amount(ch) -> float:
	var s := 0.0
	for k in ch._springs:
		var st: Array = ch._springs[k]
		s += absf(st[0]) + absf(st[2])
	return s / maxf(ch._springs.size(), 1)

func _lamps_on(w) -> int:
	var n := 0
	for l in w._lamps:
		if l.visible:
			n += 1
	return n
