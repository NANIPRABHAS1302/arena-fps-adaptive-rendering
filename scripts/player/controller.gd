class_name PlayerController
extends CharacterBody3D
## Player root CharacterBody3D coordinating vitals, armor mitigation, input routing,
## CharacterStateMachine locomotion/posture, InventoryComponent, and FPS/TPS CameraRig.

signal health_changed(current_health: int, max_health: int)
signal armor_changed(current_armor: int, max_armor: int)
signal died
signal respawned

const INTERACT_RANGE: float = 3.8
const PICKUP_COLLISION_MASK: int = 4

@export_group("Vitals")
@export var max_health: int = 100
@export var max_armor: int = 100

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var headroom_check: ShapeCast3D = $HeadroomCheck
@onready var body_visual: Node3D = $BodyVisual
@onready var state_machine: CharacterStateMachine = $CharacterStateMachine
@onready var camera_rig: CameraRig = $CameraRig
@onready var inventory: InventoryComponent = $InventoryComponent

var _current_health: int = 100
var _current_armor: int = 0
var _is_dead: bool = false
var _is_inventory_open: bool = false
var _spawn_transform: Transform3D = Transform3D.IDENTITY
var _nearby_pickups: Array[LootPickup] = []
var _focused_pickup: LootPickup = null
var _last_prompt_text: String = ""

## Initializes vitals, state machine, camera rig, inventory signals, and mouse capture.
func _ready() -> void:
	_spawn_transform = global_transform
	_current_health = max_health
	_current_armor = 0
	if state_machine != null:
		state_machine.setup(self, collision_shape, camera_rig, body_visual, headroom_check)
	if camera_rig != null:
		camera_rig.setup(self, body_visual)
	if not EventBus.inventory_overlay_toggled.is_connected(_on_inventory_overlay_toggled):
		EventBus.inventory_overlay_toggled.connect(_on_inventory_overlay_toggled)
	_emit_vitals()
	set_mouse_captured(true)

## Routes look motion, cursor capture, crouch, view toggle, interact, drop, and respawn.
func _unhandled_input(event: InputEvent) -> void:
	if _is_dead:
		if _is_restart_event(event):
			respawn()
		return
	if _is_inventory_open:
		return
	if event.is_action_pressed(&"ui_cancel"):
		set_mouse_captured(false)
		return
	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				set_mouse_captured(true)
				return
	if event.is_action_pressed(&"toggle_view_mode") and camera_rig != null:
		camera_rig.toggle_view_mode()
		return
	if event.is_action_pressed(&"crouch") and state_machine != null:
		state_machine.toggle_crouch()
		return
	if event.is_action_pressed(&"interact"):
		_try_interact_pickup()
		return
	if event.is_action_pressed(&"drop_item"):
		_try_drop_item()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if camera_rig != null:
			camera_rig.apply_look_delta((event as InputEventMouseMotion).relative)

## Steps smooth camera look and updates world loot pickup prompts each frame.
func _process(delta: float) -> void:
	if _is_dead:
		_publish_prompt("")
		return
	if not _is_inventory_open and camera_rig != null:
		camera_rig.step_look(delta)
	_update_focused_pickup()

## Delegates movement, sprint, crouch, coyote jump, and gravity to CharacterStateMachine.
func _physics_process(delta: float) -> void:
	if _is_dead or state_machine == null:
		velocity = Vector3.ZERO
		return
	if _is_inventory_open:
		state_machine.step_physics(delta, Vector2.ZERO, false, false)
		return
	var input_dir: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	state_machine.step_physics(
		delta, input_dir, Input.is_action_pressed(&"sprint"), Input.is_action_just_pressed(&"jump")
	)

