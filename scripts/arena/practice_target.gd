class_name PracticeTarget
extends StaticBody3D
## Grey-box practice target that responds to hitscan damage with a brief hit flash
## and awards score points for Milestone 2 weapon testing.

@export var max_health: float = 100.0
@export var hit_score: int = 10
@export var break_bonus_score: int = 50
@export var flash_duration: float = 0.14
@export var base_color: Color = Color(0.85, 0.38, 0.16, 1.0)
@export var hit_flash_color: Color = Color(1.0, 0.18, 0.12, 1.0)
@export var reset_flash_color: Color = Color(0.22, 0.92, 0.45, 1.0)

@onready var mesh_instance: MeshInstance3D = $MeshInstance3D

var _current_health: float = 100.0
var _flash_timer: float = 0.0
var _material: StandardMaterial3D = null


## Initializes target health and creates a unique material instance for hit flashing.
func _ready() -> void:
	_current_health = max_health
	var unique_mat: StandardMaterial3D = StandardMaterial3D.new()
	unique_mat.albedo_color = base_color
	unique_mat.roughness = 0.65
	unique_mat.emission_enabled = false
	_material = unique_mat
	if mesh_instance != null:
		mesh_instance.material_override = _material


## Decays the active hit-flash highlight back to the neutral target material.
func _process(delta: float) -> void:
	if _flash_timer <= 0.0:
		return
	_flash_timer = maxf(0.0, _flash_timer - delta)
	if _flash_timer <= 0.0 and _material != null:
		_material.albedo_color = base_color
		_material.emission_enabled = false


## Applies hitscan damage, triggers visual feedback, and returns earned score points.
func apply_hit(damage: float, _hit_position: Vector3) -> int:
	_current_health -= maxf(0.0, damage)
	var earned_score: int = hit_score
	if _current_health <= 0.0:
		earned_score += break_bonus_score
		reset_target()
		_trigger_flash(reset_flash_color)
	else:
		_trigger_flash(hit_flash_color)
	return earned_score


## Resets the target back to full health for continuous shooting practice.
func reset_target() -> void:
	_current_health = max_health


## Returns the target's remaining health value.
func get_health() -> float:
	return _current_health


func _trigger_flash(flash_color: Color) -> void:
	_flash_timer = flash_duration
	if _material != null:
		_material.albedo_color = flash_color
		_material.emission_enabled = true
		_material.emission = flash_color
		_material.emission_energy_multiplier = 1.6
