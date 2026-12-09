class_name InventoryComponent
extends Node
## Manages player weapon slots (1-4), primary weapon attachments, armor & consumable
## equipping, weight-limited backpack stacks, and physical world item drops.

signal inventory_changed(current_weight_kg: float, max_weight_kg: float)
signal active_slot_changed(slot_index: int, weapon_item: ItemData)

const SLOT_PRIMARY_1: int = 0
const SLOT_PRIMARY_2: int = 1
const SLOT_SIDEARM: int = 2
const SLOT_MELEE: int = 3
const SLOT_COUNT: int = 4

@export_range(5.0, 100.0, 0.5) var max_weight_kg: float = 25.0
@export var loot_pickup_scene: PackedScene = preload("res://scenes/loot_pickup.tscn")

var _weapon_slots: Array[ItemData] = []
var _slot_mag_ammo: Array[int] = [0, 0, 0, 0]
var _active_slot: int = SLOT_PRIMARY_1
var _backpack: Array[Dictionary] = []
var _attachments: AttachmentLoadout = AttachmentLoadout.new()
var _current_weight_kg: float = 0.0

## Initializes the default 4-slot loadout and starting reserve backpack supplies.
func _ready() -> void:
	reset_loadout()

## Restores default weapons, magazines, cleared attachments, and starting backpack supplies.
func reset_loadout() -> void:
	_weapon_slots = [
		ItemData.create_preset("rifle"), ItemData.create_preset("shotgun"),
		ItemData.create_preset("pistol"), ItemData.create_preset("knife"),
	]
	_slot_mag_ammo = [30, 8, 12, 0]
	_active_slot = SLOT_PRIMARY_1
	_attachments.clear()
	_backpack.clear()
	_add_without_notify(ItemData.create_preset("ammo_rifle"), 120)
	_add_without_notify(ItemData.create_preset("ammo_shotgun"), 32)
	_add_without_notify(ItemData.create_preset("ammo_pistol"), 48)
	_add_without_notify(ItemData.create_preset("medkit"), 1)
	_sync_weight_and_emit()
	_notify_active_slot()

## Selects an equipped weapon slot (`0`..`3`) and notifies weapon/HUD listeners.
func select_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SLOT_COUNT or slot_index == _active_slot or _weapon_slots[slot_index] == null:
		return false
	_active_slot = slot_index
	_notify_active_slot()
	return true

## Returns true if at least one unit of `item` (or all `quantity` if non-stackable) fits weight.
func can_add_item(item: ItemData, quantity: int = 1) -> bool:
	if item == null or quantity <= 0:
		return false
	var req: float = item.unit_weight_kg if item.stackable else item.unit_weight_kg * float(quantity)
	return _current_weight_kg + req <= max_weight_kg + 0.001

## Adds up to `quantity` units into backpack stacks respecting `max_weight_kg`; returns added count.
func add_item(item: ItemData, quantity: int = 1) -> int:
	if item == null or quantity <= 0:
		return 0
	var added: int = _add_without_notify(item, quantity)
	if added > 0:
		_sync_weight_and_emit()
	return added

## Removes up to `quantity` rounds matching `ammo_type_id` from backpack; returns consumed count.
func consume_ammo(ammo_type_id: String, quantity: int) -> int:
	if ammo_type_id.is_empty() or quantity <= 0:
		return 0
	var remaining: int = quantity
	var idx: int = _backpack.size() - 1
	while idx >= 0 and remaining > 0:
		var entry_item: ItemData = _backpack[idx]["item"] as ItemData
		if entry_item != null and entry_item.item_id == ammo_type_id:
			var stack_qty: int = int(_backpack[idx]["quantity"])
			var take: int = mini(stack_qty, remaining)
			remaining -= take
			if stack_qty - take <= 0:
				_backpack.remove_at(idx)
			else:
				_backpack[idx]["quantity"] = stack_qty - take
		idx -= 1
	var consumed: int = quantity - remaining
	if consumed > 0:
		_sync_weight_and_emit()
	return consumed

## Returns total reserve rounds in the backpack matching `ammo_type_id`.
func get_ammo_count(ammo_type_id: String) -> int:
	if ammo_type_id.is_empty():
		return 0
	var total: int = 0
	for entry: Dictionary in _backpack:
		var item: ItemData = entry["item"] as ItemData
		if item != null and item.item_id == ammo_type_id:
			total += int(entry["quantity"])
	return total

