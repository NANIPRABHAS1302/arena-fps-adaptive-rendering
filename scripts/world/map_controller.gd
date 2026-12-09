class_name MapController
extends Node3D
## Manages seamless switching between Map 01: Grassland (2x2 km streamed open world)
## and Map 06: Classic Arena via `start_in_grassland` or the `toggle_map` (`F8`) key.

signal active_map_changed(map_def: MapDefinition, streamer: WorldStreamer)

const GRASSLAND_SCENE: PackedScene = preload("res://scenes/world_grassland.tscn")
const ARENA_SCENE: PackedScene = preload("res://scenes/arena.tscn")

@export var start_in_grassland: bool = true

@onready var map_host: Node3D = $ActiveMapHost
@onready var player: PlayerController = $Player
@onready var arena_env_manager: EnvironmentManager = $EnvironmentManager
@onready var spawner: EnemySpawner = $EnemySpawner
@onready var hud: GameHUD = $HUD
@onready var match_director: MatchDirector = get_node_or_null("MatchDirector") as MatchDirector

var _active_map_node: Node3D = null
var _active_streamer: WorldStreamer = null
var _active_map_def: MapDefinition = null
var _is_grassland_active: bool = true


## Loads the configured initial map and wires player, spawner, environment, and HUD.
func _ready() -> void:
	load_map(start_in_grassland)


## Toggles between Map 01: Grassland and Map 06: Classic Arena when `toggle_map` (F8) is pressed.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_map"):
		toggle_map()
		get_viewport().set_input_as_handled()


## Toggles between Grassland (streamed open world) and Classic Arena.
func toggle_map() -> void:
	load_map(not _is_grassland_active)


## Unloads any active map and mounts either Map 01: Grassland or Map 06: Classic Arena.
func load_map(use_grassland: bool) -> void:
	_is_grassland_active = use_grassland
	_clear_active_map()

	if use_grassland:
		_mount_grassland()
	else:
		_mount_classic_arena()

	if _active_map_def != null:
		active_map_changed.emit(_active_map_def, _active_streamer)
		EventBus.emit_map_changed(_active_map_def.map_id, _active_map_def.display_name)


## Starts a fresh Grassland 10-slot match with the chosen `team_mode` and deterministic `seed_value`.
func start_new_grassland_match(team_mode: MatchRules.TeamMode, seed_value: int) -> void:
	if match_director != null:
		match_director.clear_match()
	_is_grassland_active = true
	_clear_active_map()
	_mount_grassland(team_mode, seed_value, true)
	if _active_map_def != null:
		active_map_changed.emit(_active_map_def, _active_streamer)
		EventBus.emit_map_changed(_active_map_def.map_id, _active_map_def.display_name)


## Starts a synchronized 10-slot LAN Grassland match on Host and all connected Clients.
func start_lan_grassland_match(
	team_mode: MatchRules.TeamMode,
	seed_value: int,
	roster: Array[Dictionary],
	is_host_authority: bool
) -> void:
	if match_director != null:
		match_director.clear_match()
	_is_grassland_active = true
	_clear_active_map()
	_mount_grassland(int(team_mode), seed_value, true, roster, is_host_authority)
	if _active_map_def != null:
		active_map_changed.emit(_active_map_def, _active_streamer)
		EventBus.emit_map_changed(_active_map_def.map_id, _active_map_def.display_name)


## Returns the currently active `MapDefinition` resource.
func get_active_map_definition() -> MapDefinition:
	return _active_map_def


## Returns the active `WorldStreamer` when Grassland is loaded, or `null` in Classic Arena.
func get_active_streamer() -> WorldStreamer:
	return _active_streamer


