class_name WeaponSystem
extends Node3D
## Equipment-driven weapon controller integrating InventoryComponent slots (1-4),
## CameraRig ADS zoom, RecoilController dynamic spread/kick, and DamagePipeline.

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
@onready var recoil_controller: RecoilController = get_node_or_null("RecoilController") as RecoilController

var _camera_rig: CameraRig = null
var _owner_player: PlayerController = null
var _inventory: InventoryComponent = null
var _economy: TacticalEconomy = null
var _throwables: ThrowableController = null
var _ray_exclude: Array[RID] = []
var _vfx: WeaponVFX = WeaponVFX.new()
var _cooldown_timer: float = 0.0
var _reload_timer: float = 0.0
var _is_reloading: bool = false
var _was_mouse_captured: bool = false
var _total_score: int = 0
var _rest_mesh_position: Vector3 = Vector3.ZERO
var _viewmodel_material: StandardMaterial3D = null

## Initializes CameraRig, PlayerController, RecoilController, and InventoryComponent.
func _ready() -> void:
	if recoil_controller == null:
		recoil_controller = RecoilController.new()
		add_child(recoil_controller)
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

## Updates cooldowns, reload timers, ADS zoom, recoil recovery, and firing each frame.
func _process(delta: float) -> void:
	_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()
	if weapon_mesh != null:
		weapon_mesh.position = weapon_mesh.position.lerp(_rest_mesh_position, clampf(recoil_recovery_speed * delta, 0.0, 1.0))
	if recoil_controller != null and _camera_rig != null:
		var offsets: Vector2 = recoil_controller.step_recovery(delta)
		_camera_rig.set_recoil_offset(offsets.x, offsets.y)
	var is_captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var can_act: bool = is_captured and _was_mouse_captured and not _is_player_blocked()
	_was_mouse_captured = is_captured
	var active: ItemData = _get_active_weapon()
	_update_ads_state(can_act, active)
	if not can_act or _is_reloading or active == null or (_throwables != null and _throwables.is_armed()):
		return
	var triggered: bool = Input.is_action_pressed(&"fire") if active.is_automatic else Input.is_action_just_pressed(&"fire")
	if triggered and _cooldown_timer <= 0.0:
		try_fire()

## Requests InventoryComponent to switch to slot `index` (`0`..`3`).
func switch_weapon(index: int) -> void:
	if _inventory != null:
		_inventory.select_slot(index)

## Fires the equipped firearm or melee slash with dynamic spread, recoil, and DamagePipeline.
func try_fire() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null or _is_reloading or _cooldown_timer > 0.0:
		return
	var slot_idx: int = _inventory.get_active_slot()
	var mods: Dictionary = _inventory.get_active_attachment_modifiers()
	var is_ads: bool = _camera_rig != null and _camera_rig.is_ads()
	var is_crouching: bool = _owner_player != null and _owner_player.is_crouching()
	var dynamic_spread: float = _compute_current_spread(active, mods, is_ads, is_crouching)
	if active.uses_ammo():
		var mag: int = _inventory.get_slot_mag_ammo(slot_idx)
		if mag <= 0:
			start_reload()
			return
		_inventory.set_slot_mag_ammo(slot_idx, mag - 1)
		if weapon_mesh != null and is_visible_in_tree():
			weapon_mesh.position.z = _rest_mesh_position.z + recoil_kick_distance
			_vfx.spawn_muzzle_flash(get_tree(), muzzle_point, muzzle_flash_lifetime)
		_apply_firearm_recoil(active, mods, is_ads, is_crouching)
	elif weapon_mesh != null and is_visible_in_tree():
		weapon_mesh.position.z = _rest_mesh_position.z - melee_lunge_distance
	_cooldown_timer = active.fire_interval
	_fire_hitscan_rays(active, dynamic_spread)
	fired.emit(active.crosshair_kick * float(mods["vertical_recoil_multiplier"]) * (0.65 if is_ads else 1.0), dynamic_spread)
	_emit_ammo()
	if active.uses_ammo() and _inventory.get_slot_mag_ammo(slot_idx) == 0 and _inventory.get_ammo_count(active.ammo_type_id) > 0:
		start_reload()

## Starts reloading the active firearm when below effective magazine capacity.
func start_reload() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null or not active.uses_ammo() or _is_reloading:
		return
	var slot_idx: int = _inventory.get_active_slot()
	var eff_mag: int = _inventory.get_effective_mag_size(slot_idx)
	if _inventory.get_slot_mag_ammo(slot_idx) >= eff_mag or _inventory.get_ammo_count(active.ammo_type_id) <= 0:
		return
	_is_reloading = true
	_reload_timer = active.reload_time
	if _camera_rig != null:
		_camera_rig.set_ads(false, 1.0)
	_emit_ammo()

## Emits current active weapon, effective magazine capacity, ammo pool, and score to HUD.
func emit_state() -> void:
	var active: ItemData = _get_active_weapon()
	if active == null:
		return
	var slot_idx: int = _inventory.get_active_slot()
	weapon_changed.emit(
		active.display_name, _inventory.get_slot_mag_ammo(slot_idx),
		_inventory.get_effective_mag_size(slot_idx), _inventory.get_ammo_count(active.ammo_type_id)
	)
	_emit_ammo()
	score_changed.emit(_total_score, 0)

