class_name BenchmarkRunner
extends Node3D
## Automated deterministic M12 adaptive-rendering benchmark harness supporting
## 3 reproducible stress scenarios (CLASSIC_FOG_WAVES, GRASSLAND_RAIN_10SLOT,
## FOREST_RAIN_SWEEP), deterministic orbital flythrough camera, F7 quick capture,
## and full OFF -> RULE_BASED -> PID suite execution.

signal benchmark_status_changed(is_running: bool, status_text: String)

enum BenchPhase { IDLE, WARMUP, CAPTURE }

const SCENARIOS: Array[String] = [
	"CLASSIC_FOG_WAVES",
	"GRASSLAND_RAIN_10SLOT",
	"FOREST_RAIN_SWEEP",
]
const BENCHMARK_SEED: int = 42

@export var warmup_seconds: float = 3.0
@export var capture_seconds: float = 25.0
@export var sample_interval_sec: float = 0.1
@export var frame_monitor_path: NodePath
@export var diagnostics_path: NodePath
@export var quality_controller_path: NodePath
@export var telemetry_path: NodePath
@export var map_controller_path: NodePath
@export var player_path: NodePath

var _frame_monitor: FrameMonitor = null
var _diagnostics: BottleneckDiagnostics = null
var _quality_ctrl: QualityController = null
var _telemetry: ResearchTelemetry = null
var _map_ctrl: MapController = null
var _player: PlayerController = null
var _bench_cam: Camera3D = null

var _phase: BenchPhase = BenchPhase.IDLE
var _active_scenario: String = SCENARIOS[0]
var _active_map_id: String = "map_06_classic_arena"
var _active_env_preset: String = "FOG"
var _mode_queue: Array[QualityController.AdaptiveMode] = []
var _phase_timer: float = 0.0
var _sample_acc: float = 0.0
var _orbit_time: float = 0.0
var _saved_vsync: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED
var _saved_max_fps: int = 0


## Resolves sibling research/scene nodes and creates the deterministic benchmark camera.
func _ready() -> void:
	if DisplayServer.get_name() == "headless" or NetworkManager.is_dedicated_server():
		set_process(false)
		set_process_unhandled_input(false)
		return
	_frame_monitor = get_node_or_null(frame_monitor_path) as FrameMonitor
	_diagnostics = get_node_or_null(diagnostics_path) as BottleneckDiagnostics
	_quality_ctrl = get_node_or_null(quality_controller_path) as QualityController
	_telemetry = get_node_or_null(telemetry_path) as ResearchTelemetry
	_map_ctrl = get_node_or_null(map_controller_path) as MapController
	_player = get_node_or_null(player_path) as PlayerController

	_bench_cam = Camera3D.new()
	_bench_cam.name = "BenchmarkCamera"
	_bench_cam.fov = 75.0
	_bench_cam.far = 900.0
	add_child(_bench_cam)


## Toggles single-mode quick benchmark capture on `F7`.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_F7:
			if _phase != BenchPhase.IDLE:
				stop_benchmark()
			else:
				run_single_capture(_active_scenario)
			get_viewport().set_input_as_handled()


## Advances deterministic flythrough camera, warmup/capture phases, and CSV logging.
func _process(delta: float) -> void:
	if _phase == BenchPhase.IDLE:
		return
	_orbit_time += delta
	_update_flythrough_camera()

	_phase_timer -= delta
	if _phase == BenchPhase.WARMUP:
		benchmark_status_changed.emit(true, "BENCH WARMUP [%s | %s] %.1fs" % [
			_active_scenario, _get_mode_name(), maxf(0.0, _phase_timer)
		])
		if _phase_timer <= 0.0:
			_begin_capture_phase()
		return

	_sample_acc += delta
	if _sample_acc >= sample_interval_sec:
		_sample_acc = 0.0
		_log_telemetry_row()

	benchmark_status_changed.emit(true, "BENCH RECORDING [%s | %s] %.1fs" % [
		_active_scenario, _get_mode_name(), maxf(0.0, _phase_timer)
	])
	if _phase_timer <= 0.0:
		_finish_current_run()


