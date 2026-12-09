class_name VehicleBase
extends RigidBody3D
## Shared RigidBody3D base class for ARENA X vehicles handling driver/passenger seats,
## obstacle-checked exits, fuel, hull health, destruction effects, camera rig, and EventBus.

signal occupant_entered(occupant: Node3D)
signal occupant_exited(occupant: Node3D)
signal vehicle_destroyed

@export var config: VehicleConfig

@onready var seat_driver: Marker3D = get_node_or_null("SeatDriver") as Marker3D
@onready var exit_left: Marker3D = get_node_or_null("ExitLeft") as Marker3D
@onready var exit_right: Marker3D = get_node_or_null("ExitRight") as Marker3D
@onready var chase_pivot: Node3D = get_node_or_null("ChasePivot") as Node3D
@onready var chase_spring_arm: SpringArm3D = get_node_or_null("ChasePivot/ChaseSpringArm") as SpringArm3D
@onready var chase_camera: Camera3D = get_node_or_null("ChasePivot/ChaseSpringArm/ChaseCamera") as Camera3D
@onready var cockpit_camera: Camera3D = get_node_or_null("CockpitCamera") as Camera3D

var _driver: Node3D = null
var _health: float = 450.0
var _fuel: float = 100.0
var _is_destroyed: bool = false
var _is_cockpit_view: bool = false
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.22
var _throttle_input: float = 0.0
var _steer_input: float = 0.0
var _handbrake_input: bool = false
var _collective_input: float = 0.0
var _telemetry_acc: float = 0.0


## Initializes config defaults, health/fuel pools, group tag, and chase spring-arm exclusion.
func _ready() -> void:
	add_to_group(&"vehicles")
	if config == null:
		config = VehicleConfig.create_tactical_suv()
	_health = config.max_health
	_fuel = config.max_fuel
	if chase_spring_arm != null:
		chase_spring_arm.add_excluded_object(get_rid())


## Smoothly updates driver camera orbit and broadcasts live vehicle telemetry while occupied.
func _process(delta: float) -> void:
	if _driver == null:
		return
	if chase_pivot != null:
		chase_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	if cockpit_camera != null:
		cockpit_camera.rotation = Vector3(clampf(_cam_pitch * 0.65, -0.45, 0.45), clampf(_cam_yaw * 0.75, -1.1, 1.1), 0.0)

	_telemetry_acc += delta
	if _telemetry_acc >= 0.05:
		_telemetry_acc = 0.0
		_emit_telemetry()


## Mounts `occupant` into `SeatDriver` and activates the vehicle camera rig.
func enter_vehicle(occupant: Node3D) -> bool:
	if _driver != null or _is_destroyed or occupant == null:
		return false
	_driver = occupant
	_cam_yaw = 0.0
	_cam_pitch = -0.22
	_is_cockpit_view = false
	_activate_vehicle_camera()
	occupant_entered.emit(occupant)
	EventBus.emit_vehicle_entered(config.display_name, config.max_health)
	_emit_telemetry()
	return true


## Dismounts the active driver cleanly, clearing controls and emitting exit events.
func exit_vehicle() -> Node3D:
	if _driver == null:
		return null
	var prev: Node3D = _driver
	_driver = null
	_throttle_input = 0.0
	_steer_input = 0.0
	_handbrake_input = true
	if chase_camera != null:
		chase_camera.current = false
	if cockpit_camera != null:
		cockpit_camera.current = false
	occupant_exited.emit(prev)
	EventBus.emit_vehicle_exited(config.display_name)
	return prev


## Feeds live throttle (`-1..1`), steer (`-1..1`), and handbrake inputs from `VehicleInteractor`.
func set_drive_inputs(throttle: float, steer: float, handbrake: bool) -> void:
	if _driver == null or _is_destroyed:
		_throttle_input = 0.0
		_steer_input = 0.0
		_handbrake_input = true
		_collective_input = 0.0
		return
	_throttle_input = clampf(throttle, -1.0, 1.0)
	_steer_input = clampf(steer, -1.0, 1.0)
	_handbrake_input = handbrake


## Feeds vertical collective lift (`-1` descend .. `+1` ascend) for `AIRCRAFT` vehicles.
func set_collective_input(collective: float) -> void:
	_collective_input = clampf(collective, -1.0, 1.0) if (_driver != null and not _is_destroyed) else 0.0


## Returns true if this vehicle uses the `AIRCRAFT` flight physics family.
func is_aircraft() -> bool:
	return config != null and config.physics_family == VehicleConfig.PhysicsFamily.AIRCRAFT


## Returns current altitude (meters above world Y=0) for aircraft telemetry display.
func get_altitude_m() -> float:
	return maxf(0.0, global_position.y)


