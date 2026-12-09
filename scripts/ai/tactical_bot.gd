class_name TacticalBot
extends CharacterBody3D
## Humanoid tactical AI combatant for ARENA X 10-slot offline matches (Solo/Duo/Squad).
## Runs ROAM / ROTATE_TO_ZONE / ENGAGE states, enforces team friendly-fire rules,
## rotates inside the Safe Zone, fights player & hostile bots, and drops loot on death.

enum BotState { ROAM, ROTATE_TO_ZONE, ENGAGE }

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/enemy_projectile.tscn")
const MAX_HP: float = 100.0
const SIGHT_RANGE: float = 95.0
const ENGAGE_IDEAL_MIN: float = 14.0
const ENGAGE_IDEAL_MAX: float = 34.0
const MOVE_SPEED: float = 5.6
const FIRE_COOLDOWN: float = 0.72

@onready var trim_plate: MeshInstance3D = $BodyVisual/VestPlate
@onready var visor_mesh: MeshInstance3D = $BodyVisual/Visor
@onready var ally_marker: MeshInstance3D = $AllyMarker
@onready var muzzle_point: Marker3D = $MuzzlePoint

var slot_id: String = "bot_01"
var callsign: String = "Viper-01"
var team_id: int = 1
var is_player_teammate: bool = false

var _player: PlayerController = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _state: BotState = BotState.ROAM
var _hp: float = MAX_HP
var _is_dead: bool = false
var _gravity: float = 11.5
var _zone_active: bool = false
var _zone_phase: int = 1
var _zone_center: Vector2 = Vector2.ZERO
var _zone_radius: float = 920.0
var _zone_tick_timer: float = 0.0
var _target_node: Node3D = null
var _roam_goal: Vector3 = Vector3.ZERO
var _roam_timer: float = 0.0
var _scan_timer: float = 0.0
var _fire_timer: float = 0.8
var _strafe_sign: float = 1.0
var _strafe_timer: float = 2.0
var _stun_timer: float = 0.0
var _burn_timer: float = 0.0
var _burn_dps: float = 0.0
var _burn_acc: float = 0.0
var _flash_timer: float = 0.0
var _trim_mat: StandardMaterial3D = null
var _base_trim_color: Color = Color(0.86, 0.22, 0.24)

## Registers bot group, initializes gravity, and connects SafeZone updates.
func _ready() -> void:
	add_to_group(&"tactical_bots")
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * 1.2
	if not EventBus.safe_zone_updated.is_connected(_on_safe_zone_updated):
		EventBus.safe_zone_updated.connect(_on_safe_zone_updated)
	_apply_team_visuals()

## Configures slot identity, team assignment, RNG seed, player ref, and MapDefinition.
func configure(
	p_slot_id: String, p_callsign: String, p_team_id: int,
	p_is_ally: bool, p_player: PlayerController, _p_map_def: MapDefinition, p_seed: int
) -> void:
	slot_id = p_slot_id
	callsign = p_callsign
	team_id = p_team_id
	is_player_teammate = p_is_ally
	_player = p_player
	_rng.seed = p_seed
	_strafe_sign = -1.0 if _rng.randi_range(0, 1) == 0 else 1.0
	_fire_timer = _rng.randf_range(0.5, 1.3)
	_hp = MAX_HP
	_is_dead = false
	if is_node_ready():
		_apply_team_visuals()

## Applies damage from weapons, projectiles, throwables, or storm; returns kill score.
func take_damage(amount: float, killer_name: String = "You", attacker_team: int = 0) -> int:
	if _is_dead or amount <= 0.0 or (attacker_team >= 0 and attacker_team == team_id):
		return 0
	_hp -= amount
	_trigger_hit_flash()
	if _hp <= 0.0:
		_die(killer_name)
		return 150 if (attacker_team == 0 and not is_player_teammate) else 0
	return 0

## Temporarily blinds and halts this bot (triggered by Light Bomb / Flashbang).
func apply_stun(duration: float) -> void:
	if _is_dead or duration <= 0.0:
		return
	_stun_timer = maxf(_stun_timer, duration)
	velocity = Vector3.ZERO
	_trigger_hit_flash()

