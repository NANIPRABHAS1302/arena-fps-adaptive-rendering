class_name VehicleSpawner
extends RefCounted
## Modular vehicle spawn helper invoked by `MapController` to place all 3 vehicle
## physics families (Tactical SUV, Tactical Dirt Bike, Scout Helicopter) cleanly on
## open-world crossroads snapped to sampled terrain elevation (absent in Classic Arena).

const SUV_SCENE: PackedScene = preload("res://scenes/vehicle_suv.tscn")
const BIKE_SCENE: PackedScene = preload("res://scenes/vehicle_motorcycle.tscn")
const HELI_SCENE: PackedScene = preload("res://scenes/vehicle_helicopter.tscn")


## Replaces any existing vehicles in `world_node` with 1 SUV, 1 Dirt Bike, and 1 Helicopter.
static func spawn_open_world_fleet(world_node: Node3D, streamer: WorldStreamer) -> void:
	if world_node == null or streamer == null:
		return
	var host: Node3D = world_node.get_node_or_null("Vehicles") as Node3D
	if host == null:
		host = Node3D.new()
		host.name = "Vehicles"
		world_node.add_child(host)
	for child: Node in host.get_children():
		child.queue_free()

	var specs: Array[Dictionary] = [
		{"scene": SUV_SCENE, "name": "SUV_Crossroads", "pos": Vector2(6.5, 4.5), "yaw": 0.0, "y_off": 0.95},
		{"scene": BIKE_SCENE, "name": "DirtBike_Crossroads", "pos": Vector2(-5.5, 5.5), "yaw": 0.35, "y_off": 0.85},
		{"scene": HELI_SCENE, "name": "ScoutHeli_Pad", "pos": Vector2(-11.0, -10.5), "yaw": -0.6, "y_off": 0.35},
	]
	for spec: Dictionary in specs:
		var packed: PackedScene = spec["scene"] as PackedScene
		if packed == null:
			continue
		var veh: VehicleBase = packed.instantiate() as VehicleBase
		if veh == null:
			continue
		veh.name = str(spec["name"])
		host.add_child(veh)
		var xz: Vector2 = spec["pos"] as Vector2
		var gy: float = streamer.sample_ground_height(xz.x, xz.y)
		veh.global_position = Vector3(xz.x, gy + float(spec["y_off"]), xz.y)
		veh.rotation.y = float(spec["yaw"])
		veh.linear_velocity = Vector3.ZERO
		veh.angular_velocity = Vector3.ZERO
