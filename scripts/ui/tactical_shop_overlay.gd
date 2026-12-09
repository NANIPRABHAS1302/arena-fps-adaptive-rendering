class_name TacticalShopOverlay
extends Control
## In-match Tactical Armory & Upgrade Shop toggled via `B` (`toggle_shop`).
## Runs with `PROCESS_MODE_ALWAYS`, releases cursor while open, and provides
## supply purchases plus Lv. I-III Vest, Helmet, Primary Weapon, and Backpack upgrades.

const SUPPLY_CATALOG: Array[Dictionary] = [
	{"id": "grenade_frag", "label": "Frag Grenade", "qty": 1, "cost": 120},
	{"id": "grenade_smoke", "label": "Smoke Grenade", "qty": 1, "cost": 100},
	{"id": "grenade_flash", "label": "Light Bomb (Flash)", "qty": 1, "cost": 110},
	{"id": "grenade_molotov", "label": "Molotov Cocktail", "qty": 1, "cost": 130},
	{"id": "first_aid", "label": "First-Aid Packet (+20 HP)", "qty": 1, "cost": 60},
	{"id": "medkit", "label": "Field Medikit (+60 HP)", "qty": 1, "cost": 150},
	{"id": "energy_drink", "label": "Energy Drink (+Speed)", "qty": 1, "cost": 80},
	{"id": "cool_drink", "label": "Cool Drink (+Coolant)", "qty": 1, "cost": 75},
	{"id": "ammo_rifle", "label": "5.56mm Rifle Ammo x30", "qty": 30, "cost": 50},
	{"id": "ammo_shotgun", "label": "12G Shotgun Shells x12", "qty": 12, "cost": 50},
	{"id": "ammo_pistol", "label": "9mm Pistol Ammo x24", "qty": 24, "cost": 50},
]

@onready var credits_label: Label = $Panel/Margin/VBox/Header/CreditsLabel
@onready var status_label: Label = $Panel/Margin/VBox/StatusLabel
@onready var supply_box: VBoxContainer = $Panel/Margin/VBox/Columns/SupplyCol/Scroll/SupplyBox
@onready var upgrade_box: VBoxContainer = $Panel/Margin/VBox/Columns/UpgradeCol/UpgradeBox
@onready var close_btn: Button = $Panel/Margin/VBox/Header/CloseBtn

var _player: PlayerController = null
var _economy: TacticalEconomy = null
var _armor_gear: ArmorGearComponent = null
var _inventory: InventoryComponent = null


## Initializes hidden shop state, always-process mode, and close button handler.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if close_btn != null and not close_btn.pressed.is_connected(_on_close_pressed):
		close_btn.pressed.connect(_on_close_pressed)
	if not EventBus.credits_changed.is_connected(_on_credits_changed):
		EventBus.credits_changed.connect(_on_credits_changed)
	if not EventBus.inventory_overlay_toggled.is_connected(_on_inventory_toggled):
		EventBus.inventory_overlay_toggled.connect(_on_inventory_toggled)


## Toggles shop visibility on `B` (`toggle_shop`) or closes on `Esc` (`ui_cancel`).
func _unhandled_input(event: InputEvent) -> void:
	if _player != null and _player.is_dead():
		return
	if event.is_action_pressed(&"toggle_shop"):
		set_shop_open(not visible)
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed(&"ui_cancel"):
		set_shop_open(false)
		get_viewport().set_input_as_handled()


## Binds the shop overlay to `player` economy, armor gear, and inventory components.
func bind(player: PlayerController) -> void:
	_player = player
	if _player != null:
		_economy = _player.get_node_or_null("TacticalEconomy") as TacticalEconomy
		_armor_gear = _player.get_node_or_null("ArmorGearComponent") as ArmorGearComponent
		_inventory = _player.get_node_or_null("InventoryComponent") as InventoryComponent
	refresh()


## Opens or closes the shop overlay and notifies EventBus to release/recapture cursor.
func set_shop_open(open: bool) -> void:
	if visible == open:
		return
	visible = open
	if visible:
		if status_label != null:
			status_label.text = "Select supplies or upgrades. Earn CR by hitting & eliminating enemies."
		refresh()
	EventBus.emit_shop_overlay(visible)


## Rebuilds the credits header, supply rows, and upgrade buttons.
func refresh() -> void:
	if _economy == null:
		return
	var cr: int = _economy.get_credits()
	if credits_label != null:
		credits_label.text = "CREDITS: %d CR" % cr
	_rebuild_supplies(cr)
	_rebuild_upgrades(cr)


