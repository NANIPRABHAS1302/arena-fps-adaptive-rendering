class_name EnemySpawner
extends Node3D
## Deterministic wave-based enemy spawner enforcing a strict hard cap of
## 30 simultaneous active enemies for reproducible adaptive-rendering benchmarks.

signal wave_changed(wave_number: int)
signal alive_count_changed(alive_count: int, max_enemies: int)

const MAX_ACTIVE_ENEMIES: int = 30

@export var enemy_scene: PackedScene = preload("res://scenes/enemy.tscn")
@export var player_path: NodePath
@export var spawn_points_container_path: NodePath
@export var use_deterministic_seed: bool = true
@export var benchmark_seed: int = 42
@export var spawn_interval: float = 0.65
@export var inter_wave_delay: float = 2.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _player: PlayerController = null
var _world_streamer: WorldStreamer = null
var _spawn_points: Array[Marker3D] = []
var _active_enemies: Array[EnemyUnit] = []
var _pending_archetypes: Array[int] = []
var _current_wave: int = 0
var _spawn_timer: float = 0.0
var _next_wave_timer: float = 0.0
var _is_paused: bool = false


## Resolves player and arena spawn points, connects player lifecycle signals, and begins wave 1.
func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_collect_spawn_points()

	if _player != null:
		if not _player.died.is_connected(_on_player_died):
			_player.died.connect(_on_player_died)
		if not _player.respawned.is_connected(_on_player_respawned):
			_player.respawned.connect(_on_player_respawned)

	reset_waves()


## Drives wave spawning ticks and inter-wave transitions while respecting the 30-enemy cap.
func _process(delta: float) -> void:
	if _is_paused or _player == null or _player.is_dead():
		return

	if not _pending_archetypes.is_empty():
		if _active_enemies.size() >= MAX_ACTIVE_ENEMIES:
			return
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = spawn_interval
			_spawn_next_from_queue()
		return

	if _active_enemies.is_empty():
		_next_wave_timer -= delta
		if _next_wave_timer <= 0.0:
			start_wave(_current_wave + 1)


## Resets wave progression to Wave 1, clears active enemies/projectiles, and re-seeds RNG.
func reset_waves() -> void:
	_clear_active_combatants()
	_pending_archetypes.clear()
	_current_wave = 0
	_spawn_timer = 0.0
	_next_wave_timer = 0.0
	_is_paused = false

	if use_deterministic_seed:
		_rng.seed = benchmark_seed
	else:
		_rng.randomize()

	start_wave(1)


## Queues and announces the specified wave number with escalating count and Rusher/Drone mix.
func start_wave(wave_number: int) -> void:
	_current_wave = maxi(1, wave_number)
	_pending_archetypes = _build_wave_queue(_current_wave)
	_spawn_timer = 0.35
	_next_wave_timer = inter_wave_delay
	wave_changed.emit(_current_wave)
	alive_count_changed.emit(_active_enemies.size(), MAX_ACTIVE_ENEMIES)


## Clears active enemies and projectiles while paused for Grassland 10-slot match mode.
func clear_for_match_mode() -> void:
	_clear_active_combatants()
	_pending_archetypes.clear()


## Pauses or resumes wave spawning and freezes all currently active enemies.
func set_spawning_paused(paused: bool) -> void:
	_is_paused = paused
	for enemy: EnemyUnit in _active_enemies:
		if is_instance_valid(enemy):
			enemy.set_combat_active(not paused)


## Rebinds the spawner to static arena spawn markers and restarts Wave 1.
func bind_static_spawn_points(container: Node) -> void:
	_world_streamer = null
	_spawn_points.clear()
	if container != null:
		for child: Node in container.get_children():
			if child is Marker3D:
				_spawn_points.append(child as Marker3D)
	reset_waves()


## Rebinds the spawner to pull dynamic markers from a streamed `WorldStreamer` and restarts Wave 1.
func bind_streamed_world(streamer: WorldStreamer) -> void:
	_world_streamer = streamer
	_spawn_points.clear()
	reset_waves()


## Returns the current wave number.
func get_current_wave() -> int:
	return _current_wave


