extends RefCounted
## Contrôle visuel du CORPS DE RÉFÉRENCE masculin (registre : "corps_homme").
##   MODE=video  : marche sur sol quadrillé, corps de référence à côté de Zhuo Fan,
##                 même cadrage et même vitesse que walk_video (ANIM=walk par défaut).
##   MODE=plans  : (défaut) vues d'ensemble (repos, attente, marche, gestes) et gros
##                 plans des articulations (épaules, coudes, poignets, doigts, hanches,
##                 genoux, chevilles, visage) pendant la marche et l'attente.
## Vérifie aussi : modèle importé (pas le corps provisoire), 135 os, zones d'équipement
## (matériaux), morphs de corpulence à 0, animations chargées.
const ZONES := ["peau_tete", "peau_torse", "peau_bras", "peau_mains", "peau_jambes", "peau_pieds", "sous_vetement"]
const MORPHS := ["plus_mince", "plus_muscle", "plus_lourd"]

var t
var root: Node
var start := Vector3(0, 400.0, 0)

func run(test) -> void:
	t = test
	await t.wait(20)
	var p = t.player()
	p.set_physics_process(false)
	p.visual.rotation.y = 0.0
	root = p.get_parent()
	for c in root.get_children():
		if c is Node3D and c != p and not (c is Light3D) and not (c is Camera3D):
			c.visible = false
	_stage()
	var g := Node3D.new()
	g.set_script(preload("res://scripts/characters/character.gd"))
	g.character_id = "corps_homme"
	root.add_child(g)
	await t.wait(3)
	_checks(g)
	if OS.get_environment("MODE") == "video":
		await _video(p, g)
	else:
		p.visible = false
		await _plans(g)

func _stage() -> void:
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
	ground.global_position = start + Vector3(0, 0, -8)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-45, 35, 0)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.35
	root.add_child(fill)
	fill.rotation_degrees = Vector3(-20, 200, 0)

func _checks(g) -> void:
	var sk: Skeleton3D = g.skeleton
	t.check(sk != null and sk.get_bone_count() == 135, "corps_homme : modèle importé, %d os" % (sk.get_bone_count() if sk else 0))
	var mis: Array = g.find_children("*", "MeshInstance3D", true, false)
	var names := []
	var morphs_ok := true
	for mi in mis:
		for si in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(si)
			if m: names.append(m.resource_name)
		for mn in MORPHS:
			var bi: int = mi.find_blend_shape_by_name(mn)
			if bi < 0 or absf(mi.get_blend_shape_value(bi)) > 0.0001:
				morphs_ok = false
	var missing := []
	for z in ZONES:
		if not names.has(z): missing.append(z)
	t.check(missing.is_empty(), "zones d'équipement présentes (%s) ; manquantes : %s" % [", ".join(names), missing])
	t.check(morphs_ok and mis.size() > 0, "morphs de corpulence %s présents et à 0" % [MORPHS])
	t.check(g.mocap.size() >= 70, "corps_homme : %d animations de capture chargées" % g.mocap.size())

func _pose(chars: Array, nm: String, frac: float) -> void:
	for a in chars:
		a.set_process(false)
		if nm == "":
			a.anim.stop(); a.skeleton.reset_bone_poses()
		else:
			a.anim.play(nm, 0.0); a.anim.seek(a.anim_length(nm) * frac, true); a.anim.pause()

## Position monde d'un os.
func _bone(g, bone: String) -> Vector3:
	var sk: Skeleton3D = g.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin

## Caméra à `dist` de l'os, dans la direction `dir` (repère du personnage : +Z = devant, +X = sa gauche).
func _close(g, bone: String, dir: Vector3, dist: float, label: String) -> void:
	var c := _bone(g, bone)
	var d: Vector3 = (g.global_transform.basis * dir).normalized()
	await t.view(c + d * dist, c)
	await t.wait(2)
	await t.shot(label)

