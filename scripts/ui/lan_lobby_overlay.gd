class_name LANLobbyOverlay
extends Control
## ENet LAN Multiplayer Lobby toggled via `F10` (`toggle_lan_menu`).
## Supports Hosting (SOLO/DUO/SQUAD, Seed, Port), auto-discovered UDP LAN room list,
## Direct IP `127.0.0.1:7777` join, 10-slot human+[BOT] roster, and Host match launch.

@onready var status_label: Label = $Panel/Margin/VBox/StatusLabel
@onready var callsign_edit: LineEdit = $Panel/Margin/VBox/TopInputs/CallsignEdit
@onready var room_edit: LineEdit = $Panel/Margin/VBox/Columns/HostCol/RoomEdit
@onready var mode_option: OptionButton = $Panel/Margin/VBox/Columns/HostCol/ModeOption
@onready var seed_spin: SpinBox = $Panel/Margin/VBox/Columns/HostCol/SeedSpin
@onready var host_port_spin: SpinBox = $Panel/Margin/VBox/Columns/HostCol/HostPortSpin
@onready var host_btn: Button = $Panel/Margin/VBox/Columns/HostCol/HostBtn
@onready var ip_edit: LineEdit = $Panel/Margin/VBox/Columns/JoinCol/DirectRow/IpEdit
@onready var join_port_spin: SpinBox = $Panel/Margin/VBox/Columns/JoinCol/DirectRow/JoinPortSpin
@onready var join_btn: Button = $Panel/Margin/VBox/Columns/JoinCol/DirectRow/JoinBtn
@onready var rooms_box: VBoxContainer = $Panel/Margin/VBox/Columns/JoinCol/RoomsScroll/RoomsBox
@onready var roster_box: VBoxContainer = $Panel/Margin/VBox/Columns/RosterCol/RosterScroll/RosterBox
@onready var start_match_btn: Button = $Panel/Margin/VBox/Footer/StartMatchBtn
@onready var leave_btn: Button = $Panel/Margin/VBox/Footer/LeaveBtn
@onready var close_btn: Button = $Panel/Margin/VBox/Footer/CloseBtn

var _room_manager: RoomManager = null


## Initializes always-process lobby UI, mode options, and NetworkManager/RoomManager hooks.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if mode_option != null and mode_option.item_count == 0:
		mode_option.add_item("SOLO (10x1)", MatchRules.TeamMode.SOLO)
		mode_option.add_item("DUO (5x2)", MatchRules.TeamMode.DUO)
		mode_option.add_item("SQUAD (2x5)", MatchRules.TeamMode.SQUAD)

	if host_btn != null:
		host_btn.pressed.connect(_on_host_pressed)
	if join_btn != null:
		join_btn.pressed.connect(_on_join_direct_pressed)
	if start_match_btn != null:
		start_match_btn.pressed.connect(_on_start_match_pressed)
	if leave_btn != null:
		leave_btn.pressed.connect(_on_leave_pressed)
	if close_btn != null:
		close_btn.pressed.connect(func() -> void: set_overlay_open(false))

	NetworkManager.lan_rooms_updated.connect(_on_lan_rooms_updated)
	NetworkManager.network_error.connect(_on_network_error)
	NetworkManager.session_mode_changed.connect(_on_session_mode_changed)
	call_deferred(&"_resolve_room_manager")


## Toggles LAN lobby on `F10` (`toggle_lan_menu`) or closes on `Esc`.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_lan_menu"):
		set_overlay_open(not visible)
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed(&"ui_cancel"):
		set_overlay_open(false)
		get_viewport().set_input_as_handled()


## Opens or closes the LAN lobby, managing UDP room browsing and mouse cursor capture.
func set_overlay_open(open: bool) -> void:
	visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		if NetworkManager.is_offline():
			NetworkManager.start_browsing()
		_refresh_controls()
	else:
		NetworkManager.stop_browsing()


func _resolve_room_manager() -> void:
	var root_scene: Node = get_tree().current_scene
	if root_scene != null:
		_room_manager = root_scene.get_node_or_null("RoomManager") as RoomManager
		if _room_manager != null:
			_room_manager.roster_updated.connect(_on_roster_updated)
			_room_manager.lan_match_launched.connect(_on_lan_match_launched)
	_refresh_controls()


func _on_host_pressed() -> void:
	var rules: MatchRules = MatchRules.create_default()
	rules.team_mode = (mode_option.get_selected_id() if mode_option != null else 0) as MatchRules.TeamMode
	rules.connectivity_mode = MatchRules.ConnectivityMode.LAN
	rules.benchmark_seed = int(seed_spin.value) if seed_spin != null else 42
	var port: int = int(host_port_spin.value) if host_port_spin != null else NetworkManager.DEFAULT_PORT
	var room_name: String = room_edit.text if room_edit != null else "ARENA X LAN"
	var callsign: String = callsign_edit.text if callsign_edit != null else "Host"
	NetworkManager.stop_browsing()
	var err: Error = NetworkManager.host_lan(port, room_name, rules, callsign)
	if err == OK:
		_set_status("Hosting '%s' on %s:%d (UDP discovery active)." % [room_name, NetworkManager.get_local_ip(), port], false)


