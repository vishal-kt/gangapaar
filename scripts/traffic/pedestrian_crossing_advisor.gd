# PedestrianCrossingAdvisor — Pure zero-autoload crossing safety helper over Stage 2 crossing metadata.
# Uses active vehicle snapshots (distance, speed, direction); zero per-frame raycasts.
class_name PedestrianCrossingAdvisor
extends RefCounted

enum CrossingState {
	WALKING,
	APPROACHING_CROSSING,
	WAITING_FOR_TRAFFIC,
	CROSSING,
	RESUMING_WALK,
}

const APPROACH_RADIUS_M: float = 5.5
const ON_CROSSING_RADIUS_M: float = 3.2
const UNSAFE_VEHICLE_DIST_M: float = 11.0
const UNSAFE_MOVING_SPEED_MPS: float = 0.6
const MAX_WAIT_DEADLOCK_SEC: float = 6.0

var _crossings: Array[Dictionary] = []


func setup(road_net: RoadNetwork) -> void:
	_crossings.clear()
	if road_net == null:
		return
	for raw_c: Dictionary in road_net.get_all_crossings():
		if is_crossing_entry_valid(raw_c):
			_crossings.append(raw_c.duplicate(true))


static func is_crossing_entry_valid(entry: Dictionary) -> bool:
	if entry.is_empty():
		return false
	var cid: String = str(entry.get("id", ""))
	var axis: String = str(entry.get("axis", ""))
	var center: Variant = entry.get("center", null)
	var width_m: float = float(entry.get("width_m", 0.0))
	if cid.is_empty() or (axis != "ns" and axis != "ew"):
		return false
	if not (center is Array) or (center as Array).size() != 3:
		return false
	for i: int in range(3):
		if not TrafficVehicleMath.is_finite_float(float((center as Array)[i])):
			return false
	return TrafficVehicleMath.is_finite_float(width_m) and width_m > 0.5


func get_crossing_count() -> int:
	return _crossings.size()


func get_valid_crossings() -> Array[Dictionary]:
	return _crossings.duplicate(true)


func find_nearby_crossing(world_pos: Vector3, max_radius_m: float = APPROACH_RADIUS_M) -> Dictionary:
	var best: Dictionary = {}
	var best_dist: float = max_radius_m
	for c: Dictionary in _crossings:
		var arr: Array = c["center"] as Array
		var c_pos: Vector3 = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		var d: float = TrafficVehicleMath.horizontal_distance(world_pos, c_pos)
		if d <= best_dist:
			best_dist = d
			best = c
	return best


func is_crossing_safe(
	crossing_entry: Dictionary,
	vehicle_snapshots: Array[Dictionary],
	waited_sec: float = 0.0
) -> bool:
	if not is_crossing_entry_valid(crossing_entry):
		return true
	if waited_sec >= MAX_WAIT_DEADLOCK_SEC:
		return true
	var arr: Array = crossing_entry["center"] as Array
	var c_pos: Vector3 = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	var half_w: float = float(crossing_entry.get("width_m", 6.0)) * 0.5

	for snap: Dictionary in vehicle_snapshots:
		var speed: float = float(snap.get("current_speed_mps", 0.0))
		if speed < UNSAFE_MOVING_SPEED_MPS:
			continue
		var pos_var: Variant = snap.get("position", null)
		if not (pos_var is Array) or (pos_var as Array).size() != 3:
			continue
		var v_pos: Vector3 = Vector3(float((pos_var as Array)[0]), float((pos_var as Array)[1]), float((pos_var as Array)[2]))
		var dist: float = TrafficVehicleMath.horizontal_distance(v_pos, c_pos)
		if dist > UNSAFE_VEHICLE_DIST_M + half_w:
			continue
		# Check if vehicle is moving toward the crossing rather than already past it
		var dir_str: String = str(snap.get("direction", ""))
		var travel_vec: Vector3 = RoadNetwork.get_direction_vector(dir_str)
		var to_cross: Vector3 = TrafficVehicleMath.horizontal_direction(v_pos, c_pos)
		if travel_vec == Vector3.ZERO or to_cross == Vector3.ZERO or travel_vec.dot(to_cross) > 0.25:
			return false
	return true


func evaluate_pedestrian_crossing_state(
	current_crossing_state: CrossingState,
	ped_pos: Vector3,
	vehicle_snapshots: Array[Dictionary],
	waited_sec: float
) -> Dictionary:
	var nearby: Dictionary = find_nearby_crossing(ped_pos, APPROACH_RADIUS_M)
	if nearby.is_empty():
		if current_crossing_state == CrossingState.CROSSING or current_crossing_state == CrossingState.WAITING_FOR_TRAFFIC:
			return {"state": CrossingState.RESUMING_WALK, "should_pause": false, "crossing_id": "", "reset_wait": true}
		return {"state": CrossingState.WALKING, "should_pause": false, "crossing_id": "", "reset_wait": true}

	var cid: String = str(nearby["id"])
	var arr: Array = nearby["center"] as Array
	var c_pos: Vector3 = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	var dist: float = TrafficVehicleMath.horizontal_distance(ped_pos, c_pos)
	var safe: bool = is_crossing_safe(nearby, vehicle_snapshots, waited_sec)

	if current_crossing_state == CrossingState.CROSSING:
		if dist > ON_CROSSING_RADIUS_M:
			return {"state": CrossingState.RESUMING_WALK, "should_pause": false, "crossing_id": cid, "reset_wait": true}
		return {"state": CrossingState.CROSSING, "should_pause": false, "crossing_id": cid, "reset_wait": false}

	if dist <= ON_CROSSING_RADIUS_M:
		if safe:
			return {"state": CrossingState.CROSSING, "should_pause": false, "crossing_id": cid, "reset_wait": true}
		return {"state": CrossingState.WAITING_FOR_TRAFFIC, "should_pause": true, "crossing_id": cid, "reset_wait": false}

	if not safe:
		return {"state": CrossingState.APPROACHING_CROSSING, "should_pause": false, "crossing_id": cid, "reset_wait": false}
	return {"state": CrossingState.WALKING, "should_pause": false, "crossing_id": cid, "reset_wait": true}
