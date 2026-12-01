extends RefCounted
## Parcours des lieux de quête : porte sud -> Place de la Fontaine -> Grand Marché
## -> Quartier des Nobles -> Domaine de l'Est (étang, entraînement, terrasse à thé,
## grand pavillon) -> Palais. Vérifie que chaque étape est atteignable à pied
## et que la zone détectée est la bonne. Tourne sans rendu : HEADLESS=1.

# [nom de l'étape, cible (x, y ignoré, z), zone attendue à l'arrivée ou ""]
const ROUTE := [
	["franchir le pont", Vector3(0, 0, 49), "ville_basse"],
	["entrer sur la Place de la Fontaine", Vector3(-9, 0, 38), "place_fontaine"],
	["contourner la fontaine", Vector3(-9, 0, 24), "place_fontaine"],
	["", Vector3(2, 0, 17), ""],
	["", Vector3(14, 0, 24), ""],
	["entrer au Grand Marché", Vector3(22, 0, 30), "grand_marche"],
	["traverser l'allée du marché", Vector3(50, 0, 30), "grand_marche"],
	["", Vector3(19, 0, 30), ""],
	["revenir vers la place", Vector3(10, 0, 18), ""],
	["pied du grand escalier", Vector3(0, 0, 6), "ville_basse"],
	["monter au Quartier des Nobles", Vector3(0, 0, -18), "quartier_nobles"],
	["portail du Domaine de l'Est", Vector3(12, 0, -31), "quartier_nobles"],
	["bord de l'étang", Vector3(22, 0, -38), "domaine_est"],
	["devant le grand pavillon", Vector3(40, 0, -40), "grand_pavillon"],
	["terrain d'entraînement", Vector3(50, 0, -27), "terrain_entrainement"],
	["vers la terrasse à thé", Vector3(40, 0, -15), ""],
	["s'installer à la terrasse à thé", Vector3(36, 0, -5.2), "terrasse_the"],
	["ressortir du domaine", Vector3(40, 0, -15), ""],
	["", Vector3(38, 0, -38), ""],
	["", Vector3(20, 0, -38), ""],
	["", Vector3(12, 0, -31), ""],
	["pied de l'escalier du palais", Vector3(0, 0, -36), "quartier_nobles"],
	["monter au Palais", Vector3(0, 0, -66), "palais"],
]

func run(t) -> void:
	await t.wait(45)
	t.check(t.state().on_floor, "départ au sol, à la porte sud (zone=%s)" % t.state().zone)
	t.check(t.state().zone == "porte_sud", "zone de départ = porte_sud")
	var min_y := 100.0
	for step in ROUTE:
		var ok: bool = await t.walk_to(step[1])
		var s: Dictionary = t.state()
		min_y = minf(min_y, s.position[1])
		if step[0] == "":
			continue
		t.check(ok, "%s (arrivé en %s)" % [step[0], s.position])
		if step[2] != "":
			t.check(s.zone == step[2], "  zone = %s (attendu %s)" % [s.zone, step[2]])
		if not ok:
			return
	var visited: Dictionary = t.player().visited_zones
	var city = t.get_tree().get_first_node_in_group("zones").get_parent()
	for id in city.ZONES:
		t.check(visited.has(id), "zone visitée : %s" % city.ZONES[id])