func _on_join_direct_pressed() -> void:
	var ip: String = ip_edit.text if ip_edit != null else "127.0.0.1"
	var port: int = int(join_port_spin.value) if join_port_spin != null else NetworkManager.DEFAULT_PORT
	_join_target(ip, port)


func _join_target(ip: String, port: int) -> void:
	var callsign: String = callsign_edit.text if callsign_edit != null else "Client"
	NetworkManager.stop_browsing()
	var err: Error = NetworkManager.join_lan(ip, port, callsign)
	if err == OK:
		_set_status("Connecting to LAN host %s:%d..." % [ip, port], false)


func _on_start_match_pressed() -> void:
	if _room_manager != null:
		_room_manager.request_start_lan_match()


func _on_leave_pressed() -> void:
	NetworkManager.disconnect_session()
	if visible:
		NetworkManager.start_browsing()
	_set_status("Returned to Offline mode.", false)
	_refresh_controls()


func _on_lan_match_launched(_mode: int, _seed: int, _roster: Array[Dictionary]) -> void:
	set_overlay_open(false)


func _on_session_mode_changed(_is_lan: bool, _is_host: bool) -> void:
	_refresh_controls()


func _on_network_error(msg: String) -> void:
	_set_status(msg, true)
	_refresh_controls()


func _on_lan_rooms_updated(rooms: Array[Dictionary]) -> void:
	if rooms_box == null:
		return
	for c: Node in rooms_box.get_children():
		c.queue_free()
	if rooms.is_empty():
		var empty: Label = Label.new()
		empty.text = "Scanning LAN (UDP 42421)... or use Direct IP."
		rooms_box.add_child(empty)
		return
	for info: Dictionary in rooms:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s (%s) %d/%d" % [
			str(info.get("room_name", "LAN")), str(info.get("team_mode", "SOLO")),
			int(info.get("players", 1)), int(info.get("max_players", 10))
		]
		row.add_child(lbl)
		var btn: Button = Button.new()
		btn.text = "Join"
		var target_ip: String = str(info.get("connect_ip", "127.0.0.1"))
		var target_port: int = int(info.get("port", NetworkManager.DEFAULT_PORT))
		btn.pressed.connect(func() -> void: _join_target(target_ip, target_port))
		row.add_child(btn)
		rooms_box.add_child(row)


func _on_roster_updated(roster: Array[Dictionary], mode_name: String, seed_val: int, room_name: String) -> void:
	_refresh_controls()
	if roster_box == null:
		return
	for c: Node in roster_box.get_children():
		c.queue_free()
	if roster.is_empty():
		var empty: Label = Label.new()
		empty.text = "Not in a LAN / Online room."
		roster_box.add_child(empty)
		return
	var is_ded: bool = _room_manager != null and _room_manager.is_dedicated_room()
	var cd: float = _room_manager.get_auto_start_remaining() if _room_manager != null else -1.0
	if is_ded:
		var badge: Label = Label.new()
		badge.text = "[DEDICATED SERVER]" if cd < 0.0 else "[DEDICATED SERVER] Starting in %ds..." % int(ceil(cd))
		badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34, 1.0))
		roster_box.add_child(badge)
	_set_status("Room: %s  |  Mode: %s  |  Seed: %d  |  Humans: %d/10" % [room_name, mode_name, seed_val, roster.size()], false)
	for entry: Dictionary in roster:
		var lbl: Label = Label.new()
		var pid: int = int(entry["peer_id"])
		var role: String = "HOST" if pid == 1 else "CLIENT"
		lbl.text = "[%s] %s  (Team %d)" % [role, str(entry["callsign"]), int(entry["team_id"]) + 1]
		lbl.add_theme_color_override("font_color", Color(0.45, 0.94, 1.0) if pid == 1 else Color(0.86, 0.96, 0.88))
		roster_box.add_child(lbl)
	var bot_slots: int = maxi(0, MatchRules.HARD_MAX_PARTICIPANTS - roster.size())
	if bot_slots > 0:
		var b_lbl: Label = Label.new()
		b_lbl.text = "+ %d [BOT] fill slots on match start" % bot_slots
		b_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
		roster_box.add_child(b_lbl)


func _refresh_controls() -> void:
	var in_lan: bool = NetworkManager.is_lan_active()
	var is_host: bool = NetworkManager.is_host()
	var is_ded: bool = _room_manager != null and _room_manager.is_dedicated_room()
	if host_btn != null:
		host_btn.disabled = in_lan
	if join_btn != null:
		join_btn.disabled = in_lan
	if start_match_btn != null:
		start_match_btn.visible = not is_ded
		start_match_btn.disabled = not is_host
	if leave_btn != null:
		leave_btn.disabled = not in_lan


func _set_status(text: String, is_err: bool) -> void:
	if status_label != null:
		status_label.text = text
		status_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.44, 0.4, 1.0) if is_err else Color(0.66, 0.9, 1.0, 1.0)
		)
