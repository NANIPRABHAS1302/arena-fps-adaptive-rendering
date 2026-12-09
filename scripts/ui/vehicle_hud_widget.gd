class_name VehicleHUDWidget
extends PanelContainer
## Standalone Vehicle HUD panel visible only while driving, displaying vehicle name,
## live speedometer (km/h), gear (R/N/D), fuel bar, hull integrity, and control hints.

@onready var name_label: Label = $Margin/VBox/Header/VehicleNameLabel
@onready var gear_label: Label = $Margin/VBox/Header/GearLabel
@onready var speed_label: Label = $Margin/VBox/SpeedLabel
@onready var fuel_label: Label = $Margin/VBox/FuelLabel
@onready var fuel_bar: ProgressBar = $Margin/VBox/FuelBar
@onready var hull_label: Label = $Margin/VBox/HullLabel
@onready var hull_bar: ProgressBar = $Margin/VBox/HullBar


## Starts hidden on foot and connects EventBus vehicle mount, exit, and telemetry signals.
func _ready() -> void:
	visible = false
	if not EventBus.vehicle_entered.is_connected(_on_vehicle_entered):
		EventBus.vehicle_entered.connect(_on_vehicle_entered)
	if not EventBus.vehicle_exited.is_connected(_on_vehicle_exited):
		EventBus.vehicle_exited.connect(_on_vehicle_exited)
	if not EventBus.vehicle_telemetry_updated.is_connected(_on_vehicle_telemetry):
		EventBus.vehicle_telemetry_updated.connect(_on_vehicle_telemetry)


func _on_vehicle_entered(vehicle_name: String, max_health: float) -> void:
	visible = true
	if name_label != null:
		name_label.text = vehicle_name.to_upper()
	if hull_bar != null:
		hull_bar.max_value = max_health
		hull_bar.value = max_health


func _on_vehicle_exited(_vehicle_name: String) -> void:
	visible = false


func _on_vehicle_telemetry(
	vehicle_name: String, speed_kmh: float, gear_text: String,
	fuel_pct: float, hull_hp: float, hull_max: float, is_destroyed: bool
) -> void:
	if name_label != null:
		name_label.text = "%s%s" % [vehicle_name.to_upper(), " [DISABLED]" if is_destroyed else ""]
	if gear_label != null:
		gear_label.text = "GEAR %s" % gear_text
	if speed_label != null:
		speed_label.text = "%02d km/h" % int(roundf(speed_kmh))
	if fuel_label != null:
		fuel_label.text = "FUEL %d%%" % int(roundf(fuel_pct))
	if fuel_bar != null:
		fuel_bar.value = fuel_pct
	if hull_label != null:
		hull_label.text = "HULL %d / %d" % [int(roundf(hull_hp)), int(roundf(hull_max))]
	if hull_bar != null:
		hull_bar.max_value = hull_max
		hull_bar.value = hull_hp
