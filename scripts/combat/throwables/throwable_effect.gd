class_name ThrowableEffect
extends Node3D
## Runtime area-of-effect handler for Frag Grenade, Smoke Grenade, Light Bomb
## (Flashbang), and Molotov Cocktail. All dynamic lights enforce `shadow_enabled = false`.

const FRAG_RADIUS: float = 8.0
const FRAG_MAX_DAMAGE: float = 120.0
const SMOKE_DURATION: float = 12.0
const SMOKE_RADIUS: float = 6.2
const FLASH_RADIUS: float = 10.0
const FLASH_STUN_DURATION: float = 3.5
const FLASH_CONE_DEGREES: float = 75.0
const MOLOTOV_DURATION: float = 8.0
const MOLOTOV_RADIUS: float = 4.5
const MOLOTOV_DPS: float = 20.0

var _kind: String = "frag"
var _lifetime: float = 1.0
var _tick_timer: float = 0.0
var _owner_player: PlayerController = null
var _light: OmniLight3D = null
var _initial_light_energy: float = 0.0
var _particles: GPUParticles3D = null


## Spawns and triggers the throwable detonation effect of `kind` at `world_pos`.
static func spawn_effect(
	tree: SceneTree,
	kind: String,
	world_pos: Vector3,
	owner_player: PlayerController
) -> ThrowableEffect:
	if tree == null:
		return null
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	var effect: ThrowableEffect = ThrowableEffect.new()
	effect._kind = kind
	effect._owner_player = owner_player
	host.add_child(effect)
	effect.global_position = world_pos
	effect._activate()
	return effect


## Drives effect lifetime decay, smoke fade, light fade, and Molotov burn ticks.
func _process(delta: float) -> void:
	_lifetime -= delta
	if _light != null and _kind != "molotov":
		var denom: float = 0.35 if _kind == "frag" else 0.45
		_light.light_energy = maxf(0.0, _initial_light_energy * clampf(_lifetime / denom, 0.0, 1.0))

	if _kind == "molotov":
		_tick_timer -= delta
		if _tick_timer <= 0.0:
			_tick_timer = 0.5
			_apply_molotov_tick(MOLOTOV_DPS * 0.5)
	elif _kind == "smoke" and _particles != null and _lifetime <= 2.0:
		_particles.emitting = false

	if _lifetime <= 0.0:
		queue_free()


## Returns the active smoke cloud radius (meters) for Drone accuracy checks.
func get_smoke_radius() -> float:
	return SMOKE_RADIUS


func _activate() -> void:
	match _kind:
		"smoke":
			_activate_smoke()
		"light_bomb":
			_activate_flashbang()
		"molotov":
			_activate_molotov()
		_:
			_activate_frag()


func _activate_frag() -> void:
	_lifetime = 0.45
	_light = _add_light(Color(1.0, 0.58, 0.22), 7.0, 13.0)
	_spawn_burst_sphere(Color(1.0, 0.65, 0.18, 0.72), 1.9)
	_particles = _spawn_particles(
		90, 0.4, Color(1.0, 0.62, 0.18, 0.9), 0.14, 10.5, Vector3(0.0, -9.8, 0.0), 0.4, true
	)
	var earned: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not (node is EnemyUnit):
			continue
		var enemy: EnemyUnit = node as EnemyUnit
		var dist: float = global_position.distance_to(enemy.global_position + Vector3(0.0, 0.8, 0.0))
		if dist <= FRAG_RADIUS:
			var falloff: float = clampf(1.0 - (dist / FRAG_RADIUS) * 0.75, 0.25, 1.0)
			var dmg: float = FRAG_MAX_DAMAGE * falloff
			earned += enemy.take_damage(dmg)
			DamagePipeline.dispatch_hit_damage(enemy.name, dmg, false)
	for node: Node in get_tree().get_nodes_in_group(&"tactical_bots"):
		if node is TacticalBot:
			var bot: TacticalBot = node as TacticalBot
			var dist: float = global_position.distance_to(bot.global_position + Vector3(0.0, 0.9, 0.0))
			if dist <= FRAG_RADIUS and not bot.is_player_teammate:
				var dmg: float = FRAG_MAX_DAMAGE * clampf(1.0 - (dist / FRAG_RADIUS) * 0.75, 0.25, 1.0)
				earned += bot.take_damage(dmg, "You", 0)
				DamagePipeline.dispatch_hit_damage(bot.callsign, dmg, false)
	if earned > 0:
		EventBus.score_changed.emit(earned, earned)
	if _owner_player != null and is_instance_valid(_owner_player):
		var p_dist: float = global_position.distance_to(_owner_player.global_position + Vector3(0.0, 0.9, 0.0))
		if p_dist <= FRAG_RADIUS:
			var self_dmg: int = int(roundf(55.0 * clampf(1.0 - p_dist / FRAG_RADIUS, 0.15, 1.0)))
			_owner_player.take_damage(self_dmg, true, false)


func _activate_smoke() -> void:
	_lifetime = SMOKE_DURATION
	add_to_group(&"active_smoke_clouds")
	_particles = _spawn_particles(
		72, 3.2, Color(0.76, 0.8, 0.84, 0.55), 2.3, 1.4, Vector3(0.0, 0.35, 0.0), 2.4, false
	)


