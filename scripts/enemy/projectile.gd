class_name EnemyProjectile
extends Area3D
## Lightweight non-shadow-casting energy bolt fired by Ranged Drone enemies.

@export var max_lifetime: float = 4.0

var _direction: Vector3 = Vector3.FORWARD
var _speed: float = 22.0
var _damage: int = 10
var _shooter: Node = null
var _shooter_team: int = -1
var _shooter_name: String = "Drone"
var _age: float = 0.0


## Registers the projectile in the cleanup group and connects collision handling.
func _ready() -> void:
	add_to_group(&"enemy_projectiles")
	body_entered.connect(_on_body_entered)


## Initializes travel direction, speed, damage, and owning shooter reference.
func launch(
	direction: Vector3,
	projectile_speed: float,
	projectile_damage: int,
	shooter: Node,
	shooter_team: int = -1,
	shooter_name: String = "Drone"
) -> void:
	_direction = direction.normalized()
	_speed = projectile_speed
	_damage = projectile_damage
	_shooter = shooter
	_shooter_team = shooter_team
	_shooter_name = shooter_name
	if _direction.length_squared() > 0.001:
		var up_axis: Vector3 = Vector3.RIGHT if absf(_direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
		look_at(global_position + _direction, up_axis)


## Advances the projectile along its trajectory and frees it after `max_lifetime`.
func _physics_process(delta: float) -> void:
	global_position += _direction * _speed * delta
	_age += delta
	if _age >= max_lifetime:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body == _shooter or body is EnemyUnit:
		return
	if body is PlayerController:
		if _shooter_team == 0:
			return
		var player: PlayerController = body as PlayerController
		player.take_damage(_damage)
	elif body is TacticalBot:
		var bot: TacticalBot = body as TacticalBot
		if _shooter_team >= 0 and bot.team_id == _shooter_team:
			return
		bot.take_damage(float(_damage), _shooter_name, _shooter_team)
	elif body is VehicleBase:
		(body as VehicleBase).take_damage(float(_damage))
	queue_free()
