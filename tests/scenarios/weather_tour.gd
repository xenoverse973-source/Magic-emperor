extends RefCounted
## Captures météo (tests/output/weather_tour). ONLY=05 pour une seule vue.
const Weather := preload("res://scripts/world/weather.gd")
const FL := preload("res://scripts/world/forest_layout.gd")

func run(t) -> void:
	await t.wait(20)
	var world = t.get_tree().current_scene.get_node("World")
	var w = Weather.current
	var player = t.player()
	var ch = player.character
	var only := OS.get_environment("ONLY")
	var street := Vector3(0, 0, 150)          # rue principale, entre la porte sud et la place
	var g := func(x: float, z: float, up: float) -> Vector3: return Vector3(x, world.height_at(x, z) + up, z)
	player.global_position = street + Vector3(0, 0.3, 0)
	player.visual.rotation.y = PI * 0.75
	await t.wait(30)
	player.set_physics_process(false)
	var face := street + Vector3(0, 1.0, 0)
	# 1. Beau temps, cumulus.
	w.set_preset("clair", Vector2(street.x, street.z))
	await _shot(t, only, "01_clair_rue", street + Vector3(6, 3.0, 10), face + Vector3(0, 2, -20), 60)
	await _shot(t, only, "02_cumulus_vus_du_sol", street + Vector3(0, 2, 0), street + Vector3(200, 260, -400), 10)
	# 2. Vent fort : cape et cheveux, arbres.
	w.set_preset("venteux", Vector2(street.x, street.z))
	await _shot(t, only, "03_vent_vetements", face + Vector3(2.2, 0.4, 1.2), face, 120)
	# 3. Personnage sec puis trempé (gros plan).
	w.set_preset("clair", Vector2(street.x, street.z))
	ch.wetness = 0.0
	ch._apply_wetness()
	await _shot(t, only, "04_zhuo_fan_sec", face + Vector3(0.9, 0.5, 1.6), face + Vector3(0, 0.3, 0), 30)
	ch.wetness = 1.0
	ch._apply_wetness()
	await _shot(t, only, "05_zhuo_fan_trempe", face + Vector3(0.9, 0.5, 1.6), face + Vector3(0, 0.3, 0), 2)
	# 4. Averse qui dure : rue mouillée, flaques, pluie.
	w.set_preset("averse", Vector2(street.x, street.z))
	w.simulate(300.0)
	ch.wetness = 1.0
	await _shot(t, only, "06_averse_rue", street + Vector3(5, 2.2, 12), face + Vector3(-2, 0, -25), 100)
	await _shot(t, only, "07_flaques_gros_plan", street + Vector3(3, 1.2, 4), street + Vector3(0, 0, -6), 10)
	# 5. Pluie en forêt.
	var tr: PackedVector2Array = world.trails[0][0]
	var fp: Vector2 = tr[200]
	w.set_preset("averse", fp)
	w.simulate(300.0)
	await _shot(t, only, "08_averse_foret", g.call(fp.x, fp.y, 1.8), g.call(tr[215].x, tr[215].y, 1.4), 100)
	# 6. Orage sur la ville : lanternes, éclair.
	w.set_preset("orage", Vector2(street.x, street.z))
	w.simulate(120.0)
	await _shot(t, only, "09_orage_lanternes", street + Vector3(8, 3.0, 20), face + Vector3(-4, 1, -30), 120)
	if _wanted(only, "10"):
		w.strike(Vector2(street.x - 260, street.z - 420))
		w._flash = 1.0
		await t.view(street + Vector3(8, 3.0, 20), face + Vector3(-60, 60, -400))
		w.snap()
		await t.wait(1)
		await t.shot("10_orage_eclair")
	# 7. Vu d'en haut : orage sur la ville, soleil au-dessus des nuages.
	w.set_preset("orage", Vector2(-200, 300))
	w.simulate(200.0)
	await _shot(t, only, "11_au_dessus_des_nuages", Vector3(1400, 760, 1500), Vector3(-200, 150, 300), 100)
	if _wanted(only, "12"):
		w.strike(Vector2(-150, 380))
		w._flash = 1.0
		await t.view(Vector3(900, 560, 1300), Vector3(-200, 200, 300))
		w.snap()
		await t.wait(1)
		await t.shot("12_eclair_vu_d_en_haut")
	var forest = world.get_node("Forest")
	var vp: Vector3 = forest.get_meta("viewpoint")
	w.set_preset("orage", Vector2(0, 0))
	w.simulate(120.0)
	await _shot(t, only, "13_orage_sur_la_ville_vu_du_belvedere", vp + Vector3(0, 2.0, 0), Vector3(0, 120, 0), 60)
	w.set_preset("clair", Vector2.ZERO)

func _shot(t, only: String, name: String, from: Vector3, to: Vector3, frames: int) -> void:
	if not _wanted(only, name):
		return
	await t.view(from, to)
	Weather.current.snap()
	await t.wait(mini(frames, 12))
	await t.shot(name)

## ONLY="05,07,11" : seulement ces vues.
func _wanted(only: String, name: String) -> bool:
	if only == "":
		return true
	for o in only.split(","):
		if name.begins_with(o):
			return true
	return false
