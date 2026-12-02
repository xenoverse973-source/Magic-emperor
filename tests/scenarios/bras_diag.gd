extends RefCounted
## Coudes et poignets : angle du coude, flexion du poignet, torsion ; gros plans.
func _dir(sk: Skeleton3D, a: String, b: String) -> Vector3:
	return (sk.get_bone_global_pose(sk.find_bone(b)).origin - sk.get_bone_global_pose(sk.find_bone(a)).origin).normalized()

func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.global_position = Vector3(-14, 0.2, 52)
	p.visual.rotation.y = 0.0
	await t.wait(20)
	p.set_physics_process(false)
	var ch = p.character
	ch.set_process(false)
	var chars := [ch]
	if ResourceLoader.exists("res://assets/characters/essai_mpfb/a_zhuo_rig.glb"):
		var g := Node3D.new()
		g.set_script(preload("res://scripts/characters/character.gd"))
		g.character_id = "mpfb_a"
		p.get_parent().add_child(g)
		g.global_position = p.global_position + Vector3(-0.9, 0, 0)
		g.rotation.y = PI
		chars.append(g)
	await t.wait(3)
	for a in chars: a.set_process(false)
	var sk: Skeleton3D = ch.skeleton
	for nm in ["idle", "walk", "run", "talk_idle", "give", "light_1", "sword_horizontal", "salute"]:
		var s := ""
		for f in [0.0, 0.3, 0.6]:
			ch.anim.play(nm, 0.0); ch.anim.seek(ch.anim_length(nm) * f, true); ch.anim.pause()
			await t.wait(1)
			var up := _dir(sk, "LeftUpperArm", "LeftLowerArm")
			var lo := _dir(sk, "LeftLowerArm", "LeftHand")
			var hd := _dir(sk, "LeftHand", "LeftMiddleProximal")
			var hb := sk.get_bone_global_pose(sk.find_bone("LeftHand")).basis
			var lb := sk.get_bone_global_pose(sk.find_bone("LeftLowerArm")).basis
			var rel := (lb.inverse() * hb).get_rotation_quaternion()
			var ax := (sk.get_bone_global_rest(sk.find_bone("LeftLowerArm")).basis.inverse() * (lo)).normalized()
			s += " [coude %.0f° poignet %.0f°]" % [rad_to_deg(up.angle_to(lo)), rad_to_deg(lo.angle_to(hd))]
		t.log_line("%s :%s" % [nm, s])
	var c: Vector3 = p.global_position + Vector3(-0.45, 0, 0)
	for nm in ["idle", "walk", "give"]:
		for a in chars:
			a.anim.play(nm, 0.0); a.anim.seek(a.anim_length(nm) * 0.3, true); a.anim.pause()
		await t.view(c + Vector3(0.2, 1.3, -1.6), c + Vector3(0, 1.05, 0))
		await t.wait(3)
		await t.shot("%s_face" % nm)
		await t.view(c + Vector3(1.7, 1.2, -0.3), c + Vector3(0, 1.05, 0))
		await t.wait(3)
		await t.shot("%s_cote" % nm)
