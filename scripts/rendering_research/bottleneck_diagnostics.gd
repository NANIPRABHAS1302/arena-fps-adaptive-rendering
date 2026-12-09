class_name BottleneckDiagnostics
extends RefCounted
## Client-side rendering and CPU frame diagnostics helper.
## Reports process/physics timings and render counters accurately without labeling
## total frame time as hardware GPU time unless verified GPU timing is available.


## Samples current Godot Performance counters alongside the measured total frame time (ms).
func sample_diagnostics(total_frame_ms: float) -> Dictionary:
	var process_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var objects: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	return {
		"total_frame_ms": total_frame_ms,
		"cpu_process_ms": process_ms,
		"cpu_physics_ms": physics_ms,
		"draw_calls": draw_calls,
		"primitives": primitives,
		"objects_in_frame": objects,
	}


## Classifies coarse frame pressure against `budget_ms` using process vs. total frame timing.
func estimate_pressure_label(total_frame_ms: float, budget_ms: float = 16.67) -> String:
	if total_frame_ms <= budget_ms:
		return "UNDER_BUDGET"
	var cpu_ms: float = (
		Performance.get_monitor(Performance.TIME_PROCESS)
		+ Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	) * 1000.0
	if cpu_ms >= total_frame_ms * 0.72:
		return "CPU_BOUND"
	if cpu_ms <= total_frame_ms * 0.45:
		return "RENDER_BOUND"
	return "BALANCED"
