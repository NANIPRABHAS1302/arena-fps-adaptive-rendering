class_name WorldCell
extends Node3D
## Represents one deterministically generated 256x256 m streamed open-world cell
## with seamless terrain mesh + collision, optional lake water plane, tactical cover,
## MultiMesh trees/boulders, loot pickups, spawn markers, and local NavigationRegion3D.

const TERRAIN_SUBDIVISIONS: int = 12

static var _terrain_material: StandardMaterial3D = null
static var _water_material: StandardMaterial3D = null
static var _water_biome_id: String = ""

var _cell_coords: Vector2i = Vector2i.ZERO
var _map_def: MapDefinition = null
var _nav_region: NavigationRegion3D = null
var _spawn_markers: Array[Marker3D] = []
var _estimated_triangles: int = 0


## Builds terrain, optional water plane, cover/props, loot, and local navmesh for `coords`.
func build(coords: Vector2i, map_def: MapDefinition) -> void:
	_cell_coords = coords
	_map_def = map_def
	_spawn_markers.clear()
	_estimated_triangles = 0

	var cell_origin: Vector3 = map_def.cell_to_world_origin(coords)
	name = "Cell_%d_%d" % [coords.x, coords.y]
	position = cell_origin

	_ensure_shared_materials(map_def)

	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "NavRegion"
	add_child(_nav_region)

	var props_root: Node3D = Node3D.new()
	props_root.name = "CellGameplay"
	add_child(props_root)

	_estimated_triangles += _build_terrain_mesh(cell_origin)
	_estimated_triangles += _build_water_plane_if_needed(cell_origin)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = map_def.get_cell_seed(coords)
	_estimated_triangles += WorldCellProps.populate_outposts(
		_nav_region, props_root, cell_origin, map_def, rng, _spawn_markers
	)
	_estimated_triangles += WorldCellProps.populate_foliage_and_rocks(
		_nav_region, cell_origin, map_def, rng
	)

	_setup_local_navmesh()


## Triggers asynchronous NavigationMesh baking once the cell is active in the scene tree.
func schedule_nav_bake() -> void:
	if _nav_region != null and is_inside_tree():
		_nav_region.call_deferred(&"bake_navigation_mesh", true)


## Returns the `(grid_x, grid_z)` coordinate of this streamed cell.
func get_cell_coords() -> Vector2i:
	return _cell_coords


## Returns the enemy spawn `Marker3D` nodes owned by this cell.
func get_spawn_markers() -> Array[Marker3D]:
	return _spawn_markers


## Returns the estimated triangle count contributed by this cell.
func get_estimated_triangles() -> int:
	return _estimated_triangles


func _build_terrain_mesh(cell_origin: Vector3) -> int:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step: float = _map_def.cell_size_m / float(TERRAIN_SUBDIVISIONS)
	var verts: Array[Vector3] = []
	var colors: Array[Color] = []
	var row_stride: int = TERRAIN_SUBDIVISIONS + 1

	for iz: int in range(row_stride):
		var lz: float = float(iz) * step
		var wz: float = cell_origin.z + lz
		for ix: int in range(row_stride):
			var lx: float = float(ix) * step
			var wx: float = cell_origin.x + lx
			var wy: float = _map_def.sample_height(wx, wz)
			verts.append(Vector3(lx, wy, lz))
			colors.append(_map_def.sample_surface_color(wx, wy, wz))

	for iz: int in range(TERRAIN_SUBDIVISIONS):
		for ix: int in range(TERRAIN_SUBDIVISIONS):
			var i00: int = iz * row_stride + ix
			var i10: int = i00 + 1
			var i01: int = i00 + row_stride
			var i11: int = i01 + 1

			st.set_color(colors[i00])
			st.add_vertex(verts[i00])
			st.set_color(colors[i10])
			st.add_vertex(verts[i10])
			st.set_color(colors[i11])
			st.add_vertex(verts[i11])

			st.set_color(colors[i00])
			st.add_vertex(verts[i00])
			st.set_color(colors[i11])
			st.add_vertex(verts[i11])
			st.set_color(colors[i01])
			st.add_vertex(verts[i01])

	st.generate_normals()
	var terrain_mesh: ArrayMesh = st.commit()
	terrain_mesh.surface_set_material(0, _terrain_material)

	var terrain_body: StaticBody3D = StaticBody3D.new()
	terrain_body.name = "TerrainBody"
	terrain_body.collision_layer = 1
	terrain_body.collision_mask = 0

	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.name = "TerrainMesh"
	mesh_inst.mesh = terrain_mesh
	terrain_body.add_child(mesh_inst)

	var col_shape: CollisionShape3D = CollisionShape3D.new()
	col_shape.shape = terrain_mesh.create_trimesh_shape()
	terrain_body.add_child(col_shape)

	_nav_region.add_child(terrain_body)
	return TERRAIN_SUBDIVISIONS * TERRAIN_SUBDIVISIONS * 2


