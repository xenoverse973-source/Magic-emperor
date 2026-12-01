extends RefCounted
## Visite caméra : captures des lieux de la ville (contrôle visuel).

const VIEWS := [
	["01_porte_sud", Vector3(0, 18, 108), Vector3(0, 4, 20)],
	["02_place_fontaine", Vector3(-6, 5, 48), Vector3(2, 2, 28)],
	["03_grand_marche", Vector3(12, 8, 40), Vector3(42, 0, 28)],
	["04_vue_aerienne", Vector3(105, 85, 115), Vector3(0, 4, -20)],
	["05_domaine_est", Vector3(6, 20, -10), Vector3(42, 7, -40)],
	["06_terrasse_the_vue", Vector3(41, 10.2, -4.2), Vector3(10, 0, 40)],
	["07_quartier_nobles_ouest", Vector3(-4, 18, -12), Vector3(-40, 7, -45)],
	["08_palais_vers_ville", Vector3(0, 27, -72), Vector3(0, 0, 25)],
]

func run(t) -> void:
	await t.wait(10)
	for v in VIEWS:
		await t.view(v[1], v[2])
		await t.shot(v[0])
