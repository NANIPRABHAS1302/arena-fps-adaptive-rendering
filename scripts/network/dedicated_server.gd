class_name DedicatedServerController
extends Node
## Pure headless/dedicated ENet server controller for ARENA X online matches.
## Auto-activates on `--dedicated-server` or `DisplayServer.get_name() == "headless"`,
## disables local player/HUD, runs LOBBY -> COUNTDOWN -> IN_MATCH -> POST_MATCH loops,
## streams Grassland cells around active remote peers, and heartbeats to lobby_directory.py.

enum ServerPhase { INACTIVE, LOBBY, COUNTDOWN, IN_MATCH, POST_MATCH }

const HEARTBEAT_INTERVAL_SEC: float = 5.0
const POST_MATCH_COOLDOWN_SEC: float = 10.0

@export var player_path: NodePath
@export var hud_path: NodePath
@export var room_manager_path: NodePath
@export var map_controller_path: NodePath
@export var match_director_path: NodePath
@export var spawner_path: NodePath

var _player: PlayerController = null
var _hud: CanvasLayer = null
var _room_manager: RoomManager = null
var _map_controller: MapController = null
var _match_director: MatchDirector = null
var _spawner: EnemySpawner = null
var _http: HTTPRequest = null

var _phase: ServerPhase = ServerPhase.INACTIVE
var _port: int = 7777
var _team_mode: MatchRules.TeamMode = MatchRules.TeamMode.SOLO
var _seed_value: int = 42
var _room_code: String = "ARX-01"
var _region: String = "LOCAL"
var _directory_url: String = "http://127.0.0.1:8085"
var _auto_start_sec: float = 12.0
var _max_players: int = MatchRules.HARD_MAX_PARTICIPANTS

var _countdown_timer: float = 0.0
var _last_countdown_int: int = -1
var _post_match_timer: float = 0.0
var _heartbeat_acc: float = 0.0
var _stream_sync_acc: float = 0.0
var _directory_warned: bool = false


## Detects dedicated/headless CLI flags and defers server boot until scene nodes initialize.
func _ready() -> void:
	if not is_dedicated_launch():
		set_process(false)
		return
	_parse_cli_args()
	_player = get_node_or_null(player_path) as PlayerController
	_hud = get_node_or_null(hud_path) as CanvasLayer
	_room_manager = get_node_or_null(room_manager_path) as RoomManager
	_map_controller = get_node_or_null(map_controller_path) as MapController
	_match_director = get_node_or_null(match_director_path) as MatchDirector
	_spawner = get_node_or_null(spawner_path) as EnemySpawner
	call_deferred(&"_boot_dedicated_server")


## Returns true if launched with `--dedicated-server` or Godot `--headless` display driver.
static func is_dedicated_launch() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--dedicated-server":
			return true
	for arg: String in OS.get_cmdline_args():
		if arg == "--dedicated-server":
			return true
	return false


## Drives automated lobby countdown, match streaming around remote peers, and directory heartbeats.
func _process(delta: float) -> void:
	if _phase == ServerPhase.INACTIVE:
		return

	_heartbeat_acc += delta
	if _heartbeat_acc >= HEARTBEAT_INTERVAL_SEC:
		_heartbeat_acc = 0.0
		_send_directory_heartbeat()

	var humans: int = _room_manager.get_human_count() if _room_manager != null else 0
	if _phase == ServerPhase.LOBBY:
		if humans >= 1:
			_enter_countdown()
	elif _phase == ServerPhase.COUNTDOWN:
		if humans <= 0:
			_enter_lobby()
			return
		_countdown_timer -= delta
		var secs: int = maxi(0, int(ceil(_countdown_timer)))
		if secs != _last_countdown_int:
			_last_countdown_int = secs
			if _room_manager != null:
				_room_manager.set_dedicated_countdown(float(secs))
		if _countdown_timer <= 0.0:
			_launch_dedicated_match()
	elif _phase == ServerPhase.IN_MATCH:
		_step_server_streaming(delta)
		if humans <= 0:
			_enter_post_match()
	elif _phase == ServerPhase.POST_MATCH:
		_post_match_timer -= delta
		if _post_match_timer <= 0.0:
			_enter_lobby()


func _boot_dedicated_server() -> void:
	_disable_local_client_nodes()

	_http = HTTPRequest.new()
	_http.name = "DirectoryHeartbeat"
	_http.timeout = 3.0
	_http.request_completed.connect(_on_heartbeat_completed)
	add_child(_http)

	EventBus.match_finished.connect(_on_match_finished)

	var rules: MatchRules = MatchRules.create_default()
	rules.team_mode = _team_mode
	rules.connectivity_mode = MatchRules.ConnectivityMode.ONLINE
	rules.max_participants = clampi(_max_players, 2, MatchRules.HARD_MAX_PARTICIPANTS)
	rules.benchmark_seed = _seed_value
	rules.map_id = "map_01_grassland"

	var err: Error = NetworkManager.host_dedicated(_port, _room_code, rules)
	if err != OK:
		push_error("DedicatedServerController could not bind port %d." % _port)
		return

	print("[ARENA X Dedicated] Listening on UDP %d | Code: %s | Mode: %s | Seed: %d" % [
		_port, _room_code, rules.get_team_mode_name(), _seed_value
	])
	_enter_lobby()
	_send_directory_heartbeat()


