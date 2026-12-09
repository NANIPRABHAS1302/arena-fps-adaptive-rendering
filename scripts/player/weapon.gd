class_name WeaponSystem
extends Node3D
## Equipment-driven weapon controller reading active slots (Primary 1, Primary 2,
## Sidearm Pistol, Melee Knife) from InventoryComponent and aiming via CameraRig.

signal weapon_changed(weapon_name: String, mag_ammo: int, mag_size: int, reserve_ammo: int)
signal ammo_changed(mag_ammo: int, mag_size: int, reserve_ammo: int, is_reloading: bool)
signal score_changed(total_score: int, delta_score: int)
signal fired(recoil_kick: float, spread_degrees: float)
signal hit_confirmed(is_target: bool)

@export var impact_lifetime: float = 0.85
@export var muzzle_flash_lifetime: float = 0.05
@export var recoil_kick_distance: float = 0.06
@export var melee_lunge_distance: float = 0.14
@export var recoil_recovery_speed: float = 16.0

@onready var weapon_mesh: MeshInstance3D = $WeaponMesh
@onready var muzzle_point: Marker3D = $MuzzlePoint

var _camera_rig: CameraRig = null
var _owner_player: PlayerController = null
var _inventory: InventoryComponent = null
var _ray_exclude: Array[RID] = []
var _vfx: WeaponVFX = WeaponVFX.new()
var _cooldown_timer: float = 0.0
var _reload_timer: float = 0.0
var _is_reloading: bool = false
var _was_mouse_captured: bool = false
var _total_score: int = 0
var _rest_mesh_position: Vector3 = Vector3.ZERO
var _viewmodel_material: StandardMaterial3D = null


## Initializes CameraRig, PlayerController, and InventoryComponent bindings.
func _ready() -> void:
	_resolve_owner_nodes()
	_was_mouse_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if weapon_mesh != null:
		_rest_mesh_position = weapon_mesh.position
		_viewmodel_material = StandardMaterial3D.new()
		_viewmodel_material.roughness = 0.5
		weapon_mesh.material_override = _viewmodel_material
	_apply_viewmodel_style()
	emit_state()


## Routes weapon slot keys (`1`-`4`) and manual reload (`R`) while cursor is captured.
func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or _is_player_blocked():
		return
	if event.is_action_pressed(&"weapon_1"):
		switch_weapon(InventoryComponent.SLOT_PRIMARY_1)
	elif event.is_action_pressed(&"weapon_2"):
		switch_weapon(InventoryComponent.SLOT_PRIMARY_2)
	elif event.is_action_pressed(&"weapon_3"):
		switch_weapon(InventoryComponent.SLOT_SIDEARM)
	elif event.is_action_pressed(&"weapon_4"):
		switch_weapon(InventoryComponent.SLOT_MELEE)
	elif event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_R:
			start_reload()


## Updates cooldowns, reload timers, firing triggers, and recoil recovery each frame.
func _process(delta: float) -> void:
	_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()
	if weapon_mesh != null:
		weapon_mesh.position = weapon_mesh.position.lerp(
			_rest_mesh_position, clampf(recoil_recovery_speed * delta, 0.0, 1.0)
		)
	var is_captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var can_fire: bool = is_captured and _was_mouse_captured
	_was_mouse_captured = is_captured
	if not can_fire or _is_reloading or _is_player_blocked():
		return
	var active: ItemData = _get_active_weapon()
	if active == null:
		return
	var triggered: bool = Input.is_action_pressed(&"fire") if active.is_automatic else Input.is_action_just_pressed(&"fire")
	if triggered and _cooldown_timer <= 0.0:
		try_fire()

## Requests InventoryComponent to switch to slot `index` (`0`..`3`).
func switch_weapon(index: int) -> void:
	if _inventory != null:
		_inventory.select_slot(index)

## Fires the equipped firearm or executes a short-range melee slash along CameraRig aim.
func try_fire() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null or _is_reloading or _cooldown_timer > 0.0:
		return
	var slot_idx: int = _inventory.get_active_slot()
	if active.uses_ammo():
		var mag: int = _inventory.get_slot_mag_ammo(slot_idx)
		if mag <= 0:
			start_reload()
			return
		_inventory.set_slot_mag_ammo(slot_idx, mag - 1)
		if weapon_mesh != null and is_visible_in_tree():
			weapon_mesh.position.z = _rest_mesh_position.z + recoil_kick_distance
			_vfx.spawn_muzzle_flash(get_tree(), muzzle_point, muzzle_flash_lifetime)
	elif weapon_mesh != null and is_visible_in_tree():
		weapon_mesh.position.z = _rest_mesh_position.z - melee_lunge_distance
	_cooldown_timer = active.fire_interval
	_fire_hitscan_rays(active)
	fired.emit(active.crosshair_kick, active.spread_degrees)
	_emit_ammo()
	if active.uses_ammo() and _inventory.get_slot_mag_ammo(slot_idx) == 0 and _inventory.get_ammo_count(active.ammo_type_id) > 0:
		start_reload()

## Starts reloading the active firearm when magazine is below capacity and reserve exists.
func start_reload() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null or not active.uses_ammo() or _is_reloading:
		return
	var slot_idx: int = _inventory.get_active_slot()
	if _inventory.get_slot_mag_ammo(slot_idx) >= active.mag_size or _inventory.get_ammo_count(active.ammo_type_id) <= 0:
		return
	_is_reloading = true
	_reload_timer = active.reload_time
	_emit_ammo()

