class_name QualityController
extends Node
## Strictly client-side GPU-aware adaptive rendering controller implementing
## OFF (Fixed Baseline), RULE_BASED (Hysteresis Ladder), and PID (Continuous FSR2)
## modes. Never alters gameplay, physics, or network authority; no-ops on servers.

signal quality_updated(mode_name: String, render_scale: float, tier_name: String)

enum AdaptiveMode { OFF, RULE_BASED, PID }

const MODE_NAMES: Array[String] = ["OFF", "RULE_BASED", "PID"]
const PID_TICK_SEC: float = 0.25
const PID_QUANT_DEADBAND: float = 0.02
const RULE_COOLDOWN_SEC: float = 2.0

@export var frame_monitor_path: NodePath
@export var diagnostics_path: NodePath
@export var adaptive_mode: AdaptiveMode = AdaptiveMode.OFF
@export_range(30.0, 240.0, 1.0) var target_fps: float = 60.0
@export var kp: float = 0.016
@export var ki: float = 0.0045
@export var kd: float = 0.003

var _frame_monitor: FrameMonitor = null
var _diagnostics: BottleneckDiagnostics = null
var _active_tier: QualityPresets.Tier = QualityPresets.Tier.HIGH
var _current_scale: float = 1.0
var _current_shadow_size: int = 4096
var _current_msaa: Viewport.MSAA = Viewport.MSAA_2X
var _current_particle_ratio: float = 1.0

var _tick_acc: float = 0.0
var _cooldown_timer: float = 0.0
var _integral_error: float = 0.0
var _previous_error: float = 0.0
var _switch_count: int = 0
var _is_client: bool = true


## Resolves sibling diagnostics/monitor nodes and applies initial baseline (no-ops headless).
func _ready() -> void:
	if DisplayServer.get_name() == "headless" or NetworkManager.is_dedicated_server():
		_is_client = false
		set_process(false)
		set_process_unhandled_input(false)
		return
	_frame_monitor = get_node_or_null(frame_monitor_path) as FrameMonitor
	_diagnostics = get_node_or_null(diagnostics_path) as BottleneckDiagnostics
	set_mode(adaptive_mode)


## Cycles OFF -> RULE_BASED -> PID when `F6` is pressed on a client instance.
func _unhandled_input(event: InputEvent) -> void:
	if not _is_client:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_F6:
			cycle_mode()
			get_viewport().set_input_as_handled()


## Drives periodic RULE_BASED hysteresis checks and 0.25 s PID control loop ticks.
func _process(delta: float) -> void:
	if not _is_client or adaptive_mode == AdaptiveMode.OFF or _frame_monitor == null:
		return
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	_tick_acc += delta
	if _tick_acc < PID_TICK_SEC:
		return
	var step_dt: float = _tick_acc
	_tick_acc = 0.0
	var avg_ms: float = _frame_monitor.get_average_frame_ms()
	if avg_ms <= 0.1:
		return
	if adaptive_mode == AdaptiveMode.RULE_BASED:
		_step_rule_based(avg_ms)
	else:
		_step_pid(avg_ms, step_dt)


## Switches between `OFF`, `RULE_BASED`, and `PID`, resetting PID state and applying baseline.
func set_mode(mode: AdaptiveMode) -> void:
	adaptive_mode = mode
	_integral_error = 0.0
	_previous_error = 0.0
	_cooldown_timer = 0.0
	_tick_acc = 0.0
	if adaptive_mode == AdaptiveMode.OFF:
		_apply_tier_preset(QualityPresets.Tier.HIGH, false)
	elif adaptive_mode == AdaptiveMode.RULE_BASED:
		_apply_tier_preset(_active_tier, false)
	else:
		_apply_viewport_quality(_current_scale, _current_shadow_size, _current_msaa, _current_particle_ratio)
	_notify_quality_updated()


## Cycles adaptive rendering mode in order: `OFF -> RULE_BASED -> PID -> OFF`.
func cycle_mode() -> void:
	set_mode(((int(adaptive_mode) + 1) % 3) as AdaptiveMode)


## Updates target frame rate (`60`, `90`, `120` FPS) used to compute `target_ms`.
func set_target_fps(fps: float) -> void:
	target_fps = clampf(fps, 30.0, 240.0)


## Resets switch counter, cooldown, and PID integrator for a fresh benchmark run.
func reset_metrics() -> void:
	_integral_error = 0.0
	_previous_error = 0.0
	_cooldown_timer = 0.0
	_switch_count = 0
	if adaptive_mode == AdaptiveMode.OFF:
		_apply_tier_preset(QualityPresets.Tier.HIGH, false)


## Returns uppercase active mode (`OFF`, `RULE_BASED`, or `PID`).
func get_mode_name() -> String:
	return MODE_NAMES[adaptive_mode]


