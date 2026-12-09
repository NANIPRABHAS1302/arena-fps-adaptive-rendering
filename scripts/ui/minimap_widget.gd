class_name MinimapWidget
extends PanelContainer
## Compact top-right Minimap & Compass HUD panel displaying active map name,
## cardinal bearing, live world (X, Z) coordinates, streamed cell [gx, gz],
## active loaded cell count, and a live 8x8 cell-streaming radar.

const CARDINALS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

@onready var map_name_label: Label = $Margin/VBox/Header/MapNameLabel
@onready var compass_label: Label = $Margin/VBox/CompassLabel
@onready var coords_label: Label = $Margin/VBox/CoordsLabel
@onready var cell_label: Label = $Margin/VBox/CellLabel
@onready var grid_canvas: Control = $Margin/VBox/GridCanvas

var _player: Node3D = null
var _map_def: MapDefinition = null
var _streamer: WorldStreamer = null
var _current_cell: Vector2i = Vector2i.ZERO
var _active_cell_count: int = 0
var _zone_active: bool = false
var _zone_center: Vector2 = Vector2.ZERO
var _zone_radius: float = 920.0
var _next_zone_center: Vector2 = Vector2.ZERO
var _next_zone_radius: float = 520.0
var _is_outside_zone: bool = false
var _hostile_pings: Array[Dictionary] = []


## Connects the radar canvas draw callback and EventBus world-streaming signals.
func _ready() -> void:
	if grid_canvas != null and not grid_canvas.draw.is_connected(_on_grid_canvas_draw):
		grid_canvas.draw.connect(_on_grid_canvas_draw)
	if not EventBus.map_changed.is_connected(_on_map_changed):
		EventBus.map_changed.connect(_on_map_changed)
	if not EventBus.world_cell_loaded.is_connected(_on_cell_count_changed):
		EventBus.world_cell_loaded.connect(_on_cell_count_changed)
	if not EventBus.world_cell_unloaded.is_connected(_on_cell_count_changed):
		EventBus.world_cell_unloaded.connect(_on_cell_count_changed)
	if not EventBus.player_cell_changed.is_connected(_on_player_cell_changed):
		EventBus.player_cell_changed.connect(_on_player_cell_changed)
	if not EventBus.safe_zone_updated.is_connected(_on_safe_zone_updated):
		EventBus.safe_zone_updated.connect(_on_safe_zone_updated)
	if not EventBus.player_zone_status_changed.is_connected(_on_player_zone_status):
		EventBus.player_zone_status_changed.connect(_on_player_zone_status)
	if not EventBus.bot_fired.is_connected(_on_bot_fired):
		EventBus.bot_fired.connect(_on_bot_fired)


## Updates live world coordinates, cardinal compass bearing, cell status, and radar each frame.
func _process(delta: float) -> void:
	_step_hostile_pings(delta)
	if _player == null or not is_instance_valid(_player):
		return
	var pos: Vector3 = _player.global_position
	var heading_deg: float = _compute_heading_degrees(_player)
	var cardinal: String = _degrees_to_cardinal(heading_deg)

	if compass_label != null:
		compass_label.text = "HDG: %s  (%03d°)" % [cardinal, int(roundf(heading_deg)) % 360]
	if coords_label != null:
		coords_label.text = "X: %+d m   Z: %+d m" % [int(roundf(pos.x)), int(roundf(pos.z))]

	if _streamer != null and is_instance_valid(_streamer):
		_current_cell = _streamer.get_current_cell()
		_active_cell_count = _streamer.get_active_cell_count()
		if cell_label != null:
			cell_label.text = "Cell [%d, %d]  |  %d loaded" % [
				_current_cell.x, _current_cell.y, _active_cell_count
			]
	elif cell_label != null:
		cell_label.text = "Static Arena  |  [F8] Grassland"

	if grid_canvas != null:
		grid_canvas.queue_redraw()


## Binds the tracked player node for live coordinate and compass bearing readouts.
func bind_player(player_node: Node3D) -> void:
	_player = player_node


