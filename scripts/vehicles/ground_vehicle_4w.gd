class_name GroundVehicle4W
extends VehicleBase
## Stable 4-raycast RigidBody3D suspension controller for ground 4-wheel vehicles
## (Tactical SUV/Car) with Hooke's law springs, lateral grip, speed-sensitive steering,
## handbrake drift, anti-roll stabilization, and animated wheel meshes.

const ANTI_ROLL_TORQUE: float = 5500.0
const ROLLING_DRAG: float = 160.0

@onready var ray_fl: RayCast3D = $Wheels/RayFL
@onready var ray_fr: RayCast3D = $Wheels/RayFR
@onready var ray_rl: RayCast3D = $Wheels/RayRL
@onready var ray_rr: RayCast3D = $Wheels/RayRR

@onready var mesh_fl: Node3D = $Wheels/RayFL/WheelMesh
@onready var mesh_fr: Node3D = $Wheels/RayFR/WheelMesh
@onready var mesh_rl: Node3D = $Wheels/RayRL/WheelMesh
@onready var mesh_rr: Node3D = $Wheels/RayRR/WheelMesh

var _wheel_rays: Array[RayCast3D] = []
var _wheel_meshes: Array[Node3D] = []
var _wheel_is_front: Array[bool] = [true, true, false, false]
var _current_steer_rad: float = 0.0
var _wheel_spin_rad: float = 0.0


## Initializes wheel raycast arrays, lowered center of mass, and suspension ray lengths.
func _ready() -> void:
	super._ready()
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.35, 0.0)
	_wheel_rays = [ray_fl, ray_fr, ray_rl, ray_rr]
	_wheel_meshes = [mesh_fl, mesh_fr, mesh_rl, mesh_rr]
	var total_ray: float = config.suspension_rest_length + config.wheel_radius
	for ray: RayCast3D in _wheel_rays:
		if ray != null:
			ray.target_position = Vector3(0.0, -total_ray, 0.0)
			ray.add_exception(self)


## Steps 4-wheel Hooke's law suspension, traction, steering, handbrake, and anti-roll physics.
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

	var grounded_count: int = 0
	for i: int in range(_wheel_rays.size()):
		var ray: RayCast3D = _wheel_rays[i]
		var w_mesh: Node3D = _wheel_meshes[i]
		if ray == null:
			continue
		ray.force_raycast_update()
		var is_front: bool = _wheel_is_front[i]

		if not ray.is_colliding():
			_update_wheel_visual(w_mesh, -config.suspension_rest_length, is_front)
			continue

		grounded_count += 1
		var hit_point: Vector3 = ray.get_collision_point()
		var hit_dist: float = ray.global_position.distance_to(hit_point)
		var compression: float = clampf(
			config.suspension_rest_length - (hit_dist - config.wheel_radius),
			0.0,
			config.suspension_rest_length
		)
		_update_wheel_visual(w_mesh, -(hit_dist - config.wheel_radius), is_front)

		var force_offset: Vector3 = ray.global_position - global_position
		var wheel_vel: Vector3 = linear_velocity + angular_velocity.cross(force_offset)

		# 1. Hooke's Law spring + damper vertical suspension force
		var spring_vel: float = wheel_vel.dot(up_dir)
		var susp_mag: float = clampf(
			compression * config.suspension_stiffness - spring_vel * config.suspension_damping,
			0.0,
			config.max_suspension_force
		)
		apply_force(up_dir * susp_mag, force_offset)

		# 2. Wheel-aligned forward and lateral axes (front wheels steer)
		var w_fwd: Vector3 = fwd_dir.rotated(up_dir, _current_steer_rad) if is_front else fwd_dir
		var w_right: Vector3 = right_dir.rotated(up_dir, _current_steer_rad) if is_front else right_dir

		# 3. Lateral tire grip (reduced on rear wheels during handbrake drift)
		var grip: float = config.handbrake_grip if (_handbrake_input and not is_front) else config.lateral_grip
		var lat_speed: float = wheel_vel.dot(w_right)
		var lat_force: float = clampf(-lat_speed * grip * (mass * 0.25), -11000.0, 11000.0)
		apply_force(w_right * lat_force, force_offset)

		# 4. Longitudinal drive, braking, and passive rolling resistance
		var drive_mag: float = _compute_wheel_drive_force(fwd_speed, max_fwd_ms, max_rev_ms)
		apply_force(w_fwd * drive_mag, force_offset)

	# 5. Gentle anti-roll stabilization to stay planted over Grassland hills
	if grounded_count > 0 and up_dir.dot(Vector3.UP) > 0.25:
		var stabilize_axis: Vector3 = up_dir.cross(Vector3.UP)
		apply_torque(stabilize_axis * ANTI_ROLL_TORQUE)


func _step_steering(delta: float) -> void:
	var speed_ratio: float = clampf(absf(get_speed_kmh()) / maxf(1.0, config.max_speed_kmh), 0.0, 1.0)
	var speed_scale: float = lerpf(1.0, 0.45, speed_ratio)
	var target_rad: float = _steer_input * deg_to_rad(config.max_steer_degrees) * speed_scale
	_current_steer_rad = lerpf(_current_steer_rad, target_rad, clampf(config.steer_speed * delta, 0.0, 1.0))


func _compute_wheel_drive_force(fwd_speed: float, max_fwd_ms: float, max_rev_ms: float) -> float:
	if _handbrake_input:
		return clampf(-fwd_speed * config.brake_force * 0.14, -config.brake_force * 0.35, config.brake_force * 0.35)
	if _driver == null or _is_destroyed or _fuel <= 0.0:
		return clampf(-fwd_speed * ROLLING_DRAG * 2.5, -2400.0, 2400.0)

	if absf(_throttle_input) < 0.05:
		return clampf(-fwd_speed * ROLLING_DRAG, -1600.0, 1600.0)

	# Braking when pressing opposite to travel direction
	if (_throttle_input > 0.0 and fwd_speed < -0.6) or (_throttle_input < 0.0 and fwd_speed > 0.6):
		return signf(_throttle_input) * (config.brake_force * 0.28)

	if _throttle_input > 0.0 and fwd_speed >= max_fwd_ms:
		return 0.0
	if _throttle_input < 0.0 and fwd_speed <= -max_rev_ms:
		return 0.0

	var per_wheel: float = config.engine_force * 0.25
	var limit_scale: float = (
		clampf(1.0 - (fwd_speed / max_fwd_ms) * 0.45, 0.25, 1.0)
		if _throttle_input > 0.0
		else 0.65
	)
	return _throttle_input * per_wheel * limit_scale


func _update_wheel_visual(w_mesh: Node3D, local_y: float, is_front: bool) -> void:
	if w_mesh == null:
		return
	w_mesh.position.y = local_y
	w_mesh.rotation = Vector3(_wheel_spin_rad, _current_steer_rad if is_front else 0.0, 0.0)
