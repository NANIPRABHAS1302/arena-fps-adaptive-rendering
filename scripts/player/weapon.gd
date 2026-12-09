class_name WeaponSystem
extends Node3D
## Dual-weapon hitscan controller supporting an automatic Assault Rifle and
## semi-auto 8-pellet Shotgun using CameraRig's unified FPS/TPS aiming pipeline.

signal weapon_changed(weapon_name: String, mag_ammo: int, mag_size: int, reserve_ammo: int)
signal ammo_changed(mag_ammo: int, mag_size: int, reserve_ammo: int, is_reloading: bool)
signal score_changed(total_score: int, delta_score: int)
signal fired(recoil_kick: float, spread_degrees: float)
signal hit_confirmed(is_target: bool)

const RIFLE_INDEX: int = 0
const SHOTGUN_INDEX: int = 1
const WEAPON_NAMES: Array[String] = ["Assault Rifle", "Shotgun"]
const WEAPON_AUTOMATIC: Array[bool] = [true, false]
const WEAPON_FIRE_INTERVALS: Array[float] = [0.1, 0.833]
const WEAPON_MAG_SIZES: Array[int] = [30, 8]
const WEAPON_INITIAL_RESERVES: Array[int] = [180, 48]
const WEAPON_DAMAGES: Array[float] = [20.0, 14.0]
const WEAPON_PELLETS: Array[int] = [1, 8]
const WEAPON_SPREAD_DEGREES: Array[float] = [0.6, 4.5]
const WEAPON_RELOAD_TIMES: Array[float] = [1.4, 1.8]
const WEAPON_CROSSHAIR_KICKS: Array[float] = [10.0, 24.0]
const WEAPON_VIEWMODEL_SCALES: Array[Vector3] = [Vector3(0.11, 0.14, 0.62), Vector3(0.16, 0.17, 0.52)]
const WEAPON_VIEWMODEL_COLORS: Array[Color] = [Color(0.2, 0.22, 0.26, 1.0), Color(0.32, 0.24, 0.18, 1.0)]

@export var max_range: float = 150.0
@export var impact_lifetime: float = 0.85
@export var muzzle_flash_lifetime: float = 0.05
@export var recoil_kick_distance: float = 0.06
@export var recoil_recovery_speed: float = 16.0

@onready var weapon_mesh: MeshInstance3D = $WeaponMesh
@onready var muzzle_point: Marker3D = $MuzzlePoint

var _camera_rig: CameraRig = null
var _owner_player: PlayerController = null
var _ray_exclude: Array[RID] = []
var _vfx: WeaponVFX = WeaponVFX.new()
var _active_index: int = RIFLE_INDEX
var _mag_ammo: Array[int] = [30, 8]
var _reserve_ammo: Array[int] = [180, 48]
var _cooldown_timer: float = 0.0
var _reload_timer: float = 0.0
var _is_reloading: bool = false
var _was_mouse_captured: bool = false
var _total_score: int = 0
var _rest_mesh_position: Vector3 = Vector3.ZERO
var _viewmodel_material: StandardMaterial3D = null


## Initializes CameraRig/player references, starting ammo pools, and viewmodel styling.
func _ready() -> void:
	_camera_rig = _find_ancestor_camera_rig()
	var body: CollisionObject3D = _find_owner_collision_body()
	if body != null:
		_ray_exclude.append(body.get_rid())
		if body is PlayerController:
			_owner_player = body as PlayerController
			_owner_player.respawned.connect(reset_loadout)

	_mag_ammo.assign(WEAPON_MAG_SIZES)
	_reserve_ammo.assign(WEAPON_INITIAL_RESERVES)
	_was_mouse_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if weapon_mesh != null:
		_rest_mesh_position = weapon_mesh.position
		_viewmodel_material = StandardMaterial3D.new()
		_viewmodel_material.roughness = 0.5
		weapon_mesh.material_override = _viewmodel_material
	_apply_viewmodel_style()
	emit_state()


## Handles manual reload (`R`) and weapon switching inputs while the cursor is captured.
func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or _is_player_dead():
		return
	if event.is_action_pressed(&"weapon_1"):
		switch_weapon(RIFLE_INDEX)
		return
	if event.is_action_pressed(&"weapon_2"):
		switch_weapon(SHOTGUN_INDEX)
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_R:
			start_reload()


## Updates cooldowns, reload timers, firing triggers, and recoil recovery each frame.
func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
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
	var can_fire_this_frame: bool = is_captured and _was_mouse_captured
	_was_mouse_captured = is_captured
	if not can_fire_this_frame or _is_reloading or _is_player_dead():
		return

	var trigger_pressed: bool = (
		Input.is_action_pressed(&"fire") if WEAPON_AUTOMATIC[_active_index]
		else Input.is_action_just_pressed(&"fire")
	)
	if trigger_pressed and _cooldown_timer <= 0.0:
		try_fire()


## Switches to the requested weapon index (`0` = Assault Rifle, `1` = Shotgun).
func switch_weapon(index: int) -> void:
	if index < 0 or index >= WEAPON_NAMES.size() or index == _active_index:
		return
	_active_index = index
	_is_reloading = false
	_reload_timer = 0.0
	_cooldown_timer = 0.15
	_apply_viewmodel_style()
	emit_state()


