class_name MatchSyncBridge
extends Node
## Host-authoritative ENet replication bridge (20 Hz unreliable_ordered transforms,
## host-synced bots & SafeZone, reliable combat/elimination validation).
## Remains completely dormant offline and never touches `scripts/rendering_research/`.

const REMOTE_AVATAR_SCENE: PackedScene = preload("res://scenes/remote_player.tscn")
const PLAYER_SYNC_INTERVAL: float = 0.05
const WORLD_SYNC_INTERVAL: float = 0.10

@export var player_path: NodePath
@export var room_manager_path: NodePath
@export var map_controller_path: NodePath
@export var match_director_path: NodePath

var _player: PlayerController = null
var _room_manager: RoomManager = null
var _map_controller: MapController = null
var _match_director: MatchDirector = null

var _avatars_root: Node3D = null
var _remote_peers: Dictionary = {}
var _proxy_bots: Dictionary = {}
var _lan_match_running: bool = false
var _player_sync_acc: float = 0.0
var _world_sync_acc: float = 0.0
var _last_zone_payload: Array = []


## Resolves scene references and hooks RoomManager, NetworkManager, and EventBus.
func _ready() -> void:
	_avatars_root = Node3D.new()
	_avatars_root.name = "NetworkAvatars"
	add_child(_avatars_root)

	_player = get_node_or_null(player_path) as PlayerController
	_room_manager = get_node_or_null(room_manager_path) as RoomManager
	_map_controller = get_node_or_null(map_controller_path) as MapController
	_match_director = get_node_or_null(match_director_path) as MatchDirector

	if _room_manager != null:
		_room_manager.lan_match_launched.connect(_on_lan_match_launched)
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.client_disconnected.connect(_on_client_disconnected)
	EventBus.safe_zone_updated.connect(_on_local_safe_zone_updated)
	EventBus.bot_eliminated.connect(_on_host_bot_eliminated)
	EventBus.match_hud_updated.connect(_on_host_match_hud)
	EventBus.match_finished.connect(_on_host_match_finished)


## Runs 20 Hz player state sync and 10 Hz host bot/zone replication during LAN matches.
func _process(delta: float) -> void:
	if NetworkManager.is_offline() or not _lan_match_running or _player == null:
		return

	_player_sync_acc += delta
	if _player_sync_acc >= PLAYER_SYNC_INTERVAL:
		_player_sync_acc = 0.0
		var slot_idx: int = _player.inventory.get_active_slot() if _player.inventory != null else 0
		rpc(
			&"rpc_sync_player_state",
			NetworkManager.get_local_peer_id(),
			_player.global_position,
			_player.rotation.y,
			_player.is_crouching(),
			slot_idx,
			float(_player.get_health())
		)

	if NetworkManager.is_host():
		_world_sync_acc += delta
		if _world_sync_acc >= WORLD_SYNC_INTERVAL:
			_world_sync_acc = 0.0
			_broadcast_host_world_snapshot()


## Clears all remote peer avatars and proxy bot avatars cleanly.
func clear_avatars() -> void:
	for val: Variant in _remote_peers.values():
		var av: RemotePlayer = val as RemotePlayer
		if av != null and is_instance_valid(av):
			av.queue_free()
	_remote_peers.clear()
	for val: Variant in _proxy_bots.values():
		var av: RemotePlayer = val as RemotePlayer
		if av != null and is_instance_valid(av):
			av.queue_free()
	_proxy_bots.clear()


## Unreliable 20 Hz player transform, posture, weapon slot, and HP replication.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func rpc_sync_player_state(
	peer_id: int, pos: Vector3, yaw: float, is_crouching: bool, _slot_idx: int, hp: float
) -> void:
	if NetworkManager.is_offline() or peer_id == NetworkManager.get_local_peer_id():
		return
	var avatar: RemotePlayer = _remote_peers.get(peer_id, null) as RemotePlayer
	if avatar != null and is_instance_valid(avatar):
		avatar.apply_network_state(pos, yaw, is_crouching, hp)


