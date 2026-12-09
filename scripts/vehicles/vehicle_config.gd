class_name VehicleConfig
extends Resource
## Configurable vehicle specification resource supporting Ground 4-Wheel, Ground 2-Wheel,
## and Aircraft physics families (M7 starts with Ground 4-Wheel Tactical SUV).

enum PhysicsFamily { GROUND_4W, GROUND_2W, AIRCRAFT }

@export var vehicle_id: String = "tactical_suv"
@export var display_name: String = "Tactical SUV"
@export var physics_family: PhysicsFamily = PhysicsFamily.GROUND_4W
@export_range(1, 6, 1) var seat_count: int = 4

@export_group("Performance & Handling")
@export_range(20.0, 220.0, 5.0) var max_speed_kmh: float = 95.0
@export_range(10.0, 60.0, 5.0) var max_reverse_kmh: float = 28.0
@export var engine_force: float = 11500.0
@export var brake_force: float = 14000.0
@export_range(10.0, 45.0, 1.0) var max_steer_degrees: float = 30.0
@export var steer_speed: float = 6.5

@export_group("Suspension")
@export var suspension_rest_length: float = 0.62
@export var wheel_radius: float = 0.42
@export var suspension_stiffness: float = 34000.0
@export var suspension_damping: float = 4200.0
@export var max_suspension_force: float = 24000.0
@export var lateral_grip: float = 7.5
@export var handbrake_grip: float = 1.8

@export_group("Durability & Fuel")
@export var max_health: float = 450.0
@export var max_fuel: float = 100.0
@export var fuel_burn_per_sec: float = 0.85


## Factory creating the default M7 4-wheel Tactical SUV configuration.
static func create_tactical_suv() -> VehicleConfig:
	var cfg: VehicleConfig = VehicleConfig.new()
	cfg.vehicle_id = "tactical_suv"
	cfg.display_name = "Tactical SUV"
	cfg.physics_family = PhysicsFamily.GROUND_4W
	cfg.seat_count = 4
	cfg.max_speed_kmh = 95.0
	cfg.max_reverse_kmh = 28.0
	cfg.engine_force = 11500.0
	cfg.brake_force = 14000.0
	cfg.max_steer_degrees = 30.0
	cfg.suspension_rest_length = 0.62
	cfg.wheel_radius = 0.42
	cfg.suspension_stiffness = 34000.0
	cfg.suspension_damping = 4200.0
	cfg.max_health = 450.0
	cfg.max_fuel = 100.0
	cfg.fuel_burn_per_sec = 0.85
	return cfg


## Factory creating the M11 2-wheel Tactical Dirt Bike configuration.
static func create_motorcycle() -> VehicleConfig:
	var cfg: VehicleConfig = VehicleConfig.new()
	cfg.vehicle_id = "tactical_bike"
	cfg.display_name = "Tactical Dirt Bike"
	cfg.physics_family = PhysicsFamily.GROUND_2W
	cfg.seat_count = 2
	cfg.max_speed_kmh = 122.0
	cfg.max_reverse_kmh = 16.0
	cfg.engine_force = 3600.0
	cfg.brake_force = 4400.0
	cfg.max_steer_degrees = 32.0
	cfg.steer_speed = 8.5
	cfg.suspension_rest_length = 0.54
	cfg.wheel_radius = 0.36
	cfg.suspension_stiffness = 11500.0
	cfg.suspension_damping = 1450.0
	cfg.max_suspension_force = 9500.0
	cfg.lateral_grip = 8.2
	cfg.handbrake_grip = 1.6
	cfg.max_health = 240.0
	cfg.max_fuel = 100.0
	cfg.fuel_burn_per_sec = 0.65
	return cfg


## Factory creating the M11 Light Scout Helicopter / VTOL configuration.
static func create_helicopter() -> VehicleConfig:
	var cfg: VehicleConfig = VehicleConfig.new()
	cfg.vehicle_id = "scout_helicopter"
	cfg.display_name = "Scout Helicopter"
	cfg.physics_family = PhysicsFamily.AIRCRAFT
	cfg.seat_count = 4
	cfg.max_speed_kmh = 138.0
	cfg.max_reverse_kmh = 45.0
	cfg.engine_force = 19500.0
	cfg.brake_force = 12000.0
	cfg.max_steer_degrees = 24.0
	cfg.max_health = 520.0
	cfg.max_fuel = 100.0
	cfg.fuel_burn_per_sec = 1.15
	return cfg
