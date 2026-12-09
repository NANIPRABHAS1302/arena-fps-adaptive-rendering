class_name GearHUDWidget
extends Control
## Compact HUD sub-widget displaying Tactical Credits, Vest/Helmet tiers,
## active Throwable & count, drink buff timers, consumable channel progress,
## and decaying client-side Flashbang whiteout overlay.

const ROMAN: Array[String] = ["0", "I", "II", "III"]

@onready var credits_label: Label = $TacticalBar/Margin/HBox/CreditsLabel
@onready var gear_label: Label = $TacticalBar/Margin/HBox/GearLabel
@onready var throwable_label: Label = $TacticalBar/Margin/HBox/ThrowableLabel
@onready var buff_label: Label = $TacticalBar/Margin/HBox/BuffLabel
@onready var use_panel: PanelContainer = $UseProgressPanel
@onready var use_label: Label = $UseProgressPanel/Margin/VBox/UseLabel
@onready var use_bar: ProgressBar = $UseProgressPanel/Margin/VBox/UseBar
@onready var flash_overlay: ColorRect = $FlashbangOverlay

var _flash_alpha: float = 0.0


## Connects EventBus gear, throwable, credits, consumable buff, and flashbang signals.
func _ready() -> void:
	if use_panel != null:
		use_panel.visible = false
	if flash_overlay != null:
		flash_overlay.color = Color(1.0, 1.0, 1.0, 0.0)
	if not EventBus.credits_changed.is_connected(_on_credits_changed):
		EventBus.credits_changed.connect(_on_credits_changed)
	if not EventBus.gear_tier_changed.is_connected(_on_gear_tier_changed):
		EventBus.gear_tier_changed.connect(_on_gear_tier_changed)
	if not EventBus.throwable_state_changed.is_connected(_on_throwable_changed):
		EventBus.throwable_state_changed.connect(_on_throwable_changed)
	if not EventBus.consumable_buff_changed.is_connected(_on_buff_changed):
		EventBus.consumable_buff_changed.connect(_on_buff_changed)
	if not EventBus.flashbang_triggered.is_connected(_on_flashbang_triggered):
		EventBus.flashbang_triggered.connect(_on_flashbang_triggered)


## Smoothly decays the Light Bomb / Flashbang whiteout screen overlay each frame.
func _process(delta: float) -> void:
	if _flash_alpha <= 0.0 or flash_overlay == null:
		return
	_flash_alpha = maxf(0.0, _flash_alpha - delta * 0.42)
	flash_overlay.color = Color(1.0, 1.0, 1.0, _flash_alpha)


func _on_credits_changed(current_credits: int, _delta: int) -> void:
	if credits_label != null:
		credits_label.text = "%d CR [B]" % current_credits


func _on_gear_tier_changed(
	vest_lvl: int, vest_dur: int, _vest_max: int,
	helm_lvl: int, helm_dur: int, _helm_max: int
) -> void:
	if gear_label != null:
		var v_str: String = "V-%s(%d)" % [ROMAN[clampi(vest_lvl, 0, 3)], vest_dur]
		var h_str: String = "H-%s(%d)" % [ROMAN[clampi(helm_lvl, 0, 3)], helm_dur]
		gear_label.text = "%s | %s" % [v_str, h_str]


func _on_throwable_changed(active_name: String, active_count: int, is_armed: bool) -> void:
	if throwable_label != null:
		var tag: String = "[5 ARMED]" if is_armed else "[Q]"
		throwable_label.text = "%s %s x%d [T]" % [tag, active_name, active_count]
		throwable_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.58, 0.25, 1.0) if is_armed else Color(0.95, 0.88, 0.65, 1.0)
		)


func _on_buff_changed(
	energy_left: float, cool_left: float, use_progress: float, use_name: String
) -> void:
	if buff_label != null:
		var parts: PackedStringArray = PackedStringArray()
		if energy_left > 0.05:
			parts.append("SPD %.1fs" % energy_left)
		if cool_left > 0.05:
			parts.append("COOL %.1fs" % cool_left)
		buff_label.text = " | ".join(parts) if not parts.is_empty() else "[H] Heal"

	if use_panel != null:
		var active_use: bool = not use_name.is_empty() and use_progress < 1.0
		use_panel.visible = active_use
		if active_use:
			if use_label != null:
				use_label.text = "Using %s..." % use_name
			if use_bar != null:
				use_bar.value = use_progress * 100.0


func _on_flashbang_triggered(intensity: float) -> void:
	_flash_alpha = maxf(_flash_alpha, clampf(intensity * 0.96, 0.25, 0.96))
	if flash_overlay != null:
		flash_overlay.color = Color(1.0, 1.0, 1.0, _flash_alpha)
