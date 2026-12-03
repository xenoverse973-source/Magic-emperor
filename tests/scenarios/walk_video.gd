extends RefCounted
## Vidéo de marche sur sol quadrillé (repère pour voir les pieds glisser) :
## Zhuo Fan + corps nu d'essai, vitesse réelle du jeu. ANIM=walk
func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.set_physics_process(false)
	p.visual.rotation.y = 0.0
	var root: Node = p.get_parent()
	for c in root.get_children():
		if c is Node3D and c != p and not (c is Light3D) and not (c is Camera3D):
			c.visible = false
	var start := Vector3(0, 400.0, 0)
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var line := (x % 64) < 2 or (y % 64) < 2
			var chk := ((x / 64) + (y / 64)) % 2 == 0
			img.set_pixel(x, y, Color(0.25, 0.25, 0.27) if line else (Color(0.72, 0.70, 0.66) if chk else Color(0.66, 0.64, 0.60)))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.uv1_scale = Vector3(40, 40, 1)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(40, 40)   # 1 case = 0,5 m
	ground.mesh = pm; ground.material_override = mat
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-45, 35, 0)
	ground.global_position = start + Vector3(0, 0, -8)
	p.global_position = start
	await t.wait(10)
	var nm := OS.get_environment("ANIM") if OS.get_environment("ANIM") != "" else "walk"
	var fps := 24.0
	var chars := [p.character]
	var g: Node3D = null
	if ResourceLoader.exists("res://assets/characters/essai_mpfb/a_zhuo_rig.glb"):
		g = Node3D.new()
		g.set_script(preload("res://scripts/characters/character.gd"))
		g.character_id = "mpfb_a"
		root.add_child(g)
		g.rotation.y = PI
		chars.append(g)
	await t.wait(3)
	for a in chars: a.set_process(false)
	var speed: float = p.character._gait_speed(nm)
	var L: float = p.character.anim_length(nm)
	var n := int(2.8 * fps)
	var k := 0
	for view in ["profil", "face"]:
		for f in n:
			var tm := f / fps
			var off := Vector3(0, 0, -speed * tm)
			p.global_position = start + off
			if g: g.global_position = start + off + Vector3(0, 0, -1.6)
			for a in chars:
				a.anim.play(nm, 0.0); a.anim.seek(fmod(tm, L), true); a.anim.pause()
			var c: Vector3 = start + off + Vector3(0, 0, -0.8)
			if view == "profil":
				await t.view(c + Vector3(3.0, 0.95, 0), c + Vector3(0, 0.85, 0))
			else:
				await t.view(c + Vector3(1.4, 1.1, -3.2), c + Vector3(0, 0.85, 0))
			await t.wait(1)
			await t.shot("f_%04d" % k)
			k += 1
