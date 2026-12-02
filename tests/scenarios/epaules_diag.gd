extends RefCounted
## Épaules : angle de la clavicule (avant/arrière, haut/bas) par clip + captures.
func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.global_position = Vector3(-14, 0.2, 52)
	p.visual.rotation.y = 0.0
	await t.wait(20)
	p.set_physics_process(false)
	var ch = p.character
	ch.set_process(false)
	var g := Node3D.new()
	g.set_script(preload("res://scripts/characters/character.gd"))
	g.character_id = "garde"
	p.get_parent().add_child(g)
	g.global_position = p.global_position + Vector3(-1.0, 0, 0)
	g.rotation.y = PI
	await t.wait(3)
	g.set_process(false)
	var sk: Skeleton3D = ch.skeleton
	for nm in ["idle", "walk", "run", "talk_idle", "sword_idle", "light_1", "salute", "give"]:
		var s := ""
		for f in [0.0, 0.3, 0.6]:
			ch.anim.play(nm, 0.0); ch.anim.seek(ch.anim_length(nm) * f, true); ch.anim.pause()
			await t.wait(1)
			for side in ["Left"]:
				var a: Vector3 = sk.get_bone_global_pose(sk.find_bone(side + "Shoulder")).origin
				var b: Vector3 = sk.get_bone_global_pose(sk.find_bone(side + "UpperArm")).origin
				var d := (b - a).normalized()
				# repère personnage : x gauche, y haut, z avant
				s += " [arr/av %+.0f° haut %+.0f°]" % [rad_to_deg(atan2(d.z, absf(d.x))), rad_to_deg(asin(clampf(d.y, -1, 1)))]
		t.log_line("%s :%s" % [nm, s])
	var c: Vector3 = p.global_position + Vector3(-0.5, 0, 0)
	for nm in ["idle", "walk"]:
		for a in [ch, g]:
			a.anim.play(nm, 0.0); a.anim.seek(a.anim_length(nm) * 0.3, true); a.anim.pause()
		await t.view(c + Vector3(0, 1.6, -1.6), c + Vector3(0, 1.35, 0))
		await t.wait(3)
		await t.shot("%s_face" % nm)
		await t.view(c + Vector3(0.05, 2.9, -0.3), c + Vector3(0, 1.3, 0))
		await t.wait(3)
		await t.shot("%s_dessus" % nm)
		await t.view(c + Vector3(1.9, 1.5, 0), c + Vector3(0, 1.35, 0))
		await t.wait(3)
		await t.shot("%s_profil" % nm)
