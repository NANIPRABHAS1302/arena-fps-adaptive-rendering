class_name OnlineLobbyPanel
extends VBoxContainer
## Online / Dedicated Server browser UI panel mounted inside `LANLobbyOverlay`.
## Supports Directory URL refresh, live dedicated server list, Join by Room Code,
## and Direct Dedicated IP:Port join without bloating `lan_lobby_overlay.gd`.

@export var callsign_edit_path: NodePath
@export var status_label_path: NodePath

@onready var dir_url_edit: LineEdit = $DirRow/DirUrlEdit
@onready var refresh_btn: Button = $DirRow/RefreshBtn
@onready var code_edit: LineEdit = $CodeRow/CodeEdit
@onready var code_join_btn: Button = $CodeRow/CodeJoinBtn
@onready var direct_ip_edit: LineEdit = $DirectDedRow/DirectIpEdit
@onready var direct_port_spin: SpinBox = $DirectDedRow/DirectPortSpin
@onready var direct_join_btn: Button = $DirectDedRow/DirectJoinBtn
@onready var servers_box: VBoxContainer = $ServersScroll/ServersBox

var _client: OnlineLobbyClient = null
var _callsign_edit: LineEdit = null
var _status_label: Label = null


## Initializes OnlineLobbyClient and connects directory/join button callbacks.
func _ready() -> void:
	_callsign_edit = get_node_or_null(callsign_edit_path) as LineEdit
	_status_label = get_node_or_null(status_label_path) as Label

	_client = OnlineLobbyClient.new()
	_client.name = "OnlineLobbyClient"
	add_child(_client)
	_client.rooms_fetched.connect(_on_rooms_fetched)
	_client.room_resolved.connect(_on_room_resolved)
	_client.request_failed.connect(_on_request_failed)

	if refresh_btn != null:
		refresh_btn.pressed.connect(refresh_servers)
	if code_join_btn != null:
		code_join_btn.pressed.connect(_on_code_join_pressed)
	if direct_join_btn != null:
		direct_join_btn.pressed.connect(_on_direct_join_pressed)

	NetworkManager.session_mode_changed.connect(_on_session_mode_changed)
	_refresh_button_states()


## Requests the current list of live dedicated servers from the configured Directory URL.
func refresh_servers() -> void:
	if _client == null:
		return
	var url: String = dir_url_edit.text if dir_url_edit != null else "http://127.0.0.1:8085"
	_set_status("Refreshing online directory (%s)..." % url, false)
	_client.fetch_rooms(url)


func _on_code_join_pressed() -> void:
	if _client == null:
		return
	var url: String = dir_url_edit.text if dir_url_edit != null else "http://127.0.0.1:8085"
	var code: String = code_edit.text if code_edit != null else ""
	_set_status("Resolving room code '%s'..." % code.strip_edges().to_upper(), false)
	_client.resolve_room_code(url, code)


func _on_direct_join_pressed() -> void:
	var ip: String = direct_ip_edit.text if direct_ip_edit != null else "127.0.0.1"
	var port: int = int(direct_port_spin.value) if direct_port_spin != null else NetworkManager.DEFAULT_PORT
	var callsign: String = _get_callsign()
	NetworkManager.stop_browsing()
	var err: Error = NetworkManager.join_online(ip, port, callsign, "DIRECT")
	if err == OK:
		_set_status("Connecting directly to dedicated server %s:%d..." % [ip, port], false)


func _on_rooms_fetched(rooms: Array[Dictionary]) -> void:
	if servers_box == null:
		return
	for c: Node in servers_box.get_children():
		c.queue_free()
	if rooms.is_empty():
		var empty: Label = Label.new()
		empty.text = "No online dedicated servers registered yet."
		servers_box.add_child(empty)
		_set_status("Directory online — 0 active dedicated servers.", false)
		return
	_set_status("Found %d live online dedicated server(s)." % rooms.size(), false)
	for room: Dictionary in rooms:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "[%s] %s  %d/%d  (%s)" % [
			str(room.get("room_code", "???")),
			str(room.get("mode", "SOLO")),
			int(room.get("players", 0)),
			int(room.get("max_players", 10)),
			str(room.get("state", "LOBBY")),
		]
		row.add_child(lbl)
		var btn: Button = Button.new()
		btn.text = "Join"
		btn.disabled = NetworkManager.is_lan_active()
		var room_copy: Dictionary = room.duplicate()
		btn.pressed.connect(func() -> void: _join_resolved_room(room_copy))
		row.add_child(btn)
		servers_box.add_child(row)


func _on_room_resolved(room: Dictionary) -> void:
	_join_resolved_room(room)


func _join_resolved_room(room: Dictionary) -> void:
	if _client == null:
		return
	var err: Error = _client.connect_to_room(room, _get_callsign())
	if err == OK:
		_set_status("Joining [%s] at %s:%d..." % [
			str(room.get("room_code", "")), str(room.get("host", "")), int(room.get("port", 7777))
		], false)


func _on_request_failed(message: String) -> void:
	_set_status(message, true)


func _on_session_mode_changed(_is_lan: bool, _is_host: bool) -> void:
	_refresh_button_states()


func _refresh_button_states() -> void:
	var busy: bool = NetworkManager.is_lan_active()
	if code_join_btn != null:
		code_join_btn.disabled = busy
	if direct_join_btn != null:
		direct_join_btn.disabled = busy


func _get_callsign() -> String:
	return _callsign_edit.text if _callsign_edit != null else "Client"


func _set_status(msg: String, is_err: bool) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.44, 0.4, 1.0) if is_err else Color(0.66, 0.9, 1.0, 1.0)
		)
