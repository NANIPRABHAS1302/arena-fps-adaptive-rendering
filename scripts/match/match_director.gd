class_name MatchDirector
extends Node3D
## Orchestrates ARENA X 10-slot offline and LAN matches (Solo 10x1, Duo 5x2, Squad 2x5)
## via SessionCoordinator, deterministic team spawns, TacticalBot lifecycle,
## win/loss evaluation, and clean handoff with Classic Arena EnemySpawner.

const BOT_SCENE: PackedScene = preload("res://scenes/tactical_bot.tscn")
const CALLSIGNS: Array[String] = [
	"You", "Viper-02", "Ghost-03", "Nova-04", "Kestrel-05",
	"Apex-06", "Shadow-07", "Raptor-08", "Cobra-09", "Falcon-10",
]

@export var player_path: NodePath
@export var spawner_path: NodePath
@export var map_controller_path: NodePath

var _player: PlayerController = null
var _spawner: EnemySpawner = null
var _map_controller: MapController = null
var _is_match_active: bool = false
var _match_ended: bool = false
var _team_mode: MatchRules.TeamMode = MatchRules.TeamMode.SOLO
var _seed_value: int = 42
var _total_teams: int = 10
var _player_kills: int = 0
var _survival_time_sec: float = 0.0
var _player_alive: bool = true
var _bots_root: Node3D = null
var _active_bots: Dictionary = {}
var _team_alive_counts: Dictionary = {}

## Resolves scene nodes and connects EventBus combat, map, and restart signals.
func _ready() -> void:
	_bots_root = Node3D.new()
	_bots_root.name = "MatchBots"
	add_child(_bots_root)
	_player = get_node_or_null(player_path) as PlayerController
	_spawner = get_node_or_null(spawner_path) as EnemySpawner
	_map_controller = get_node_or_null(map_controller_path) as MapController
	if not EventBus.bot_eliminated.is_connected(_on_bot_eliminated):
		EventBus.bot_eliminated.connect(_on_bot_eliminated)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if not EventBus.match_restart_requested.is_connected(_on_match_restart_requested):
		EventBus.match_restart_requested.connect(_on_match_restart_requested)

## Advances match survival timer while an active Grassland 10-slot match is running.
func _process(delta: float) -> void:
	if _is_match_active and not _match_ended:
		_survival_time_sec += delta

## Starts a fresh 10-slot offline Grassland match with `team_mode` and `seed_value`.
func start_grassland_match(
	map_def: MapDefinition,
	team_mode: MatchRules.TeamMode = MatchRules.TeamMode.SOLO,
	seed_value: int = 42
) -> void:
	var rules: MatchRules = _prepare_match_session(map_def, team_mode, seed_value, MatchRules.ConnectivityMode.OFFLINE, "LOCAL")
	SessionCoordinator.allocate_slot("local_player", "You", false, 0)
	_finalize_match_start(map_def, rules, true)

## Starts a synchronized 10-slot LAN match (Host spawns bots for remaining slots; Clients receive proxies).
func start_lan_match(
	map_def: MapDefinition,
	team_mode: MatchRules.TeamMode,
	seed_value: int,
	roster: Array[Dictionary],
	is_host_authority: bool
) -> void:
	var rules: MatchRules = _prepare_match_session(map_def, team_mode, seed_value, MatchRules.ConnectivityMode.LAN, "LAN")
	for entry: Dictionary in roster:
		SessionCoordinator.allocate_slot("peer_%d" % int(entry["peer_id"]), str(entry["callsign"]), false, int(entry["team_id"]))
	_finalize_match_start(map_def, rules, is_host_authority)

## Pauses and clears all match bots cleanly (called when switching to Classic Arena).
func pause_for_classic_arena() -> void:
	clear_match()
	_is_match_active = false
	_match_ended = false
	if _spawner != null:
		_spawner.set_spawning_paused(false)
	EventBus.emit_match_hud("ARENA", 0, 0, 0, 0, false)

## Frees all active bots and resets team counters.
func clear_match() -> void:
	for val: Variant in _active_bots.values():
		var bot: TacticalBot = val as TacticalBot
		if bot != null and is_instance_valid(bot):
			bot.queue_free()
	_active_bots.clear()
	_team_alive_counts.clear()

## Returns the currently active `MatchRules.TeamMode`.
func get_team_mode() -> MatchRules.TeamMode:
	return _team_mode

## Returns the current deterministic match seed.
func get_seed_value() -> int:
	return _seed_value

## Returns true while a Grassland 10-slot match is currently active.
func is_match_active() -> bool:
	return _is_match_active

func _prepare_match_session(
	map_def: MapDefinition, team_mode: MatchRules.TeamMode, seed_val: int,
	conn_mode: MatchRules.ConnectivityMode, room_code: String
) -> MatchRules:
	clear_match()
	_team_mode = team_mode
	_seed_value = seed_val
	_is_match_active = true
	_match_ended = false
	_player_kills = 0
	_survival_time_sec = 0.0
	_player_alive = true
	if _spawner != null:
		_spawner.set_spawning_paused(true)
		_spawner.clear_for_match_mode()
	var rules: MatchRules = MatchRules.create_default()
	rules.team_mode = _team_mode
	rules.connectivity_mode = conn_mode
	rules.max_participants = MatchRules.HARD_MAX_PARTICIPANTS
	rules.use_deterministic_seed = true
	rules.benchmark_seed = _seed_value
	rules.map_id = map_def.map_id if map_def != null else "map_01_grassland"
	SessionCoordinator.configure_session(rules, room_code)
	return rules

