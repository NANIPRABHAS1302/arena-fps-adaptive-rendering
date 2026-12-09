class_name CameraRig
extends Node3D
## Switchable FPS / TPS camera rig sharing one unified look orbit and aiming raycast
## pipeline so combat and crosshair convergence remain identical in both perspectives.

signal view_mode_changed(mode_name: String)

enum ViewMode { FPS, TPS }

const MODE_NAMES: Array[String] = ["FPS", "TPS"]

@export_group("Look")
@export var mouse_sensitivity: float = 0.0022
@export var mouse_smooth_speed: float = 28.0
@export_range(10.0, 89.5, 0.5) var max_pitch_degrees: float = 89.0

@export_group("Perspectives")
@export var initial_view_mode: ViewMode = ViewMode.FPS
@export var fps_fov: float = 75.0
@export var tps_fov: float = 75.0
@export var tps_shoulder_offset: Vector3 = Vector3(0.55, 0.12, 0.0)
@export var tps_spring_length: float = 2.6
@export var tps_ads_spring_length: float = 1.75
@export var tps_collision_margin: float = 0.25
@export var ads_lerp_speed: float = 14.0

@onready var fps_camera: Camera3D = $FirstPersonCamera
@onready var tps_spring_arm: SpringArm3D = $ThirdPersonSpringArm
@onready var tps_camera: Camera3D = $ThirdPersonSpringArm/ThirdPersonCamera
@onready var weapon_mount: Node3D = $FirstPersonCamera/WeaponMount

var _owner_body: CharacterBody3D = null
var _body_visual: Node3D = null
var _ray_exclude: Array[RID] = []
var _view_mode: ViewMode = ViewMode.FPS
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _current_yaw: float = 0.0
var _current_pitch: float = 0.0
var _recoil_yaw: float = 0.0
var _recoil_pitch: float = 0.0
var _is_ads: bool = false
var _ads_fov_multiplier: float = 0.82


## Binds the rig to the owning CharacterBody3D and third-person visual root.
func setup(owner_body: CharacterBody3D, body_visual: Node3D) -> void:
	_owner_body = owner_body
	_body_visual = body_visual
	_ray_exclude.clear()
	if _owner_body != null:
		_ray_exclude.append(_owner_body.get_rid())
		_target_yaw = _owner_body.rotation.y
		_current_yaw = _owner_body.rotation.y
	_target_pitch = rotation.x
	_current_pitch = rotation.x

	if fps_camera != null:
		fps_camera.fov = fps_fov
	if tps_camera != null:
		tps_camera.fov = tps_fov
	if tps_spring_arm != null:
		tps_spring_arm.position = tps_shoulder_offset
		tps_spring_arm.spring_length = tps_spring_length
		tps_spring_arm.margin = tps_collision_margin
		if _owner_body != null:
			tps_spring_arm.add_excluded_object(_owner_body.get_rid())

	set_view_mode(initial_view_mode)


## Accumulates relative mouse look motion into target yaw and clamped pitch.
func apply_look_delta(relative_motion: Vector2) -> void:
	_target_yaw -= relative_motion.x * mouse_sensitivity
	var max_pitch_rad: float = deg_to_rad(max_pitch_degrees)
	_target_pitch = clampf(
		_target_pitch - relative_motion.y * mouse_sensitivity,
		-max_pitch_rad,
		max_pitch_rad
	)


## Smoothly interpolates yaw, pitch, recoil offset, and ADS FOV/spring zoom each frame.
func step_look(delta: float) -> void:
	var blend: float = 1.0 - exp(-mouse_smooth_speed * delta)
	_current_yaw = lerpf(_current_yaw, _target_yaw, blend)
	_current_pitch = lerpf(_current_pitch, _target_pitch, blend)
	var max_pitch_rad: float = deg_to_rad(max_pitch_degrees)
	if _owner_body != null:
		_owner_body.rotation.y = _current_yaw + _recoil_yaw
	rotation.x = clampf(_current_pitch + _recoil_pitch, -max_pitch_rad, max_pitch_rad)

	var ads_blend: float = 1.0 - exp(-ads_lerp_speed * delta)
	var target_fps_fov: float = fps_fov * (_ads_fov_multiplier if _is_ads else 1.0)
	var target_tps_fov: float = tps_fov * (_ads_fov_multiplier if _is_ads else 1.0)
	if fps_camera != null:
		fps_camera.fov = lerpf(fps_camera.fov, target_fps_fov, ads_blend)
	if tps_camera != null:
		tps_camera.fov = lerpf(tps_camera.fov, target_tps_fov, ads_blend)
	if tps_spring_arm != null:
		var target_arm: float = tps_ads_spring_length if _is_ads else tps_spring_length
		tps_spring_arm.spring_length = lerpf(tps_spring_arm.spring_length, target_arm, ads_blend)


