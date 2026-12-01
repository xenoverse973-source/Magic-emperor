extends RefCounted
## Exporte le corps provisoire en T-pose (maillages fusionnés en un seul) en GLB,
## pour le faire squeletter et animer par Higgsfield.
func run(t) -> void:
	await t.wait(5)
	var ch = t.player().character
	ch.anim.stop()
	ch.set_process(false)
	var sk: Skeleton3D = ch.skeleton
	sk.reset_bone_poses()
	await t.wait(3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root_inv: Transform3D = sk.global_transform.affine_inverse()
	var n := 0
	for mi in sk.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		# Uniquement le corps (pas les cheveux/vêtements flottants) : on garde tout, mais en un seul maillage.
		st.append_from(m.mesh, 0, root_inv * m.global_transform)
		n += 1
	var mesh := st.commit()
	var out := Node3D.new()
	out.name = "Mannequin"
	var mi2 := MeshInstance3D.new()
	mi2.name = "Corps"
	mi2.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.75, 0.7)
	mi2.material_override = mat
	out.add_child(mi2)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_scene(out, state)
	var path := ProjectSettings.globalize_path("res://tools/anim/mannequin_tpose.glb")
	var err := doc.write_to_filesystem(state, path)
	var aabb := mesh.get_aabb()
	t.log_line("maillages fusionnés : %d, export %s (err=%d), taille %s" % [n, path, err, aabb.size])
