class_name GameHUD
extends CanvasLayer
## First-person HUD displaying a dynamic center crosshair, player health, wave & alive
## enemy counts, active weapon/ammo, score, death overlay, and F3 telemetry panel.

@export var player_path: NodePath
@export var weapon_path: NodePath
@export var spawner_path: NodePath
@export var environment_manager_path: NodePath
@export var crosshair_recovery_speed: float = 14.0
@export var hit_marker_duration: float = 0.12

@onready var telemetry_panel: PanelContainer = $Root/TelemetryPanel
@onready var fps_label: Label = $Root/TelemetryPanel/Margin/VBox/FpsLabel
@onready var frame_time_label: Label = $Root/TelemetryPanel/Margin/VBox/FrameTimeLabel
@onready var telemetry_enemies_label: Label = $Root/TelemetryPanel/Margin/VBox/EnemiesLabel
@onready var telemetry_env_label: Label = $Root/TelemetryPanel/Margin/VBox/EnvLabel
@onready var telemetry_view_label: Label = $Root/TelemetryPanel/Margin/VBox/CameraPostureLabel

@onready var wave_label: Label = $Root/WavePanel/Margin/HBox/WaveLabel
@onready var alive_label: Label = $Root/WavePanel/Margin/HBox/AliveLabel

@onready var health_label: Label = $Root/StatsPanel/Margin/VBox/HealthLabel
@onready var health_bar: ProgressBar = $Root/StatsPanel/Margin/VBox/HealthBar
@onready var score_label: Label = $Root/StatsPanel/Margin/VBox/ScoreLabel
@onready var stance_label: Label = $Root/StatsPanel/Margin/VBox/StanceLabel

@onready var weapon_name_label: Label = $Root/WeaponPanel/Margin/VBox/WeaponNameLabel
@onready var ammo_label: Label = $Root/WeaponPanel/Margin/VBox/AmmoLabel

@onready var crosshair_root: Control = $Root/Crosshair
@onready var crosshair_center: ColorRect = $Root/Crosshair/CenterDot
@onready var crosshair_top: ColorRect = $Root/Crosshair/TopBar
@onready var crosshair_bottom: ColorRect = $Root/Crosshair/BottomBar
@onready var crosshair_left: ColorRect = $Root/Crosshair/LeftBar
@onready var crosshair_right: ColorRect = $Root/Crosshair/RightBar

@onready var death_overlay: ColorRect = $Root/DeathOverlay

var _base_crosshair_gap: float = 5.8
var _current_crosshair_gap: float = 5.8
var _hit_marker_timer: float = 0.0
var _alive_enemies: int = 0
var _max_enemies: int = EnemySpawner.MAX_ACTIVE_ENEMIES
var _env_preset: String = EnvironmentManager.PRESET_CLEAR
var _view_mode_name: String = "FPS"
var _posture_name: String = "STAND"


## Binds to player, weapon, enemy spawner, and environment manager nodes.
func _ready() -> void:
	if death_overlay != null:
		death_overlay.visible = false
	_update_crosshair_geometry()
	var player_node: PlayerController = get_node_or_null(player_path) as PlayerController
	var weapon_node: WeaponSystem = get_node_or_null(weapon_path) as WeaponSystem
	var spawner_node: EnemySpawner = get_node_or_null(spawner_path) as EnemySpawner
	var env_node: EnvironmentManager = get_node_or_null(environment_manager_path) as EnvironmentManager
	bind_sources(player_node, weapon_node, spawner_node, env_node)


## Toggles the top-left live telemetry overlay when `toggle_hud` (F3) is pressed.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hud"):
		toggle_telemetry()


## Updates live FPS, frame time in ms, enemy telemetry, and crosshair recovery each frame.
func _process(delta: float) -> void:
	if telemetry_panel != null and telemetry_panel.visible:
		var fps: int = Engine.get_frames_per_second()
		var frame_ms: float = delta * 1000.0
		fps_label.text = "FPS: %d" % fps
		frame_time_label.text = "Frame: %.2f ms" % frame_ms
		if telemetry_enemies_label != null:
			telemetry_enemies_label.text = "Enemies: %d / %d" % [_alive_enemies, _max_enemies]
		if telemetry_env_label != null:
			telemetry_env_label.text = "Env: %s [F4]" % _env_preset

	var recover: float = clampf(crosshair_recovery_speed * delta, 0.0, 1.0)
	_current_crosshair_gap = lerpf(_current_crosshair_gap, _base_crosshair_gap, recover)

	if _hit_marker_timer > 0.0:
		_hit_marker_timer = maxf(0.0, _hit_marker_timer - delta)
		if _hit_marker_timer <= 0.0:
			_set_crosshair_color(Color(0.95, 0.98, 1.0, 0.92))

	_update_crosshair_geometry()


