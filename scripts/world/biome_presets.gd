class_name BiomePresets
extends RefCounted
## Factory registry for all 6 ARENA X maps / biomes built on the shared
## `MapDefinition` + `WorldStreamer` + `WorldCell` open-world pipeline.

const MAP_IDS: Array[String] = [
	"map_01_grassland",
	"map_02_desert",
	"map_03_tundra",
	"map_04_forest",
	"map_05_industrial",
	"map_06_classic_arena",
]

const MAP_LABELS: Array[String] = [
	"Map 01: Grassland",
	"Map 02: Arid Desert",
	"Map 03: Frost Tundra",
	"Map 04: Highland Forest",
	"Map 05: Industrial Zone",
	"Map 06: Classic Arena",
]


## Creates a configured `MapDefinition` for any of the 6 ARENA X `map_id` values.
static func create_by_id(map_id: String) -> MapDefinition:
	match map_id:
		"map_02_desert":
			return create_arid_desert()
		"map_03_tundra":
			return create_frost_tundra()
		"map_04_forest":
			return create_highland_forest()
		"map_05_industrial":
			return create_industrial_zone()
		"map_06_classic_arena":
			return MapDefinition.create_classic_arena()
		_:
			return MapDefinition.create_grassland()


## Returns the ordered list of all 6 ARENA X map IDs.
static func get_all_ids() -> Array[String]:
	return MAP_IDS


## Returns the ordered list of human-readable map display labels.
static func get_all_labels() -> Array[String]:
	return MAP_LABELS


## Map 02 — Arid Desert: rolling sand dunes, dry canyon basin, sandstone mesas, warm clear sky.
static func create_arid_desert() -> MapDefinition:
	var def: MapDefinition = MapDefinition.create_grassland()
	def.map_id = "map_02_desert"
	def.display_name = "Map 02: Arid Desert"
	def.world_seed = 2402
	def.default_environment_preset = "CLEAR"
	def.has_water = false
	def.is_water_frozen = false
	def.terrain_amplitude = 1.15
	def.grass_color = Color(0.76, 0.62, 0.39, 1.0)
	def.hill_color = Color(0.68, 0.46, 0.28, 1.0)
	def.road_color = Color(0.52, 0.44, 0.33, 1.0)
	def.sand_color = Color(0.82, 0.70, 0.48, 1.0)
	def.foliage_color = Color(0.32, 0.44, 0.22, 1.0)
	def.trunk_color = Color(0.46, 0.34, 0.22, 1.0)
	def.rock_color = Color(0.66, 0.44, 0.28, 1.0)
	def.wall_color = Color(0.72, 0.56, 0.38, 1.0)
	def.cover_color = Color(0.54, 0.42, 0.30, 1.0)
	def.trees_per_cell = 4
	def.boulders_per_cell = 16
	def.outposts_per_cell = 1
	return def


## Map 03 — Frost Tundra: alpine snow ridges, frozen drivable ice lake, glacier rocks & snow pines.
static func create_frost_tundra() -> MapDefinition:
	var def: MapDefinition = MapDefinition.create_grassland()
	def.map_id = "map_03_tundra"
	def.display_name = "Map 03: Frost Tundra"
	def.world_seed = 3603
	def.default_environment_preset = "FOG"
	def.has_water = true
	def.is_water_frozen = true
	def.terrain_amplitude = 1.25
	def.grass_color = Color(0.82, 0.87, 0.92, 1.0)
	def.hill_color = Color(0.70, 0.77, 0.85, 1.0)
	def.road_color = Color(0.44, 0.48, 0.54, 1.0)
	def.sand_color = Color(0.68, 0.78, 0.86, 1.0)
	def.water_color = Color(0.58, 0.86, 0.96, 0.92)
	def.foliage_color = Color(0.72, 0.82, 0.86, 1.0)
	def.trunk_color = Color(0.26, 0.22, 0.20, 1.0)
	def.rock_color = Color(0.52, 0.58, 0.65, 1.0)
	def.wall_color = Color(0.62, 0.68, 0.74, 1.0)
	def.cover_color = Color(0.36, 0.44, 0.52, 1.0)
	def.trees_per_cell = 16
	def.boulders_per_cell = 14
	def.outposts_per_cell = 1
	return def


## Map 04 — Highland Forest: steeper ridges, high conifer density, timber/stone outposts.
static func create_highland_forest() -> MapDefinition:
	var def: MapDefinition = MapDefinition.create_grassland()
	def.map_id = "map_04_forest"
	def.display_name = "Map 04: Highland Forest"
	def.world_seed = 4804
	def.default_environment_preset = "RAIN"
	def.has_water = true
	def.is_water_frozen = false
	def.terrain_amplitude = 1.45
	def.grass_color = Color(0.18, 0.34, 0.16, 1.0)
	def.hill_color = Color(0.24, 0.32, 0.18, 1.0)
	def.road_color = Color(0.32, 0.27, 0.22, 1.0)
	def.sand_color = Color(0.48, 0.44, 0.34, 1.0)
	def.foliage_color = Color(0.11, 0.28, 0.14, 1.0)
	def.trunk_color = Color(0.28, 0.18, 0.11, 1.0)
	def.rock_color = Color(0.36, 0.38, 0.40, 1.0)
	def.wall_color = Color(0.42, 0.34, 0.26, 1.0)
	def.cover_color = Color(0.30, 0.32, 0.34, 1.0)
	def.trees_per_cell = 26
	def.boulders_per_cell = 12
	def.outposts_per_cell = 2
	return def


## Map 05 — Industrial Zone: flat concrete/asphalt grid, high-density steel/bunker warehouses.
static func create_industrial_zone() -> MapDefinition:
	var def: MapDefinition = MapDefinition.create_grassland()
	def.map_id = "map_05_industrial"
	def.display_name = "Map 05: Industrial Zone"
	def.world_seed = 5905
	def.default_environment_preset = "CLEAR"
	def.has_water = false
	def.is_water_frozen = false
	def.terrain_amplitude = 0.22
	def.grass_color = Color(0.34, 0.36, 0.38, 1.0)
	def.hill_color = Color(0.28, 0.30, 0.33, 1.0)
	def.road_color = Color(0.18, 0.19, 0.21, 1.0)
	def.sand_color = Color(0.32, 0.33, 0.35, 1.0)
	def.rock_color = Color(0.38, 0.40, 0.43, 1.0)
	def.wall_color = Color(0.42, 0.46, 0.50, 1.0)
	def.cover_color = Color(0.68, 0.44, 0.18, 1.0)
	def.trees_per_cell = 0
	def.boulders_per_cell = 6
	def.outposts_per_cell = 3
	return def
