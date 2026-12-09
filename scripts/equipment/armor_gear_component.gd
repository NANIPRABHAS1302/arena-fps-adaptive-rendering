class_name ArmorGearComponent
extends Node
## Manages tiered Ballistic Vest (Lv. I-III) and Tactical Helmet (Lv. I-III)
## durability, mitigation ratios, 3D torso/head mesh attachment, and FPS/TPS shadow sync.

signal gear_changed(vest_lvl: int, vest_dur: int, vest_max: int, helm_lvl: int, helm_dur: int, helm_max: int)

const VEST_DURABILITY: Array[int] = [0, 60, 100, 150]
const VEST_MITIGATION: Array[float] = [0.0, 0.35, 0.50, 0.65]
const HELMET_DURABILITY: Array[int] = [0, 40, 70, 100]
const HELMET_MITIGATION: Array[float] = [0.0, 0.30, 0.45, 0.60]

var _vest_level: int = 0
var _vest_durability: int = 0
var _helmet_level: int = 0
var _helmet_durability: int = 0

var _torso_anchor: Node3D = null
var _head_anchor: Node3D = null
var _vest_visual: Node3D = null
var _helmet_visual: Node3D = null
var _is_fps_mode: bool = true


## Resolves player body visual anchors and hooks EventBus view-mode shadow updates.
func _ready() -> void:
	var player: Node = get_parent()
	if player != null:
		_torso_anchor = player.get_node_or_null("BodyVisual/Torso") as Node3D
		_head_anchor = player.get_node_or_null("BodyVisual/Head") as Node3D
		var cam_rig: CameraRig = player.get_node_or_null("CameraRig") as CameraRig
		if cam_rig != null:
			_is_fps_mode = cam_rig.get_view_mode() == CameraRig.ViewMode.FPS
	if not EventBus.player_view_mode_changed.is_connected(_on_view_mode_changed):
		EventBus.player_view_mode_changed.connect(_on_view_mode_changed)
	_emit_state()


## Equips or repairs a Ballistic Vest of tier `level` (`1`..`3`); returns false if downgrade.
func equip_vest(level: int) -> bool:
	var tier: int = clampi(level, 1, 3)
	var max_dur: int = VEST_DURABILITY[tier]
	if tier < _vest_level and _vest_durability >= max_dur:
		return false
	if tier == _vest_level and _vest_durability >= max_dur:
		return false
	_vest_level = tier
	_vest_durability = max_dur
	_rebuild_vest_mesh()
	_emit_state()
	return true


## Equips or repairs a Tactical Helmet of tier `level` (`1`..`3`); returns false if downgrade.
func equip_helmet(level: int) -> bool:
	var tier: int = clampi(level, 1, 3)
	var max_dur: int = HELMET_DURABILITY[tier]
	if tier < _helmet_level and _helmet_durability >= max_dur:
		return false
	if tier == _helmet_level and _helmet_durability >= max_dur:
		return false
	_helmet_level = tier
	_helmet_durability = max_dur
	_rebuild_helmet_mesh()
	_emit_state()
	return true


## Mitigates `incoming_damage` using equipped Helmet (for head/explosive hits) and Vest.
func mitigate_damage(incoming_damage: int, is_head_or_explosive: bool = false) -> int:
	var remaining_dmg: int = maxi(0, incoming_damage)
	if remaining_dmg <= 0:
		return 0

	var changed: bool = false
	if is_head_or_explosive and _helmet_level > 0 and _helmet_durability > 0:
		var helm_res: Dictionary = DamagePipeline.resolve_tiered_mitigation(
			remaining_dmg, _helmet_durability, HELMET_MITIGATION[_helmet_level]
		)
		_helmet_durability = int(helm_res["remaining_armor"])
		remaining_dmg = int(helm_res["hp_damage"])
		changed = true
		if _helmet_durability <= 0:
			_helmet_level = 0
			_rebuild_helmet_mesh()

	if remaining_dmg > 0 and _vest_level > 0 and _vest_durability > 0:
		var vest_res: Dictionary = DamagePipeline.resolve_tiered_mitigation(
			remaining_dmg, _vest_durability, VEST_MITIGATION[_vest_level]
		)
		_vest_durability = int(vest_res["remaining_armor"])
		remaining_dmg = int(vest_res["hp_damage"])
		changed = true
		if _vest_durability <= 0:
			_vest_level = 0
			_rebuild_vest_mesh()

	if changed:
		_emit_state()
	return remaining_dmg


## Clears equipped vest and helmet tiers and removes 3D armor meshes (on respawn).
func reset_gear() -> void:
	_vest_level = 0
	_vest_durability = 0
	_helmet_level = 0
	_helmet_durability = 0
	_rebuild_vest_mesh()
	_rebuild_helmet_mesh()
	_emit_state()


## Returns current equipped Ballistic Vest level (`0`..`3`).
func get_vest_level() -> int:
	return _vest_level


## Returns current Ballistic Vest durability points.
func get_vest_durability() -> int:
	return _vest_durability


## Returns maximum durability for the equipped Ballistic Vest (`100` fallback when unequipped).
func get_vest_max_durability() -> int:
	return VEST_DURABILITY[_vest_level] if _vest_level > 0 else 100


## Returns current equipped Tactical Helmet level (`0`..`3`).
func get_helmet_level() -> int:
	return _helmet_level


## Returns current Tactical Helmet durability points.
func get_helmet_durability() -> int:
	return _helmet_durability


## Returns maximum durability for the equipped Tactical Helmet (`100` fallback when unequipped).
func get_helmet_max_durability() -> int:
	return HELMET_DURABILITY[_helmet_level] if _helmet_level > 0 else 100


func _rebuild_vest_mesh() -> void:
	if _vest_visual != null and is_instance_valid(_vest_visual):
		_vest_visual.queue_free()
	_vest_visual = null
	if _vest_level <= 0 or _torso_anchor == null:
		return
	_vest_visual = GearVisualBuilder.build_vest(_vest_level)
	_torso_anchor.add_child(_vest_visual)
	_apply_shadow_mode(_vest_visual)


func _rebuild_helmet_mesh() -> void:
	if _helmet_visual != null and is_instance_valid(_helmet_visual):
		_helmet_visual.queue_free()
	_helmet_visual = null
	if _helmet_level <= 0 or _head_anchor == null:
		return
	_helmet_visual = GearVisualBuilder.build_helmet(_helmet_level)
	_head_anchor.add_child(_helmet_visual)
	_apply_shadow_mode(_helmet_visual)


func _on_view_mode_changed(mode_name: String) -> void:
	_is_fps_mode = mode_name == "FPS"
	if _vest_visual != null:
		_apply_shadow_mode(_vest_visual)
	if _helmet_visual != null:
		_apply_shadow_mode(_helmet_visual)


func _apply_shadow_mode(root: Node) -> void:
	var mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if _is_fps_mode
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	)
	_set_shadow_recursive(root, mode)


func _set_shadow_recursive(node: Node, mode: GeometryInstance3D.ShadowCastingSetting) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = mode
	for child: Node in node.get_children():
		_set_shadow_recursive(child, mode)


func _emit_state() -> void:
	var v_max: int = get_vest_max_durability()
	var h_max: int = get_helmet_max_durability()
	gear_changed.emit(_vest_level, _vest_durability, v_max, _helmet_level, _helmet_durability, h_max)
	EventBus.emit_gear_tier(_vest_level, _vest_durability, v_max, _helmet_level, _helmet_durability, h_max)
	EventBus.emit_player_armor(_vest_durability, v_max)
