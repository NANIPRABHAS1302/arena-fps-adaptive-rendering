class_name MapDefinition
extends Resource
## Configurable map resource defining open-world dimensions, cell streaming grid,
## deterministic seed, biome palette, road/lake geometry, and prop density parameters.

@export var map_id: String = "map_01_grassland"
@export var display_name: String = "Map 01: Grassland"
@export var is_streamed: bool = true
@export_range(256.0, 8192.0, 64.0) var world_size_m: float = 2048.0
@export_range(128.0, 512.0, 64.0) var cell_size_m: float = 256.0
@export_range(1, 4, 1) var stream_radius_cells: int = 2
@export var world_seed: int = 1337
@export var default_environment_preset: String = "CLEAR"

@export_group("Biome & Terrain")
@export var grass_color: Color = Color(0.27, 0.46, 0.22, 1.0)
@export var hill_color: Color = Color(0.36, 0.44, 0.24, 1.0)
@export var road_color: Color = Color(0.28, 0.27, 0.25, 1.0)
@export var sand_color: Color = Color(0.64, 0.58, 0.42, 1.0)
@export var water_color: Color = Color(0.14, 0.42, 0.56, 0.82)
@export var has_water: bool = true
@export var is_water_frozen: bool = false
@export var terrain_amplitude: float = 1.0
@export var water_level: float = -1.2
@export var lake_center: Vector2 = Vector2(140.0, -140.0)
@export var lake_radius: float = 78.0
@export var road_half_width: float = 6.5

@export_group("Prop Palette & Density")
@export var foliage_color: Color = Color(0.16, 0.38, 0.17, 1.0)
@export var trunk_color: Color = Color(0.32, 0.22, 0.14, 1.0)
@export var rock_color: Color = Color(0.42, 0.43, 0.45, 1.0)
@export var wall_color: Color = Color(0.54, 0.52, 0.48, 1.0)
@export var cover_color: Color = Color(0.36, 0.39, 0.42, 1.0)
@export_range(0, 48, 1) var trees_per_cell: int = 20
@export_range(0, 32, 1) var boulders_per_cell: int = 12
@export_range(0, 4, 1) var outposts_per_cell: int = 1


## Returns the number of cells along each axis (e.g., `8` for `2048 m / 256 m`).
func get_grid_dimension() -> int:
	return maxi(1, int(roundf(world_size_m / maxf(1.0, cell_size_m))))


## Returns half of the total world width/length in meters.
func get_half_world_size() -> float:
	return world_size_m * 0.5


## Converts a world-space position into `(grid_x, grid_z)` cell coordinates.
func world_to_cell(world_pos: Vector3) -> Vector2i:
	var half: float = get_half_world_size()
	var gx: int = int(floor((world_pos.x + half) / cell_size_m))
	var gz: int = int(floor((world_pos.z + half) / cell_size_m))
	return Vector2i(gx, gz)


## Returns the world-space minimum `(x, 0, z)` corner for cell `coords`.
func cell_to_world_origin(coords: Vector2i) -> Vector3:
	var half: float = get_half_world_size()
	return Vector3(
		float(coords.x) * cell_size_m - half,
		0.0,
		float(coords.y) * cell_size_m - half
	)


## Returns true when `coords` lies inside the valid `[0, grid_dim - 1]` world grid.
func is_valid_cell(coords: Vector2i) -> bool:
	var dim: int = get_grid_dimension()
	return coords.x >= 0 and coords.x < dim and coords.y >= 0 and coords.y < dim


## Returns true if `(world_x, world_z)` lies on the primary N-S or E-W road corridors.
func is_on_road(world_x: float, world_z: float) -> bool:
	return absf(world_x) <= road_half_width or absf(world_z) <= road_half_width


## Returns true if `(world_x, world_z)` lies within the Grassland lake basin footprint.
func is_in_lake(world_x: float, world_z: float) -> bool:
	var d: float = Vector2(world_x, world_z).distance_to(lake_center)
	return d <= lake_radius + 8.0


## Deterministically samples seamless terrain height (meters) at `(world_x, world_z)`.
func sample_height(world_x: float, world_z: float) -> float:
	var phase_x: float = float(world_seed % 97) * 0.13
	var phase_z: float = float((world_seed * 3) % 89) * 0.17
	var h: float = 0.0
	h += sin(world_x * 0.0085 + phase_x) * cos(world_z * 0.0085 + phase_z) * 4.8 * terrain_amplitude
	h += sin((world_x + world_z) * 0.017 + phase_z) * 1.9 * terrain_amplitude
	h += cos((world_x * 0.031 - world_z * 0.027) + phase_x) * 0.75 * terrain_amplitude

	# Smoothly flatten primary N-S and E-W roads for clear sightlines and traversal.
	var road_dist: float = minf(absf(world_x), absf(world_z))
	var road_blend: float = smoothstep(road_half_width, road_half_width + 14.0, road_dist)
	h = lerpf(0.35, h, road_blend)

	# Carve the Grassland lake basin below `water_level`.
	var lake_dist: float = Vector2(world_x, world_z).distance_to(lake_center)
	if lake_dist < lake_radius + 26.0:
		var basin_factor: float = 1.0 - smoothstep(lake_radius * 0.45, lake_radius + 26.0, lake_dist)
		h = lerpf(h, water_level - 2.6, basin_factor)
	return h


## Samples biome vertex color at `(world_x, height, world_z)` for single-pass terrain shading.
func sample_surface_color(world_x: float, height: float, world_z: float) -> Color:
	if is_on_road(world_x, world_z):
		return road_color
	var lake_dist: float = Vector2(world_x, world_z).distance_to(lake_center)
	if height <= water_level + 0.65 or lake_dist < lake_radius + 6.0:
		return sand_color
	var elev_t: float = clampf((height - 0.5) / 6.0, 0.0, 1.0)
	return grass_color.lerp(hill_color, elev_t)


## Computes a deterministic 64-bit integer seed for a specific cell coordinate.
func get_cell_seed(coords: Vector2i) -> int:
	return absi(world_seed * 73856093 ^ coords.x * 19349663 ^ coords.y * 83492791)


## Factory creating the default 2x2 km streamed Map 01: Grassland definition.
static func create_grassland() -> MapDefinition:
	var def: MapDefinition = MapDefinition.new()
	def.map_id = "map_01_grassland"
	def.display_name = "Map 01: Grassland"
	def.is_streamed = true
	def.world_size_m = 2048.0
	def.cell_size_m = 256.0
	def.stream_radius_cells = 2
	def.world_seed = 1337
	def.default_environment_preset = "CLEAR"
	def.trees_per_cell = 20
	def.boulders_per_cell = 12
	def.outposts_per_cell = 1
	return def


## Factory creating metadata for the preserved static Map 06: Classic Arena.
static func create_classic_arena() -> MapDefinition:
	var def: MapDefinition = MapDefinition.new()
	def.map_id = "map_06_classic_arena"
	def.display_name = "Map 06: Classic Arena"
	def.is_streamed = false
	def.world_size_m = 64.0
	def.cell_size_m = 64.0
	def.stream_radius_cells = 0
	def.world_seed = 42
	def.default_environment_preset = "CLEAR"
	return def
