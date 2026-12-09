class_name GameHUD
extends CanvasLayer
## First-person/third-person HUD displaying dynamic ADS crosshair, HP/Armor vitals,
## wave/alive counts, active weapon/attachments/slots, interact prompt, and F3 telemetry.

@export var player_path: NodePath
@export var weapon_path: NodePath
@export var spawner_path: NodePath
@export var environment_manager_path: NodePath
@export var crosshair_recovery_speed: float = 14.0
@export var hit_marker_duration: float = 0.14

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
@onready var armor_label: Label = $Root/StatsPanel/Margin/VBox/ArmorLabel
@onready var armor_bar: ProgressBar = $Root/StatsPanel/Margin/VBox/ArmorBar
@onready var score_label: Label = $Root/StatsPanel/Margin/VBox/ScoreLabel
@onready var stance_label: Label = $Root/StatsPanel/Margin/VBox/StanceLabel
@onready var weapon_name_label: Label = $Root/WeaponPanel/Margin/VBox/WeaponNameLabel
@onready var ammo_label: Label = $Root/WeaponPanel/Margin/VBox/AmmoLabel
@onready var attachments_label: Label = $Root/WeaponPanel/Margin/VBox/AttachmentsLabel
@onready var slots_label: Label = $Root/WeaponPanel/Margin/VBox/SlotsLabel
@onready var interact_panel: PanelContainer = $Root/InteractPrompt
@onready var interact_label: Label = $Root/InteractPrompt/Margin/PromptLabel
@onready var crosshair_root: Control = $Root/Crosshair
@onready var crosshair_center: ColorRect = $Root/Crosshair/CenterDot
@onready var crosshair_top: ColorRect = $Root/Crosshair/TopBar
@onready var crosshair_bottom: ColorRect = $Root/Crosshair/BottomBar
@onready var crosshair_left: ColorRect = $Root/Crosshair/LeftBar
@onready var crosshair_right: ColorRect = $Root/Crosshair/RightBar
@onready var death_overlay: ColorRect = $Root/DeathOverlay
@onready var inventory_overlay: InventoryOverlay = $Root/InventoryOverlay
@onready var minimap_widget: MinimapWidget = $Root/MinimapPanel
@onready var tactical_shop: TacticalShopOverlay = $Root/TacticalShopOverlay

var _base_crosshair_gap: float = 5.8
var _current_crosshair_gap: float = 5.8
var _is_ads: bool = false
var _hit_marker_timer: float = 0.0
var _alive_enemies: int = 0
var _max_enemies: int = EnemySpawner.MAX_ACTIVE_ENEMIES
var _env_preset: String = EnvironmentManager.PRESET_CLEAR
var _view_mode_name: String = "FPS"
var _posture_name: String = "STAND"

## Resolves bound scene nodes and initializes HUD panels and overlays.
func _ready() -> void:
	death_overlay.visible = false
	interact_panel.visible = false
	_update_crosshair_geometry()
	bind_sources(
		get_node_or_null(player_path) as PlayerController,
		get_node_or_null(weapon_path) as WeaponSystem,
		get_node_or_null(spawner_path) as EnemySpawner,
		get_node_or_null(environment_manager_path) as EnvironmentManager
	)

## Toggles the top-left live telemetry panel when `toggle_hud` (F3) is pressed.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hud"):
		toggle_telemetry()

## Updates live FPS, frame time in ms, enemy/env telemetry, and ADS crosshair recovery.
func _process(delta: float) -> void:
	if telemetry_panel.visible:
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
		frame_time_label.text = "Frame: %.2f ms" % (delta * 1000.0)
		telemetry_enemies_label.text = "Enemies: %d / %d" % [_alive_enemies, _max_enemies]
		telemetry_env_label.text = "Env: %s [F4]" % _env_preset

	var target_gap: float = maxf(2.6, _base_crosshair_gap * (0.48 if _is_ads else 1.0))
	_current_crosshair_gap = lerpf(
		_current_crosshair_gap, target_gap, clampf(crosshair_recovery_speed * delta, 0.0, 1.0)
	)
	if _hit_marker_timer > 0.0:
		_hit_marker_timer = maxf(0.0, _hit_marker_timer - delta)
		if _hit_marker_timer <= 0.0:
			_set_crosshair_color(Color(0.95, 0.98, 1.0, 0.92))
	_update_crosshair_geometry()

