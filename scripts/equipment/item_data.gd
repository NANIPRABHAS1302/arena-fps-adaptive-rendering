class_name ItemData
extends Resource
## Configurable item resource describing weapons, ammunition, and consumables
## for ARENA X equipment slots, backpack weight tracking, and world pickups.

enum Category { PRIMARY_WEAPON, SIDEARM, MELEE, AMMO, CONSUMABLE, ATTACHMENT, ARMOR }

@export var item_id: String = ""
@export var display_name: String = ""
@export var category: Category = Category.AMMO
@export_range(0.0, 25.0, 0.01) var unit_weight_kg: float = 0.5
@export var stackable: bool = false
@export_range(1, 500, 1) var max_stack: int = 1

@export_group("Weapon & Stat Payload")
@export var ammo_type_id: String = ""
@export var is_automatic: bool = false
@export var fire_interval: float = 0.25
@export var mag_size: int = 0
@export var damage: float = 20.0
@export var pellets: int = 1
@export var spread_degrees: float = 1.0
@export var max_range: float = 150.0
@export var reload_time: float = 1.4
@export var crosshair_kick: float = 10.0
@export var recoil_vertical_deg: float = 1.2
@export var recoil_horizontal_deg: float = 0.4
@export var viewmodel_scale: Vector3 = Vector3(0.11, 0.14, 0.62)
@export var viewmodel_color: Color = Color(0.2, 0.22, 0.26, 1.0)
@export var heal_amount: int = 0
@export var armor_amount: int = 0
@export var attachment_id: String = ""


## Returns true if this item represents a firearm or melee weapon.
func is_weapon() -> bool:
	return (
		category == Category.PRIMARY_WEAPON
		or category == Category.SIDEARM
		or category == Category.MELEE
	)


## Returns true if this weapon requires magazine ammunition to fire.
func uses_ammo() -> bool:
	return not ammo_type_id.is_empty() and mag_size > 0


## Returns a readable category label for UI tooltips and inventory panels.
func get_category_name() -> String:
	if category == Category.PRIMARY_WEAPON:
		return "Primary"
	if category == Category.SIDEARM:
		return "Sidearm"
	if category == Category.MELEE:
		return "Melee"
	if category == Category.CONSUMABLE:
		return "Consumable"
	if category == Category.ATTACHMENT:
		return "Attachment"
	if category == Category.ARMOR:
		return "Armor"
	return "Ammo"


## Builds a standardized built-in ItemData preset by `preset_id`.
static func create_preset(preset_id: String) -> ItemData:
	var item: ItemData = ItemData.new()
	match preset_id:
		"rifle":
			item.item_id = "rifle"
			item.display_name = "Assault Rifle"
			item.category = Category.PRIMARY_WEAPON
			item.unit_weight_kg = 3.4
			item.ammo_type_id = "ammo_rifle"
			item.is_automatic = true
			item.fire_interval = 0.1
			item.mag_size = 30
			item.damage = 20.0
			item.pellets = 1
			item.spread_degrees = 0.6
			item.reload_time = 1.4
			item.crosshair_kick = 10.0
			item.recoil_vertical_deg = 1.35
			item.recoil_horizontal_deg = 0.45
			item.viewmodel_scale = Vector3(0.11, 0.14, 0.62)
			item.viewmodel_color = Color(0.2, 0.22, 0.26, 1.0)
		"shotgun":
			item.item_id = "shotgun"
			item.display_name = "Shotgun"
			item.category = Category.PRIMARY_WEAPON
			item.unit_weight_kg = 3.8
			item.ammo_type_id = "ammo_shotgun"
			item.is_automatic = false
			item.fire_interval = 0.833
			item.mag_size = 8
			item.damage = 14.0
			item.pellets = 8
			item.spread_degrees = 4.5
			item.reload_time = 1.8
			item.crosshair_kick = 24.0
			item.recoil_vertical_deg = 4.0
			item.recoil_horizontal_deg = 1.2
			item.viewmodel_scale = Vector3(0.16, 0.17, 0.52)
			item.viewmodel_color = Color(0.32, 0.24, 0.18, 1.0)
		"pistol":
			item.item_id = "pistol"
			item.display_name = "Tactical Pistol"
			item.category = Category.SIDEARM
			item.unit_weight_kg = 1.1
			item.ammo_type_id = "ammo_pistol"
			item.is_automatic = false
			item.fire_interval = 0.24
			item.mag_size = 12
			item.damage = 24.0
			item.pellets = 1
			item.spread_degrees = 1.1
			item.reload_time = 1.1
			item.crosshair_kick = 12.0
			item.recoil_vertical_deg = 1.8
			item.recoil_horizontal_deg = 0.55
			item.viewmodel_scale = Vector3(0.08, 0.12, 0.34)
			item.viewmodel_color = Color(0.26, 0.29, 0.34, 1.0)
		"knife":
			item.item_id = "knife"
			item.display_name = "Combat Knife"
			item.category = Category.MELEE
			item.unit_weight_kg = 0.4
			item.ammo_type_id = ""
			item.is_automatic = false
			item.fire_interval = 0.42
			item.mag_size = 0
			item.damage = 45.0
			item.pellets = 1
			item.spread_degrees = 0.0
			item.max_range = 2.6
			item.reload_time = 0.0
			item.crosshair_kick = 14.0
			item.viewmodel_scale = Vector3(0.04, 0.08, 0.36)
			item.viewmodel_color = Color(0.72, 0.76, 0.82, 1.0)
		"ammo_shotgun":
			item.item_id = "ammo_shotgun"
			item.display_name = "12G Shells"
			item.category = Category.AMMO
			item.unit_weight_kg = 0.045
			item.stackable = true
			item.max_stack = 48
		"ammo_pistol":
			item.item_id = "ammo_pistol"
			item.display_name = "9mm Ammo"
			item.category = Category.AMMO
			item.unit_weight_kg = 0.012
			item.stackable = true
			item.max_stack = 96
		"medkit":
			item.item_id = "medkit"
			item.display_name = "Field Medkit"
			item.category = Category.CONSUMABLE
			item.unit_weight_kg = 0.8
			item.stackable = true
			item.max_stack = 5
			item.heal_amount = 35
		"optic_holo_2x", "optic_scout_3x", "barrel_compensator", "mag_extended":
			var att: AttachmentData = AttachmentData.create_preset(preset_id)
			item.item_id = att.attachment_id
			item.display_name = att.display_name
			item.category = Category.ATTACHMENT
			item.unit_weight_kg = att.weight_kg
			item.attachment_id = att.attachment_id
		"vest_tactical":
			item.item_id = "vest_tactical"
			item.display_name = "Tactical Vest (+50 Armor)"
			item.category = Category.ARMOR
			item.unit_weight_kg = 2.2
			item.armor_amount = 50
		_:
			item.item_id = "ammo_rifle"
			item.display_name = "5.56mm Ammo"
			item.category = Category.AMMO
			item.unit_weight_kg = 0.015
			item.stackable = true
			item.max_stack = 180
	return item
