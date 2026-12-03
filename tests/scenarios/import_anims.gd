extends RefCounted
## Recible les clips bruts de tools/anim/clips/*.glb sur le squelette commun et
## les enregistre dans assets/animations/<nom>.res.
## CLIPS="walk,run" : ne régénère que ces clips (les autres .res restent intacts).

const Retarget := preload("res://scripts/characters/retarget.gd")
const Rig := preload("res://scripts/characters/rig.gd")
const AnimNames := preload("res://scripts/characters/anim_names.gd")

func run(t) -> void:
	var dir := DirAccess.open("res://tools/anim/clips")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/animations"))
	var target := Rig.build()
	var n := 0
	var only := Array(OS.get_environment("CLIPS").split(",", false))
	for f in dir.get_files():
		if not f.ends_with(".glb"):
			continue
		var name := f.get_basename()
		if not only.is_empty() and not name in only:
			continue
		var root := Retarget.load_glb("res://tools/anim/clips/" + f)
		t.check(root != null, "lecture de %s" % f)
		if root == null:
			continue
		t.get_tree().root.add_child(root)
		var players := root.find_children("*", "AnimationPlayer", true, false)
		var sks := root.find_children("*", "Skeleton3D", true, false)
		t.check(players.size() > 0 and sks.size() > 0, "  %s contient squelette + animation" % f)
		if players.is_empty() or sks.is_empty():
			root.queue_free()
			continue
		var src: Skeleton3D = sks[0]
		var map := Retarget.map_bones(src)
		var names := []
		for i in src.get_bone_count():
			names.append(src.get_bone_name(i))
		t.log_line("  os source : %s" % [names])
		t.log_line("  os reconnus : %d / %d" % [map.size(), Retarget.ALIASES.size() + 30])
		var clips: PackedStringArray = players[0].get_animation_list()
		t.log_line("  clips : %s" % [clips])
		var clip := clips[0]
		for c in clips:
			if c != "RESET":
				clip = c
				break
		var loop := AnimNames.loops(name)   # liste partagée avec character.gd
		var a := Retarget.convert(root, clip, target, "Skeleton3D", 30.0, true, loop, name)
		var err := ResourceSaver.save(a, "res://assets/animations/%s.res" % name)
		t.check(err == OK, "  -> assets/animations/%s.res (%.2f s, %d pistes)" % [name, a.length, a.get_track_count()])
		root.queue_free()
		n += 1
	target.free()
	t.log_line("%d clip(s) reciblé(s)" % n)
