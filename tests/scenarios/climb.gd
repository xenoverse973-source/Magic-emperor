extends RefCounted
## Escalade : rempart, mur de maison, rebord de la partie haute, sortie du canal,
## enjambement d'une balustrade, saut pour se décrocher.

const L := preload("res://scripts/world/layout.gd")

func run_to_wall(t, from: Vector3, yaw: float, frames: int) -> void:
	var p = t.player()
	p.global_position = from
	p.cam_pivot.rotation.y = yaw
	await t.wait(20)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	var y0: float = from.y
	for f in range(0, frames, 5):
		await t.wait(5)
		# Arrivé en haut (hissé sur le rebord) : on s'arrête là.
		if not p.climbing and p.is_on_floor() and p.global_position.y > y0 + 2.0:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await t.wait(20)

func run(t) -> void:
	await t.wait(30)
	var city = t.get_tree().current_scene.get_node("City")
	var p = t.player()

	# 1. Rempart sud (intérieur) : face au sud (+Z), donc caméra tournée de PI.
	var wall_x := -60.0
	var a: Vector2 = L.WALL[15]   # (-10, 240)
	var b: Vector2 = L.WALL[14]   # (-120, 232)
	var wz: float = lerpf(a.y, b.y, (wall_x - a.x) / (b.x - a.x))
	await run_to_wall(t, Vector3(wall_x, 0.5, wz - 9.0), PI, 420)
	t.check(p.has_climbed, "s'accroche au rempart en courant vers lui")
	t.check(t.state().position[1] > 9.0, "grimpe et se hisse sur le chemin de ronde (y=%.2f)" % t.state().position[1])

	# 2. Saut pour se décrocher : on retombe.
	p.global_position = Vector3(wall_x, 0.5, wz - 9.0)
	await run_to_wall(t, Vector3(wall_x, 0.5, wz - 9.0), PI, 70)
	var y0: float = t.state().position[1]
	t.check(p.climbing, "accroché au mur à mi-hauteur (y=%.2f)" % y0)
	Input.action_press("jump"); await t.wait(3); Input.action_release("jump")
	await t.wait(120)
	t.check(not p.climbing and t.state().on_floor, "se décroche avec Saut et retombe au sol")

	# 3. Rebord de la partie haute (10 m) depuis la ville basse.
	var front: Vector2 = (L.UPPER[1] + L.UPPER[2]) * 0.5    # milieu d'un rebord avant
	await run_to_wall(t, Vector3(front.x, 0.5, front.y + 9.0), 0.0, 500)
	t.check(t.state().position[1] > 9.5, "escalade le mur de soutènement jusqu'à la partie haute (y=%.2f)" % t.state().position[1])

	# 4. Tombé dans le canal : nager jusqu'au quai et grimper.
	var cpts: PackedVector2Array = city._canal
	var ci := 0
	for i in cpts.size():
		if cpts[i].distance_to(Vector2(-60, 152)) < cpts[ci].distance_to(Vector2(-60, 152)): ci = i
	var ct: Vector2 = (cpts[ci + 1] - cpts[ci - 1]).normalized()
	var cn := Vector2(-ct.y, ct.x)
	p.global_position = Vector3(cpts[ci].x, 0.5, cpts[ci].y)
	p.climbing = false
	await t.wait(60)
	t.check(p.swimming, "dans le canal : nage")
	p.cam_pivot.rotation.y = atan2(-cn.x, -cn.y)
	Input.action_press("move_forward")
	await t.wait(360)
	Input.action_release("move_forward")
	await t.wait(20)
	t.check(t.state().position[1] > -0.2 and not p.swimming, "sorti du canal en grimpant sur le quai (y=%.2f)" % t.state().position[1])
