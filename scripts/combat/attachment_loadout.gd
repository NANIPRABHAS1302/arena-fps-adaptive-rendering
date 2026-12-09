class_name AttachmentLoadout
extends RefCounted
## Stores equipped AttachmentData slots (OPTIC, BARREL, MAGAZINE) per primary weapon
## and computes aggregated ADS FOV, spread, recoil, and magazine bonus modifiers.

var _slots: Dictionary = {}


## Clears all attached weapon modifications across all weapon slots.
func clear() -> void:
	_slots.clear()


## Attaches `att` onto `weapon_slot` (`0` or `1`); returns any replaced AttachmentData.
func equip(weapon_slot: int, att: AttachmentData) -> AttachmentData:
	if att == null or weapon_slot < 0 or weapon_slot > 1:
		return null
	if not _slots.has(weapon_slot):
		_slots[weapon_slot] = {}
	var weapon_map: Dictionary = _slots[weapon_slot]
	var previous: AttachmentData = weapon_map.get(att.slot_type, null) as AttachmentData
	weapon_map[att.slot_type] = att
	return previous


## Detaches the attachment in `slot_type` from `weapon_slot`; returns it or null.
func detach(weapon_slot: int, slot_type: AttachmentData.SlotType) -> AttachmentData:
	if not _slots.has(weapon_slot):
		return null
	var weapon_map: Dictionary = _slots[weapon_slot]
	if not weapon_map.has(slot_type):
		return null
	var removed: AttachmentData = weapon_map[slot_type] as AttachmentData
	weapon_map.erase(slot_type)
	return removed


## Returns the equipped AttachmentData array for `weapon_slot`.
func get_attached_list(weapon_slot: int) -> Array[AttachmentData]:
	var result: Array[AttachmentData] = []
	if not _slots.has(weapon_slot):
		return result
	var weapon_map: Dictionary = _slots[weapon_slot]
	for slot_key: int in [
		AttachmentData.SlotType.OPTIC,
		AttachmentData.SlotType.BARREL,
		AttachmentData.SlotType.MAGAZINE,
	]:
		if weapon_map.has(slot_key):
			result.append(weapon_map[slot_key] as AttachmentData)
	return result


## Aggregates ADS FOV, spread, recoil, and magazine bonus modifiers for `weapon_slot`.
func get_modifiers(weapon_slot: int) -> Dictionary:
	var ads_fov_mult: float = 0.82
	var spread_mult: float = 1.0
	var vert_mult: float = 1.0
	var horiz_mult: float = 1.0
	var mag_bonus: int = 0
	for att: AttachmentData in get_attached_list(weapon_slot):
		if att.slot_type == AttachmentData.SlotType.OPTIC:
			ads_fov_mult = att.ads_fov_multiplier
		spread_mult *= att.spread_multiplier
		vert_mult *= att.vertical_recoil_multiplier
		horiz_mult *= att.horizontal_recoil_multiplier
		mag_bonus += att.mag_capacity_bonus
	return {
		"ads_fov_multiplier": ads_fov_mult,
		"spread_multiplier": spread_mult,
		"vertical_recoil_multiplier": vert_mult,
		"horizontal_recoil_multiplier": horiz_mult,
		"mag_capacity_bonus": mag_bonus,
	}


## Returns a compact HUD badge string summarizing attachments on `weapon_slot`.
func get_summary_text(weapon_slot: int) -> String:
	var attached: Array[AttachmentData] = get_attached_list(weapon_slot)
	if attached.is_empty():
		return "Iron Sights"
	var names: PackedStringArray = PackedStringArray()
	for att: AttachmentData in attached:
		names.append(att.display_name)
	return " · ".join(names)


## Returns total weight (kg) of all attachments currently mounted on weapons.
func get_total_weight_kg() -> float:
	var total: float = 0.0
	for slot_key: Variant in _slots.keys():
		var weapon_map: Dictionary = _slots[slot_key]
		for att_val: Variant in weapon_map.values():
			var att: AttachmentData = att_val as AttachmentData
			if att != null:
				total += att.weight_kg
	return total