## Uses a consumable, equips armor, or attaches a weapon mod from `backpack_index`.
func use_backpack_item(backpack_index: int, player: PlayerController) -> bool:
	if player == null or backpack_index < 0 or backpack_index >= _backpack.size():
		return false
	var item: ItemData = _backpack[backpack_index]["item"] as ItemData
	if item == null:
		return false
	if item.category == ItemData.Category.ATTACHMENT:
		return equip_attachment_from_backpack(backpack_index)
	if item.category == ItemData.Category.ARMOR:
		if not player.equip_gear_item(item):
			return false
		_decrement_backpack_entry(backpack_index, 1)
		_sync_weight_and_emit()
		return true
	if item.category == ItemData.Category.CONSUMABLE:
		return player.start_consumable_use(item)
	return false

## Equips an ATTACHMENT item from `backpack_index` onto the active primary weapon (or Primary 1).
func equip_attachment_from_backpack(backpack_index: int) -> bool:
	if backpack_index < 0 or backpack_index >= _backpack.size():
		return false
	var item: ItemData = _backpack[backpack_index]["item"] as ItemData
	if item == null or item.category != ItemData.Category.ATTACHMENT:
		return false
	var target_slot: int = _active_slot if _active_slot <= SLOT_PRIMARY_2 else SLOT_PRIMARY_1
	var att: AttachmentData = AttachmentData.create_preset(item.attachment_id)
	_decrement_backpack_entry(backpack_index, 1)
	var replaced: AttachmentData = _attachments.equip(target_slot, att)
	if replaced != null:
		_backpack.append({"item": ItemData.create_preset(replaced.attachment_id), "quantity": 1})
	_sync_weight_and_emit()
	_emit_attachment_update(target_slot)
	return true

## Detaches an attachment from `slot_type` on the active primary weapon back into the backpack.
func detach_attachment(slot_type: AttachmentData.SlotType) -> bool:
	var target_slot: int = _active_slot if _active_slot <= SLOT_PRIMARY_2 else SLOT_PRIMARY_1
	var removed: AttachmentData = _attachments.detach(target_slot, slot_type)
	if removed == null:
		return false
	_backpack.append({"item": ItemData.create_preset(removed.attachment_id), "quantity": 1})
	set_slot_mag_ammo(target_slot, get_slot_mag_ammo(target_slot))
	_sync_weight_and_emit()
	_emit_attachment_update(target_slot)
	return true

## Drops a backpack stack (or ammo box chunk) as a physical LootPickup in front of the player.
func drop_backpack_item(backpack_index: int, drop_origin: Vector3, drop_forward: Vector3) -> bool:
	if loot_pickup_scene == null or backpack_index < 0 or backpack_index >= _backpack.size():
		return false
	var item: ItemData = _backpack[backpack_index]["item"] as ItemData
	var stack_qty: int = int(_backpack[backpack_index]["quantity"])
	if item == null or stack_qty <= 0:
		return false
	var drop_qty: int = mini(stack_qty, 30) if item.category == ItemData.Category.AMMO else 1
	_decrement_backpack_entry(backpack_index, drop_qty)
	_spawn_world_pickup(item, drop_qty, drop_origin, drop_forward)
	_sync_weight_and_emit()
	return true

## Drops the last item stack in the backpack (bound to quick-drop `G` key).
func drop_last_item(drop_origin: Vector3, drop_forward: Vector3) -> bool:
	return not _backpack.is_empty() and drop_backpack_item(_backpack.size() - 1, drop_origin, drop_forward)

## Returns the currently equipped `ItemData` weapon resource.
func get_active_weapon() -> ItemData:
	return _weapon_slots[_active_slot]

## Returns the active weapon slot index (`0`..`3`).
func get_active_slot() -> int:
	return _active_slot

## Returns the `ItemData` stored in weapon slot `slot_index` (`0`..`3`).
func get_slot_weapon(slot_index: int) -> ItemData:
	return _weapon_slots[slot_index] if slot_index >= 0 and slot_index < SLOT_COUNT else null

## Returns effective magazine capacity for `slot_index` including any magazine attachment bonus.
func get_effective_mag_size(slot_index: int) -> int:
	var weapon: ItemData = get_slot_weapon(slot_index)
	if weapon == null or not weapon.uses_ammo():
		return 0
	var mods: Dictionary = _attachments.get_modifiers(slot_index)
	return weapon.mag_size + int(mods["mag_capacity_bonus"])

## Returns the current magazine round count for `slot_index`.
func get_slot_mag_ammo(slot_index: int) -> int:
	return _slot_mag_ammo[slot_index] if slot_index >= 0 and slot_index < SLOT_COUNT else 0

## Updates the current magazine round count for `slot_index`.
func set_slot_mag_ammo(slot_index: int, amount: int) -> void:
	if slot_index >= 0 and slot_index < SLOT_COUNT:
		_slot_mag_ammo[slot_index] = clampi(amount, 0, get_effective_mag_size(slot_index))

