class_name MatchRules
extends Resource
## Configurable match rules resource defining ARENA X team allocation (Solo 10x1,
## Duo 5x2, Squad 2x5), connectivity authority mode, deterministic seed, and target FPS.

enum TeamMode { SOLO, DUO, SQUAD }
enum ConnectivityMode { OFFLINE, LAN, ONLINE }

const HARD_MAX_PARTICIPANTS: int = 10

@export var team_mode: TeamMode = TeamMode.SOLO
@export var connectivity_mode: ConnectivityMode = ConnectivityMode.OFFLINE
@export_range(1, 10, 1) var max_participants: int = HARD_MAX_PARTICIPANTS
@export var use_deterministic_seed: bool = true
@export var benchmark_seed: int = 42
@export_range(30, 240, 1) var target_fps: int = 60
@export var map_id: String = "arena_greybox_v1"


## Creates and returns a validated default Offline Solo (10x1) MatchRules instance.
static func create_default() -> MatchRules:
	var rules: MatchRules = MatchRules.new()
	rules.team_mode = TeamMode.SOLO
	rules.connectivity_mode = ConnectivityMode.OFFLINE
	rules.max_participants = HARD_MAX_PARTICIPANTS
	rules.use_deterministic_seed = true
	rules.benchmark_seed = 42
	rules.target_fps = 60
	rules.map_id = "arena_greybox_v1"
	return rules


## Returns the number of participants per team (`1` for Solo, `2` for Duo, `5` for Squad).
func get_team_size() -> int:
	if team_mode == TeamMode.DUO:
		return 2
	if team_mode == TeamMode.SQUAD:
		return 5
	return 1


## Returns the maximum number of teams for the configured participant count and team mode.
func get_team_count() -> int:
	var team_size: int = get_team_size()
	var clamped_participants: int = clampi(max_participants, 1, HARD_MAX_PARTICIPANTS)
	return maxi(1, int(ceil(float(clamped_participants) / float(team_size))))


## Returns the uppercase name of the active team mode (`SOLO`, `DUO`, or `SQUAD`).
func get_team_mode_name() -> String:
	if team_mode == TeamMode.DUO:
		return "DUO"
	if team_mode == TeamMode.SQUAD:
		return "SQUAD"
	return "SOLO"


## Returns the uppercase name of the active connectivity mode (`OFFLINE`, `LAN`, or `ONLINE`).
func get_connectivity_mode_name() -> String:
	if connectivity_mode == ConnectivityMode.LAN:
		return "LAN"
	if connectivity_mode == ConnectivityMode.ONLINE:
		return "ONLINE"
	return "OFFLINE"


## Returns true when this session runs with local single-machine authority.
func is_local_authority() -> bool:
	return connectivity_mode == ConnectivityMode.OFFLINE


## Returns the target frame budget in milliseconds derived from `target_fps`.
func get_target_frame_ms() -> float:
	return 1000.0 / float(maxi(1, target_fps))


## Creates a local RandomNumberGenerator seeded deterministically when enabled.
func create_rng() -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if use_deterministic_seed:
		rng.seed = benchmark_seed
	else:
		rng.randomize()
	return rng


## Validates all rule invariants and returns a list of error messages (empty when valid).
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if max_participants < 1 or max_participants > HARD_MAX_PARTICIPANTS:
		errors.append(
			"max_participants (%d) must be within 1..%d" % [max_participants, HARD_MAX_PARTICIPANTS]
		)
	var team_size: int = get_team_size()
	if max_participants < team_size:
		errors.append(
			"max_participants (%d) is smaller than %s team size (%d)"
			% [max_participants, get_team_mode_name(), team_size]
		)
	if target_fps < 30 or target_fps > 240:
		errors.append("target_fps (%d) must be within 30..240" % target_fps)
	if map_id.strip_edges().is_empty():
		errors.append("map_id must not be empty")
	return errors
