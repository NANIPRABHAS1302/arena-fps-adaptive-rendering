class_name LootPickup
extends Area3D
## World loot pickup (`Area3D`) with gentle hover/spin visual feedback, weight-checked
## looting via InventoryComponent, and clean automatic removal when fully collected.

@export var preset_id: String = "ammo_rifle"
@export var item_data: ItemData
@export_range(1, 300, 1) var quantity: int = 30
@export var spin_speed: float = 1.6
@export var bob_amplitude: float = 0.08
@export var bob_speed: float = 2.4

@onready var visual_mesh: MeshInstance3D = $VisualMesh

var _item: ItemData = null
var _custom_visual: Node3D = null
var _base_visual_y: float = 0.0
var _time_acc: float = 0.0


## Resolves ItemData (resource or preset), styles the mesh tint, and hooks proximity detection.
func _ready() -> void:
	add_to_group(&"loot_pickups")
	if visual_mesh != null:
		_base_visual_y = visual_mesh.position.y
	if item_data != null:
		_item = item_data
	elif _item == null:
		_item = ItemData.create_preset(preset_id)
	_apply_visual_style()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


## Animates subtle rotation and vertical bobbing for easy spatial recognition.
func _process(delta: float) -> void:
	var target: Node3D = _custom_visual if _custom_visual != null else visual_mesh
	if target == null:
		return
	_time_acc += delta
	target.rotate_y(spin_speed * delta)
	target.position.y = _base_visual_y + sin(_time_acc * bob_speed) * bob_amplitude


## Configures this pickup at runtime (used when dropping items from InventoryComponent).
func configure(new_item: ItemData, new_quantity: int) -> void:
	_item = new_item
	item_data = new_item
	quantity = maxi(1, new_quantity)
	if is_node_ready():
		_apply_visual_style()


## Builds the interaction prompt shown on HUD when the player aims at or approaches this pickup.
func get_prompt_text(inventory: InventoryComponent) -> String:
	if _item == null:
		return ""
	var total_w: float = _item.unit_weight_kg * float(quantity)
	if inventory != null and not inventory.can_add_item(_item, quantity):
		return "Backpack full (%.1f / %.1f kg) — %s" % [
			inventory.get_current_weight_kg(),
			inventory.get_max_weight_kg(),
			_item.display_name,
		]
	if quantity > 1:
		return "[E] Pick up %s x%d (%.2f kg)" % [_item.display_name, quantity, total_w]
	return "[E] Pick up %s (%.2f kg)" % [_item.display_name, total_w]


## Attempts to transfer this pickup into `inventory`, freeing the node when fully looted.
func try_pickup(inventory: InventoryComponent) -> bool:
	if _item == null or inventory == null or quantity <= 0:
		return false
	var added: int = inventory.add_item(_item, quantity)
	if added <= 0:
		return false
	quantity -= added
	if quantity <= 0:
		queue_free()
	return true


## Returns the ItemData resource carried by this pickup.
func get_item_data() -> ItemData:
	return _item


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		(body as PlayerController).register_nearby_pickup(self)


func _on_body_exited(body: Node3D) -> void:
	if body is PlayerController:
		(body as PlayerController).unregister_nearby_pickup(self)


func _apply_visual_style() -> void:
	if _custom_visual != null and is_instance_valid(_custom_visual):
		_custom_visual.queue_free()
		_custom_visual = null
	if visual_mesh == null or _item == null:
		return
	if GearVisualBuilder.has_custom_visual(_item.item_id):
		_custom_visual = GearVisualBuilder.build_visual(_item.item_id)
		if _custom_visual != null:
			_custom_visual.position = visual_mesh.position
			_custom_visual.scale = Vector3(1.15, 1.15, 1.15)
			add_child(_custom_visual)
			visual_mesh.visible = false
			return
	visual_mesh.visible = true
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.roughness = 0.45
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.45
	var tint: Color = Color(0.85, 0.72, 0.25, 1.0)
	if _item.category == ItemData.Category.CONSUMABLE:
		tint = Color(0.22, 0.9, 0.45, 1.0)
	elif _item.category == ItemData.Category.ATTACHMENT:
		tint = Color(0.76, 0.42, 1.0, 1.0)
	elif _item.category == ItemData.Category.ARMOR:
		tint = Color(0.24, 0.56, 1.0, 1.0)
	elif _item.category == ItemData.Category.THROWABLE:
		tint = Color(0.95, 0.52, 0.18, 1.0)
	elif _item.item_id == "ammo_shotgun":
		tint = Color(0.9, 0.28, 0.22, 1.0)
	elif _item.item_id == "ammo_pistol":
		tint = Color(0.35, 0.72, 0.95, 1.0)
	mat.albedo_color = tint
	mat.emission = tint
	visual_mesh.material_override = mat
