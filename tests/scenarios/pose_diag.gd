extends RefCounted
## Diagnostic : positions des mains/coudes dans le repère du personnage (X gauche, Y haut, Z avant).
func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.set_physics_process(false)
	var ch = p.character
	ch.set_process(false)
	var sk: Skeleton3D = ch.skeleton
	var to_char: Transform3D = ch.global_transform.affine_inverse() * sk.global_transform
	for n in OS.get_environment("ANIMS").split(","):
		ch.anim.play(n, 0.0)
		ch.anim.seek(ch.anim_length(n) * float(OS.get_environment("FRAC") if OS.get_environment("FRAC") != "" else "0.3"), true)
		ch.anim.pause()
		var line := n + " :"
		for b in ["LeftUpperArm", "LeftLowerArm", "LeftHand", "RightLowerArm", "RightHand", "LeftIndexDistal", "LeftUpperLeg", "LeftFoot", "Head"]:
			var v: Vector3 = to_char * sk.get_bone_global_pose(sk.find_bone(b)).origin
			line += "  %s(%.2f,%.2f,%.2f)" % [b.replace("Left", "L").replace("Right", "R"), v.x, v.y, v.z]
		t.log_line(line)
