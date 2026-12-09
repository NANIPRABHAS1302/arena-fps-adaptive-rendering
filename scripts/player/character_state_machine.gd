class_name CharacterStateMachine
extends Node
## Composed, non-combinatorial character state machine managing orthogonal
## Locomotion (`IDLE`, `WALK`, `SPRINT`, `JUMP`, `FALL`) with coyote time & floor snap
## and Posture (`STAND`, `CROUCH`) with headroom clearance validation.

signal locomotion_changed(state_name: String)
signal posture_changed(posture_name: String)
signal jumped

enum Locomotion { IDLE, WALK, SPRINT, JUMP, FALL }
enum Posture { STAND, CROUCH }

const LOCOMOTION_NAMES: Array[String] = ["IDLE", "WALK", "SPRINT", "JUMP", "FALL"]
const POSTURE_NAMES: Array[String] = ["STAND", "CROUCH"]

@export_group("Locomotion")
@export var walk_speed: float = 6.5
@export var sprint_multiplier: float = 1.6
@export var crouch_speed_multiplier: float = 0.55
@export var jump_velocity: float = 5.2
@export var coyote_time: float = 0.14
@export var floor_snap_distance: float = 0.25
@export var ground_acceleration: float = 14.0
@export var ground_deceleration: float = 16.0
@export var air_acceleration: float = 4.5
@export var gravity_multiplier: float = 1.2

@export_group("Posture")
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.15
@export var stand_eye_height: float = 1.6
@export var crouch_eye_height: float = 1.02
@export var posture_lerp_speed: float = 14.0

var _body: CharacterBody3D = null
var _collision_shape: CollisionShape3D = null
var _capsule: CapsuleShape3D = null
var _eye_anchor: Node3D = null
var _body_visual: Node3D = null
var _headroom_check: ShapeCast3D = null

var _base_gravity: float = 9.8
var _locomotion: Locomotion = Locomotion.IDLE
var _posture: Posture = Posture.STAND
var _wants_crouch: bool = false
var _coyote_timer: float = 0.0
var _current_height: float = 1.8
var _current_eye_height: float = 1.6
var _sprint_boost_multiplier: float = 1.0
var _sprint_allowed: bool = true
var _is_swimming: bool = false
var _water_surface_y: float = -9999.0


## Binds the state machine to the owning CharacterBody3D, collider, eye rig, and headroom cast.
func setup(
	body: CharacterBody3D,
	collision_shape: CollisionShape3D,
	eye_anchor: Node3D,
	body_visual: Node3D,
	headroom_check: ShapeCast3D
) -> void:
	_body = body
	_collision_shape = collision_shape
	_eye_anchor = eye_anchor
	_body_visual = body_visual
	_headroom_check = headroom_check

	var default_gravity: Variant = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	_base_gravity = float(default_gravity)
	if _collision_shape != null and _collision_shape.shape is CapsuleShape3D:
		_capsule = _collision_shape.shape as CapsuleShape3D

	reset_states()


