extends RefCounted
## Captures du personnage (corps provisoire sur le squelette commun).
func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.global_position = Vector3(-14, 0.2, 52)
	p.visual.rotation.y = 0.0     # le personnage regarde -Z (vers la place)
	await t.wait(20)
	var ch = p.character
	var c: Vector3 = p.global_position
	var shots := [
		["01_face", "idle", 0.3, c + Vector3(0.4, 1.3, -3.2), c + Vector3(0, 1.0, 0)],
		["02_profil", "idle", 0.3, c + Vector3(3.2, 1.2, 0), c + Vector3(0, 1.0, 0)],
		["03_dos", "idle", 0.3, c + Vector3(0.3, 1.4, 3.2), c + Vector3(0, 1.0, 0)],
		["04_visage", "idle", 0.3, c + Vector3(0.15, 1.72, -0.75), c + Vector3(0, 1.68, 0)],
		["05_marche", "walk", 0.25, c + Vector3(2.6, 1.2, -1.4), c + Vector3(0, 0.9, 0)],
		["06_course", "run", 0.25, c + Vector3(2.8, 1.2, -0.8), c + Vector3(0, 0.9, 0)],
		["07_escalade", "climb", 0.25, c + Vector3(2.8, 1.4, -1.2), c + Vector3(0, 1.1, 0)],
		["08_accroupi", "crouch", 0.5, c + Vector3(2.2, 1.0, -2.0), c + Vector3(0, 0.6, 0)],
	]
	ch.set_process(false)   # fige les ressorts pour des captures nettes
	for s in shots:
		ch.anim.play(s[1], 0.0)
		ch.anim.seek(ch.ANIMS[s[1]] * s[2], true)
		ch.anim.pause()
		await t.view(s[3], s[4])
		await t.wait(2)
		await t.shot(s[0])
	# Démembrement (démonstration).
	ch.anim.play("idle", 0.0)
	ch.set_process(true)
	ch.detach("bras_droit", Vector3(-2, 2, -1))
	ch.detach("tete", Vector3(1, 3, -1))
	await t.wait(50)
	await t.view(c + Vector3(1.5, 2.2, -3.5), c + Vector3(0, 0.8, 0))
	await t.shot("09_demembrement")