## Runs a single benchmark capture using the currently selected QualityController mode.
func run_single_capture(scenario_id: String = "CLASSIC_FOG_WAVES") -> void:
	var cur_mode: QualityController.AdaptiveMode = (
		_quality_ctrl.adaptive_mode if _quality_ctrl != null else QualityController.AdaptiveMode.OFF
	)
	_start_queue(scenario_id, [cur_mode])


## Executes the full deterministic 3-mode suite (`OFF -> RULE_BASED -> PID`) back-to-back.
func run_full_suite(scenario_id: String = "CLASSIC_FOG_WAVES") -> void:
	_start_queue(scenario_id, [
		QualityController.AdaptiveMode.OFF,
		QualityController.AdaptiveMode.RULE_BASED,
		QualityController.AdaptiveMode.PID,
	])


## Aborts any active benchmark run and restores player camera and display settings.
func stop_benchmark() -> void:
	_mode_queue.clear()
	_phase = BenchPhase.IDLE
	if _frame_monitor != null:
		_frame_monitor.stop_session_capture()
	if _telemetry != null:
		_telemetry.flush_and_close()
	_restore_player_and_display()
	benchmark_status_changed.emit(false, "Benchmark stopped.")


## Sets the active scenario ID used by `F7` quick capture.
func set_selected_scenario(scenario_id: String) -> void:
	if SCENARIOS.has(scenario_id):
		_active_scenario = scenario_id


## Returns true while a benchmark warmup or capture is running.
func is_running() -> bool:
	return _phase != BenchPhase.IDLE


func _start_queue(scenario_id: String, modes: Array[QualityController.AdaptiveMode]) -> void:
	if _phase != BenchPhase.IDLE:
		stop_benchmark()
	_active_scenario = scenario_id if SCENARIOS.has(scenario_id) else SCENARIOS[0]
	_mode_queue = modes
	_saved_vsync = DisplayServer.window_get_vsync_mode()
	_saved_max_fps = Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_start_next_queued_mode()


func _start_next_queued_mode() -> void:
	if _mode_queue.is_empty():
		_phase = BenchPhase.IDLE
		_restore_player_and_display()
		var out_path: String = _telemetry.get_output_path() if _telemetry != null else ""
		benchmark_status_changed.emit(false, "Suite complete! Saved to %s" % out_path)
		return

	var next_mode: QualityController.AdaptiveMode = _mode_queue.pop_front()
	_configure_scenario_scene(_active_scenario)
	if _quality_ctrl != null:
		_quality_ctrl.set_mode(next_mode)
		_quality_ctrl.reset_metrics()
	if _frame_monitor != null:
		_frame_monitor.reset()

	_orbit_time = 0.0
	_sample_acc = 0.0
	_phase = BenchPhase.WARMUP
	_phase_timer = warmup_seconds
	if _bench_cam != null:
		_bench_cam.current = true
	_update_flythrough_camera()


func _configure_scenario_scene(scenario_id: String) -> void:
	if scenario_id == "CLASSIC_FOG_WAVES":
		_active_map_id = "map_06_classic_arena"
		_active_env_preset = "FOG"
		if _map_ctrl != null:
			_map_ctrl.load_map(false)
	elif scenario_id == "FOREST_RAIN_SWEEP":
		_active_map_id = "map_04_forest"
		_active_env_preset = "RAIN"
		if _map_ctrl != null:
			_map_ctrl.select_map_and_start(_active_map_id, MatchRules.TeamMode.SOLO, BENCHMARK_SEED)
	else:
		_active_map_id = "map_01_grassland"
		_active_env_preset = "RAIN"
		if _map_ctrl != null:
			_map_ctrl.select_map_and_start(_active_map_id, MatchRules.TeamMode.SOLO, BENCHMARK_SEED)

	for node: Node in get_tree().root.find_children("*", "EnvironmentManager", true, false):
		if node is EnvironmentManager:
			var env: EnvironmentManager = node as EnvironmentManager
			env.set_follow_target(_bench_cam)
			env.set_preset(_active_env_preset)


