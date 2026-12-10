class_name EnvironmentManager
extends Node3D
## Manages reproducible arena weather and lighting presets (CLEAR, RAIN, FOG)
## with CC0 2K HDRI skies, camera-following GPU rain, and Forward+ volumetric fog.

signal preset_changed(preset_name: String)

const PRESET_CLEAR: String = "CLEAR"
const PRESET_RAIN: String = "RAIN"
const PRESET_FOG: String = "FOG"
const PRESET_ORDER: Array[String] = [PRESET_CLEAR, PRESET_RAIN, PRESET_FOG]

const HDRI_CLEAR: Texture2D = preload("res://assets/hdris/industrial_sunset_puresky_2k.hdr")
const HDRI_OVERCAST: Texture2D = preload("res://assets/hdris/overcast_industrial_courtyard_2k.hdr")

@export var world_environment_path: NodePath
@export var directional_light_path: NodePath
@export var follow_target_path: NodePath
@export var initial_preset: String = PRESET_CLEAR
@export var rain_amount: int = 1800
@export var rain_follow_height: float = 14.0

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _follow_target: Node3D = null
var _sky_material: PanoramaSkyMaterial = null
var _environment: Environment = null
var _rain_particles: GPUParticles3D = null
var _current_preset: String = PRESET_CLEAR
var _particle_ratio: float = 1.0
var _is_active: bool = true


## Resolves scene environment references, builds the GPU rain emitter, and applies `initial_preset`.
func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun_light = get_node_or_null(directional_light_path) as DirectionalLight3D
	_follow_target = get_node_or_null(follow_target_path) as Node3D

	_init_environment_and_sky()
	_init_rain_emitter()
	set_preset(initial_preset)


## Cycles through CLEAR -> RAIN -> FOG when the F4 debug hotkey is pressed.
func _unhandled_input(event: InputEvent) -> void:
	if not _is_active:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_F4:
			cycle_preset()


## Keeps the GPU rain emitter centered above the active camera when RAIN is enabled.
func _process(_delta: float) -> void:
	if not _is_active or _rain_particles == null or not _rain_particles.visible or _follow_target == null:
		return
	var target_pos: Vector3 = _follow_target.global_position
	_rain_particles.global_position = Vector3(
		target_pos.x,
		target_pos.y + rain_follow_height,
		target_pos.z
	)


## Applies one of the supported benchmark environment presets (`CLEAR`, `RAIN`, or `FOG`).
func set_preset(preset_name: String) -> void:
	var normalized: String = preset_name.strip_edges().to_upper()
	if not PRESET_ORDER.has(normalized):
		normalized = PRESET_CLEAR
	_current_preset = normalized

	if _current_preset == PRESET_CLEAR:
		_apply_clear_preset()
	elif _current_preset == PRESET_RAIN:
		_apply_rain_preset()
	else:
		_apply_fog_preset()

	preset_changed.emit(_current_preset)
	EventBus.emit_environment_preset(_current_preset)


## Updates the camera/player node followed by the GPU rain emitter.
func set_follow_target(target: Node3D) -> void:
	_follow_target = target


## Rebinds WorldEnvironment, DirectionalLight3D, and optional follow target dynamically.
func rebind_scene_nodes(
	world_env: WorldEnvironment,
	sun_light: DirectionalLight3D,
	follow_target: Node3D = null
) -> void:
	_world_env = world_env
	_sun_light = sun_light
	if follow_target != null:
		_follow_target = follow_target
	_init_environment_and_sky()
	set_preset(_current_preset)


## Enables or disables input handling and rain emission for this manager.
func set_active(active: bool) -> void:
	_is_active = active
	if not active:
		_set_rain_active(false)
	else:
		set_preset(_current_preset)


## Cycles to the next benchmark preset in order: CLEAR -> RAIN -> FOG -> CLEAR.
func cycle_preset() -> void:
	var idx: int = PRESET_ORDER.find(_current_preset)
	var next_idx: int = (idx + 1) % PRESET_ORDER.size()
	set_preset(PRESET_ORDER[next_idx])


## Adjusts the rain GPUParticles3D emission ratio (`0.0` to `1.0`) for adaptive quality control.
func set_particle_ratio(ratio: float) -> void:
	_particle_ratio = clampf(ratio, 0.0, 1.0)
	if _rain_particles != null:
		_rain_particles.amount_ratio = _particle_ratio


## Returns the currently active environment preset name (`CLEAR`, `RAIN`, or `FOG`).
func get_current_preset() -> String:
	return _current_preset


