extends RefCounted
## Dessine le squelette (os principaux) par-dessus le modèle en pose de repos,
## de face et de profil, pour vérifier la place des articulations dans le corps.
const MAIN := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]

func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.set_physics_process(false)
	p.global_position = Vector3(-14, 0.2, 52)
	await t.wait(5)
	var c: Vector3 = p.global_position
	var chars := [p.character]
	var n := Node3D.new()
	n.set_script(preload("res://scripts/characters/character.gd"))
	n.character_id = "garde"
	p.get_parent().add_child(n)
	n.global_position = c + Vector3(-1.6, 0, 0)
	n.rotation.y = PI
	chars.append(n)
	await t.wait(3)
	p.visual.rotation.y = 0.0
	for ch in chars:
		ch.set_process(false)
		ch.anim.stop()
		ch.skeleton.reset_bone_poses()
		var an := OS.get_environment("ANIM")
		if an != "":
			ch.anim.play(an, 0.0); ch.anim.seek(ch.anim_length(an) * 0.3, true); ch.anim.pause()
		for mi in ch.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.8, 0.8, 0.8, 0.45)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mi.set_surface_override_material(si, m)
		await t.wait(2)
		_draw(ch.skeleton)
	await t.wait(3)
	var mid := c + Vector3(-0.8, 0, 0)
	await t.view(mid + Vector3(0, 1.0, -3.6), mid + Vector3(0, 0.95, 0))
	await t.wait(3)
	await t.shot("01_face")
	await t.view(mid + Vector3(3.6, 1.0, 0.0), mid + Vector3(0, 0.95, 0))
	await t.wait(3)
	await t.shot("02_profil")
	for i in 2:
		var ch = chars[i]
		var o: Vector3 = ch.global_position
		await t.view(o + Vector3(0, 1.1, -1.7), o + Vector3(0, 1.0, 0))
		await t.wait(3)
		await t.shot("03_face_%s" % ch.character_id)
		await t.view(o + Vector3(1.7, 1.0, 0), o + Vector3(0, 0.95, 0))
		await t.wait(3)
		await t.shot("04_profil_%s" % ch.character_id)

func _draw(sk: Skeleton3D) -> void:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.no_depth_test = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = 10
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for nm in MAIN:
		pass
	im.surface_end()
	var mi0 := MeshInstance3D.new()
	mi0.mesh = im
	sk.add_child(mi0)
	sk.set_meta("overlay", im)
	sk.set_meta("overlay_mat", mat)
	_redraw(sk)

func _redraw(sk: Skeleton3D) -> void:
	var im: ImmediateMesh = sk.get_meta("overlay")
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES, sk.get_meta("overlay_mat"))
	for nm in MAIN:
		var i := sk.find_bone(nm)
		if i < 0: continue
		var pa := sk.get_bone_parent(i)
		if pa < 0: continue
		var a := sk.get_bone_global_pose(pa).origin
		var b := sk.get_bone_global_pose(i).origin
		im.surface_set_color(Color(1, 0.2, 0.1)); im.surface_add_vertex(a)
		im.surface_set_color(Color(1, 0.9, 0.1)); im.surface_add_vertex(b)
		# petite croix à l'articulation
		for d in [Vector3(0.025, 0, 0), Vector3(0, 0.025, 0), Vector3(0, 0, 0.025)]:
			im.surface_set_color(Color(0.1, 1, 0.3)); im.surface_add_vertex(b - d)
			im.surface_set_color(Color(0.1, 1, 0.3)); im.surface_add_vertex(b + d)
	im.surface_end()