## Binds the active `MapDefinition` and optional `WorldStreamer` for cell radar display.
func bind_world(map_def: MapDefinition, streamer: WorldStreamer) -> void:
	_map_def = map_def
	_streamer = streamer
	if map_name_label != null and _map_def != null:
		map_name_label.text = _map_def.display_name
	if _streamer != null:
		_current_cell = _streamer.get_current_cell()
		_active_cell_count = _streamer.get_active_cell_count()
	else:
		_current_cell = Vector2i.ZERO
		_active_cell_count = 0
	if grid_canvas != null:
		grid_canvas.queue_redraw()


func _compute_heading_degrees(node: Node3D) -> float:
	var forward: Vector3 = -node.global_transform.basis.z
	var angle_rad: float = atan2(forward.x, -forward.z)
	var deg: float = rad_to_deg(angle_rad)
	return fposmod(deg, 360.0)


func _degrees_to_cardinal(heading_deg: float) -> String:
	var idx: int = int(floor((heading_deg + 22.5) / 45.0)) % 8
	return CARDINALS[idx]


func _on_map_changed(_map_id: String, display_name: String) -> void:
	if map_name_label != null:
		map_name_label.text = display_name


func _on_cell_count_changed(_coords: Vector2i, active_count: int) -> void:
	_active_cell_count = active_count


func _on_player_cell_changed(coords: Vector2i, active_count: int) -> void:
	_current_cell = coords
	_active_cell_count = active_count


func _on_safe_zone_updated(
	_phase: int, _is_shrinking: bool, _timer_sec: float,
	cur_center: Vector2, cur_radius: float,
	next_center: Vector2, next_radius: float, is_active: bool
) -> void:
	_zone_active = is_active
	_zone_center = cur_center
	_zone_radius = cur_radius
	_next_zone_center = next_center
	_next_zone_radius = next_radius


func _on_player_zone_status(is_outside: bool, _current_dps: float) -> void:
	_is_outside_zone = is_outside


func _on_bot_fired(world_pos: Vector3, team_id: int) -> void:
	if team_id == 0:
		return
	_hostile_pings.append({"pos": Vector2(world_pos.x, world_pos.z), "ttl": 2.4})
	if _hostile_pings.size() > 12:
		_hostile_pings.pop_front()


func _step_hostile_pings(delta: float) -> void:
	var i: int = _hostile_pings.size() - 1
	while i >= 0:
		var ttl: float = float(_hostile_pings[i]["ttl"]) - delta
		if ttl <= 0.0:
			_hostile_pings.remove_at(i)
		else:
			_hostile_pings[i]["ttl"] = ttl
		i -= 1


func _on_grid_canvas_draw() -> void:
	if grid_canvas == null:
		return
	var sz: Vector2 = grid_canvas.size
	var rect: Rect2 = Rect2(Vector2.ZERO, sz)
	grid_canvas.draw_rect(rect, Color(0.05, 0.08, 0.11, 0.92), true)

	if _map_def == null or not _map_def.is_streamed or _streamer == null:
		grid_canvas.draw_rect(rect, Color(0.35, 0.45, 0.58, 0.7), false, 1.0)
		_draw_player_marker(sz * 0.5)
		return

	var dim: int = _map_def.get_grid_dimension()
	var cell_px: Vector2 = sz / float(dim)

	# Draw loaded streamed cells.
	for coords: Vector2i in _streamer.get_loaded_cell_coords():
		var c_rect: Rect2 = Rect2(
			Vector2(float(coords.x) * cell_px.x, float(coords.y) * cell_px.y),
			cell_px
		)
		var fill: Color = (
			Color(0.88, 0.72, 0.24, 0.42)
			if coords == _current_cell
			else Color(0.22, 0.62, 0.36, 0.32)
		)
		grid_canvas.draw_rect(c_rect, fill, true)

	# Draw road crosshairs through map center and lake indicator.
	var half_px: Vector2 = sz * 0.5
	grid_canvas.draw_line(Vector2(half_px.x, 0.0), Vector2(half_px.x, sz.y), Color(0.58, 0.56, 0.52, 0.55), 1.5)
	grid_canvas.draw_line(Vector2(0.0, half_px.y), Vector2(sz.x, half_px.y), Color(0.58, 0.56, 0.52, 0.55), 1.5)

	var half_world: float = _map_def.get_half_world_size()
	var lake_uv: Vector2 = (_map_def.lake_center + Vector2(half_world, half_world)) / _map_def.world_size_m
	var lake_r_px: float = maxf(3.0, (_map_def.lake_radius / _map_def.world_size_m) * sz.x)
	grid_canvas.draw_circle(lake_uv * sz, lake_r_px, Color(0.18, 0.56, 0.78, 0.75))

	# Draw subtle 8x8 cell borders.
	for i: int in range(dim + 1):
		var x: float = float(i) * cell_px.x
		var y: float = float(i) * cell_px.y
		grid_canvas.draw_line(Vector2(x, 0.0), Vector2(x, sz.y), Color(0.28, 0.35, 0.44, 0.45), 1.0)
		grid_canvas.draw_line(Vector2(0.0, y), Vector2(sz.x, y), Color(0.28, 0.35, 0.44, 0.45), 1.0)

	# Draw live safe-zone circles and outside-zone guiding line.
	if _zone_active:
		_draw_safe_zone_overlay(sz, half_world)
	_draw_bot_markers(sz, half_world)

	# Draw live player dot and facing arrow in normalized world coordinates.
	if _player != null and is_instance_valid(_player):
		var p: Vector3 = _player.global_position
		var u: float = clampf((p.x + half_world) / _map_def.world_size_m, 0.0, 1.0)
		var v: float = clampf((p.z + half_world) / _map_def.world_size_m, 0.0, 1.0)
		var player_px: Vector2 = Vector2(u * sz.x, v * sz.y)
		if _zone_active and _is_outside_zone:
			var target_px: Vector2 = _world_to_canvas(_next_zone_center, sz, half_world)
			grid_canvas.draw_line(player_px, target_px, Color(1.0, 0.88, 0.25, 0.92), 1.6)
		_draw_player_marker(player_px)


