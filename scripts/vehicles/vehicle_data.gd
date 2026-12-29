# VehicleData — Typed configuration resource for a single drivable vehicle.
# Keeps tuning values decoupled from controller logic for easy balancing and future expansion.
class_name VehicleData
extends Resource

@export var vehicle_id: String = "motorcycle_01"
@export var display_name: String = "Commuter Motorcycle"
@export var prompt_label: String = "Ride Motorcycle"
@export var short_prompt_label: String = "RIDE"

@export_group("Performance")
@export var max_forward_speed_mps: float = 12.5      # 45 km/h
@export var max_reverse_speed_mps: float = 2.22      # 8 km/h
@export var acceleration_mps2: float = 7.2
@export var braking_mps2: float = 11.5
@export var reverse_acceleration_mps2: float = 3.4
@export var coast_drag_mps2: float = 3.8
@export var gravity_mps2: float = 18.0

@export_group("Handling & Feel")
@export var max_steer_rate_rad: float = 1.95
@export var max_lean_deg: float = 15.0
@export var lean_smoothing: float = 9.0
@export var wheel_radius_m: float = 0.31
@export var max_dismount_speed_mps: float = 2.5      # 9 km/h

@export_group("Camera Offsets (Relative to User Rig)")
@export var camera_arm_length_delta: float = 1.4
@export var camera_height_offset_delta: float = 0.42
@export var camera_max_fov_delta_deg: float = 5.5
