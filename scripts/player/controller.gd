class_name PlayerController
extends CharacterBody3D
## First-person character controller with smooth captured-mouse look,
## WASD movement, sprint multiplier, jumping, and gravity.

signal health_changed(current_health: int, max_health: int)
signal died
signal respawned

@export_group("Vitals")
@export var max_health: int = 100

@export_group("Movement")
@export var walk_speed: float = 6.5
@export var sprint_multiplier: float = 1.6
@export var jump_velocity: float = 5.2
@export var ground_acceleration: float = 14.0
@export var ground_deceleration: float = 16.0
@export var air_acceleration: float = 4.0
@export var gravity_multiplier: float = 1.2

@export_group("Camera Look")
@export var mouse_sensitivity: float = 0.0022
@export var mouse_smooth_speed: float = 28.0
@export_range(10.0, 89.5, 0.5) var max_pitch_degrees: float = 89.0

@onready var eye_pivot: Node3D = $Eye
@onready var camera: Camera3D = $Eye/Camera3D

var _base_gravity: float = 9.8
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _current_yaw: float = 0.0
var _current_pitch: float = 0.0
var _is_sprinting: bool = false
var _current_health: int = 100
var _is_dead: bool = false
var _spawn_transform: Transform3D = Transform3D.IDENTITY


## Initializes gravity, health, spawn transform, camera orientation, and mouse capture.
func _ready() -> void:
	_spawn_transform = global_transform
	_current_health = max_health
	var default_gravity: Variant = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	_base_gravity = float(default_gravity)
	_target_yaw = rotation.y
	_current_yaw = rotation.y
	_target_pitch = eye_pivot.rotation.x
	_current_pitch = eye_pivot.rotation.x
	health_changed.emit(_current_health, max_health)
	set_mouse_captured(true)


## Handles mouse look motion, cursor capture toggling, and death-screen restart input.
func _unhandled_input(event: InputEvent) -> void:
	if _is_dead:
		if _is_restart_event(event):
			respawn()
		return

	if event.is_action_pressed(&"ui_cancel"):
		set_mouse_captured(false)
		return

	if event is InputEventMouseButton:
		var mouse_button_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button_event.pressed and mouse_button_event.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				set_mouse_captured(true)
				return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
		_accumulate_look_delta(motion_event.relative)


## Smoothly interpolates yaw and pitch each render frame for responsive mouse look.
func _process(delta: float) -> void:
	if _is_dead:
		return
	var blend: float = 1.0 - exp(-mouse_smooth_speed * delta)
	_current_yaw = lerpf(_current_yaw, _target_yaw, blend)
	_current_pitch = lerpf(_current_pitch, _target_pitch, blend)
	rotation.y = _current_yaw
	eye_pivot.rotation.x = _current_pitch


## Applies gravity, jumping, sprinting, and horizontal movement each physics tick.
func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity = Vector3.ZERO
		return
	if not is_on_floor():
		velocity.y -= _base_gravity * gravity_multiplier * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = jump_velocity

	var input_dir: Vector2 = Input.get_vector(
		&"move_left",
		&"move_right",
		&"move_forward",
		&"move_back"
	)
	var move_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	var wants_sprint: bool = Input.is_action_pressed(&"sprint") and move_dir.length_squared() > 0.0
	_is_sprinting = wants_sprint and is_on_floor()

	var target_speed: float = get_target_speed(wants_sprint)
	var target_velocity: Vector3 = move_dir * target_speed

	var accel: float = _select_horizontal_acceleration(move_dir)
	var horizontal_blend: float = clampf(accel * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target_velocity.x, horizontal_blend)
	velocity.z = lerpf(velocity.z, target_velocity.z, horizontal_blend)

	move_and_slide()


## Captures or releases the mouse cursor depending on the requested state.
func set_mouse_captured(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


## Returns the target horizontal speed in meters per second based on sprint state.
func get_target_speed(sprinting: bool) -> float:
	if sprinting:
		return walk_speed * sprint_multiplier
	return walk_speed


## Returns true while the player is actively sprinting on the ground.
func is_sprinting() -> bool:
	return _is_sprinting


## Returns the player's current health points.
func get_health() -> int:
	return _current_health


## Returns the player's maximum health points.
func get_max_health() -> int:
	return max_health


## Returns true while the player is in the defeated state awaiting respawn.
func is_dead() -> bool:
	return _is_dead


## Applies damage to the player, triggering the defeated state when health reaches 0.
func take_damage(amount: int) -> void:
	if _is_dead or amount <= 0:
		return
	_current_health = maxi(0, _current_health - amount)
	health_changed.emit(_current_health, max_health)
	if _current_health <= 0:
		_is_dead = true
		velocity = Vector3.ZERO
		set_mouse_captured(false)
		died.emit()


## Restores player health, spawn position, camera orientation, and active combat state.
func respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_target_yaw = rotation.y
	_current_yaw = rotation.y
	_target_pitch = 0.0
	_current_pitch = 0.0
	eye_pivot.rotation.x = 0.0
	_current_health = max_health
	_is_dead = false
	health_changed.emit(_current_health, max_health)
	set_mouse_captured(true)
	respawned.emit()


func _is_restart_event(event: InputEvent) -> bool:
	if event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_accept"):
		return true
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var code: Key = key_event.physical_keycode
			return code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE
	return false


func _accumulate_look_delta(relative_motion: Vector2) -> void:
	_target_yaw -= relative_motion.x * mouse_sensitivity
	var max_pitch_rad: float = deg_to_rad(max_pitch_degrees)
	_target_pitch = clampf(
		_target_pitch - relative_motion.y * mouse_sensitivity,
		-max_pitch_rad,
		max_pitch_rad
	)


func _select_horizontal_acceleration(move_dir: Vector3) -> float:
	if not is_on_floor():
		return air_acceleration
	if move_dir.length_squared() > 0.0:
		return ground_acceleration
	return ground_deceleration
