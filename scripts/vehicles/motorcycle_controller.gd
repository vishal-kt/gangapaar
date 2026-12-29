# MotorcycleController — Arcade CharacterBody3D controller for the first commuter motorcycle.
# Handles mounting, safe clearance-checked dismounting, visual lean, chunk lifecycle, and save state.
# Reads exclusively from InputManager; communicates externally via EventBus / explicit references.
class_name MotorcycleController
extends CharacterBody3D

const _VehicleMath := preload("res://scripts/vehicles/vehicle_math.gd")
const _MathUtils := preload("res://scripts/utils/math_utils.gd")
const _SaveSchema := preload("res://scripts/save/save_schema.gd")

const LAYER_WORLD_STATIC: int = 1
const LAYER_NPC: int = 4
const LAYER_VEHICLE: int = 8
const LAYER_PROPS_DYNAMIC: int = 16
const DISMOUNT_OBSTACLE_MASK: int = LAYER_WORLD_STATIC | LAYER_NPC | LAYER_VEHICLE | LAYER_PROPS_DYNAMIC

@export var vehicle_data: VehicleData = null
@export var player_path: NodePath
@export var camera_rig_path: NodePath
@export var world_manager_path: NodePath

@export_group("Child Nodes")
@export var visual_pivot_path: NodePath
@export var front_wheel_path: NodePath
@export var rear_wheel_path: NodePath
@export var seat_anchor_path: NodePath
@export var interactable_path: NodePath
@export var audio_controller_path: NodePath
@export var dismount_left_path: NodePath
@export var dismount_right_path: NodePath
@export var dismount_rear_path: NodePath

@export_group("Default Spawn")
@export var default_spawn_position: Vector3 = Vector3(-8.0, 0.2, 6.0)
@export var default_spawn_yaw: float = 0.0

var vehicle_exists: bool = true
var vehicle_available: bool = true
var vehicle_owned: bool = true

var _player: CharacterBody3D = null
var _camera_rig: Node3D = null
var _world_manager: WorldManager = null
var _visual_pivot: Node3D = null
var _front_wheel: Node3D = null
var _rear_wheel: Node3D = null
var _seat_anchor: Marker3D = null
var _interactable: Interactable = null
var _audio_controller: VehicleAudioController = null
var _dismount_markers: Array[Marker3D] = []

var _is_occupied: bool = false
var _forward_speed: float = 0.0
var _current_lean_rad: float = 0.0
var _steer_smooth: float = 0.0
var _current_chunk: Vector2i = Vector2i.ZERO
var _is_frozen_by_chunk: bool = false
var _saved_player_collision_layer: int = 2
var _saved_player_collision_mask: int = 29
var _hud_emit_timer: float = 0.0
var _was_braking: bool = false


func _ready() -> void:
	floor_max_angle = deg_to_rad(35.0)
	floor_snap_length = 0.30
	collision_layer = LAYER_VEHICLE
	collision_mask = LAYER_WORLD_STATIC | LAYER_NPC | LAYER_PROPS_DYNAMIC

	if vehicle_data == null:
		vehicle_data = VehicleData.new()

	_player = get_node_or_null(player_path) as CharacterBody3D
	_camera_rig = get_node_or_null(camera_rig_path) as Node3D
	_world_manager = get_node_or_null(world_manager_path) as WorldManager
	_visual_pivot = get_node_or_null(visual_pivot_path) as Node3D
	_front_wheel = get_node_or_null(front_wheel_path) as Node3D
	_rear_wheel = get_node_or_null(rear_wheel_path) as Node3D
	_seat_anchor = get_node_or_null(seat_anchor_path) as Marker3D
	_interactable = get_node_or_null(interactable_path) as Interactable
	_audio_controller = get_node_or_null(audio_controller_path) as VehicleAudioController

	_dismount_markers.clear()
	for p: NodePath in [dismount_left_path, dismount_right_path, dismount_rear_path]:
		if not p.is_empty():
			var marker: Marker3D = get_node_or_null(p) as Marker3D
			if marker != null:
				_dismount_markers.append(marker)

	_current_chunk = _compute_current_chunk()
	_connect_events()
	_refresh_availability_visuals()


