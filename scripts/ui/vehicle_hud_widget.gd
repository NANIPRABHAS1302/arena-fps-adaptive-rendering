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
@onready var controls_hint: Label = $Margin/VBox/ControlsHint

var _is_aircraft_mode: bool = false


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
	_is_aircraft_mode = vehicle_name.to_upper().contains("HELI")
	if name_label != null:
		name_label.text = vehicle_name.to_upper()
	if hull_bar != null:
		hull_bar.max_value = max_health
		hull_bar.value = max_health
	if controls_hint != null:
		controls_hint.text = (
			"[Space/C] Lift/Down  [W/S] Pitch  [A/D] Yaw  [V] Cam  [E] Exit"
			if _is_aircraft_mode
			else "[W/S] Drive  [A/D] Steer  [Space] Brake  [V] Cam  [E] Exit"
		)


func _on_vehicle_exited(_vehicle_name: String) -> void:
	visible = false


func _on_vehicle_telemetry(
	vehicle_name: String, speed_kmh: float, gear_text: String,
	fuel_pct: float, hull_hp: float, hull_max: float, is_destroyed: bool
) -> void:
	if name_label != null:
		name_label.text = "%s%s" % [vehicle_name.to_upper(), " [DISABLED]" if is_destroyed else ""]
	if gear_label != null:
		gear_label.text = ("MODE %s" if _is_aircraft_mode else "GEAR %s") % gear_text
	if speed_label != null:
		if _is_aircraft_mode:
			var alt_m: int = _query_active_aircraft_altitude()
			speed_label.text = "%02d km/h  |  ALT %03d m" % [int(roundf(speed_kmh)), alt_m]
		else:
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


func _query_active_aircraft_altitude() -> int:
	for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if node is AircraftVTOL and not (node as AircraftVTOL).can_enter():
			return int(roundf((node as AircraftVTOL).get_altitude_m()))
	return 0
