class_name TacticalBotSensors
extends RefCounted
## Stateless combat sensing, smoke obscuration checks, and elimination loot drops
## shared by `TacticalBot` instances to keep AI controller scripts lean and modular.

const LOOT_SCENE: PackedScene = preload("res://scenes/loot_pickup.tscn")
const DROP_LOOT: Array[String] = [
	"ammo_rifle", "first_aid", "medkit", "energy_drink", "cool_drink", "grenade_frag"
]


## Finds the nearest living hostile (`PlayerController` or enemy `TacticalBot`) within `sight_range`.
static func find_nearest_hostile(
	bot: TacticalBot,
	player: PlayerController,
	sight_range: float
) -> Node3D:
	var best: Node3D = null
	var best_d2: float = sight_range * sight_range
	var origin: Vector3 = bot.global_position
	if not bot.is_player_teammate and player != null and is_instance_valid(player) and not player.is_dead():
		var pd2: float = origin.distance_squared_to(player.global_position)
		if pd2 < best_d2:
			best_d2 = pd2
			best = player
	for node: Node in bot.get_tree().get_nodes_in_group(&"tactical_bots"):
		if not (node is TacticalBot) or node == bot:
			continue
		var other: TacticalBot = node as TacticalBot
		if other.is_alive() and other.team_id != bot.team_id:
			var bd2: float = origin.distance_squared_to(other.global_position)
			if bd2 < best_d2:
				best_d2 = bd2
				best = other
	return best


## Returns true if either `origin` or `target_pos` lies inside an active Smoke Grenade cloud.
static func is_obscured_by_smoke(tree: SceneTree, origin: Vector3, target_pos: Vector3) -> bool:
	for node: Node in tree.get_nodes_in_group(&"active_smoke_clouds"):
		if node is ThrowableEffect:
			var sm: ThrowableEffect = node as ThrowableEffect
			var r: float = sm.get_smoke_radius()
			if origin.distance_to(sm.global_position) <= r or target_pos.distance_to(sm.global_position) <= r:
				return true
	return false


## Spawns 1-2 lightweight `LootPickup` items at `world_pos` when a bot is eliminated.
static func spawn_elimination_loot(
	tree: SceneTree,
	world_pos: Vector3,
	rng: RandomNumberGenerator
) -> void:
	if LOOT_SCENE == null or tree == null:
		return
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	var count: int = rng.randi_range(1, 2)
	for i: int in range(count):
		var p: LootPickup = LOOT_SCENE.instantiate() as LootPickup
		if p == null:
			continue
		var preset: String = DROP_LOOT[rng.randi_range(0, DROP_LOOT.size() - 1)]
		p.preset_id = preset
		p.quantity = 30 if preset.begins_with("ammo_") else 1
		host.add_child(p)
		p.global_position = world_pos + Vector3(float(i) * 0.9 - 0.45, 0.45, 0.0)
