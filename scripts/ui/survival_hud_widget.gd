class_name SurvivalHUDWidget
extends Control
## Standalone Survival HUD sub-widget displaying Stamina bar, contextual Oxygen (O2)
## bar, underwater blue tint, top-center Safe Zone timer, and pulsing outside-zone banner.

@onready var stamina_label: Label = $VitalsBarsPanel/Margin/VBox/StaminaLabel
@onready var stamina_bar: ProgressBar = $VitalsBarsPanel/Margin/VBox/StaminaBar
@onready var oxygen_box: VBoxContainer = $VitalsBarsPanel/Margin/VBox/OxygenBox
@onready var oxygen_label: Label = $VitalsBarsPanel/Margin/VBox/OxygenBox/OxygenLabel
@onready var oxygen_bar: ProgressBar = $VitalsBarsPanel/Margin/VBox/OxygenBox/OxygenBar
@onready var zone_panel: PanelContainer = $ZoneStatusPanel
@onready var zone_label: Label = $ZoneStatusPanel/Margin/ZoneLabel
@onready var warning_panel: PanelContainer = $OutsideZoneBanner
@onready var warning_label: Label = $OutsideZoneBanner/Margin/WarningLabel
@onready var underwater_tint: ColorRect = $UnderwaterTint

var _is_submerged: bool = false
var _tint_alpha: float = 0.0
var _is_outside: bool = false
var _pulse_time: float = 0.0
var _stamina_normal_style: StyleBoxFlat = null
var _stamina_exhausted_style: StyleBoxFlat = null


## Initializes contextual widget visibility, stamina fill styles, and EventBus hooks.
func _ready() -> void:
	_stamina_normal_style = _make_bar_style(Color(0.95, 0.72, 0.2, 0.95))
	_stamina_exhausted_style = _make_bar_style(Color(0.92, 0.24, 0.22, 0.95))
	if stamina_bar != null:
		stamina_bar.add_theme_stylebox_override("fill", _stamina_normal_style)
	if oxygen_box != null:
		oxygen_box.visible = false
	if zone_panel != null:
		zone_panel.visible = false
	if warning_panel != null:
		warning_panel.visible = false
	if underwater_tint != null:
		underwater_tint.color = Color(0.06, 0.36, 0.58, 0.0)

	if not EventBus.stamina_changed.is_connected(_on_stamina_changed):
		EventBus.stamina_changed.connect(_on_stamina_changed)
	if not EventBus.oxygen_changed.is_connected(_on_oxygen_changed):
		EventBus.oxygen_changed.connect(_on_oxygen_changed)
	if not EventBus.safe_zone_updated.is_connected(_on_safe_zone_updated):
		EventBus.safe_zone_updated.connect(_on_safe_zone_updated)
	if not EventBus.player_zone_status_changed.is_connected(_on_zone_status_changed):
		EventBus.player_zone_status_changed.connect(_on_zone_status_changed)


## Smoothly fades the underwater tint and pulses the outside-zone warning banner.
func _process(delta: float) -> void:
	if underwater_tint != null:
		var target_alpha: float = 0.26 if _is_submerged else 0.0
		_tint_alpha = lerpf(_tint_alpha, target_alpha, clampf(8.0 * delta, 0.0, 1.0))
		underwater_tint.color = Color(0.06, 0.36, 0.58, _tint_alpha)

	if warning_panel != null and _is_outside:
		_pulse_time += delta * 5.2
		warning_panel.modulate.a = 0.65 + 0.35 * sin(_pulse_time)


func _on_stamina_changed(current_stamina: float, max_stamina: float, is_exhausted: bool) -> void:
	var pct: int = int(roundf((current_stamina / maxf(1.0, max_stamina)) * 100.0))
	if stamina_label != null:
		stamina_label.text = "STAMINA %d%%%s" % [pct, "  [EXHAUSTED]" if is_exhausted else ""]
	if stamina_bar != null:
		stamina_bar.max_value = max_stamina
		stamina_bar.value = current_stamina
		stamina_bar.add_theme_stylebox_override(
			"fill", _stamina_exhausted_style if is_exhausted else _stamina_normal_style
		)


func _on_oxygen_changed(
	current_oxygen: float, max_oxygen: float, is_swimming: bool, is_submerged: bool
) -> void:
	_is_submerged = is_submerged
	var show_o2: bool = is_swimming or is_submerged or current_oxygen < max_oxygen - 0.5
	if oxygen_box != null:
		oxygen_box.visible = show_o2
	if oxygen_label != null:
		var state_tag: String = "  [DIVING]" if is_submerged else ("  [SWIM]" if is_swimming else "")
		oxygen_label.text = "O2 %d%%%s" % [int(roundf(current_oxygen)), state_tag]
	if oxygen_bar != null:
		oxygen_bar.max_value = max_oxygen
		oxygen_bar.value = current_oxygen


func _on_safe_zone_updated(
	phase: int, is_shrinking: bool, timer_sec: float,
	_cur_center: Vector2, _cur_radius: float,
	_next_center: Vector2, _next_radius: float, is_active: bool
) -> void:
	if zone_panel != null:
		zone_panel.visible = is_active
	if not is_active or zone_label == null:
		return
	var total_sec: int = maxi(0, int(ceil(timer_sec)))
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	if is_shrinking:
		zone_label.text = "ZONE PHASE %d  |  SHRINKING (%02d:%02d)" % [phase, mins, secs]
		zone_label.add_theme_color_override("font_color", Color(0.42, 0.88, 1.0, 1.0))
	else:
		zone_label.text = "ZONE PHASE %d  |  Shrink in %02d:%02d" % [phase, mins, secs]
		zone_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 1.0))


func _on_zone_status_changed(is_outside: bool, current_dps: float) -> void:
	_is_outside = is_outside
	if warning_panel != null:
		warning_panel.visible = is_outside
		if not is_outside:
			warning_panel.modulate.a = 1.0
	if warning_label != null and is_outside:
		warning_label.text = "OUTSIDE SAFE ZONE — RETURN TO PLAY AREA (%.0f DPS)" % current_dps


func _make_bar_style(col: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_right = 3
	sb.corner_radius_bottom_left = 3
	return sb
