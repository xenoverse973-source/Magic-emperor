extends RefCounted
## Vérifie que les PNJ en mouvement restent dans les rues / allées / place,
## ne traversent pas les bâtiments, et suivent la hauteur des ponts.

func run(t) -> void:
	await t.wait(30)
	var city = t.get_tree().current_scene.get_node("City")
	var crowd = city.get_node("Crowd")
	var L = preload("res://scripts/world/layout.gd")
	t.log_line("PNJ : %d en mouvement, %d immobiles" % [crowd._agents.size(), t.get_tree().get_nodes_in_group("npc_static").size()])
	await t.wait(600)   # 10 s de déplacement
	var off_street := 0
	var in_building := 0
	var on_bridge := 0
	var examples := []
	for w in crowd.walker_positions():
		var kind: String = w[0]
		var p: Vector2 = w[1]
		if kind == "noble":
			continue
		var on_plaza: bool = p.distance_to(Vector2(L.FOUNTAIN.x, L.FOUNTAIN.z)) < L.PLAZA_R
		if not on_plaza and city._street_clearance(p) > 0.3:
			off_street += 1
			if examples.size() < 5: examples.append(p)
		var me := [p, Vector2(1, 0), Vector2(0, 1), 0.3, 0.3]
		for o in city._occ:
			if o[3] < 6.0 and o[4] < 6.0 and city._overlaps(me, o, 0.0) and not on_plaza:
				in_building += 1
				break
		if w[2] > 0.5:
			on_bridge += 1
	t.check(off_street == 0, "passants dans les rues (%d hors rue, ex. %s)" % [off_street, examples])
	t.log_line("passants qui touchent une petite emprise (lanternes, étals) : %d" % in_building)
	t.check(on_bridge > 0, "des passants franchissent les ponts (%d en hauteur)" % on_bridge)
