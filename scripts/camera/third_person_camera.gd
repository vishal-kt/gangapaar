# ThirdPersonCamera — Smooth spring-arm follow camera with touch-drag look and collision avoidance.
# Dependencies: InputManager, SettingsManager. Zero UI dependencies.
class_name ThirdPersonCamera
extends Node3D

const _VehicleMath := preload("res://scripts/vehicles/vehicle_math.gd")

@export_group("Target & Offset")
@export var target_path: NodePath
@export var follow_offset: Vector3 = Vector3(0.0, 1.62, 0.0)
@export var follow_smoothing: float = 12.0

@export_group("Orbit & Feel")
@export var touch_yaw_speed: float = 0.0045
@export var touch_pitch_speed: float = 0.0038
@export var min_pitch_deg: float = -22.0
@export var max_pitch_deg: float = 60.0
@export var default_arm_length: float = 4.5

@export_group("Vehicle Follow")
@export var vehicle_transition_smoothing: float = 5.0
@export var vehicle_auto_yaw_smoothing: float = 2.8
@export var vehicle_look_hold_seconds: float = 1.6

@export_group("Nodes")
@export var pitch_pivot_path: NodePath
@export var spring_arm_path: NodePath
@export var camera_path: NodePath

var _target: Node3D = null
var _foot_target: Node3D = null
var _pitch_pivot: Node3D = null
var _spring_arm: SpringArm3D = null
var _camera: Camera3D = null
var _yaw_rad: float = 0.0
var _pitch_rad: float = deg_to_rad(-14.0)

var _base_arm_length: float = 4.5
var _base_follow_offset: Vector3 = Vector3(0.0, 1.62, 0.0)
var _base_fov: float = 60.0
var _in_vehicle_mode: bool = false
var _vehicle_arm_delta: float = 0.0
var _vehicle_height_delta: float = 0.0
var _vehicle_max_fov_delta: float = 0.0
var _vehicle_speed_mps: float = 0.0
var _vehicle_max_speed_mps: float = 12.5
var _recent_look_timer: float = 0.0


func _ready() -> void:
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
		_foot_target = _target
	if not pitch_pivot_path.is_empty():
		_pitch_pivot = get_node_or_null(pitch_pivot_path) as Node3D
	if not spring_arm_path.is_empty():
		_spring_arm = get_node_or_null(spring_arm_path) as SpringArm3D
	if not camera_path.is_empty():
		_camera = get_node_or_null(camera_path) as Camera3D

	_base_arm_length = default_arm_length
	_base_follow_offset = follow_offset
	if _camera != null:
		_base_fov = _camera.fov

	if _spring_arm != null:
		_spring_arm.spring_length = _base_arm_length
		if _target is CollisionObject3D:
			_spring_arm.add_excluded_object((_target as CollisionObject3D).get_rid())

	_apply_camera_tier_settings()
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.vehicle_speed_updated.connect(_on_vehicle_speed_updated)

	if _target != null and is_instance_valid(_target):
		global_position = _target.global_position + _base_follow_offset
	_apply_rotation()


func _exit_tree() -> void:
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if EventBus.vehicle_speed_updated.is_connected(_on_vehicle_speed_updated):
		EventBus.vehicle_speed_updated.disconnect(_on_vehicle_speed_updated)


func _process(delta: float) -> void:
	_consume_look_input(delta)
	_update_vehicle_follow_yaw(delta)
	_update_camera_rig_blend(delta)
	_follow_target(delta)
	_apply_rotation()


func _consume_look_input(delta: float) -> void:
	var look_delta: Vector2 = InputManager.consume_look_delta()
	var st: int = GameManager.current_state
	if st != GameManager.GameState.PLAYING and st != GameManager.GameState.RIDING:
		return
	if _recent_look_timer > 0.0:
		_recent_look_timer = maxf(_recent_look_timer - delta, 0.0)
	if look_delta.length_squared() <= 0.0001:
		return

	_recent_look_timer = vehicle_look_hold_seconds
	var sens: float = SettingsManager.camera_sensitivity
	var max_p: float = SettingsManager.camera_max_pitch_deg
	_yaw_rad -= look_delta.x * touch_yaw_speed * sens
	_pitch_rad -= look_delta.y * touch_pitch_speed * sens
	_pitch_rad = clampf(_pitch_rad, deg_to_rad(min_pitch_deg), deg_to_rad(max_p))