func _activate_flashbang() -> void:
	_lifetime = 0.5
	_light = _add_light(Color(0.86, 0.96, 1.0), 14.0, 18.0)
	_spawn_burst_sphere(Color(0.88, 0.98, 1.0, 0.88), 1.4)
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		if node is EnemyUnit:
			var enemy: EnemyUnit = node as EnemyUnit
			if global_position.distance_to(enemy.global_position) <= FLASH_RADIUS:
				enemy.apply_stun(FLASH_STUN_DURATION)
	for node: Node in get_tree().get_nodes_in_group(&"tactical_bots"):
		if node is TacticalBot and global_position.distance_to((node as TacticalBot).global_position) <= FLASH_RADIUS:
			(node as TacticalBot).apply_stun(FLASH_STUN_DURATION)
	_check_player_flash()


func _activate_molotov() -> void:
	_lifetime = MOLOTOV_DURATION
	_tick_timer = 0.15
	_light = _add_light(Color(1.0, 0.42, 0.08), 4.2, 10.0)
	_spawn_fire_disc()
	_particles = _spawn_particles(
		110, 0.85, Color(1.0, 0.45, 0.08, 0.85), 0.55, 2.2, Vector3(0.0, 3.6, 0.0), MOLOTOV_RADIUS * 0.72, false
	)


func _apply_molotov_tick(tick_damage: float) -> void:
	var earned: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not (node is EnemyUnit):
			continue
		var enemy: EnemyUnit = node as EnemyUnit
		var flat_d: float = Vector2(
			enemy.global_position.x - global_position.x,
			enemy.global_position.z - global_position.z
		).length()
		if flat_d <= MOLOTOV_RADIUS and absf(enemy.global_position.y - global_position.y) <= 2.6:
			earned += enemy.take_damage(tick_damage)
	for node: Node in get_tree().get_nodes_in_group(&"tactical_bots"):
		if node is TacticalBot:
			var bot: TacticalBot = node as TacticalBot
			var bd: float = Vector2(bot.global_position.x - global_position.x, bot.global_position.z - global_position.z).length()
			if bd <= MOLOTOV_RADIUS and absf(bot.global_position.y - global_position.y) <= 2.6:
				bot.apply_burn(MOLOTOV_DPS, 0.7)
	if earned > 0:
		EventBus.score_changed.emit(earned, earned)
	if _owner_player != null and is_instance_valid(_owner_player):
		var p_flat: float = Vector2(
			_owner_player.global_position.x - global_position.x,
			_owner_player.global_position.z - global_position.z
		).length()
		if p_flat <= MOLOTOV_RADIUS and absf(_owner_player.global_position.y - global_position.y) <= 2.4:
			_owner_player.take_damage(int(roundf(tick_damage)), false, true)


func _check_player_flash() -> void:
	if _owner_player == null or not is_instance_valid(_owner_player) or _owner_player.camera_rig == null:
		return
	var cam: Camera3D = _owner_player.camera_rig.get_active_camera()
	if cam == null:
		return
	var to_flash: Vector3 = global_position - cam.global_position
	var dist: float = to_flash.length()
	if dist > FLASH_RADIUS * 1.4 or dist < 0.01:
		return
	var cam_fwd: Vector3 = -cam.global_transform.basis.z.normalized()
	var cos_angle: float = cam_fwd.dot(to_flash.normalized())
	if cos_angle >= cos(deg_to_rad(FLASH_CONE_DEGREES)):
		var dist_factor: float = clampf(1.0 - dist / (FLASH_RADIUS * 1.4), 0.25, 1.0)
		EventBus.emit_flashbang(dist_factor)


func _add_light(col: Color, energy: float, light_range: float) -> OmniLight3D:
	var omni: OmniLight3D = OmniLight3D.new()
	omni.light_color = col
	omni.light_energy = energy
	omni.omni_range = light_range
	omni.shadow_enabled = false
	omni.position = Vector3(0.0, 0.45, 0.0)
	add_child(omni)
	_initial_light_energy = energy
	return omni


func _spawn_burst_sphere(col: Color, radius: float) -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	var s: SphereMesh = SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 10
	s.rings = 5
	s.material = mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _spawn_fire_disc() -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.36, 0.05, 0.48)
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = MOLOTOV_RADIUS
	disc.bottom_radius = MOLOTOV_RADIUS
	disc.height = 0.06
	disc.radial_segments = 16
	disc.material = mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = disc
	mi.position = Vector3(0.0, 0.05, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _spawn_particles(
	amount: int, life: float, col: Color, quad_sz: float, speed: float,
	grav: Vector3, emit_rad: float, one_shot: bool
) -> GPUParticles3D:
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = emit_rad
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0 if one_shot else 55.0
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed
	pm.gravity = grav

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = col

	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(quad_sz, quad_sz)
	q.material = mat

	var gp: GPUParticles3D = GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = life
	gp.one_shot = one_shot
	gp.explosiveness = 0.9 if one_shot else 0.1
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gp.process_material = pm
	gp.draw_pass_1 = q
	gp.emitting = true
	add_child(gp)
	return gp
