extends Node
## Global signal hub (`EventBus` autoload) providing loosely coupled communication
## across ARENA X match lifecycle, player, environment, and client-side telemetry modules.

# Match & Session Lifecycle
signal match_state_changed(previous_state: String, new_state: String)
signal session_configured(team_mode: String, connectivity_mode: String, seed_value: int)
signal slot_allocated(slot_index: int, team_id: int, participant_id: String, is_bot: bool)
signal slot_released(slot_index: int, participant_id: String)
signal wave_changed(wave_number: int)
signal alive_enemies_changed(alive_count: int, max_enemies: int)

# Player State
signal player_health_changed(current_health: int, max_health: int)
signal player_armor_changed(current_armor: int, max_armor: int)
signal player_died(participant_id: String)
signal player_respawned(participant_id: String)
signal player_posture_changed(posture_name: String)
signal player_view_mode_changed(view_mode_name: String)
signal ads_state_changed(is_ads: bool)
signal damage_dealt(target_name: String, damage: float, is_headshot: bool)
signal score_changed(total_score: int, delta_score: int)

# Equipment & Inventory
signal inventory_changed(current_weight_kg: float, max_weight_kg: float, item_count: int)
signal active_slot_changed(slot_index: int, weapon_item: Resource)
signal weapon_attachments_changed(slot_index: int, summary: String)
signal interact_prompt_changed(prompt_text: String)
signal inventory_overlay_toggled(is_open: bool)
signal shop_overlay_toggled(is_open: bool)
signal gear_tier_changed(vest_lvl: int, vest_dur: int, vest_max: int, helm_lvl: int, helm_dur: int, helm_max: int)
signal throwable_state_changed(active_name: String, active_count: int, is_armed: bool)
signal flashbang_triggered(intensity: float)
signal credits_changed(current_credits: int, delta_credits: int)
signal consumable_buff_changed(energy_left: float, cool_left: float, use_progress: float, use_name: String)
signal weapon_upgrade_changed(slot_index: int, tier_level: int, damage_mult: float, recoil_mult: float)

# World & Environment
signal environment_preset_changed(preset_name: String)
signal map_changed(map_id: String, display_name: String)
signal world_cell_loaded(cell_coords: Vector2i, active_cell_count: int)
signal world_cell_unloaded(cell_coords: Vector2i, active_cell_count: int)
signal player_cell_changed(cell_coords: Vector2i, active_cell_count: int)

# Survival & Safe Zone
signal stamina_changed(current_stamina: float, max_stamina: float, is_exhausted: bool)
signal oxygen_changed(current_oxygen: float, max_oxygen: float, is_swimming: bool, is_submerged: bool)
signal safe_zone_updated(
	phase: int, is_shrinking: bool, timer_sec: float,
	cur_center: Vector2, cur_radius: float,
	next_center: Vector2, next_radius: float, is_active: bool
)
signal player_zone_status_changed(is_outside: bool, current_dps: float)

# Vehicles
signal vehicle_entered(vehicle_name: String, max_health: float)
signal vehicle_exited(vehicle_name: String)
signal vehicle_telemetry_updated(
	vehicle_name: String, speed_kmh: float, gear_label: String,
	fuel_pct: float, hull_hp: float, hull_max: float, is_destroyed: bool
)

# Offline 10-Slot Match & Tactical Bots
signal bot_eliminated(bot_id: String, callsign: String, killer_name: String, team_id: int)
signal bot_fired(world_pos: Vector3, team_id: int)
signal match_hud_updated(mode_name: String, alive_count: int, total_count: int, alive_teams: int, player_kills: int, is_active: bool)
signal match_finished(is_victory: bool, placement: int, total_teams: int, kills: int, survival_sec: float, mode_name: String)
signal match_restart_requested(team_mode: int, seed_value: int)

# Client-Side Adaptive Rendering & Research Telemetry (never authoritative for gameplay)
signal frame_metrics_updated(avg_frame_ms: float, avg_fps: float, low_1pct_fps: float)
signal quality_tier_changed(mode_name: String, render_scale: float, tier_name: String)
signal telemetry_logged(benchmark_id: String, row_count: int)


