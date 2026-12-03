extends RefCounted
## Vues aériennes de la ville (contrôle visuel du placement des bâtiments :
## chevauchements, doublons, densité). Temps clair forcé pour des captures comparables.
## tools/run_test.sh city_aerial   (avec rendu ; captures dans tests/output/city_aerial/)

func run(t) -> void:
	await t.wait(20)
	var world = t.get_tree().current_scene.get_node("World")
	if world.weather:
		world.weather.set_preset("clair", Vector2.ZERO)
	var views := [
		["1_ensemble", Vector3(0, 290, 330), Vector3(0, 0, 0)],            # toute la ville, depuis le sud (sous les nuages, base 320 m)
		["2_ouest", Vector3(-125, 150, 175), Vector3(-125, 0, 75)],         # ville basse ouest (artisans, moulin)
		["3_est", Vector3(125, 150, 175), Vector3(125, 0, 75)],             # ville basse est (caserne)
		["4_sud_champs", Vector3(0, 190, 420), Vector3(-10, 0, 235)],       # porte sud, rue des remparts, champs hors les murs
	]
	for v in views:
		await t.view(v[1], v[2])
		await t.wait(8)
		await t.shot(v[0])
