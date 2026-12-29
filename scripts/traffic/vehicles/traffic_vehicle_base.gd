# TrafficVehicleBase — Lightweight deterministic kinematic AI vehicle base (CharacterBody3D).
# Zero autoload dependencies, zero RigidBody3D, zero per-frame raycasts, zero spawning/manager logic.
# Uses collision_layer = 8 (vehicle) and conservative collision_mask = 1 (world_static only) in Stage 3.
class_name TrafficVehicleBase
extends CharacterBody3D

signal segment_completed(segment_id: String)
signal waypoint_reached(segment_id: String, waypoint_index: int)

const DEFAULT_COLLISION_LAYER: int = 8   # layer 4: vehicle
const DEFAULT_COLLISION_MASK: int = 1    # layer 1: world_static only (Stage 3 isolation)
const MIN_ROUTE_LENGTH_M: float = 0.25

@export var vehicle_data: TrafficVehicleData = null
@export var visual_pivot_path: NodePath = NodePath("VisualPivot")
@export var use_physics_process: bool = true

var vehicle_category: String = ""
var current_segment_id: String = ""
var current_waypoint_index: int = 0
var travel_direction: String = ""
var target_speed_mps: float = 0.0
var current_speed_mps: float = 0.0
var is_active: bool = false
var is_route_completed: bool = false
var stop_requested: bool = false
var surface_y: float = 0.08
var ground_collision_y: float = 0.0
var waypoints: Array[Vector3] = []
var last_yaw_rate_rad: float = 0.0
var last_step_distance_m: float = 0.0
var wheel_spin_rad: float = 0.0

var _visual_pivot: Node3D = null
var _route_speed_limit_mps: float = 0.0
var _route_valid: bool = false


func _init() -> void:
	collision_layer = DEFAULT_COLLISION_LAYER
	collision_mask = DEFAULT_COLLISION_MASK
	_ensure_default_data()
	vehicle_category = vehicle_data.vehicle_category


func _ready() -> void:
	collision_layer = DEFAULT_COLLISION_LAYER
	collision_mask = DEFAULT_COLLISION_MASK
	_ensure_default_data()
	vehicle_category = vehicle_data.vehicle_category
	_cache_visual_nodes()


func _physics_process(delta: float) -> void:
	if not use_physics_process or not is_active:
		return
	step_movement(delta)


func get_vehicle_category() -> String:
	_ensure_default_data()
	if not vehicle_category.is_empty():
		return vehicle_category
	return vehicle_data.vehicle_category


func get_vehicle_dimensions() -> Vector3:
	_ensure_default_data()
	return Vector3(vehicle_data.width_m, vehicle_data.height_m, vehicle_data.length_m)


func is_route_valid() -> bool:
	return _route_valid and waypoints.size() >= 2


func assign_road_segment(road_net: RoadNetwork, segment_id: String, snap_to_start: bool = true) -> bool:
	_ensure_default_data()
	if road_net == null or segment_id.is_empty():
		_invalidate_route()
		return false
	if not road_net.has_segment(segment_id):
		_invalidate_route()
		return false
	var category: String = get_vehicle_category()
	if not road_net.is_vehicle_type_allowed(segment_id, category):
		_invalidate_route()
		return false
	var seg: Dictionary = road_net.get_segment(segment_id)
	var wps: Array[Vector3] = road_net.get_segment_waypoints(segment_id)
	var direction: String = str(seg.get("direction", ""))
	var speed_limit: float = float(seg.get("speed_limit_mps", vehicle_data.max_speed_mps))
	var seg_ground_y: float = float(seg.get("ground_collision_y", 0.0))
	var seg_surface_y: float = float(seg.get("surface_y", 0.08))
	return assign_route_waypoints(
		segment_id,
		direction,
		wps,
		speed_limit,
		snap_to_start,
		seg_ground_y,
		seg_surface_y
	)


