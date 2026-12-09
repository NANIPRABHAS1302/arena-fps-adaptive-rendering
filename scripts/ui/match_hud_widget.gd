class_name MatchHUDWidget
extends Control
## Standalone HUD sub-widget for Grassland 10-slot matches displaying live mode,
## alive participants/teams, kills, Duo/Squad ally HP badges, and fading Kill Feed.

const MAX_FEED_ENTRIES: int = 4
const FEED_LIFETIME_SEC: float = 6.5

@onready var match_pill: PanelContainer = $MatchStatusPill
@onready var match_label: Label = $MatchStatusPill/Margin/MatchLabel
@onready var ally_panel: PanelContainer = $AllyStatusPanel
@onready var ally_box: VBoxContainer = $AllyStatusPanel/Margin/AllyBox
@onready var kill_feed_box: VBoxContainer = $KillFeedBox

var _is_match_active: bool = false
var _feed_entries: Array[Dictionary] = []
var _ally_refresh_acc: float = 0.0


## Hides widgets until a Grassland match activates and connects EventBus signals.
func _ready() -> void:
	if match_pill != null:
		match_pill.visible = false
	if ally_panel != null:
		ally_panel.visible = false
	if not EventBus.match_hud_updated.is_connected(_on_match_hud_updated):
		EventBus.match_hud_updated.connect(_on_match_hud_updated)
	if not EventBus.bot_eliminated.is_connected(_on_bot_eliminated):
		EventBus.bot_eliminated.connect(_on_bot_eliminated)


## Updates kill feed entry fade timers and refreshes Duo/Squad ally HP badges.
func _process(delta: float) -> void:
	_step_kill_feed(delta)
	if not _is_match_active:
		return
	_ally_refresh_acc += delta
	if _ally_refresh_acc >= 0.25:
		_ally_refresh_acc = 0.0
		_refresh_ally_badges()


func _on_match_hud_updated(
	mode_name: String, alive_count: int, total_count: int,
	alive_teams: int, player_kills: int, is_active: bool
) -> void:
	_is_match_active = is_active
	if match_pill != null:
		match_pill.visible = is_active
	if not is_active:
		if ally_panel != null:
			ally_panel.visible = false
		_clear_kill_feed()
		return
	if match_label != null:
		match_label.text = "MODE: %s  |  ALIVE: %d/%d  |  TEAMS: %d  |  KILLS: %d  [F9]" % [
			mode_name, alive_count, total_count, alive_teams, player_kills
		]
	_refresh_ally_badges()


func _on_bot_eliminated(_bot_id: String, callsign: String, killer_name: String, team_id: int) -> void:
	if not _is_match_active or kill_feed_box == null:
		return
	var text: String = "%s eliminated %s" % [killer_name, callsign]
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 12)
	var col: Color = (
		Color(0.32, 0.96, 0.58, 1.0)
		if killer_name == "You"
		else (Color(0.42, 0.86, 1.0, 1.0) if team_id == 0 else Color(1.0, 0.72, 0.52, 1.0))
	)
	lbl.add_theme_color_override("font_color", col)
	kill_feed_box.add_child(lbl)
	_feed_entries.append({"label": lbl, "age": 0.0})

	while _feed_entries.size() > MAX_FEED_ENTRIES:
		var oldest: Dictionary = _feed_entries.pop_front()
		var old_lbl: Label = oldest["label"] as Label
		if old_lbl != null and is_instance_valid(old_lbl):
			old_lbl.queue_free()


func _step_kill_feed(delta: float) -> void:
	var i: int = _feed_entries.size() - 1
	while i >= 0:
		var entry: Dictionary = _feed_entries[i]
		var age: float = float(entry["age"]) + delta
		entry["age"] = age
		var lbl: Label = entry["label"] as Label
		if lbl == null or not is_instance_valid(lbl) or age >= FEED_LIFETIME_SEC:
			if lbl != null and is_instance_valid(lbl):
				lbl.queue_free()
			_feed_entries.remove_at(i)
		elif age > FEED_LIFETIME_SEC - 1.5:
			lbl.modulate.a = clampf((FEED_LIFETIME_SEC - age) / 1.5, 0.0, 1.0)
		i -= 1


func _refresh_ally_badges() -> void:
	if ally_panel == null or ally_box == null:
		return
	var allies: Array[TacticalBot] = []
	for node: Node in get_tree().get_nodes_in_group(&"tactical_bots"):
		if node is TacticalBot:
			var bot: TacticalBot = node as TacticalBot
			if bot.is_player_teammate and bot.is_alive():
				allies.append(bot)

	ally_panel.visible = not allies.is_empty()
	if allies.is_empty():
		return
	for child: Node in ally_box.get_children():
		child.queue_free()
	for ally: TacticalBot in allies:
		var lbl: Label = Label.new()
		lbl.text = "● %s  %d HP" % [ally.callsign, int(roundf(ally.get_health()))]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 1.0))
		ally_box.add_child(lbl)


func _clear_kill_feed() -> void:
	for entry: Dictionary in _feed_entries:
		var lbl: Label = entry["label"] as Label
		if lbl != null and is_instance_valid(lbl):
			lbl.queue_free()
	_feed_entries.clear()