## Connects HUD widgets and InventoryOverlay to player, weapon, spawner, and environment.
func bind_sources(
	player: PlayerController,
	weapon: WeaponSystem,
	spawner: EnemySpawner = null,
	env_manager: EnvironmentManager = null
) -> void:
	_connect_event_bus()
	if player != null:
		player.health_changed.connect(update_health)
		player.armor_changed.connect(update_armor)
		player.died.connect(show_death_overlay)
		player.respawned.connect(hide_death_overlay)
		update_health(player.get_health(), player.get_max_health())
		update_armor(player.get_armor(), player.get_max_armor())
		if player.camera_rig != null:
			update_view_mode(player.camera_rig.get_view_mode_name())
		if player.state_machine != null:
			update_posture(player.state_machine.get_posture_name())
		if player.inventory != null:
			update_active_slot(player.inventory.get_active_slot(), player.inventory.get_active_weapon())
			update_attachments(player.inventory.get_active_slot(), player.inventory.get_active_attachment_summary())
			inventory_overlay.bind(player, player.inventory)
		if minimap_widget != null:
			minimap_widget.bind_player(player)
		if tactical_shop != null:
			tactical_shop.bind(player)

	if weapon != null:
		weapon.weapon_changed.connect(update_weapon)
		weapon.ammo_changed.connect(update_ammo)
		weapon.score_changed.connect(update_score)
		weapon.fired.connect(on_weapon_fired)
		weapon.hit_confirmed.connect(on_hit_confirmed)
		_base_crosshair_gap = _spread_to_gap(weapon.get_active_spread_degrees())
		_current_crosshair_gap = _base_crosshair_gap
		weapon.emit_state()

	if spawner != null:
		spawner.wave_changed.connect(update_wave)
		spawner.alive_count_changed.connect(update_alive_enemies)
		update_wave(spawner.get_current_wave())
		update_alive_enemies(spawner.get_alive_count(), EnemySpawner.MAX_ACTIVE_ENEMIES)

	if env_manager != null:
		env_manager.preset_changed.connect(update_environment_preset)
		update_environment_preset(env_manager.get_current_preset())

## Updates health label and progress bar.
func update_health(current_health: int, maximum_health: int) -> void:
	health_label.text = "HP %d / %d" % [current_health, maximum_health]
	health_bar.max_value = float(maximum_health)
	health_bar.value = float(current_health)

## Updates armor durability label and progress bar.
func update_armor(current_armor: int, maximum_armor: int) -> void:
	armor_label.text = "ARMOR %d / %d" % [current_armor, maximum_armor]
	armor_bar.max_value = float(maximum_armor)
	armor_bar.value = float(current_armor)

## Updates wave number on the top-center HUD.
func update_wave(wave_number: int) -> void:
	wave_label.text = "WAVE %d" % wave_number

## Updates active enemy count on HUD and F3 telemetry.
func update_alive_enemies(alive_count: int, max_enemies: int) -> void:
	_alive_enemies = alive_count
	_max_enemies = max_enemies
	alive_label.text = "ALIVE %d / %d" % [alive_count, max_enemies]
	telemetry_enemies_label.text = "Enemies: %d / %d" % [alive_count, max_enemies]

## Updates active environment preset label in F3 telemetry.
func update_environment_preset(preset_name: String) -> void:
	_env_preset = preset_name
	telemetry_env_label.text = "Env: %s [F4]" % _env_preset

## Updates camera perspective readout (`FPS` / `TPS`).
func update_view_mode(mode_name: String) -> void:
	_view_mode_name = mode_name
	_refresh_stance_labels()

## Updates character posture readout (`STAND` / `CROUCH`).
func update_posture(posture_name: String) -> void:
	_posture_name = posture_name
	_refresh_stance_labels()

## Updates compact active weapon slot indicator (`[1] [2] [3] [4]`).
func update_active_slot(slot_index: int, _weapon_item: Resource) -> void:
	var tokens: PackedStringArray = PackedStringArray()
	var i: int = 0
	while i < InventoryComponent.SLOT_COUNT:
		tokens.append("[%d]" % (i + 1) if i == slot_index else " %d " % (i + 1))
		i += 1
	slots_label.text = "Slots: " + " ".join(tokens)

## Updates active weapon attachment badge summary on the weapon panel.
func update_attachments(_slot_index: int, summary: String) -> void:
	attachments_label.text = "Mods: %s" % summary

## Updates ADS state to tighten or relax the center dynamic crosshair.
func update_ads_state(is_ads: bool) -> void:
	_is_ads = is_ads

## Shows or hides the compact world loot interaction prompt.
func update_interact_prompt(prompt_text: String) -> void:
	var has_text: bool = not prompt_text.is_empty()
	interact_panel.visible = has_text
	if has_text:
		interact_label.text = prompt_text

## Updates equipped weapon name and baseline crosshair gap.
func update_weapon(weapon_name: String, mag_ammo: int, mag_size: int, reserve_ammo: int) -> void:
	weapon_name_label.text = weapon_name
	_base_crosshair_gap = 14.4 if weapon_name == "Shotgun" else 5.8
	update_ammo(mag_ammo, mag_size, reserve_ammo, false)

