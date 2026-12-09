class_name EnemyUnit
extends CharacterBody3D
## Low-poly arena enemy supporting Melee Rusher (ground navigation) and
## Ranged Drone (hovering strafe + projectile) archetypes.

signal died(enemy: EnemyUnit, score_reward: int)

enum Archetype { RUSHER, DRONE }

const NAV_REPATH_INTERVAL: float = 0.15
const HIT_FLASH_DURATION: float = 0.1

@export var archetype: Archetype = Archetype.RUSHER
@export var projectile_scene: PackedScene = preload("res://scenes/enemy_projectile.tscn")

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var rusher_visual: Node3D = $RusherVisual
@onready var drone_visual: Node3D = $DroneVisual
@onready var muzzle_point: Marker3D = $MuzzlePoint

var _player: PlayerController = null
var _max_health: float = 60.0
var _current_health: float = 60.0
var _move_speed: float = 5.4
var _attack_damage: int = 14
var _attack_cooldown: float = 1.0
var _attack_timer: float = 0.5
var _score_reward: int = 100
var _base_gravity: float = 9.8
var _repath_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 2.0
var _bob_time: float = 0.0
var _flash_timer: float = 0.0
var _stun_timer: float = 0.0
var _combat_active: bool = true
var _is_dead: bool = false
var _body_material: StandardMaterial3D = null
var _base_color: Color = Color(0.86, 0.2, 0.22, 1.0)


## Initializes physics defaults, archetype visuals, and unique hit-flash material.
func _ready() -> void:
	add_to_group(&"enemies")
	var default_gravity: Variant = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	_base_gravity = float(default_gravity)
	_apply_archetype_setup()


## Configures archetype stats, visual model, and target player before entering combat.
func configure(
	new_archetype: Archetype,
	target_player: PlayerController,
	wave_health_scale: float = 1.0,
	initial_strafe_sign: float = 1.0
) -> void:
	archetype = new_archetype
	_player = target_player
	_strafe_dir = 1.0 if initial_strafe_sign >= 0.0 else -1.0
	if is_node_ready():
		_apply_archetype_setup(wave_health_scale)
	else:
		_max_health *= wave_health_scale


## Pauses or resumes enemy movement and attacks (used during player death state).
func set_combat_active(active: bool) -> void:
	_combat_active = active
	if not active:
		velocity = Vector3.ZERO


## Applies damage, flashes visuals, and returns kill score reward when defeated.
func take_damage(amount: float) -> int:
	if _is_dead:
		return 0
	_current_health -= maxf(0.0, amount)
	_trigger_hit_flash()
	if _current_health <= 0.0:
		_is_dead = true
		died.emit(self, _score_reward)
		queue_free()
		return _score_reward
	return 0


## Updates hit-flash decay each render frame.
func _process(delta: float) -> void:
	if _flash_timer <= 0.0:
		return
	_flash_timer = maxf(0.0, _flash_timer - delta)
	if _flash_timer <= 0.0 and _body_material != null:
		_body_material.albedo_color = _base_color
		_body_material.emission_enabled = false


## Temporarily blinds and halts this enemy (triggered by Light Bomb / Flashbang).
func apply_stun(duration: float) -> void:
	if _is_dead or duration <= 0.0:
		return
	_stun_timer = maxf(_stun_timer, duration)
	velocity = Vector3.ZERO
	_trigger_hit_flash()


## Runs archetype-specific navigation, steering, and attack behaviors each physics tick.
func _physics_process(delta: float) -> void:
	if _is_dead or not _combat_active or _player == null or _player.is_dead():
		velocity = Vector3.ZERO
		return
	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)
		velocity = Vector3.ZERO
		return

	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)

	if archetype == Archetype.RUSHER:
		_step_rusher(delta)
	else:
		_step_drone(delta)


func _apply_archetype_setup(wave_health_scale: float = 1.0) -> void:
	if archetype == Archetype.RUSHER:
		_max_health = 60.0 * wave_health_scale
		_move_speed = 5.4
		_attack_damage = 14
		_attack_cooldown = 1.0
		_score_reward = 100
		_base_color = Color(0.86, 0.2, 0.22, 1.0)
	else:
		_max_health = 45.0 * wave_health_scale
		_move_speed = 4.2
		_attack_damage = 10
		_attack_cooldown = 1.85
		_score_reward = 150
		_base_color = Color(0.22, 0.7, 0.92, 1.0)
		_attack_timer = 1.0

	_current_health = _max_health
	if rusher_visual != null:
		rusher_visual.visible = archetype == Archetype.RUSHER
	if drone_visual != null:
		drone_visual.visible = archetype == Archetype.DRONE

	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = _base_color
	_body_material.roughness = 0.55
	var active_visual: Node3D = rusher_visual if archetype == Archetype.RUSHER else drone_visual
	if active_visual != null:
		_assign_material_recursive(active_visual, _body_material)


