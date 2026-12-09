class_name PlayerController
extends CharacterBody3D
## Player root CharacterBody3D coordinating vitals, input routing, composed
## CharacterStateMachine locomotion/posture, and switchable FPS/TPS CameraRig.

signal health_changed(current_health: int, max_health: int)
signal died
signal respawned

@export_group("Vitals")
@export var max_health: int = 100

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var headroom_check: ShapeCast3D = $HeadroomCheck
@onready var body_visual: Node3D = $BodyVisual
@onready var state_machine: CharacterStateMachine = $CharacterStateMachine
@onready var camera_rig: CameraRig = $CameraRig

var _current_health: int = 100
var _is_dead: bool = false
var _spawn_transform: Transform3D = Transform3D.IDENTITY


## Initializes vitals, state machine, camera rig, and mouse capture on startup.
func _ready() -> void:
	_spawn_transform = global_transform
	_current_health = max_health
	if state_machine != null:
		state_machine.setup(self, collision_shape, camera_rig, body_visual, headroom_check)
	if camera_rig != null:
		camera_rig.setup(self, body_visual)
	health_changed.emit(_current_health, max_health)
	EventBus.player_health_changed.emit(_current_health, max_health)
	set_mouse_captured(true)


## Routes look motion, cursor capture, crouch, FPS/TPS view toggle, and respawn input.
func _unhandled_input(event: InputEvent) -> void:
	if _is_dead:
		if _is_restart_event(event):
			respawn()
		return

	if event.is_action_pressed(&"ui_cancel"):
		set_mouse_captured(false)
		return

	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				set_mouse_captured(true)
				return

	if event.is_action_pressed(&"toggle_view_mode") and camera_rig != null:
		camera_rig.toggle_view_mode()
		return

	if event.is_action_pressed(&"crouch") and state_machine != null:
		state_machine.toggle_crouch()
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if camera_rig != null:
			var motion: InputEventMouseMotion = event as InputEventMouseMotion
			camera_rig.apply_look_delta(motion.relative)


## Steps smooth camera yaw/pitch interpolation each render frame.
func _process(delta: float) -> void:
	if _is_dead or camera_rig == null:
		return
	camera_rig.step_look(delta)


## Delegates movement, sprint, crouch, coyote jump, and gravity to CharacterStateMachine.
func _physics_process(delta: float) -> void:
	if _is_dead or state_machine == null:
		velocity = Vector3.ZERO
		return

	var input_dir: Vector2 = Input.get_vector(
		&"move_left",
		&"move_right",
		&"move_forward",
		&"move_back"
	)
	var wants_sprint: bool = Input.is_action_pressed(&"sprint")
	var wants_jump: bool = Input.is_action_just_pressed(&"jump")
	state_machine.step_physics(delta, input_dir, wants_sprint, wants_jump)


## Captures or releases the mouse cursor depending on `captured`.
func set_mouse_captured(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


## Returns true while actively sprinting via CharacterStateMachine.
func is_sprinting() -> bool:
	return state_machine != null and state_machine.is_sprinting()


## Returns true while crouched via CharacterStateMachine.
func is_crouching() -> bool:
	return state_machine != null and state_machine.is_crouching()


## Returns the player's current health points.
func get_health() -> int:
	return _current_health


## Returns the player's maximum health points.
func get_max_health() -> int:
	return max_health


## Returns true while the player is in the defeated state awaiting respawn.
func is_dead() -> bool:
	return _is_dead


## Applies damage to the player, entering the defeated state when health reaches 0.
func take_damage(amount: int) -> void:
	if _is_dead or amount <= 0:
		return
	_current_health = maxi(0, _current_health - amount)
	health_changed.emit(_current_health, max_health)
	EventBus.player_health_changed.emit(_current_health, max_health)
	if _current_health <= 0:
		_is_dead = true
		velocity = Vector3.ZERO
		set_mouse_captured(false)
		died.emit()
		EventBus.player_died.emit("local_player")


## Restores spawn position, posture, camera orientation, health, and active combat state.
func respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	if state_machine != null:
		state_machine.reset_states()
	if camera_rig != null:
		camera_rig.reset_look(rotation.y)
	_current_health = max_health
	_is_dead = false
	health_changed.emit(_current_health, max_health)
	EventBus.player_health_changed.emit(_current_health, max_health)
	set_mouse_captured(true)
	respawned.emit()
	EventBus.player_respawned.emit("local_player")


func _is_restart_event(event: InputEvent) -> bool:
	if event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_accept"):
		return true
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var code: Key = key_event.physical_keycode
			return code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE
	return false