## Returns the current rain particle emission ratio (`0.0` to `1.0`).
func get_particle_ratio() -> float:
	return _particle_ratio


func _init_environment_and_sky() -> void:
	if _world_env == null:
		return
	_environment = _world_env.environment
	if _environment == null:
		_environment = Environment.new()
		_world_env.environment = _environment

	_sky_material = PanoramaSkyMaterial.new()
	_sky_material.panorama = HDRI_CLEAR

	var sky_res: Sky = Sky.new()
	sky_res.sky_material = _sky_material

	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky_res
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_ACES


func _init_rain_emitter() -> void:
	var process_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process_mat.emission_box_extents = Vector3(22.0, 1.0, 22.0)
	process_mat.direction = Vector3(0.06, -1.0, 0.04)
	process_mat.spread = 3.0
	process_mat.initial_velocity_min = 20.0
	process_mat.initial_velocity_max = 26.0
	process_mat.gravity = Vector3(0.0, -9.8, 0.0)

	var drop_mat: StandardMaterial3D = StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drop_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	drop_mat.albedo_color = Color(0.74, 0.84, 0.96, 0.42)

	var drop_quad: QuadMesh = QuadMesh.new()
	drop_quad.size = Vector2(0.025, 0.55)
	drop_quad.material = drop_mat

	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "RainEmitter"
	_rain_particles.amount = maxi(1, rain_amount)
	_rain_particles.amount_ratio = _particle_ratio
	_rain_particles.lifetime = 1.1
	_rain_particles.preprocess = 0.6
	_rain_particles.local_coords = false
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_particles.visibility_aabb = AABB(
		Vector3(-28.0, -16.0, -28.0),
		Vector3(56.0, 32.0, 56.0)
	)
	_rain_particles.process_material = process_mat
	_rain_particles.draw_pass_1 = drop_quad
	_rain_particles.emitting = false
	_rain_particles.visible = false
	add_child(_rain_particles)


func _apply_clear_preset() -> void:
	if _sky_material != null:
		_sky_material.panorama = HDRI_CLEAR
		_sky_material.energy_multiplier = 1.0
	if _environment != null:
		_environment.ambient_light_energy = 0.6
		_environment.fog_enabled = false
		_environment.volumetric_fog_enabled = false
	if _sun_light != null:
		_sun_light.light_color = Color(1.0, 0.95, 0.88, 1.0)
		_sun_light.light_energy = 1.25
		_sun_light.light_volumetric_fog_energy = 1.0
	_set_rain_active(false)


func _apply_rain_preset() -> void:
	if _sky_material != null:
		_sky_material.panorama = HDRI_OVERCAST
		_sky_material.energy_multiplier = 0.78
	if _environment != null:
		_environment.ambient_light_energy = 0.55
		_environment.fog_enabled = true
		_environment.fog_light_color = Color(0.42, 0.48, 0.56, 1.0)
		_environment.fog_density = 0.014
		_environment.fog_aerial_perspective = 0.35
		_environment.volumetric_fog_enabled = false
	if _sun_light != null:
		_sun_light.light_color = Color(0.76, 0.84, 0.94, 1.0)
		_sun_light.light_energy = 0.65
		_sun_light.light_volumetric_fog_energy = 1.0
	_set_rain_active(true)


func _apply_fog_preset() -> void:
	if _sky_material != null:
		_sky_material.panorama = HDRI_OVERCAST
		_sky_material.energy_multiplier = 0.55
	if _environment != null:
		_environment.ambient_light_energy = 0.45
		_environment.fog_enabled = true
		_environment.fog_light_color = Color(0.46, 0.51, 0.57, 1.0)
		_environment.fog_density = 0.032
		_environment.fog_aerial_perspective = 0.25
		_environment.volumetric_fog_enabled = true
		_environment.volumetric_fog_density = 0.075
		_environment.volumetric_fog_albedo = Color(0.68, 0.74, 0.8, 1.0)
		_environment.volumetric_fog_anisotropy = 0.62
		_environment.volumetric_fog_length = 64.0
		_environment.volumetric_fog_detail_spread = 1.5
	if _sun_light != null:
		_sun_light.light_color = Color(0.78, 0.82, 0.88, 1.0)
		_sun_light.light_energy = 0.85
		_sun_light.light_volumetric_fog_energy = 1.6
	_set_rain_active(false)


func _set_rain_active(active: bool) -> void:
	if _rain_particles == null:
		return
	_rain_particles.visible = active
	_rain_particles.emitting = active
	_rain_particles.amount_ratio = _particle_ratio