## Returns the active equipped weapon's base spread in degrees.
func get_active_spread_degrees() -> float:
	var active: ItemData = _get_active_weapon()
	return active.spread_degrees if active != null else 0.6

## Resets weapon score, timers, recoil offsets, ADS state, and viewmodel styling on respawn.
func reset_loadout() -> void:
	_cooldown_timer = 0.0
	_reload_timer = 0.0
	_is_reloading = false
	_total_score = 0
	if recoil_controller != null:
		recoil_controller.reset()
	if _camera_rig != null:
		_camera_rig.set_recoil_offset(0.0, 0.0)
		_camera_rig.set_ads(false, 1.0)
	_apply_viewmodel_style()
	emit_state()

func _update_ads_state(can_act: bool, active: ItemData) -> void:
	if _camera_rig == null:
		return
	var wants_ads: bool = can_act and not _is_reloading and active != null and active.uses_ammo() and Input.is_action_pressed(&"aim_ads")
	var fov_mult: float = float(_inventory.get_active_attachment_modifiers()["ads_fov_multiplier"]) if (wants_ads and _inventory != null) else 1.0
	_camera_rig.set_ads(wants_ads, fov_mult)

func _compute_current_spread(active: ItemData, mods: Dictionary, is_ads: bool, is_crouching: bool) -> float:
	if recoil_controller == null:
		return active.spread_degrees
	var horiz_speed: float = Vector2(_owner_player.velocity.x, _owner_player.velocity.z).length() if _owner_player != null else 0.0
	return recoil_controller.compute_dynamic_spread(
		active.spread_degrees, is_crouching, horiz_speed, is_ads, float(mods["spread_multiplier"])
	)

func _apply_firearm_recoil(active: ItemData, mods: Dictionary, is_ads: bool, is_crouching: bool) -> void:
	if recoil_controller == null or _camera_rig == null:
		return
	var tier_rec: float = _economy.get_weapon_recoil_multiplier(_inventory.get_active_slot()) if (_economy != null and _inventory != null) else 1.0
	var offsets: Vector2 = recoil_controller.apply_shot_recoil(
		active.recoil_vertical_deg, active.recoil_horizontal_deg,
		float(mods["vertical_recoil_multiplier"]) * tier_rec, float(mods["horizontal_recoil_multiplier"]) * tier_rec, is_ads, is_crouching
	)
	_camera_rig.set_recoil_offset(offsets.x, offsets.y)

func _on_active_slot_changed(_slot_index: int, _weapon_item: ItemData) -> void:
	_is_reloading = false
	_reload_timer = 0.0
	_cooldown_timer = 0.14
	if recoil_controller != null:
		recoil_controller.reset()
	if _camera_rig != null:
		_camera_rig.set_ads(false, 1.0)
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
		_inventory.get_slot_mag_ammo(slot_idx), _inventory.get_effective_mag_size(slot_idx),
		_inventory.get_ammo_count(active.ammo_type_id), _is_reloading
	)

func _finish_reload() -> void:
	_is_reloading = false
	_reload_timer = 0.0
	var active: ItemData = _get_active_weapon()
	if active == null or not active.uses_ammo():
		return
	var slot_idx: int = _inventory.get_active_slot()
	var cur_mag: int = _inventory.get_slot_mag_ammo(slot_idx)
	var loaded: int = _inventory.consume_ammo(active.ammo_type_id, maxi(0, _inventory.get_effective_mag_size(slot_idx) - cur_mag))
	_inventory.set_slot_mag_ammo(slot_idx, cur_mag + loaded)
	_emit_ammo()

func _fire_hitscan_rays(active: ItemData, spread_degrees: float) -> void:
	if _camera_rig == null or _camera_rig.get_active_camera() == null:
		return
	var cam_basis: Basis = _camera_rig.get_active_camera().global_transform.basis
	var aim: Dictionary = _camera_rig.get_aim_ray(active.max_range)
	var origin: Vector3 = aim["origin"]
	var forward: Vector3 = aim["direction"]
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var spread_tan: float = tan(deg_to_rad(spread_degrees))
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
		var tier_dmg: float = _economy.get_weapon_damage_multiplier(_inventory.get_active_slot()) if (_economy != null and _inventory != null) else 1.0
		var hit_info: Dictionary = DamagePipeline.apply_weapon_hit(result["collider"], result["position"], active.damage * tier_dmg)
		var is_combat: bool = bool(hit_info["is_combat"])
		_vfx.spawn_impact(get_tree(), result["position"], result["normal"], is_combat, 0.28 if is_combat else impact_lifetime)
		earned_this_shot += int(hit_info["score"])
		hit_any = hit_any or is_combat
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
				_economy = _owner_player.get_node_or_null("TacticalEconomy") as TacticalEconomy
				_throwables = _owner_player.get_node_or_null("ThrowableController") as ThrowableController
				if _inventory != null:
					_inventory.active_slot_changed.connect(_on_active_slot_changed)
					_inventory.inventory_changed.connect(_on_inventory_changed)
		cursor = cursor.get_parent()
