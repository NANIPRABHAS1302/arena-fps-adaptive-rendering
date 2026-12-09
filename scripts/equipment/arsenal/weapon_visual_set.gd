class_name WeaponVisualSet
extends Resource
## Cosmetic visual configuration for a weapon: 3D model scene path, cosmetic skin
## finish (non-pay-to-win), material override, and attachment socket node paths.

enum SkinFinish {
	DEFAULT_BLACK,
	CARBON_FINISH,
	METALLIC_SILVER,
	MILITARY_GREEN,
	DESERT_CAMO,
	WINTER_CAMO,
	FOREST_CAMO,
	RUSTED_FINISH,
	GOLD_REWARD,
	SPECIAL_EVENT,
}

@export var model_scene_path: String = ""
@export var skin_finish: SkinFinish = SkinFinish.DEFAULT_BLACK
@export var custom_material: Material
@export var socket_optic: NodePath = NodePath("SocketOptic")
@export var socket_secondary_sight: NodePath = NodePath("SocketSecondarySight")
@export var socket_magazine: NodePath = NodePath("SocketMagazine")
@export var socket_stock: NodePath = NodePath("SocketStock")
@export var socket_grip: NodePath = NodePath("SocketGrip")
@export var socket_support: NodePath = NodePath("SocketSupport")
@export var socket_muzzle: NodePath = NodePath("SocketMuzzle")


## Returns the cosmetic PBR albedo tint corresponding to `skin_finish`.
func get_skin_color() -> Color:
	match skin_finish:
		SkinFinish.CARBON_FINISH: return Color(0.14, 0.15, 0.18)
		SkinFinish.METALLIC_SILVER: return Color(0.74, 0.77, 0.82)
		SkinFinish.MILITARY_GREEN: return Color(0.24, 0.34, 0.22)
		SkinFinish.DESERT_CAMO: return Color(0.72, 0.60, 0.40)
		SkinFinish.WINTER_CAMO: return Color(0.84, 0.88, 0.92)
		SkinFinish.FOREST_CAMO: return Color(0.18, 0.30, 0.16)
		SkinFinish.RUSTED_FINISH: return Color(0.48, 0.28, 0.18)
		SkinFinish.GOLD_REWARD: return Color(0.92, 0.72, 0.22)
		SkinFinish.SPECIAL_EVENT: return Color(0.56, 0.24, 0.86)
		_: return Color(0.18, 0.20, 0.24)