## Connects HUD signals to player, weapon, wave spawner, and environment manager.
func bind_sources(
	player: PlayerController,
	weapon: WeaponSystem,
	spawner: EnemySpawner = null,
	env_manager: EnvironmentManager = null
) -> void:
	if not EventBus.player_view_mode_changed.is_connected(update_view_mode):
		EventBus.player_view_mode_changed.connect(update_view_mode)
	if not EventBus.player_posture_changed.is_connected(update_posture):
		EventBus.player_posture_changed.connect(update_posture)

	if player != null:
		if not player.health_changed.is_connected(update_health):
			player.health_changed.connect(update_health)
		if not player.died.is_connected(show_death_overlay):
			player.died.connect(show_death_overlay)
		if not player.respawned.is_connected(hide_death_overlay):
			player.respawned.connect(hide_death_overlay)
		update_health(player.get_health(), player.get_max_health())
		if player.camera_rig != null:
			update_view_mode(player.camera_rig.get_view_mode_name())
		if player.state_machine != null:
			update_posture(player.state_machine.get_posture_name())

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

	if spawner != null:
		if not spawner.wave_changed.is_connected(update_wave):
			spawner.wave_changed.connect(update_wave)
		if not spawner.alive_count_changed.is_connected(update_alive_enemies):
			spawner.alive_count_changed.connect(update_alive_enemies)
		update_wave(spawner.get_current_wave())
		update_alive_enemies(spawner.get_alive_count(), EnemySpawner.MAX_ACTIVE_ENEMIES)

	if env_manager != null:
		if not env_manager.preset_changed.is_connected(update_environment_preset):
			env_manager.preset_changed.connect(update_environment_preset)
		update_environment_preset(env_manager.get_current_preset())


## Updates the displayed health readout and progress bar.
func update_health(current_health: int, maximum_health: int) -> void:
	if health_label != null:
		health_label.text = "HP %d / %d" % [current_health, maximum_health]
	if health_bar != null:
		health_bar.max_value = float(maximum_health)
		health_bar.value = float(current_health)


## Updates the active wave indicator on the top-center HUD panel.
func update_wave(wave_number: int) -> void:
	if wave_label != null:
		wave_label.text = "WAVE %d" % wave_number


## Updates the active enemy count on both the main HUD and the F3 telemetry overlay.
func update_alive_enemies(alive_count: int, max_enemies: int) -> void:
	_alive_enemies = alive_count
	_max_enemies = max_enemies
	if alive_label != null:
		alive_label.text = "ALIVE %d / %d" % [alive_count, max_enemies]
	if telemetry_enemies_label != null:
		telemetry_enemies_label.text = "Enemies: %d / %d" % [alive_count, max_enemies]


## Updates the active environment preset readout in the F3 telemetry overlay.
func update_environment_preset(preset_name: String) -> void:
	_env_preset = preset_name
	if telemetry_env_label != null:
		telemetry_env_label.text = "Env: %s [F4]" % _env_preset


## Updates the active camera perspective readout (`FPS` or `TPS`).
func update_view_mode(mode_name: String) -> void:
	_view_mode_name = mode_name
	_refresh_stance_labels()


## Updates the active character posture readout (`STAND` or `CROUCH`).
func update_posture(posture_name: String) -> void:
	_posture_name = posture_name
	_refresh_stance_labels()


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


## Flashes the crosshair accent color when a hit lands on an enemy or practice target.
func on_hit_confirmed(is_target: bool) -> void:
	if not is_target:
		return
	_hit_marker_timer = hit_marker_duration
	_set_crosshair_color(Color(1.0, 0.3, 0.2, 1.0))


## Shows the death/restart overlay and hides the center crosshair.
func show_death_overlay() -> void:
	if death_overlay != null:
		death_overlay.visible = true
	if crosshair_root != null:
		crosshair_root.visible = false


## Hides the death/restart overlay and restores the center crosshair.
func hide_death_overlay() -> void:
	if death_overlay != null:
		death_overlay.visible = false
	if crosshair_root != null:
		crosshair_root.visible = true


## Toggles visibility of the top-left FPS, frame-time, and enemy telemetry overlay.
func toggle_telemetry() -> void:
	if telemetry_panel != null:
		telemetry_panel.visible = not telemetry_panel.visible


func _refresh_stance_labels() -> void:
	if stance_label != null:
		stance_label.text = "%s [V]  |  %s [C]" % [_view_mode_name, _posture_name]
	if telemetry_view_label != null:
		telemetry_view_label.text = "View: %s [V] | %s" % [_view_mode_name, _posture_name]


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