## Sets Aim Down Sights zoom state and FOV multiplier across both FPS and TPS cameras.
func set_ads(active: bool, fov_multiplier: float = 0.82) -> void:
	var clamped_mult: float = clampf(fov_multiplier, 0.25, 1.0)
	var changed: bool = _is_ads != active
	_is_ads = active
	_ads_fov_multiplier = clamped_mult
	if changed:
		EventBus.emit_ads_state(_is_ads)


## Returns true while Aim Down Sights is active.
func is_ads() -> bool:
	return _is_ads


## Applies transient visual recoil offsets (radians) driven by RecoilController.
func set_recoil_offset(yaw_rad: float, pitch_rad: float) -> void:
	_recoil_yaw = yaw_rad
	_recoil_pitch = pitch_rad


## Resets camera yaw, pitch, recoil, and ADS state immediately (used on player respawn).
func reset_look(yaw_radians: float) -> void:
	_target_yaw = yaw_radians
	_current_yaw = yaw_radians
	_target_pitch = 0.0
	_current_pitch = 0.0
	_recoil_yaw = 0.0
	_recoil_pitch = 0.0
	set_ads(false, 1.0)
	if _owner_body != null:
		_owner_body.rotation.y = yaw_radians
	rotation.x = 0.0


## Toggles instantly between FPS and over-the-shoulder TPS perspectives.
func toggle_view_mode() -> void:
	var next_mode: ViewMode = ViewMode.TPS if _view_mode == ViewMode.FPS else ViewMode.FPS
	set_view_mode(next_mode)


## Applies the requested view mode, updating active camera, viewmodel, and body shadow mode.
func set_view_mode(mode: ViewMode) -> void:
	_view_mode = mode
	var is_fps: bool = _view_mode == ViewMode.FPS

	if fps_camera != null:
		fps_camera.current = is_fps
	if tps_camera != null:
		tps_camera.current = not is_fps
	if weapon_mount != null:
		weapon_mount.visible = is_fps

	if _body_visual != null:
		var shadow_mode: GeometryInstance3D.ShadowCastingSetting = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			if is_fps
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		_set_shadow_mode_recursive(_body_visual, shadow_mode)

	var mode_name: String = MODE_NAMES[_view_mode]
	view_mode_changed.emit(mode_name)
	EventBus.emit_player_view_mode(mode_name)


## Returns the currently active Camera3D (`FirstPersonCamera` or `ThirdPersonCamera`).
func get_active_camera() -> Camera3D:
	if _view_mode == ViewMode.TPS and tps_camera != null:
		return tps_camera
	return fps_camera


## Computes a unified center-screen aim ray `{origin, direction, target_point}` for combat.
func get_aim_ray(max_distance: float = 150.0) -> Dictionary:
	var active_cam: Camera3D = get_active_camera()
	if active_cam == null:
		return {
			"origin": global_position,
			"direction": -global_transform.basis.z,
			"target_point": global_position - global_transform.basis.z * max_distance,
		}

	var origin: Vector3 = active_cam.global_position
	var direction: Vector3 = -active_cam.global_transform.basis.z.normalized()
	var end_point: Vector3 = origin + direction * max_distance
	var target_point: Vector3 = end_point

	var world_3d: World3D = get_world_3d()
	if world_3d != null:
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			origin,
			end_point
		)
		query.exclude = _ray_exclude
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			target_point = hit["position"]

	return {
		"origin": origin,
		"direction": direction,
		"target_point": target_point,
	}


## Returns the active ViewMode enum value (`FPS` or `TPS`).
func get_view_mode() -> ViewMode:
	return _view_mode


## Returns the uppercase name of the active view mode (`FPS` or `TPS`).
func get_view_mode_name() -> String:
	return MODE_NAMES[_view_mode]


func _set_shadow_mode_recursive(
	node: Node,
	mode: GeometryInstance3D.ShadowCastingSetting
) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = mode
	for child: Node in node.get_children():
		_set_shadow_mode_recursive(child, mode)
