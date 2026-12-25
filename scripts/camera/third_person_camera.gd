# ThirdPersonCamera — Smooth spring-arm follow camera with touch-drag look and collision avoidance.
# Dependencies: InputManager, SettingsManager. Zero UI dependencies.
class_name ThirdPersonCamera
extends Node3D

@export_group("Target & Offset")
@export var target_path: NodePath
@export var follow_offset: Vector3 = Vector3(0.0, 1.55, 0.0)
@export var follow_smoothing: float = 12.0

@export_group("Orbit & Feel")
@export var touch_yaw_speed: float = 0.0045
@export var touch_pitch_speed: float = 0.0038
@export var min_pitch_deg: float = -25.0
@export var max_pitch_deg: float = 60.0
@export var default_arm_length: float = 4.8

@export_group("Nodes")
@export var pitch_pivot_path: NodePath
@export var spring_arm_path: NodePath
@export var camera_path: NodePath

var _target: Node3D = null
var _pitch_pivot: Node3D = null
var _spring_arm: SpringArm3D = null
var _camera: Camera3D = null
var _yaw_rad: float = 0.0
var _pitch_rad: float = deg_to_rad(-16.0)


func _ready() -> void:
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if not pitch_pivot_path.is_empty():
		_pitch_pivot = get_node_or_null(pitch_pivot_path) as Node3D
	if not spring_arm_path.is_empty():
		_spring_arm = get_node_or_null(spring_arm_path) as SpringArm3D
	if not camera_path.is_empty():
		_camera = get_node_or_null(camera_path) as Camera3D

	if _spring_arm != null:
		_spring_arm.spring_length = default_arm_length
		if _target is CollisionObject3D:
			_spring_arm.add_excluded_object((_target as CollisionObject3D).get_rid())

	_apply_camera_tier_settings()
	EventBus.settings_changed.connect(_on_settings_changed)

	if _target != null:
		global_position = _target.global_position + follow_offset
	_apply_rotation()


func _process(delta: float) -> void:
	_consume_look_input()
	_follow_target(delta)
	_apply_rotation()


func _consume_look_input() -> void:
	var look_delta: Vector2 = InputManager.consume_look_delta()
	if look_delta.length_squared() <= 0.0001:
		return

	var sens: float = SettingsManager.camera_sensitivity
	_yaw_rad -= look_delta.x * touch_yaw_speed * sens
	_pitch_rad -= look_delta.y * touch_pitch_speed * sens
	_pitch_rad = clampf(_pitch_rad, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func _follow_target(delta: float) -> void:
	if _target == null:
		return
	var desired_pos: Vector3 = _target.global_position + follow_offset
	var weight: float = 1.0 - exp(-follow_smoothing * delta)
	global_position = global_position.lerp(desired_pos, weight)


func _apply_rotation() -> void:
	rotation.y = _yaw_rad
	if _pitch_pivot != null:
		_pitch_pivot.rotation.x = _pitch_rad


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier":
		_apply_camera_tier_settings()


func _apply_camera_tier_settings() -> void:
	if _camera == null:
		return
	_camera.far = 280.0 if SettingsManager.graphics_tier == SettingsManager.TIER_MEDIUM else 190.0
