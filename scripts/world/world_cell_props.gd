class_name WorldCellProps
extends RefCounted
## Deterministic prop, cover outpost, MultiMesh foliage/boulder, loot pickup, and
## enemy spawn marker builder used by `WorldCell` to stay lean and well under 150k tris.

const LOOT_PICKUP_SCENE: PackedScene = preload("res://scenes/loot_pickup.tscn")
const LOOT_PRESETS: Array[String] = [
	"ammo_rifle", "ammo_shotgun", "ammo_pistol",
	"first_aid", "medkit", "energy_drink", "cool_drink",
	"grenade_frag", "grenade_smoke", "grenade_flash", "grenade_molotov",
	"vest_lv1", "vest_lv2", "vest_lv3", "helmet_lv1", "helmet_lv2", "helmet_lv3",
	"optic_holo_2x", "barrel_compensator", "optic_scout_3x",
]

static var _trunk_mesh: CylinderMesh = null
static var _canopy_mesh: CylinderMesh = null
static var _boulder_mesh: SphereMesh = null
static var _wall_mat: StandardMaterial3D = null
static var _cover_mat: StandardMaterial3D = null
static var _cached_biome_id: String = ""


## Builds or updates shared low-poly meshes and materials to match `map_def`'s biome palette.
static func ensure_shared_assets(map_def: MapDefinition = null) -> void:
	var biome_id: String = map_def.map_id if map_def != null else "default"
	if _trunk_mesh != null and _cached_biome_id == biome_id:
		return
	_cached_biome_id = biome_id
	var trunk_mat: StandardMaterial3D = StandardMaterial3D.new()
	trunk_mat.albedo_color = map_def.trunk_color if map_def != null else Color(0.32, 0.22, 0.14, 1.0)
	trunk_mat.roughness = 0.92
	_trunk_mesh = CylinderMesh.new()
	_trunk_mesh.top_radius = 0.22
	_trunk_mesh.bottom_radius = 0.34
	_trunk_mesh.height = 3.2
	_trunk_mesh.radial_segments = 6
	_trunk_mesh.rings = 1
	_trunk_mesh.material = trunk_mat

	var canopy_mat: StandardMaterial3D = StandardMaterial3D.new()
	canopy_mat.albedo_color = map_def.foliage_color if map_def != null else Color(0.16, 0.38, 0.17, 1.0)
	canopy_mat.roughness = 0.88
	_canopy_mesh = CylinderMesh.new()
	_canopy_mesh.top_radius = 0.18
	_canopy_mesh.bottom_radius = 2.0
	_canopy_mesh.height = 4.6
	_canopy_mesh.radial_segments = 6
	_canopy_mesh.rings = 1
	_canopy_mesh.material = canopy_mat

	var rock_mat: StandardMaterial3D = StandardMaterial3D.new()
	rock_mat.albedo_color = map_def.rock_color if map_def != null else Color(0.42, 0.43, 0.45, 1.0)
	rock_mat.roughness = 0.94
	_boulder_mesh = SphereMesh.new()
	_boulder_mesh.radius = 1.25
	_boulder_mesh.height = 1.75
	_boulder_mesh.radial_segments = 6
	_boulder_mesh.rings = 3
	_boulder_mesh.material = rock_mat

	_wall_mat = StandardMaterial3D.new()
	_wall_mat.albedo_color = map_def.wall_color if map_def != null else Color(0.54, 0.52, 0.48, 1.0)
	_wall_mat.roughness = 0.86

	_cover_mat = StandardMaterial3D.new()
	_cover_mat.albedo_color = map_def.cover_color if map_def != null else Color(0.36, 0.39, 0.42, 1.0)
	_cover_mat.roughness = 0.78


## Populates tactical ruin/outpost cover structures, loot pickups, and enemy spawn markers.
static func populate_outposts(
	nav_parent: Node3D,
	props_parent: Node3D,
	cell_origin: Vector3,
	map_def: MapDefinition,
	rng: RandomNumberGenerator,
	out_spawn_markers: Array[Marker3D]
) -> int:
	ensure_shared_assets(map_def)
	var est_tris: int = 0
	var margin: float = 34.0
	var span: float = map_def.cell_size_m - margin * 2.0
	var count: int = maxi(1, map_def.outposts_per_cell)

	for idx: int in range(count):
		var local_x: float = margin + rng.randf() * span
		var local_z: float = margin + rng.randf() * span
		var wx: float = cell_origin.x + local_x
		var wz: float = cell_origin.z + local_z
		if map_def.is_on_road(wx, wz) or map_def.is_in_lake(wx, wz):
			local_x = margin + fmod(local_x + 56.0, span)
			wx = cell_origin.x + local_x
		var wy: float = map_def.sample_height(wx, wz)
		if wy < map_def.water_level + 0.35:
			continue

		var yaw: float = rng.randf() * TAU
		est_tris += _build_outpost_compound(nav_parent, Vector3(local_x, wy, local_z), yaw, idx)
		_spawn_outpost_loot(props_parent, Vector3(local_x, wy + 0.5, local_z), rng)
		_add_spawn_marker(props_parent, Vector3(local_x + 11.0, map_def.sample_height(wx + 11.0, wz) + 0.15, local_z), out_spawn_markers)
		_add_spawn_marker(props_parent, Vector3(local_x - 11.0, map_def.sample_height(wx - 11.0, wz) + 0.15, local_z), out_spawn_markers)

	return est_tris


