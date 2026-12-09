class_name DamagePipeline
extends RefCounted
## Unified combat damage pipeline handling hit-location multipliers (headshot 1.75x
## vs body 1.0x), armor damage mitigation (50% absorption), and EventBus dispatch.

const HEADSHOT_MULTIPLIER: float = 1.75
const BODY_MULTIPLIER: float = 1.0
const ARMOR_ABSORPTION_RATIO: float = 0.50
const RUSHER_HEAD_LOCAL_Y: float = 1.22
const DRONE_CRIT_LOCAL_Y: float = 1.06


## Determines whether a world-space `hit_position` struck an EnemyUnit's headshot/crit zone.
static func is_enemy_headshot(enemy: EnemyUnit, hit_position: Vector3) -> bool:
	if enemy == null:
		return false
	var local_y: float = hit_position.y - enemy.global_position.y
	if enemy.archetype == EnemyUnit.Archetype.DRONE:
		return local_y >= DRONE_CRIT_LOCAL_Y
	return local_y >= RUSHER_HEAD_LOCAL_Y


## Applies headshot (1.75x) or body (1.0x) multiplier to `base_damage`.
static func compute_weapon_damage(base_damage: float, is_headshot: bool) -> float:
	var mult: float = HEADSHOT_MULTIPLIER if is_headshot else BODY_MULTIPLIER
	return maxf(0.0, base_damage) * mult


## Resolves a raycast combat hit against an EnemyUnit or PracticeTarget, returning score & flags.
static func apply_weapon_hit(collider: Object, hit_position: Vector3, base_damage: float) -> Dictionary:
	if collider is EnemyUnit:
		var enemy: EnemyUnit = collider as EnemyUnit
		var is_hs: bool = is_enemy_headshot(enemy, hit_position)
		var final_dmg: float = compute_weapon_damage(base_damage, is_hs)
		var score: int = enemy.take_damage(final_dmg)
		dispatch_hit_damage(enemy.name, final_dmg, is_hs)
		return {"is_combat": true, "score": score, "is_headshot": is_hs}
	if collider is PracticeTarget:
		var score: int = (collider as PracticeTarget).apply_hit(base_damage, hit_position)
		return {"is_combat": true, "score": score, "is_headshot": false}
	if collider is TacticalBot:
		var bot: TacticalBot = collider as TacticalBot
		if bot.is_player_teammate:
			return {"is_combat": false, "score": 0, "is_headshot": false}
		var is_hs: bool = (hit_position.y - bot.global_position.y) >= 1.28
		var final_dmg: float = compute_weapon_damage(base_damage, is_hs)
		var score: int = bot.take_damage(final_dmg, "You", 0)
		dispatch_hit_damage(bot.callsign, final_dmg, is_hs)
		return {"is_combat": true, "score": score, "is_headshot": is_hs}
	if collider is RemotePlayer:
		var remote: RemotePlayer = collider as RemotePlayer
		if remote.is_ally:
			return {"is_combat": false, "score": 0, "is_headshot": false}
		var is_hs: bool = (hit_position.y - remote.global_position.y) >= 1.28
		var final_dmg: float = compute_weapon_damage(base_damage, is_hs)
		remote.take_damage(final_dmg, is_hs)
		dispatch_hit_damage(remote.callsign, final_dmg, is_hs)
		return {"is_combat": true, "score": 0, "is_headshot": is_hs}
	if collider is VehicleBase:
		var score: int = (collider as VehicleBase).take_damage(base_damage)
		return {"is_combat": true, "score": score, "is_headshot": false}
	return {"is_combat": false, "score": 0, "is_headshot": false}


## Splits `incoming_damage` across equipped armor (50% absorbed until depleted) and HP.
static func resolve_armor_mitigation(incoming_damage: int, current_armor: int) -> Dictionary:
	return resolve_tiered_mitigation(incoming_damage, current_armor, ARMOR_ABSORPTION_RATIO)


## Splits `incoming_damage` using a custom `mitigation_ratio` (`0.0`..`0.85`) and durability pool.
static func resolve_tiered_mitigation(
	incoming_damage: int,
	current_durability: int,
	mitigation_ratio: float
) -> Dictionary:
	var dmg: int = maxi(0, incoming_damage)
	var dur: int = maxi(0, current_durability)
	var ratio: float = clampf(mitigation_ratio, 0.0, 0.85)
	if dmg <= 0 or dur <= 0 or ratio <= 0.0:
		return {
			"hp_damage": dmg,
			"armor_damage": 0,
			"remaining_armor": dur,
		}
	var desired_absorb: int = maxi(1, int(ceil(float(dmg) * ratio)))
	var absorbed: int = mini(dur, desired_absorb)
	return {
		"hp_damage": dmg - absorbed,
		"armor_damage": absorbed,
		"remaining_armor": dur - absorbed,
	}


## Dispatches a unified combat damage notification through EventBus.
static func dispatch_hit_damage(target_name: String, final_damage: float, is_headshot: bool) -> void:
	EventBus.emit_damage_dealt(target_name, final_damage, is_headshot)
