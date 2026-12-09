class_name ResearchHUDWidget
extends Control
## Standalone client-side Adaptive Rendering telemetry overlay (zero lines added to hud.gd).
## Displays live Adaptive Mode [F6], 3D Render Scale, GPU/CPU render ms, bottleneck class,
## and active BenchmarkRunner capture progress.

@onready var research_panel: PanelContainer = $ResearchPanel
@onready var research_label: Label = $ResearchPanel/Margin/ResearchLabel
@onready var bench_banner: PanelContainer = $BenchBanner
@onready var bench_label: Label = $BenchBanner/Margin/BenchLabel

var _quality_ctrl: QualityController = null
var _diagnostics: BottleneckDiagnostics = null
var _bench_runner: BenchmarkRunner = null
var _update_acc: float = 0.0


## Resolves sibling adaptive rendering nodes and connects BenchmarkRunner status updates.
func _ready() -> void:
	if bench_banner != null:
		bench_banner.visible = false
	call_deferred(&"_resolve_research_nodes")


## Toggles visibility alongside `F3` (`toggle_hud`) telemetry.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hud") and research_panel != null:
		research_panel.visible = not research_panel.visible


## Updates live GPU/CPU render ms, render scale, and bottleneck classification at 5 Hz.
func _process(delta: float) -> void:
	if research_panel == null or not research_panel.visible:
		return
	_update_acc += delta
	if _update_acc < 0.2:
		return
	_update_acc = 0.0
	var mode_str: String = _quality_ctrl.get_mode_name() if _quality_ctrl != null else "OFF"
	var scale_val: float = _quality_ctrl.get_current_render_scale() if _quality_ctrl != null else 1.0
	var gpu_ms: float = _diagnostics.get_gpu_ms() if _diagnostics != null else 0.0
	var cpu_ms: float = _diagnostics.get_cpu_render_ms() if _diagnostics != null else 0.0
	var bneck: String = _diagnostics.get_classification() if _diagnostics != null else "BALANCED"
	if research_label != null:
		research_label.text = "Adaptive: %s [F6] | Scale: %.2f | GPU: %.1f ms | CPU: %.1f ms | %s | [F7] Bench" % [
			mode_str, scale_val, gpu_ms, cpu_ms, bneck
		]


func _resolve_research_nodes() -> void:
	var root_scene: Node = get_tree().current_scene
	if root_scene == null:
		return
	_quality_ctrl = root_scene.get_node_or_null("QualityController") as QualityController
	_diagnostics = root_scene.get_node_or_null("BottleneckDiagnostics") as BottleneckDiagnostics
	_bench_runner = root_scene.get_node_or_null("BenchmarkRunner") as BenchmarkRunner
	if _bench_runner != null and not _bench_runner.benchmark_status_changed.is_connected(_on_bench_status):
		_bench_runner.benchmark_status_changed.connect(_on_bench_status)


func _on_bench_status(is_running: bool, text: String) -> void:
	if bench_banner != null:
		bench_banner.visible = is_running
	if bench_label != null:
		bench_label.text = text