func _disable_local_client_nodes() -> void:
	if _hud != null:
		_hud.visible = false
	if _spawner != null:
		_spawner.set_spawning_paused(true)
		_spawner.clear_for_match_mode()
	if _match_director != null:
		_match_director.clear_match()
	if _player != null:
		_player.visible = false
		_player.set_process(false)
		_player.set_physics_process(false)
		_player.set_process_unhandled_input(false)
		if _player.collision_shape != null:
			_player.collision_shape.disabled = true
		var weapon: Node = _player.get_node_or_null("CameraRig/FirstPersonCamera/WeaponMount")
		if weapon != null:
			weapon.set_process(false)
			weapon.set_process_unhandled_input(false)


func _enter_lobby() -> void:
	_phase = ServerPhase.LOBBY
	_last_countdown_int = -1
	if _match_director != null:
		_match_director.clear_match()
	if _room_manager != null:
		_room_manager.set_dedicated_countdown(-1.0)
	_send_directory_heartbeat()


func _enter_countdown() -> void:
	_phase = ServerPhase.COUNTDOWN
	_countdown_timer = _auto_start_sec
	_last_countdown_int = int(ceil(_countdown_timer))
	if _room_manager != null:
		_room_manager.set_dedicated_countdown(_countdown_timer)
	print("[ARENA X Dedicated] Human joined — starting match in %ds..." % _last_countdown_int)


func _launch_dedicated_match() -> void:
	_phase = ServerPhase.IN_MATCH
	if _room_manager != null:
		_room_manager.set_dedicated_countdown(-1.0)
		_room_manager.request_start_lan_match()
	_send_directory_heartbeat()
	print("[ARENA X Dedicated] Match launched (%d humans + bots)." % (
		_room_manager.get_human_count() if _room_manager != null else 0
	))


func _enter_post_match() -> void:
	_phase = ServerPhase.POST_MATCH
	_post_match_timer = POST_MATCH_COOLDOWN_SEC
	_send_directory_heartbeat()
	print("[ARENA X Dedicated] Match finished — returning to LOBBY in %ds." % int(POST_MATCH_COOLDOWN_SEC))


func _step_server_streaming(delta: float) -> void:
	_stream_sync_acc += delta
	if _stream_sync_acc < 0.4 or _map_controller == null:
		return
	_stream_sync_acc = 0.0
	var streamer: WorldStreamer = _map_controller.get_active_streamer()
	if streamer == null:
		return
	for node: Node in get_tree().get_nodes_in_group(&"remote_players"):
		if node is RemotePlayer and (node as RemotePlayer).peer_id > 1:
			streamer.set_target(node as Node3D)
			return


func _send_directory_heartbeat() -> void:
	if _http == null or _directory_url.is_empty():
		return
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var url: String = "%s/api/rooms/register" % _directory_url.trim_suffix("/")
	var mode_name: String = _room_manager.get_mode_name() if _room_manager != null else "SOLO"
	var state_name: String = "IN_MATCH" if _phase == ServerPhase.IN_MATCH else (
		"POST_MATCH" if _phase == ServerPhase.POST_MATCH else "LOBBY"
	)
	var body: Dictionary = {
		"room_code": _room_code,
		"region": _region,
		"host": NetworkManager.get_local_ip(),
		"port": _port,
		"mode": mode_name,
		"players": _room_manager.get_human_count() if _room_manager != null else 0,
		"max_players": _max_players,
		"state": state_name,
		"seed": _seed_value,
	}
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	_http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body))


func _on_heartbeat_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		if not _directory_warned:
			_directory_warned = true
			print("[ARENA X Dedicated] Directory %s unreachable (direct IP:%d still active)." % [_directory_url, _port])
	else:
		_directory_warned = false


func _on_match_finished(
	_victory: bool, _place: int, _total_teams: int, _kills: int, _surv: float, _mode: String
) -> void:
	if _phase == ServerPhase.IN_MATCH:
		_enter_post_match()


func _parse_cli_args() -> void:
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(OS.get_cmdline_user_args())
	for arg: String in all_args:
		if arg.begins_with("--port="):
			_port = clampi(int(arg.get_slice("=", 1)), 1024, 65535)
		elif arg.begins_with("--seed="):
			_seed_value = maxi(1, int(arg.get_slice("=", 1)))
		elif arg.begins_with("--room-code="):
			_room_code = arg.get_slice("=", 1).strip_edges().to_upper()
		elif arg.begins_with("--directory-url="):
			_directory_url = arg.get_slice("=", 1).strip_edges()
		elif arg.begins_with("--auto-start-sec="):
			_auto_start_sec = clampf(float(arg.get_slice("=", 1)), 2.0, 120.0)
		elif arg.begins_with("--max-players="):
			_max_players = clampi(int(arg.get_slice("=", 1)), 2, MatchRules.HARD_MAX_PARTICIPANTS)
		elif arg.begins_with("--region="):
			_region = arg.get_slice("=", 1).strip_edges().to_upper()
		elif arg.begins_with("--mode="):
			var m: String = arg.get_slice("=", 1).strip_edges().to_upper()
			_team_mode = MatchRules.TeamMode.DUO if m == "DUO" else (
				MatchRules.TeamMode.SQUAD if m == "SQUAD" else MatchRules.TeamMode.SOLO
			)
