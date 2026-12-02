extends RefCounted
## Captures des animations sur le personnage du joueur (Zhuo Fan) : 3/4 face et profil.
## Par défaut : toutes les animations procédurales de poses.gd, à 30 % et 60 %.
## Variables d'environnement : ANIMS="meditate,fly" et FRACS="0.2,0.5,0.8".
const Poses := preload("res://scripts/characters/poses.gd")

func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.global_position = Vector3(-14, 0.2, 52)
	p.visual.rotation.y = 0.0
	await t.wait(20)
	p.set_physics_process(false)    # le contrôleur ne relance pas la locomotion
	var ch = p.character
	var c: Vector3 = p.global_position
	var names: Array = Poses.LENGTHS.keys()
	var env := OS.get_environment("ANIMS")
	if env != "":
		names = Array(env.split(","))
	var fracs := [0.3, 0.6]
	var fe := OS.get_environment("FRACS")
	if fe != "":
		fracs = Array(fe.split(",")).map(func(x): return float(x))
	ch.set_process(false)
	for n in names:
		t.check(ch.has_anim(n), "animation « %s » disponible" % n)
		if not ch.has_anim(n):
			continue
		for f in fracs:
			ch.anim.play(n, 0.0)
			ch.anim.seek(ch.anim_length(n) * f, true)
			ch.anim.pause()
			var q: Quaternion = ch.skeleton.get_bone_pose_rotation(ch.skeleton.find_bone("RightUpperArm"))
			t.check(q.is_finite(), "  %s à %d %% : pose valide" % [n, int(f * 100)])
			await t.view(c + Vector3(0.9, 1.3, -1.9), c + Vector3(0, 0.9, 0))
			await t.wait(2)
			await t.shot("%s_%02d_a" % [n, int(f * 100)])
			await t.view(c + Vector3(2.1, 1.1, 0.1), c + Vector3(0, 0.9, 0))
			await t.wait(2)
			await t.shot("%s_%02d_b" % [n, int(f * 100)])
