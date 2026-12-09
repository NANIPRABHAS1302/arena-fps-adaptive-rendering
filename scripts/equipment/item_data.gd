class_name ItemData
extends Resource
## Configurable item resource describing weapons, ammunition, attachments, tiered
## armor gear, throwables, and recovery consumables for ARENA X.

enum Category { PRIMARY_WEAPON, SIDEARM, MELEE, AMMO, CONSUMABLE, ATTACHMENT, ARMOR, THROWABLE }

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
@export var use_time_sec: float = 1.0
@export var consumable_kind: String = ""
@export var throwable_kind: String = ""
@export var armor_amount: int = 0
@export var armor_slot: String = "vest"
@export var gear_tier: int = 1
@export var attachment_id: String = ""


## Returns true if this item represents a firearm or melee weapon.
func is_weapon() -> bool:
	return category == Category.PRIMARY_WEAPON or category == Category.SIDEARM or category == Category.MELEE


## Returns true if this weapon requires magazine ammunition to fire.
func uses_ammo() -> bool:
	return not ammo_type_id.is_empty() and mag_size > 0


## Returns a readable category label for UI tooltips and inventory panels.
func get_category_name() -> String:
	match category:
		Category.PRIMARY_WEAPON:
			return "Primary"
		Category.SIDEARM:
			return "Sidearm"
		Category.MELEE:
			return "Melee"
		Category.CONSUMABLE:
			return "Consumable"
		Category.ATTACHMENT:
			return "Attachment"
		Category.ARMOR:
			return "Armor"
		Category.THROWABLE:
			return "Throwable"
		_:
			return "Ammo"


## Builds a standardized built-in ItemData preset by `preset_id`.
static func create_preset(preset_id: String) -> ItemData:
	var item: ItemData = ItemData.new()
	match preset_id:
		"rifle":
			_fill_weapon(item, "rifle", "Assault Rifle", Category.PRIMARY_WEAPON, 3.4, "ammo_rifle", true, 0.1, 30, 20.0, 1, 0.6, 150.0, 1.4, 10.0, 1.35, 0.45, Vector3(0.11, 0.14, 0.62), Color(0.2, 0.22, 0.26))
		"shotgun":
			_fill_weapon(item, "shotgun", "Shotgun", Category.PRIMARY_WEAPON, 3.8, "ammo_shotgun", false, 0.833, 8, 14.0, 8, 4.5, 150.0, 1.8, 24.0, 4.0, 1.2, Vector3(0.16, 0.17, 0.52), Color(0.32, 0.24, 0.18))
		"pistol":
			_fill_weapon(item, "pistol", "Tactical Pistol", Category.SIDEARM, 1.1, "ammo_pistol", false, 0.24, 12, 24.0, 1, 1.1, 150.0, 1.1, 12.0, 1.8, 0.55, Vector3(0.08, 0.12, 0.34), Color(0.26, 0.29, 0.34))
		"knife":
			_fill_weapon(item, "knife", "Combat Knife", Category.MELEE, 0.4, "", false, 0.42, 0, 45.0, 1, 0.0, 2.6, 0.0, 14.0, 0.0, 0.0, Vector3(0.04, 0.08, 0.36), Color(0.72, 0.76, 0.82))
		"ammo_shotgun":
			_fill_stack(item, "ammo_shotgun", "12G Shells", Category.AMMO, 0.045, 48)
		"ammo_pistol":
			_fill_stack(item, "ammo_pistol", "9mm Ammo", Category.AMMO, 0.012, 96)
		"first_aid":
			_fill_consumable(item, "first_aid", "First-Aid Packet", 0.35, 6, 20, 1.0, "first_aid")
		"medkit":
			_fill_consumable(item, "medkit", "Field Medikit", 0.9, 4, 60, 2.0, "medikit")
		"energy_drink":
			_fill_consumable(item, "energy_drink", "Energy Drink", 0.35, 6, 15, 1.2, "energy_drink")
		"cool_drink":
			_fill_consumable(item, "cool_drink", "Cool Drink", 0.4, 6, 25, 1.2, "cool_drink")
		"grenade_frag":
			_fill_throwable(item, "grenade_frag", "Frag Grenade", 0.55, "frag")
		"grenade_smoke":
			_fill_throwable(item, "grenade_smoke", "Smoke Grenade", 0.5, "smoke")
		"grenade_flash":
			_fill_throwable(item, "grenade_flash", "Light Bomb", 0.45, "light_bomb")
		"grenade_molotov":
			_fill_throwable(item, "grenade_molotov", "Molotov Cocktail", 0.65, "molotov")
		"vest_lv1":
			_fill_armor(item, "vest_lv1", "Ballistic Vest Lv. I", 1.6, "vest", 1, 60)
		"vest_lv2", "vest_tactical":
			_fill_armor(item, "vest_lv2", "Ballistic Vest Lv. II", 2.2, "vest", 2, 100)
		"vest_lv3":
			_fill_armor(item, "vest_lv3", "Titan Vest Lv. III", 2.9, "vest", 3, 150)
		"helmet_lv1":
			_fill_armor(item, "helmet_lv1", "Recon Helmet Lv. I", 0.9, "helmet", 1, 40)
		"helmet_lv2":
			_fill_armor(item, "helmet_lv2", "Ballistic Helmet Lv. II", 1.3, "helmet", 2, 70)
		"helmet_lv3":
			_fill_armor(item, "helmet_lv3", "Juggernaut Helmet Lv. III", 1.8, "helmet", 3, 100)
		"optic_holo_2x", "optic_scout_3x", "barrel_compensator", "mag_extended":
			var att: AttachmentData = AttachmentData.create_preset(preset_id)
			item.item_id = att.attachment_id
			item.display_name = att.display_name
			item.category = Category.ATTACHMENT
			item.unit_weight_kg = att.weight_kg
			item.attachment_id = att.attachment_id
		_:
			_fill_stack(item, "ammo_rifle", "5.56mm Ammo", Category.AMMO, 0.015, 180)
	return item


