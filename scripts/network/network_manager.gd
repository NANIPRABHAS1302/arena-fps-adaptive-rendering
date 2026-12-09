extends Node
## ENet LAN transport and UDP LAN auto-discovery service (`NetworkManager` autoload).
## Supports host-authoritative Wi-Fi/Ethernet LAN (up to 10 slots: 1 host + 9 clients),
## loopback `127.0.0.1` testing, UDP broadcast beacons on port 42421, and offline fallback.

signal host_started(port: int, room_name: String)
signal client_connected(local_peer_id: int)
signal client_disconnected(reason: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal lan_rooms_updated(rooms: Array[Dictionary])
signal network_error(message: String)
signal session_mode_changed(is_lan: bool, is_host_role: bool)

const DEFAULT_PORT: int = 7777
const DISCOVERY_PORT: int = 42421
const MAX_CLIENTS: int = 9
const BEACON_INTERVAL_SEC: float = 1.0
const ROOM_STALE_SEC: float = 3.5

var _peer: ENetMultiplayerPeer = null
var _is_lan: bool = false
var _is_host: bool = false
var _is_dedicated: bool = false
var _local_callsign: String = "Player"
var _room_name: String = "ARENA X LAN"
var _online_room_code: String = ""
var _host_port: int = DEFAULT_PORT
var _host_rules: MatchRules = null
var _beacon_player_count: int = 1
var _udp_broadcaster: PacketPeerUDP = null
var _udp_listener: PacketPeerUDP = null
var _is_broadcasting: bool = false
var _is_browsing: bool = false
var _beacon_acc: float = 0.0
var _discovered_rooms: Dictionary = {}

## Hooks Godot SceneTree MultiplayerAPI lifecycle signals on startup.
func _ready() -> void:
	multiplayer.peer_connected.connect(func(id: int) -> void: peer_joined.emit(id))
	multiplayer.peer_disconnected.connect(func(id: int) -> void: peer_left.emit(id))
	multiplayer.connected_to_server.connect(func() -> void: client_connected.emit(multiplayer.get_unique_id()))
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

## Drives periodic UDP LAN host beacons and discovery listener polling/pruning.
func _process(delta: float) -> void:
	if _is_broadcasting:
		_beacon_acc += delta
		if _beacon_acc >= BEACON_INTERVAL_SEC:
			_beacon_acc = 0.0
			_send_lan_beacon()
	if _is_browsing:
		_poll_discovery_packets()
		_prune_stale_rooms()

## Starts an ENet LAN Host on `port` (`max_clients = 9`, 10 total slots) and starts UDP beacon.
func host_lan(
	port: int = DEFAULT_PORT,
	room_name: String = "ARENA X LAN",
	rules: MatchRules = null,
	callsign: String = "Host"
) -> Error:
	disconnect_session()
	var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var clamped_port: int = clampi(port, 1024, 65535)
	var err: Error = enet.create_server(clamped_port, MAX_CLIENTS)
	if err != OK:
		network_error.emit("Failed to host LAN on port %d (err %d)." % [clamped_port, err])
		return err
	_peer = enet
	multiplayer.multiplayer_peer = _peer
	_is_lan = true
	_is_host = true
	_is_dedicated = false
	_online_room_code = ""
	_host_port = clamped_port
	_room_name = room_name.strip_edges() if not room_name.strip_edges().is_empty() else "ARENA X LAN"
	_local_callsign = callsign.strip_edges() if not callsign.strip_edges().is_empty() else "Host"
	_host_rules = rules if rules != null else MatchRules.create_default()
	_host_rules.connectivity_mode = MatchRules.ConnectivityMode.LAN
	_beacon_player_count = 1
	_start_beacon_broadcast()
	host_started.emit(_host_port, _room_name)
	session_mode_changed.emit(true, true)
	return OK

## Connects to an ENet LAN Host at `ip:port` as a client peer.
func join_lan(ip: String = "127.0.0.1", port: int = DEFAULT_PORT, callsign: String = "Client") -> Error:
	disconnect_session()
	var clean_ip: String = ip.strip_edges() if not ip.strip_edges().is_empty() else "127.0.0.1"
	var clamped_port: int = clampi(port, 1024, 65535)
	var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = enet.create_client(clean_ip, clamped_port)
	if err != OK:
		network_error.emit("Failed to connect to %s:%d (err %d)." % [clean_ip, clamped_port, err])
		return err
	_peer = enet
	multiplayer.multiplayer_peer = _peer
	_is_lan = true
	_is_host = false
	_host_port = clamped_port
	_local_callsign = callsign.strip_edges() if not callsign.strip_edges().is_empty() else "Client"
	session_mode_changed.emit(true, false)
	return OK

## Starts a headless/dedicated ENet server on `port` (`max_clients = 10`, peer 1 is pure authority).
func host_dedicated(port: int, room_code: String, rules: MatchRules) -> Error:
	disconnect_session()
	var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var clamped_port: int = clampi(port, 1024, 65535)
	var err: Error = enet.create_server(clamped_port, MatchRules.HARD_MAX_PARTICIPANTS)
	if err != OK:
		network_error.emit("Dedicated server failed on port %d (err %d)." % [clamped_port, err])
		return err
	_peer = enet
	multiplayer.multiplayer_peer = _peer
	_is_lan = true
	_is_host = true
	_is_dedicated = true
	_host_port = clamped_port
	_online_room_code = room_code.strip_edges().to_upper()
	_room_name = "Dedicated [%s]" % _online_room_code
	_local_callsign = "SERVER"
	_host_rules = rules if rules != null else MatchRules.create_default()
	_host_rules.connectivity_mode = MatchRules.ConnectivityMode.ONLINE
	host_started.emit(_host_port, _room_name)
	session_mode_changed.emit(true, true)
	return OK

## Connects to an online dedicated ENet server at `ip:port` using `room_code`.
func join_online(ip: String, port: int, callsign: String, room_code: String = "") -> Error:
	_online_room_code = room_code.strip_edges().to_upper()
	return join_lan(ip, port, callsign)

## Closes any active ENet peer and UDP broadcast, cleanly restoring offline authority.
func disconnect_session() -> void:
	_stop_beacon_broadcast()
	var was_lan: bool = _is_lan
	_is_lan = false
	_is_host = false
	_is_dedicated = false
	_online_room_code = ""
	if _peer != null:
		_peer.close()
		_peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	if was_lan:
		client_disconnected.emit("Disconnected")
		session_mode_changed.emit(false, false)

## Enables UDP LAN discovery listening on port 42421 (handles busy port safely on same PC).
func start_browsing() -> void:
	if _is_browsing:
		return
	_discovered_rooms.clear()
	_udp_listener = PacketPeerUDP.new()
	if _udp_listener.bind(DISCOVERY_PORT) != OK:
		_udp_listener.close()
		_udp_listener = null
		return
	_is_browsing = true
	lan_rooms_updated.emit(get_discovered_rooms())

## Stops UDP LAN discovery listening and closes the listener socket.
func stop_browsing() -> void:
	_is_browsing = false
	if _udp_listener != null:
		_udp_listener.close()
		_udp_listener = null

## Updates active human player count advertised in the host UDP LAN beacon.
func set_beacon_player_count(count: int) -> void:
	_beacon_player_count = clampi(count, 1, MatchRules.HARD_MAX_PARTICIPANTS)

## Pauses or resumes lobby UDP beacon broadcasts (paused once LAN match launches).
func set_beacon_active(active: bool) -> void:
	if _is_host:
		if active:
			_start_beacon_broadcast()
		else:
			_stop_beacon_broadcast()

## Returns true when running in local offline single-player mode.
func is_offline() -> bool: return not _is_lan
## Returns true when an ENet LAN/Online session (Host or Client) is active.
func is_lan_active() -> bool: return _is_lan
## Returns true when this instance is the authoritative ENet Host (peer 1).
func is_host() -> bool: return _is_lan and _is_host
## Returns true when this instance is running as a pure headless/dedicated server authority.
func is_dedicated_server() -> bool: return _is_lan and _is_host and _is_dedicated
## Returns the active online room code string (empty in LAN/Offline mode).
func get_room_code() -> String: return _online_room_code
## Returns the local peer ID (`1` for Offline/Host, `>1` for connected Clients).
func get_local_peer_id() -> int: return multiplayer.get_unique_id() if _is_lan else 1
## Returns the configured local player callsign.
func get_local_callsign() -> String: return _local_callsign
## Returns the hosted room name string.
func get_room_name() -> String: return _room_name
## Returns the host MatchRules resource configured on `host_lan()` or `host_dedicated()`.
func get_host_rules() -> MatchRules: return _host_rules

## Returns a snapshot array of currently discovered LAN rooms.
func get_discovered_rooms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for val: Variant in _discovered_rooms.values():
		if val is Dictionary:
			out.append((val as Dictionary).duplicate())
	return out

## Returns the first non-loopback IPv4 LAN address (or `127.0.0.1` fallback).
func get_local_ip() -> String:
	for addr: String in IP.get_local_addresses():
		if addr.contains(".") and not addr.begins_with("127.") and not addr.begins_with("169.254."):
			return addr
	return "127.0.0.1"

func _start_beacon_broadcast() -> void:
	if _udp_broadcaster == null:
		_udp_broadcaster = PacketPeerUDP.new()
		_udp_broadcaster.set_broadcast_enabled(true)
	_is_broadcasting = true
	_beacon_acc = BEACON_INTERVAL_SEC

func _stop_beacon_broadcast() -> void:
	_is_broadcasting = false
	if _udp_broadcaster != null:
		_udp_broadcaster.close()
		_udp_broadcaster = null

func _send_lan_beacon() -> void:
	if _udp_broadcaster == null or not _is_host:
		return
	var payload: Dictionary = {
		"game": "ARENA_X", "room_name": _room_name, "host_ip": get_local_ip(),
		"port": _host_port, "players": _beacon_player_count, "max_players": MatchRules.HARD_MAX_PARTICIPANTS,
		"team_mode": _host_rules.get_team_mode_name() if _host_rules != null else "SOLO",
		"seed": _host_rules.benchmark_seed if _host_rules != null else 42,
	}
	var raw: PackedByteArray = JSON.stringify(payload).to_utf8_buffer()
	_udp_broadcaster.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_udp_broadcaster.put_packet(raw)
	_udp_broadcaster.set_dest_address("127.0.0.1", DISCOVERY_PORT)
	_udp_broadcaster.put_packet(raw)

func _poll_discovery_packets() -> void:
	if _udp_listener == null:
		return
	var changed: bool = false
	while _udp_listener.get_available_packet_count() > 0:
		var pkt: PackedByteArray = _udp_listener.get_packet()
		var sender_ip: String = _udp_listener.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
		if parsed is Dictionary:
			var info: Dictionary = parsed as Dictionary
			if str(info.get("game", "")) != "ARENA_X":
				continue
			var ip_use: String = sender_ip if not sender_ip.is_empty() else str(info.get("host_ip", "127.0.0.1"))
			info["connect_ip"] = ip_use
			info["last_seen"] = Time.get_ticks_msec() * 0.001
			_discovered_rooms["%s:%d" % [ip_use, int(info.get("port", DEFAULT_PORT))]] = info
			changed = true
	if changed:
		lan_rooms_updated.emit(get_discovered_rooms())

func _prune_stale_rooms() -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	var stale: Array[String] = []
	for key: Variant in _discovered_rooms.keys():
		if now - float((_discovered_rooms[key] as Dictionary).get("last_seen", 0.0)) > ROOM_STALE_SEC:
			stale.append(str(key))
	if not stale.is_empty():
		for k: String in stale:
			_discovered_rooms.erase(k)
		lan_rooms_updated.emit(get_discovered_rooms())

func _on_connection_failed() -> void:
	network_error.emit("Connection to LAN host failed.")
	disconnect_session()

func _on_server_disconnected() -> void:
	network_error.emit("LAN host disconnected.")
	disconnect_session()
