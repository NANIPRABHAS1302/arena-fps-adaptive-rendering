class_name ConsumableEffects
extends Node
## Handles timed recovery consumables (First-Aid Packet, Field Medikit, Energy Drink,
## Cool Drink), quick-heal hotkey (`H`), HP regeneration, sprint boost, and burn resistance.

const QUICK_HEAL_ORDER: Array[String] = [
	"first_aid", "medkit", "cool_drink", "energy_drink"
]

var _player: PlayerController = null
var _inventory: InventoryComponent = null
var _recoil_ctrl: RecoilController = null

var _use_item: ItemData = null
var _use_elapsed: float = 0.0
var _use_duration: float = 0.0

var _energy_timer: float = 0.0
var _regen_timer: float = 0.0
var _regen_accum: float = 0.0
var _cool_timer: float = 0.0


## Binds player, inventory, and recoil controller references and hooks respawn reset.
func _ready() -> void:
	_player = get_parent() as PlayerController
	if _player != null:
		_inventory = _player.get_node_or_null("InventoryComponent") as InventoryComponent
		_recoil_ctrl = _player.get_node_or_null(
			"CameraRig/FirstPersonCamera/WeaponMount/RecoilController"
		) as RecoilController
		if not _player.respawned.is_connected(reset_effects):
			_player.respawned.connect(reset_effects)
	_emit_buff_state()


## Routes `H` (`use_quick_heal`) to consume the best available recovery item.
func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _player.is_dead() or _player.is_inventory_open():
		return
	if event.is_action_pressed(&"use_quick_heal"):
		try_quick_heal()


## Advances timed consumable channel, Energy Drink HP regen, and drink buff timers.
func _process(delta: float) -> void:
	if _player == null or _player.is_dead():
		if _use_item != null:
			_cancel_use()
		return

	var dirty: bool = false
	if _use_item != null:
		_use_elapsed += delta
		dirty = true
		if _use_elapsed >= _use_duration:
			_complete_use()

	if _regen_timer > 0.0:
		_regen_timer = maxf(0.0, _regen_timer - delta)
		_regen_accum += 3.0 * delta
		if _regen_accum >= 1.0:
			var whole: int = int(floor(_regen_accum))
			_regen_accum -= float(whole)
			_player.heal(whole)

	if _energy_timer > 0.0:
		_energy_timer = maxf(0.0, _energy_timer - delta)
		dirty = true
		if _energy_timer <= 0.0:
			_apply_sprint_boost(1.0)

	if _cool_timer > 0.0:
		_cool_timer = maxf(0.0, _cool_timer - delta)
		dirty = true
		if _cool_timer <= 0.0:
			_apply_recoil_cool_boost(1.0)

	if dirty:
		_emit_buff_state()


## Starts timed consumption of `item` (returns false if busy or HP already full for medkits).
func start_use_item(item: ItemData) -> bool:
	if item == null or _player == null or _player.is_dead() or _inventory == null:
		return false
	if _use_item != null:
		return false
	if _inventory.get_ammo_count(item.item_id) <= 0:
		return false
	var is_pure_heal: bool = item.consumable_kind == "first_aid" or item.consumable_kind == "medikit"
	if is_pure_heal and _player.get_health() >= _player.get_max_health():
		return false

	_use_item = item
	_use_elapsed = 0.0
	_use_duration = maxf(0.25, item.use_time_sec)
	_emit_buff_state()
	return true


## Picks and starts the most appropriate recovery item in the backpack (`H` hotkey).
func try_quick_heal() -> bool:
	if _player == null or _inventory == null or _use_item != null:
		return false
	var missing_hp: int = _player.get_max_health() - _player.get_health()
	var priority: Array[String] = []
	if missing_hp >= 40:
		priority.assign(["medkit", "first_aid", "cool_drink", "energy_drink"])
	else:
		priority.assign(QUICK_HEAL_ORDER)
	for id: String in priority:
		if _inventory.get_ammo_count(id) > 0:
			if start_use_item(ItemData.create_preset(id)):
				return true
	return false


## Returns true while either Energy Drink or Cool Drink buff is active (boosts stamina).
func has_active_drink_buff() -> bool:
	return _energy_timer > 0.0 or _cool_timer > 0.0


## Returns thermal/burn damage multiplier (`0.5` while Cool Drink is active, else `1.0`).
func get_burn_damage_multiplier() -> float:
	return 0.5 if _cool_timer > 0.0 else 1.0


## Returns true while a consumable use animation/channel is in progress.
func is_using_consumable() -> bool:
	return _use_item != null


## Clears active consumable channels, regeneration, and drink buffs (on respawn).
func reset_effects() -> void:
	_use_item = null
	_use_elapsed = 0.0
	_use_duration = 0.0
	_energy_timer = 0.0
	_regen_timer = 0.0
	_regen_accum = 0.0
	_cool_timer = 0.0
	_apply_sprint_boost(1.0)
	_apply_recoil_cool_boost(1.0)
	_emit_buff_state()


func _complete_use() -> void:
	var item: ItemData = _use_item
	_use_item = null
	_use_elapsed = 0.0
	_use_duration = 0.0
	if item == null or _inventory == null or _player == null:
		return
	if _inventory.consume_ammo(item.item_id, 1) <= 0:
		_emit_buff_state()
		return

	match item.consumable_kind:
		"first_aid":
			_player.heal(20)
		"medikit":
			_player.heal(60)
		"energy_drink":
			_regen_timer = 5.0
			_energy_timer = 12.0
			_apply_sprint_boost(1.2)
		"cool_drink":
			_player.heal(25)
			_cool_timer = 15.0
			_apply_recoil_cool_boost(1.45)
		_:
			_player.heal(item.heal_amount)
	_emit_buff_state()


func _cancel_use() -> void:
	_use_item = null
	_use_elapsed = 0.0
	_use_duration = 0.0
	_emit_buff_state()


func _apply_sprint_boost(mult: float) -> void:
	if _player != null and _player.state_machine != null:
		_player.state_machine.set_sprint_boost_multiplier(mult)


func _apply_recoil_cool_boost(mult: float) -> void:
	if _recoil_ctrl != null:
		_recoil_ctrl.set_recovery_multiplier(mult)


func _emit_buff_state() -> void:
	var progress: float = clampf(_use_elapsed / _use_duration, 0.0, 1.0) if (_use_item != null and _use_duration > 0.0) else 0.0
	var active_name: String = _use_item.display_name if _use_item != null else ""
	EventBus.emit_consumable_buff(_energy_timer, _cool_timer, progress, active_name)
