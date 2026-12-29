# TrafficVehicleData — Typed configuration Resource for AI traffic vehicles.
# Zero autoload dependencies. Used by TrafficVehicleBase, TrafficMotorcycle, and TrafficCar.
class_name TrafficVehicleData
extends Resource

@export var vehicle_category: String = "motorcycle"
@export var display_name: String = "Traffic Vehicle"
@export var width_m: float = 0.70
@export var length_m: float = 2.00
@export var height_m: float = 1.35
@export var wheel_radius_m: float = 0.30
@export var max_speed_mps: float = 7.5
@export var acceleration_mps2: float = 3.2
@export var deceleration_mps2: float = 4.8
@export var max_turn_rate_rad: float = 1.85
@export var max_lean_deg: float = 12.0
@export var lean_smoothing: float = 7.5
@export var waypoint_reach_radius_m: float = 0.65
@export var stop_slowdown_distance_m: float = 4.0
@export var ground_offset_y: float = 0.0


static func create_default_motorcycle() -> TrafficVehicleData:
	var data: TrafficVehicleData = TrafficVehicleData.new()
	data.vehicle_category = "motorcycle"
	data.display_name = "Commuter Bike"
	data.width_m = 0.70
	data.length_m = 2.00
	data.height_m = 1.35
	data.wheel_radius_m = 0.30
	data.max_speed_mps = 7.5
	data.acceleration_mps2 = 3.4
	data.deceleration_mps2 = 5.2
	data.max_turn_rate_rad = 1.95
	data.max_lean_deg = 12.0
	data.lean_smoothing = 8.0
	data.waypoint_reach_radius_m = 0.65
	data.stop_slowdown_distance_m = 3.8
	data.ground_offset_y = 0.0
	return data


static func create_default_car() -> TrafficVehicleData:
	var data: TrafficVehicleData = TrafficVehicleData.new()
	data.vehicle_category = "car"
	data.display_name = "Compact Hatchback"
	data.width_m = 1.65
	data.length_m = 3.60
	data.height_m = 1.48
	data.wheel_radius_m = 0.32
	data.max_speed_mps = 6.94
	data.acceleration_mps2 = 2.4
	data.deceleration_mps2 = 4.5
	data.max_turn_rate_rad = 1.25
	data.max_lean_deg = 0.0
	data.lean_smoothing = 0.0
	data.waypoint_reach_radius_m = 0.85
	data.stop_slowdown_distance_m = 5.0
	data.ground_offset_y = 0.0
	return data


func is_config_valid() -> bool:
	if vehicle_category != "motorcycle" and vehicle_category != "car":
		return false
	if width_m <= 0.0 or length_m <= 0.0 or height_m <= 0.0:
		return false
	if wheel_radius_m <= 0.0:
		return false
	if max_speed_mps <= 0.0 or acceleration_mps2 <= 0.0 or deceleration_mps2 <= 0.0:
		return false
	if max_turn_rate_rad <= 0.0:
		return false
	if waypoint_reach_radius_m <= 0.0 or stop_slowdown_distance_m < 0.0:
		return false
	return true
