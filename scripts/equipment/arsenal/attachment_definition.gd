class_name AttachmentDefinition
extends Resource
## Data-driven weapon attachment resource covering primary/secondary optics,
## magazine upgrade tiers (L1-L3), stocks, grips, supports, barrel variants, and skins.

enum SlotKind {
	OPTIC,
	SECONDARY_SIGHT,
	MAGAZINE,
	STOCK,
	GRIP,
	SUPPORT,
	BARREL_APPEARANCE,
	UTILITY,
}

@export var attachment_id: String = ""
@export var display_name: String = ""
@export var slot_kind: SlotKind = SlotKind.OPTIC
@export_range(1, 3, 1) var tier_level: int = 1
@export_range(0.0, 4.0, 0.05) var weight_kg: float = 0.3
@export var mesh_scene_path: String = ""
@export var compatible_tags: PackedStringArray = PackedStringArray(["rifle"])

@export_group("Gameplay Modifiers")
@export_range(0.20, 1.0, 0.05) var ads_fov_multiplier: float = 1.0
@export_range(0.5, 1.4, 0.05) var accuracy_multiplier: float = 1.0
@export_range(0.5, 1.4, 0.05) var recoil_multiplier: float = 1.0
@export_range(0.5, 1.4, 0.05) var stability_multiplier: float = 1.0
@export_range(0, 30, 1) var magazine_capacity_bonus: int = 0
@export_range(-0.15, 0.15, 0.01) var mobility_delta: float = 0.0


## Returns true if this attachment is compatible with a weapon carrying `weapon_tags`.
func is_compatible_with(weapon_tags: PackedStringArray) -> bool:
	for tag: String in compatible_tags:
		if weapon_tags.has(tag):
			return true
	return false
