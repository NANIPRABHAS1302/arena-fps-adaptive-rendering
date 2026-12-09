class_name WeaponVFX
extends RefCounted
## Lightweight shared VFX spawner for hitscan impact markers and non-shadow-casting
## muzzle flashes that automatically free themselves after a short lifetime.

var _impact_mesh: BoxMesh = BoxMesh.new()
var _impact_world_mat: StandardMaterial3D = StandardMaterial3D.new()
var _impact_target_mat: StandardMaterial3D = StandardMaterial3D.new()
var _flash_mesh: BoxMesh = BoxMesh.new()
var _flash_mat: StandardMaterial3D = StandardMaterial3D.new()


## Builds shared unshaded meshes and materials once to avoid per-shot allocations.
func _init() -> void:
	_impact_mesh.size = Vector3(0.075, 0.075, 0.075)
	_impact_world_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_impact_world_mat.albedo_color = Color(1.0, 0.72, 0.25, 1.0)

	_impact_target_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_impact_target_mat.albedo_color = Color(1.0, 0.24, 0.16, 1.0)

	_flash_mesh.size = Vector3(0.09, 0.09, 0.09)
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.88, 0.45, 1.0)


## Spawns a brief unshaded impact marker at the hit point that auto-frees after `lifetime`.
func spawn_impact(
	tree: SceneTree,
	hit_pos: Vector3,
	hit_normal: Vector3,
	is_target: bool,
	lifetime: float
) -> void:
	if tree == null:
		return
	var marker: MeshInstance3D = MeshInstance3D.new()
	marker.mesh = _impact_mesh
	marker.material_override = _impact_target_mat if is_target else _impact_world_mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	host.add_child(marker)
	marker.global_position = hit_pos + hit_normal * 0.02
	tree.create_timer(lifetime).timeout.connect(marker.queue_free)


## Spawns a brief non-shadow-casting muzzle flash light and mesh that auto-frees.
func spawn_muzzle_flash(tree: SceneTree, muzzle_point: Marker3D, lifetime: float) -> void:
	if tree == null or muzzle_point == null:
		return
	var flash_root: Node3D = Node3D.new()
	flash_root.rotation.z = randf() * TAU

	var flash_quad: MeshInstance3D = MeshInstance3D.new()
	flash_quad.mesh = _flash_mesh
	flash_quad.material_override = _flash_mat
	flash_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash_root.add_child(flash_quad)

	var flash_light: OmniLight3D = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.76, 0.36, 1.0)
	flash_light.light_energy = 2.2
	flash_light.omni_range = 3.5
	flash_light.shadow_enabled = false
	flash_root.add_child(flash_light)

	muzzle_point.add_child(flash_root)
	tree.create_timer(lifetime).timeout.connect(flash_root.queue_free)
