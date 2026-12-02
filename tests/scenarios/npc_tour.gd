extends RefCounted
## PNJ pilote (garde) : squelette commun, animations du jeu, variantes de couleurs.
## Captures : Zhuo Fan et trois gardes (une variante chacun) côte à côte, figés
## dans la même animation. Variable d'environnement NPC="garde" (défaut).
const Registry := preload("res://scripts/characters/registry.gd")

func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.global_position = Vector3(-14, 0.2, 52)
	p.visual.rotation.y = 0.0
	await t.wait(20)
	p.set_physics_process(false)
	var id := OS.get_environment("NPC")
	if id == "":
		id = "garde"
	var def: Dictionary = Registry.get_def(id)
	t.check(ResourceLoader.exists(def.get("modele", "")), "modèle du PNJ « %s » présent" % id)
	var c: Vector3 = p.global_position
	var npcs := []
	for i in 3:
		var n := Node3D.new()
		n.set_script(preload("res://scripts/characters/character.gd"))
		n.character_id = id
		n.variant = i
		p.get_parent().add_child(n)
		n.global_position = c + Vector3(-1.0 - i * 1.0, 0.0, 0.0)
		n.rotation.y = PI
		npcs.append(n)
	await t.wait(5)
	var g = npcs[0]
	var sk: Skeleton3D = g.skeleton
	t.check(sk != null and sk.get_bone_count() >= 100, "squelette commun sur le PNJ (%d os)" % (sk.get_bone_count() if sk else 0))
	var skinned := 0
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null or mi.skeleton != NodePath(""):
			skinned += 1
	t.check(skinned > 0, "maillage du PNJ lié au squelette")
	t.check(g.mocap.size() >= 70, "animations du jeu disponibles sur le PNJ (%d clips)" % g.mocap.size())
	var mats := 0
	for n in npcs:
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			if mi.get_surface_override_material(0) is ShaderMaterial:
				mats += 1
	t.check(mats >= 3, "variantes de couleurs appliquées")
	# Les mains suivent bien l'animation (pas de membre resté en pose T).
	g.anim.play("idle", 0.0)
	g.anim.seek(0.5, true)
	await t.wait(2)
	var hand: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand"))).origin
	t.check(hand.y < g.global_position.y + 1.2, "idle : bras baissés (main à %.2f m)" % (hand.y - g.global_position.y))
	var ch = p.character
	var all := [ch] + npcs
	for a in all:
		a.set_process(false)
	var mid := c + Vector3(-1.5, 0.0, 0.0)
	var shots := [
		["01_face", "idle", 0.3, mid + Vector3(0.0, 1.4, -5.2), mid + Vector3(0, 1.0, 0)],
		["02_marche", "walk", 0.25, mid + Vector3(3.5, 1.4, -4.2), mid + Vector3(0, 0.9, 0)],
		["03_course", "run", 0.3, mid + Vector3(3.5, 1.4, -4.2), mid + Vector3(0, 0.9, 0)],
		["04_attaque", "sword_horizontal", 0.45, mid + Vector3(-1.0, 1.4, -5.0), mid + Vector3(0, 1.0, 0)],
		["05_dos", "idle", 0.6, mid + Vector3(0.0, 1.5, 5.0), mid + Vector3(0, 1.0, 0)],
		["06_garde_proche", "idle", 0.3, c + Vector3(-1.0, 1.65, -1.5), c + Vector3(-1.0, 1.35, 0)],
		["07_salut", "salute", 0.4, mid + Vector3(1.5, 1.5, -4.5), mid + Vector3(0, 1.0, 0)],
		["09_mains", "idle", 0.3, c + Vector3(0.2, 1.1, -1.3), c + Vector3(0.0, 0.95, 0)],
		["10_poings", "light_1", 0.3, mid + Vector3(1.0, 1.4, -3.2), mid + Vector3(0, 1.1, 0)],
		["11_profil_marche", "walk", 0.3, mid + Vector3(5.0, 1.3, 0.0), mid + Vector3(0, 1.0, 0)],
	]
	for s in shots:
		for a in all:
			var nm: String = s[1]
			if not a.has_anim(nm):
				nm = "idle"
			a.anim.play(nm, 0.0)
			a.anim.seek(a.anim_length(nm) * s[2], true)
			a.anim.pause()
		await t.view(s[3], s[4])
		await t.wait(3)
		await t.shot(s[0])
	# Pluie : la tenue des PNJ se mouille aussi.
	for n in npcs:
		n.wetness = 1.0
		n._apply_wetness()
	await t.view(shots[0][3], shots[0][4])
	await t.wait(3)
	await t.shot("08_mouilles")