## Applies short-duration fire burn damage-over-time (triggered by Molotov).
func apply_burn(dps: float, duration: float = 0.6) -> void:
	if _is_dead or dps <= 0.0:
		return
	_burn_dps = maxf(_burn_dps, dps)
	_burn_timer = maxf(_burn_timer, duration)

## Returns current bot health points (`0`..`100`).
func get_health() -> float:
	return maxf(0.0, _hp)

## Returns true if this bot is still alive in the match.
func is_alive() -> bool:
	return not _is_dead

## Updates hit-flash decay, burn ticks, and safe-zone storm damage each frame.
func _process(delta: float) -> void:
	if _is_dead:
		return
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0 and _trim_mat != null:
			_trim_mat.albedo_color = _base_trim_color
			_trim_mat.emission_enabled = false
	if _burn_timer > 0.0:
		_burn_timer = maxf(0.0, _burn_timer - delta)
		_burn_acc += _burn_dps * delta
		if _burn_acc >= 5.0:
			var dmg: float = floor(_burn_acc)
			_burn_acc -= dmg
			take_damage(dmg, "Molotov", -1)
	_step_zone_damage(delta)

## Drives the ROAM / ROTATE_TO_ZONE / ENGAGE tactical movement and combat AI.
func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	_fire_timer = maxf(0.0, _fire_timer - delta)
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = 0.35
		_target_node = TacticalBotSensors.find_nearest_hostile(self, _player, SIGHT_RANGE)

	var dist_center: float = Vector2(global_position.x, global_position.z).distance_to(_zone_center)
	var must_rotate: bool = _zone_active and dist_center > maxf(18.0, _zone_radius - 24.0)
	_state = BotState.ROTATE_TO_ZONE if must_rotate else (BotState.ENGAGE if (_target_node != null and is_instance_valid(_target_node)) else BotState.ROAM)

	var move_dir: Vector3 = Vector3.ZERO
	if _state == BotState.ROTATE_TO_ZONE:
		var inward: Vector3 = Vector3(_zone_center.x - global_position.x, 0.0, _zone_center.y - global_position.z)
		move_dir = inward.normalized() if inward.length_squared() > 1.0 else Vector3.ZERO
		if _target_node != null and is_instance_valid(_target_node):
			_try_fire_at(_target_node)
	elif _state == BotState.ENGAGE:
		move_dir = _compute_engage_move(delta, _target_node)
		_try_fire_at(_target_node)
	else:
		move_dir = _compute_roam_move(delta)

	var speed: float = MOVE_SPEED * (1.15 if _state == BotState.ROTATE_TO_ZONE else 1.0)
	velocity.x = lerpf(velocity.x, move_dir.x * speed, clampf(8.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, move_dir.z * speed, clampf(8.0 * delta, 0.0, 1.0))
	move_and_slide()

	if _state == BotState.ENGAGE and _target_node != null and is_instance_valid(_target_node):
		_face_point(_target_node.global_position)
	elif move_dir.length_squared() > 0.04:
		_face_point(global_position + move_dir * 4.0)

func _compute_engage_move(delta: float, target: Node3D) -> Vector3:
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = _rng.randf_range(1.5, 2.8)
		_strafe_sign = -_strafe_sign
	var to_t: Vector3 = target.global_position - global_position
	var flat: Vector3 = Vector3(to_t.x, 0.0, to_t.z)
	var dist: float = flat.length()
	var fwd: Vector3 = flat.normalized() if dist > 0.1 else Vector3.FORWARD
	var right: Vector3 = Vector3(-fwd.z, 0.0, fwd.x)
	var radial: float = 1.0 if dist > ENGAGE_IDEAL_MAX else (-0.7 if dist < ENGAGE_IDEAL_MIN else 0.0)
	return (fwd * radial + right * (_strafe_sign * 0.72)).normalized()

func _compute_roam_move(delta: float) -> Vector3:
	if is_player_teammate and _player != null and is_instance_valid(_player) and not _player.is_dead():
		var flat_p: Vector3 = Vector3(_player.global_position.x - global_position.x, 0.0, _player.global_position.z - global_position.z)
		if flat_p.length() > 14.0:
			return flat_p.normalized()
	_roam_timer -= delta
	var flat_g: Vector3 = Vector3(_roam_goal.x - global_position.x, 0.0, _roam_goal.z - global_position.z)
	if _roam_timer <= 0.0 or flat_g.length() < 4.5:
		_roam_timer = _rng.randf_range(4.0, 8.0)
		var ang: float = _rng.randf() * TAU
		var rad: float = _rng.randf_range(18.0, minf(75.0, maxf(24.0, _zone_radius * 0.7)))
		_roam_goal = Vector3(_zone_center.x + cos(ang) * rad, global_position.y, _zone_center.y + sin(ang) * rad)
	return flat_g.normalized() if flat_g.length_squared() > 0.25 else Vector3.ZERO

func _try_fire_at(target: Node3D) -> void:
	if _fire_timer > 0.0 or PROJECTILE_SCENE == null or muzzle_point == null or global_position.distance_to(target.global_position) > SIGHT_RANGE:
		return
	_fire_timer = FIRE_COOLDOWN + _rng.randf_range(0.0, 0.35)
	var bolt: EnemyProjectile = PROJECTILE_SCENE.instantiate() as EnemyProjectile
	if bolt == null:
		return
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	host.add_child(bolt)
	bolt.global_position = muzzle_point.global_position
	var spread: float = 4.2 if TacticalBotSensors.is_obscured_by_smoke(get_tree(), global_position, target.global_position) else 1.25
	var aim_pt: Vector3 = target.global_position + Vector3(_rng.randf_range(-spread, spread), 1.15 + _rng.randf_range(-0.4, 0.4), _rng.randf_range(-spread, spread))
	bolt.launch((aim_pt - muzzle_point.global_position).normalized(), 34.0, 12, self, team_id, callsign)
	EventBus.emit_bot_fired(global_position, team_id)

func _step_zone_damage(delta: float) -> void:
	if not _zone_active:
		return
	if Vector2(global_position.x, global_position.z).distance_to(_zone_center) > _zone_radius:
		_zone_tick_timer += delta
		if _zone_tick_timer >= 0.5:
			_zone_tick_timer -= 0.5
			take_damage(SafeZoneController.get_phase_dps(_zone_phase) * 0.5, "Storm", -1)
	else:
		_zone_tick_timer = 0.0

func _die(killer_name: String) -> void:
	_is_dead = true
	TacticalBotSensors.spawn_elimination_loot(get_tree(), global_position, _rng)
	EventBus.emit_bot_eliminated(slot_id, callsign, killer_name, team_id)
	queue_free()

func _apply_team_visuals() -> void:
	_base_trim_color = Color(0.18, 0.82, 0.98) if is_player_teammate else Color(0.86, 0.22, 0.24)
	_trim_mat = StandardMaterial3D.new()
	_trim_mat.albedo_color = _base_trim_color
	_trim_mat.roughness = 0.45
	if trim_plate != null:
		trim_plate.material_override = _trim_mat
	if visor_mesh != null:
		var v_mat: StandardMaterial3D = StandardMaterial3D.new()
		v_mat.albedo_color = _base_trim_color
		v_mat.emission_enabled = true
		v_mat.emission = _base_trim_color
		v_mat.emission_energy_multiplier = 2.0
		visor_mesh.material_override = v_mat
	if ally_marker != null:
		ally_marker.visible = is_player_teammate

func _trigger_hit_flash() -> void:
	_flash_timer = 0.1
	if _trim_mat != null:
		_trim_mat.albedo_color = Color(1.0, 0.95, 0.65)
		_trim_mat.emission_enabled = true
		_trim_mat.emission = Color(1.0, 0.92, 0.6)
		_trim_mat.emission_energy_multiplier = 1.8

func _face_point(pt: Vector3) -> void:
	var flat: Vector3 = Vector3(pt.x, global_position.y, pt.z)
	if global_position.distance_squared_to(flat) > 0.01:
		look_at(flat, Vector3.UP)

func _on_safe_zone_updated(
	phase: int, _shrinking: bool, _timer: float, cur_c: Vector2, cur_r: float,
	_next_c: Vector2, _next_r: float, is_active: bool
) -> void:
	_zone_active = is_active
	_zone_phase = phase
	_zone_center = cur_c
	_zone_radius = cur_r
