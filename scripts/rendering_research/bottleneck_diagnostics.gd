class_name BottleneckDiagnostics
extends Node
## Client-side hardware GPU vs. CPU render timing diagnostics for adaptive rendering.
## Immediately no-ops on headless or dedicated server instances.

var _vp_rid: RID = RID()
var _enabled: bool = false
var _gpu_ms: float = 0.0
var _cpu_render_ms: float = 0.0
var _draw_calls: int = 0
var _primitives: int = 0
var _classification: String = "BALANCED"


## Enables Godot RenderingServer viewport GPU/CPU render-time profiling on client instances.
func _ready() -> void:
	if _is_server_or_headless():
		set_process(false)
		return
	_vp_rid = get_tree().root.get_viewport_rid()
	if _vp_rid.is_valid():
		RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
		_enabled = true


## Samples hardware GPU/CPU render times, draw calls, primitives, and bottleneck class each frame.
func _process(_delta: float) -> void:
	if not _enabled or not _vp_rid.is_valid():
		return
	_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
	_cpu_render_ms = (
		RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid)
		+ RenderingServer.get_frame_setup_time_cpu()
	)
	_draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_primitives = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_classification = _classify_bottleneck(_gpu_ms, _cpu_render_ms)


## Returns the latest measured hardware GPU render time in milliseconds (`0.0` if unsupported).
func get_gpu_ms() -> float:
	return _gpu_ms


## Returns the latest measured CPU render + frame setup time in milliseconds.
func get_cpu_render_ms() -> float:
	return _cpu_render_ms


## Returns the latest total draw calls in frame.
func get_draw_calls() -> int:
	return _draw_calls


## Returns the latest total rendered primitives in frame.
func get_primitives() -> int:
	return _primitives


## Returns the latest bottleneck label (`GPU_BOUND`, `CPU_BOUND`, or `BALANCED`).
func get_classification() -> String:
	return _classification


## Returns a full snapshot dictionary of current rendering diagnostics.
func get_snapshot() -> Dictionary:
	return {
		"gpu_ms": _gpu_ms,
		"cpu_ms": _cpu_render_ms,
		"draw_calls": _draw_calls,
		"primitives": _primitives,
		"bottleneck": _classification,
	}


func _classify_bottleneck(gpu_ms: float, cpu_ms: float) -> String:
	if gpu_ms <= 0.01:
		var proc_ms: float = (
			Performance.get_monitor(Performance.TIME_PROCESS)
			+ Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		) * 1000.0
		if proc_ms > 11.5:
			return "CPU_BOUND"
		return "BALANCED"
	if gpu_ms >= cpu_ms * 1.25:
		return "GPU_BOUND"
	if cpu_ms >= gpu_ms * 1.25:
		return "CPU_BOUND"
	return "BALANCED"


func _is_server_or_headless() -> bool:
	return DisplayServer.get_name() == "headless" or NetworkManager.is_dedicated_server()
