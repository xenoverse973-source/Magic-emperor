extends RefCounted
## Visite caméra : captures de la ville, des intérieurs et du monde ouvert.

func run(t) -> void:
	await t.wait(10)
	var root = t.get_tree().current_scene
	var city = root.get_node("City")
	var world = root.get_node("World")
	var inn: Node3D = city.inn_node
	var bar: Node3D = city.barracks_node
	var bridge: Vector3 = world.get_meta("bridge_center")
	var views := [
		["01_porte_sud_depuis_le_pont", Vector3(4, 16, 190), Vector3(0, 5, 70)],
		["02_place_fontaine", Vector3(-10, 6, 52), Vector3(2, 1, 28)],
		["03_rue_du_marche", Vector3(8, 6, 32), Vector3(45, 0, 8)],
		["03b_ruelles_ouest", Vector3(-30, 14, 70), Vector3(-60, 0, 40)],
		["03c_rue_principale", Vector3(0, 3, 112), Vector3(0, 2, 60)],
		["04_vue_aerienne", Vector3(150, 140, 210), Vector3(0, 0, 0)],
		["05_domaine_est", Vector3(18, 24, -8), Vector3(52, 10, -52)],
		["06_terrasse_the_vue", Vector3(52, 10.5, -4.0), Vector3(5, 0, 40)],
		["07_auberge_taverne", inn.to_global(Vector3(4.5, 2.4, 4.8)), inn.to_global(Vector3(-4, 1.0, -3))],
		["08_auberge_chambre", inn.to_global(Vector3(-5.2, 6.6, -1.0)), inn.to_global(Vector3(-4.6, 4.8, 4.0))],
		["09_caserne_prison", bar.to_global(Vector3(-3.6, 2.3, 6.8)), bar.to_global(Vector3(-11, 0.8, 2.0))],
		["10_vers_le_lac", Vector3(-40, 40, 140), Vector3(-205, -3, 285)],
		["11_montagnes_nord", Vector3(10, 34, -62), Vector3(120, 80, -520)],
		["12_pont_riviere", bridge + Vector3(30, 10, 25), bridge],
	]
	for v in views:
		await t.view(v[1], v[2])
		await t.shot(v[0])
