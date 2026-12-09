class_name ThrowableController
extends Node
## Manages player throwable selection (`5` armed slot, `Q` quick-throw, `T` cycle),
## backpack throwable consumption, physics arc launches, and HUD state notifications.

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/throwable_projectile.tscn")
const THROWABLE_IDS: Array[String] = [
	"grenade_frag", "grenade_smoke", "grenade_flash", "grenade_molotov"
]
const THROWABLE_LABELS: Dictionary = {
	"grenade_frag": "Frag",
	"grenade_smoke": "Smoke",
	"grenade_flash": "Light Bomb",
	"grenade_molotov": "Molotov",
}

@export var throw_speed: float = 19.5
@export var throw_cooldown: float = 0.55

var _player: PlayerController = null
var _inventory: InventoryComponent = null
var _selected_index: int = 0
var _is_armed: bool = false
var _cooldown: float = 0.0


## Binds player/inventory references, grants starter throwables, and syncs HUD state.
func _ready() -> void:
	_player = get_parent() as PlayerController
	if _player != null:
		_inventory = _player.get_node_or_null("InventoryComponent") as InventoryComponent
		if not _player.respawned.is_connected(_on_player_respawned):
			_player.respawned.connect(_on_player_respawned)
	if _inventory != null:
		if not _inventory.inventory_changed.is_connected(_on_inventory_changed):
			_inventory.inventory_changed.connect(_on_inventory_changed)
		if not _inventory.active_slot_changed.is_connected(_on_weapon_slot_changed):
			_inventory.active_slot_changed.connect(_on_weapon_slot_changed)
	call_deferred(&"grant_starter_throwables")


## Handles `Q` quick-throw, `T` cycle type, `5` armed throwable toggle, and `LMB` when armed.
func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _player.is_dead() or _player.is_inventory_open():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event.is_action_pressed(&"cycle_throwable"):
		cycle_throwable()
	elif event.is_action_pressed(&"slot_throwable"):
		set_armed(not _is_armed)
	elif event.is_action_pressed(&"quick_throw"):
		try_throw_active()
	elif _is_armed and event.is_action_pressed(&"fire"):
		try_throw_active()
		get_viewport().set_input_as_handled()


## Ticks down throw cooldown each frame.
func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)


## Grants starter tactical throwables (`2x Frag`, `1x Smoke`) so throwables work immediately.
func grant_starter_throwables() -> void:
	if _inventory == null:
		return
	if _inventory.get_ammo_count("grenade_frag") == 0:
		_inventory.add_item(ItemData.create_preset("grenade_frag"), 2)
	if _inventory.get_ammo_count("grenade_smoke") == 0:
		_inventory.add_item(ItemData.create_preset("grenade_smoke"), 1)
	_emit_state()


## Cycles to the next throwable type (preferring carried types when available).
func cycle_throwable() -> void:
	var start_idx: int = _selected_index
	for step: int in range(1, THROWABLE_IDS.size() + 1):
		var cand: int = (start_idx + step) % THROWABLE_IDS.size()
		if _get_count_for_id(THROWABLE_IDS[cand]) > 0:
			_selected_index = cand
			_emit_state()
			return
	_selected_index = (start_idx + 1) % THROWABLE_IDS.size()
	_emit_state()


## Sets whether slot `5` (dedicated throwable hold mode) is armed for `LMB` throws.
func set_armed(armed: bool) -> void:
	_is_armed = armed
	_emit_state()


## Returns true while dedicated slot `5` throwable mode is armed.
func is_armed() -> bool:
	return _is_armed


## Launches one unit of the selected throwable (or first available carried throwable).
func try_throw_active() -> bool:
	if _cooldown > 0.0 or _player == null or _inventory == null or PROJECTILE_SCENE == null:
		return false
	var chosen_id: String = THROWABLE_IDS[_selected_index]
	if _get_count_for_id(chosen_id) <= 0:
		chosen_id = _find_first_available_id()
	if chosen_id.is_empty():
		_is_armed = false
		_emit_state()
		return false

	if _inventory.consume_ammo(chosen_id, 1) <= 0:
		return false

	var item: ItemData = ItemData.create_preset(chosen_id)
	var proj: ThrowableProjectile = PROJECTILE_SCENE.instantiate() as ThrowableProjectile
	if proj == null:
		return false

	var aim_origin: Vector3 = _player.global_position + Vector3(0.0, 1.5, 0.0)
	var aim_dir: Vector3 = -_player.global_transform.basis.z
	if _player.camera_rig != null:
		var aim: Dictionary = _player.camera_rig.get_aim_ray(40.0)
		aim_origin = aim["origin"]
		aim_dir = aim["direction"]

	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	host.add_child(proj)
	proj.global_position = aim_origin + aim_dir * 0.85
	proj.launch(chosen_id, item.throwable_kind, aim_dir, throw_speed, _player)

	_cooldown = throw_cooldown
	if _get_count_for_id(chosen_id) <= 0:
		_is_armed = false
	_emit_state()
	return true


func _get_count_for_id(item_id: String) -> int:
	return _inventory.get_ammo_count(item_id) if _inventory != null else 0


func _find_first_available_id() -> String:
	for i: int in range(THROWABLE_IDS.size()):
		if _get_count_for_id(THROWABLE_IDS[i]) > 0:
			_selected_index = i
			return THROWABLE_IDS[i]
	return ""


func _on_inventory_changed(_cur_w: float, _max_w: float) -> void:
	_emit_state()


func _on_weapon_slot_changed(_slot_idx: int, _item: ItemData) -> void:
	if _is_armed:
		_is_armed = false
		_emit_state()


func _on_player_respawned() -> void:
	_is_armed = false
	_cooldown = 0.0
	call_deferred(&"grant_starter_throwables")


func _emit_state() -> void:
	var active_id: String = THROWABLE_IDS[_selected_index]
	var label: String = str(THROWABLE_LABELS.get(active_id, "Frag"))
	EventBus.emit_throwable_state(label, _get_count_for_id(active_id), _is_armed)
