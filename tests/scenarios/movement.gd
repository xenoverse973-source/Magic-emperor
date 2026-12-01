extends RefCounted
## Scénario : le joueur atterrit, avance, sprinte, tourne la caméra, saute,
## monte une rampe. Vérifie l'état après chaque étape.

func run(t) -> void:
	await t.wait(30)
	var s0: Dictionary = t.state()
	t.check(s0.on_floor, "le joueur est au sol au démarrage")
	await t.shot("01_depart")

	await t.hold("move_forward", 60)
	var s1: Dictionary = t.state()
	t.check(s1.position[2] < s0.position[2] - 3.0, "avancer déplace vers -Z (%s -> %s)" % [s0.position[2], s1.position[2]])
	await t.shot("02_apres_avance")

	Input.action_press("sprint")
	var z_before: float = t.state().position[2]
	await t.hold("move_forward", 30)
	Input.action_release("sprint")
	var sprint_dist: float = z_before - t.state().position[2]
	t.check(sprint_dist > 3.5, "le sprint va plus vite que la marche (%.2f m en 0,5 s)" % sprint_dist)

	await t.hold("cam_left", 45)  # ~90° de rotation caméra
	var x_before: float = t.state().position[0]
	await t.hold("move_forward", 40)
	t.check(t.state().position[0] < x_before - 2.0, "avancer suit l'orientation de la caméra")
	await t.shot("03_camera_tournee")

	Input.action_press("jump")
	await t.wait(12)
	Input.action_release("jump")
	t.check(not t.state().on_floor and t.state().position[1] > 1.0, "le saut décolle du sol (y=%s)" % t.state().position[1])
	await t.wait(90)  # ~1,3 s de vol pour un saut de 6,5 m/s
	t.check(t.state().on_floor, "le joueur retombe au sol")

	# Rampe : téléportation au pied, puis montée.
	var p: Node3D = t.player()
	p.global_position = Vector3(10, 0.5, 12)
	await t.hold("cam_right", 45)  # remet la caméra face à -Z
	await t.wait(10)
	await t.hold("move_forward", 150)
	t.check(t.state().position[1] > 1.8, "la rampe permet de monter sur la plateforme (y=%s)" % t.state().position[1])
	await t.shot("04_sur_plateforme")
