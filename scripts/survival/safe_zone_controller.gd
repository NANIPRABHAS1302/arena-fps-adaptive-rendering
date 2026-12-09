class_name SafeZoneController
extends Node3D
## Drives a multi-phase deterministic shrinking Safe Zone on open-world maps with
## escalating outside-zone DPS (4 -> 8 -> 14 -> 22 DPS) and a lightweight 3D storm wall.

const PHASE_SPECS: Array[Dictionary] = [
	{"wait": 35.0, "shrink": 30.0, "target_radius": 520.0, "dps": 4.0},
	{"wait": 30.0, "shrink": 28.0, "target_radius": 280.0, "dps": 8.0},
	{"wait": 25.0, "shrink": 24.0, "target_radius": 120.0, "dps": 14.0},
	{"wait": 20.0, "shrink": 20.0, "target_radius": 35.0, "dps": 22.0},
	{"wait": 15.0, "shrink": 18.0, "target_radius": 0.0, "dps": 22.0},
]
const INITIAL_RADIUS: float = 920.0
const WALL_HEIGHT: float = 140.0

@export var auto_start: bool = true

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _seed_value: int = 42
var _is_active: bool = false
var _phase_index: int = 0
var _is_shrinking: bool = false
var _phase_timer: float = 0.0
var _shrink_duration: float = 1.0

var _start_center: Vector2 = Vector2.ZERO
var _start_radius: float = INITIAL_RADIUS
var _current_center: Vector2 = Vector2.ZERO
var _current_radius: float = INITIAL_RADIUS
var _next_center: Vector2 = Vector2.ZERO
var _next_radius: float = 520.0

var _wall_mesh_inst: MeshInstance3D = null
var _broadcast_acc: float = 0.0


## Builds the translucent 3D storm cylinder and connects respawn reset hooks.
func _ready() -> void:
	_build_storm_wall()
	if not EventBus.player_respawned.is_connected(_on_player_respawned):
		EventBus.player_respawned.connect(_on_player_respawned)
	if auto_start:
		var rules: MatchRules = SessionCoordinator.get_active_rules()
		var seed_val: int = rules.benchmark_seed if rules != null else 42
		start_zone(seed_val)


## Advances wait/shrink timers, interpolates circle geometry, and updates the 3D wall.
func _process(delta: float) -> void:
	if not _is_active:
		return

	if _phase_index < PHASE_SPECS.size():
		_phase_timer = maxf(0.0, _phase_timer - delta)
		if _is_shrinking:
			var t: float = 1.0 - (_phase_timer / maxf(0.01, _shrink_duration))
			_current_center = _start_center.lerp(_next_center, t)
			_current_radius = lerpf(_start_radius, _next_radius, t)
			if _phase_timer <= 0.0:
				_current_center = _next_center
				_current_radius = _next_radius
				_advance_to_phase(_phase_index + 1)
		elif _phase_timer <= 0.0:
			_begin_shrink()

	_update_storm_wall()
	_broadcast_acc += delta
	if _broadcast_acc >= 0.12:
		_broadcast_acc = 0.0
		_emit_zone_state()


## Initializes and activates the multi-phase Safe Zone using deterministic `seed_value`.
func start_zone(seed_value: int = 42) -> void:
	_seed_value = seed_value
	_rng.seed = _seed_value
	_is_active = true
	_current_center = Vector2.ZERO
	_current_radius = INITIAL_RADIUS
	_advance_to_phase(0)
	_update_storm_wall()
	_emit_zone_state()


## Activates or deactivates the Safe Zone (pauses and hides storm wall in Classic Arena).
func set_zone_active(active: bool) -> void:
	_is_active = active
	if _wall_mesh_inst != null:
		_wall_mesh_inst.visible = active
	_emit_zone_state()


## Returns the active outside-zone DPS for a 1-based `phase_number`.
static func get_phase_dps(phase_number: int) -> float:
	var idx: int = clampi(phase_number - 1, 0, PHASE_SPECS.size() - 1)
	return float(PHASE_SPECS[idx]["dps"])


## Returns true if `world_pos` lies outside the active Safe Zone radius.
func is_point_outside(world_pos: Vector3) -> bool:
	if not _is_active:
		return false
	return Vector2(world_pos.x, world_pos.z).distance_to(_current_center) > _current_radius


## Returns the current circle center `(x, z)` in world meters.
func get_current_center() -> Vector2:
	return _current_center


## Returns the current Safe Zone radius in meters.
func get_current_radius() -> float:
	return _current_radius


func _advance_to_phase(next_index: int) -> void:
	_phase_index = next_index
	_is_shrinking = false
	if _phase_index >= PHASE_SPECS.size():
		_phase_timer = 0.0
		_next_center = _current_center
		_next_radius = 0.0
		_emit_zone_state()
		return

	var spec: Dictionary = PHASE_SPECS[_phase_index]
	_phase_timer = float(spec["wait"])
	_shrink_duration = float(spec["shrink"])
	_start_center = _current_center
	_start_radius = _current_radius
	_next_radius = float(spec["target_radius"])
	_next_center = _pick_nested_center(_current_center, _current_radius, _next_radius)
	_emit_zone_state()


func _begin_shrink() -> void:
	if _phase_index >= PHASE_SPECS.size():
		return
	_is_shrinking = true
	_start_center = _current_center
	_start_radius = _current_radius
	_shrink_duration = float(PHASE_SPECS[_phase_index]["shrink"])
	_phase_timer = _shrink_duration
	_emit_zone_state()


func _pick_nested_center(cur_c: Vector2, cur_r: float, next_r: float) -> Vector2:
	var max_offset: float = maxf(0.0, (cur_r - next_r) * 0.65)
	if max_offset <= 1.0:
		return cur_c
	var angle: float = _rng.randf() * TAU
	var dist: float = sqrt(_rng.randf()) * max_offset
	return cur_c + Vector2(cos(angle), sin(angle)) * dist


func _build_storm_wall() -> void:
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = WALL_HEIGHT
	cyl.radial_segments = 48
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.14, 0.72, 1.0, 0.22)
	cyl.material = mat

	_wall_mesh_inst = MeshInstance3D.new()
	_wall_mesh_inst.name = "StormWall"
	_wall_mesh_inst.mesh = cyl
	_wall_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall_mesh_inst)


func _update_storm_wall() -> void:
	if _wall_mesh_inst == null:
		return
	_wall_mesh_inst.visible = _is_active and _current_radius > 0.2
	if _wall_mesh_inst.visible:
		_wall_mesh_inst.position = Vector3(_current_center.x, WALL_HEIGHT * 0.35, _current_center.y)
		_wall_mesh_inst.scale = Vector3(_current_radius, 1.0, _current_radius)


func _on_player_respawned(_participant_id: String) -> void:
	if _is_active:
		start_zone(_seed_value)


func _emit_zone_state() -> void:
	var phase_num: int = mini(_phase_index + 1, PHASE_SPECS.size())
	EventBus.emit_safe_zone_updated(
		phase_num, _is_shrinking, _phase_timer,
		_current_center, _current_radius, _next_center, _next_radius, _is_active
	)
