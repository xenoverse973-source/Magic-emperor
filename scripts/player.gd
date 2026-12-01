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

var swimming := false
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

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	spring.add_excluded_object(get_rid())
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

	var wl := water_level()
	swimming = wl - global_position.y > swim_depth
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

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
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

	_step_up(delta)
	if swimming:
		_climb_out(delta)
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

## Se hisser hors de l'eau : en nageant contre un rebord (quai, berge raide)
## dont le haut est à portée de bras, le personnage monte dessus.
@export var climb_reach := 2.8
func _climb_out(delta: float) -> void:
	var horiz := Vector3(velocity.x, 0, velocity.z)
	if horiz.length() < 0.5:
		return
	var motion := horiz.normalized() * 0.5
	if not test_move(global_transform, motion):
		return
	if test_move(global_transform, Vector3.UP * climb_reach):
		return
	var raised := global_transform.translated(Vector3.UP * climb_reach)
	if test_move(raised, motion * 1.6):
		return
	var hit := KinematicCollision3D.new()
	if not test_move(raised.translated(motion * 1.6), Vector3.DOWN * (climb_reach + 0.5), hit):
		return
	global_position += Vector3.UP * climb_reach + motion * 1.6
	velocity.y = 0.0
	apply_floor_snap()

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

## État lisible par les tests.
func debug_state() -> Dictionary:
	return {
		"position": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)],
		"on_floor": is_on_floor(),
		"speed": snappedf(Vector2(velocity.x, velocity.z).length(), 0.01),
		"facing": snappedf(visual.rotation.y, 0.01),
		"zone": current_zone,
		"swimming": swimming,
	}
