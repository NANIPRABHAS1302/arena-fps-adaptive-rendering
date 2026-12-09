extends Node
## Central match lifecycle and participant slot coordinator (`SessionCoordinator` autoload).
## Manages `LOBBY -> LOADING -> IN_MATCH -> POST_MATCH` transitions, up to 10 participant
## slots across Solo/Duo/Squad teams, and decoupled room/session metadata.

enum MatchState { LOBBY, LOADING, IN_MATCH, POST_MATCH }

const MAX_SLOTS: int = MatchRules.HARD_MAX_PARTICIPANTS
const STATE_NAMES: Array[String] = ["LOBBY", "LOADING", "IN_MATCH", "POST_MATCH"]

var _state: MatchState = MatchState.LOBBY
var _rules: MatchRules = null
var _room_code: String = ""
var _slots: Array[Dictionary] = []
var _match_rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Initializes default Offline Solo match rules on startup.
func _ready() -> void:
	if _rules == null:
		configure_session(MatchRules.create_default(), "LOCAL")


## Validates and applies `MatchRules`, resets participant slots, and enters `LOBBY`.
func configure_session(rules: MatchRules, room_code: String = "") -> bool:
	if rules == null:
		push_error("SessionCoordinator.configure_session received null MatchRules.")
		return false

	var validation_errors: PackedStringArray = rules.validate()
	if not validation_errors.is_empty():
		push_error("Invalid MatchRules: %s" % ", ".join(validation_errors))
		return false

	var prev_name: String = get_state_name()
	_rules = rules
	_room_code = room_code.strip_edges() if not room_code.strip_edges().is_empty() else "LOCAL"
	_slots.clear()
	_match_rng = _rules.create_rng()
	_state = MatchState.LOBBY

	EventBus.emit_session_configured(
		_rules.get_team_mode_name(),
		_rules.get_connectivity_mode_name(),
		_rules.benchmark_seed if _rules.use_deterministic_seed else -1
	)
	if prev_name != get_state_name():
		EventBus.emit_match_state(prev_name, get_state_name())
	return true


## Allocates a participant slot (0..9) with balanced team assignment; returns slot index or `-1`.
func allocate_slot(
	participant_id: String,
	display_name: String,
	is_bot: bool = false,
	preferred_team: int = -1
) -> int:
	if _rules == null or participant_id.strip_edges().is_empty():
		return -1
	if _find_slot_index(participant_id) != -1:
		return _find_slot_index(participant_id)

	var capacity: int = mini(_rules.max_participants, MAX_SLOTS)
	if _slots.size() >= capacity:
		return -1

	var slot_index: int = _slots.size()
	var team_id: int = _resolve_team_id(preferred_team)
	var slot_entry: Dictionary = {
		"slot_index": slot_index,
		"team_id": team_id,
		"participant_id": participant_id,
		"display_name": display_name,
		"is_bot": is_bot,
		"is_ready": is_bot,
		"is_alive": true,
	}
	_slots.append(slot_entry)
	EventBus.slot_allocated.emit(slot_index, team_id, participant_id, is_bot)
	return slot_index


## Releases an allocated participant slot by `participant_id`.
func release_slot(participant_id: String) -> bool:
	var idx: int = _find_slot_index(participant_id)
	if idx == -1:
		return false
	var released_slot: Dictionary = _slots[idx]
	var released_index: int = released_slot["slot_index"]
	_slots.remove_at(idx)
	_reindex_slots()
	EventBus.slot_released.emit(released_index, participant_id)
	return true


## Fills remaining unoccupied participant slots with AI bot entries up to `max_participants`.
func fill_remaining_slots_with_bots() -> int:
	if _rules == null:
		return 0
	var capacity: int = mini(_rules.max_participants, MAX_SLOTS)
	var added: int = 0
	var bot_number: int = 1
	while _slots.size() < capacity:
		var bot_id: String = "bot_%02d" % bot_number
		if _find_slot_index(bot_id) == -1:
			var allocated: int = allocate_slot(bot_id, "Bot %02d" % bot_number, true)
			if allocated >= 0:
				added += 1
		bot_number += 1
	return added


## Transitions match lifecycle state if the transition is permitted and emits EventBus signal.
func transition_to(next_state: MatchState) -> bool:
	if next_state == _state:
		return true
	if not _is_transition_allowed(_state, next_state):
		push_warning(
			"SessionCoordinator blocked invalid transition %s -> %s"
			% [STATE_NAMES[_state], STATE_NAMES[next_state]]
		)
		return false

	var previous_name: String = STATE_NAMES[_state]
	_state = next_state
	var next_name: String = STATE_NAMES[_state]
	EventBus.emit_match_state(previous_name, next_name)
	return true


## Returns the current MatchState enum value.
func get_state() -> MatchState:
	return _state


## Returns the current match lifecycle state name (`LOBBY`, `LOADING`, `IN_MATCH`, `POST_MATCH`).
func get_state_name() -> String:
	return STATE_NAMES[_state]


## Returns the active validated `MatchRules` resource.
func get_rules() -> MatchRules:
	return _rules


## Returns the decoupled room/session code metadata string.
func get_room_code() -> String:
	return _room_code


## Returns a shallow copy of the allocated participant slot records.
func get_slots() -> Array[Dictionary]:
	var copy_slots: Array[Dictionary] = []
	for entry: Dictionary in _slots:
		copy_slots.append(entry.duplicate())
	return copy_slots


## Returns the count of currently allocated participant slots.
func get_participant_count() -> int:
	return _slots.size()


## Returns true while the session is actively in `IN_MATCH`.
func is_in_match() -> bool:
	return _state == MatchState.IN_MATCH


## Returns the session-scoped deterministic RandomNumberGenerator.
func get_match_rng() -> RandomNumberGenerator:
	return _match_rng


func _is_transition_allowed(from_state: MatchState, to_state: MatchState) -> bool:
	if from_state == MatchState.LOBBY:
		return to_state == MatchState.LOADING
	if from_state == MatchState.LOADING:
		return to_state == MatchState.IN_MATCH or to_state == MatchState.LOBBY
	if from_state == MatchState.IN_MATCH:
		return to_state == MatchState.POST_MATCH or to_state == MatchState.LOBBY
	return to_state == MatchState.LOBBY


func _resolve_team_id(preferred_team: int) -> int:
	var team_count: int = _rules.get_team_count()
	var team_size: int = _rules.get_team_size()
	if preferred_team >= 0 and preferred_team < team_count:
		if _count_team_members(preferred_team) < team_size:
			return preferred_team

	var best_team: int = 0
	var lowest_members: int = MAX_SLOTS + 1
	var t: int = 0
	while t < team_count:
		var count: int = _count_team_members(t)
		if count < team_size and count < lowest_members:
			lowest_members = count
			best_team = t
		t += 1
	return best_team


func _count_team_members(team_id: int) -> int:
	var count: int = 0
	for entry: Dictionary in _slots:
		var entry_team: int = entry["team_id"]
		if entry_team == team_id:
			count += 1
	return count


func _find_slot_index(participant_id: String) -> int:
	var i: int = 0
	while i < _slots.size():
		var current_id: String = _slots[i]["participant_id"]
		if current_id == participant_id:
			return i
		i += 1
	return -1


func _reindex_slots() -> void:
	var i: int = 0
	while i < _slots.size():
		_slots[i]["slot_index"] = i
		i += 1