func _exit_tree() -> void:
	if EventBus.chunk_loaded.is_connected(_on_chunk_loaded):
		EventBus.chunk_loaded.disconnect(_on_chunk_loaded)
	if EventBus.chunk_unloading.is_connected(_on_chunk_unloading):
		EventBus.chunk_unloading.disconnect(_on_chunk_unloading)
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)
	if EventBus.interact_requested.is_connected(_on_interact_requested):
		EventBus.interact_requested.disconnect(_on_interact_requested)


func _connect_events() -> void:
	EventBus.chunk_loaded.connect(_on_chunk_loaded)
	EventBus.chunk_unloading.connect(_on_chunk_unloading)
	EventBus.game_state_changed.connect(_on_game_state_changed)
	EventBus.interact_requested.connect(_on_interact_requested)


func get_vehicle_id() -> String:
	return vehicle_data.vehicle_id if vehicle_data != null else "motorcycle_01"


func is_occupied() -> bool:
	return _is_occupied


func can_mount() -> bool:
	return (
		vehicle_exists
		and vehicle_available
		and not _is_occupied
		and not _is_frozen_by_chunk
		and GameManager.current_state == GameManager.GameState.PLAYING
	)


func get_current_speed_mps() -> float:
	return _forward_speed


func get_current_speed_kmh() -> int:
	return _VehicleMath.speed_mps_to_kmh_int(_forward_speed)


func _physics_process(delta: float) -> void:
	if _is_frozen_by_chunk and not _is_occupied:
		return

	if not _is_occupied:
		_apply_parked_gravity(delta)
		return

	if GameManager.current_state != GameManager.GameState.RIDING:
		return

	if InputManager.consume_dismount_pressed():
		try_dismount()
		if not _is_occupied:
			return

	var throttle: float = InputManager.get_vehicle_throttle()
	var brake: float = InputManager.get_vehicle_brake()
	var steer: float = InputManager.get_vehicle_steer()

	_forward_speed = _VehicleMath.compute_next_speed(
		_forward_speed,
		throttle,
		brake,
		delta,
		vehicle_data.max_forward_speed_mps,
		vehicle_data.max_reverse_speed_mps,
		vehicle_data.acceleration_mps2,
		vehicle_data.braking_mps2,
		vehicle_data.reverse_acceleration_mps2,
		vehicle_data.coast_drag_mps2
	)

	var braking_now: bool = brake > 0.25 and _forward_speed > 3.2
	if braking_now and not _was_braking and _audio_controller != null:
		_audio_controller.play_brake_cue()
	_was_braking = braking_now

	_steer_smooth = move_toward(_steer_smooth, steer, 7.5 * delta)
	var yaw_delta: float = _VehicleMath.compute_yaw_delta(
		_steer_smooth,
		_forward_speed,
		delta,
		vehicle_data.max_steer_rate_rad,
		vehicle_data.max_forward_speed_mps
	)
	rotation.y += yaw_delta

	var forward_dir: Vector3 = -global_transform.basis.z
	forward_dir.y = 0.0
	if forward_dir.length_squared() > 0.0001:
		forward_dir = forward_dir.normalized()

	velocity.x = forward_dir.x * _forward_speed
	velocity.z = forward_dir.z * _forward_speed
	if not is_on_floor():
		velocity.y -= vehicle_data.gravity_mps2 * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()

	# Dampen internal speed if we collided solidly with a wall or building.
	var actual_horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if absf(_forward_speed) > 0.5 and get_slide_collision_count() > 0:
		var projected: float = actual_horiz.dot(forward_dir)
		_forward_speed = move_toward(_forward_speed, projected, 18.0 * delta)

	_update_visuals(delta)
	_sync_rider_position()
	_update_chunk_tracking()

	if _audio_controller != null:
		var pitch: float = _VehicleMath.compute_engine_pitch(
			_forward_speed,
			throttle,
			vehicle_data.max_forward_speed_mps
		)
		_audio_controller.update_engine_pitch(pitch)

	_hud_emit_timer += delta
	if _hud_emit_timer >= 0.08:
		_hud_emit_timer = 0.0
		EventBus.vehicle_speed_updated.emit(
			get_current_speed_kmh(),
			_forward_speed,
			vehicle_data.max_forward_speed_mps
		)
		EventBus.player_position_updated.emit(global_position, is_on_floor())


func _apply_parked_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= vehicle_data.gravity_mps2 * delta
		move_and_slide()
	else:
		velocity = Vector3.ZERO