## Emits current active weapon, ammo pool, and score state to HUD listeners.
func emit_state() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null:
		return
	var slot_idx: int = _inventory.get_active_slot()
	weapon_changed.emit(
		active.display_name, _inventory.get_slot_mag_ammo(slot_idx),
		active.mag_size, _inventory.get_ammo_count(active.ammo_type_id)
	)
	_emit_ammo()
	score_changed.emit(_total_score, 0)

## Returns the active equipped weapon's base spread in degrees.
func get_active_spread_degrees() -> float:
	var active: ItemData = _get_active_weapon()
	return active.spread_degrees if active != null else 0.6

## Resets weapon score, timers, and visual styling on player respawn.
func reset_loadout() -> void:
	_cooldown_timer = 0.0
	_reload_timer = 0.0
	_is_reloading = false
	_total_score = 0
	_apply_viewmodel_style()
	emit_state()

func _on_active_slot_changed(_slot_index: int, _weapon_item: ItemData) -> void:
	_is_reloading = false
	_reload_timer = 0.0
	_cooldown_timer = 0.14
	_apply_viewmodel_style()
	emit_state()

func _on_inventory_changed(_current_w: float, _max_w: float) -> void:
	_emit_ammo()

func _emit_ammo() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null:
		return
	var slot_idx: int = _inventory.get_active_slot()
	ammo_changed.emit(
		_inventory.get_slot_mag_ammo(slot_idx), active.mag_size,
		_inventory.get_ammo_count(active.ammo_type_id), _is_reloading
	)

func _finish_reload() -> void:
	_is_reloading = false
	_reload_timer = 0.0
	var active: ItemData = _get_active_weapon()
	if active == null or not active.uses_ammo():
		return
	var slot_idx: int = _inventory.get_active_slot()
	var current_mag: int = _inventory.get_slot_mag_ammo(slot_idx)
	var loaded: int = _inventory.consume_ammo(active.ammo_type_id, active.mag_size - current_mag)
	_inventory.set_slot_mag_ammo(slot_idx, current_mag + loaded)
	_emit_ammo()


func _fire_hitscan_rays(active: ItemData) -> void:
	if _camera_rig == null or _camera_rig.get_active_camera() == null:
		return
	var cam_basis: Basis = _camera_rig.get_active_camera().global_transform.basis
	var aim: Dictionary = _camera_rig.get_aim_ray(active.max_range)
	var origin: Vector3 = aim["origin"]
	var forward: Vector3 = aim["direction"]
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var spread_tan: float = tan(deg_to_rad(active.spread_degrees))
	var earned_this_shot: int = 0
	var hit_any: bool = false
	for _ray_i: int in range(active.pellets):
		var angle: float = randf() * TAU
		var radius: float = sqrt(randf()) * spread_tan
		var ray_dir: Vector3 = (forward + cam_basis.x * (cos(angle) * radius) + cam_basis.y * (sin(angle) * radius)).normalized()
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + ray_dir * active.max_range)
		query.exclude = _ray_exclude
		var result: Dictionary = space_state.intersect_ray(query)
		if result.is_empty():
			continue
		var collider: Object = result["collider"]
		var is_combat: bool = collider is EnemyUnit or collider is PracticeTarget
		_vfx.spawn_impact(get_tree(), result["position"], result["normal"], is_combat, 0.28 if is_combat else impact_lifetime)
		if collider is EnemyUnit:
			earned_this_shot += (collider as EnemyUnit).take_damage(active.damage)
			hit_any = true
		elif collider is PracticeTarget:
			earned_this_shot += (collider as PracticeTarget).apply_hit(active.damage, result["position"])
			hit_any = true
	if earned_this_shot > 0:
		_total_score += earned_this_shot
		score_changed.emit(_total_score, earned_this_shot)
		EventBus.score_changed.emit(_total_score, earned_this_shot)
	if hit_any:
		hit_confirmed.emit(true)

func _get_active_weapon() -> ItemData:
	return _inventory.get_active_weapon() if _inventory != null else null

func _apply_viewmodel_style() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null:
		return
	if weapon_mesh != null:
		weapon_mesh.scale = active.viewmodel_scale
	if _viewmodel_material != null:
		_viewmodel_material.albedo_color = active.viewmodel_color

func _is_player_blocked() -> bool:
	return _owner_player != null and (_owner_player.is_dead() or _owner_player.is_inventory_open())

func _resolve_owner_nodes() -> void:
	var cursor: Node = get_parent()
	while cursor != null:
		if cursor is CameraRig and _camera_rig == null:
			_camera_rig = cursor as CameraRig
		if cursor is CollisionObject3D:
			_ray_exclude.append((cursor as CollisionObject3D).get_rid())
			if cursor is PlayerController and _owner_player == null:
				_owner_player = cursor as PlayerController
				_owner_player.respawned.connect(reset_loadout)
				_inventory = _owner_player.get_node_or_null("InventoryComponent") as InventoryComponent
				if _inventory != null:
					_inventory.active_slot_changed.connect(_on_active_slot_changed)
					_inventory.inventory_changed.connect(_on_inventory_changed)
		cursor = cursor.get_parent()
