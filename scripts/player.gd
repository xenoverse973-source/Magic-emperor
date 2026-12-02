extends CharacterBody3D
## Contrôleur 3e personne : déplacement relatif à la caméra, saut, sprint,
## caméra orbitale (souris ou Q/E).

@export var walk_speed := 5.0
@export var sprint_speed := 9.0
@export var jump_velocity := 6.5
@export var turn_speed := 12.0
@export var mouse_sensitivity := 0.003
@export var cam_key_speed := 2.2
@export var step_height := 0.55   ## hauteur de marche franchie automatiquement
@export var swim_speed := 3.6
@export var swim_depth := 1.35    ## profondeur d'eau (aux pieds) à partir de laquelle on nage

@export var climb_speed := 2.6
@export var climb_sprint_speed := 4.2
@export var climb_reach := 2.6     ## hauteur max d'un rebord dont on peut se hisser

var swimming := false
var climbing := false
var _climb_stall := 0.0
var wall_normal := Vector3.ZERO
var has_climbed := false   # a grimpé au moins une fois (tests, quêtes)
var has_swum := false   # a nagé au moins une fois (utile aux tests et aux quêtes)
var _waters := {}   # zones d'eau traversées : clé -> niveau de la surface

signal zone_changed(zone_id: String)

## Zones où se trouve le joueur (id -> volume). La plus petite = zone courante.
var _zones := {}
var current_zone := ""
var visited_zones := {}

