# PlayerController — Third-person CharacterBody3D controller for Phase 1.
# Reads exclusively from InputManager; emits state via EventBus. Zero UI dependencies.
class_name PlayerController
extends CharacterBody3D

enum MoveState {
	IDLE,
	WALK,
	RUN,
	JUMP_ASCEND,
	FALL,
}

@export_group("Movement Tuning")
@export var walk_speed: float = 3.6
@export var run_speed: float = 6.2
@export var ground_acceleration: float = 14.0
@export var ground_deceleration: float = 16.0
@export var air_acceleration: float = 5.0
@export var turn_speed: float = 11.0

@export_group("Jump & Gravity")
@export var jump_velocity: float = 6.0
@export var gravity: float = 16.0
@export var coyote_time_sec: float = 0.12
@export var jump_buffer_sec: float = 0.12

@export_group("References")
@export var camera_rig_path: NodePath
@export var visual_root_path: NodePath

const _ControlMath := preload("res://scripts/utils/mobile_control_math.gd")

var current_state: MoveState = MoveState.IDLE
var _camera_rig: Node3D = null
var _visual_root: Node3D = null
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _last_emitted_state: StringName = &""
var _telemetry_timer: float = 0.0
var _step_timer: float = 0.0
var _was_grounded: bool = true


func _ready() -> void:
	floor_max_angle = deg_to_rad(45.0)
	floor_snap_length = 0.25

	if not camera_rig_path.is_empty():
		_camera_rig = get_node_or_null(camera_rig_path) as Node3D
	if not visual_root_path.is_empty():
		_visual_root = get_node_or_null(visual_root_path) as Node3D

	_emit_state_if_changed()


func _physics_process(delta: float) -> void:
	_update_timers(delta)
	_apply_gravity(delta)
	_handle_jump()
	_handle_horizontal_movement(delta)

	move_and_slide()

	var grounded_now: bool = is_on_floor()
	if grounded_now and not _was_grounded and velocity.y >= -0.1:
		AudioManager.play_sfx("land", 0.06)
	_was_grounded = grounded_now

	_update_state()
	_update_footsteps(delta)
	_emit_state_if_changed()
	_emit_telemetry(delta)


func _update_timers(delta: float) -> void:
	if is_on_floor():
		_coyote_timer = coyote_time_sec
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

	if InputManager.consume_jump_pressed():
		_jump_buffer_timer = jump_buffer_sec
	else:
		_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0


func _handle_jump() -> void:
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		velocity.y = jump_velocity
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		AudioManager.play_sfx("jump", 0.05)


func _handle_horizontal_movement(delta: float) -> void:
	var input_vec: Vector2 = InputManager.get_move_vector()
	var move_dir: Vector3 = _get_camera_relative_direction(input_vec)

	var target_speed: float = 0.0
	if move_dir.length_squared() > 0.001:
		var sprinting: bool = _ControlMath.compute_sprint_active(
			false,
			false,
			InputManager.is_sprinting(),
			input_vec.length()
		)
		target_speed = run_speed if sprinting else walk_speed * input_vec.length()

	var target_vel: Vector3 = move_dir * target_speed
	var accel: float
	if is_on_floor():
		accel = ground_acceleration if target_speed > 0.01 else ground_deceleration
	else:
		accel = air_acceleration

	velocity.x = move_toward(velocity.x, target_vel.x, accel * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, accel * delta)

	if _visual_root != null and move_dir.length_squared() > 0.001:
		var target_yaw: float = atan2(move_dir.x, move_dir.z)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, turn_speed * delta)


func _get_camera_relative_direction(input_vec: Vector2) -> Vector3:
	if input_vec.length_squared() <= 0.001:
		return Vector3.ZERO

	var yaw: float = 0.0
	if _camera_rig != null:
		yaw = _camera_rig.global_rotation.y

	var basis_yaw: Basis = Basis(Vector3.UP, yaw)
	var forward: Vector3 = -basis_yaw.z
	var right: Vector3 = basis_yaw.x
	forward.y = 0.0
	right.y = 0.0
	forward = forward.normalized()
	right = right.normalized()

	var dir: Vector3 = (right * input_vec.x) - (forward * input_vec.y)
	return dir.normalized() if dir.length_squared() > 0.001 else Vector3.ZERO


func _update_state() -> void:
	if not is_on_floor():
		current_state = MoveState.JUMP_ASCEND if velocity.y > 0.2 else MoveState.FALL
		return

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if horiz_speed < 0.2:
		current_state = MoveState.IDLE
	elif horiz_speed > walk_speed + 0.5:
		current_state = MoveState.RUN
	else:
		current_state = MoveState.WALK


func _update_footsteps(delta: float) -> void:
	if current_state == MoveState.WALK or current_state == MoveState.RUN:
		var interval: float = 0.30 if current_state == MoveState.RUN else 0.46
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = interval
			AudioManager.play_sfx("footstep", 0.12)
	else:
		_step_timer = 0.12


func _emit_state_if_changed() -> void:
	var state_name: StringName = get_state_name()
	if state_name != _last_emitted_state:
		_last_emitted_state = state_name
		EventBus.player_state_changed.emit(state_name)


func _emit_telemetry(delta: float) -> void:
	_telemetry_timer += delta
	if _telemetry_timer >= 0.1:
		_telemetry_timer = 0.0
		EventBus.player_position_updated.emit(global_position, is_on_floor())


func get_state_name() -> StringName:
	match current_state:
		MoveState.IDLE:
			return &"IDLE"
		MoveState.WALK:
			return &"WALK"
		MoveState.RUN:
			return &"RUN"
		MoveState.JUMP_ASCEND:
			return &"JUMP"
		MoveState.FALL:
			return &"FALL"
		_:
			return &"IDLE"


func get_facing_yaw() -> float:
	if _visual_root != null:
		return _visual_root.rotation.y
	return rotation.y


func set_facing_yaw(yaw: float) -> void:
	if not is_finite(yaw):
		return
	if _visual_root != null:
		_visual_root.rotation.y = yaw
	else:
		rotation.y = yaw


func reset_transient_state() -> void:
	velocity = Vector3.ZERO
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	current_state = MoveState.IDLE
	_emit_state_if_changed()