func _update_visuals(delta: float) -> void:
	var target_lean: float = _VehicleMath.compute_target_lean_rad(
		_steer_smooth,
		_forward_speed,
		vehicle_data.max_lean_deg,
		vehicle_data.max_forward_speed_mps
	)
	var lean_weight: float = 1.0 - exp(-vehicle_data.lean_smoothing * delta)
	_current_lean_rad = lerpf(_current_lean_rad, target_lean, lean_weight)
	if _visual_pivot != null:
		_visual_pivot.rotation.z = _current_lean_rad

	var radius: float = maxf(vehicle_data.wheel_radius_m, 0.1)
	var spin_rad: float = -(_forward_speed * delta) / radius
	if _front_wheel != null:
		_front_wheel.rotate_x(spin_rad)
	if _rear_wheel != null:
		_rear_wheel.rotate_x(spin_rad)


func _sync_rider_position() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var target_pos: Vector3 = _seat_anchor.global_position if _seat_anchor != null else global_position
	_player.global_position = target_pos
	_player.velocity = Vector3.ZERO


func _update_chunk_tracking() -> void:
	var new_chunk: Vector2i = _compute_current_chunk()
	if new_chunk != _current_chunk:
		var prev: Vector2i = _current_chunk
		_current_chunk = new_chunk
		if _is_occupied:
			EventBus.player_chunk_changed.emit(_current_chunk, prev)


func _compute_current_chunk() -> Vector2i:
	return _MathUtils.world_to_chunk(global_position, DataRegistry.chunk_size_meters)


func try_mount(actor: Node3D) -> bool:
	if not can_mount():
		return false
	if actor == null or not is_instance_valid(actor):
		return false
	if _player != null and actor != _player:
		return false
	if _player == null and actor is CharacterBody3D:
		_player = actor as CharacterBody3D
	if _player == null:
		return false

	_is_occupied = true
	_is_frozen_by_chunk = false
	visible = true
	_forward_speed = 0.0
	_steer_smooth = 0.0
	_was_braking = false

	# Preserve Player node, money, inventory, and facing; disable only foot physics/collision while seated.
	_saved_player_collision_layer = _player.collision_layer
	_saved_player_collision_mask = _player.collision_mask
	_player.collision_layer = 0
	_player.collision_mask = 0
	_player.set_physics_process(false)
	_player.visible = false
	if _player.has_method("reset_transient_state"):
		_player.call("reset_transient_state")
	_sync_rider_position()

	if _interactable != null:
		_interactable.enabled = false
		EventBus.interact_prompt_changed.emit(false, "")

	InputManager.clear_transient_inputs()
	if _camera_rig != null and _camera_rig.has_method("enter_vehicle_mode"):
		_camera_rig.call(
			"enter_vehicle_mode",
			self,
			vehicle_data.camera_arm_length_delta,
			vehicle_data.camera_height_offset_delta,
			vehicle_data.camera_max_fov_delta_deg
		)

	if _audio_controller != null:
		_audio_controller.on_mount()

	GameManager.set_state(GameManager.GameState.RIDING)
	EventBus.vehicle_mounted.emit(get_vehicle_id(), self)
	EventBus.vehicle_speed_updated.emit(0, 0.0, vehicle_data.max_forward_speed_mps)
	return true


func try_dismount() -> bool:
	if not _is_occupied or _player == null or not is_instance_valid(_player):
		return false

	if not _VehicleMath.can_dismount_at_speed(_forward_speed, vehicle_data.max_dismount_speed_mps):
		EventBus.toast_message.emit("Cannot dismount here.")
		return false

	var exit_check: Dictionary = _find_safe_dismount_position()
	if not bool(exit_check["ok"]):
		EventBus.toast_message.emit("Cannot dismount here.")
		return false

	var exit_pos: Vector3 = exit_check["position"] as Vector3
	_release_player_to_position(exit_pos, rotation.y, true)
	return true


func force_park_for_load_or_menu(safe_player_pos: Vector3, safe_player_yaw: float) -> void:
	if not _is_occupied:
		return
	_release_player_to_position(safe_player_pos, safe_player_yaw, false)