## Fires the active weapon along CameraRig's unified aim ray, auto-reloading when empty.
func try_fire() -> void:
	if _is_reloading or _cooldown_timer > 0.0:
		return
	if _mag_ammo[_active_index] <= 0:
		start_reload()
		return

	_mag_ammo[_active_index] -= 1
	_cooldown_timer = WEAPON_FIRE_INTERVALS[_active_index]
	if weapon_mesh != null and is_visible_in_tree():
		weapon_mesh.position.z = _rest_mesh_position.z + recoil_kick_distance
		_vfx.spawn_muzzle_flash(get_tree(), muzzle_point, muzzle_flash_lifetime)

	_fire_hitscan_rays()
	fired.emit(WEAPON_CROSSHAIR_KICKS[_active_index], WEAPON_SPREAD_DEGREES[_active_index])
	_emit_ammo()
	if _mag_ammo[_active_index] == 0 and _reserve_ammo[_active_index] > 0:
		start_reload()


## Begins reloading the active weapon if the magazine is not full and reserve ammo exists.
func start_reload() -> void:
	if _is_reloading or _mag_ammo[_active_index] >= WEAPON_MAG_SIZES[_active_index]:
		return
	if _reserve_ammo[_active_index] <= 0:
		return
	_is_reloading = true
	_reload_timer = WEAPON_RELOAD_TIMES[_active_index]
	_emit_ammo()


## Emits current weapon, ammo, and score state for UI synchronization.
func emit_state() -> void:
	weapon_changed.emit(
		WEAPON_NAMES[_active_index], _mag_ammo[_active_index],
		WEAPON_MAG_SIZES[_active_index], _reserve_ammo[_active_index]
	)
	_emit_ammo()
	score_changed.emit(_total_score, 0)


## Returns the active weapon's base spread in degrees.
func get_active_spread_degrees() -> float:
	return WEAPON_SPREAD_DEGREES[_active_index]


## Resets score, active weapon, magazines, and reserve ammo on player respawn.
func reset_loadout() -> void:
	_active_index = RIFLE_INDEX
	_mag_ammo.assign(WEAPON_MAG_SIZES)
	_reserve_ammo.assign(WEAPON_INITIAL_RESERVES)
	_cooldown_timer = 0.0
	_reload_timer = 0.0
	_is_reloading = false
	_total_score = 0
	_apply_viewmodel_style()
	emit_state()


func _emit_ammo() -> void:
	ammo_changed.emit(
		_mag_ammo[_active_index], WEAPON_MAG_SIZES[_active_index],
		_reserve_ammo[_active_index], _is_reloading
	)


func _finish_reload() -> void:
	_is_reloading = false
	_reload_timer = 0.0
	var loaded: int = mini(WEAPON_MAG_SIZES[_active_index] - _mag_ammo[_active_index], _reserve_ammo[_active_index])
	_mag_ammo[_active_index] += loaded
	_reserve_ammo[_active_index] -= loaded
	_emit_ammo()


func _fire_hitscan_rays() -> void:
	if _camera_rig == null:
		return
	var active_cam: Camera3D = _camera_rig.get_active_camera()
	if active_cam == null:
		return

	var aim: Dictionary = _camera_rig.get_aim_ray(max_range)
	var origin: Vector3 = aim["origin"]
	var forward: Vector3 = aim["direction"]
	var right: Vector3 = active_cam.global_transform.basis.x
	var up: Vector3 = active_cam.global_transform.basis.y
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	var pellets: int = WEAPON_PELLETS[_active_index]
	var spread_tan: float = tan(deg_to_rad(WEAPON_SPREAD_DEGREES[_active_index]))
	var damage_per_ray: float = WEAPON_DAMAGES[_active_index]
	var earned_this_shot: int = 0
	var hit_any_target: bool = false
	var ray_index: int = 0
	while ray_index < pellets:
		ray_index += 1
		var angle: float = randf() * TAU
		var radius: float = sqrt(randf()) * spread_tan
		var ray_dir: Vector3 = (forward + right * (cos(angle) * radius) + up * (sin(angle) * radius)).normalized()
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + ray_dir * max_range)
		query.exclude = _ray_exclude
		var result: Dictionary = space_state.intersect_ray(query)
		if result.is_empty():
			continue

		var hit_pos: Vector3 = result["position"]
		var hit_normal: Vector3 = result["normal"]
		var collider: Object = result["collider"]
		var is_combat_hit: bool = collider is EnemyUnit or collider is PracticeTarget
		_vfx.spawn_impact(get_tree(), hit_pos, hit_normal, is_combat_hit, 0.28 if is_combat_hit else impact_lifetime)
		if collider is EnemyUnit:
			earned_this_shot += (collider as EnemyUnit).take_damage(damage_per_ray)
			hit_any_target = true
		elif collider is PracticeTarget:
			earned_this_shot += (collider as PracticeTarget).apply_hit(damage_per_ray, hit_pos)
			hit_any_target = true

	if earned_this_shot > 0:
		_total_score += earned_this_shot
		score_changed.emit(_total_score, earned_this_shot)
		EventBus.score_changed.emit(_total_score, earned_this_shot)
	if hit_any_target:
		hit_confirmed.emit(true)


func _apply_viewmodel_style() -> void:
	if weapon_mesh != null:
		weapon_mesh.scale = WEAPON_VIEWMODEL_SCALES[_active_index]
	if _viewmodel_material != null:
		_viewmodel_material.albedo_color = WEAPON_VIEWMODEL_COLORS[_active_index]


func _is_player_dead() -> bool:
	return _owner_player != null and _owner_player.is_dead()


func _find_ancestor_camera_rig() -> CameraRig:
	var cursor: Node = get_parent()
	while cursor != null:
		if cursor is CameraRig:
			return cursor as CameraRig
		cursor = cursor.get_parent()
	return null


func _find_owner_collision_body() -> CollisionObject3D:
	var cursor: Node = get_parent()
	while cursor != null:
		if cursor is CollisionObject3D:
			return cursor as CollisionObject3D
		cursor = cursor.get_parent()
	return null