## Host -> Clients 10 Hz bot position/HP and SafeZone geometry replication.
@rpc("authority", "call_remote", "unreliable_ordered")
func rpc_sync_world_snapshot(bot_list: Array, zone_data: Array) -> void:
	if NetworkManager.is_offline() or NetworkManager.is_host():
		return
	var seen_ids: Dictionary = {}
	var my_team: int = _room_manager.get_peer_team(NetworkManager.get_local_peer_id()) if _room_manager != null else 0
	for entry: Variant in bot_list:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var bid: String = str(d["id"])
		seen_ids[bid] = true
		var proxy: RemotePlayer = _proxy_bots.get(bid, null) as RemotePlayer
		if proxy == null or not is_instance_valid(proxy):
			proxy = _spawn_proxy_bot(bid, str(d["name"]), int(d["team"]), int(d["team"]) == my_team)
		if proxy != null:
			proxy.apply_network_state(d["pos"] as Vector3, float(d["yaw"]), false, float(d["hp"]))

	for existing_id: Variant in _proxy_bots.keys():
		if not seen_ids.has(existing_id):
			var dead_proxy: RemotePlayer = _proxy_bots[existing_id] as RemotePlayer
			_proxy_bots.erase(existing_id)
			if dead_proxy != null and is_instance_valid(dead_proxy):
				dead_proxy.queue_free()

	if zone_data.size() == 8:
		EventBus.emit_safe_zone_updated(
			int(zone_data[0]), bool(zone_data[1]), float(zone_data[2]),
			zone_data[3] as Vector2, float(zone_data[4]),
			zone_data[5] as Vector2, float(zone_data[6]), bool(zone_data[7])
		)


## Any Peer -> Host reliable hit validation request against a remote human player.
@rpc("any_peer", "call_local", "reliable")
func rpc_request_peer_damage(target_peer_id: int, raw_damage: float, is_headshot: bool) -> void:
	if not NetworkManager.is_host() or _room_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if sender_id == target_peer_id:
		return
	var atk_team: int = _room_manager.get_peer_team(sender_id)
	var vic_team: int = _room_manager.get_peer_team(target_peer_id)
	if atk_team == vic_team:
		return
	var clamped: int = clampi(int(roundf(raw_damage)), 1, 160)
	var killer: String = _room_manager.get_peer_callsign(sender_id)
	rpc(&"rpc_apply_peer_damage", target_peer_id, clamped, killer, is_headshot)


## Host -> All reliable authoritative damage confirmation on `target_peer_id`.
@rpc("authority", "call_local", "reliable")
func rpc_apply_peer_damage(target_peer_id: int, damage: int, _killer_name: String, _is_headshot: bool) -> void:
	if target_peer_id == NetworkManager.get_local_peer_id() and _player != null:
		_player.take_damage(damage)


## Client -> Host reliable hit validation request against a host-authoritative TacticalBot.
@rpc("any_peer", "call_remote", "reliable")
func rpc_request_bot_damage(bot_slot_id: String, raw_damage: float, _is_headshot: bool) -> void:
	if not NetworkManager.is_host() or _room_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var atk_team: int = _room_manager.get_peer_team(sender_id)
	var killer: String = _room_manager.get_peer_callsign(sender_id)
	for node: Node in get_tree().get_nodes_in_group(&"tactical_bots"):
		if node is TacticalBot and (node as TacticalBot).slot_id == bot_slot_id:
			(node as TacticalBot).take_damage(clampf(raw_damage, 1.0, 160.0), killer, atk_team)
			return


## Host -> Clients reliable kill feed elimination broadcast.
@rpc("authority", "call_remote", "reliable")
func rpc_sync_bot_eliminated(bot_id: String, callsign: String, killer_name: String, team_id: int) -> void:
	EventBus.emit_bot_eliminated(bot_id, callsign, killer_name, team_id)


## Host -> Clients reliable match HUD counters broadcast.
@rpc("authority", "call_remote", "reliable")
func rpc_sync_match_hud(
	mode_name: String, alive: int, total: int, alive_teams: int, kills: int, active: bool
) -> void:
	EventBus.emit_match_hud(mode_name, alive, total, alive_teams, kills, active)


## Host -> Clients reliable post-match completion broadcast.
@rpc("authority", "call_remote", "reliable")
func rpc_sync_match_finished(
	is_victory: bool, placement: int, total_teams: int, kills: int, surv_sec: float, mode_name: String
) -> void:
	EventBus.emit_match_finished(is_victory, placement, total_teams, kills, surv_sec, mode_name)


