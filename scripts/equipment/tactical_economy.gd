class_name TacticalEconomy
extends Node
## Tracks in-match Tactical Credits (600 CR starting balance + hit/kill rewards)
## and handles supply purchases and Lv. I-III Vest, Helmet, Primary Weapon, and Backpack upgrades.

const STARTING_CREDITS: int = 600
const VEST_COSTS: Array[int] = [0, 150, 300, 500]
const HELMET_COSTS: Array[int] = [0, 120, 260, 450]
const WEAPON_COSTS: Array[int] = [0, 0, 250, 450]
const WEAPON_DAMAGE_MULT: Array[float] = [1.0, 1.0, 1.15, 1.30]
const WEAPON_RECOIL_MULT: Array[float] = [1.0, 1.0, 0.90, 0.80]
const BACKPACK_CAPACITIES: Array[float] = [25.0, 32.0, 40.0]
const BACKPACK_COSTS: Array[int] = [0, 200, 350]

var _player: PlayerController = null
var _inventory: InventoryComponent = null
var _armor_gear: ArmorGearComponent = null

var _credits: int = STARTING_CREDITS
var _weapon_tiers: Array[int] = [1, 1]
var _backpack_tier: int = 0


## Binds player components and connects EventBus combat rewards and respawn resets.
func _ready() -> void:
	_player = get_parent() as PlayerController
	if _player != null:
		_inventory = _player.get_node_or_null("InventoryComponent") as InventoryComponent
		_armor_gear = _player.get_node_or_null("ArmorGearComponent") as ArmorGearComponent
		if not _player.respawned.is_connected(reset_economy):
			_player.respawned.connect(reset_economy)
	if not EventBus.score_changed.is_connected(_on_score_changed):
		EventBus.score_changed.connect(_on_score_changed)
	if not EventBus.damage_dealt.is_connected(_on_damage_dealt):
		EventBus.damage_dealt.connect(_on_damage_dealt)
	call_deferred(&"_emit_all_states")


## Resets credits to 600 CR, weapon tiers to Lv. I, and backpack capacity to 25 kg.
func reset_economy() -> void:
	_credits = STARTING_CREDITS
	_weapon_tiers = [1, 1]
	_backpack_tier = 0
	if _inventory != null:
		_inventory.set_max_weight_kg(BACKPACK_CAPACITIES[0])
	_emit_all_states()


## Returns current spendable Tactical Credits (`CR`).
func get_credits() -> int:
	return _credits


## Returns the primary weapon upgrade tier (`1`..`3`) for `slot_index` (`0` or `1`).
func get_weapon_tier(slot_index: int) -> int:
	return _weapon_tiers[slot_index] if (slot_index == 0 or slot_index == 1) else 1


## Returns the damage multiplier (`1.0`, `1.15`, or `1.30`) for `slot_index`.
func get_weapon_damage_multiplier(slot_index: int) -> float:
	return WEAPON_DAMAGE_MULT[get_weapon_tier(slot_index)]


## Returns the recoil multiplier (`1.0`, `0.90`, or `0.80`) for `slot_index`.
func get_weapon_recoil_multiplier(slot_index: int) -> float:
	return WEAPON_RECOIL_MULT[get_weapon_tier(slot_index)]


## Returns current backpack upgrade index (`0` = 25kg, `1` = 32kg, `2` = 40kg).
func get_backpack_tier() -> int:
	return _backpack_tier


## Returns the active primary slot (`0` or `1`) targeted by weapon upgrades.
func get_target_primary_slot() -> int:
	if _inventory == null:
		return 0
	var active: int = _inventory.get_active_slot()
	return active if active <= InventoryComponent.SLOT_PRIMARY_2 else InventoryComponent.SLOT_PRIMARY_1


## Purchases `qty` units of supply `preset_id` for `cost` CR and stores in backpack.
func buy_supply(preset_id: String, cost: int, qty: int = 1) -> Dictionary:
	if _inventory == null:
		return {"ok": false, "msg": "Inventory unavailable."}
	if _credits < cost:
		return {"ok": false, "msg": "Insufficient credits (%d CR needed)." % cost}
	var item: ItemData = ItemData.create_preset(preset_id)
	if not _inventory.can_add_item(item, qty):
		return {"ok": false, "msg": "Backpack too heavy for %s!" % item.display_name}
	var added: int = _inventory.add_item(item, qty)
	if added <= 0:
		return {"ok": false, "msg": "Could not add %s." % item.display_name}
	_spend_credits(cost)
	return {"ok": true, "msg": "Purchased %s x%d (-%d CR)" % [item.display_name, added, cost]}