## Returns the number of currently active enemies in the arena.
func get_alive_count() -> int:
	return _active_enemies.size()


func _collect_spawn_points() -> void:
	_spawn_points.clear()
	var container: Node = get_node_or_null(spawn_points_container_path)
	if container == null:
		return
	for child: Node in container.get_children():
		if child is Marker3D:
			_spawn_points.append(child as Marker3D)


func _build_wave_queue(wave_number: int) -> Array[int]:
	var total_count: int = mini(5 + (wave_number - 1) * 3, 45)
	var drone_ratio: float = clampf(0.2 + float(wave_number - 1) * 0.08, 0.2, 0.5)
	var drone_count: int = maxi(1, int(roundf(float(total_count) * drone_ratio)))
	var rusher_count: int = maxi(1, total_count - drone_count)

	var queue: Array[int] = []
	var i: int = 0
	while i < rusher_count:
		queue.append(EnemyUnit.Archetype.RUSHER)
		i += 1
	var j: int = 0
	while j < drone_count:
		queue.append(EnemyUnit.Archetype.DRONE)
		j += 1

	var idx: int = queue.size() - 1
	while idx > 0:
		var swap_idx: int = _rng.randi_range(0, idx)
		var tmp: int = queue[idx]
		queue[idx] = queue[swap_idx]
		queue[swap_idx] = tmp
		idx -= 1

	return queue


func _spawn_next_from_queue() -> void:
	var candidates: Array[Marker3D] = (
		_world_streamer.get_nearby_spawn_markers()
		if _world_streamer != null and is_instance_valid(_world_streamer)
		else _spawn_points
	)
	if enemy_scene == null or candidates.is_empty() or _pending_archetypes.is_empty():
		return
	if _active_enemies.size() >= MAX_ACTIVE_ENEMIES:
		return

	var arch_val: int = _pending_archetypes.pop_front()
	var chosen_arch: EnemyUnit.Archetype = (
		EnemyUnit.Archetype.DRONE if arch_val == EnemyUnit.Archetype.DRONE else EnemyUnit.Archetype.RUSHER
	)
	var spawn_idx: int = _rng.randi_range(0, candidates.size() - 1)
	var marker: Marker3D = candidates[spawn_idx]

	var enemy: EnemyUnit = enemy_scene.instantiate() as EnemyUnit
	if enemy == null:
		return

	var jitter_x: float = _rng.randf_range(-0.9, 0.9)
	var jitter_z: float = _rng.randf_range(-0.9, 0.9)
	var spawn_y: float = marker.global_position.y + (2.6 if chosen_arch == EnemyUnit.Archetype.DRONE else 0.15)
	var strafe_sign: float = -1.0 if _rng.randi_range(0, 1) == 0 else 1.0
	var health_scale: float = 1.0 + float(_current_wave - 1) * 0.08

	add_child(enemy)
	enemy.global_position = Vector3(
		marker.global_position.x + jitter_x,
		spawn_y,
		marker.global_position.z + jitter_z
	)
	enemy.configure(chosen_arch, _player, health_scale, strafe_sign)
	enemy.died.connect(_on_enemy_died)
	_active_enemies.append(enemy)
	alive_count_changed.emit(_active_enemies.size(), MAX_ACTIVE_ENEMIES)


func _on_enemy_died(enemy: EnemyUnit, _score_reward: int) -> void:
	_active_enemies.erase(enemy)
	alive_count_changed.emit(_active_enemies.size(), MAX_ACTIVE_ENEMIES)


func _on_player_died() -> void:
	set_spawning_paused(true)
	_clear_projectiles()


func _on_player_respawned() -> void:
	reset_waves()


func _clear_active_combatants() -> void:
	for enemy: EnemyUnit in _active_enemies:
		if is_instance_valid(enemy):
			enemy.queue_free()
	_active_enemies.clear()
	_clear_projectiles()
	alive_count_changed.emit(0, MAX_ACTIVE_ENEMIES)


func _clear_projectiles() -> void:
	for proj: Node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(proj):
			proj.queue_free()