## Captures or releases the mouse cursor depending on `captured`.
func set_mouse_captured(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

## Registers a LootPickup whose proximity Area3D the player has entered.
func register_nearby_pickup(pickup: LootPickup) -> void:
	if pickup != null and not _nearby_pickups.has(pickup):
		_nearby_pickups.append(pickup)

## Unregisters a LootPickup after the player leaves its proximity Area3D.
func unregister_nearby_pickup(pickup: LootPickup) -> void:
	_nearby_pickups.erase(pickup)

## Returns true while actively sprinting via CharacterStateMachine.
func is_sprinting() -> bool:
	return state_machine != null and state_machine.is_sprinting()

## Returns true while crouched via CharacterStateMachine.
func is_crouching() -> bool:
	return state_machine != null and state_machine.is_crouching()

## Returns true while the inventory overlay is open.
func is_inventory_open() -> bool:
	return _is_inventory_open

## Returns the player's current health points.
func get_health() -> int:
	return _current_health

## Returns the player's maximum health points.
func get_max_health() -> int:
	return max_health

## Returns the player's current armor durability (`0`..`max_armor`).
func get_armor() -> int:
	return _current_armor

## Returns the player's maximum armor durability.
func get_max_armor() -> int:
	return max_armor

## Returns true while the player is in the defeated state awaiting respawn.
func is_dead() -> bool:
	return _is_dead

## Restores up to `amount` health points; returns false if dead or at full health.
func heal(amount: int) -> bool:
	if _is_dead or amount <= 0 or _current_health >= max_health:
		return false
	_current_health = mini(max_health, _current_health + amount)
	_emit_health()
	return true

## Adds up to `amount` armor durability; returns false if dead or already at max armor.
func equip_armor(amount: int) -> bool:
	if _is_dead or amount <= 0 or _current_armor >= max_armor:
		return false
	_current_armor = mini(max_armor, _current_armor + amount)
	_emit_armor()
	return true

## Routes incoming damage through DamagePipeline armor mitigation before subtracting HP.
func take_damage(amount: int) -> void:
	if _is_dead or amount <= 0:
		return
	var mitigation: Dictionary = DamagePipeline.resolve_armor_mitigation(amount, _current_armor)
	var next_armor: int = int(mitigation["remaining_armor"])
	var hp_damage: int = int(mitigation["hp_damage"])
	if next_armor != _current_armor:
		_current_armor = next_armor
		_emit_armor()
	if hp_damage > 0:
		_current_health = maxi(0, _current_health - hp_damage)
		_emit_health()
	if _current_health <= 0:
		_is_dead = true
		_is_inventory_open = false
		velocity = Vector3.ZERO
		set_mouse_captured(false)
		died.emit()
		EventBus.player_died.emit("local_player")

## Updates the player's respawn transform (called when switching maps).
func set_spawn_transform(new_transform: Transform3D) -> void:
	_spawn_transform = new_transform

## Restores spawn position, posture, camera orientation, inventory, armor, and HP.
func respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_is_inventory_open = false
	if state_machine != null:
		state_machine.reset_states()
	if camera_rig != null:
		camera_rig.reset_look(rotation.y)
	if inventory != null:
		inventory.reset_loadout()
	_current_health = max_health
	_current_armor = 0
	_is_dead = false
	_emit_vitals()
	set_mouse_captured(true)
	respawned.emit()
	EventBus.player_respawned.emit("local_player")

func _emit_vitals() -> void:
	_emit_health()
	_emit_armor()

func _emit_health() -> void:
	health_changed.emit(_current_health, max_health)
	EventBus.player_health_changed.emit(_current_health, max_health)

func _emit_armor() -> void:
	armor_changed.emit(_current_armor, max_armor)
	EventBus.emit_player_armor(_current_armor, max_armor)

func _try_interact_pickup() -> void:
	if _focused_pickup == null or not is_instance_valid(_focused_pickup) or inventory == null:
		return
	if _focused_pickup.try_pickup(inventory):
		_nearby_pickups.erase(_focused_pickup)
		_focused_pickup = null
		_publish_prompt("")

func _try_drop_item() -> void:
	if inventory != null:
		inventory.drop_last_item(global_position + Vector3(0.0, 1.1, 0.0), -global_transform.basis.z)

func _update_focused_pickup() -> void:
	if _is_inventory_open:
		_focused_pickup = null
		_publish_prompt("")
		return
	_focused_pickup = _raycast_aimed_pickup()
	if _focused_pickup == null:
		_focused_pickup = _find_closest_nearby_pickup()
	if _focused_pickup != null and is_instance_valid(_focused_pickup):
		_publish_prompt(_focused_pickup.get_prompt_text(inventory))
	else:
		_publish_prompt("")

func _raycast_aimed_pickup() -> LootPickup:
	if camera_rig == null:
		return null
	var aim: Dictionary = camera_rig.get_aim_ray(INTERACT_RANGE)
	var origin: Vector3 = aim["origin"]
	var dir: Vector3 = aim["direction"]
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin, origin + dir * INTERACT_RANGE, PICKUP_COLLISION_MASK
	)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit["collider"] as LootPickup if (not hit.is_empty() and hit["collider"] is LootPickup) else null

func _find_closest_nearby_pickup() -> LootPickup:
	var best: LootPickup = null
	var best_dist: float = INF
	var i: int = _nearby_pickups.size() - 1
	while i >= 0:
		var candidate: LootPickup = _nearby_pickups[i]
		if not is_instance_valid(candidate):
			_nearby_pickups.remove_at(i)
		else:
			var d: float = global_position.distance_squared_to(candidate.global_position)
			if d < best_dist:
				best_dist = d
				best = candidate
		i -= 1
	return best

func _publish_prompt(prompt: String) -> void:
	if prompt != _last_prompt_text:
		_last_prompt_text = prompt
		EventBus.emit_interact_prompt(prompt)

func _on_inventory_overlay_toggled(is_open: bool) -> void:
	_is_inventory_open = is_open
	if not _is_dead:
		set_mouse_captured(not is_open)

func _is_restart_event(event: InputEvent) -> bool:
	if event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_accept"):
		return true
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var code: Key = key_event.physical_keycode
			return code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE
	return false
