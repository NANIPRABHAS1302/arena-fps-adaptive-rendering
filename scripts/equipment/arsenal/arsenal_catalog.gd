class_name ArsenalCatalog
extends RefCounted
## Starter Armoury factory building reusable `WeaponDefinition` and `AttachmentDefinition`
## resources for all 16 ARENA X weapon categories and comparison queries.


## Builds the complete 16-entry Starter Armoury catalog as typed `WeaponDefinition` resources.
static func build_starter_armoury() -> Array[WeaponDefinition]:
	var std_ammo: AmmoDefinition = AmmoDefinition.create_family(AmmoDefinition.AmmoFamily.STANDARD)
	var light_ammo: AmmoDefinition = AmmoDefinition.create_family(AmmoDefinition.AmmoFamily.LIGHT)
	var prec_ammo: AmmoDefinition = AmmoDefinition.create_family(AmmoDefinition.AmmoFamily.PRECISION)
	var heavy_ammo: AmmoDefinition = AmmoDefinition.create_family(AmmoDefinition.AmmoFamily.HEAVY)
	var shell_ammo: AmmoDefinition = AmmoDefinition.create_family(AmmoDefinition.AmmoFamily.SHELL)
	var launch_ammo: AmmoDefinition = AmmoDefinition.create_family(AmmoDefinition.AmmoFamily.LAUNCHER_CHARGE)
	var energy_ammo: AmmoDefinition = AmmoDefinition.create_family(AmmoDefinition.AmmoFamily.ENERGY_CELL)

	var rifle_slots: Array[AttachmentDefinition.SlotKind] = [
		AttachmentDefinition.SlotKind.OPTIC, AttachmentDefinition.SlotKind.SECONDARY_SIGHT,
		AttachmentDefinition.SlotKind.MAGAZINE, AttachmentDefinition.SlotKind.STOCK, AttachmentDefinition.SlotKind.GRIP,
	]
	var side_slots: Array[AttachmentDefinition.SlotKind] = [
		AttachmentDefinition.SlotKind.OPTIC, AttachmentDefinition.SlotKind.MAGAZINE,
	]
	var melee_slots: Array[AttachmentDefinition.SlotKind] = []

	return [
		_make("ar_mk1", "Assault Rifle", WeaponDefinition.WeaponCategory.RIFLE, 24.0, 0.10, 30, 3.4, "medium", true, std_ammo, ["rifle"], rifle_slots),
		_make("br_vanguard", "Battle Rifle", WeaponDefinition.WeaponCategory.BATTLE_RIFLE, 32.0, 0.18, 20, 4.1, "medium", false, heavy_ammo, ["rifle", "heavy"], rifle_slots),
		_make("smg_vector", "Compact SMG", WeaponDefinition.WeaponCategory.SMG, 14.0, 0.07, 32, 2.3, "close", true, light_ammo, ["smg"], rifle_slots),
		_make("shotgun_pump", "Pump Shotgun", WeaponDefinition.WeaponCategory.SHOTGUN, 42.0, 0.83, 8, 3.8, "close", false, shell_ammo, ["shotgun"], side_slots),
		_make("dmr_marksman", "Marksman Rifle", WeaponDefinition.WeaponCategory.MARKSMAN, 38.0, 0.28, 15, 4.3, "long", false, prec_ammo, ["precision"], rifle_slots),
		_make("sniper_l96", "Precision Sniper", WeaponDefinition.WeaponCategory.SNIPER, 75.0, 1.25, 5, 5.4, "long", false, prec_ammo, ["precision", "sniper"], rifle_slots),
		_make("pistol_tac", "Tactical Pistol", WeaponDefinition.WeaponCategory.PISTOL, 20.0, 0.22, 12, 1.1, "close", false, light_ammo, ["sidearm"], side_slots),
		_make("revolver_six", "Classic Revolver", WeaponDefinition.WeaponCategory.REVOLVER, 30.0, 0.42, 6, 1.35, "close", false, heavy_ammo, ["sidearm"], side_slots),
		_make("launcher_pulse", "Arc Launcher", WeaponDefinition.WeaponCategory.LAUNCHER, 65.0, 1.85, 2, 6.2, "medium", false, launch_ammo, ["heavy"], side_slots),
		_make("energy_carbine", "Plasma Carbine", WeaponDefinition.WeaponCategory.ENERGY, 28.0, 0.14, 24, 3.2, "medium", true, energy_ammo, ["energy", "rifle"], rifle_slots),
		_make("melee_knife", "Combat Knife", WeaponDefinition.WeaponCategory.MELEE_KNIFE, 24.0, 0.36, 0, 0.4, "close", false, null, ["melee"], melee_slots),
		_make("melee_machete", "Field Machete", WeaponDefinition.WeaponCategory.MELEE_MACHETE, 28.0, 0.48, 0, 0.9, "close", false, null, ["melee"], melee_slots),
		_make("melee_bat", "Baseball Bat", WeaponDefinition.WeaponCategory.MELEE_BAT, 18.0, 0.52, 0, 1.2, "close", false, null, ["melee"], melee_slots),
		_make("melee_pan", "Cast Iron Pan", WeaponDefinition.WeaponCategory.MELEE_PAN, 16.0, 0.55, 0, 1.5, "close", false, null, ["melee"], melee_slots),
		_make("melee_axe", "Survival Axe", WeaponDefinition.WeaponCategory.MELEE_AXE, 30.0, 0.62, 0, 1.8, "close", false, null, ["melee"], melee_slots),
		_make("melee_sword", "Tactical Katana", WeaponDefinition.WeaponCategory.MELEE_SWORD, 35.0, 0.56, 0, 1.4, "close", false, null, ["melee"], melee_slots),
	]


## Compares two `WeaponDefinition` resources and returns delta DPS, weight, and mag capacity.
static func compare_weapons(a: WeaponDefinition, b: WeaponDefinition) -> Dictionary:
	if a == null or b == null:
		return {}
	return {
		"weapon_a": a.display_name,
		"weapon_b": b.display_name,
		"damage_delta": b.base_damage - a.base_damage,
		"dps_delta": b.get_theoretical_dps() - a.get_theoretical_dps(),
		"mag_delta": b.base_mag_capacity - a.base_mag_capacity,
		"weight_delta_kg": b.weight_kg - a.weight_kg,
	}


static func _make(
	id: String, title: String, cat: WeaponDefinition.WeaponCategory, dmg: float,
	interval: float, mag: int, w_kg: float, rng_cls: String, auto: bool,
	ammo: AmmoDefinition, tags: Array, slots: Array[AttachmentDefinition.SlotKind]
) -> WeaponDefinition:
	var w: WeaponDefinition = WeaponDefinition.new()
	w.weapon_id = id
	w.display_name = title
	w.category = cat
	w.base_damage = dmg
	w.fire_interval_sec = interval
	w.base_mag_capacity = mag
	w.weight_kg = w_kg
	w.range_class = rng_cls
	w.is_automatic = auto
	w.ammo_definition = ammo
	var packed_tags: PackedStringArray = PackedStringArray()
	for t: Variant in tags:
		packed_tags.append(str(t))
	w.compatibility_tags = packed_tags
	w.allowed_slots.assign(slots)
	w.audio_set = WeaponAudioSet.new()
	w.visual_set = WeaponVisualSet.new()
	return w
