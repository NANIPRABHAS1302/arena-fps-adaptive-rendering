class_name WeaponAudioSet
extends Resource
## Event-based weapon audio resource supporting randomized sound variations per event
## (fire, distant, suppressed, reload, empty, equip, unequip, impact, and melee).

@export var fire_sounds: Array[AudioStream] = []
@export var fire_distant_sounds: Array[AudioStream] = []
@export var fire_suppressed_sounds: Array[AudioStream] = []
@export var reload_sounds: Array[AudioStream] = []
@export var empty_sounds: Array[AudioStream] = []
@export var equip_sounds: Array[AudioStream] = []
@export var unequip_sounds: Array[AudioStream] = []
@export var impact_sounds: Array[AudioStream] = []
@export var melee_swing_sounds: Array[AudioStream] = []
@export var melee_hit_sounds: Array[AudioStream] = []


## Picks a deterministic or random `AudioStream` variant for `event_name` (or `null` if unset).
func pick_stream(event_name: String, rng: RandomNumberGenerator = null) -> AudioStream:
	var pool: Array[AudioStream] = _get_pool(event_name)
	if pool.is_empty():
		return null
	var idx: int = rng.randi_range(0, pool.size() - 1) if rng != null else randi_range(0, pool.size() - 1)
	return pool[idx]


func _get_pool(event_name: String) -> Array[AudioStream]:
	match event_name:
		"fire": return fire_sounds
		"fire_distant": return fire_distant_sounds
		"fire_suppressed": return fire_suppressed_sounds
		"reload": return reload_sounds
		"empty": return empty_sounds
		"equip": return equip_sounds
		"unequip": return unequip_sounds
		"impact": return impact_sounds
		"melee_swing": return melee_swing_sounds
		"melee_hit": return melee_hit_sounds
		_: return []
