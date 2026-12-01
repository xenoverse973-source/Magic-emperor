extends RefCounted
## Squelette commun : profil humanoïde complet, extensions, animations, ressorts,
## démembrement.

func run(t) -> void:
	await t.wait(20)
	var ch = t.player().character
	var sk: Skeleton3D = ch.skeleton
	var prof := SkeletonProfileHumanoid.new()
	var missing := []
	for i in prof.bone_size:
		var nm := prof.get_bone_name(i)
		var bi := sk.find_bone(nm)
		if bi < 0:
			missing.append(nm)
		elif prof.get_bone_parent(i) != &"" and sk.get_bone_name(sk.get_bone_parent(bi)) != String(prof.get_bone_parent(i)):
			missing.append(nm + "(parent)")
	t.check(missing.is_empty(), "les 56 os du profil humanoïde standard sont présents et bien reliés %s" % [missing])
	t.log_line("os au total : %d" % sk.get_bone_count())
	var groups := {"visage": ["BrowInner", "Lid", "Cheek", "Lip", "Nose", "Tongue", "Jaw", "Eye"], "doigts": ["Thumb", "Index", "Middle", "Ring", "Little"],
		"torsion": ["Twist"], "cheveux": ["Hair"], "vêtements": ["Skirt", "Sash", "Cape", "Scarf", "Sleeve"], "attaches": ["Socket"]}
	for g in groups:
		var n := 0
		for i in sk.get_bone_count():
			for key in groups[g]:
				if key in sk.get_bone_name(i):
					n += 1
					break
		t.check(n > 0, "  %s : %d os" % [g, n])
	var head := sk.get_bone_global_rest(sk.find_bone("Head")).origin.y
	t.log_line("taille approximative : tête à %.2f m" % head)
	# Animations : chacune modifie bien la pose, sans valeurs invalides.
	for a in ch.ANIMS:
		ch.play(a, 0.0)
		ch.anim.seek(ch.ANIMS[a] * 0.3, true)
		var q: Quaternion = sk.get_bone_pose_rotation(sk.find_bone("LeftUpperLeg"))
		var qa: Quaternion = sk.get_bone_pose_rotation(sk.find_bone("LeftUpperArm"))
		var ok := q.is_finite() and qa.is_finite() and not qa.is_equal_approx(sk.get_bone_rest(sk.find_bone("LeftUpperArm")).basis.get_rotation_quaternion())
		t.check(ok, "animation « %s » appliquée" % a)
	# Ressorts : en courant, la cape et la robe se soulèvent vers l'arrière.
	Input.action_press("sprint"); Input.action_press("move_forward")
	await t.wait(90)
	var cape_tip := sk.get_bone_global_pose(sk.find_bone("Cape_5")).origin
	var cape_rest := sk.get_bone_global_rest(sk.find_bone("Cape_5")).origin
	Input.action_release("move_forward"); Input.action_release("sprint")
	t.check(cape_tip.z < cape_rest.z - 0.05, "la cape flotte vers l'arrière en courant (Δz = %.2f)" % (cape_tip.z - cape_rest.z))
	await t.wait(60)
	t.check(ch.state == "idle", "retour au repos à l'arrêt (état=%s)" % ch.state)
	# Démembrement : le bras gauche se détache et tombe.
	var rb: RigidBody3D = ch.detach("bras_gauche", Vector3(0, 3, 2))
	var meshes := rb.find_children("*", "MeshInstance3D", true, false) if rb else []
	var tris := 0
	for m in meshes:
		for si in m.mesh.get_surface_count():
			tris += m.mesh.surface_get_array_index_len(si) / 3
	t.check(rb != null and tris > 50, "bras gauche détaché (%d morceaux de maillage, %d triangles)" % [meshes.size(), tris])
	var y0 := rb.global_position.y
	await t.wait(90)
	t.check(rb.global_position.y < y0 - 0.3, "le morceau tombe (%.2f -> %.2f)" % [y0, rb.global_position.y])
	t.check(ch.detach("bras_gauche") == null, "on ne détache pas deux fois le même membre")