func _update_vehicle_follow_yaw(delta: float) -> void:
	if not _in_vehicle_mode or GameManager.current_state != GameManager.GameState.RIDING:
		return
	if _target == null or not is_instance_valid(_target):
		return
	if _recent_look_timer > 0.0 or _vehicle_speed_mps < 1.2:
		return
	var target_yaw: float = _target.global_rotation.y
	var weight: float = 1.0 - exp(-vehicle_auto_yaw_smoothing * delta)
	_yaw_rad = lerp_angle(_yaw_rad, target_yaw, weight)


func _update_camera_rig_blend(delta: float) -> void:
	var blend_w: float = 1.0 - exp(-vehicle_transition_smoothing * delta)
	var desired_arm: float = _base_arm_length + (_vehicle_arm_delta if _in_vehicle_mode else 0.0)
	var desired_offset: Vector3 = _base_follow_offset + (Vector3(0.0, _vehicle_height_delta, 0.0) if _in_vehicle_mode else Vector3.ZERO)
	follow_offset = follow_offset.lerp(desired_offset, blend_w)
	if _spring_arm != null:
		_spring_arm.spring_length = lerpf(_spring_arm.spring_length, desired_arm, blend_w)
	if _camera != null:
		var fov_delta: float = 0.0
		if _in_vehicle_mode:
			fov_delta = _VehicleMath.compute_speed_fov_delta(
				_vehicle_speed_mps,
				_vehicle_max_speed_mps,
				_vehicle_max_fov_delta
			)
		_camera.fov = lerpf(_camera.fov, _base_fov + fov_delta, blend_w)


func _follow_target(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var desired_pos: Vector3 = _target.global_position + follow_offset
	var weight: float = 1.0 - exp(-follow_smoothing * delta)
	global_position = global_position.lerp(desired_pos, weight)


func _apply_rotation() -> void:
	rotation.y = _yaw_rad
	if _pitch_pivot != null:
		_pitch_pivot.rotation.x = _pitch_rad


func enter_vehicle_mode(
	vehicle_node: Node3D,
	arm_length_delta: float,
	height_offset_delta: float,
	max_fov_delta_deg: float
) -> void:
	if vehicle_node == null or not is_instance_valid(vehicle_node):
		return
	_in_vehicle_mode = true
	_vehicle_arm_delta = maxf(arm_length_delta, 0.0)
	_vehicle_height_delta = height_offset_delta
	_vehicle_max_fov_delta = maxf(max_fov_delta_deg, 0.0)
	_vehicle_speed_mps = 0.0
	_recent_look_timer = 0.0
	_set_target_internal(vehicle_node)


func exit_vehicle_mode(player_node: Node3D = null) -> void:
	_in_vehicle_mode = false
	_vehicle_arm_delta = 0.0
	_vehicle_height_delta = 0.0
	_vehicle_max_fov_delta = 0.0
	_vehicle_speed_mps = 0.0
	_recent_look_timer = 0.0
	var restore_target: Node3D = player_node if player_node != null and is_instance_valid(player_node) else _foot_target
	if restore_target != null and is_instance_valid(restore_target):
		_set_target_internal(restore_target)


func _set_target_internal(new_target: Node3D) -> void:
	if _spring_arm != null and _target is CollisionObject3D and is_instance_valid(_target):
		_spring_arm.remove_excluded_object((_target as CollisionObject3D).get_rid())
	_target = new_target
	if _spring_arm != null and _target is CollisionObject3D and is_instance_valid(_target):
		_spring_arm.add_excluded_object((_target as CollisionObject3D).get_rid())


func _on_vehicle_speed_updated(_speed_kmh: int, speed_mps: float, max_mps: float) -> void:
	_vehicle_speed_mps = speed_mps
	_vehicle_max_speed_mps = maxf(max_mps, 1.0)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier":
		_apply_camera_tier_settings()
	elif setting_key == &"camera_max_pitch_deg":
		_pitch_rad = clampf(_pitch_rad, deg_to_rad(min_pitch_deg), deg_to_rad(SettingsManager.camera_max_pitch_deg))


func _apply_camera_tier_settings() -> void:
	if _camera == null:
		return
	_camera.far = SettingsManager.get_camera_far()


func snap_to_target(yaw_rad: float = 0.0) -> void:
	exit_vehicle_mode(_foot_target)
	follow_offset = _base_follow_offset
	if _spring_arm != null:
		_spring_arm.spring_length = _base_arm_length
	if _camera != null:
		_camera.fov = _base_fov
	if is_finite(yaw_rad):
		_yaw_rad = yaw_rad
	_pitch_rad = clampf(deg_to_rad(-16.0), deg_to_rad(min_pitch_deg), deg_to_rad(SettingsManager.camera_max_pitch_deg))
	if _target != null and is_instance_valid(_target):
		global_position = _target.global_position + follow_offset
	_apply_rotation()