func _rebuild_supplies(credits: int) -> void:
	if supply_box == null:
		return
	_clear_children(supply_box)
	for entry: Dictionary in SUPPLY_CATALOG:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = str(entry["label"])
		row.add_child(lbl)

		var cost: int = int(entry["cost"])
		var btn: Button = Button.new()
		btn.text = "%d CR" % cost
		btn.disabled = credits < cost
		var item_id: String = str(entry["id"])
		var qty: int = int(entry["qty"])
		btn.pressed.connect(func() -> void: _handle_result(_economy.buy_supply(item_id, cost, qty)))
		row.add_child(btn)
		supply_box.add_child(row)


func _rebuild_upgrades(credits: int) -> void:
	if upgrade_box == null:
		return
	_clear_children(upgrade_box)

	var v_lvl: int = _armor_gear.get_vest_level() if _armor_gear != null else 0
	_add_upgrade_row(
		"Ballistic Vest (Lv. %d -> %s)" % [v_lvl, "MAX" if v_lvl >= 3 else "Lv. %d" % (v_lvl + 1)],
		TacticalEconomy.VEST_COSTS[v_lvl + 1] if v_lvl < 3 else -1,
		credits,
		func() -> void: _handle_result(_economy.upgrade_vest())
	)

	var h_lvl: int = _armor_gear.get_helmet_level() if _armor_gear != null else 0
	_add_upgrade_row(
		"Tactical Helmet (Lv. %d -> %s)" % [h_lvl, "MAX" if h_lvl >= 3 else "Lv. %d" % (h_lvl + 1)],
		TacticalEconomy.HELMET_COSTS[h_lvl + 1] if h_lvl < 3 else -1,
		credits,
		func() -> void: _handle_result(_economy.upgrade_helmet())
	)

	var p_slot: int = _economy.get_target_primary_slot()
	var w_item: ItemData = _inventory.get_slot_weapon(p_slot) if _inventory != null else null
	var w_name: String = w_item.display_name if w_item != null else "Primary"
	var w_lvl: int = _economy.get_weapon_tier(p_slot)
	var w_desc: String = "+15% DMG / -10% Recoil" if w_lvl == 1 else ("+30% DMG / -20% Recoil" if w_lvl == 2 else "MAX")
	_add_upgrade_row(
		"%s (Lv. %d) [%s]" % [w_name, w_lvl, w_desc],
		TacticalEconomy.WEAPON_COSTS[w_lvl + 1] if w_lvl < 3 else -1,
		credits,
		func() -> void: _handle_result(_economy.upgrade_active_primary())
	)

	var b_tier: int = _economy.get_backpack_tier()
	var cur_kg: int = int(TacticalEconomy.BACKPACK_CAPACITIES[b_tier])
	var next_kg_str: String = "MAX" if b_tier >= 2 else "%d kg" % int(TacticalEconomy.BACKPACK_CAPACITIES[b_tier + 1])
	_add_upgrade_row(
		"Backpack Capacity (%d kg -> %s)" % [cur_kg, next_kg_str],
		TacticalEconomy.BACKPACK_COSTS[b_tier + 1] if b_tier < 2 else -1,
		credits,
		func() -> void: _handle_result(_economy.upgrade_backpack())
	)


func _add_upgrade_row(title: String, cost: int, credits: int, callback: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl: Label = Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.text = title
	row.add_child(lbl)

	var btn: Button = Button.new()
	if cost < 0:
		btn.text = "MAXED"
		btn.disabled = true
	else:
		btn.text = "Upgrade (%d CR)" % cost
		btn.disabled = credits < cost
		btn.pressed.connect(callback)
	row.add_child(btn)
	upgrade_box.add_child(row)


func _handle_result(res: Dictionary) -> void:
	if status_label != null:
		status_label.text = str(res.get("msg", ""))
		var ok: bool = bool(res.get("ok", false))
		status_label.add_theme_color_override(
			"font_color",
			Color(0.45, 0.96, 0.62, 1.0) if ok else Color(1.0, 0.48, 0.42, 1.0)
		)
	refresh()


func _on_credits_changed(_cur: int, _delta: int) -> void:
	if visible:
		refresh()


func _on_close_pressed() -> void:
	set_shop_open(false)


func _on_inventory_toggled(inv_open: bool) -> void:
	if inv_open and visible:
		set_shop_open(false)


func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		child.queue_free()
