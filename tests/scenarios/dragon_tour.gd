extends RefCounted
## Captures du Pavillon du Dragon (extérieur et intérieurs).
func run(t) -> void:
	await t.wait(20)
	var city = t.get_tree().current_scene.get_node("City")
	var pal: Node3D = city.dragon_hall
	var tea: Node3D = city.tea_house
	var views := [
		["01_domaine_vue_aerienne", Vector3(80, 70, -30), Vector3(150, 12, -120)],
		["02_grande_cour_palais", Vector3(150, 16, -70), Vector3(150, 22, -125)],
		["03_pavillon_de_the", tea.to_global(Vector3(9, 4, 9)), tea.to_global(Vector3(0, 3, 0))],
		["04_cour_interieure", pal.to_global(Vector3(0, 3.5, 12)), pal.to_global(Vector3(0, 2, -4))],
		["05_salle_de_bal", pal.to_global(Vector3(-15, 3.5, -4)), pal.to_global(Vector3(10, 1.5, -12))],
		["06_salle_du_trone", pal.to_global(Vector3(0, 10.0, -3.5)), pal.to_global(Vector3(0, 8.5, -14))],
		["07_salle_du_tresor", pal.to_global(Vector3(2.5, 15.2, -6.2)), pal.to_global(Vector3(-8, 13.0, -13))],
		["08_vue_du_guet", pal.to_global(Vector3(-14, 14.4, -3.6)), Vector3(0, 0, 60)],
	]
	for v in views:
		await t.view(v[1], v[2])
		await t.wait(3)
		await t.shot(v[0])
