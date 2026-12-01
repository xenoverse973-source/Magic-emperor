extends RefCounted
## Parcours complet : de la porte sud jusqu'au palais, en courant tout droit.
## Vérifie le pont, les deux escaliers et qu'on ne tombe jamais sous le sol.
## Peut tourner sans rendu (HEADLESS=1) : seuls la physique et l'état comptent.

func run(t) -> void:
	await t.wait(45)  # chute initiale depuis le point d'apparition
	t.check(t.state().on_floor, "départ au sol, devant la porte")
	Input.action_press("sprint")
	Input.action_press("move_forward")
	var crossed_bridge := false
	var max_y := -100.0
	var min_y := 100.0
	var last_z: float = t.state().position[2]
	var still := 0
	var reached := {"mid": false, "up": false}
	for i in 160:
		await t.wait(10)
		var s: Dictionary = t.state()
		var p: Array = s.position
		max_y = maxf(max_y, p[1]); min_y = minf(min_y, p[1])
		if p[2] < 13.0 and p[2] > 4.0 and p[1] > -0.2: crossed_bridge = true
		if p[2] < -14.0 and p[1] > 6.8: reached.mid = true
		if p[2] < -60.0 and p[1] > 14.8: reached.up = true
		if i % 15 == 0: t.log_line("  t=%ds pos=%s" % [i / 6, p])
		if absf(p[2] - last_z) < 0.05:
			still += 1
		else:
			still = 0
		last_z = p[2]
		if still >= 6:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var fp: Array = t.state().position
	t.check(crossed_bridge, "le pont sur le canal est franchissable")
	t.check(reached.mid, "le grand escalier mène à la terrasse des jardins (y≈7)")
	t.check(reached.up, "le second escalier mène à la terrasse du palais (y≈15)")
	t.check(min_y > -0.6, "le joueur ne passe jamais sous le pavage (y min = %.2f)" % min_y)
	t.check(fp[2] < -70.0 and fp[1] > 14.5 and t.state().on_floor, "arrivé au pied du palais, au sol (pos finale = %s)" % [fp])
