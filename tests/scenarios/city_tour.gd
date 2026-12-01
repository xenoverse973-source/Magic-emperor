extends RefCounted
## Visite caméra : captures de Windgaze, de ses intérieurs et de ses abords.

func run(t) -> void:
	await t.wait(20)
	var root = t.get_tree().current_scene
	var city = root.get_node("City")
	var world = root.get_node("World")
	var mill: Vector3 = city.get_meta("mill")
	var fall: Vector3 = world.get_meta("waterfall_foot")
	var dock: Vector3 = world.get_meta("docks")
	var views := [
		["01_porte_sud", Vector3(10, 28, 310), Vector3(0, 6, 150)],
		["02_avenue_marche", Vector3(3, 5, 150), Vector3(0, 3, 70)],
		["03_place_fontaine", Vector3(-20, 9, 74), Vector3(0, 1, 40)],
		["04_vue_aerienne", Vector3(270, 250, 340), Vector3(0, 0, -10)],
		["05_canal_pont_rouge", Vector3(22, 7, 148), Vector3(0, 1, 165)],
		["06_moulin_artisans", mill + Vector3(18, 12, 24), mill],
		["07_forge", city.shops["forge"].to_global(Vector3(4.5, 2.8, 4.2)), city.shops["forge"].to_global(Vector3(-3, 0.8, -3))],
		["08_alchimiste", city.shops["alchimiste"].to_global(Vector3(4.5, 2.8, 4.2)), city.shops["alchimiste"].to_global(Vector3(-2, 0.8, -2))],
		["09_soigneur", city.shops["soigneur"].to_global(Vector3(3.5, 2.6, 4.2)), city.shops["soigneur"].to_global(Vector3(0, 1.8, -4.6))],
		["10_belvedere_vue", Vector3(-90, 13.5, -46), Vector3(-30, 0, 70)],
		["11_pavillon_du_dragon", Vector3(95, 32, -62), Vector3(150, 20, -128)],
		["12_domaine_des_cai", Vector3(0, 42, -138), Vector3(0, 30, -212)],
		["13_terrasse_the_vue", Vector3(172, 13.5, -24), Vector3(60, 0, 90)],
		["14_cascade", fall + Vector3(50, 18, 45), fall + Vector3(-10, 14, -10)],
		["15_quais", dock + Vector3(-25, 14, 35), dock],
		["16_vers_le_lac", Vector3(-150, 70, 300), Vector3(-345, -5, 455)],
	]
	for v in views:
		await t.view(v[1], v[2])
		await t.wait(3)
		await t.shot(v[0])
