class_name MatchOverlay
extends Control
## Match Mode Switcher (`F9`) and Post-Match Summary overlay (`PROCESS_MODE_ALWAYS`).
## Lets the player pick SOLO (10x1), DUO (5x2), or SQUAD (2x5) with deterministic Seed,
## and automatically presents Final Placement, Kills, and Survival Time on match end.

@onready var title_label: Label = $Panel/Margin/VBox/TitleLabel
@onready var summary_box: VBoxContainer = $Panel/Margin/VBox/SummaryBox
@onready var placement_label: Label = $Panel/Margin/VBox/SummaryBox/PlacementLabel
@onready var stats_label: Label = $Panel/Margin/VBox/SummaryBox/StatsLabel
@onready var solo_btn: Button = $Panel/Margin/VBox/ModeRow/SoloBtn
@onready var duo_btn: Button = $Panel/Margin/VBox/ModeRow/DuoBtn
@onready var squad_btn: Button = $Panel/Margin/VBox/ModeRow/SquadBtn
@onready var map_option: OptionButton = get_node_or_null("Panel/Margin/VBox/SeedRow/MapOption") as OptionButton
@onready var seed_spin: SpinBox = $Panel/Margin/VBox/SeedRow/SeedSpin
@onready var start_btn: Button = $Panel/Margin/VBox/ActionsRow/StartBtn
@onready var lan_btn: Button = get_node_or_null("Panel/Margin/VBox/ActionsRow/LanBtn") as Button
@onready var close_btn: Button = $Panel/Margin/VBox/ActionsRow/CloseBtn

var _selected_mode: MatchRules.TeamMode = MatchRules.TeamMode.SOLO
var _is_post_match: bool = false


## Initializes hidden overlay, connects UI buttons and EventBus match_finished signal.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if summary_box != null:
		summary_box.visible = false
	if solo_btn != null:
		solo_btn.pressed.connect(func() -> void: _select_mode(MatchRules.TeamMode.SOLO))
	if duo_btn != null:
		duo_btn.pressed.connect(func() -> void: _select_mode(MatchRules.TeamMode.DUO))
	if squad_btn != null:
		squad_btn.pressed.connect(func() -> void: _select_mode(MatchRules.TeamMode.SQUAD))
	if map_option != null and map_option.item_count == 0:
		var labels: Array[String] = BiomePresets.get_all_labels()
		for i: int in range(labels.size()):
			map_option.add_item(labels[i], i)
	if start_btn != null:
		start_btn.pressed.connect(_on_start_pressed)
	if lan_btn != null:
		lan_btn.pressed.connect(_on_lan_pressed)
	if close_btn != null:
		close_btn.pressed.connect(func() -> void: set_overlay_open(false))
	if not EventBus.match_finished.is_connected(_on_match_finished):
		EventBus.match_finished.connect(_on_match_finished)
	_refresh_mode_buttons()


## Toggles the Match Setup overlay on `F9` (`toggle_match_menu`) or closes on `Esc`.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_match_menu"):
		_is_post_match = false
		if summary_box != null:
			summary_box.visible = false
		if title_label != null:
			title_label.text = "ARENA X — 10-SLOT MATCH SETUP  [F9]"
		if start_btn != null:
			start_btn.text = "Start New Match"
		set_overlay_open(not visible)
		get_viewport().set_input_as_handled()
		return
	if visible and not _is_post_match and event.is_action_pressed(&"ui_cancel"):
		set_overlay_open(false)
		get_viewport().set_input_as_handled()


## Opens or closes the overlay, pausing/unpausing gameplay and managing mouse cursor capture.
func set_overlay_open(open: bool) -> void:
	visible = open
	get_tree().paused = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if close_btn != null:
		close_btn.visible = not _is_post_match
	_refresh_mode_buttons()


func _select_mode(mode: MatchRules.TeamMode) -> void:
	_selected_mode = mode
	_refresh_mode_buttons()


func _refresh_mode_buttons() -> void:
	if solo_btn != null:
		solo_btn.text = "[SOLO 10x1]" if _selected_mode == MatchRules.TeamMode.SOLO else "SOLO (10x1)"
	if duo_btn != null:
		duo_btn.text = "[DUO 5x2]" if _selected_mode == MatchRules.TeamMode.DUO else "DUO (5x2)"
	if squad_btn != null:
		squad_btn.text = "[SQUAD 2x5]" if _selected_mode == MatchRules.TeamMode.SQUAD else "SQUAD (2x5)"


func _on_start_pressed() -> void:
	var seed_val: int = int(seed_spin.value) if seed_spin != null else 42
	var ids: Array[String] = BiomePresets.get_all_ids()
	var map_idx: int = map_option.selected if (map_option != null and map_option.selected >= 0) else 0
	var chosen_map: String = ids[clampi(map_idx, 0, ids.size() - 1)]
	_is_post_match = false
	set_overlay_open(false)
	var main_ctrl: MapController = get_tree().current_scene as MapController
	if main_ctrl != null:
		main_ctrl.select_map_and_start(chosen_map, _selected_mode, seed_val)
	else:
		EventBus.emit_match_restart(int(_selected_mode), seed_val)


func _on_lan_pressed() -> void:
	_is_post_match = false
	set_overlay_open(false)
	var parent_node: Node = get_parent()
	if parent_node != null:
		var lan_ui: LANLobbyOverlay = parent_node.get_node_or_null("LANLobbyOverlay") as LANLobbyOverlay
		if lan_ui != null:
			lan_ui.set_overlay_open(true)


func _on_match_finished(
	is_victory: bool, placement: int, total_teams: int,
	kills: int, survival_sec: float, mode_name: String
) -> void:
	_is_post_match = true
	if title_label != null:
		title_label.text = "MATCH COMPLETE — %s" % mode_name
	if summary_box != null:
		summary_box.visible = true
	if placement_label != null:
		placement_label.text = "#1 VICTORY ROYALE!" if is_victory else "#%d / %d ELIMINATED" % [placement, total_teams]
		placement_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.86, 0.28, 1.0) if is_victory else Color(1.0, 0.36, 0.32, 1.0)
		)
	if stats_label != null:
		var mins: int = int(survival_sec) / 60
		var secs: int = int(survival_sec) % 60
		stats_label.text = "Eliminations: %d   |   Survival Time: %02d:%02d   |   Mode: %s" % [
			kills, mins, secs, mode_name
		]
	if start_btn != null:
		start_btn.text = "Play Again / Switch Mode"
	set_overlay_open(true)
