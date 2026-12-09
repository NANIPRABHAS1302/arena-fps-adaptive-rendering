class_name RecoilController
extends Node
## Manages cumulative per-shot vertical/horizontal weapon recoil with smooth spring
## recovery and computes dynamic cone spread from stance, speed, ADS, and attachments.

@export var spring_recovery_speed: float = 11.5
@export var max_vertical_climb_deg: float = 12.0
@export var max_horizontal_drift_deg: float = 4.5
@export var crouch_recoil_multiplier: float = 0.78
@export var ads_recoil_multiplier: float = 0.70
@export var crouch_spread_multiplier: float = 0.70
@export var ads_spread_multiplier: float = 0.42
@export var move_spread_factor: float = 0.22
@export var max_move_spread_deg: float = 2.6

var _pitch_offset_rad: float = 0.0
var _yaw_offset_rad: float = 0.0
var _recovery_multiplier: float = 1.0


## Adds vertical and horizontal recoil kick for a fired shot and returns updated offsets.
func apply_shot_recoil(
	base_vertical_deg: float,
	base_horizontal_deg: float,
	vert_multiplier: float,
	horiz_multiplier: float,
	is_ads: bool,
	is_crouching: bool
) -> Vector2:
	var stance_scale: float = crouch_recoil_multiplier if is_crouching else 1.0
	var ads_scale: float = ads_recoil_multiplier if is_ads else 1.0
	var combined_scale: float = stance_scale * ads_scale

	var pitch_kick_deg: float = base_vertical_deg * vert_multiplier * combined_scale
	var yaw_kick_deg: float = (
		randf_range(-base_horizontal_deg, base_horizontal_deg) * horiz_multiplier * combined_scale
	)

	var max_pitch_rad: float = deg_to_rad(max_vertical_climb_deg)
	var max_yaw_rad: float = deg_to_rad(max_horizontal_drift_deg)
	_pitch_offset_rad = clampf(_pitch_offset_rad + deg_to_rad(pitch_kick_deg), 0.0, max_pitch_rad)
	_yaw_offset_rad = clampf(_yaw_offset_rad + deg_to_rad(yaw_kick_deg), -max_yaw_rad, max_yaw_rad)
	return get_recoil_offsets()


## Smoothly decays cumulative recoil offsets toward zero each render frame.
func step_recovery(delta: float) -> Vector2:
	var blend: float = 1.0 - exp(-spring_recovery_speed * _recovery_multiplier * delta)
	_pitch_offset_rad = lerpf(_pitch_offset_rad, 0.0, blend)
	_yaw_offset_rad = lerpf(_yaw_offset_rad, 0.0, blend)
	if absf(_pitch_offset_rad) < 0.0002:
		_pitch_offset_rad = 0.0
	if absf(_yaw_offset_rad) < 0.0002:
		_yaw_offset_rad = 0.0
	return get_recoil_offsets()


## Sets a temporary recoil recovery multiplier (e.g., `1.45` from Cool Drink).
func set_recovery_multiplier(multiplier: float) -> void:
	_recovery_multiplier = clampf(multiplier, 0.5, 3.0)


## Computes dynamic cone spread (degrees) from weapon base, stance, speed, ADS, and mods.
func compute_dynamic_spread(
	base_spread_deg: float,
	is_crouching: bool,
	horizontal_speed: float,
	is_ads: bool,
	attachment_spread_mult: float
) -> float:
	if base_spread_deg <= 0.0:
		return 0.0
	var mult: float = maxf(0.1, attachment_spread_mult)
	if is_crouching:
		mult *= crouch_spread_multiplier
	if is_ads:
		mult *= ads_spread_multiplier
	var move_bloom: float = clampf(horizontal_speed * move_spread_factor, 0.0, max_move_spread_deg)
	if is_ads:
		move_bloom *= 0.45
	var recoil_bloom: float = rad_to_deg(_pitch_offset_rad) * 0.2
	return clampf(base_spread_deg * mult + move_bloom + recoil_bloom, 0.08, 12.0)


## Returns current cumulative recoil offsets as `Vector2(yaw_rad, pitch_rad)`.
func get_recoil_offsets() -> Vector2:
	return Vector2(_yaw_offset_rad, _pitch_offset_rad)


## Resets all cumulative vertical and horizontal recoil offsets immediately.
func reset() -> void:
	_pitch_offset_rad = 0.0
	_yaw_offset_rad = 0.0