## Accumulates mouse look delta into the driver chase/cockpit camera orbit.
func apply_camera_look(relative_motion: Vector2, sensitivity: float = 0.0028) -> void:
	_cam_yaw -= relative_motion.x * sensitivity
	_cam_pitch = clampf(_cam_pitch - relative_motion.y * sensitivity, -1.05, 0.35)


## Toggles between TPS Chase (`SpringArm3D`) and FPS Dashboard Cockpit view (`V`).
func toggle_camera_mode() -> void:
	_is_cockpit_view = not _is_cockpit_view
	_activate_vehicle_camera()


## Computes a safe world exit transform (`ExitLeft`, `ExitRight`, or rear fallback) clear of geometry.
func compute_safe_exit_transform() -> Transform3D:
	var candidates: Array[Vector3] = []
	if exit_left != null:
		candidates.append(exit_left.global_position)
	if exit_right != null:
		candidates.append(exit_right.global_position)
	candidates.append(global_position + global_transform.basis.z * 3.4 + Vector3(0.0, 0.5, 0.0))
	candidates.append(global_position + Vector3(0.0, 2.4, 0.0))

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = 0.45
	for pt: Vector3 in candidates:
		var params: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		params.shape = sphere
		params.transform = Transform3D(Basis.IDENTITY, pt + Vector3(0.0, 0.9, 0.0))
		params.collision_mask = 1
		params.exclude = [get_rid()]
		if space.intersect_shape(params, 1).is_empty():
			return Transform3D(Basis(Vector3.UP, global_rotation.y), pt)
	return Transform3D(Basis(Vector3.UP, global_rotation.y), global_position + Vector3(0.0, 2.5, 0.0))


## Applies hull damage; disables engine, spawns non-shadow sparks, and ejects driver at 0 HP.
func take_damage(amount: float) -> int:
	if _is_destroyed or amount <= 0.0:
		return 0
	_health = maxf(0.0, _health - amount)
	if _driver != null:
		_emit_telemetry()
	if _health <= 0.0:
		_trigger_destruction()
		return 100
	return 0


## Returns the world transform of `SeatDriver` (used to sync player position while driving).
func get_driver_seat_transform() -> Transform3D:
	return seat_driver.global_transform if seat_driver != null else global_transform


## Returns current signed forward speed in km/h.
func get_speed_kmh() -> float:
	return linear_velocity.dot(-global_transform.basis.z) * 3.6


## Returns the active gear string (`R`, `N`, or `D`).
func get_gear_label() -> String:
	var spd: float = get_speed_kmh()
	if spd < -1.2 or (_throttle_input < -0.1 and spd < 1.5):
		return "R"
	if spd > 1.2 or _throttle_input > 0.1:
		return "D"
	return "N"


## Returns true if this vehicle is intact and has an available driver seat.
func can_enter() -> bool:
	return _driver == null and not _is_destroyed


## Returns true if the vehicle hull has been destroyed.
func is_destroyed() -> bool:
	return _is_destroyed


## Returns the readable interaction prompt shown when the player approaches this vehicle.
func get_interact_prompt() -> String:
	if _is_destroyed:
		return "%s (Destroyed)" % config.display_name
	return "[E] Drive %s" % config.display_name


func _consume_fuel(delta: float) -> void:
	if _driver == null or _is_destroyed or _fuel <= 0.0:
		return
	var rate: float = config.fuel_burn_per_sec * (1.0 if absf(_throttle_input) > 0.05 else 0.12)
	_fuel = maxf(0.0, _fuel - rate * delta)


func _activate_vehicle_camera() -> void:
	if cockpit_camera != null:
		cockpit_camera.current = _is_cockpit_view
	if chase_camera != null:
		chase_camera.current = not _is_cockpit_view


func _trigger_destruction() -> void:
	_is_destroyed = true
	_throttle_input = 0.0
	_steer_input = 0.0
	_handbrake_input = true
	_spawn_destruction_sparks()
	_emit_telemetry()
	vehicle_destroyed.emit()


func _spawn_destruction_sparks() -> void:
	var omni: OmniLight3D = OmniLight3D.new()
	omni.light_color = Color(1.0, 0.48, 0.12)
	omni.light_energy = 5.5
	omni.omni_range = 10.0
	omni.shadow_enabled = false
	omni.position = Vector3(0.0, 1.1, -0.8)
	add_child(omni)
	get_tree().create_timer(0.65).timeout.connect(omni.queue_free)


func _emit_telemetry() -> void:
	var fuel_pct: float = (_fuel / maxf(1.0, config.max_fuel)) * 100.0
	EventBus.emit_vehicle_telemetry(
		config.display_name, absf(get_speed_kmh()), get_gear_label(),
		fuel_pct, _health, config.max_health, _is_destroyed
	)
