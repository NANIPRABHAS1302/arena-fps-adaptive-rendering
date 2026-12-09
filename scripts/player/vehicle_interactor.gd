class_name VehicleInteractor
extends Node
## Child component on Player managing nearby VehicleBase detection, `[E]` mount/exit
## lifecycle, vehicle driving input routing, FPS cockpit / TPS chase toggle (`V`),
## and seamless WorldStreamer / Minimap / SafeZone tracking while driving.

const MOUNT_DISTANCE: float = 4.6

var _player: PlayerController = null
var _weapon: WeaponSystem = null
var _throwables: ThrowableController = null
var _active_vehicle: VehicleBase = null
var _nearby_vehicle: VehicleBase = null
var _showing_prompt: bool = false


## Resolves sibling Player components and hooks player death cleanup.
func _ready() -> void:
	_player = get_parent() as PlayerController
	if _player != null:
		_weapon = _player.get_node_or_null("CameraRig/FirstPersonCamera/WeaponMount") as WeaponSystem
		_throwables = _player.get_node_or_null("ThrowableController") as ThrowableController
		if not _player.died.is_connected(_on_player_died):
			_player.died.connect(_on_player_died)


## Handles `[E]` mount/exit, `[V]` vehicle camera toggle, and mouse orbit while driving.
func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _player.is_dead() or _player.is_inventory_open():
		return

	if _active_vehicle != null:
		if event.is_action_pressed(&"ui_cancel"):
			_player.set_mouse_captured(false)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_player.set_mouse_captured(true)
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed(&"interact"):
			exit_active_vehicle()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed(&"toggle_view_mode"):
			_active_vehicle.toggle_camera_mode()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_active_vehicle.apply_camera_look((event as InputEventMouseMotion).relative)
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(&"interact") and _nearby_vehicle != null and is_instance_valid(_nearby_vehicle):
		if _nearby_vehicle.can_enter() and mount_vehicle(_nearby_vehicle):
			get_viewport().set_input_as_handled()


## Updates nearby vehicle prompts on foot and syncs player transform + driving controls in-vehicle.
func _process(_delta: float) -> void:
	if _player == null or _player.is_dead():
		_clear_prompt()
		return

	if _active_vehicle != null:
		if not is_instance_valid(_active_vehicle):
			exit_active_vehicle()
			return
		_player.global_transform = _active_vehicle.get_driver_seat_transform()
		_player.velocity = _active_vehicle.linear_velocity
		if _player.is_inventory_open():
			_active_vehicle.set_drive_inputs(0.0, 0.0, true)
			_active_vehicle.set_collective_input(0.0)
		else:
			var throttle: float = Input.get_axis(&"move_back", &"move_forward")
			var steer: float = Input.get_axis(&"move_right", &"move_left")
			if _active_vehicle.is_aircraft():
				_active_vehicle.set_drive_inputs(throttle, steer, false)
				_active_vehicle.set_collective_input(Input.get_axis(&"crouch", &"jump"))
			else:
				_active_vehicle.set_drive_inputs(throttle, steer, Input.is_action_pressed(&"jump"))
				_active_vehicle.set_collective_input(0.0)
		return

	if _player.is_inventory_open():
		_clear_prompt()
		return

	_nearby_vehicle = _find_nearest_vehicle()
	if _nearby_vehicle != null:
		_showing_prompt = true
		EventBus.emit_interact_prompt(_nearby_vehicle.get_interact_prompt())
	else:
		_clear_prompt()


## Mounts the player into `vehicle`, parking on-foot physics/weapons and activating vehicle camera.
func mount_vehicle(vehicle: VehicleBase) -> bool:
	if vehicle == null or _player == null or _active_vehicle != null:
		return false
	if not vehicle.enter_vehicle(_player):
		return false

	_active_vehicle = vehicle
	if not _active_vehicle.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
		_active_vehicle.vehicle_destroyed.connect(_on_vehicle_destroyed)

	_clear_prompt()
	_set_on_foot_enabled(false)
	_player.global_transform = _active_vehicle.get_driver_seat_transform()
	return true


## Dismounts the player safely beside the active vehicle and restores on-foot controls/weapons.
func exit_active_vehicle() -> void:
	if _active_vehicle == null:
		return
	var veh: VehicleBase = _active_vehicle
	_active_vehicle = null
	var exit_xform: Transform3D = _player.global_transform
	if is_instance_valid(veh):
		if veh.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
			veh.vehicle_destroyed.disconnect(_on_vehicle_destroyed)
		exit_xform = veh.compute_safe_exit_transform()
		veh.exit_vehicle()

	if _player != null:
		_player.global_transform = exit_xform
		_player.velocity = Vector3.ZERO
		_set_on_foot_enabled(true)
		if _player.camera_rig != null:
			_player.camera_rig.reset_look(exit_xform.basis.get_euler().y)
			_player.camera_rig.set_view_mode(_player.camera_rig.get_view_mode())


## Returns true while the player is currently driving a vehicle.
func is_driving() -> bool:
	return _active_vehicle != null


func _set_on_foot_enabled(enabled: bool) -> void:
	if _player == null:
		return
	_player.set_physics_process(enabled)
	_player.set_process(enabled)
	_player.set_process_unhandled_input(enabled)
	if _player.collision_shape != null:
		_player.collision_shape.disabled = not enabled
	if _player.body_visual != null:
		_player.body_visual.visible = enabled
	if _weapon != null:
		_weapon.set_process(enabled)
		_weapon.set_process_unhandled_input(enabled)
		if not enabled:
			_weapon.visible = false
	if _throwables != null:
		_throwables.set_process_unhandled_input(enabled)


func _find_nearest_vehicle() -> VehicleBase:
	var best: VehicleBase = null
	var best_d2: float = MOUNT_DISTANCE * MOUNT_DISTANCE
	var p_pos: Vector3 = _player.global_position
	for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if not (node is VehicleBase):
			continue
		var veh: VehicleBase = node as VehicleBase
		var d2: float = p_pos.distance_squared_to(veh.global_position)
		if d2 <= best_d2:
			best_d2 = d2
			best = veh
	return best


func _clear_prompt() -> void:
	if _showing_prompt:
		_showing_prompt = false
		EventBus.emit_interact_prompt("")


func _on_vehicle_destroyed() -> void:
	exit_active_vehicle()


func _on_player_died() -> void:
	exit_active_vehicle()