## Upgrades Ballistic Vest to the next tier (`Lv. I -> II -> III`).
func upgrade_vest() -> Dictionary:
	if _armor_gear == null:
		return {"ok": false, "msg": "Armor system unavailable."}
	var next_lvl: int = _armor_gear.get_vest_level() + 1
	if next_lvl > 3:
		return {"ok": false, "msg": "Ballistic Vest already at MAX (Lv. III)."}
	var cost: int = VEST_COSTS[next_lvl]
	if _credits < cost:
		return {"ok": false, "msg": "Need %d CR for Vest Lv. %d." % [cost, next_lvl]}
	if not _armor_gear.equip_vest(next_lvl):
		return {"ok": false, "msg": "Vest upgrade unavailable."}
	_spend_credits(cost)
	return {"ok": true, "msg": "Upgraded Ballistic Vest to Lv. %d (-%d CR)" % [next_lvl, cost]}


## Upgrades Tactical Helmet to the next tier (`Lv. I -> II -> III`).
func upgrade_helmet() -> Dictionary:
	if _armor_gear == null:
		return {"ok": false, "msg": "Armor system unavailable."}
	var next_lvl: int = _armor_gear.get_helmet_level() + 1
	if next_lvl > 3:
		return {"ok": false, "msg": "Tactical Helmet already at MAX (Lv. III)."}
	var cost: int = HELMET_COSTS[next_lvl]
	if _credits < cost:
		return {"ok": false, "msg": "Need %d CR for Helmet Lv. %d." % [cost, next_lvl]}
	if not _armor_gear.equip_helmet(next_lvl):
		return {"ok": false, "msg": "Helmet upgrade unavailable."}
	_spend_credits(cost)
	return {"ok": true, "msg": "Upgraded Tactical Helmet to Lv. %d (-%d CR)" % [next_lvl, cost]}


## Upgrades the active primary weapon (`Lv. I -> II -> III`) for damage & recoil bonuses.
func upgrade_active_primary() -> Dictionary:
	var slot_idx: int = get_target_primary_slot()
	var next_lvl: int = _weapon_tiers[slot_idx] + 1
	if next_lvl > 3:
		return {"ok": false, "msg": "Primary weapon already at MAX (Lv. III)."}
	var cost: int = WEAPON_COSTS[next_lvl]
	if _credits < cost:
		return {"ok": false, "msg": "Need %d CR for Weapon Lv. %d." % [cost, next_lvl]}
	_weapon_tiers[slot_idx] = next_lvl
	_spend_credits(cost)
	EventBus.emit_weapon_upgrade(
		slot_idx, next_lvl, WEAPON_DAMAGE_MULT[next_lvl], WEAPON_RECOIL_MULT[next_lvl]
	)
	var w: ItemData = _inventory.get_slot_weapon(slot_idx) if _inventory != null else null
	var w_name: String = w.display_name if w != null else "Primary"
	return {"ok": true, "msg": "Upgraded %s to Lv. %d (-%d CR)" % [w_name, next_lvl, cost]}


## Upgrades Backpack max carry capacity (`25 kg -> 32 kg -> 40 kg`).
func upgrade_backpack() -> Dictionary:
	if _inventory == null:
		return {"ok": false, "msg": "Inventory unavailable."}
	var next_tier: int = _backpack_tier + 1
	if next_tier >= BACKPACK_CAPACITIES.size():
		return {"ok": false, "msg": "Backpack already at MAX (40 kg)."}
	var cost: int = BACKPACK_COSTS[next_tier]
	if _credits < cost:
		return {"ok": false, "msg": "Need %d CR for %d kg Backpack." % [cost, int(BACKPACK_CAPACITIES[next_tier])]}
	_backpack_tier = next_tier
	_inventory.set_max_weight_kg(BACKPACK_CAPACITIES[_backpack_tier])
	_spend_credits(cost)
	return {"ok": true, "msg": "Backpack upgraded to %.0f kg (-%d CR)" % [BACKPACK_CAPACITIES[_backpack_tier], cost]}


func _spend_credits(amount: int) -> void:
	_credits = maxi(0, _credits - amount)
	EventBus.emit_credits(_credits, -amount)


func _award_credits(amount: int) -> void:
	if amount <= 0:
		return
	_credits += amount
	EventBus.emit_credits(_credits, amount)


func _on_score_changed(_total_score: int, delta_score: int) -> void:
	if delta_score > 0:
		_award_credits(delta_score)


func _on_damage_dealt(_target_name: String, _damage: float, is_headshot: bool) -> void:
	_award_credits(15 if is_headshot else 8)


func _emit_all_states() -> void:
	EventBus.emit_credits(_credits, 0)
	for slot_idx: int in range(2):
		var lvl: int = _weapon_tiers[slot_idx]
		EventBus.emit_weapon_upgrade(slot_idx, lvl, WEAPON_DAMAGE_MULT[lvl], WEAPON_RECOIL_MULT[lvl])
