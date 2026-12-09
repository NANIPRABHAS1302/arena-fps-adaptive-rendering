class_name AttachmentData
extends Resource
## Configurable weapon attachment resource defining optic, barrel, and magazine
## modifiers for ADS zoom, spread, recoil control, and magazine capacity.

enum SlotType { OPTIC, BARREL, MAGAZINE }

@export var attachment_id: String = ""
@export var display_name: String = ""
@export var slot_type: SlotType = SlotType.OPTIC
@export_range(0.0, 5.0, 0.05) var weight_kg: float = 0.35
@export_range(0.25, 1.0, 0.05) var ads_fov_multiplier: float = 1.0
@export_range(0.4, 1.5, 0.05) var spread_multiplier: float = 1.0
@export_range(0.3, 1.5, 0.05) var vertical_recoil_multiplier: float = 1.0
@export_range(0.3, 1.5, 0.05) var horizontal_recoil_multiplier: float = 1.0
@export_range(0, 40, 1) var mag_capacity_bonus: int = 0


## Returns the readable slot category name (`Optic`, `Barrel`, or `Magazine`).
func get_slot_name() -> String:
	if slot_type == SlotType.BARREL:
		return "Barrel"
	if slot_type == SlotType.MAGAZINE:
		return "Magazine"
	return "Optic"


## Builds a standardized built-in AttachmentData preset by `preset_id`.
static func create_preset(preset_id: String) -> AttachmentData:
	var att: AttachmentData = AttachmentData.new()
	match preset_id:
		"optic_holo_2x":
			att.attachment_id = "optic_holo_2x"
			att.display_name = "2x Holo Optic"
			att.slot_type = SlotType.OPTIC
			att.weight_kg = 0.35
			att.ads_fov_multiplier = 0.65
			att.spread_multiplier = 0.85
		"optic_scout_3x":
			att.attachment_id = "optic_scout_3x"
			att.display_name = "3x Scout Scope"
			att.slot_type = SlotType.OPTIC
			att.weight_kg = 0.55
			att.ads_fov_multiplier = 0.45
			att.spread_multiplier = 0.72
		"barrel_compensator":
			att.attachment_id = "barrel_compensator"
			att.display_name = "Recoil Compensator"
			att.slot_type = SlotType.BARREL
			att.weight_kg = 0.30
			att.spread_multiplier = 0.82
			att.vertical_recoil_multiplier = 0.62
			att.horizontal_recoil_multiplier = 0.58
		"mag_extended":
			att.attachment_id = "mag_extended"
			att.display_name = "Extended Mag (+10)"
			att.slot_type = SlotType.MAGAZINE
			att.weight_kg = 0.40
			att.mag_capacity_bonus = 10
		_:
			att.attachment_id = "iron_sights"
			att.display_name = "Iron Sights"
			att.slot_type = SlotType.OPTIC
			att.weight_kg = 0.0
			att.ads_fov_multiplier = 0.82
	return att