## Returns aggregated attachment modifiers for the active weapon slot.
func get_active_attachment_modifiers() -> Dictionary:
	return _attachments.get_modifiers(_active_slot)

## Returns equipped AttachmentData list for the active primary weapon slot.
func get_active_attachments() -> Array[AttachmentData]:
	var target_slot: int = _active_slot if _active_slot <= SLOT_PRIMARY_2 else SLOT_PRIMARY_1
	return _attachments.get_attached_list(target_slot)

## Returns the compact HUD badge summary for the active weapon's attachments.
func get_active_attachment_summary() -> String:
	return _attachments.get_summary_text(_active_slot) if _active_slot <= SLOT_PRIMARY_2 else "No Mod Slots"

## Returns a shallow copy of backpack item stacks for UI rendering.
func get_backpack_entries() -> Array[Dictionary]:
	var copy_list: Array[Dictionary] = []
	for entry: Dictionary in _backpack:
		copy_list.append(entry.duplicate())
	return copy_list

## Returns total carried weight in kilograms (weapons, attachments, and backpack).
func get_current_weight_kg() -> float:
	return _current_weight_kg

## Returns configured maximum carry weight in kilograms.
func get_max_weight_kg() -> float:
	return max_weight_kg

## Updates maximum backpack carry weight (used by Tactical Armory upgrades).
func set_max_weight_kg(new_max_kg: float) -> void:
	max_weight_kg = clampf(new_max_kg, 10.0, 100.0)
	_sync_weight_and_emit()

func _decrement_backpack_entry(index: int, amount: int) -> void:
	var next_qty: int = int(_backpack[index]["quantity"]) - amount
	if next_qty <= 0:
		_backpack.remove_at(index)
	else:
		_backpack[index]["quantity"] = next_qty

func _add_without_notify(item: ItemData, quantity: int) -> int:
	var free_w: float = maxf(0.0, max_weight_kg - _current_weight_kg)
	var max_fit: int = quantity if item.unit_weight_kg <= 0.0001 else int(floor((free_w + 0.001) / item.unit_weight_kg))
	var to_add: int = mini(quantity, max_fit)
	if to_add <= 0 or (not item.stackable and to_add < quantity):
		return 0
	var remaining: int = to_add
	if item.stackable:
		for entry: Dictionary in _backpack:
			var existing: ItemData = entry["item"] as ItemData
			if existing != null and existing.item_id == item.item_id:
				var cur_qty: int = int(entry["quantity"])
				var put: int = mini(item.max_stack - cur_qty, remaining)
				if put > 0:
					entry["quantity"] = cur_qty + put
					remaining -= put
					if remaining <= 0:
						break
	while remaining > 0:
		var chunk: int = mini(item.max_stack, remaining) if item.stackable else 1
		_backpack.append({"item": item, "quantity": chunk})
		remaining -= chunk
	_recalculate_weight()
	return to_add

func _spawn_world_pickup(item: ItemData, quantity: int, drop_origin: Vector3, drop_forward: Vector3) -> void:
	var pickup: LootPickup = loot_pickup_scene.instantiate() as LootPickup
	if pickup == null:
		return
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	host.add_child(pickup)
	var flat_fwd: Vector3 = Vector3(drop_forward.x, 0.0, drop_forward.z)
	flat_fwd = flat_fwd.normalized() if flat_fwd.length_squared() >= 0.001 else Vector3.FORWARD
	pickup.global_position = Vector3(drop_origin.x + flat_fwd.x * 1.4, maxf(0.45, drop_origin.y - 0.9), drop_origin.z + flat_fwd.z * 1.4)
	pickup.configure(item, quantity)

func _recalculate_weight() -> void:
	var total: float = _attachments.get_total_weight_kg()
	for weapon: ItemData in _weapon_slots:
		if weapon != null:
			total += weapon.unit_weight_kg
	for entry: Dictionary in _backpack:
		var item: ItemData = entry["item"] as ItemData
		if item != null:
			total += item.unit_weight_kg * float(entry["quantity"])
	_current_weight_kg = total

func _sync_weight_and_emit() -> void:
	_recalculate_weight()
	inventory_changed.emit(_current_weight_kg, max_weight_kg)
	EventBus.emit_inventory_changed(_current_weight_kg, max_weight_kg, _backpack.size())

func _notify_active_slot() -> void:
	var active_weapon: ItemData = _weapon_slots[_active_slot]
	active_slot_changed.emit(_active_slot, active_weapon)
	EventBus.active_slot_changed.emit(_active_slot, active_weapon)
	_emit_attachment_update(_active_slot)

func _emit_attachment_update(slot_index: int) -> void:
	if slot_index == _active_slot:
		EventBus.emit_weapon_attachments(_active_slot, get_active_attachment_summary())