func _release_player_to_position(exit_pos: Vector3, exit_yaw: float, switch_to_playing: bool) -> void:
	_is_occupied = false
	_forward_speed = 0.0
	_steer_smooth = 0.0
	_current_lean_rad = 0.0
	_was_braking = false
	velocity = Vector3.ZERO
	if _visual_pivot != null:
		_visual_pivot.rotation.z = 0.0

	InputManager.clear_transient_inputs()

	if _player != null and is_instance_valid(_player):
		_player.global_position = exit_pos
		_player.collision_layer = _saved_player_collision_layer
		_player.collision_mask = _saved_player_collision_mask
		_player.visible = true
		_player.set_physics_process(true)
		if _player.has_method("reset_transient_state"):
			_player.call("reset_transient_state")
		if _player.has_method("set_facing_yaw"):
			_player.call("set_facing_yaw", exit_yaw)

	if _camera_rig != null and _camera_rig.has_method("exit_vehicle_mode"):
		_camera_rig.call("exit_vehicle_mode", _player)

	if _audio_controller != null:
		_audio_controller.on_dismount()

	if _interactable != null:
		_interactable.enabled = (vehicle_exists and vehicle_available)

	_current_chunk = _compute_current_chunk()
	_sync_chunk_residency()

	EventBus.vehicle_dismounted.emit(get_vehicle_id())
	if switch_to_playing:
		GameManager.set_state(GameManager.GameState.PLAYING)
		SaveManager.mark_dirty("vehicle_dismount", false)


func get_safe_save_player_position() -> Vector3:
	if not _is_occupied and _player != null and is_instance_valid(_player):
		return _player.global_position
	var exit_check: Dictionary = _find_safe_dismount_position()
	if bool(exit_check["ok"]):
		return exit_check["position"] as Vector3
	# Guaranteed fallback offset sanitized by SaveSchema.
	var valid_chunks: Array[Vector2i] = DataRegistry.get_all_chunk_coords()
	var side_guess: Vector3 = global_position + (global_transform.basis.x * -1.4)
	var sanitized: Dictionary = _SaveSchema.sanitize_player_position(
		[side_guess.x, maxf(side_guess.y, 0.2), side_guess.z],
		valid_chunks,
		DataRegistry.chunk_size_meters
	)
	return sanitized["position"] as Vector3


func _find_safe_dismount_position() -> Dictionary:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() != null else null
	var valid_chunks: Array[Vector2i] = DataRegistry.get_all_chunk_coords()
	var candidates_info: Array[Dictionary] = []

	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.75

	var exclude_rids: Array[RID] = []
	if _player != null and is_instance_valid(_player):
		exclude_rids.append(_player.get_rid())

	var idx: int = 0
	for marker: Marker3D in _dismount_markers:
		var cand: Vector3 = marker.global_position
		var finite_ok: bool = cand.is_finite()
		var in_bounds: bool = false
		var has_ground: bool = false
		var is_clear: bool = false
		var resolved_pos: Vector3 = cand

		if finite_ok:
			var target_chunk: Vector2i = _MathUtils.world_to_chunk(cand, DataRegistry.chunk_size_meters)
			in_bounds = valid_chunks.is_empty() or valid_chunks.has(target_chunk)
			if in_bounds and _world_manager != null and not _world_manager.is_chunk_loaded(target_chunk):
				in_bounds = false

		if finite_ok and in_bounds and space != null:
			# 1. Ground check raycast downwards onto world_static.
			var ray_from: Vector3 = cand + Vector3(0.0, 1.8, 0.0)
			var ray_to: Vector3 = cand + Vector3(0.0, -2.5, 0.0)
			var ray_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
				ray_from,
				ray_to,
				LAYER_WORLD_STATIC,
				exclude_rids
			)
			var ground_hit: Dictionary = space.intersect_ray(ray_query)
			if not ground_hit.is_empty():
				var hit_pos: Vector3 = ground_hit["position"] as Vector3
				var hit_normal: Vector3 = ground_hit["normal"] as Vector3
				if hit_normal.y >= 0.65 and hit_pos.y >= _SaveSchema.MIN_VALID_Y and hit_pos.y <= _SaveSchema.MAX_VALID_Y:
					has_ground = true
					resolved_pos = Vector3(cand.x, hit_pos.y + 0.08, cand.z)

			# 2. Capsule clearance check against static world, NPCs, motorcycle itself, and dynamic props.
			if has_ground:
				var shape_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
				shape_query.shape = shape
				shape_query.transform = Transform3D(Basis.IDENTITY, resolved_pos + Vector3(0.0, 0.90, 0.0))
				shape_query.collision_mask = DISMOUNT_OBSTACLE_MASK
				shape_query.exclude = exclude_rids
				shape_query.margin = 0.04
				var hits: Array[Dictionary] = space.intersect_shape(shape_query, 4)
				is_clear = hits.is_empty()

		candidates_info.append({
			"index": idx,
			"is_finite": finite_ok,
			"in_bounds": in_bounds,
			"has_ground": has_ground,
			"is_clear": is_clear,
			"position": resolved_pos,
		})
		idx += 1

	return _VehicleMath.resolve_dismount_candidate(candidates_info)