func _build_water_plane_if_needed(cell_origin: Vector3) -> int:
	if not _map_def.has_water:
		return 0
	var cell_rect: Rect2 = Rect2(
		Vector2(cell_origin.x, cell_origin.z),
		Vector2(_map_def.cell_size_m, _map_def.cell_size_m)
	)
	var lake_box: Rect2 = Rect2(
		_map_def.lake_center - Vector2(_map_def.lake_radius, _map_def.lake_radius),
		Vector2(_map_def.lake_radius * 2.0, _map_def.lake_radius * 2.0)
	)
	if not cell_rect.intersects(lake_box):
		return 0

	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2(_map_def.cell_size_m, _map_def.cell_size_m)
	quad.material = _water_material

	var water_mesh: MeshInstance3D = MeshInstance3D.new()
	water_mesh.name = "FrozenIceSurface" if _map_def.is_water_frozen else "LakeWater"
	water_mesh.mesh = quad
	water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_mesh.position = Vector3(
		_map_def.cell_size_m * 0.5,
		_map_def.water_level,
		_map_def.cell_size_m * 0.5
	)
	add_child(water_mesh)

	if _map_def.is_water_frozen:
		var ice_body: StaticBody3D = StaticBody3D.new()
		ice_body.name = "IceCollider"
		ice_body.collision_layer = 1
		ice_body.collision_mask = 0
		ice_body.position = Vector3(_map_def.cell_size_m * 0.5, _map_def.water_level - 0.15, _map_def.cell_size_m * 0.5)
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(_map_def.cell_size_m, 0.3, _map_def.cell_size_m)
		col.shape = box
		ice_body.add_child(col)
		_nav_region.add_child(ice_body)
	return 2


func _setup_local_navmesh() -> void:
	var nav_mesh: NavigationMesh = NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav_mesh.cell_size = 0.65
	nav_mesh.cell_height = 0.35
	nav_mesh.agent_radius = 0.5
	nav_mesh.agent_height = 1.8
	nav_mesh.agent_max_climb = 0.6
	nav_mesh.agent_max_slope = 45.0
	nav_mesh.filter_baking_aabb = AABB(
		Vector3(0.0, -12.0, 0.0),
		Vector3(_map_def.cell_size_m, 44.0, _map_def.cell_size_m)
	)
	_nav_region.navigation_mesh = nav_mesh


static func _ensure_shared_materials(map_def: MapDefinition) -> void:
	if _terrain_material == null:
		_terrain_material = StandardMaterial3D.new()
		_terrain_material.vertex_color_use_as_albedo = true
		_terrain_material.roughness = 0.92
		_terrain_material.metallic = 0.0
	if _water_material == null or _water_biome_id != map_def.map_id:
		_water_biome_id = map_def.map_id
		_water_material = StandardMaterial3D.new()
		_water_material.albedo_color = map_def.water_color
		_water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_water_material.roughness = 0.08 if map_def.is_water_frozen else 0.14
		_water_material.metallic = 0.25 if map_def.is_water_frozen else 0.18