func _mount_grassland(
	override_mode: int = -1,
	override_seed: int = -1,
	reset_player_state: bool = false,
	lan_roster: Array[Dictionary] = [],
	lan_is_host: bool = true
) -> void:
	var world_node: Node3D = GRASSLAND_SCENE.instantiate() as Node3D
	map_host.add_child(world_node)
	_active_map_node = world_node

	_active_streamer = world_node.get_node_or_null("WorldStreamer") as WorldStreamer
	_active_map_def = (
		_active_streamer.get_map_definition()
		if _active_streamer != null
		else MapDefinition.create_grassland()
	)

	var peer_offset: float = 0.0
	if not lan_roster.is_empty():
		var local_id: int = NetworkManager.get_local_peer_id()
		for i: int in range(lan_roster.size()):
			if int(lan_roster[i]["peer_id"]) == local_id:
				peer_offset = float(i) * 4.5
				break
	var spawn_x: float = peer_offset
	var spawn_z: float = 12.0
	var ground_y: float = (
		_active_streamer.sample_ground_height(spawn_x, spawn_z)
		if _active_streamer != null
		else 0.4
	)
	var spawn_xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(spawn_x, ground_y + 0.15, spawn_z))
	_place_player_at(spawn_xform)
	if reset_player_state and player != null:
		player.respawn()

	if _active_streamer != null:
		_active_streamer.set_target(player)
		_snap_vehicles_to_terrain(world_node)

	if arena_env_manager != null:
		arena_env_manager.set_active(false)

	var world_env_mgr: EnvironmentManager = world_node.get_node_or_null("EnvironmentManager") as EnvironmentManager
	if world_env_mgr != null:
		if player != null and player.camera_rig != null:
			world_env_mgr.set_follow_target(player.camera_rig)
		world_env_mgr.set_active(true)
		world_env_mgr.set_preset(_active_map_def.default_environment_preset)

	if hud != null and hud.minimap_widget != null:
		hud.minimap_widget.bind_world(_active_map_def, _active_streamer)

	var survival: SurvivalComponent = player.get_node_or_null("SurvivalComponent") as SurvivalComponent if player != null else null
	if survival != null:
		survival.set_map_definition(_active_map_def)

	var mode: MatchRules.TeamMode = (
		override_mode as MatchRules.TeamMode
		if override_mode >= 0
		else (match_director.get_team_mode() if match_director != null else MatchRules.TeamMode.SOLO)
	)
	var seed_val: int = (
		override_seed
		if override_seed > 0
		else (match_director.get_seed_value() if match_director != null else 42)
	)

	var safe_zone: SafeZoneController = world_node.get_node_or_null("SafeZoneController") as SafeZoneController
	if safe_zone != null:
		if not lan_roster.is_empty() and not lan_is_host:
			safe_zone.set_zone_active(false)
		else:
			safe_zone.start_zone(seed_val)

	if match_director != null:
		if not lan_roster.is_empty():
			match_director.start_lan_match(_active_map_def, mode, seed_val, lan_roster, lan_is_host)
		else:
			match_director.start_grassland_match(_active_map_def, mode, seed_val)
	elif spawner != null:
		spawner.bind_streamed_world(_active_streamer)


func _mount_classic_arena() -> void:
	var arena_node: Node3D = ARENA_SCENE.instantiate() as Node3D
	map_host.add_child(arena_node)
	_active_map_node = arena_node
	_active_streamer = null
	_active_map_def = MapDefinition.create_classic_arena()

	var spawn_xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 13.0))
	_place_player_at(spawn_xform)

	if arena_env_manager != null:
		var world_env: WorldEnvironment = arena_node.get_node_or_null("WorldEnvironment") as WorldEnvironment
		var sun_light: DirectionalLight3D = arena_node.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
		var follow: Node3D = player.camera_rig if player != null else null
		arena_env_manager.rebind_scene_nodes(world_env, sun_light, follow)
		arena_env_manager.set_active(true)
		arena_env_manager.set_preset(_active_map_def.default_environment_preset)

	if match_director != null:
		match_director.pause_for_classic_arena()

	if spawner != null:
		var spawn_container: Node = arena_node.get_node_or_null("SpawnPoints")
		spawner.bind_static_spawn_points(spawn_container)

	if hud != null and hud.minimap_widget != null:
		hud.minimap_widget.bind_world(_active_map_def, null)

	var survival: SurvivalComponent = player.get_node_or_null("SurvivalComponent") as SurvivalComponent if player != null else null
	if survival != null:
		survival.set_map_definition(_active_map_def)
	EventBus.emit_safe_zone_updated(1, false, 0.0, Vector2.ZERO, 0.0, Vector2.ZERO, 0.0, false)


func _place_player_at(spawn_xform: Transform3D) -> void:
	if player == null:
		return
	var vehicle_interactor: VehicleInteractor = player.get_node_or_null("VehicleInteractor") as VehicleInteractor
	if vehicle_interactor != null and vehicle_interactor.is_driving():
		vehicle_interactor.exit_active_vehicle()
	player.set_spawn_transform(spawn_xform)
	player.global_transform = spawn_xform
	player.velocity = Vector3.ZERO
	if player.camera_rig != null:
		player.camera_rig.reset_look(0.0)


func _snap_vehicles_to_terrain(world_node: Node3D) -> void:
	var vehicles_root: Node = world_node.get_node_or_null("Vehicles")
	if vehicles_root == null or _active_streamer == null:
		return
	for child: Node in vehicles_root.get_children():
		if child is VehicleBase:
			var veh: VehicleBase = child as VehicleBase
			var p: Vector3 = veh.global_position
			var gy: float = _active_streamer.sample_ground_height(p.x, p.z)
			veh.global_position = Vector3(p.x, gy + 0.95, p.z)
			veh.linear_velocity = Vector3.ZERO
			veh.angular_velocity = Vector3.ZERO


func _clear_active_map() -> void:
	if _active_streamer != null and is_instance_valid(_active_streamer):
		_active_streamer.clear_all_cells()
	_active_streamer = null
	if _active_map_node != null and is_instance_valid(_active_map_node):
		map_host.remove_child(_active_map_node)
		_active_map_node.queue_free()
	_active_map_node = null
