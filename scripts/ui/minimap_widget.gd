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


## Updates live world coordinates, cardinal compass bearing, cell status, and radar each frame.
func _process(_delta: float) -> void:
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

	# Draw live player dot and facing arrow in normalized world coordinates.
	if _player != null and is_instance_valid(_player):
		var p: Vector3 = _player.global_position
		var u: float = clampf((p.x + half_world) / _map_def.world_size_m, 0.0, 1.0)
		var v: float = clampf((p.z + half_world) / _map_def.world_size_m, 0.0, 1.0)
		_draw_player_marker(Vector2(u * sz.x, v * sz.y))


func _draw_player_marker(center: Vector2) -> void:
	if _player != null and is_instance_valid(_player):
		var fwd: Vector3 = -_player.global_transform.basis.z
		var dir2: Vector2 = Vector2(fwd.x, fwd.z).normalized()
		grid_canvas.draw_line(center, center + dir2 * 9.0, Color(1.0, 0.92, 0.4, 1.0), 2.0)
	grid_canvas.draw_circle(center, 3.2, Color(1.0, 0.34, 0.28, 1.0))
