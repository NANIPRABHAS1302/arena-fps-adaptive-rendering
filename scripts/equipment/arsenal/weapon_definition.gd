class_name WeaponDefinition
extends Resource
## Core data-driven weapon definition resource for ARENA X Starter Armoury and
## future weapon customization UI (strictly fictional game-balance parameters).

enum WeaponCategory {
	RIFLE,
	BATTLE_RIFLE,
	SNIPER,
	MARKSMAN,
	SMG,
	SHOTGUN,
	PISTOL,
	REVOLVER,
	LAUNCHER,
	ENERGY,
	MELEE_KNIFE,
	MELEE_MACHETE,
	MELEE_BAT,
	MELEE_PAN,
	MELEE_AXE,
	MELEE_SWORD,
}

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

@export var weapon_id: String = ""
@export var display_name: String = ""
@export var category: WeaponCategory = WeaponCategory.RIFLE
@export var rarity: Rarity = Rarity.COMMON
@export var range_class: String = "medium"
@export var is_automatic: bool = true

@export_group("Fictional Game Balance (100 HP Reference)")
@export var base_damage: float = 24.0
@export var pellets: int = 1
@export var fire_interval_sec: float = 0.10
@export var accuracy_rating: float = 0.82
@export var recoil_rating: float = 0.35
@export var stability_rating: float = 0.75
@export var reload_duration_sec: float = 1.6
@export var base_mag_capacity: int = 20
@export var weight_kg: float = 3.4
@export var mobility_multiplier: float = 0.96

@export_group("Compatibility & Sub-Resources")
@export var compatibility_tags: PackedStringArray = PackedStringArray(["rifle"])
@export var allowed_slots: Array[AttachmentDefinition.SlotKind] = []
@export var ammo_definition: AmmoDefinition
@export var audio_set: WeaponAudioSet
@export var visual_set: WeaponVisualSet


## Computes projected weapon stats when previewing an `AttachmentDefinition` in customization UI.
func preview_with_attachment(att: AttachmentDefinition) -> Dictionary:
	var compatible: bool = att != null and att.is_compatible_with(compatibility_tags) and allowed_slots.has(att.slot_kind)
	if not compatible:
		return {
			"compatible": false,
			"mag_capacity": base_mag_capacity,
			"weight_kg": weight_kg,
			"accuracy": accuracy_rating,
			"recoil": recoil_rating,
		}
	return {
		"compatible": true,
		"mag_capacity": base_mag_capacity + att.magazine_capacity_bonus,
		"weight_kg": weight_kg + att.weight_kg,
		"accuracy": clampf(accuracy_rating * att.accuracy_multiplier, 0.1, 1.0),
		"recoil": clampf(recoil_rating * att.recoil_multiplier, 0.05, 1.5),
		"mobility": clampf(mobility_multiplier + att.mobility_delta, 0.65, 1.15),
	}


## Returns estimated sustained DPS (`base_damage * pellets / fire_interval_sec`).
func get_theoretical_dps() -> float:
	return (base_damage * float(maxi(1, pellets))) / maxf(0.05, fire_interval_sec)
