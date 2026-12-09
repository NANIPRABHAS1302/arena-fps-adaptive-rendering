class_name ResearchTelemetry
extends Node
## Client-side CSV telemetry logger for M12 adaptive rendering benchmarks.
## Writes to `res://benchmarks/raw_csv/` in editor (falling back to `user://telemetry/`
## in exported builds) with full GPU/CPU/bottleneck/percentile/quality schema.

const CSV_HEADER: String = (
	"timestamp_ms,scenario_id,mode,map_id,env_preset,fps,frame_ms,gpu_ms,cpu_ms,"
	+ "bottleneck,p95_ms,p99_ms,low_1pct_fps,render_scale,shadow_size,msaa,"
	+ "particle_ratio,active_entities,switch_count"
)

var _file: FileAccess = null
var _output_path: String = ""
var _scenario_id: String = "default"
var _mode_name: String = "OFF"
var _row_count: int = 0
var _is_recording: bool = false


## Flushes and closes any open CSV file handle when leaving the scene tree.
func _exit_tree() -> void:
	flush_and_close()


## Opens a new structured benchmark CSV file and writes the 19-column schema header.
func start_session(mode_name: String, scenario_id: String = "classic_fog_waves") -> bool:
	flush_and_close()
	_mode_name = _sanitize(mode_name, "OFF")
	_scenario_id = _sanitize(scenario_id, "default")
	var file_name: String = "telemetry_%s_%s.csv" % [_scenario_id.to_lower(), _mode_name.to_lower()]
	_output_path = _resolve_output_path(file_name)

	_file = FileAccess.open(_output_path, FileAccess.WRITE)
	if _file == null:
		push_error("ResearchTelemetry failed to open CSV path: %s" % _output_path)
		return false

	_file.store_line(CSV_HEADER)
	_file.flush()
	_row_count = 0
	_is_recording = true
	return true


## Appends one formatted 19-column telemetry row to the active benchmark CSV file.
func record_sample(sample: Dictionary) -> void:
	if not _is_recording or _file == null:
		return
	var row: String = "%d,%s,%s,%s,%s,%.2f,%.3f,%.3f,%.3f,%s,%.3f,%.3f,%.2f,%.3f,%d,%d,%.2f,%d,%d" % [
		int(sample.get("timestamp_ms", Time.get_ticks_msec())),
		_scenario_id,
		_mode_name,
		_sanitize(str(sample.get("map_id", "unknown")), "unknown"),
		_sanitize(str(sample.get("env_preset", "CLEAR")), "CLEAR"),
		float(sample.get("fps", 0.0)),
		float(sample.get("frame_ms", 0.0)),
		float(sample.get("gpu_ms", 0.0)),
		float(sample.get("cpu_ms", 0.0)),
		_sanitize(str(sample.get("bottleneck", "BALANCED")), "BALANCED"),
		float(sample.get("p95_ms", 0.0)),
		float(sample.get("p99_ms", 0.0)),
		float(sample.get("low_1pct_fps", 0.0)),
		float(sample.get("render_scale", 1.0)),
		int(sample.get("shadow_size", 4096)),
		int(sample.get("msaa", 0)),
		float(sample.get("particle_ratio", 1.0)),
		int(sample.get("active_entities", 0)),
		int(sample.get("switch_count", 0)),
	]
	_file.store_line(row)
	_row_count += 1
	EventBus.telemetry_logged.emit(_scenario_id, _row_count)


## Flushes buffered CSV rows and closes the active telemetry file handle.
func flush_and_close() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null
	_is_recording = false


## Returns true while a CSV telemetry recording session is actively open.
func is_recording() -> bool:
	return _is_recording


## Returns the resolved filesystem path of the active or most recent CSV file.
func get_output_path() -> String:
	return _output_path


## Returns total telemetry rows written during the current session.
func get_row_count() -> int:
	return _row_count


func _resolve_output_path(file_name: String) -> String:
	if OS.has_feature("editor"):
		var raw_dir: String = ProjectSettings.globalize_path("res://benchmarks/raw_csv")
		DirAccess.make_dir_recursive_absolute(raw_dir)
		return raw_dir.path_join(file_name)
	var user_dir: String = ProjectSettings.globalize_path("user://telemetry")
	DirAccess.make_dir_recursive_absolute(user_dir)
	return user_dir.path_join(file_name)


func _sanitize(raw_value: String, fallback: String) -> String:
	var cleaned: String = raw_value.strip_edges().replace(" ", "_").replace(",", "_").replace("/", "_")
	return cleaned if not cleaned.is_empty() else fallback
