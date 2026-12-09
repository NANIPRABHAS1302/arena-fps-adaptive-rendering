class_name WorldStreamer
extends Node3D
## Streams 256x256 m `WorldCell` nodes around a tracked target using a Chebyshev
## radius with `+1` hysteresis unloading and per-frame build budgeting (1-2 cells/frame).

signal cell_loaded(cell_coords: Vector2i, active_cell_count: int)
signal cell_unloaded(cell_coords: Vector2i, active_cell_count: int)
signal player_cell_changed(cell_coords: Vector2i, active_cell_count: int)

@export var map_definition: MapDefinition
@export var target_path: NodePath
@export_range(1, 2, 1) var max_cell_builds_per_frame: int = 1

var _target: Node3D = null
var _loaded_cells: Dictionary = {}
var _pending_queue: Array[Vector2i] = []
var _current_cell: Vector2i = Vector2i(-999, -999)
var _cells_root: Node3D = null


## Initializes MapDefinition defaults, cell container, and initial target binding.
func _ready() -> void:
	if map_definition == null:
		map_definition = MapDefinition.create_grassland()
	_cells_root = Node3D.new()
	_cells_root.name = "StreamedCells"
	add_child(_cells_root)

	if not target_path.is_empty():
		var resolved: Node3D = get_node_or_null(target_path) as Node3D
		if resolved != null:
			set_target(resolved)


## Tracks target cell crossing, enforces hysteresis unloading, and budgets cell builds.
func _process(_delta: float) -> void:
	if map_definition == null:
		return
	if _target != null and is_instance_valid(_target):
		var next_cell: Vector2i = map_definition.world_to_cell(_target.global_position)
		if next_cell != _current_cell:
			_current_cell = next_cell
			_refresh_streaming_window(_current_cell)
			player_cell_changed.emit(_current_cell, _loaded_cells.size())
			EventBus.emit_player_cell_changed(_current_cell, _loaded_cells.size())

	_process_build_budget()


## Binds the tracked `Node3D` (typically `PlayerController`) and primes its starting cell.
func set_target(target: Node3D) -> void:
	_target = target
	if _target != null and is_instance_valid(_target):
		prime_around(_target.global_position)


## Synchronously builds the player's immediate cell (plus nearest neighbors) so spawn is solid.
func prime_around(world_pos: Vector3) -> void:
	if map_definition == null:
		map_definition = MapDefinition.create_grassland()
	var center: Vector2i = map_definition.world_to_cell(world_pos)
	_current_cell = center
	_refresh_streaming_window(center)

	# Build immediate quadrant cells synchronously so spawn crossroads are solid on frame 1.
	var immediate_count: int = mini(_pending_queue.size(), 4)
	var built: int = 0
	while built < immediate_count and not _pending_queue.is_empty():
		var coords: Vector2i = _pending_queue.pop_front()
		_spawn_cell(coords)
		built += 1

	player_cell_changed.emit(_current_cell, _loaded_cells.size())
	EventBus.emit_player_cell_changed(_current_cell, _loaded_cells.size())


## Samples deterministic ground height at `(world_x, world_z)` via active `MapDefinition`.
func sample_ground_height(world_x: float, world_z: float) -> float:
	if map_definition == null:
		return 0.0
	return map_definition.sample_height(world_x, world_z)


## Returns the active `MapDefinition` resource driving this streamer.
func get_map_definition() -> MapDefinition:
	return map_definition


## Returns the currently tracked `(grid_x, grid_z)` player cell coordinates.
func get_current_cell() -> Vector2i:
	return _current_cell


## Returns the total number of currently loaded `WorldCell` instances.
func get_active_cell_count() -> int:
	return _loaded_cells.size()


## Returns an array of all currently loaded `Vector2i` cell coordinates (for Minimap rendering).
func get_loaded_cell_coords() -> Array[Vector2i]:
	var coords_list: Array[Vector2i] = []
	for key: Variant in _loaded_cells.keys():
		if key is Vector2i:
			coords_list.append(key as Vector2i)
	return coords_list


## Collects enemy spawn `Marker3D` nodes from cells near the player (within 1 cell radius).
func get_nearby_spawn_markers() -> Array[Marker3D]:
	var markers: Array[Marker3D] = []
	for key: Variant in _loaded_cells.keys():
		if not (key is Vector2i):
			continue
		var coords: Vector2i = key as Vector2i
		if _chebyshev_distance(coords, _current_cell) > 1:
			continue
		var cell: WorldCell = _loaded_cells[coords] as WorldCell
		if cell != null and is_instance_valid(cell):
			for m: Marker3D in cell.get_spawn_markers():
				if is_instance_valid(m):
					markers.append(m)
	return markers


## Returns the summed estimated triangle count across all currently loaded `WorldCell`s.
func get_total_estimated_triangles() -> int:
	var total: int = 0
	for val: Variant in _loaded_cells.values():
		var cell: WorldCell = val as WorldCell
		if cell != null and is_instance_valid(cell):
			total += cell.get_estimated_triangles()
	return total


## Unloads all streamed cells and clears pending queues cleanly.
func clear_all_cells() -> void:
	_pending_queue.clear()
	for key: Variant in _loaded_cells.keys():
		var cell: WorldCell = _loaded_cells[key] as WorldCell
		if cell != null and is_instance_valid(cell):
			cell.queue_free()
	_loaded_cells.clear()


func _refresh_streaming_window(center: Vector2i) -> void:
	var load_r: int = map_definition.stream_radius_cells
	var unload_r: int = load_r + 1

	# Unload cells strictly outside the hysteresis radius (`stream_radius_cells + 1`).
	var to_unload: Array[Vector2i] = []
	for key: Variant in _loaded_cells.keys():
		var coords: Vector2i = key as Vector2i
		if _chebyshev_distance(coords, center) > unload_r:
			to_unload.append(coords)
	for coords: Vector2i in to_unload:
		var cell: WorldCell = _loaded_cells[coords] as WorldCell
		_loaded_cells.erase(coords)
		if cell != null and is_instance_valid(cell):
			cell.queue_free()
		cell_unloaded.emit(coords, _loaded_cells.size())
		EventBus.emit_world_cell_unloaded(coords, _loaded_cells.size())

	# Build a nearest-first queue of missing cells inside `stream_radius_cells`.
	var desired: Array[Vector2i] = []
	for dz: int in range(-load_r, load_r + 1):
		for dx: int in range(-load_r, load_r + 1):
			var c: Vector2i = Vector2i(center.x + dx, center.y + dz)
			if map_definition.is_valid_cell(c) and not _loaded_cells.has(c):
				desired.append(c)

	desired.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(center) < b.distance_squared_to(center)
	)
	_pending_queue = desired


func _process_build_budget() -> void:
	var built: int = 0
	var budget: int = maxi(1, max_cell_builds_per_frame)
	while built < budget and not _pending_queue.is_empty():
		var coords: Vector2i = _pending_queue.pop_front()
		if _loaded_cells.has(coords):
			continue
		if _chebyshev_distance(coords, _current_cell) > map_definition.stream_radius_cells:
			continue
		_spawn_cell(coords)
		built += 1


func _spawn_cell(coords: Vector2i) -> void:
	var cell: WorldCell = WorldCell.new()
	cell.build(coords, map_definition)
	_cells_root.add_child(cell)
	cell.schedule_nav_bake()
	_loaded_cells[coords] = cell
	cell_loaded.emit(coords, _loaded_cells.size())
	EventBus.emit_world_cell_loaded(coords, _loaded_cells.size())


func _chebyshev_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