## Steps orthogonal posture and locomotion physics for the owning CharacterBody3D.
func step_physics(
	delta: float,
	input_dir: Vector2,
	wants_sprint: bool,
	wants_jump: bool
) -> void:
	if _body == null:
		return

	_update_posture(delta)
	if _is_swimming:
		_step_swim_physics(delta, input_dir)
		return

	var on_floor: bool = _body.is_on_floor()
	if on_floor:
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	var jumped_this_frame: bool = false
	if wants_jump and _coyote_timer > 0.0:
		_body.velocity.y = jump_velocity
		_coyote_timer = 0.0
		_body.floor_snap_length = 0.0
		jumped_this_frame = true
		jumped.emit()
	else:
		_body.floor_snap_length = floor_snap_distance if on_floor else 0.0
		if not on_floor:
			_body.velocity.y -= _base_gravity * gravity_multiplier * delta

	var move_dir: Vector3 = (_body.transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var can_sprint: bool = wants_sprint and _sprint_allowed and _posture == Posture.STAND and move_dir.length_squared() > 0.0
	var target_speed: float = get_target_speed(can_sprint)
	var target_vel: Vector3 = move_dir * target_speed

	var accel: float = _select_acceleration(on_floor, move_dir)
	var blend: float = clampf(accel * delta, 0.0, 1.0)
	_body.velocity.x = lerpf(_body.velocity.x, target_vel.x, blend)
	_body.velocity.z = lerpf(_body.velocity.z, target_vel.z, blend)

	_body.move_and_slide()
	_update_locomotion_state(jumped_this_frame, move_dir, can_sprint)


## Toggles crouch posture request; standing up waits until headroom is unobstructed.
func toggle_crouch() -> void:
	set_crouch(not _wants_crouch)


## Sets the desired crouch state; standing up is deferred if low cover blocks headroom.
func set_crouch(enabled: bool) -> void:
	_wants_crouch = enabled
	if enabled:
		_set_posture(Posture.CROUCH)
	elif _has_stand_headroom():
		_set_posture(Posture.STAND)


## Resets locomotion to `IDLE` and posture to `STAND` with full standing capsule height.
func reset_states() -> void:
	_wants_crouch = false
	_coyote_timer = 0.0
	_sprint_allowed = true
	_is_swimming = false
	_current_height = stand_height
	_current_eye_height = stand_eye_height
	_apply_height_geometry()
	_set_posture(Posture.STAND)
	_set_locomotion(Locomotion.IDLE)


## Returns the target horizontal speed (m/s) based on posture and sprint state.
func get_target_speed(sprinting: bool) -> float:
	if _posture == Posture.CROUCH:
		return walk_speed * crouch_speed_multiplier
	if sprinting:
		return walk_speed * sprint_multiplier * _sprint_boost_multiplier
	return walk_speed


## Sets an external sprint speed boost multiplier (e.g., `1.2` from Energy Drink).
func set_sprint_boost_multiplier(multiplier: float) -> void:
	_sprint_boost_multiplier = clampf(multiplier, 0.5, 2.0)


## Enables or disables sprinting based on stamina availability.
func set_sprint_allowed(allowed: bool) -> void:
	_sprint_allowed = allowed


## Enables or disables swimming/treading-water physics at `water_y`.
func set_swimming_state(swimming: bool, water_y: float = -9999.0) -> void:
	_is_swimming = swimming
	_water_surface_y = water_y


func _step_swim_physics(delta: float, input_dir: Vector2) -> void:
	var move_dir: Vector3 = (_body.transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var swim_speed: float = 5.0 * _sprint_boost_multiplier
	var blend: float = clampf(7.5 * delta, 0.0, 1.0)
	_body.velocity.x = lerpf(_body.velocity.x, move_dir.x * swim_speed, blend)
	_body.velocity.z = lerpf(_body.velocity.z, move_dir.z * swim_speed, blend)
	var vert_target: float = 0.0
	if Input.is_action_pressed(&"jump"):
		vert_target = 3.8
	elif Input.is_action_pressed(&"crouch"):
		vert_target = -3.6
	else:
		var target_float_y: float = _water_surface_y - 1.28
		vert_target = clampf((target_float_y - _body.global_position.y) * 2.8, -1.6, 2.0)
	_body.velocity.y = lerpf(_body.velocity.y, vert_target, clampf(6.0 * delta, 0.0, 1.0))
	_body.floor_snap_length = 0.0
	_body.move_and_slide()
	_set_locomotion(Locomotion.WALK if move_dir.length_squared() > 0.01 else Locomotion.IDLE)


## Returns the current orthogonal locomotion enum state.
func get_locomotion() -> Locomotion:
	return _locomotion


## Returns the uppercase name of the active locomotion state.
func get_locomotion_name() -> String:
	return LOCOMOTION_NAMES[_locomotion]


## Returns the current orthogonal posture enum state.
func get_posture() -> Posture:
	return _posture


## Returns the uppercase name of the active posture (`STAND` or `CROUCH`).
func get_posture_name() -> String:
	return POSTURE_NAMES[_posture]


## Returns true while actively in the `SPRINT` locomotion state.
func is_sprinting() -> bool:
	return _locomotion == Locomotion.SPRINT


## Returns true while in the `CROUCH` posture state.
func is_crouching() -> bool:
	return _posture == Posture.CROUCH


func _update_posture(delta: float) -> void:
	if not _wants_crouch and _posture == Posture.CROUCH and _has_stand_headroom():
		_set_posture(Posture.STAND)

	var target_h: float = crouch_height if _posture == Posture.CROUCH else stand_height
	var target_eye: float = crouch_eye_height if _posture == Posture.CROUCH else stand_eye_height
	var blend: float = clampf(posture_lerp_speed * delta, 0.0, 1.0)
	_current_height = lerpf(_current_height, target_h, blend)
	_current_eye_height = lerpf(_current_eye_height, target_eye, blend)
	_apply_height_geometry()


func _apply_height_geometry() -> void:
	if _capsule != null:
		_capsule.height = _current_height
	if _collision_shape != null:
		_collision_shape.position.y = _current_height * 0.5
	if _eye_anchor != null:
		_eye_anchor.position.y = _current_eye_height
	if _body_visual != null:
		_body_visual.scale.y = _current_height / stand_height


func _has_stand_headroom() -> bool:
	if _headroom_check == null:
		return true
	_headroom_check.force_shapecast_update()
	return not _headroom_check.is_colliding()


func _update_locomotion_state(
	jumped_this_frame: bool,
	move_dir: Vector3,
	can_sprint: bool
) -> void:
	var next_state: Locomotion = Locomotion.IDLE
	if jumped_this_frame or (not _body.is_on_floor() and _body.velocity.y > 0.15):
		next_state = Locomotion.JUMP
	elif not _body.is_on_floor():
		next_state = Locomotion.FALL
	elif move_dir.length_squared() > 0.01:
		next_state = Locomotion.SPRINT if can_sprint else Locomotion.WALK
	_set_locomotion(next_state)


func _select_acceleration(on_floor: bool, move_dir: Vector3) -> float:
	if not on_floor:
		return air_acceleration
	if move_dir.length_squared() > 0.0:
		return ground_acceleration
	return ground_deceleration


func _set_locomotion(next_state: Locomotion) -> void:
	if next_state == _locomotion:
		return
	_locomotion = next_state
	locomotion_changed.emit(LOCOMOTION_NAMES[_locomotion])


func _set_posture(next_posture: Posture) -> void:
	if next_posture == _posture:
		return
	_posture = next_posture
	var label: String = POSTURE_NAMES[_posture]
	posture_changed.emit(label)
	EventBus.emit_player_posture(label)
