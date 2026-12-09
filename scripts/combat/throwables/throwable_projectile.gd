class_name ThrowableProjectile
extends RigidBody3D
## Physics arc throwable projectile that bounces off world geometry on a timed fuse
## (Frag, Smoke, Light Bomb) or shatters immediately on ground impact (Molotov).

const FUSE_TIMES: Dictionary = {
	"frag": 2.2,
	"smoke": 1.5,
	"light_bomb": 1.3,
	"molotov": 5.0,
}

var _kind: String = "frag"
var _item_id: String = "grenade_frag"
var _fuse_timer: float = 2.2
var _owner_player: PlayerController = null
var _detonated: bool = false
var _armed_impact_delay: float = 0.08


## Configures throwable type, mounts custom 3D mesh, and applies launch impulse.
func launch(
	item_id: String,
	kind: String,
	direction: Vector3,
	throw_speed: float,
	owner_player: PlayerController
) -> void:
	_item_id = item_id
	_kind = kind
	_owner_player = owner_player
	_fuse_timer = float(FUSE_TIMES.get(kind, 2.0))
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	var visual: Node3D = GearVisualBuilder.build_visual(_item_id)
	if visual != null:
		add_child(visual)

	var launch_vec: Vector3 = (direction.normalized() + Vector3(0.0, 0.22, 0.0)).normalized()
	linear_velocity = launch_vec * throw_speed
	angular_velocity = Vector3(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0), randf_range(-6.0, 6.0))


## Counts down fuse timers and triggers detonation when expired.
func _process(delta: float) -> void:
	if _detonated:
		return
	_armed_impact_delay = maxf(0.0, _armed_impact_delay - delta)
	_fuse_timer -= delta
	if _fuse_timer <= 0.0:
		_detonate()


func _on_body_entered(body: Node) -> void:
	if _detonated or _armed_impact_delay > 0.0 or body == _owner_player:
		return
	if _kind == "molotov":
		_detonate()


func _detonate() -> void:
	if _detonated:
		return
	_detonated = true
	ThrowableEffect.spawn_effect(get_tree(), _kind, global_position, _owner_player)
	queue_free()
