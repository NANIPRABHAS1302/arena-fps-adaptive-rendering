class_name FrameMonitor
extends Node
## Client-side sliding-window frame time monitor computing rolling average frame time,
## average FPS, frame variance, P95/P99 frame times, and 1% low FPS for adaptive rendering.

@export_range(10, 600, 10) var window_size: int = 120
@export var auto_sample: bool = true

var _samples_ms: Array[float] = []
var _write_index: int = 0
var _sample_count: int = 0
var _sum_ms: float = 0.0


## Initializes the pre-sized circular frame time buffer.
func _ready() -> void:
	reset()


## Automatically records render frame deltas when `auto_sample` is enabled.
func _process(delta: float) -> void:
	if auto_sample:
		record_frame(delta)


## Records one frame duration (`delta` in seconds) into the sliding window buffer.
func record_frame(delta: float) -> void:
	if delta <= 0.0:
		return
	var clamped_size: int = maxi(10, window_size)
	if _samples_ms.size() != clamped_size:
		reset()

	var frame_ms: float = delta * 1000.0
	if _sample_count < clamped_size:
		_samples_ms[_write_index] = frame_ms
		_sum_ms += frame_ms
		_sample_count += 1
	else:
		_sum_ms -= _samples_ms[_write_index]
		_samples_ms[_write_index] = frame_ms
		_sum_ms += frame_ms

	_write_index = (_write_index + 1) % clamped_size


## Clears all recorded frame samples and resets rolling accumulators.
func reset() -> void:
	var clamped_size: int = maxi(10, window_size)
	_samples_ms.resize(clamped_size)
	var i: int = 0
	while i < clamped_size:
		_samples_ms[i] = 0.0
		i += 1
	_write_index = 0
	_sample_count = 0
	_sum_ms = 0.0


## Returns the rolling mean frame time in milliseconds across collected samples.
func get_average_frame_ms() -> float:
	if _sample_count <= 0:
		return 0.0
	return _sum_ms / float(_sample_count)


## Returns the rolling average FPS derived from the mean frame time.
func get_average_fps() -> float:
	var avg_ms: float = get_average_frame_ms()
	if avg_ms <= 0.0001:
		return 0.0
	return 1000.0 / avg_ms


## Returns the sample variance of frame times (ms^2) over the sliding window.
func get_frame_variance_ms() -> float:
	if _sample_count < 2:
		return 0.0
	var mean_ms: float = get_average_frame_ms()
	var sum_sq: float = 0.0
	var i: int = 0
	while i < _sample_count:
		var diff: float = _samples_ms[i] - mean_ms
		sum_sq += diff * diff
		i += 1
	return sum_sq / float(_sample_count)


## Returns the requested frame-time percentile in milliseconds (e.g., `95.0` or `99.0`).
func get_percentile_frame_ms(percentile: float) -> float:
	if _sample_count <= 0:
		return 0.0
	var sorted: Array[float] = _extract_active_samples()
	sorted.sort()
	var pct: float = clampf(percentile, 0.0, 100.0) / 100.0
	var index: int = clampi(int(ceil(pct * float(sorted.size()))) - 1, 0, sorted.size() - 1)
	return sorted[index]


## Returns the 1% low FPS computed from the P99 worst frame time in the current window.
func get_one_percent_low_fps() -> float:
	var p99_ms: float = get_percentile_frame_ms(99.0)
	if p99_ms <= 0.0001:
		return 0.0
	return 1000.0 / p99_ms


## Returns the number of valid samples currently stored in the sliding window.
func get_sample_count() -> int:
	return _sample_count


func _extract_active_samples() -> Array[float]:
	var active: Array[float] = []
	active.resize(_sample_count)
	var i: int = 0
	while i < _sample_count:
		active[i] = _samples_ms[i]
		i += 1
	return active
