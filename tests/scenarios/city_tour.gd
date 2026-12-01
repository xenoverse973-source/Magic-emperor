extends RefCounted
## Visite caméra : captures de la ville sous plusieurs angles (contrôle visuel).

const VIEWS := [
	["01_porte_exterieur", Vector3(0, 16, 82), Vector3(0, 6, 0)],
	["02_rue_marchande", Vector3(0, 3.2, 41), Vector3(0, 7, -20)],
	["03_vue_aerienne", Vector3(75, 60, 80), Vector3(0, 4, -35)],
	["04_terrasse_jardins", Vector3(0, 10.5, -14), Vector3(0, 16, -75)],
	["05_palais_vers_ville", Vector3(0, 27, -72), Vector3(0, 0, 25)],
	["06_profil_ouest", Vector3(-70, 42, 45), Vector3(0, 8, -40)],
]

func run(t) -> void:
	await t.wait(10)
	for v in VIEWS:
		await t.view(v[1], v[2])
		await t.shot(v[0])