func _plans(g) -> void:
	g.global_position = start
	g.rotation.y = 0.0
	var mid := start + Vector3(0, 0.9, 0)
	var vues := [
		["00_repos_face", "", 0.0, Vector3(0, 0.1, 3.0)],
		["01_repos_profil", "", 0.0, Vector3(3.0, 0.1, 0)],
		["02_repos_dos", "", 0.0, Vector3(0, 0.1, -3.0)],
		["03_attente_face", "idle", 0.3, Vector3(0.8, 0.1, 2.9)],
		["04_marche_profil", "walk", 0.25, Vector3(3.0, 0.1, 0.4)],
		["05_marche_face", "walk", 0.5, Vector3(0.8, 0.1, 2.9)],
		["06_epee", "sword_horizontal", 0.45, Vector3(1.5, 0.3, 2.6)],
		["07_poings", "light_1", 0.3, Vector3(-1.2, 0.2, 2.7)],
		["08_salut", "salute", 0.5, Vector3(1.0, 0.2, 2.8)],
		["09_assis", "sit_idle", 0.5, Vector3(2.4, 0.1, 1.8)],
	]
	for v in vues:
		_pose([g], v[1], v[2])
		await t.view(mid + v[3] * 0.72, mid)
		await t.wait(3)
		await t.shot(v[0])
	# Gros plans : marche (4 phases) et attente.
	var phases := [["marche_a", "walk", 0.0], ["marche_b", "walk", 0.25], ["marche_c", "walk", 0.5],
		["marche_d", "walk", 0.75], ["attente", "idle", 0.3]]
	for ph in phases:
		_pose([g], ph[1], ph[2])
		await t.wait(2)
		var tag: String = ph[0]
		await _close(g, "UpperChest", Vector3(0.6, 0.35, 1.0), 0.75, "g_%s_epaules" % tag)
		await _close(g, "LeftLowerArm", Vector3(1.0, 0.15, 0.3), 0.5, "g_%s_coude" % tag)
		await _close(g, "LeftHand", Vector3(1.0, 0.2, 0.5), 0.38, "g_%s_poignet_doigts" % tag)
		await _close(g, "RightHand", Vector3(-0.6, 0.2, 1.0), 0.32, "g_%s_doigts_droite" % tag)
		await _close(g, "Hips", Vector3(0.5, 0.0, 1.0), 0.8, "g_%s_hanches" % tag)
		await _close(g, "LeftLowerLeg", Vector3(1.0, 0.1, 0.25), 0.6, "g_%s_genou" % tag)
		await _close(g, "LeftFoot", Vector3(1.0, 0.2, 0.4), 0.5, "g_%s_cheville" % tag)
		await _close(g, "Head", Vector3(0.25, 0.1, 1.0), 0.5, "g_%s_visage" % tag)
	# Gestes exigeants pour les épaules et les coudes.
	for ph in [["epee", "sword_horizontal", 0.45], ["poings", "light_1", 0.3]]:
		_pose([g], ph[1], ph[2])
		await t.wait(2)
		await _close(g, "UpperChest", Vector3(0.4, 0.4, 1.0), 0.9, "g_%s_epaules" % ph[0])
		await _close(g, "RightLowerArm", Vector3(-0.8, 0.3, 0.8), 0.6, "g_%s_coude_droit" % ph[0])
	# Assis : flexion forte des hanches et des genoux.
	_pose([g], "sit_idle", 0.5)
	await t.wait(2)
	await _close(g, "Hips", Vector3(0.8, 0.3, 1.0), 0.9, "g_assis_hanches")
	await _close(g, "LeftLowerLeg", Vector3(1.0, 0.3, 0.2), 0.6, "g_assis_genou")

func _video(p, g) -> void:
	var start_p := start
	p.global_position = start_p
	g.rotation.y = PI          # comme walk_video : les deux avancent vers -Z
	await t.wait(10)
	var nm := OS.get_environment("ANIM") if OS.get_environment("ANIM") != "" else "walk"
	var fps := 24.0
	var chars := [p.character, g]
	for a in chars: a.set_process(false)
	var speed: float = p.character._gait_speed(nm)
	var L: float = p.character.anim_length(nm)
	var Lg: float = g.anim_length(nm)
	var n := int(2.8 * fps)
	var k := 0
	for view in ["profil", "face"]:
		for f in n:
			var tm := f / fps
			var off := Vector3(0, 0, -speed * tm)
			p.global_position = start_p + off
			g.global_position = start_p + off + Vector3(0, 0, -1.6)
			p.character.anim.play(nm, 0.0); p.character.anim.seek(fmod(tm, L), true); p.character.anim.pause()
			g.anim.play(nm, 0.0); g.anim.seek(fmod(tm, Lg), true); g.anim.pause()
			var c: Vector3 = start_p + off + Vector3(0, 0, -0.8)
			if view == "profil":
				await t.view(c + Vector3(3.0, 0.95, 0), c + Vector3(0, 0.85, 0))
			else:
				await t.view(c + Vector3(1.4, 1.1, -3.2), c + Vector3(0, 0.85, 0))
			await t.wait(1)
			await t.shot("f_%04d" % k)
			k += 1