func to_save_dict() -> Dictionary:
	var c: Vector2i = _compute_current_chunk()
	return {
		"exists": vehicle_exists,
		"available": vehicle_available,
		"owned": vehicle_owned,
		"position": [global_position.x, global_position.y, global_position.z],
		"rotation_y": rotation.y,
		"chunk": [c.x, c.y],
	}


func apply_save_dict(raw_entry: Dictionary) -> void:
	# Always restore parked & unoccupied.
	if _is_occupied:
		force_park_for_load_or_menu(get_safe_save_player_position(), rotation.y)

	vehicle_exists = bool(raw_entry.get("exists", true))
	vehicle_available = bool(raw_entry.get("available", false))
	vehicle_owned = bool(raw_entry.get("owned", false))

	var valid_chunks: Array[Vector2i] = DataRegistry.get_all_chunk_coords()
	var pos_check: Dictionary = _SaveSchema.sanitize_vehicle_position(
		raw_entry.get("position", null),
		valid_chunks,
		DataRegistry.chunk_size_meters
	)
	var target_pos: Vector3 = pos_check["position"] as Vector3
	var raw_yaw: Variant = raw_entry.get("rotation_y", default_spawn_yaw)
	var target_yaw: float = float(raw_yaw) if (typeof(raw_yaw) == TYPE_INT or typeof(raw_yaw) == TYPE_FLOAT) and is_finite(float(raw_yaw)) else default_spawn_yaw

	global_position = target_pos
	rotation = Vector3(0.0, target_yaw, 0.0)
	velocity = Vector3.ZERO
	_forward_speed = 0.0
	_steer_smooth = 0.0
	_current_lean_rad = 0.0
	if _visual_pivot != null:
		_visual_pivot.rotation.z = 0.0

	_current_chunk = _compute_current_chunk()
	_refresh_availability_visuals()
	_sync_chunk_residency()


func reset_for_new_game() -> void:
	apply_save_dict(_SaveSchema.build_default_vehicle_entry(true, true, true))


func _refresh_availability_visuals() -> void:
	var should_show: bool = vehicle_exists and not _is_frozen_by_chunk
	visible = should_show
	if _interactable != null:
		_interactable.enabled = (vehicle_exists and vehicle_available and not _is_occupied and not _is_frozen_by_chunk)
	collision_layer = LAYER_VEHICLE if vehicle_exists else 0


func _sync_chunk_residency() -> void:
	if _is_occupied:
		_is_frozen_by_chunk = false
		visible = true
		return
	if _world_manager == null:
		_is_frozen_by_chunk = false
		_refresh_availability_visuals()
		return
	var loaded: bool = _world_manager.is_chunk_loaded(_current_chunk)
	_is_frozen_by_chunk = not loaded
	_refresh_availability_visuals()


func _on_chunk_loaded(chunk_coord: Vector2i, _chunk_node: Node3D) -> void:
	if chunk_coord == _current_chunk:
		_is_frozen_by_chunk = false
		_refresh_availability_visuals()


func _on_chunk_unloading(chunk_coord: Vector2i) -> void:
	if _VehicleMath.should_freeze_when_chunk_unloads(_current_chunk, chunk_coord, _is_occupied):
		_is_frozen_by_chunk = true
		_refresh_availability_visuals()


func _on_game_state_changed(new_state: int, _prev_state: int) -> void:
	if new_state == GameManager.GameState.MAIN_MENU:
		if _is_occupied:
			force_park_for_load_or_menu(get_safe_save_player_position(), rotation.y)
	elif new_state == GameManager.GameState.PAUSED:
		_was_braking = false


func _on_interact_requested() -> void:
	# Desktop E fallback to dismount while riding.
	if _is_occupied and GameManager.current_state == GameManager.GameState.RIDING:
		try_dismount()