func _finalize_match_start(map_def: MapDefinition, rules: MatchRules, spawn_bots: bool) -> void:
	SessionCoordinator.fill_remaining_slots_with_bots()
	SessionCoordinator.transition_to(SessionCoordinator.MatchState.LOADING)
	SessionCoordinator.transition_to(SessionCoordinator.MatchState.IN_MATCH)
	_total_teams = rules.get_team_count()
	if spawn_bots:
		_spawn_match_bots(map_def, SessionCoordinator.get_slots(), rules.create_rng())
		_emit_hud_update()

func _spawn_match_bots(map_def: MapDefinition, slots: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	var team_anchors: Dictionary = {}
	var player_pos: Vector3 = _player.global_position if _player != null else Vector3(0.0, 0.5, 12.0)
	team_anchors[0] = Vector2(player_pos.x, player_pos.z)
	for t: int in range(1, _total_teams):
		team_anchors[t] = _pick_safe_team_anchor(map_def, rng, t, _total_teams)

	var team_member_idx: Dictionary = {}
	for entry: Dictionary in slots:
		var t_id: int = int(entry["team_id"])
		_team_alive_counts[t_id] = int(_team_alive_counts.get(t_id, 0)) + 1
		if not bool(entry["is_bot"]):
			continue
		var slot_idx: int = int(entry["slot_index"])
		var p_id: String = str(entry["participant_id"])
		var callsign: String = CALLSIGNS[slot_idx] if slot_idx < CALLSIGNS.size() else "Bot-%02d" % slot_idx
		var m_idx: int = int(team_member_idx.get(t_id, 0))
		team_member_idx[t_id] = m_idx + 1
		var anchor: Vector2 = team_anchors.get(t_id, Vector2(95.0, -95.0))
		var offset_ang: float = float(m_idx) * 1.45 + 0.6
		var offset_dist: float = 4.5 + float(m_idx) * 1.4
		var sx: float = anchor.x + cos(offset_ang) * offset_dist
		var sz: float = anchor.y + sin(offset_ang) * offset_dist
		var sy: float = map_def.sample_height(sx, sz) + 0.25 if map_def != null else 0.5
		var bot: TacticalBot = BOT_SCENE.instantiate() as TacticalBot
		if bot == null:
			continue
		_bots_root.add_child(bot)
		bot.global_position = Vector3(sx, sy, sz)
		bot.configure(p_id, callsign, t_id, t_id == 0, _player, map_def, _seed_value * 31 + slot_idx * 17)
		_active_bots[p_id] = bot

func _pick_safe_team_anchor(map_def: MapDefinition, rng: RandomNumberGenerator, team_idx: int, total_teams: int) -> Vector2:
	var base_ang: float = (float(team_idx) / float(maxi(1, total_teams - 1))) * TAU
	for _attempt: int in range(8):
		var ang: float = base_ang + rng.randf_range(-0.35, 0.35)
		var dist: float = rng.randf_range(75.0, 210.0)
		var pt: Vector2 = Vector2(cos(ang) * dist, sin(ang) * dist)
		if map_def == null or not map_def.is_in_lake(pt.x, pt.y):
			return pt
	return Vector2(-120.0, 95.0)

func _on_bot_eliminated(bot_id: String, _callsign: String, killer_name: String, team_id: int) -> void:
	if not _is_match_active or not _active_bots.has(bot_id):
		return
	_active_bots.erase(bot_id)
	if killer_name == "You" and team_id != 0:
		_player_kills += 1
	_decrement_team(team_id)
	_evaluate_match_state()

func _on_player_died(_participant_id: String) -> void:
	if not _is_match_active or not _player_alive:
		return
	_player_alive = false
	_decrement_team(0)
	_evaluate_match_state()

func _decrement_team(team_id: int) -> void:
	_team_alive_counts[team_id] = maxi(0, int(_team_alive_counts.get(team_id, 0)) - 1)

func _evaluate_match_state() -> void:
	_emit_hud_update()
	if _match_ended:
		return
	var alive_teams: int = _count_alive_teams()
	var player_team_alive: int = int(_team_alive_counts.get(0, 0))
	if player_team_alive > 0 and alive_teams <= 1:
		_finish_match(true, 1)
	elif player_team_alive <= 0 or (_team_mode == MatchRules.TeamMode.SOLO and not _player_alive):
		_finish_match(false, alive_teams + 1)

func _finish_match(is_victory: bool, placement: int) -> void:
	_match_ended = true
	SessionCoordinator.transition_to(SessionCoordinator.MatchState.POST_MATCH)
	var rules: MatchRules = SessionCoordinator.get_rules()
	EventBus.emit_match_finished(
		is_victory, clampi(placement, 1, _total_teams), _total_teams,
		_player_kills, _survival_time_sec, rules.get_team_mode_name() if rules != null else "SOLO"
	)

func _count_alive_teams() -> int:
	var count: int = 0
	for val: Variant in _team_alive_counts.values():
		if int(val) > 0:
			count += 1
	return count

func _emit_hud_update() -> void:
	var rules: MatchRules = SessionCoordinator.get_rules()
	EventBus.emit_match_hud(
		rules.get_team_mode_name() if rules != null else "SOLO",
		_active_bots.size() + (1 if _player_alive else 0),
		MatchRules.HARD_MAX_PARTICIPANTS, _count_alive_teams(), _player_kills, _is_match_active
	)

func _on_match_restart_requested(team_mode_int: int, new_seed: int) -> void:
	_team_mode = team_mode_int as MatchRules.TeamMode
	_seed_value = new_seed
	if _map_controller != null:
		_map_controller.start_new_grassland_match(_team_mode, _seed_value)
