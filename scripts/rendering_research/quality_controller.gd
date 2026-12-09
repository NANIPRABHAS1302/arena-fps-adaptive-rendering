class_name QualityController
extends Node
## Client-side adaptive quality controller skeleton supporting OFF (Fixed), RULE_BASED,
## and PID modes with asymmetric hysteresis deadband and anti-flicker cooldown timers.
## Strictly isolated from gameplay, physics, and multiplayer authority.

signal quality_updated(mode_name: String, render_scale: float, tier_name: String)

enum AdaptiveMode { OFF, RULE_BASED, PID }

const MODE_NAMES: Array[String] = ["OFF", "RULE_BASED", "PID"]

@export var adaptive_mode: AdaptiveMode = AdaptiveMode.OFF
@export var base_tier: QualityPresets.Tier = QualityPresets.Tier.MEDIUM
@export_range(30.0, 240.0, 1.0) var target_fps: float = 60.0
@export_range(0.60, 1.00, 0.05) var min_render_scale: float = QualityPresets.MIN_RENDER_SCALE
@export_range(0.60, 1.00, 0.05) var max_render_scale: float = QualityPresets.MAX_RENDER_SCALE
@export var downscale_deadband_ms: float = 1.2
@export var upscale_deadband_ms: float = 2.5
@export var cooldown_seconds: float = 1.25
@export var rule_step_down: float = 0.05
@export var rule_step_up: float = 0.03
@export var kp: float = 0.018
@export var ki: float = 0.004
@export var kd: float = 0.003

var _current_render_scale: float = 1.0
var _cooldown_timer: float = 0.0
var _integral_error: float = 0.0
var _previous_error: float = 0.0
var _switch_count: int = 0


## Initializes baseline render scale from `base_tier` without mutating viewport in M1.
func _ready() -> void:
	var preset: Dictionary = QualityPresets.get_preset(base_tier)
	_current_render_scale = QualityPresets.clamp_render_scale(preset["render_scale"])


## Switches between `OFF`, `RULE_BASED`, and `PID` adaptive rendering modes.
func set_mode(mode: AdaptiveMode) -> void:
	adaptive_mode = mode
	_integral_error = 0.0
	_previous_error = 0.0
	_cooldown_timer = 0.0
	if adaptive_mode == AdaptiveMode.OFF:
		var preset: Dictionary = QualityPresets.get_preset(base_tier)
		_current_render_scale = QualityPresets.clamp_render_scale(preset["render_scale"])
	_notify_quality_updated()


## Sets the baseline quality tier (`LOW`, `MEDIUM`, or `HIGH`) and resets fixed scale in `OFF`.
func set_base_tier(tier: QualityPresets.Tier) -> void:
	base_tier = tier
	if adaptive_mode == AdaptiveMode.OFF:
		var preset: Dictionary = QualityPresets.get_preset(base_tier)
		_current_render_scale = QualityPresets.clamp_render_scale(preset["render_scale"])
		_notify_quality_updated()


## Evaluates one controller step given rolling `avg_frame_ms` and returns target render scale.
func evaluate_step(avg_frame_ms: float, delta: float) -> float:
	if adaptive_mode == AdaptiveMode.OFF or avg_frame_ms <= 0.0 or delta <= 0.0:
		return _current_render_scale

	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
		return _current_render_scale

	var budget_ms: float = 1000.0 / maxf(1.0, target_fps)
	var error_ms: float = avg_frame_ms - budget_ms
	if error_ms > -upscale_deadband_ms and error_ms < downscale_deadband_ms:
		return _current_render_scale

	var next_scale: float = _current_render_scale
	if adaptive_mode == AdaptiveMode.RULE_BASED:
		next_scale = _compute_rule_based_scale(error_ms)
	else:
		next_scale = _compute_pid_scale(error_ms, delta)

	next_scale = clampf(next_scale, min_render_scale, max_render_scale)
	if absf(next_scale - _current_render_scale) >= 0.01:
		_current_render_scale = next_scale
		_switch_count += 1
		_cooldown_timer = cooldown_seconds
		_notify_quality_updated()

	return _current_render_scale


## Applies `scale` strictly to a client 3D Viewport while keeping 2D HUD CanvasLayers sharp.
func apply_render_scale(viewport: Viewport, scale: float) -> void:
	if viewport == null:
		return
	var clamped: float = clampf(scale, min_render_scale, max_render_scale)
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	viewport.scaling_3d_scale = clamped
	_current_render_scale = clamped


## Returns the uppercase name of the active adaptive mode (`OFF`, `RULE_BASED`, or `PID`).
func get_mode_name() -> String:
	return MODE_NAMES[adaptive_mode]


## Returns the currently active 3D render scale (`0.60`..`1.00`).
func get_current_render_scale() -> float:
	return _current_render_scale


## Returns the total number of quality switches triggered during the current benchmark run.
func get_switch_count() -> int:
	return _switch_count


## Resets controller integrator state, cooldown, and switch counter for a new benchmark run.
func reset_metrics() -> void:
	_integral_error = 0.0
	_previous_error = 0.0
	_cooldown_timer = 0.0
	_switch_count = 0


func _compute_rule_based_scale(error_ms: float) -> float:
	if error_ms >= downscale_deadband_ms:
		return _current_render_scale - rule_step_down
	return _current_render_scale + rule_step_up


func _compute_pid_scale(error_ms: float, delta: float) -> float:
	_integral_error = clampf(_integral_error + error_ms * delta, -40.0, 40.0)
	var derivative: float = (error_ms - _previous_error) / maxf(delta, 0.001)
	_previous_error = error_ms
	var adjustment: float = -(kp * error_ms + ki * _integral_error + kd * derivative)
	return _current_render_scale + clampf(adjustment, -0.10, 0.06)


func _notify_quality_updated() -> void:
	var mode_name: String = get_mode_name()
	var tier_name: String = QualityPresets.get_tier_name(base_tier)
	quality_updated.emit(mode_name, _current_render_scale, tier_name)
	EventBus.emit_quality_tier(mode_name, _current_render_scale, tier_name)
