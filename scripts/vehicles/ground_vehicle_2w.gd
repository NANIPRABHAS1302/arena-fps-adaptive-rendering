class_name GroundVehicle2W
extends VehicleBase
## 2-raycast RigidBody3D motorcycle suspension controller (`GROUND_2W`) with
## velocity-scaled upright stabilization, visual + physical chassis banking into turns,
## fast acceleration, handbrake rear skid, and spinning/steering wheels.

const UPRIGHT_TORQUE: float = 2800.0
const MAX_BANK_DEGREES: float = 22.0
const ROLLING_DRAG: float = 48.0

@onready var ray_front: RayCast3D = $Wheels/RayFront
@onready var ray_rear: RayCast3D = $Wheels/RayRear
@onready var mesh_front: Node3D = $Wheels/RayFront/WheelMesh
@onready var mesh_rear: Node3D = $Wheels/RayRear/WheelMesh
@onready var body_visual: Node3D = $BodyVisual

var _rays: Array[RayCast3D] = []
var _meshes: Array[Node3D] = []
var _is_front_flags: Array[bool] = [true, false]
var _current_steer_rad: float = 0.0
var _wheel_spin_rad: float = 0.0
var _visual_bank_rad: float = 0.0


## Initializes lowered center of mass, 2-wheel raycasts, and motorcycle config defaults.
func _ready() -> void:
	if config == null:
		config = VehicleConfig.create_motorcycle()
	super._ready()
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.32, 0.0)
	_rays = [ray_front, ray_rear]
	_meshes = [mesh_front, mesh_rear]
	var total_ray: float = config.suspension_rest_length + config.wheel_radius
	for ray: RayCast3D in _rays:
		if ray != null:
			ray.target_position = Vector3(0.0, -total_ray, 0.0)
			ray.add_exception(self)


## Steps 2-wheel Hooke's law suspension, traction, speed-sensitive steering, and banking.
func _physics_process(delta: float) -> void:
	_consume_fuel(delta)
	_step_steering(delta)

	var up_dir: Vector3 = global_transform.basis.y.normalized()
	var fwd_dir: Vector3 = -global_transform.basis.z.normalized()
	var right_dir: Vector3 = global_transform.basis.x.normalized()
	var fwd_speed: float = linear_velocity.dot(fwd_dir)
	var max_fwd_ms: float = config.max_speed_kmh / 3.6
	var max_rev_ms: float = config.max_reverse_kmh / 3.6

	_wheel_spin_rad = wrapf(_wheel_spin_rad - (fwd_speed * delta) / maxf(0.1, config.wheel_radius), -PI, PI)

	var grounded: int = 0
	for i: int in range(_rays.size()):
		var ray: RayCast3D = _rays[i]
		var w_mesh: Node3D = _meshes[i]
		if ray == null:
			continue
		ray.force_raycast_update()
		var is_front: bool = _is_front_flags[i]
		if not ray.is_colliding():
			_update_wheel_visual(w_mesh, -config.suspension_rest_length, is_front)
			continue

		grounded += 1
		var hit_dist: float = ray.global_position.distance_to(ray.get_collision_point())
		var comp: float = clampf(config.suspension_rest_length - (hit_dist - config.wheel_radius), 0.0, config.suspension_rest_length)
		_update_wheel_visual(w_mesh, -(hit_dist - config.wheel_radius), is_front)

		var offset: Vector3 = ray.global_position - global_position
		var wheel_vel: Vector3 = linear_velocity + angular_velocity.cross(offset)

		var spring_vel: float = wheel_vel.dot(up_dir)
		var susp_mag: float = clampf(comp * config.suspension_stiffness - spring_vel * config.suspension_damping, 0.0, config.max_suspension_force)
		apply_force(up_dir * susp_mag, offset)

		var w_fwd: Vector3 = fwd_dir.rotated(up_dir, _current_steer_rad) if is_front else fwd_dir
		var w_right: Vector3 = right_dir.rotated(up_dir, _current_steer_rad) if is_front else right_dir
		var grip: float = config.handbrake_grip if (_handbrake_input and not is_front) else config.lateral_grip
		var lat_force: float = clampf(-wheel_vel.dot(w_right) * grip * (mass * 0.5), -4200.0, 4200.0)
		apply_force(w_right * lat_force, offset)

		var drive_mag: float = _compute_drive_force(fwd_speed, max_fwd_ms, max_rev_ms)
		apply_force(w_fwd * drive_mag, offset)

	# Velocity-scaled upright stabilization with subtle turn banking
	var speed_factor: float = clampf(absf(fwd_speed) / 14.0, 0.0, 1.0)
	var target_bank_rad: float = _steer_input * deg_to_rad(MAX_BANK_DEGREES) * speed_factor
	_visual_bank_rad = lerpf(_visual_bank_rad, target_bank_rad, clampf(8.0 * delta, 0.0, 1.0))
	if body_visual != null:
		body_visual.rotation.z = _visual_bank_rad

	var desired_up: Vector3 = Vector3.UP.rotated(fwd_dir, _visual_bank_rad * 0.35).normalized()
	var upright_axis: Vector3 = up_dir.cross(desired_up)
	var stab_mult: float = 1.0 + speed_factor * 0.65 if grounded > 0 else 0.45
	apply_torque(upright_axis * UPRIGHT_TORQUE * stab_mult)


func _step_steering(delta: float) -> void:
	var speed_ratio: float = clampf(absf(get_speed_kmh()) / maxf(1.0, config.max_speed_kmh), 0.0, 1.0)
	var target_rad: float = _steer_input * deg_to_rad(config.max_steer_degrees) * lerpf(1.0, 0.38, speed_ratio)
	_current_steer_rad = lerpf(_current_steer_rad, target_rad, clampf(config.steer_speed * delta, 0.0, 1.0))


func _compute_drive_force(fwd_speed: float, max_fwd_ms: float, max_rev_ms: float) -> float:
	if _handbrake_input:
		return clampf(-fwd_speed * config.brake_force * 0.22, -config.brake_force * 0.5, config.brake_force * 0.5)
	if _driver == null or _is_destroyed or _fuel <= 0.0:
		return clampf(-fwd_speed * ROLLING_DRAG * 2.5, -900.0, 900.0)
	if absf(_throttle_input) < 0.05:
		return clampf(-fwd_speed * ROLLING_DRAG, -600.0, 600.0)
	if (_throttle_input > 0.0 and fwd_speed < -0.5) or (_throttle_input < 0.0 and fwd_speed > 0.5):
		return signf(_throttle_input) * (config.brake_force * 0.45)
	if (_throttle_input > 0.0 and fwd_speed >= max_fwd_ms) or (_throttle_input < 0.0 and fwd_speed <= -max_rev_ms):
		return 0.0
	return _throttle_input * (config.engine_force * 0.5) * (1.0 if _throttle_input > 0.0 else 0.55)


func _update_wheel_visual(w_mesh: Node3D, local_y: float, is_front: bool) -> void:
	if w_mesh == null:
		return
	w_mesh.position.y = local_y
	w_mesh.rotation = Vector3(_wheel_spin_rad, _current_steer_rad if is_front else 0.0, 0.0)