## Returns current 3D render scale (`0.60`..`1.00`).
func get_current_render_scale() -> float:
	return _current_scale


## Returns current directional shadow atlas resolution (`1024`, `2048`, `4096`).
func get_current_shadow_size() -> int:
	return _current_shadow_size


## Returns current 3D MSAA enum integer (`0`, `1`, `2`).
func get_current_msaa_int() -> int:
	return int(_current_msaa)


## Returns current rain particle emission ratio (`0.50`..`1.00`).
func get_current_particle_ratio() -> float:
	return _current_particle_ratio


## Returns total quality switches recorded in the current run.
func get_switch_count() -> int:
	return _switch_count


func _step_rule_based(avg_ms: float) -> void:
	if _cooldown_timer > 0.0:
		return
	var target_ms: float = 1000.0 / maxf(1.0, target_fps)
	var degrade_thresh: float = target_ms * 1.05
	var recover_thresh: float = target_ms * 0.81
	if avg_ms > degrade_thresh and _active_tier != QualityPresets.Tier.LOW:
		var next_down: QualityPresets.Tier = (int(_active_tier) - 1) as QualityPresets.Tier
		_apply_tier_preset(next_down, true)
		_cooldown_timer = RULE_COOLDOWN_SEC
	elif avg_ms < recover_thresh and _active_tier != QualityPresets.Tier.HIGH:
		var next_up: QualityPresets.Tier = (int(_active_tier) + 1) as QualityPresets.Tier
		_apply_tier_preset(next_up, true)
		_cooldown_timer = RULE_COOLDOWN_SEC


func _step_pid(avg_ms: float, dt: float) -> void:
	var target_ms: float = 1000.0 / maxf(1.0, target_fps)
	var err: float = target_ms - avg_ms
	_integral_error = clampf(_integral_error + err * dt, -35.0, 35.0)
	var deriv: float = (err - _previous_error) / maxf(dt, 0.01)
	_previous_error = err

	var control: float = kp * err + ki * _integral_error + kd * deriv
	var bottleneck: String = _diagnostics.get_classification() if _diagnostics != null else "BALANCED"
	if bottleneck == "CPU_BOUND" and control < 0.0:
		control *= 0.25

	var raw_next: float = QualityPresets.clamp_render_scale(_current_scale + clampf(control, -0.08, 0.05))
	var quantized: float = snappedf(raw_next, PID_QUANT_DEADBAND)
	if absf(quantized - _current_scale) < PID_QUANT_DEADBAND:
		return

	var next_shadow: int = 4096 if quantized >= 0.90 else (2048 if quantized >= 0.74 else 1024)
	var next_msaa: Viewport.MSAA = Viewport.MSAA_2X if quantized >= 0.92 else Viewport.MSAA_DISABLED
	var next_particles: float = 1.0 if quantized >= 0.88 else (0.75 if quantized >= 0.72 else 0.50)
	_active_tier = QualityPresets.Tier.HIGH if quantized >= 0.90 else (
		QualityPresets.Tier.MEDIUM if quantized >= 0.74 else QualityPresets.Tier.LOW
	)
	_switch_count += 1
	_apply_viewport_quality(quantized, next_shadow, next_msaa, next_particles)
	_notify_quality_updated()


func _apply_tier_preset(tier: QualityPresets.Tier, count_switch: bool) -> void:
	_active_tier = tier
	var p: Dictionary = QualityPresets.get_preset(tier)
	if count_switch:
		_switch_count += 1
	_apply_viewport_quality(
		float(p["render_scale"]), int(p["shadow_atlas_size"]),
		p["msaa_3d"] as Viewport.MSAA, float(p["particle_ratio"])
	)
	_notify_quality_updated()


func _apply_viewport_quality(
	scale: float, shadow_size: int, msaa: Viewport.MSAA, particle_ratio: float
) -> void:
	_current_scale = QualityPresets.clamp_render_scale(scale)
	_current_shadow_size = shadow_size
	_current_msaa = msaa
	_current_particle_ratio = clampf(particle_ratio, 0.25, 1.0)
	if not _is_client or not is_inside_tree():
		return
	var vp: Viewport = get_tree().root
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = _current_scale
		vp.msaa_3d = _current_msaa
	RenderingServer.directional_shadow_atlas_set_size(_current_shadow_size, true)
	for node: Node in get_tree().root.find_children("*", "EnvironmentManager", true, false):
		if node is EnvironmentManager:
			(node as EnvironmentManager).set_particle_ratio(_current_particle_ratio)


func _notify_quality_updated() -> void:
	var m: String = get_mode_name()
	var t: String = QualityPresets.get_tier_name(_active_tier)
	quality_updated.emit(m, _current_scale, t)
	EventBus.emit_quality_tier(m, _current_scale, t)
