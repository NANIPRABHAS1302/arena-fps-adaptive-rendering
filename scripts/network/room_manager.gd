class_name RoomManager
extends Node
## Decoupled host-authoritative LAN lobby registry tracking connected ENet peer IDs,
## callsigns, balanced team assignments (Solo/Duo/Squad), ready states, and match launch RPCs.

signal roster_updated(roster: Array[Dictionary], mode_name: String, seed_value: int, room_name: String)
signal lan_match_launched(team_mode: int, seed_value: int, roster: Array[Dictionary])

var _peers: Dictionary = {}
var _team_mode: MatchRules.TeamMode = MatchRules.TeamMode.SOLO
var _seed_value: int = 42
var _room_name: String = "ARENA X LAN"
var _is_dedicated_room: bool = false
var _auto_start_remaining: float = -1.0


## Connects NetworkManager session/peer signals on startup.
func _ready() -> void:
	NetworkManager.host_started.connect(_on_host_started)
	NetworkManager.client_connected.connect(_on_client_connected)
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.client_disconnected.connect(_on_client_disconnected)


## Host-only: closes lobby beacon and launches the 10-slot LAN match on Host + all Clients.
func request_start_lan_match() -> bool:
	if not NetworkManager.is_host() or _peers.is_empty():
		return false
	NetworkManager.set_beacon_active(false)
	var roster: Array[Dictionary] = get_roster_list()
	rpc(&"rpc_launch_lan_match", int(_team_mode), _seed_value, roster)
	return true


## Returns a sorted array of connected human peer records for UI and MatchSyncBridge.
func get_roster_list() -> Array[Dictionary]:
	var keys: Array[int] = []
	for k: Variant in _peers.keys():
		keys.append(int(k))
	keys.sort()
	var out: Array[Dictionary] = []
	var slot_idx: int = 0
	for pid: int in keys:
		var rec: Dictionary = (_peers[pid] as Dictionary).duplicate()
		rec["slot_index"] = slot_idx
		out.append(rec)
		slot_idx += 1
	return out


## Returns the team_id assigned to `peer_id` (defaults to `0`).
func get_peer_team(peer_id: int) -> int:
	if _peers.has(peer_id):
		return int((_peers[peer_id] as Dictionary).get("team_id", 0))
	return 0


## Returns the callsign assigned to `peer_id`.
func get_peer_callsign(peer_id: int) -> String:
	if _peers.has(peer_id):
		return str((_peers[peer_id] as Dictionary).get("callsign", "Peer-%d" % peer_id))
	return "Peer-%d" % peer_id


## Updates the dedicated server auto-start countdown and syncs it to lobby clients.
func set_dedicated_countdown(seconds: float) -> void:
	if not NetworkManager.is_dedicated_server():
		return
	_auto_start_remaining = seconds
	_broadcast_roster()


## Returns true when connected to or hosting a pure dedicated server room.
func is_dedicated_room() -> bool:
	return _is_dedicated_room


## Returns remaining auto-start countdown seconds (`< 0.0` when inactive).
func get_auto_start_remaining() -> float:
	return _auto_start_remaining


## Returns current connected human peer count in the room.
func get_human_count() -> int:
	return _peers.size()


## Returns the team mode label (`SOLO`, `DUO`, or `SQUAD`).
func get_mode_name() -> String:
	if _team_mode == MatchRules.TeamMode.DUO:
		return "DUO"
	if _team_mode == MatchRules.TeamMode.SQUAD:
		return "SQUAD"
	return "SOLO"


## Client -> Host RPC registering a newly connected peer's callsign into the lobby roster.
@rpc("any_peer", "call_remote", "reliable")
func rpc_register_client(callsign: String) -> void:
	if not NetworkManager.is_host():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0 or _peers.size() >= MatchRules.HARD_MAX_PARTICIPANTS:
		return
	var clean_name: String = callsign.strip_edges()
	if clean_name.is_empty():
		clean_name = "Player-%d" % sender_id
	_peers[sender_id] = {
		"peer_id": sender_id,
		"callsign": clean_name,
		"team_id": _assign_balanced_team(),
		"is_ready": true,
	}
	_broadcast_roster()


## Host -> All RPC synchronizing the full lobby roster and MatchRules metadata.
@rpc("authority", "call_local", "reliable")
func rpc_sync_room(
	roster: Array,
	team_mode_int: int,
	seed_val: int,
	room_title: String,
	is_dedicated: bool = false,
	countdown_sec: float = -1.0
) -> void:
	_team_mode = team_mode_int as MatchRules.TeamMode
	_seed_value = seed_val
	_room_name = room_title
	_is_dedicated_room = is_dedicated
	_auto_start_remaining = countdown_sec
	_peers.clear()
	for entry: Variant in roster:
		if entry is Dictionary:
			var rec: Dictionary = entry as Dictionary
			_peers[int(rec["peer_id"])] = rec.duplicate()
	roster_updated.emit(get_roster_list(), get_mode_name(), _seed_value, _room_name)


## Host -> All RPC launching the synchronized 10-slot Grassland LAN match.
@rpc("authority", "call_local", "reliable")
func rpc_launch_lan_match(team_mode_int: int, seed_val: int, roster: Array) -> void:
	var typed_roster: Array[Dictionary] = []
	for entry: Variant in roster:
		if entry is Dictionary:
			typed_roster.append((entry as Dictionary).duplicate())
	lan_match_launched.emit(team_mode_int, seed_val, typed_roster)


func _on_host_started(_port: int, room_title: String) -> void:
	var rules: MatchRules = NetworkManager.get_host_rules()
	_team_mode = rules.team_mode if rules != null else MatchRules.TeamMode.SOLO
	_seed_value = rules.benchmark_seed if rules != null else 42
	_room_name = room_title
	_is_dedicated_room = NetworkManager.is_dedicated_server()
	_auto_start_remaining = -1.0
	_peers.clear()
	if not _is_dedicated_room:
		_peers[1] = {
			"peer_id": 1,
			"callsign": NetworkManager.get_local_callsign(),
			"team_id": 0,
			"is_ready": true,
		}
	_broadcast_roster()


func _on_client_connected(_local_peer_id: int) -> void:
	rpc_id(1, &"rpc_register_client", NetworkManager.get_local_callsign())


func _on_peer_left(peer_id: int) -> void:
	if not NetworkManager.is_host():
		return
	if _peers.erase(peer_id):
		_broadcast_roster()


func _on_client_disconnected(_reason: String) -> void:
	_peers.clear()
	_is_dedicated_room = false
	_auto_start_remaining = -1.0
	roster_updated.emit([], get_mode_name(), _seed_value, _room_name)


func _broadcast_roster() -> void:
	if not NetworkManager.is_host():
		return
	NetworkManager.set_beacon_player_count(_peers.size())
	rpc(&"rpc_sync_room", get_roster_list(), int(_team_mode), _seed_value, _room_name, _is_dedicated_room, _auto_start_remaining)


func _assign_balanced_team() -> int:
	var rules: MatchRules = MatchRules.create_default()
	rules.team_mode = _team_mode
	var team_count: int = rules.get_team_count()
	var team_size: int = rules.get_team_size()
	var best_team: int = 0
	var lowest: int = MatchRules.HARD_MAX_PARTICIPANTS + 1
	for t: int in range(team_count):
		var c: int = 0
		for val: Variant in _peers.values():
			if int((val as Dictionary).get("team_id", -1)) == t:
				c += 1
		if c < team_size and c < lowest:
			lowest = c
			best_team = t
	return best_team
