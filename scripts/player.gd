extends CharacterBody3D
## Contrôleur 3e personne : déplacement relatif à la caméra, saut, sprint,
## caméra orbitale (souris ou Q/E).

@export var walk_speed := 5.0
@export var sprint_speed := 9.0
@export var jump_velocity := 6.5
@export var turn_speed := 12.0
@export var mouse_sensitivity := 0.003
@export var cam_key_speed := 2.2

@onready var cam_pivot: Node3D = $CameraPivot
@onready var spring: SpringArm3D = $CameraPivot/SpringArm3D
@onready var visual: Node3D = $Visual

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	spring.add_excluded_object(get_rid())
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

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_y := Basis(Vector3.UP, cam_pivot.global_rotation.y)
	var dir := (basis_y * Vector3(input.x, 0, input.y)).normalized()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed

	if dir != Vector3.ZERO:
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		var target := atan2(-dir.x, -dir.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target, turn_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, speed * 8 * delta)
		velocity.z = move_toward(velocity.z, 0, speed * 8 * delta)

	move_and_slide()

## État lisible par les tests.
func debug_state() -> Dictionary:
	return {
		"position": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)],
		"on_floor": is_on_floor(),
		"speed": snappedf(Vector2(velocity.x, velocity.z).length(), 0.01),
		"facing": snappedf(visual.rotation.y, 0.01),
	}