func _on_lan_match_launched(team_mode_int: int, seed_val: int, roster: Array[Dictionary]) -> void:
	clear_avatars()
	_lan_match_running = true
	var local_id: int = NetworkManager.get_local_peer_id()
	var my_team: int = _room_manager.get_peer_team(local_id) if _room_manager != null else 0

	for entry: Dictionary in roster:
		var pid: int = int(entry["peer_id"])
		if pid == local_id:
			continue
		var av: RemotePlayer = REMOTE_AVATAR_SCENE.instantiate() as RemotePlayer
		if av == null:
			continue
		_avatars_root.add_child(av)
		var t_id: int = int(entry["team_id"])
		av.configure(pid, str(entry["callsign"]), t_id, t_id == my_team)
		av.hit_reported.connect(_on_remote_peer_hit_reported)
		_remote_peers[pid] = av

	if _map_controller != null:
		_map_controller.start_lan_grassland_match(
			team_mode_int as MatchRules.TeamMode, seed_val, roster, NetworkManager.is_host()
		)


func _broadcast_host_world_snapshot() -> void:
	var bots_data: Array = []
	for node: Node in get_tree().get_nodes_in_group(&"tactical_bots"):
		if node is TacticalBot and (node as TacticalBot).is_alive():
			var b: TacticalBot = node as TacticalBot
			bots_data.append({
				"id": b.slot_id, "name": b.callsign, "team": b.team_id,
				"pos": b.global_position, "yaw": b.rotation.y, "hp": b.get_health(),
			})
	rpc(&"rpc_sync_world_snapshot", bots_data, _last_zone_payload)


func _spawn_proxy_bot(bot_id: String, callsign: String, team_id: int, is_ally: bool) -> RemotePlayer:
	var proxy: RemotePlayer = REMOTE_AVATAR_SCENE.instantiate() as RemotePlayer
	if proxy == null:
		return null
	_avatars_root.add_child(proxy)
	proxy.configure(-1, callsign, team_id, is_ally)
	proxy.hit_reported.connect(
		func(_pid: int, dmg: float, is_hs: bool) -> void:
			rpc_id(1, &"rpc_request_bot_damage", bot_id, dmg, is_hs)
	)
	_proxy_bots[bot_id] = proxy
	return proxy


func _on_remote_peer_hit_reported(target_peer_id: int, dmg: float, is_hs: bool) -> void:
	if NetworkManager.is_lan_active():
		rpc_id(1, &"rpc_request_peer_damage", target_peer_id, dmg, is_hs)


func _on_peer_left(peer_id: int) -> void:
	if _remote_peers.has(peer_id):
		var av: RemotePlayer = _remote_peers[peer_id] as RemotePlayer
		_remote_peers.erase(peer_id)
		if av != null and is_instance_valid(av):
			av.queue_free()


func _on_client_disconnected(_reason: String) -> void:
	_lan_match_running = false
	clear_avatars()


func _on_local_safe_zone_updated(
	phase: int, shrinking: bool, timer: float, cur_c: Vector2, cur_r: float,
	next_c: Vector2, next_r: float, active: bool
) -> void:
	if NetworkManager.is_host():
		_last_zone_payload = [phase, shrinking, timer, cur_c, cur_r, next_c, next_r, active]


func _on_host_bot_eliminated(bot_id: String, callsign: String, killer: String, team_id: int) -> void:
	if NetworkManager.is_host() and _lan_match_running:
		rpc(&"rpc_sync_bot_eliminated", bot_id, callsign, killer, team_id)


func _on_host_match_hud(mode: String, alive: int, total: int, teams: int, kills: int, active: bool) -> void:
	if NetworkManager.is_host() and _lan_match_running:
		rpc(&"rpc_sync_match_hud", mode, alive, total, teams, kills, active)


func _on_host_match_finished(
	victory: bool, place: int, total_teams: int, kills: int, surv: float, mode: String
) -> void:
	if NetworkManager.is_host() and _lan_match_running:
		rpc(&"rpc_sync_match_finished", victory, place, total_teams, kills, surv, mode)