## Updates magazine/reserve ammo readout or melee indicator.
func update_ammo(mag_ammo: int, mag_size: int, reserve_ammo: int, is_reloading: bool) -> void:
	if mag_size <= 0:
		ammo_label.text = "MELEE"
	elif is_reloading:
		ammo_label.text = "RELOADING... (%d / %d)" % [mag_ammo, reserve_ammo]
	else:
		ammo_label.text = "%d / %d  (Max %d)" % [mag_ammo, reserve_ammo, mag_size]

## Updates score readout.
func update_score(total_score: int, _delta_score: int) -> void:
	score_label.text = "SCORE %d" % total_score

## Expands crosshair dynamically when firing.
func on_weapon_fired(recoil_kick: float, spread_degrees: float) -> void:
	_base_crosshair_gap = _spread_to_gap(spread_degrees)
	var ads_scale: float = 0.55 if _is_ads else 1.0
	_current_crosshair_gap = minf(_base_crosshair_gap * ads_scale + recoil_kick, 44.0)

## Flashes crosshair red briefly on confirmed combat hit.
func on_hit_confirmed(is_target: bool) -> void:
	if is_target and _hit_marker_timer <= 0.0:
		_hit_marker_timer = hit_marker_duration
		_set_crosshair_color(Color(1.0, 0.3, 0.2, 1.0))

## Flashes crosshair bright gold when DamagePipeline registers a headshot hit.
func on_damage_dealt(_target_name: String, _damage: float, is_headshot: bool) -> void:
	_hit_marker_timer = hit_marker_duration
	_set_crosshair_color(Color(1.0, 0.85, 0.2, 1.0) if is_headshot else Color(1.0, 0.3, 0.2, 1.0))

## Shows the death overlay and hides crosshair and inventory overlay.
func show_death_overlay() -> void:
	death_overlay.visible = true
	crosshair_root.visible = false
	inventory_overlay.set_overlay_open(false)
	if tactical_shop != null:
		tactical_shop.set_shop_open(false)

## Hides the death overlay and restores the center crosshair.
func hide_death_overlay() -> void:
	death_overlay.visible = false
	crosshair_root.visible = true

## Toggles visibility of the top-left F3 telemetry overlay.
func toggle_telemetry() -> void:
	telemetry_panel.visible = not telemetry_panel.visible

func _connect_event_bus() -> void:
	if not EventBus.player_view_mode_changed.is_connected(update_view_mode):
		EventBus.player_view_mode_changed.connect(update_view_mode)
	if not EventBus.player_posture_changed.is_connected(update_posture):
		EventBus.player_posture_changed.connect(update_posture)
	if not EventBus.active_slot_changed.is_connected(update_active_slot):
		EventBus.active_slot_changed.connect(update_active_slot)
	if not EventBus.interact_prompt_changed.is_connected(update_interact_prompt):
		EventBus.interact_prompt_changed.connect(update_interact_prompt)
	if not EventBus.weapon_attachments_changed.is_connected(update_attachments):
		EventBus.weapon_attachments_changed.connect(update_attachments)
	if not EventBus.ads_state_changed.is_connected(update_ads_state):
		EventBus.ads_state_changed.connect(update_ads_state)
	if not EventBus.damage_dealt.is_connected(on_damage_dealt):
		EventBus.damage_dealt.connect(on_damage_dealt)
	if not EventBus.environment_preset_changed.is_connected(update_environment_preset):
		EventBus.environment_preset_changed.connect(update_environment_preset)
	if not EventBus.player_armor_changed.is_connected(update_armor):
		EventBus.player_armor_changed.connect(update_armor)

func _refresh_stance_labels() -> void:
	stance_label.text = "%s [V]  |  %s [C]" % [_view_mode_name, _posture_name]
	telemetry_view_label.text = "View: %s [V] | %s" % [_view_mode_name, _posture_name]

func _spread_to_gap(spread_degrees: float) -> float:
	return clampf(4.5 + spread_degrees * 2.2, 5.0, 22.0)

func _set_crosshair_color(tint: Color) -> void:
	for rect: ColorRect in [crosshair_center, crosshair_top, crosshair_bottom, crosshair_left, crosshair_right]:
		rect.color = tint

func _update_crosshair_geometry() -> void:
	var gap: float = _current_crosshair_gap
	var bar_len: float = 7.0 if _is_ads else 10.0
	crosshair_center.position = Vector2(-1.0, -1.0)
	crosshair_center.size = Vector2(2.0, 2.0)
	crosshair_top.position = Vector2(-1.0, -(gap + bar_len))
	crosshair_top.size = Vector2(2.0, bar_len)
	crosshair_bottom.position = Vector2(-1.0, gap)
	crosshair_bottom.size = Vector2(2.0, bar_len)
	crosshair_left.position = Vector2(-(gap + bar_len), -1.0)
	crosshair_left.size = Vector2(bar_len, 2.0)
	crosshair_right.position = Vector2(gap, -1.0)
	crosshair_right.size = Vector2(bar_len, 2.0)
