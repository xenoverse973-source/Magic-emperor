extends RefCounted
## Compare, segment par segment, la direction des os de la source (clip brut) et
## de notre squelette après reciblage. CLIPS="idle,walk" FRACS="0.3".
const Retarget := preload("res://scripts/characters/retarget.gd")
const Rig := preload("res://scripts/characters/rig.gd")
const SEGS := [["Hips", "Spine"], ["Spine", "Chest"], ["Chest", "UpperChest"], ["UpperChest", "Neck"], ["Hips", "Neck"], ["Neck", "Head"], ["LeftUpperArm", "LeftLowerArm"], ["LeftLowerArm", "LeftHand"],
	["RightUpperArm", "RightLowerArm"], ["LeftUpperLeg", "LeftLowerLeg"], ["LeftLowerLeg", "LeftFoot"], ["LeftShoulder", "LeftUpperArm"], ["LeftFoot", "LeftToes"], ["RightFoot", "RightToes"]]

func run(t) -> void:
	var clips := Array(OS.get_environment("CLIPS").split(",")) if OS.get_environment("CLIPS") != "" else ["idle", "walk", "sword_idle", "talk_idle"]
	for name in clips:
		var root := Retarget.load_glb("res://tools/anim/clips/%s.glb" % name)
		t.get_tree().root.add_child(root)
		var src: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
		var pl: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
		var clip := ""
		for c in pl.get_animation_list():
			if c != "RESET": clip = c
		var map := Retarget.map_bones(src)
		var srest := Retarget._rest_globals(src)
		var C := Retarget._facing_fix(src, map, srest)
		var target := Rig.build()
		t.get_tree().root.add_child(target)
		var a := Retarget.convert(root, clip, target, ".", 30.0, true, true)
		var trest := Retarget._rest_globals(target)
		# rest : direction de chaque segment au repos
		var hs := ""
		for b in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]:
			if map.has(b): hs += " %s=%s/%.2f" % [b, src.get_bone_name(map[b]), (C * srest[map[b]].origin).y / (C * srest[map["Head"]].origin).y * 1.5625]
		t.log_line("%s hauteurs src (à l'échelle) :%s ; cible : Spine %.2f Chest %.2f UpperChest %.2f Neck %.2f" % [name, hs, trest[target.find_bone("Spine")].origin.y, trest[target.find_bone("Chest")].origin.y, trest[target.find_bone("UpperChest")].origin.y, trest[target.find_bone("Neck")].origin.y])
		var line := "%s REPOS :" % name
		for s in SEGS:
			if not (map.has(s[0]) and map.has(s[1])): continue
			var sd: Vector3 = C * (srest[map[s[1]]].origin - srest[map[s[0]]].origin)
			var td: Vector3 = trest[target.find_bone(s[1])].origin - trest[target.find_bone(s[0])].origin
			line += " %s>%s src(%s) cib(%s)" % [s[0].substr(0,6), s[1].substr(0,6), _d(sd), _d(td)]
		t.log_line(line)
		for f in [0.0, 0.3, 0.6]:
			var time: float = a.length * f
			pl.play(clip); pl.seek(time, true)
			for tr in a.get_track_count():
				var bn := String(a.track_get_path(tr)).get_slice(":", 1)
				var bi := target.find_bone(bn)
				if bi < 0: continue
				if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
					target.set_bone_pose_rotation(bi, a.rotation_track_interpolate(tr, time))
			line = "%s %d%% :" % [name, int(f * 100)]
			for s in SEGS:
				if not (map.has(s[0]) and map.has(s[1])): continue
				var sd: Vector3 = C * (src.get_bone_global_pose(map[s[1]]).origin - src.get_bone_global_pose(map[s[0]]).origin)
				var td: Vector3 = target.get_bone_global_pose(target.find_bone(s[1])).origin - target.get_bone_global_pose(target.find_bone(s[0])).origin
				line += " %s>%s Δ%.0f° src(%s) cib(%s)" % [s[0].substr(0,6), s[1].substr(0,6), rad_to_deg(sd.angle_to(td)), _d(sd), _d(td)]
			t.log_line(line)
		root.queue_free(); target.queue_free()

func _d(v: Vector3) -> String:
	v = v.normalized()
	return "%.2f,%.2f,%.2f" % [v.x, v.y, v.z]
