class_name ArenaNavBaker
extends NavigationRegion3D
## Automatically bakes the arena NavigationMesh on startup once CSG colliders exist
## so ground enemies navigate cleanly around cover immediately on F5.


## Defers initial navmesh baking until CSG geometry and static colliders are built.
func _ready() -> void:
	call_deferred(&"_bake_initial_navmesh")


func _bake_initial_navmesh() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if navigation_mesh != null:
		bake_navigation_mesh(false)
