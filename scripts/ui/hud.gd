class_name GameHUD
extends CanvasLayer
## First-person HUD displaying a dynamic center crosshair, player health,
## active weapon & ammo readout, score, and an F3-toggled live telemetry overlay.

@export var player_path: NodePath
@export var weapon_path: NodePath
@export var crosshair_recovery_speed: float = 14.0
@export var hit_marker_duration: float = 0.12

@onready var telemetry_panel: PanelContainer = $Root/TelemetryPanel
@onready var fps_label: Label = $Root/TelemetryPanel/Margin/VBox/FpsLabel
@onready var frame_time_label: Label = $Root/TelemetryPanel/Margin/VBox/FrameTimeLabel

@onready var health_label: Label = $Root/StatsPanel/Margin/VBox/HealthLabel
@onready var health_bar: ProgressBar = $Root/StatsPanel/Margin/VBox/HealthBar
@onready var score_label: Label = $Root/StatsPanel/Margin/VBox/ScoreLabel

@onready var weapon_name_label: Label = $Root/WeaponPanel/Margin/VBox/WeaponNameLabel
@onready var ammo_label: Label = $Root/WeaponPanel/Margin/VBox/AmmoLabel

@onready var crosshair_center: ColorRect = $Root/Crosshair/CenterDot
@onready var crosshair_top: ColorRect = $Root/Crosshair/TopBar
@onready var crosshair_bottom: ColorRect = $Root/Crosshair/BottomBar
@onready var crosshair_left: ColorRect = $Root/Crosshair/LeftBar
@onready var crosshair_right: ColorRect = $Root/Crosshair/RightBar

var _base_crosshair_gap: float = 6.0
var _current_crosshair_gap: float = 6.0
var _hit_marker_timer: float = 0.0


## Binds to the configured player and weapon nodes and initializes crosshair geometry.
func _ready() -> void:
	_update_crosshair_geometry()
	var player_node: PlayerController = get_node_or_null(player_path) as PlayerController
	var weapon_node: WeaponSystem = get_node_or_null(weapon_path) as WeaponSystem
	bind_sources(player_node, weapon_node)


## Toggles the top-left live telemetry overlay when `toggle_hud` (F3) is pressed.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hud"):
		toggle_telemetry()


## Updates live FPS, frame time in ms, and dynamic crosshair recovery each frame.
func _process(delta: float) -> void:
	if telemetry_panel != null and telemetry_panel.visible:
		var fps: int = Engine.get_frames_per_second()
		var frame_ms: float = delta * 1000.0
		fps_label.text = "FPS: %d" % fps
		frame_time_label.text = "Frame: %.2f ms" % frame_ms

	var recover: float = clampf(crosshair_recovery_speed * delta, 0.0, 1.0)
	_current_crosshair_gap = lerpf(_current_crosshair_gap, _base_crosshair_gap, recover)

	if _hit_marker_timer > 0.0:
		_hit_marker_timer = maxf(0.0, _hit_marker_timer - delta)
		if _hit_marker_timer <= 0.0:
			_set_crosshair_color(Color(0.95, 0.98, 1.0, 0.92))

	_update_crosshair_geometry()


## Connects HUD signals to the player controller and weapon system.
func bind_sources(player: PlayerController, weapon: WeaponSystem) -> void:
	if player != null:
		if not player.health_changed.is_connected(update_health):
			player.health_changed.connect(update_health)
		update_health(player.get_health(), player.get_max_health())

	if weapon != null:
		if not weapon.weapon_changed.is_connected(update_weapon):
			weapon.weapon_changed.connect(update_weapon)
		if not weapon.ammo_changed.is_connected(update_ammo):
			weapon.ammo_changed.connect(update_ammo)
		if not weapon.score_changed.is_connected(update_score):
			weapon.score_changed.connect(update_score)
		if not weapon.fired.is_connected(on_weapon_fired):
			weapon.fired.connect(on_weapon_fired)
		if not weapon.hit_confirmed.is_connected(on_hit_confirmed):
			weapon.hit_confirmed.connect(on_hit_confirmed)
		_base_crosshair_gap = _spread_to_gap(weapon.get_active_spread_degrees())
		_current_crosshair_gap = _base_crosshair_gap
		weapon.emit_state()


