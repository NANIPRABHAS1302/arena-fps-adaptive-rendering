class_name RemotePlayer
extends CharacterBody3D
## Replicated low-poly humanoid avatar (<130 tris, zero shadow-casting lights)
## representing a remote human LAN peer with smooth 20 Hz transform interpolation,
## crouch visual scaling, team color badge, and host-authoritative hit forwarding.

signal hit_reported(target_peer_id: int, damage: float, is_headshot: bool)

const INTERP_SPEED: float = 16.0

@onready var body_visual: Node3D = $BodyVisual
@onready var vest_plate: MeshInstance3D = $BodyVisual/VestPlate
@onready var visor_mesh: MeshInstance3D = $BodyVisual/Visor
@onready var ally_marker: MeshInstance3D = $AllyMarker
@onready var name_label: Label3D = $CallsignLabel

var peer_id: int = 0
var callsign: String = "Peer"
var team_id: int = 1
var is_ally: bool = false

var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_crouch: bool = false
var _hp: float = 100.0
var _flash_timer: float = 0.0
var _trim_mat: StandardMaterial3D = null
var _base_color: Color = Color(0.86, 0.22, 0.24)


## Applies initial team visuals and initializes interpolation targets.
func _ready() -> void:
	add_to_group(&"remote_players")
	_target_pos = global_position
	_target_yaw = rotation.y
	_apply_team_visuals()


## Configures remote peer identity, callsign, team ID, and ally/hostile visuals.
func configure(p_peer_id: int, p_callsign: String, p_team_id: int, p_is_ally: bool) -> void:
	peer_id = p_peer_id
	callsign = p_callsign
	team_id = p_team_id
	is_ally = p_is_ally
	if is_node_ready():
		_apply_team_visuals()


## Applies an incoming 20 Hz network snapshot target for smooth visual interpolation.
func apply_network_state(pos: Vector3, yaw: float, is_crouching: bool, hp: float) -> void:
	_target_pos = pos
	_target_yaw = yaw
	_target_crouch = is_crouching
	_hp = hp
	visible = _hp > 0.0


## Forwards a local client weapon hit on this avatar to host authority via `hit_reported`.
func take_damage(amount: float, is_headshot: bool = false) -> int:
	if is_ally or _hp <= 0.0 or amount <= 0.0:
		return 0
	_trigger_hit_flash()
	hit_reported.emit(peer_id, amount, is_headshot)
	return 0


## Smoothly interpolates position, yaw, crouch height, and hit flash each render frame.
func _process(delta: float) -> void:
	var blend: float = clampf(INTERP_SPEED * delta, 0.0, 1.0)
	global_position = global_position.lerp(_target_pos, blend)
	rotation.y = lerp_angle(rotation.y, _target_yaw, blend)
	if body_visual != null:
		var target_scale_y: float = 0.66 if _target_crouch else 1.0
		body_visual.scale.y = lerpf(body_visual.scale.y, target_scale_y, blend)
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0 and _trim_mat != null:
			_trim_mat.albedo_color = _base_color
			_trim_mat.emission_enabled = false


func _apply_team_visuals() -> void:
	_base_color = Color(0.18, 0.88, 1.0) if is_ally else Color(0.92, 0.24, 0.24)
	_trim_mat = StandardMaterial3D.new()
	_trim_mat.albedo_color = _base_color
	_trim_mat.roughness = 0.42
	if vest_plate != null:
		vest_plate.material_override = _trim_mat
	if visor_mesh != null:
		var vm: StandardMaterial3D = StandardMaterial3D.new()
		vm.albedo_color = _base_color
		vm.emission_enabled = true
		vm.emission = _base_color
		vm.emission_energy_multiplier = 2.0
		visor_mesh.material_override = vm
	if ally_marker != null:
		ally_marker.visible = is_ally
	if name_label != null:
		name_label.text = callsign
		name_label.modulate = Color(0.45, 0.94, 1.0) if is_ally else Color(1.0, 0.55, 0.52)


func _trigger_hit_flash() -> void:
	_flash_timer = 0.1
	if _trim_mat != null:
		_trim_mat.albedo_color = Color(1.0, 0.95, 0.65)
		_trim_mat.emission_enabled = true
		_trim_mat.emission = Color(1.0, 0.92, 0.6)
		_trim_mat.emission_energy_multiplier = 1.8