@onready var cam_pivot: Node3D = $CameraPivot
@onready var spring: SpringArm3D = $CameraPivot/SpringArm3D
@onready var visual: Node3D = $Visual
var character: Node3D   ## personnage animé (squelette commun)
@export var character_id := "zhuo_fan"   ## modèle importé s'il existe, sinon corps provisoire

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	spring.add_excluded_object(get_rid())
	character = Node3D.new()
	character.name = "Character"
	character.set_script(preload("res://scripts/characters/character.gd"))
	character.character_id = character_id
	character.rotation.y = PI   # le personnage regarde +Z ; le contrôleur considère -Z comme l'avant
	visual.add_child(character)
	floor_snap_length = step_height + 0.1   # reste collé au sol en descendant les marches
	spring.rotation.x = -0.4  # caméra légèrement plongeante
	if not TestRunner.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_pivot.rotate_y(-event.relative.x * mouse_sensitivity)
		spring.rotation.x = clamp(spring.rotation.x - event.relative.y * mouse_sensitivity, -1.2, 0.35)
	elif event.is_action_pressed("toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	cam_pivot.rotate_y((Input.get_action_strength("cam_left") - Input.get_action_strength("cam_right")) * cam_key_speed * delta)

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if climbing:
		_climb(delta, input)
		return

	var wl := water_level()
	swimming = wl - global_position.y > swim_depth
	if swimming and character:
		character.soak()
	if swimming:
		has_swum = true
	if swimming:
		# Flotte la tête hors de l'eau ; Saut = se hisser (pour sortir sur la berge).
		var target_y := wl - swim_depth - 0.05
		velocity.y = clampf((target_y - global_position.y) * 4.0, -3.0, 3.0)
		if Input.is_action_pressed("jump"):
			velocity.y = 3.0
	elif not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var basis_y := Basis(Vector3.UP, cam_pivot.global_rotation.y)
	var dir := (basis_y * Vector3(input.x, 0, input.y)).normalized()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	if swimming:
		speed = swim_speed

	if dir != Vector3.ZERO:
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		var target := atan2(-dir.x, -dir.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target, turn_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, speed * 8 * delta)
		velocity.z = move_toward(velocity.z, 0, speed * 8 * delta)

	if dir != Vector3.ZERO and _try_start_climb(dir):
		return
	_step_up(delta)
	move_and_slide()

## Monte les petites marches : seulement si le déplacement est bloqué par une
## paroi quasi verticale (pas par une pente du sol), que la place est libre
## `step_height` plus haut, et qu'il y a bien un sol sur lequel se poser.
func _step_up(delta: float) -> void:
	if not is_on_floor():
		return
	var motion := Vector3(velocity.x, 0, velocity.z) * delta
	if motion.length() < 0.001:
		return
	motion = motion.normalized() * maxf(motion.length(), 0.15)
	var lifted := global_transform.translated(Vector3.UP * 0.06)   # décolle du sol pour ignorer la pente
	var hit := KinematicCollision3D.new()
	if not test_move(lifted, motion, hit):
		return
	if hit.get_normal().y > 0.7:
		return  # pente marchable (< 45°) : pas une marche
	if test_move(global_transform, Vector3.UP * step_height):
		return  # plafond
	var raised := global_transform.translated(Vector3.UP * step_height)
	if test_move(raised, motion):
		return  # vrai mur
	if not test_move(raised.translated(motion), Vector3.DOWN * step_height):
		return  # rien sur quoi se poser
	global_position.y += step_height
	apply_floor_snap()

# --- Escalade (façon Assassin's Creed) ------------------------------------------
# On s'accroche à toute paroi quasi verticale : en courant (sprint) vers elle, en
# sautant contre elle, en nageant contre elle (quai, berge) ou en tombant contre.
# Sur la paroi : avancer = monter, reculer = descendre, gauche/droite = latéral.
# En haut : on se hisse automatiquement. Saut = se décrocher en arrière.
# Obstacle bas (balustrade, comptoir) en courant : on l'enjambe.

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

## Paroi escaladable : tout ce qui est trop raide pour marcher (> 45°, la limite
## du sol du CharacterBody3D). Pas de « zone morte » où l'on ne peut ni marcher
## ni grimper.
func _is_wall(n: Vector3) -> bool:
	return absf(n.y) < 0.70

func _try_start_climb(dir: Vector3) -> bool:
	var chest := _ray(global_position + Vector3.UP * 1.3, global_position + Vector3.UP * 1.3 + dir * 0.9)
	if chest.is_empty():
		# Obstacle bas devant (genoux) mais rien à hauteur de poitrine : enjamber.
		if Input.is_action_pressed("sprint") and is_on_floor():
			var knee := _ray(global_position + Vector3.UP * 0.7, global_position + Vector3.UP * 0.7 + dir * 0.8)
			if not knee.is_empty() and _is_wall(knee.normal):
				return _try_mantle(knee.normal, 1.6)
		return false
	if not _is_wall(chest.normal):
		return false
	var wants := Input.is_action_pressed("sprint") or Input.is_action_pressed("jump") or not is_on_floor() or swimming
	if not wants:
		return false
	climbing = true
	has_climbed = true
	swimming = false
	wall_normal = chest.normal
	velocity = Vector3.ZERO
	return true

func _climb(delta: float, input: Vector2) -> void:
	if Input.is_action_just_pressed("jump"):
		climbing = false
		velocity = wall_normal * 4.5 + Vector3.UP * 4.0
		move_and_slide()
		return
	var hit := _ray(global_position + Vector3.UP * 1.2, global_position + Vector3.UP * 1.2 - wall_normal * 1.4)
	if hit.is_empty() or not _is_wall(hit.normal):
		# Plus de paroi devant la poitrine : le haut est atteint (ou on a lâché).
		if not _try_mantle(wall_normal, climb_reach):
			climbing = false
		return
	wall_normal = hit.normal
	var dist: float = (global_position + Vector3.UP * 1.2).distance_to(hit.position)
	var up := (Vector3.UP - wall_normal * wall_normal.dot(Vector3.UP)).normalized()
	var right := up.cross(wall_normal)
	var spd := climb_sprint_speed if Input.is_action_pressed("sprint") else climb_speed
	velocity = (up * -input.y + right * input.x) * spd - wall_normal * (dist - 0.5) * 6.0
	visual.rotation.y = atan2(wall_normal.x, wall_normal.z)
	# Montée : si plus de paroi à hauteur de tête, on se hisse.
	if input.y < -0.1:
		var head := _ray(global_position + Vector3.UP * 2.0, global_position + Vector3.UP * 2.0 - wall_normal * 1.4)
		if head.is_empty() and _try_mantle(wall_normal, climb_reach):
			return
	var y_before := global_position.y
	move_and_slide()
	# Bloqué en montant (rebord arrondi d'une falaise, bosse) : on tente de se
	# hisser un peu plus loin et plus haut.
	if input.y < -0.1 and global_position.y - y_before < spd * delta * 0.2:
		_climb_stall += delta
		if _climb_stall > 0.25:
			_climb_stall = 0.0
			for fwd in [0.9, 1.4, 2.0, 2.6]:
				if _try_mantle(wall_normal, climb_reach + 1.0, fwd):
					return
	else:
		_climb_stall = 0.0
	# Descente jusqu'au sol : on lâche.
	if input.y > 0.1 and is_on_floor():
		climbing = false

## Se hisser sur le dessus d'un rebord situé devant (à l'opposé de `n`).
func _try_mantle(n: Vector3, reach: float, fwd := 0.9) -> bool:
	var flat := Vector3(n.x, 0, n.z).normalized() if Vector2(n.x, n.z).length() > 0.1 else n
	var probe := global_position - flat * fwd + Vector3.UP * (reach + 0.6)
	var top := _ray(probe, probe + Vector3.DOWN * (reach + 1.2))
	if top.is_empty() or top.normal.y < 0.6:
		return false
	var h: float = top.position.y - global_position.y
	if h > reach + 0.05 or h < -0.2:
		return false
	var target := Transform3D(global_transform.basis, Vector3(probe.x, top.position.y + 0.05, probe.z))
	if test_move(target, Vector3.UP * 0.1):
		return false  # pas la place de se tenir debout
	global_position = target.origin
	velocity = Vector3.ZERO
	climbing = false
	apply_floor_snap()
	return true

# --- Eau -------------------------------------------------------------------------

func enter_water(key: String, level: float) -> void:
	_waters[key] = level

func exit_water(key: String) -> void:
	_waters.erase(key)

func water_level() -> float:
	var best := -INF
	for key in _waters:
		best = maxf(best, _waters[key])
	return best

# --- Zones (quêtes) ----------------------------------------------------------------

func enter_zone(id: String, volume: float) -> void:
	_zones[id] = volume
	visited_zones[id] = true
	_update_zone()

func exit_zone(id: String) -> void:
	_zones.erase(id)
	_update_zone()

func _update_zone() -> void:
	var best := ""
	var best_v := INF
	for id in _zones:
		if _zones[id] < best_v:
			best_v = _zones[id]
			best = id
	if best != current_zone:
		current_zone = best
		zone_changed.emit(best)

func _process(_delta: float) -> void:
	if character:
		character.set_locomotion(velocity, is_on_floor(), climbing, swimming)

## État lisible par les tests.
func debug_state() -> Dictionary:
	return {
		"position": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)],
		"on_floor": is_on_floor(),
		"speed": snappedf(Vector2(velocity.x, velocity.z).length(), 0.01),
		"facing": snappedf(visual.rotation.y, 0.01),
		"zone": current_zone,
		"swimming": swimming,
		"climbing": climbing,
	}