func _draw_safe_zone_overlay(sz: Vector2, half_world: float) -> void:
	var scale_px: float = minf(sz.x, sz.y) / _map_def.world_size_m
	if _zone_radius > 1.0:
		var cur_px: Vector2 = _world_to_canvas(_zone_center, sz, half_world)
		grid_canvas.draw_arc(cur_px, _zone_radius * scale_px, 0.0, TAU, 48, Color(0.96, 0.98, 1.0, 0.92), 1.6)
	if _next_zone_radius > 1.0:
		var next_px: Vector2 = _world_to_canvas(_next_zone_center, sz, half_world)
		var r_px: float = _next_zone_radius * scale_px
		var segs: int = 16
		var step: float = TAU / float(segs)
		for i: int in range(segs):
			var a0: float = float(i) * step
			grid_canvas.draw_arc(next_px, r_px, a0, a0 + step * 0.55, 4, Color(0.28, 0.88, 1.0, 0.9), 1.4)


func _world_to_canvas(world_xz: Vector2, sz: Vector2, half_world: float) -> Vector2:
	var u: float = (world_xz.x + half_world) / _map_def.world_size_m
	var v: float = (world_xz.y + half_world) / _map_def.world_size_m
	return Vector2(u * sz.x, v * sz.y)


func _draw_bot_markers(sz: Vector2, half_world: float) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"tactical_bots"):
		if node is TacticalBot:
			var bot: TacticalBot = node as TacticalBot
			if bot.is_player_teammate and bot.is_alive():
				var p: Vector2 = _world_to_canvas(Vector2(bot.global_position.x, bot.global_position.z), sz, half_world)
				grid_canvas.draw_circle(p, 2.8, Color(0.22, 0.92, 1.0, 0.95))
	for ping: Dictionary in _hostile_pings:
		var ttl: float = float(ping["ttl"])
		var alpha: float = clampf(ttl / 2.4, 0.0, 1.0)
		var pt: Vector2 = _world_to_canvas(ping["pos"] as Vector2, sz, half_world)
		grid_canvas.draw_circle(pt, 2.2 + (1.0 - alpha) * 2.5, Color(1.0, 0.24, 0.22, alpha * 0.85))


func _draw_player_marker(center: Vector2) -> void:
	if _player != null and is_instance_valid(_player):
		var fwd: Vector3 = -_player.global_transform.basis.z
		var dir2: Vector2 = Vector2(fwd.x, fwd.z).normalized()
		grid_canvas.draw_line(center, center + dir2 * 9.0, Color(1.0, 0.92, 0.4, 1.0), 2.0)
	grid_canvas.draw_circle(center, 3.2, Color(1.0, 0.34, 0.28, 1.0))
