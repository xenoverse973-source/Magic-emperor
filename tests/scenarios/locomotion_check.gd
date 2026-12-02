extends RefCounted
## Branchement des animations dans character.gd : allures, pas chassés, saut/chute,
## actions (gestes, postures) et leur interruption. Sans rendu :
## HEADLESS=1 tools/run_test.sh locomotion_check
const Poses := preload("res://scripts/characters/poses.gd")

func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	var ch = p.character
	# Toutes les animations procédurales du plan existent.
	var missing := []
	for n in Poses.LENGTHS:
		if not ch.has_anim(n):
			missing.append(n)
	t.check(missing.is_empty(), "%d animations procédurales disponibles %s" % [Poses.LENGTHS.size(), missing])
	t.log_line("clips importés : %d %s" % [ch.mocap.size(), ch.mocap])
	# Déplacement réel du joueur.
	await t.hold("move_forward", 40)
	t.log_line("marche : état=%s" % ch.state)
	t.check(ch.state in ["walk", "run"], "en avançant : %s" % ch.state)
	Input.action_press("sprint")
	await t.hold("move_forward", 50)
	Input.action_release("sprint")
	t.check(ch.state in ["run", "sprint", "run_start"], "en sprintant : %s" % ch.state)
	await t.wait(40)
	t.check(ch.state in ["idle", "run_stop", "land"], "à l'arrêt : %s" % ch.state)
	await t.tap("jump")
	await t.wait(6)
	t.check(ch.state in ["jump", "jump_air"], "saut : %s" % ch.state)
	await t.wait(80)
	t.check(ch.action == "" and ch.state == "idle", "retour au repos après le saut (%s)" % ch.state)
	# Les commandes suivantes pilotent directement le personnage.
	p.set_physics_process(false)
	var fwd: Vector3 = ch.global_transform.basis.z
	var left: Vector3 = ch.global_transform.basis.x
	ch.set_locomotion(left * 2.0, true, false, false)
	t.check(ch.state == "strafe_left", "pas chassé à gauche : %s" % ch.state)
	ch.set_locomotion(-left * 2.0, true, false, false)
	t.check(ch.state == "strafe_right", "pas chassé à droite : %s" % ch.state)
	ch.set_locomotion(-fwd * 1.5, true, false, false)
	t.check(ch.state in ["walk_back", "walk"], "recul : %s" % ch.state)
	# Allures avec clips importés (simulées) : marche / course / sprint selon la vitesse.
	var had_run: bool = "run" in ch.mocap
	if not had_run:
		ch.mocap.append("run")
	ch._gait = "walk"
	ch.set_locomotion(fwd * 1.5, true, false, false)
	t.check(ch.state == "walk", "allures importées : 1,5 m/s -> marche (%s)" % ch.state)
	ch.set_locomotion(fwd * 5.0, true, false, false)
	t.check(ch.state == "run", "allures importées : 5 m/s -> course (%s)" % ch.state)
	ch.set_locomotion(fwd * 9.0, true, false, false)
	t.check(ch.state in ["sprint", "run"], "allures importées : 9 m/s -> sprint ou course (%s)" % ch.state)
	if not had_run:
		ch.mocap.erase("run")
	ch.set_locomotion(Vector3.ZERO, true, false, false)
	ch.stop_action()
	ch.set_locomotion(Vector3.ZERO, true, false, false)
	# Actions.
	t.check(not ch.play_action("animation_inexistante"), "une action absente est refusée")
	t.check(ch.play_action("meditate"), "méditation lancée")
	await t.wait(200)
	ch.set_locomotion(Vector3.ZERO, true, false, false)
	t.check(ch.action == "meditate" and ch.state == "meditate", "la posture tient tant qu'on ne bouge pas")
	ch.set_locomotion(fwd * 3.0, true, false, false)
	t.check(ch.action == "" and ch.state != "meditate", "se déplacer interrompt la posture (%s)" % ch.state)
	ch.set_locomotion(Vector3.ZERO, true, false, false)
	var done := []
	ch.action_finished.connect(func(n): done.append(n))
	t.check(ch.play_action("point"), "geste « point » lancé")
	await t.wait(int(ch.anim_length("point") * 60.0) + 20)
	t.check("point" in done and ch.action == "", "le geste se termine seul (%s)" % [done])
	ch.set_locomotion(Vector3.ZERO, true, false, false)
	t.check(ch.state == "idle", "retour au repos après le geste (%s)" % ch.state)
	t.check(ch.play_action("sword_draw", false), "dégainer (non interruptible)")
	ch.set_locomotion(fwd * 3.0, true, false, false)
	t.check(ch.action == "sword_draw", "un déplacement n'interrompt pas une action non interruptible")
	ch.stop_action()
	# Toutes les actions procédurales se jouent sans erreur.
	var bad := []
	for n in Poses.LENGTHS:
		ch.play_action(n, true, 0.0)
		ch.anim.seek(ch.anim_length(n) * 0.5, true)
		var q: Quaternion = ch.skeleton.get_bone_pose_rotation(ch.skeleton.find_bone("Spine"))
		if not q.is_finite():
			bad.append(n)
	ch.stop_action()
	t.check(bad.is_empty(), "poses valides pour toutes les animations procédurales %s" % [bad])
	p.set_physics_process(true)