func _step_rusher(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _base_gravity * 1.2 * delta

	_repath_timer -= delta
	if _repath_timer <= 0.0 and nav_agent != null:
		_repath_timer = NAV_REPATH_INTERVAL
		nav_agent.target_position = _player.global_position

	var to_player: Vector3 = _player.global_position - global_position
	var flat_dist: float = Vector2(to_player.x, to_player.z).length()

	var move_dir: Vector3 = Vector3.ZERO
	if nav_agent != null and not nav_agent.is_navigation_finished():
		var next_pos: Vector3 = nav_agent.get_next_path_position()
		var nav_delta: Vector3 = next_pos - global_position
		nav_delta.y = 0.0
		if nav_delta.length_squared() > 0.01:
			move_dir = nav_delta.normalized()

	if move_dir.length_squared() < 0.001 and flat_dist > 0.1:
		move_dir = Vector3(to_player.x, 0.0, to_player.z).normalized()

	var desired_vel: Vector3 = move_dir * _move_speed if flat_dist > 1.55 else Vector3.ZERO
	velocity.x = lerpf(velocity.x, desired_vel.x, clampf(10.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, desired_vel.z, clampf(10.0 * delta, 0.0, 1.0))
	move_and_slide()

	_face_horizontal(_player.global_position)
	if flat_dist <= 2.15 and absf(to_player.y) <= 2.2 and _attack_timer <= 0.0:
		_attack_timer = _attack_cooldown
		_player.take_damage(_attack_damage)


func _step_drone(delta: float) -> void:
	_bob_time += delta * 2.6
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = 2.4
		_strafe_dir = -_strafe_dir

	var to_player: Vector3 = _player.global_position - global_position
	var flat_vec: Vector3 = Vector3(to_player.x, 0.0, to_player.z)
	var flat_dist: float = flat_vec.length()
	var forward_flat: Vector3 = flat_vec.normalized() if flat_dist > 0.05 else Vector3.FORWARD
	var right_flat: Vector3 = Vector3(-forward_flat.z, 0.0, forward_flat.x)

	var radial_input: float = 0.0
	if flat_dist > 13.5:
		radial_input = 1.0
	elif flat_dist < 8.5:
		radial_input = -0.8

	var desired_horiz: Vector3 = (forward_flat * radial_input + right_flat * (_strafe_dir * 0.65))
	if desired_horiz.length() > 1.0:
		desired_horiz = desired_horiz.normalized()
	desired_horiz *= _move_speed

	var target_y: float = 2.6 + sin(_bob_time) * 0.25
	velocity.x = lerpf(velocity.x, desired_horiz.x, clampf(6.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, desired_horiz.z, clampf(6.0 * delta, 0.0, 1.0))
	velocity.y = clampf((target_y - global_position.y) * 4.5, -4.0, 4.0)
	move_and_slide()

	_face_horizontal(_player.global_position)
	if flat_dist <= 28.0 and _attack_timer <= 0.0:
		_attack_timer = _attack_cooldown
		_fire_drone_projectile()


func _fire_drone_projectile() -> void:
	if projectile_scene == null or muzzle_point == null or _player == null:
		return
	var bolt: EnemyProjectile = projectile_scene.instantiate() as EnemyProjectile
	if bolt == null:
		return
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	host.add_child(bolt)
	bolt.global_position = muzzle_point.global_position
	var aim_target: Vector3 = _player.global_position + Vector3(0.0, 1.15, 0.0)
	if _is_obscured_by_smoke():
		aim_target += Vector3(randf_range(-4.5, 4.5), randf_range(-1.2, 1.6), randf_range(-4.5, 4.5))
	var shoot_dir: Vector3 = (aim_target - muzzle_point.global_position).normalized()
	bolt.launch(shoot_dir, 20.0, _attack_damage, self)


func _is_obscured_by_smoke() -> bool:
	for node: Node in get_tree().get_nodes_in_group(&"active_smoke_clouds"):
		if not (node is ThrowableEffect):
			continue
		var smoke: ThrowableEffect = node as ThrowableEffect
		var r: float = smoke.get_smoke_radius()
		if global_position.distance_to(smoke.global_position) <= r:
			return true
		if _player != null and _player.global_position.distance_to(smoke.global_position) <= r:
			return true
	return false


func _face_horizontal(target_pos: Vector3) -> void:
	var flat_target: Vector3 = Vector3(target_pos.x, global_position.y, target_pos.z)
	if global_position.distance_squared_to(flat_target) > 0.01:
		look_at(flat_target, Vector3.UP)


func _trigger_hit_flash() -> void:
	_flash_timer = HIT_FLASH_DURATION
	if _body_material != null:
		var flash_col: Color = Color(1.0, 0.92, 0.65, 1.0)
		_body_material.albedo_color = flash_col
		_body_material.emission_enabled = true
		_body_material.emission = flash_col
		_body_material.emission_energy_multiplier = 1.8


func _assign_material_recursive(node: Node, material: StandardMaterial3D) -> void:
	if node is MeshInstance3D and not node.name.ends_with("Glow"):
		(node as MeshInstance3D).material_override = material
	for child: Node in node.get_children():
		_assign_material_recursive(child, material)