func assign_route_waypoints(
	segment_id: String,
	direction: String,
	wps: Array[Vector3],
	speed_limit_mps: float,
	snap_to_start: bool = true,
	seg_ground_y: float = 0.0,
	seg_surface_y: float = 0.08
) -> bool:
	_ensure_default_data()
	if segment_id.is_empty() or not RoadNetwork.VALID_DIRECTIONS.has(direction):
		_invalidate_route()
		return false
	if wps.size() < 2:
		_invalidate_route()
		return false
	var copied: Array[Vector3] = []
	for wp: Vector3 in wps:
		if not TrafficVehicleMath.is_finite_vec3(wp):
			_invalidate_route()
			return false
		copied.append(wp)
	var total_h_len: float = 0.0
	for i: int in range(1, copied.size()):
		total_h_len += TrafficVehicleMath.horizontal_distance(copied[i - 1], copied[i])
	if total_h_len < MIN_ROUTE_LENGTH_M or not TrafficVehicleMath.is_finite_float(total_h_len):
		_invalidate_route()
		return false

	current_segment_id = segment_id
	travel_direction = direction
	waypoints = copied
	ground_collision_y = seg_ground_y if TrafficVehicleMath.is_finite_float(seg_ground_y) else 0.0
	surface_y = seg_surface_y if TrafficVehicleMath.is_finite_float(seg_surface_y) else 0.08
	var safe_limit: float = speed_limit_mps if TrafficVehicleMath.is_finite_float(speed_limit_mps) else vehicle_data.max_speed_mps
	_route_speed_limit_mps = clampf(safe_limit, 0.0, vehicle_data.max_speed_mps)
	target_speed_mps = _route_speed_limit_mps
	current_waypoint_index = 1
	is_route_completed = false
	stop_requested = false
	_route_valid = true

	if snap_to_start:
		var start_pos: Vector3 = waypoints[0]
		position = Vector3(start_pos.x, ground_collision_y + vehicle_data.ground_offset_y, start_pos.z)
		var init_dir: Vector3 = TrafficVehicleMath.horizontal_direction(waypoints[0], waypoints[1])
		if init_dir == Vector3.ZERO:
			init_dir = RoadNetwork.get_direction_vector(travel_direction)
		rotation.y = TrafficVehicleMath.compute_yaw_for_direction(init_dir)
		rotation.x = 0.0
		rotation.z = 0.0
		velocity = Vector3.ZERO
	return true


func set_active(active: bool) -> void:
	is_active = active
	if not is_active:
		velocity = Vector3.ZERO
		last_yaw_rate_rad = 0.0
		last_step_distance_m = 0.0


func request_stop(should_stop: bool) -> void:
	stop_requested = should_stop


func set_target_speed(speed_mps: float) -> void:
	_ensure_default_data()
	var safe_speed: float = speed_mps if TrafficVehicleMath.is_finite_float(speed_mps) else 0.0
	var max_allowed: float = vehicle_data.max_speed_mps
	if _route_speed_limit_mps > 0.0:
		max_allowed = minf(max_allowed, _route_speed_limit_mps)
	target_speed_mps = clampf(safe_speed, 0.0, max_allowed)


func step_movement(delta: float) -> bool:
	_ensure_default_data()
	if not is_active or is_route_completed or not is_route_valid():
		velocity = Vector3.ZERO
		last_yaw_rate_rad = 0.0
		last_step_distance_m = 0.0
		return false
	if delta <= 0.0 or not TrafficVehicleMath.is_finite_float(delta):
		return false

	var base_y: float = ground_collision_y + vehicle_data.ground_offset_y
	var rem_total_dist: float = TrafficVehicleMath.remaining_polyline_distance(
		position,
		waypoints,
		current_waypoint_index
	)
	var desired_speed: float = 0.0 if stop_requested else target_speed_mps
	desired_speed = TrafficVehicleMath.compute_stop_limited_speed(
		desired_speed,
		rem_total_dist,
		vehicle_data.deceleration_mps2,
		vehicle_data.stop_slowdown_distance_m
	)

	current_speed_mps = TrafficVehicleMath.compute_next_speed(
		current_speed_mps,
		desired_speed,
		vehicle_data.max_speed_mps,
		vehicle_data.acceleration_mps2,
		vehicle_data.deceleration_mps2,
		delta
	)

	var prev_yaw: float = rotation.y
	var start_pos: Vector3 = position
	var cur_pos: Vector3 = Vector3(position.x, base_y, position.z)
	var move_budget: float = current_speed_mps * delta
	var travelled: float = 0.0
	var last_heading: Vector3 = RoadNetwork.get_direction_vector(travel_direction)

	# Bounded loop handles short segments cleanly without skipping past the end of the segment.
	var guard: int = 0
	var max_iters: int = waypoints.size() + 2
	while current_waypoint_index < waypoints.size() and guard < max_iters:
		guard += 1
		var target_wp: Vector3 = waypoints[current_waypoint_index]
		var target_flat: Vector3 = Vector3(target_wp.x, base_y, target_wp.z)
		var dist_to_wp: float = TrafficVehicleMath.horizontal_distance(cur_pos, target_flat)
		var dir_to_wp: Vector3 = TrafficVehicleMath.horizontal_direction(cur_pos, target_flat)

		if dist_to_wp <= TrafficVehicleMath.EPSILON:
			_advance_waypoint()
			if is_route_completed:
				cur_pos = target_flat
				break
			continue

		last_heading = dir_to_wp
		var step_dist: float = TrafficVehicleMath.compute_step_distance(
			move_budget / maxf(delta, TrafficVehicleMath.EPSILON),
			delta,
			dist_to_wp,
			false
		)
		var next_pos: Vector3 = Vector3(
			cur_pos.x + dir_to_wp.x * step_dist,
			base_y,
			cur_pos.z + dir_to_wp.z * step_dist
		)
		var reached: bool = TrafficVehicleMath.should_advance_waypoint(
			cur_pos,
			next_pos,
			target_flat,
			vehicle_data.waypoint_reach_radius_m
		)
		cur_pos = next_pos
		travelled += step_dist
		move_budget = maxf(0.0, move_budget - step_dist)

		if reached:
			var is_final_wp: bool = current_waypoint_index >= waypoints.size() - 1
			if is_final_wp:
				cur_pos = target_flat
				_advance_waypoint()
				break
			_advance_waypoint()

		if move_budget <= TrafficVehicleMath.EPSILON:
			break

	position = cur_pos
	last_step_distance_m = travelled

	var target_yaw: float = TrafficVehicleMath.compute_yaw_for_direction(last_heading)
	var new_yaw: float = TrafficVehicleMath.step_yaw_towards(
		prev_yaw,
		target_yaw,
		vehicle_data.max_turn_rate_rad,
		delta
	)
	var yaw_delta: float = TrafficVehicleMath.wrap_angle_diff(new_yaw, prev_yaw)
	rotation.y = new_yaw
	last_yaw_rate_rad = yaw_delta / delta

	var actual_vel_dir: Vector3 = TrafficVehicleMath.horizontal_direction(start_pos, cur_pos)
	if travelled > TrafficVehicleMath.EPSILON and actual_vel_dir != Vector3.ZERO:
		velocity = actual_vel_dir * (travelled / delta)
	else:
		velocity = Vector3.ZERO

	wheel_spin_rad = TrafficVehicleMath.compute_wheel_spin_rad(
		wheel_spin_rad,
		travelled,
		vehicle_data.wheel_radius_m
	)
	_update_visuals(delta, yaw_delta)
	return true


