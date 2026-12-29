# TrafficSpawnPolicy — Pure zero-autoload rules for Stage 4 traffic spawning, despawning,
# chunk readiness checks, vehicle caps, and route chaining over RoadNetwork.
class_name TrafficSpawnPolicy
extends RefCounted

const CAP_LOW: int = 3
const CAP_MEDIUM: int = 6
const CAP_HIGH: int = 10

const MIN_SPAWN_PLAYER_DIST_M: float = 18.0
const MIN_SPAWN_PLAYER_FRONT_DIST_M: float = 34.0
const PLAYER_FRONT_DOT_THRESHOLD: float = 0.55
const MIN_SPAWN_VEHICLE_CLEARANCE_M: float = 8.5
const MIN_DESPAWN_PLAYER_DIST_M: float = 14.0
const MAX_ACTIVE_DISTANCE_M: float = 175.0


static func get_cap_for_tier(tier: String) -> int:
	match tier:
		"high":
			return CAP_HIGH
		"medium":
			return CAP_MEDIUM
		_:
			return CAP_LOW


static func chunk_key(coord: Vector2i) -> String:
	return "%d_%d" % [coord.x, coord.y]


static func are_segment_chunks_loaded(road_net: RoadNetwork, segment_id: String, loaded_chunk_keys: Dictionary) -> bool:
	if road_net == null or not road_net.has_segment(segment_id):
		return false
	var seg: Dictionary = road_net.get_segment(segment_id)
	var raw_chunks: Variant = seg.get("chunks", [])
	if not (raw_chunks is Array) or (raw_chunks as Array).is_empty():
		return false
	for item: Variant in (raw_chunks as Array):
		if not (item is Array) or (item as Array).size() != 2:
			return false
		var key: String = "%d_%d" % [int((item as Array)[0]), int((item as Array)[1])]
		if not loaded_chunk_keys.has(key):
			return false
	return true


static func is_valid_spawn_candidate(
	road_net: RoadNetwork,
	segment_id: String,
	category: String,
	loaded_chunk_keys: Dictionary,
	has_player: bool,
	player_pos: Vector3,
	player_forward: Vector3,
	existing_positions: Array[Vector3]
) -> bool:
	if road_net == null or not road_net.is_valid():
		return false
	if not road_net.has_segment(segment_id):
		return false
	var seg: Dictionary = road_net.get_segment(segment_id)
	if not bool(seg.get("is_spawn_port", false)):
		return false
	if not road_net.is_vehicle_type_allowed(segment_id, category):
		return false
	if not are_segment_chunks_loaded(road_net, segment_id, loaded_chunk_keys):
		return false
	var wps: Array[Vector3] = road_net.get_segment_waypoints(segment_id)
	if wps.size() < 2:
		return false
	var spawn_pos: Vector3 = wps[0]
	if has_player:
		var dist_to_player: float = TrafficVehicleMath.horizontal_distance(spawn_pos, player_pos)
		if dist_to_player < MIN_SPAWN_PLAYER_DIST_M:
			return false
		if dist_to_player < MIN_SPAWN_PLAYER_FRONT_DIST_M:
			var fwd: Vector3 = Vector3(player_forward.x, 0.0, player_forward.z)
			if fwd.length_squared() > 0.001:
				fwd = fwd.normalized()
				var to_spawn: Vector3 = TrafficVehicleMath.horizontal_direction(player_pos, spawn_pos)
				if fwd.dot(to_spawn) >= PLAYER_FRONT_DOT_THRESHOLD:
					return false
	for other_pos: Vector3 in existing_positions:
		if TrafficVehicleMath.horizontal_distance(spawn_pos, other_pos) < MIN_SPAWN_VEHICLE_CLEARANCE_M:
			return false
	return true


static func is_despawn_port(road_net: RoadNetwork, segment_id: String) -> bool:
	if road_net == null or not road_net.has_segment(segment_id):
		return false
	return bool(road_net.get_segment(segment_id).get("is_despawn_port", false))


static func choose_next_segment(
	road_net: RoadNetwork,
	current_segment_id: String,
	category: String,
	loaded_chunk_keys: Dictionary,
	seed_index: int
) -> String:
	if road_net == null:
		return ""
	var candidates: Array[String] = road_net.get_next_segments_for_vehicle(current_segment_id, category)
	var valid_loaded: Array[String] = []
	for cid: String in candidates:
		if are_segment_chunks_loaded(road_net, cid, loaded_chunk_keys):
			valid_loaded.append(cid)
	if valid_loaded.is_empty():
		return ""
	return valid_loaded[posmod(seed_index, valid_loaded.size())]


static func should_despawn_for_distance(
	vehicle_pos: Vector3,
	has_player: bool,
	player_pos: Vector3,
	max_distance_m: float = MAX_ACTIVE_DISTANCE_M
) -> bool:
	if not has_player:
		return false
	return TrafficVehicleMath.horizontal_distance(vehicle_pos, player_pos) > max_distance_m


static func can_safely_recycle_near_player(
	vehicle_pos: Vector3,
	has_player: bool,
	player_pos: Vector3,
	min_recycle_dist_m: float = MIN_DESPAWN_PLAYER_DIST_M
) -> bool:
	if not has_player:
		return true
	return TrafficVehicleMath.horizontal_distance(vehicle_pos, player_pos) >= min_recycle_dist_m
