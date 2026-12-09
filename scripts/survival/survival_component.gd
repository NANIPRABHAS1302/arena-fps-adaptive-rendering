class_name SurvivalComponent
extends Node
## Manages player Stamina (sprint/jump drain & drink buffs), Swimming & Oxygen
## (buoyancy trigger, underwater drain, drowning DPS), and Safe-Zone hazard ticks.

const MAX_STAMINA: float = 100.0
const STAMINA_SPRINT_DRAIN: float = 16.0
const STAMINA_JUMP_COST: float = 12.0
const STAMINA_REGEN_RATE: float = 14.0
const STAMINA_RECOVER_THRESHOLD: float = 15.0

const MAX_OXYGEN: float = 100.0
const OXYGEN_DRAIN_RATE: float = 12.0
const OXYGEN_REGEN_RATE: float = 25.0
const DROWNING_DPS: float = 10.0

var _player: PlayerController = null
var _state_machine: CharacterStateMachine = null
var _consumables: ConsumableEffects = null
var _map_def: MapDefinition = null

var _stamina: float = MAX_STAMINA
var _is_exhausted: bool = false
var _oxygen: float = MAX_OXYGEN
var _is_swimming: bool = false
var _is_submerged: bool = false
var _drown_tick_timer: float = 0.0

var _zone_active: bool = false
var _zone_phase: int = 1
var _zone_center: Vector2 = Vector2.ZERO
var _zone_radius: float = 920.0
var _is_outside_zone: bool = false
var _zone_tick_timer: float = 0.0


## Binds player sub-components and connects EventBus respawn and safe-zone signals.
func _ready() -> void:
	_player = get_parent() as PlayerController
	if _player != null:
		_state_machine = _player.get_node_or_null("CharacterStateMachine") as CharacterStateMachine
		_consumables = _player.get_node_or_null("ConsumableEffects") as ConsumableEffects
		if _state_machine != null and not _state_machine.jumped.is_connected(_on_player_jumped):
			_state_machine.jumped.connect(_on_player_jumped)
		if not _player.respawned.is_connected(reset_survival):
			_player.respawned.connect(reset_survival)
	if not EventBus.safe_zone_updated.is_connected(_on_safe_zone_updated):
		EventBus.safe_zone_updated.connect(_on_safe_zone_updated)
	_emit_all_states()


## Updates stamina, swimming/oxygen state, drowning ticks, and outside-zone DPS each frame.
func _process(delta: float) -> void:
	if _player == null or _player.is_dead():
		return
	_step_stamina(delta)
	_step_water_and_oxygen(delta)
	_step_safe_zone_hazard(delta)


## Binds the active `MapDefinition` so water surface checks match Grassland vs. Classic Arena.
func set_map_definition(map_def: MapDefinition) -> void:
	_map_def = map_def
	if _map_def == null or not _map_def.is_streamed:
		_set_swimming(false, -9999.0)
		_is_submerged = false
		_oxygen = MAX_OXYGEN
		_zone_active = false
		_set_outside_zone(false, 0.0)
		EventBus.emit_oxygen_changed(_oxygen, MAX_OXYGEN, false, false)


## Resets stamina, oxygen, swimming, and safe-zone hazard status (on respawn).
func reset_survival() -> void:
	_stamina = MAX_STAMINA
	_is_exhausted = false
	_oxygen = MAX_OXYGEN
	_is_submerged = false
	_drown_tick_timer = 0.0
	_zone_tick_timer = 0.0
	_set_swimming(false, -9999.0)
	_set_outside_zone(false, 0.0)
	if _state_machine != null:
		_state_machine.set_sprint_allowed(true)
	_emit_all_states()


## Returns current stamina value (`0.0`..`100.0`).
func get_stamina() -> float:
	return _stamina


## Returns current oxygen value (`0.0`..`100.0`).
func get_oxygen() -> float:
	return _oxygen


## Returns true while the player is swimming or treading water.
func is_swimming() -> bool:
	return _is_swimming


func _step_stamina(delta: float) -> void:
	var prev: float = _stamina
	var prev_ex: bool = _is_exhausted
	var has_drink: bool = _consumables != null and _consumables.has_active_drink_buff()
	var sprinting: bool = _state_machine != null and _state_machine.is_sprinting() and not _is_swimming

	if sprinting:
		var drain_mult: float = 0.75 if has_drink else 1.0
		_stamina = maxf(0.0, _stamina - STAMINA_SPRINT_DRAIN * drain_mult * delta)
		if _stamina <= 0.05:
			_stamina = 0.0
			_is_exhausted = true
			if _state_machine != null:
				_state_machine.set_sprint_allowed(false)
	else:
		var regen_mult: float = 1.5 if has_drink else 1.0
		_stamina = minf(MAX_STAMINA, _stamina + STAMINA_REGEN_RATE * regen_mult * delta)
		if _is_exhausted and _stamina >= STAMINA_RECOVER_THRESHOLD:
			_is_exhausted = false
			if _state_machine != null:
				_state_machine.set_sprint_allowed(true)

	if absf(_stamina - prev) > 0.05 or _is_exhausted != prev_ex:
		EventBus.emit_stamina_changed(_stamina, MAX_STAMINA, _is_exhausted)


