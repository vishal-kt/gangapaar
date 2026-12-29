# TrafficCar — Unbranded AI compact hatchback passenger car foundation.
# Extends TrafficVehicleBase with conservative turning and 4-wheel visual spin.
# No RigidBody3D, no suspension physics, no interior mesh, zero player input dependency.
class_name TrafficCar
extends TrafficVehicleBase

@export var wheel_fl_path: NodePath = NodePath("VisualPivot/WheelFL")
@export var wheel_fr_path: NodePath = NodePath("VisualPivot/WheelFR")
@export var wheel_rl_path: NodePath = NodePath("VisualPivot/WheelRL")
@export var wheel_rr_path: NodePath = NodePath("VisualPivot/WheelRR")

var _wheel_fl: Node3D = null
var _wheel_fr: Node3D = null
var _wheel_rl: Node3D = null
var _wheel_rr: Node3D = null


func _ensure_default_data() -> void:
	if vehicle_data == null:
		vehicle_data = TrafficVehicleData.create_default_car()


func _cache_visual_nodes() -> void:
	super._cache_visual_nodes()
	if not wheel_fl_path.is_empty() and has_node(wheel_fl_path):
		_wheel_fl = get_node(wheel_fl_path) as Node3D
	if not wheel_fr_path.is_empty() and has_node(wheel_fr_path):
		_wheel_fr = get_node(wheel_fr_path) as Node3D
	if not wheel_rl_path.is_empty() and has_node(wheel_rl_path):
		_wheel_rl = get_node(wheel_rl_path) as Node3D
	if not wheel_rr_path.is_empty() and has_node(wheel_rr_path):
		_wheel_rr = get_node(wheel_rr_path) as Node3D


func _update_visuals(_delta: float, _yaw_delta_rad: float) -> void:
	if _visual_pivot != null:
		_visual_pivot.rotation.z = 0.0
	if _wheel_fl != null:
		_wheel_fl.rotation.x = wheel_spin_rad
	if _wheel_fr != null:
		_wheel_fr.rotation.x = wheel_spin_rad
	if _wheel_rl != null:
		_wheel_rl.rotation.x = wheel_spin_rad
	if _wheel_rr != null:
		_wheel_rr.rotation.x = wheel_spin_rad


func _reset_visuals() -> void:
	super._reset_visuals()
	if _wheel_fl != null:
		_wheel_fl.rotation = Vector3.ZERO
	if _wheel_fr != null:
		_wheel_fr.rotation = Vector3.ZERO
	if _wheel_rl != null:
		_wheel_rl.rotation = Vector3.ZERO
	if _wheel_rr != null:
		_wheel_rr.rotation = Vector3.ZERO