## Emits a match lifecycle state transition notification.
func emit_match_state(previous_state: String, new_state: String) -> void:
	match_state_changed.emit(previous_state, new_state)


## Emits a session configuration notification after MatchRules validation.
func emit_session_configured(team_mode: String, connectivity_mode: String, seed_value: int) -> void:
	session_configured.emit(team_mode, connectivity_mode, seed_value)


## Emits a player posture change notification (`STAND` or `CROUCH`).
func emit_player_posture(posture_name: String) -> void:
	player_posture_changed.emit(posture_name)


## Emits a player camera perspective change notification (`FPS` or `TPS`).
func emit_player_view_mode(view_mode_name: String) -> void:
	player_view_mode_changed.emit(view_mode_name)


## Emits a player armor durability change notification.
func emit_player_armor(current_armor: int, max_armor: int) -> void:
	player_armor_changed.emit(current_armor, max_armor)


## Emits a combat damage dispatch notification (with headshot flag).
func emit_damage_dealt(target_name: String, damage: float, is_headshot: bool) -> void:
	damage_dealt.emit(target_name, damage, is_headshot)


## Emits an Aim Down Sights state change notification.
func emit_ads_state(is_ads: bool) -> void:
	ads_state_changed.emit(is_ads)


## Emits a weapon attachment summary change for HUD badge display.
func emit_weapon_attachments(slot_index: int, summary: String) -> void:
	weapon_attachments_changed.emit(slot_index, summary)


## Emits an inventory weight/contents update notification.
func emit_inventory_changed(
	current_weight_kg: float,
	max_weight_kg: float,
	item_count: int
) -> void:
	inventory_changed.emit(current_weight_kg, max_weight_kg, item_count)


## Emits the current world interaction prompt string (empty string hides the prompt).
func emit_interact_prompt(prompt_text: String) -> void:
	interact_prompt_changed.emit(prompt_text)


## Emits tiered ballistic vest and helmet durability/level updates.
func emit_gear_tier(vest_lvl: int, vest_dur: int, vest_max: int, helm_lvl: int, helm_dur: int, helm_max: int) -> void:
	gear_tier_changed.emit(vest_lvl, vest_dur, vest_max, helm_lvl, helm_dur, helm_max)


## Emits active throwable selection, count, and armed state updates.
func emit_throwable_state(active_name: String, active_count: int, is_armed: bool) -> void:
	throwable_state_changed.emit(active_name, active_count, is_armed)


## Emits a client-side flashbang screen whiteout trigger (`0.0`..`1.0`).
func emit_flashbang(intensity: float) -> void:
	flashbang_triggered.emit(clampf(intensity, 0.0, 1.0))


## Emits tactical credits balance changes.
func emit_credits(current_credits: int, delta_credits: int) -> void:
	credits_changed.emit(current_credits, delta_credits)


## Emits active drink buff timers and consumable use progress for HUD display.
func emit_consumable_buff(energy_left: float, cool_left: float, use_progress: float, use_name: String) -> void:
	consumable_buff_changed.emit(energy_left, cool_left, use_progress, use_name)


## Emits tactical shop overlay visibility changes.
func emit_shop_overlay(is_open: bool) -> void:
	shop_overlay_toggled.emit(is_open)


## Emits equipped primary weapon upgrade tier changes.
func emit_weapon_upgrade(slot_index: int, tier_level: int, damage_mult: float, recoil_mult: float) -> void:
	weapon_upgrade_changed.emit(slot_index, tier_level, damage_mult, recoil_mult)


## Emits an environment weather/lighting preset change notification.
func emit_environment_preset(preset_name: String) -> void:
	environment_preset_changed.emit(preset_name)


## Emits an active map switch notification (`map_id`, human-readable `display_name`).
func emit_map_changed(map_id: String, display_name: String) -> void:
	map_changed.emit(map_id, display_name)


## Emits a notification when a streamed WorldCell finishes loading.
func emit_world_cell_loaded(cell_coords: Vector2i, active_cell_count: int) -> void:
	world_cell_loaded.emit(cell_coords, active_cell_count)


## Emits a notification when a streamed WorldCell is unloaded outside hysteresis range.
func emit_world_cell_unloaded(cell_coords: Vector2i, active_cell_count: int) -> void:
	world_cell_unloaded.emit(cell_coords, active_cell_count)


