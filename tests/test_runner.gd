extends Node
## Harnais de test automatique. Inactif en jeu normal.
## Activé en ligne de commande :  godot --path . -- --test=<scenario>
## Le scénario (tests/scenarios/<scenario>.gd) "joue" via des actions simulées,
## prend des captures et vérifie l'état. Résultats : tests/output/<scenario>/

var active := false
var scenario_name := ""
var out_dir := ""
var _log: Array = []
var _failures := 0
var _errors_seen := 0

func _enter_tree() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			scenario_name = arg.trim_prefix("--test=")
			active = true

func _ready() -> void:
	if not active:
		return
	out_dir = ProjectSettings.globalize_path("res://tests/output/%s" % scenario_name)
	DirAccess.make_dir_recursive_absolute(out_dir)
	for f in DirAccess.get_files_at(out_dir):   # repart d'un dossier propre
		DirAccess.remove_absolute(out_dir + "/" + f)
	# Empêche Godot d'importer les captures comme ressources du jeu.
	var gi := ProjectSettings.globalize_path("res://tests/output/.gdignore")
	if not FileAccess.file_exists(gi):
		FileAccess.open(gi, FileAccess.WRITE).close()
	var path := "res://tests/scenarios/%s.gd" % scenario_name
	if not ResourceLoader.exists(path):
		push_error("Scénario introuvable : " + path)
		get_tree().quit(2)
		return
	var script = load(path)
	if script == null or not script.can_instantiate():
		push_error("Scénario invalide (erreur de syntaxe ?) : " + path)
		get_tree().quit(2)   # ne jamais tourner indéfiniment
		return
	_run.call_deferred(script.new())

func _run(scenario) -> void:
	await wait(5)  # laisse la scène s'initialiser
	await scenario.run(self)
	_finish()

# --- API utilisée par les scénarios ---------------------------------------

func wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame

func hold(action: String, frames: int) -> void:
	Input.action_press(action)
	await wait(frames)
	Input.action_release(action)

func tap(action: String) -> void:
	await hold(action, 2)

func headless() -> bool:
	return DisplayServer.get_name() == "headless"

func shot(label: String) -> void:
	if headless():
		log_line("capture ignorée (mode sans rendu) : " + label)
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var file := "%s/%s.png" % [out_dir, label]
	img.save_png(file)
	log_line("capture : " + file)

func player() -> Node:
	return get_tree().get_first_node_in_group("player")

func state() -> Dictionary:
	var p := player()
	return p.debug_state() if p else {}

## Place une caméra libre (visite de la scène) et la rend active.
func view(from: Vector3, look_at_point: Vector3) -> void:
	var cam: Camera3D = get_tree().root.get_node_or_null("TourCam")
	if cam == null:
		cam = Camera3D.new()
		cam.name = "TourCam"
		cam.fov = 70
		cam.far = 2000
		get_tree().root.add_child(cam)
	cam.position = from
	cam.look_at(look_at_point)
	cam.make_current()
	await wait(3)

## Fait marcher le joueur jusqu'à `target` (x, z) en orientant la caméra.
## Renvoie false s'il reste bloqué ou n'arrive pas à temps.
func walk_to(target: Vector3, sprint := true, max_frames := -1, radius := 1.2) -> bool:
	var p = player()
	if max_frames < 0:
		max_frames = int(Vector2(target.x - p.global_position.x, target.z - p.global_position.z).length() / 3.0 * 60.0) + 300
	Input.action_press("move_forward")
	if sprint:
		Input.action_press("sprint")
	var ok := false
	var last: Vector3 = p.global_position
	for f in max_frames:
		var d: Vector3 = target - p.global_position
		d.y = 0
		if d.length() < radius:
			ok = true
			break
		p.cam_pivot.rotation.y = atan2(-d.x, -d.z)
		await get_tree().physics_frame
		if f % 45 == 44:
			if p.global_position.distance_to(last) < 0.3:
				log_line("  bloqué en %s en allant vers %s" % [p.debug_state().position, target])
				break
			last = p.global_position
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await wait(2)
	return ok

func check(cond: bool, msg: String) -> void:
	if cond:
		log_line("OK    " + msg)
	else:
		_failures += 1
		log_line("ÉCHEC " + msg)

func log_line(s: String) -> void:
	_log.append(s)
	print("[TEST] " + s)

func _finish() -> void:
	var report := {"scenario": scenario_name, "failures": _failures, "log": _log, "final_state": state()}
	var f := FileAccess.open(out_dir + "/report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	log_line("TERMINÉ : %d échec(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