static func _fill_weapon(
	item: ItemData, id: String, title: String, cat: Category, weight: float, ammo_id: String,
	auto: bool, interval: float, mag: int, dmg: float, pel: int, spread: float, max_r: float,
	rel_t: float, kick: float, rec_v: float, rec_h: float, vm_scale: Vector3, vm_col: Color
) -> void:
	item.item_id = id
	item.display_name = title
	item.category = cat
	item.unit_weight_kg = weight
	item.ammo_type_id = ammo_id
	item.is_automatic = auto
	item.fire_interval = interval
	item.mag_size = mag
	item.damage = dmg
	item.pellets = pel
	item.spread_degrees = spread
	item.max_range = max_r
	item.reload_time = rel_t
	item.crosshair_kick = kick
	item.recoil_vertical_deg = rec_v
	item.recoil_horizontal_deg = rec_h
	item.viewmodel_scale = vm_scale
	item.viewmodel_color = vm_col


static func _fill_stack(item: ItemData, id: String, title: String, cat: Category, weight: float, max_s: int) -> void:
	item.item_id = id
	item.display_name = title
	item.category = cat
	item.unit_weight_kg = weight
	item.stackable = true
	item.max_stack = max_s


static func _fill_consumable(
	item: ItemData, id: String, title: String, weight: float, max_s: int,
	heal: int, use_t: float, kind: String
) -> void:
	_fill_stack(item, id, title, Category.CONSUMABLE, weight, max_s)
	item.heal_amount = heal
	item.use_time_sec = use_t
	item.consumable_kind = kind


static func _fill_throwable(item: ItemData, id: String, title: String, weight: float, kind: String) -> void:
	_fill_stack(item, id, title, Category.THROWABLE, weight, 6)
	item.throwable_kind = kind


static func _fill_armor(
	item: ItemData, id: String, title: String, weight: float, slot: String, tier: int, dur: int
) -> void:
	item.item_id = id
	item.display_name = title
	item.category = Category.ARMOR
	item.unit_weight_kg = weight
	item.armor_slot = slot
	item.gear_tier = tier
	item.armor_amount = dur