func reset_vehicle_state() -> void:
	_invalidate_route()
	travel_direction = ""
	target_speed_mps = 0.0
	current_speed_mps = 0.0
	is_active = false
	is_route_completed = false
	stop_requested = false
	surface_y = 0.08
	ground_collision_y = 0.0
	last_yaw_rate_rad = 0.0
	last_step_distance_m = 0.0
	wheel_spin_rad = 0.0
	velocity = Vector3.ZERO
	rotation = Vector3.ZERO
	_reset_visuals()


func get_state_snapshot() -> Dictionary:
	return {
		"category": get_vehicle_category(),
		"segment_id": current_segment_id,
		"waypoint_index": current_waypoint_index,
		"waypoint_count": waypoints.size(),
		"direction": travel_direction,
		"current_speed_mps": current_speed_mps,
		"target_speed_mps": target_speed_mps,
		"is_active": is_active,
		"is_route_completed": is_route_completed,
		"stop_requested": stop_requested,
		"position": [position.x, position.y, position.z],
		"yaw_rad": rotation.y,
		"collision_layer": collision_layer,
		"collision_mask": collision_mask,
	}


func _advance_waypoint() -> void:
	var reached_idx: int = current_waypoint_index
	waypoint_reached.emit(current_segment_id, reached_idx)
	if current_waypoint_index >= waypoints.size() - 1:
		current_waypoint_index = waypoints.size()
		is_route_completed = true
		current_speed_mps = 0.0
		target_speed_mps = 0.0
		velocity = Vector3.ZERO
		segment_completed.emit(current_segment_id)
	else:
		current_waypoint_index += 1


func _invalidate_route() -> void:
	current_segment_id = ""
	waypoints.clear()
	current_waypoint_index = 0
	_route_speed_limit_mps = 0.0
	_route_valid = false
	is_route_completed = false
	target_speed_mps = 0.0
	current_speed_mps = 0.0
	velocity = Vector3.ZERO


func _ensure_default_data() -> void:
	if vehicle_data == null:
		vehicle_data = TrafficVehicleData.create_default_motorcycle()


func _cache_visual_nodes() -> void:
	if not visual_pivot_path.is_empty() and has_node(visual_pivot_path):
		_visual_pivot = get_node(visual_pivot_path) as Node3D


func _update_visuals(_delta: float, _yaw_delta_rad: float) -> void:
	pass


func _reset_visuals() -> void:
	if _visual_pivot != null:
		_visual_pivot.rotation = Vector3.ZERO
