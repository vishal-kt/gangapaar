# TrafficMotorcycle — Unbranded AI commuter motorcycle foundation.
# Extends TrafficVehicleBase with visual-only turn lean and spinning front/rear wheels.
# Completely independent of player MotorcycleController and InputManager.
class_name TrafficMotorcycle
extends TrafficVehicleBase

@export var front_wheel_path: NodePath = NodePath("VisualPivot/FrontWheel")
@export var rear_wheel_path: NodePath = NodePath("VisualPivot/RearWheel")

var _front_wheel: Node3D = null
var _rear_wheel: Node3D = null
var _current_lean_rad: float = 0.0


func get_current_lean_rad() -> float:
	return _current_lean_rad


func _ensure_default_data() -> void:
	if vehicle_data == null:
		vehicle_data = TrafficVehicleData.create_default_motorcycle()


func _cache_visual_nodes() -> void:
	super._cache_visual_nodes()
	if not front_wheel_path.is_empty() and has_node(front_wheel_path):
		_front_wheel = get_node(front_wheel_path) as Node3D
	if not rear_wheel_path.is_empty() and has_node(rear_wheel_path):
		_rear_wheel = get_node(rear_wheel_path) as Node3D


func _update_visuals(delta: float, yaw_delta_rad: float) -> void:
	_ensure_default_data()
	_current_lean_rad = TrafficVehicleMath.compute_lean_rad(
		_current_lean_rad,
		yaw_delta_rad,
		current_speed_mps,
		vehicle_data.max_speed_mps,
		vehicle_data.max_lean_deg,
		vehicle_data.lean_smoothing,
		delta
	)
	if _visual_pivot != null:
		_visual_pivot.rotation.z = _current_lean_rad
	if _front_wheel != null:
		_front_wheel.rotation.x = wheel_spin_rad
	if _rear_wheel != null:
		_rear_wheel.rotation.x = wheel_spin_rad


func _reset_visuals() -> void:
	super._reset_visuals()
	_current_lean_rad = 0.0
	if _front_wheel != null:
		_front_wheel.rotation = Vector3.ZERO
	if _rear_wheel != null:
		_rear_wheel.rotation = Vector3.ZERO