func _step_water_and_oxygen(delta: float) -> void:
	var prev_o2: float = _oxygen
	var prev_swim: bool = _is_swimming
	var prev_sub: bool = _is_submerged

	var in_water_zone: bool = false
	var water_y: float = -9999.0
	if _map_def != null and _map_def.is_streamed and _map_def.has_water and not _map_def.is_water_frozen:
		var pos: Vector3 = _player.global_position
		if _map_def.is_in_lake(pos.x, pos.z):
			water_y = _map_def.water_level
			var enter_thresh: float = water_y - 1.02
			var exit_thresh: float = water_y - 0.82
			in_water_zone = pos.y < (exit_thresh if _is_swimming else enter_thresh)

	_set_swimming(in_water_zone, water_y)

	var eye_y: float = (
		_player.camera_rig.global_position.y
		if _player.camera_rig != null
		else _player.global_position.y + 1.55
	)
	_is_submerged = in_water_zone and eye_y < water_y

	if _is_submerged:
		_oxygen = maxf(0.0, _oxygen - OXYGEN_DRAIN_RATE * delta)
		if _oxygen <= 0.0:
			_drown_tick_timer += delta
			if _drown_tick_timer >= 0.5:
				_drown_tick_timer -= 0.5
				_player.take_damage(int(roundf(DROWNING_DPS * 0.5)), false, false)
	else:
		_drown_tick_timer = 0.0
		_oxygen = minf(MAX_OXYGEN, _oxygen + OXYGEN_REGEN_RATE * delta)

	if absf(_oxygen - prev_o2) > 0.05 or _is_swimming != prev_swim or _is_submerged != prev_sub:
		EventBus.emit_oxygen_changed(_oxygen, MAX_OXYGEN, _is_swimming, _is_submerged)


func _step_safe_zone_hazard(delta: float) -> void:
	if not _zone_active:
		_set_outside_zone(false, 0.0)
		return
	var p: Vector3 = _player.global_position
	var dist: float = Vector2(p.x, p.z).distance_to(_zone_center)
	var outside: bool = dist > _zone_radius
	var dps: float = SafeZoneController.get_phase_dps(_zone_phase) if outside else 0.0
	_set_outside_zone(outside, dps)

	if outside and dps > 0.0:
		_zone_tick_timer += delta
		if _zone_tick_timer >= 0.5:
			_zone_tick_timer -= 0.5
			_player.take_damage(maxi(1, int(roundf(dps * 0.5))), false, false)
	else:
		_zone_tick_timer = 0.0


func _set_swimming(swimming: bool, water_y: float) -> void:
	_is_swimming = swimming
	if _state_machine != null:
		_state_machine.set_swimming_state(swimming, water_y)


func _set_outside_zone(outside: bool, dps: float) -> void:
	if _is_outside_zone == outside and (not outside or dps <= 0.0):
		return
	_is_outside_zone = outside
	EventBus.emit_player_zone_status(_is_outside_zone, dps)


func _on_player_jumped() -> void:
	_stamina = maxf(0.0, _stamina - STAMINA_JUMP_COST)
	if _stamina <= 0.05:
		_stamina = 0.0
		_is_exhausted = true
		if _state_machine != null:
			_state_machine.set_sprint_allowed(false)
	EventBus.emit_stamina_changed(_stamina, MAX_STAMINA, _is_exhausted)


func _on_safe_zone_updated(
	phase: int, _is_shrinking: bool, _timer_sec: float,
	cur_center: Vector2, cur_radius: float,
	_next_center: Vector2, _next_radius: float, is_active: bool
) -> void:
	_zone_active = is_active
	_zone_phase = phase
	_zone_center = cur_center
	_zone_radius = cur_radius


func _emit_all_states() -> void:
	EventBus.emit_stamina_changed(_stamina, MAX_STAMINA, _is_exhausted)
	EventBus.emit_oxygen_changed(_oxygen, MAX_OXYGEN, _is_swimming, _is_submerged)
	EventBus.emit_player_zone_status(_is_outside_zone, 0.0)