func _begin_capture_phase() -> void:
	_phase = BenchPhase.CAPTURE
	_phase_timer = capture_seconds
	_sample_acc = 0.0
	if _quality_ctrl != null:
		_quality_ctrl.reset_metrics()
	if _frame_monitor != null:
		_frame_monitor.start_session_capture()
	if _telemetry != null:
		_telemetry.start_session(_get_mode_name(), _active_scenario)


func _finish_current_run() -> void:
	_log_telemetry_row()
	if _frame_monitor != null:
		_frame_monitor.stop_session_capture()
	if _telemetry != null:
		_telemetry.flush_and_close()
	_start_next_queued_mode()


func _log_telemetry_row() -> void:
	if _telemetry == null or _frame_monitor == null:
		return
	var diag: Dictionary = _diagnostics.get_snapshot() if _diagnostics != null else {}
	var active_entities: int = (
		get_tree().get_nodes_in_group(&"enemies").size()
		+ get_tree().get_nodes_in_group(&"tactical_bots").size()
	)
	_telemetry.record_sample({
		"timestamp_ms": Time.get_ticks_msec(),
		"map_id": _active_map_id,
		"env_preset": _active_env_preset,
		"fps": _frame_monitor.get_average_fps(),
		"frame_ms": _frame_monitor.get_average_frame_ms(),
		"gpu_ms": float(diag.get("gpu_ms", 0.0)),
		"cpu_ms": float(diag.get("cpu_ms", 0.0)),
		"bottleneck": str(diag.get("bottleneck", "BALANCED")),
		"p95_ms": _frame_monitor.get_percentile_frame_ms(95.0),
		"p99_ms": _frame_monitor.get_percentile_frame_ms(99.0),
		"low_1pct_fps": _frame_monitor.get_one_percent_low_fps(),
		"render_scale": _quality_ctrl.get_current_render_scale() if _quality_ctrl != null else 1.0,
		"shadow_size": _quality_ctrl.get_current_shadow_size() if _quality_ctrl != null else 4096,
		"msaa": _quality_ctrl.get_current_msaa_int() if _quality_ctrl != null else 0,
		"particle_ratio": _quality_ctrl.get_current_particle_ratio() if _quality_ctrl != null else 1.0,
		"active_entities": active_entities,
		"switch_count": _quality_ctrl.get_switch_count() if _quality_ctrl != null else 0,
	})


func _update_flythrough_camera() -> void:
	if _bench_cam == null:
		return
	if _active_map_id == "map_06_classic_arena":
		var ang: float = _orbit_time * 0.35
		_bench_cam.global_position = Vector3(cos(ang) * 14.5, 5.2, sin(ang) * 14.5)
		_bench_cam.look_at(Vector3(0.0, 1.4, 0.0), Vector3.UP)
	else:
		var ang: float = _orbit_time * 0.22
		_bench_cam.global_position = Vector3(cos(ang) * 48.0, 16.0 + sin(_orbit_time * 0.5) * 3.0, sin(ang) * 48.0)
		_bench_cam.look_at(Vector3(0.0, 2.0, 0.0), Vector3.UP)


func _restore_player_and_display() -> void:
	DisplayServer.window_set_vsync_mode(_saved_vsync)
	Engine.max_fps = _saved_max_fps
	if _bench_cam != null:
		_bench_cam.current = false
	if _player != null and _player.camera_rig != null:
		_player.camera_rig.set_view_mode(_player.camera_rig.get_view_mode())
		for node: Node in get_tree().root.find_children("*", "EnvironmentManager", true, false):
			if node is EnvironmentManager:
				(node as EnvironmentManager).set_follow_target(_player.camera_rig)


func _get_mode_name() -> String:
	return _quality_ctrl.get_mode_name() if _quality_ctrl != null else "OFF"
