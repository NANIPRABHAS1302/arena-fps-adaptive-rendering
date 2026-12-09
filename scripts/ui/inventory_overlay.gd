class_name InventoryOverlay
extends Control
## Interactive backpack & equipment overlay toggled via `Tab` / `I`.
## Displays equipped weapon slots (1-4), active weapon attachments (Detach),
## backpack items with Use/Equip/Drop buttons, and live weight (kg).

@onready var weight_label: Label = $Panel/Margin/VBox/Header/WeightLabel
@onready var weight_bar: ProgressBar = $Panel/Margin/VBox/WeightBar
@onready var slots_box: VBoxContainer = $Panel/Margin/VBox/Columns/SlotsCol/SlotsBox
@onready var mods_box: VBoxContainer = $Panel/Margin/VBox/Columns/SlotsCol/ModsBox
@onready var backpack_box: VBoxContainer = $Panel/Margin/VBox/Columns/BagCol/Scroll/BackpackBox

var _player: PlayerController = null
var _inventory: InventoryComponent = null


## Starts hidden until toggled open by the player.
func _ready() -> void:
	visible = false
	if not EventBus.shop_overlay_toggled.is_connected(_on_shop_toggled):
		EventBus.shop_overlay_toggled.connect(_on_shop_toggled)


## Toggles visibility on `toggle_inventory` (`Tab` / `I`) or closes on `ui_cancel` (`Esc`).
func _unhandled_input(event: InputEvent) -> void:
	if _player != null and _player.is_dead():
		return
	if event.is_action_pressed(&"toggle_inventory"):
		set_overlay_open(not visible)
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed(&"ui_cancel"):
		set_overlay_open(false)
		get_viewport().set_input_as_handled()


## Binds this overlay to `player` and `inventory` signals and refreshes display contents.
func bind(player: PlayerController, inventory: InventoryComponent) -> void:
	_player = player
	_inventory = inventory
	if _inventory != null:
		if not _inventory.inventory_changed.is_connected(_on_inventory_changed):
			_inventory.inventory_changed.connect(_on_inventory_changed)
		if not _inventory.active_slot_changed.is_connected(_on_active_slot_changed):
			_inventory.active_slot_changed.connect(_on_active_slot_changed)
	refresh()


## Opens or closes the inventory panel and emits EventBus overlay toggle state.
func set_overlay_open(open: bool) -> void:
	if visible == open:
		return
	visible = open
	if visible:
		refresh()
	EventBus.inventory_overlay_toggled.emit(visible)


## Rebuilds equipped slots, active weapon mods, backpack rows, and weight progress bar.
func refresh() -> void:
	if _inventory == null:
		return
	var cur_w: float = _inventory.get_current_weight_kg()
	var max_w: float = _inventory.get_max_weight_kg()
	if weight_label != null:
		weight_label.text = "%.2f / %.1f kg" % [cur_w, max_w]
	if weight_bar != null:
		weight_bar.max_value = max_w
		weight_bar.value = cur_w

	_rebuild_equipped_slots()
	_rebuild_active_mods()
	_rebuild_backpack_rows()


func _rebuild_equipped_slots() -> void:
	if slots_box == null:
		return
	_clear_children(slots_box)
	var active_slot: int = _inventory.get_active_slot()
	var idx: int = 0
	while idx < InventoryComponent.SLOT_COUNT:
		var weapon: ItemData = _inventory.get_slot_weapon(idx)
		var btn: Button = Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix: String = "> " if idx == active_slot else "  "
		if weapon != null:
			btn.text = "%s[%d] %s (%.1f kg)" % [prefix, idx + 1, weapon.display_name, weapon.unit_weight_kg]
		else:
			btn.text = "%s[%d] Empty" % [prefix, idx + 1]
		var target_idx: int = idx
		btn.pressed.connect(func() -> void: _inventory.select_slot(target_idx))
		slots_box.add_child(btn)
		idx += 1


func _rebuild_active_mods() -> void:
	if mods_box == null:
		return
	_clear_children(mods_box)
	var mods: Array[AttachmentData] = _inventory.get_active_attachments()
	if mods.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Iron Sights (no mods attached)"
		mods_box.add_child(empty_lbl)
		return
	for att: AttachmentData in mods:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "[%s] %s" % [att.get_slot_name(), att.display_name]
		row.add_child(lbl)
		var detach_btn: Button = Button.new()
		detach_btn.text = "Detach"
		var slot_type: AttachmentData.SlotType = att.slot_type
		detach_btn.pressed.connect(func() -> void: _on_detach_pressed(slot_type))
		row.add_child(detach_btn)
		mods_box.add_child(row)


func _rebuild_backpack_rows() -> void:
	if backpack_box == null:
		return
	_clear_children(backpack_box)
	var entries: Array[Dictionary] = _inventory.get_backpack_entries()
	if entries.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Backpack is empty."
		backpack_box.add_child(empty_lbl)
		return

	var i: int = 0
	while i < entries.size():
		var entry: Dictionary = entries[i]
		var item: ItemData = entry["item"] as ItemData
		var qty: int = int(entry["quantity"])
		if item != null:
			backpack_box.add_child(_create_backpack_row(i, item, qty))
		i += 1


func _create_backpack_row(index: int, item: ItemData, qty: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var lbl: Label = Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stack_weight: float = item.unit_weight_kg * float(qty)
	lbl.text = "%s x%d  (%.2f kg)" % [item.display_name, qty, stack_weight]
	row.add_child(lbl)

	if item.category == ItemData.Category.CONSUMABLE:
		var use_btn: Button = Button.new()
		use_btn.text = "Use"
		use_btn.pressed.connect(func() -> void: _on_use_pressed(index))
		row.add_child(use_btn)
	elif item.category == ItemData.Category.ATTACHMENT or item.category == ItemData.Category.ARMOR:
		var equip_btn: Button = Button.new()
		equip_btn.text = "Equip"
		equip_btn.pressed.connect(func() -> void: _on_use_pressed(index))
		row.add_child(equip_btn)

	var drop_btn: Button = Button.new()
	drop_btn.text = "Drop"
	drop_btn.pressed.connect(func() -> void: _on_drop_pressed(index))
	row.add_child(drop_btn)
	return row


func _on_use_pressed(index: int) -> void:
	if _inventory != null and _player != null:
		var entries: Array[Dictionary] = _inventory.get_backpack_entries()
		var started: bool = _inventory.use_backpack_item(index, _player)
		if started and index >= 0 and index < entries.size():
			var item: ItemData = entries[index]["item"] as ItemData
			if item != null and item.category == ItemData.Category.CONSUMABLE:
				set_overlay_open(false)


func _on_shop_toggled(shop_open: bool) -> void:
	if shop_open and visible:
		set_overlay_open(false)


func _on_detach_pressed(slot_type: AttachmentData.SlotType) -> void:
	if _inventory != null:
		_inventory.detach_attachment(slot_type)


func _on_drop_pressed(index: int) -> void:
	if _inventory != null and _player != null:
		var origin: Vector3 = _player.global_position + Vector3(0.0, 1.1, 0.0)
		var forward: Vector3 = -_player.global_transform.basis.z
		_inventory.drop_backpack_item(index, origin, forward)


func _on_inventory_changed(_cur_w: float, _max_w: float) -> void:
	if visible:
		refresh()


func _on_active_slot_changed(_slot_index: int, _weapon: ItemData) -> void:
	if visible:
		refresh()


func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		child.queue_free()
