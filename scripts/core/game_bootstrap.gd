class_name GameBootstrap
extends Node
## Initializes ARENA X core services, verifies `MatchRules`, boots `SessionCoordinator`,
## and manages safe transitions to the active entry scene without breaking `scenes/main.tscn`.

signal bootstrap_completed(rules: MatchRules)

@export var default_rules: MatchRules
@export var active_entry_scene_path: String = "res://scenes/main.tscn"
@export var auto_start_session: bool = true
@export var fill_offline_bot_slots: bool = false
@export var local_player_name: String = "Player 1"

var _active_rules: MatchRules = null
var _initialized: bool = false


## Runs core service initialization on startup.
func _ready() -> void:
	initialize_core()


## Verifies core autoloads and MatchRules, configures SessionCoordinator, and activates session.
func initialize_core() -> bool:
	if _initialized:
		return true

	_active_rules = default_rules if default_rules != null else MatchRules.create_default()
	var validation_errors: PackedStringArray = _active_rules.validate()
	if not validation_errors.is_empty():
		push_error("GameBootstrap MatchRules validation failed: %s" % ", ".join(validation_errors))
		return false

	if not ResourceLoader.exists(active_entry_scene_path):
		push_error("GameBootstrap entry scene missing: %s" % active_entry_scene_path)
		return false

	var configured: bool = SessionCoordinator.configure_session(_active_rules, "LOCAL")
	if not configured:
		return false

	SessionCoordinator.allocate_slot("local_player", local_player_name, false, 0)
	if fill_offline_bot_slots and _active_rules.is_local_authority():
		SessionCoordinator.fill_remaining_slots_with_bots()

	if auto_start_session:
		SessionCoordinator.transition_to(SessionCoordinator.MatchState.LOADING)
		SessionCoordinator.transition_to(SessionCoordinator.MatchState.IN_MATCH)

	_initialized = true
	bootstrap_completed.emit(_active_rules)
	return true


## Loads the requested entry scene (defaults to `active_entry_scene_path`) cleanly.
func load_entry_scene(scene_path: String = "") -> Error:
	var target_path: String = scene_path if not scene_path.is_empty() else active_entry_scene_path
	if not ResourceLoader.exists(target_path):
		push_error("GameBootstrap cannot load missing scene: %s" % target_path)
		return ERR_FILE_NOT_FOUND
	if SessionCoordinator.get_state() == SessionCoordinator.MatchState.LOBBY:
		SessionCoordinator.transition_to(SessionCoordinator.MatchState.LOADING)
	return get_tree().change_scene_to_file(target_path)


## Returns the validated MatchRules resource active for this session.
func get_active_rules() -> MatchRules:
	return _active_rules


## Returns true once core services and session bootstrap have succeeded.
func is_initialized() -> bool:
	return _initialized