## Populates MultiMeshInstance3D trees and boulders plus matching StaticBody3D colliders.
static func populate_foliage_and_rocks(
	nav_parent: Node3D,
	cell_origin: Vector3,
	map_def: MapDefinition,
	rng: RandomNumberGenerator
) -> int:
	ensure_shared_assets(map_def)
	var trunk_xforms: Array[Transform3D] = []
	var canopy_xforms: Array[Transform3D] = []
	var boulder_xforms: Array[Transform3D] = []
	var collider_body: StaticBody3D = StaticBody3D.new()
	collider_body.name = "PropColliders"
	collider_body.collision_layer = 1
	collider_body.collision_mask = 0
	nav_parent.add_child(collider_body)

	var trunk_shape: CylinderShape3D = CylinderShape3D.new()
	trunk_shape.radius = 0.38
	trunk_shape.height = 3.2
	var rock_shape: SphereShape3D = SphereShape3D.new()
	rock_shape.radius = 1.15

	for _i: int in range(map_def.trees_per_cell):
		var lx: float = rng.randf_range(10.0, map_def.cell_size_m - 10.0)
		var lz: float = rng.randf_range(10.0, map_def.cell_size_m - 10.0)
		var wx: float = cell_origin.x + lx
		var wz: float = cell_origin.z + lz
		if map_def.is_on_road(wx, wz) or map_def.is_in_lake(wx, wz):
			continue
		var wy: float = map_def.sample_height(wx, wz)
		if wy < map_def.water_level + 0.4:
			continue
		var s: float = rng.randf_range(0.85, 1.35)
		var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		trunk_xforms.append(Transform3D(basis, Vector3(lx, wy + 1.55 * s, lz)))
		canopy_xforms.append(Transform3D(basis, Vector3(lx, wy + 4.4 * s, lz)))
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = trunk_shape
		col.position = Vector3(lx, wy + 1.55, lz)
		collider_body.add_child(col)

	for _j: int in range(map_def.boulders_per_cell):
		var lx: float = rng.randf_range(10.0, map_def.cell_size_m - 10.0)
		var lz: float = rng.randf_range(10.0, map_def.cell_size_m - 10.0)
		var wx: float = cell_origin.x + lx
		var wz: float = cell_origin.z + lz
		if map_def.is_on_road(wx, wz):
			continue
		var wy: float = map_def.sample_height(wx, wz)
		if wy < map_def.water_level + 0.15:
			continue
		var s: float = rng.randf_range(0.7, 1.4)
		var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.78, s))
		boulder_xforms.append(Transform3D(basis, Vector3(lx, wy + 0.55 * s, lz)))
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = rock_shape
		col.scale = Vector3(s, s * 0.78, s)
		col.position = Vector3(lx, wy + 0.55 * s, lz)
		collider_body.add_child(col)

	_add_multimesh(nav_parent, "TreeTrunks", _trunk_mesh, trunk_xforms)
	_add_multimesh(nav_parent, "TreeCanopies", _canopy_mesh, canopy_xforms)
	_add_multimesh(nav_parent, "Boulders", _boulder_mesh, boulder_xforms)
	return trunk_xforms.size() * 48 + boulder_xforms.size() * 36


static func _build_outpost_compound(parent: Node3D, local_pos: Vector3, yaw: float, idx: int) -> int:
	var root: Node3D = Node3D.new()
	root.name = "Outpost_%d" % idx
	root.position = local_pos
	root.rotation.y = yaw
	parent.add_child(root)

	var specs: Array[Dictionary] = [
		{"size": Vector3(9.0, 3.2, 0.55), "pos": Vector3(0.0, 1.6, -4.5), "mat": _wall_mat},
		{"size": Vector3(0.55, 3.2, 7.2), "pos": Vector3(-4.5, 1.6, -0.9), "mat": _wall_mat},
		{"size": Vector3(0.55, 3.2, 7.2), "pos": Vector3(4.5, 1.6, -0.9), "mat": _wall_mat},
		{"size": Vector3(3.2, 1.25, 0.65), "pos": Vector3(-2.4, 0.62, 3.2), "mat": _cover_mat},
		{"size": Vector3(3.2, 1.25, 0.65), "pos": Vector3(2.4, 0.62, 3.2), "mat": _cover_mat},
	]
	for spec: Dictionary in specs:
		var body: StaticBody3D = StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = spec["pos"]
		var mesh_inst: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = spec["size"]
		box.material = spec["mat"]
		mesh_inst.mesh = box
		var col: CollisionShape3D = CollisionShape3D.new()
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = spec["size"]
		col.shape = shape
		body.add_child(mesh_inst)
		body.add_child(col)
		root.add_child(body)
	return specs.size() * 12


static func _spawn_outpost_loot(parent: Node3D, local_pos: Vector3, rng: RandomNumberGenerator) -> void:
	if LOOT_PICKUP_SCENE == null:
		return
	var preset_id: String = LOOT_PRESETS[rng.randi_range(0, LOOT_PRESETS.size() - 1)]
	var pickup: LootPickup = LOOT_PICKUP_SCENE.instantiate() as LootPickup
	if pickup == null:
		return
	pickup.preset_id = preset_id
	pickup.quantity = 30 if preset_id.begins_with("ammo_") else 1
	pickup.position = local_pos
	parent.add_child(pickup)


static func _add_spawn_marker(parent: Node3D, local_pos: Vector3, out_list: Array[Marker3D]) -> void:
	var marker: Marker3D = Marker3D.new()
	marker.position = local_pos
	parent.add_child(marker)
	out_list.append(marker)


static func _add_multimesh(parent: Node3D, node_name: String, mesh: Mesh, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	parent.add_child(mmi)