## Emits a notification when the tracked player crosses into a new WorldCell.
func emit_player_cell_changed(cell_coords: Vector2i, active_cell_count: int) -> void:
	player_cell_changed.emit(cell_coords, active_cell_count)


## Emits player stamina pool and exhaustion state updates.
func emit_stamina_changed(current_stamina: float, max_stamina: float, is_exhausted: bool) -> void:
	stamina_changed.emit(current_stamina, max_stamina, is_exhausted)


## Emits player oxygen pool, swimming, and eye-submersion status updates.
func emit_oxygen_changed(
	current_oxygen: float, max_oxygen: float, is_swimming: bool, is_submerged: bool
) -> void:
	oxygen_changed.emit(current_oxygen, max_oxygen, is_swimming, is_submerged)


## Emits shrinking safe-zone circle geometry, phase timer, and active state updates.
func emit_safe_zone_updated(
	phase: int, is_shrinking: bool, timer_sec: float,
	cur_center: Vector2, cur_radius: float,
	next_center: Vector2, next_radius: float, is_active: bool
) -> void:
	safe_zone_updated.emit(
		phase, is_shrinking, timer_sec, cur_center, cur_radius, next_center, next_radius, is_active
	)


## Emits whether the local player is currently outside the active safe zone and taking DPS.
func emit_player_zone_status(is_outside: bool, current_dps: float) -> void:
	player_zone_status_changed.emit(is_outside, current_dps)


## Emits a notification when the local player mounts a vehicle.
func emit_vehicle_entered(vehicle_name: String, max_health: float) -> void:
	vehicle_entered.emit(vehicle_name, max_health)


## Emits a notification when the local player exits a vehicle.
func emit_vehicle_exited(vehicle_name: String) -> void:
	vehicle_exited.emit(vehicle_name)


## Emits live speedometer, gear, fuel, and hull integrity telemetry for VehicleHUDWidget.
func emit_vehicle_telemetry(
	vehicle_name: String, speed_kmh: float, gear_label: String,
	fuel_pct: float, hull_hp: float, hull_max: float, is_destroyed: bool
) -> void:
	vehicle_telemetry_updated.emit(
		vehicle_name, speed_kmh, gear_label, fuel_pct, hull_hp, hull_max, is_destroyed
	)


## Emits a TacticalBot elimination event for MatchDirector and Kill Feed.
func emit_bot_eliminated(bot_id: String, callsign: String, killer_name: String, team_id: int) -> void:
	bot_eliminated.emit(bot_id, callsign, killer_name, team_id)


## Emits a bot gunfire ping for MinimapWidget hostile radar indicators.
func emit_bot_fired(world_pos: Vector3, team_id: int) -> void:
	bot_fired.emit(world_pos, team_id)


## Emits live 10-slot match counts for MatchHUDWidget.
func emit_match_hud(
	mode_name: String, alive_count: int, total_count: int,
	alive_teams: int, player_kills: int, is_active: bool
) -> void:
	match_hud_updated.emit(mode_name, alive_count, total_count, alive_teams, player_kills, is_active)


## Emits match completion summary (victory or elimination) for MatchOverlay.
func emit_match_finished(
	is_victory: bool, placement: int, total_teams: int,
	kills: int, survival_sec: float, mode_name: String
) -> void:
	match_finished.emit(is_victory, placement, total_teams, kills, survival_sec, mode_name)


## Requests MatchDirector to launch a new Solo/Duo/Squad match with `seed_value`.
func emit_match_restart(team_mode: int, seed_value: int) -> void:
	match_restart_requested.emit(team_mode, seed_value)


## Emits client-side frame timing metrics for HUD or adaptive-rendering listeners.
func emit_frame_metrics(avg_frame_ms: float, avg_fps: float, low_1pct_fps: float) -> void:
	frame_metrics_updated.emit(avg_frame_ms, avg_fps, low_1pct_fps)


## Emits client-side adaptive quality tier changes for HUD and CSV telemetry logging.
func emit_quality_tier(mode_name: String, render_scale: float, tier_name: String) -> void:
	quality_tier_changed.emit(mode_name, render_scale, tier_name)
