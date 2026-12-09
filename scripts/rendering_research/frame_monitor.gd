class_name FrameMonitor
extends Node
## Client-side 45-frame sliding-window frame monitor + full session sample buffer
## computing rolling avg_frame_ms, avg_fps, variance, P95, P99, and 1% Low FPS.

@export_range(10, 300, 5) var window_size: int = 45
@export var auto_sample: bool = true

var _window_ms: Array[float] = []
var _write_idx: int = 0
var _window_count: int = 0
var _window_sum_ms: float = 0.0
var _last_frame_ms: float = 16.67

var _session_samples_ms: Array[float] = []
var _recording_session: bool = false
var _emit_acc: float = 0.0


## Initializes the pre-sized 45-frame circular buffer (no-ops on headless/dedicated server).
func _ready() -> void:
	if DisplayServer.get_name() == "headless" or NetworkManager.is_dedicated_server():
		set_process(false)
		return
	reset()


## Automatically records render frame deltas and publishes periodic EventBus metrics.
func _process(delta: float) -> void:
	if auto_sample:
		record_frame(delta)
	_emit_acc += delta
	if _emit_acc >= 0.25:
		_emit_acc = 0.0
		EventBus.emit_frame_metrics(get_average_frame_ms(), get_average_fps(), get_one_percent_low_fps())


## Records one frame duration (`delta` in seconds) into the sliding window and session buffer.
func record_frame(delta: float) -> void:
	if delta <= 0.0:
		return
	var clamped_size: int = maxi(10, window_size)
	if _window_ms.size() != clamped_size:
		reset()

	var frame_ms: float = delta * 1000.0
	_last_frame_ms = frame_ms
	if _window_count < clamped_size:
		_window_ms[_write_idx] = frame_ms
		_window_sum_ms += frame_ms
		_window_count += 1
	else:
		_window_sum_ms -= _window_ms[_write_idx]
		_window_ms[_write_idx] = frame_ms
		_window_sum_ms += frame_ms
	_write_idx = (_write_idx + 1) % clamped_size

	if _recording_session:
		_session_samples_ms.append(frame_ms)


## Begins collecting full-session frame samples for exact benchmark P95/P99/1% Low FPS.
func start_session_capture() -> void:
	_session_samples_ms.clear()
	_recording_session = true


## Stops session sample accumulation while preserving collected samples for readout.
func stop_session_capture() -> void:
	_recording_session = false


## Clears both the 45-frame rolling window and the session sample buffer.
func reset() -> void:
	var clamped_size: int = maxi(10, window_size)
	_window_ms.resize(clamped_size)
	for i: int in range(clamped_size):
		_window_ms[i] = 0.0
	_write_idx = 0
	_window_count = 0
	_window_sum_ms = 0.0
	_session_samples_ms.clear()
	_recording_session = false


## Returns the most recent raw frame time in milliseconds.
func get_last_frame_ms() -> float:
	return _last_frame_ms


## Returns the rolling 45-frame mean frame time in milliseconds.
func get_average_frame_ms() -> float:
	return _window_sum_ms / float(_window_count) if _window_count > 0 else 0.0


## Returns the rolling average FPS derived from the 45-frame mean frame time.
func get_average_fps() -> float:
	var avg_ms: float = get_average_frame_ms()
	return 1000.0 / avg_ms if avg_ms > 0.0001 else 0.0


## Returns the rolling frame-time variance (ms^2) across the active sliding window.
func get_frame_variance_ms() -> float:
	if _window_count < 2:
		return 0.0
	var mean_ms: float = get_average_frame_ms()
	var sum_sq: float = 0.0
	for i: int in range(_window_count):
		var diff: float = _window_ms[i] - mean_ms
		sum_sq += diff * diff
	return sum_sq / float(_window_count)


## Returns exact `percentile` frame time (ms) from session buffer (or sliding window if idle).
func get_percentile_frame_ms(percentile: float) -> float:
	var src: Array[float] = _extract_percentile_source()
	if src.is_empty():
		return 0.0
	src.sort()
	var pct: float = clampf(percentile, 0.0, 100.0) / 100.0
	var idx: int = clampi(int(ceil(pct * float(src.size()))) - 1, 0, src.size() - 1)
	return src[idx]


## Returns exact 1% Low FPS derived from the P99 worst frame time.
func get_one_percent_low_fps() -> float:
	var p99_ms: float = get_percentile_frame_ms(99.0)
	return 1000.0 / p99_ms if p99_ms > 0.0001 else 0.0


## Returns total session samples collected during the active or last benchmark capture.
func get_session_sample_count() -> int:
	return _session_samples_ms.size()


func _extract_percentile_source() -> Array[float]:
	var out: Array[float] = []
	if not _session_samples_ms.is_empty():
		out.assign(_session_samples_ms)
		return out
	out.resize(_window_count)
	for i: int in range(_window_count):
		out[i] = _window_ms[i]
	return out