## Updates the displayed health readout and progress bar.
func update_health(current_health: int, maximum_health: int) -> void:
	if health_label != null:
		health_label.text = "HP %d / %d" % [current_health, maximum_health]
	if health_bar != null:
		health_bar.max_value = float(maximum_health)
		health_bar.value = float(current_health)


## Updates the active weapon label and baseline crosshair spread gap.
func update_weapon(weapon_name: String, mag_ammo: int, mag_size: int, reserve_ammo: int) -> void:
	if weapon_name_label != null:
		weapon_name_label.text = weapon_name
	_base_crosshair_gap = 14.4 if weapon_name == "Shotgun" else 5.8
	update_ammo(mag_ammo, mag_size, reserve_ammo, false)


## Updates the magazine and reserve ammo readout, indicating reload state when active.
func update_ammo(mag_ammo: int, mag_size: int, reserve_ammo: int, is_reloading: bool) -> void:
	if ammo_label == null:
		return
	if is_reloading:
		ammo_label.text = "RELOADING... (%d / %d)" % [mag_ammo, reserve_ammo]
	else:
		ammo_label.text = "%d / %d  (Max %d)" % [mag_ammo, reserve_ammo, mag_size]


## Updates the displayed player score.
func update_score(total_score: int, _delta_score: int) -> void:
	if score_label != null:
		score_label.text = "SCORE %d" % total_score


## Expands the dynamic crosshair briefly when a shot is fired.
func on_weapon_fired(recoil_kick: float, spread_degrees: float) -> void:
	_base_crosshair_gap = _spread_to_gap(spread_degrees)
	_current_crosshair_gap = minf(_base_crosshair_gap + recoil_kick, 46.0)


## Flashes the crosshair accent color when a hit lands on a practice target.
func on_hit_confirmed(is_target: bool) -> void:
	if not is_target:
		return
	_hit_marker_timer = hit_marker_duration
	_set_crosshair_color(Color(1.0, 0.3, 0.2, 1.0))


## Toggles visibility of the top-left FPS and frame-time telemetry overlay.
func toggle_telemetry() -> void:
	if telemetry_panel != null:
		telemetry_panel.visible = not telemetry_panel.visible


func _spread_to_gap(spread_degrees: float) -> float:
	return clampf(4.5 + spread_degrees * 2.2, 5.0, 22.0)


func _set_crosshair_color(tint: Color) -> void:
	if crosshair_center != null:
		crosshair_center.color = tint
	if crosshair_top != null:
		crosshair_top.color = tint
	if crosshair_bottom != null:
		crosshair_bottom.color = tint
	if crosshair_left != null:
		crosshair_left.color = tint
	if crosshair_right != null:
		crosshair_right.color = tint


func _update_crosshair_geometry() -> void:
	var gap: float = _current_crosshair_gap
	var tick_len: float = 10.0
	var tick_thick: float = 2.0

	if crosshair_center != null:
		crosshair_center.position = Vector2(-1.0, -1.0)
		crosshair_center.size = Vector2(2.0, 2.0)
	if crosshair_top != null:
		crosshair_top.position = Vector2(-tick_thick * 0.5, -(gap + tick_len))
		crosshair_top.size = Vector2(tick_thick, tick_len)
	if crosshair_bottom != null:
		crosshair_bottom.position = Vector2(-tick_thick * 0.5, gap)
		crosshair_bottom.size = Vector2(tick_thick, tick_len)
	if crosshair_left != null:
		crosshair_left.position = Vector2(-(gap + tick_len), -tick_thick * 0.5)
		crosshair_left.size = Vector2(tick_len, tick_thick)
	if crosshair_right != null:
		crosshair_right.position = Vector2(gap, -tick_thick * 0.5)
		crosshair_right.size = Vector2(tick_len, tick_thick)
