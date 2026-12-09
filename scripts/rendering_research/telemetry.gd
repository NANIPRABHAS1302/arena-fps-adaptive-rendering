class_name ResearchTelemetry
extends Node
## Client-side CSV telemetry logger for deterministic adaptive-rendering benchmarks.
## Writes structured rows to `user://telemetry_<mode>_<benchmark_id>.csv`.

const CSV_HEADER: String = (
	"timestamp_ms,benchmark_id,mode,fps,frame_ms,p95_ms,p99_ms,"
	+ "low_1pct_fps,render_scale,shadow_size,msaa,enemy_count,switch_count"
)

var _file: FileAccess = null
var _output_path: String = ""
var _benchmark_id: String = "default"
var _mode_name: String = "OFF"
var _row_count: int = 0
var _is_recording: bool = false


## Ensures any open CSV telemetry file handle is flushed and closed on exit.
func _exit_tree() -> void:
	flush_and_close()


## Opens a new benchmark CSV file under `user://` and writes the schema header row.
func start_session(mode_name: String, benchmark_id: String = "default") -> bool:
	flush_and_close()
	_mode_name = _sanitize_token(mode_name, "OFF")
	_benchmark_id = _sanitize_token(benchmark_id, "default")
	_output_path = "user://telemetry_%s_%s.csv" % [_mode_name.to_lower(), _benchmark_id.to_lower()]

	_file = FileAccess.open(_output_path, FileAccess.WRITE)
	if _file == null:
		push_error("ResearchTelemetry failed to open CSV path: %s" % _output_path)
		return false

	_file.store_line(CSV_HEADER)
	_file.flush()
	_row_count = 0
	_is_recording = true
	return true


## Appends one formatted telemetry sample row to the active benchmark CSV file.
func record_sample(sample: Dictionary) -> void:
	if not _is_recording or _file == null:
		return

	var timestamp_ms: int = int(sample.get("timestamp_ms", Time.get_ticks_msec()))
	var fps: float = float(sample.get("fps", 0.0))
	var frame_ms: float = float(sample.get("frame_ms", 0.0))
	var p95_ms: float = float(sample.get("p95_ms", 0.0))
	var p99_ms: float = float(sample.get("p99_ms", 0.0))
	var low_1pct_fps: float = float(sample.get("low_1pct_fps", 0.0))
	var render_scale: float = float(sample.get("render_scale", 1.0))
	var shadow_size: int = int(sample.get("shadow_size", 2048))
	var msaa: int = int(sample.get("msaa", 0))
	var enemy_count: int = int(sample.get("enemy_count", 0))
	var switch_count: int = int(sample.get("switch_count", 0))

	var row: String = "%d,%s,%s,%.2f,%.3f,%.3f,%.3f,%.2f,%.3f,%d,%d,%d,%d" % [
		timestamp_ms,
		_benchmark_id,
		_mode_name,
		fps,
		frame_ms,
		p95_ms,
		p99_ms,
		low_1pct_fps,
		render_scale,
		shadow_size,
		msaa,
		enemy_count,
		switch_count,
	]
	_file.store_line(row)
	_row_count += 1
	EventBus.telemetry_logged.emit(_benchmark_id, _row_count)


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


## Returns the `user://` output path for the active or last opened CSV file.
func get_output_path() -> String:
	return _output_path


## Returns the total number of telemetry rows written in the current session.
func get_row_count() -> int:
	return _row_count


func _sanitize_token(raw_value: String, fallback: String) -> String:
	var cleaned: String = raw_value.strip_edges().replace(" ", "_").replace("/", "_")
	return cleaned if not cleaned.is_empty() else fallback
