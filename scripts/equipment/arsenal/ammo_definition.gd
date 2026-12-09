class_name AmmoDefinition
extends Resource
## Reusable fictional ammunition family resource for ARENA X weapon storage,
## magazine reloads, stack limits, and equipment weight rules.

enum AmmoFamily {
	LIGHT,
	STANDARD,
	PRECISION,
	HEAVY,
	SHELL,
	LAUNCHER_CHARGE,
	ENERGY_CELL,
}

@export var ammo_id: String = "ammo_standard"
@export var display_name: String = "Standard Ammo"
@export var family: AmmoFamily = AmmoFamily.STANDARD
@export_range(0.005, 2.0, 0.005) var unit_weight_kg: float = 0.015
@export_range(1, 500, 1) var max_stack_size: int = 180
@export var pickup_default_quantity: int = 30


## Builds a standardized fictional AmmoDefinition preset by `ammo_family`.
static func create_family(ammo_family: AmmoFamily) -> AmmoDefinition:
	var def: AmmoDefinition = AmmoDefinition.new()
	def.family = ammo_family
	match ammo_family:
		AmmoFamily.LIGHT:
			def.ammo_id = "ammo_light"
			def.display_name = "Light Ammo"
			def.unit_weight_kg = 0.012
			def.max_stack_size = 180
			def.pickup_default_quantity = 30
		AmmoFamily.PRECISION:
			def.ammo_id = "ammo_precision"
			def.display_name = "Precision Ammo"
			def.unit_weight_kg = 0.024
			def.max_stack_size = 60
			def.pickup_default_quantity = 15
		AmmoFamily.HEAVY:
			def.ammo_id = "ammo_heavy"
			def.display_name = "Heavy Ammo"
			def.unit_weight_kg = 0.032
			def.max_stack_size = 90
			def.pickup_default_quantity = 25
		AmmoFamily.SHELL:
			def.ammo_id = "ammo_shell"
			def.display_name = "Shell Ammo"
			def.unit_weight_kg = 0.045
			def.max_stack_size = 48
			def.pickup_default_quantity = 12
		AmmoFamily.LAUNCHER_CHARGE:
			def.ammo_id = "ammo_launcher"
			def.display_name = "Launcher Charge"
			def.unit_weight_kg = 1.2
			def.max_stack_size = 4
			def.pickup_default_quantity = 1
		AmmoFamily.ENERGY_CELL:
			def.ammo_id = "ammo_energy"
			def.display_name = "Energy Cell"
			def.unit_weight_kg = 0.08
			def.max_stack_size = 80
			def.pickup_default_quantity = 20
		_:
			def.ammo_id = "ammo_standard"
			def.display_name = "Standard Ammo"
			def.unit_weight_kg = 0.015
			def.max_stack_size = 180
			def.pickup_default_quantity = 30
	return def
