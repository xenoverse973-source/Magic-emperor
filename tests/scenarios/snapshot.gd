extends RefCounted
## Scénario rapide : chargement de la scène + une capture (contrôle d'erreurs).
func run(t) -> void:
	await t.wait(60)
	var root = t.get_tree().current_scene
	for c in root.get_children():
		t.log_line("%s : %d enfants" % [c.name, c.get_child_count()])
	var w = root.get_node("World")
	t.log_line("lac=%.2f  pont=%s  belvédère=%s" % [w.lake_level, w.get_meta("bridge_center"), w.get_meta("hill_shrine")])
	t.log_line("maisons : %d  rejets : %s" % [root.get_node("City").house_count, root.get_node("City")._rej])
	t.log_line("état : %s" % t.state())
	await t.shot("vue")
