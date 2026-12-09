class_name AircraftVTOL
extends VehicleBase
## RigidBody3D Light Scout Helicopter / VTOL controller (`AIRCRAFT`) using
## apply_central_force collective lift/hover (`Space` up / `C` down), forward/back
## cyclic thrust (`W`/`S`), yaw/bank (`A`/`D`), auto-level damping, 140 m ceiling,
## and animated spinning main + tail rotors (zero shadow-casting lights).

const ALTITUDE_CEILING_M: float = 140.0
const MAX_CLIMB_SPEED: float = 14.0
const YAW_TORQUE: float = 3600.0
const AUTO_LEVEL_TORQUE: float = 7500.0

@onready var main_rotor: Node3D = $BodyVisual/MainRotorPivot
@onready var tail_rotor: Node3D = $BodyVisual/TailRotorPivot
@onready var body_visual: Node3D = $BodyVisual

var _gravity: float = 9.8
var _rotor_rpm: float = 0.0
var _visual_pitch: float = 0.0
var _visual_roll: float = 0.0


## Initializes helicopter config defaults, gravity lookup, and stable flight damping.
func _ready() -> void:
	if config == null:
		config = VehicleConfig.create_helicopter()
	super._ready()
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.25, 0.0)


## Spins main and tail rotors smoothly proportional to engine state and visual cyclic tilt.
func _process(delta: float) -> void:
	super._process(delta)
	var target_rpm: float = 22.0 if (_driver != null and not _is_destroyed and _fuel > 0.0) else 0.0
	_rotor_rpm = lerpf(_rotor_rpm, target_rpm, clampf(2.4 * delta, 0.0, 1.0))
	if main_rotor != null and _rotor_rpm > 0.05:
		main_rotor.rotate_y(_rotor_rpm * delta)
	if tail_rotor != null and _rotor_rpm > 0.05:
		tail_rotor.rotate_x(_rotor_rpm * 1.6 * delta)

	if body_visual != null:
		var t_pitch: float = -_throttle_input * 0.22 if _driver != null else 0.0
		var t_roll: float = _steer_input * 0.24 if _driver != null else 0.0
		_visual_pitch = lerpf(_visual_pitch, t_pitch, clampf(5.0 * delta, 0.0, 1.0))
		_visual_roll = lerpf(_visual_roll, t_roll, clampf(5.0 * delta, 0.0, 1.0))
		body_visual.rotation = Vector3(_visual_pitch, 0.0, _visual_roll)


## Steps collective hover/climb lift, horizontal cyclic flight, yaw, and auto-level physics.
func _physics_process(delta: float) -> void:
	_consume_fuel(delta)
	var up_dir: Vector3 = global_transform.basis.y.normalized()
	var fwd_flat: Vector3 = Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z)
	fwd_flat = fwd_flat.normalized() if fwd_flat.length_squared() > 0.001 else Vector3.FORWARD

	# Auto-level torque keeps fuselage upright and predictable
	var level_axis: Vector3 = up_dir.cross(Vector3.UP)
	apply_torque(level_axis * AUTO_LEVEL_TORQUE)

	if _driver == null or _is_destroyed or _fuel <= 0.0:
		return

	# 1. Collective vertical lift with hover stabilization & altitude ceiling clamp
	var hover_force: float = mass * _gravity
	var target_vy: float = _collective_input * MAX_CLIMB_SPEED
	if global_position.y >= ALTITUDE_CEILING_M and target_vy > 0.0:
		target_vy = 0.0
	var vy_error: float = target_vy - linear_velocity.y
	var lift_mag: float = clampf(hover_force + vy_error * mass * 2.6, 0.0, hover_force * 2.15)
	apply_central_force(Vector3.UP * lift_mag)

	# 2. Horizontal cyclic thrust (W/S forward/reverse) + aerodynamic speed clamp
	var max_horiz_ms: float = config.max_speed_kmh / 3.6
	var horiz_vel: Vector3 = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if absf(_throttle_input) > 0.05:
		var thrust_scale: float = 1.0 if _throttle_input > 0.0 else 0.55
		var fwd_speed: float = horiz_vel.dot(fwd_flat)
		if not (_throttle_input > 0.0 and fwd_speed >= max_horiz_ms):
			apply_central_force(fwd_flat * (_throttle_input * config.engine_force * thrust_scale))
	else:
		apply_central_force(-horiz_vel * mass * 0.65)

	# 3. Yaw rotation (A/D)
	if absf(_steer_input) > 0.04:
		apply_torque(Vector3.UP * (_steer_input * YAW_TORQUE))


## Returns readable flight mode label (`HOV`, `ASC`, `DSC`, `FLY`) for VehicleHUDWidget.
func get_gear_label() -> String:
	if _is_destroyed:
		return "OFF"
	if _collective_input > 0.15:
		return "ASC"
	if _collective_input < -0.15:
		return "DSC"
	if Vector2(linear_velocity.x, linear_velocity.z).length() > 3.5:
		return "FLY"
	return "HOV"
