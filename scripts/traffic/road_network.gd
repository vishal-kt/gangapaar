# RoadNetwork — Pure RefCounted road graph, Indian left-hand lane math, and strict validator.
# Zero autoload dependencies, zero scene manipulation, zero spawning, zero vehicle controller deps.
class_name RoadNetwork
extends RefCounted

const VALID_DIRECTIONS: Array[String] = ["eb", "wb", "sb", "nb"]
const VALID_VEHICLE_TYPES: Array[String] = ["motorcycle", "car"]
const VALID_JUNCTION_TYPES: Array[String] = ["signal", "priority", "stop"]
const MIN_SEGMENT_LENGTH_M: float = 0.5
const MIN_TWO_WAY_CAR_ROAD_WIDTH_M: float = 5.6

var schema_version: int = 1
var driving_side: String = "left"
var chunk_size_meters: float = 96.0
var surface_y_default: float = 0.08
var ground_collision_y_default: float = 0.0
var vehicle_clearances: Dictionary = {}

var _segments_by_id: Dictionary = {} # seg_id -> Dictionary
var _junctions_by_id: Dictionary = {} # junc_id -> Dictionary
var _crossings_by_id: Dictionary = {} # cross_id -> Dictionary
var _spawn_segment_ids: Array[String] = []
var _despawn_segment_ids: Array[String] = []
var _validation_errors: Array[String] = []
var _is_valid: bool = false


static func compute_left_hand_lane_offset(direction: String, lane_offset_m: float) -> Vector2:
	# Returns horizontal (dx, dz) offset from road centerline for Indian LEFT-HAND traffic.
	# Facing +X (eb): left is -Z. Facing -X (wb): left is +Z.
	# Facing +Z (sb): left is +X. Facing -Z (nb): left is -X.
	var mag: float = absf(lane_offset_m)
	match direction:
		"eb":
			return Vector2(0.0, -mag)
		"wb":
			return Vector2(0.0, mag)
		"sb":
			return Vector2(mag, 0.0)
		"nb":
			return Vector2(-mag, 0.0)
		_:
			return Vector2.ZERO


static func get_direction_vector(direction: String) -> Vector3:
	match direction:
		"eb":
			return Vector3(1.0, 0.0, 0.0)
		"wb":
			return Vector3(-1.0, 0.0, 0.0)
		"sb":
			return Vector3(0.0, 0.0, 1.0)
		"nb":
			return Vector3(0.0, 0.0, -1.0)
		_:
			return Vector3.ZERO


static func compute_polyline_length(waypoints: Array[Vector3]) -> float:
	if waypoints.size() < 2:
		return 0.0
	var total: float = 0.0
	for i: int in range(1, waypoints.size()):
		total += waypoints[i - 1].distance_to(waypoints[i])
	return total


static func parse_waypoints(raw_wps: Variant) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not (raw_wps is Array):
		return out
	for item: Variant in (raw_wps as Array):
		if not (item is Array) or (item as Array).size() != 3:
			return []
		var arr: Array = item as Array
		if not _is_finite_num(arr[0]) or not _is_finite_num(arr[1]) or not _is_finite_num(arr[2]):
			return []
		out.append(Vector3(float(arr[0]), float(arr[1]), float(arr[2])))
	return out


func load_and_validate(data: Dictionary, valid_chunk_coords: Array[Vector2i]) -> Dictionary:
	_segments_by_id.clear()
	_junctions_by_id.clear()
	_crossings_by_id.clear()
	_spawn_segment_ids.clear()
	_despawn_segment_ids.clear()
	_validation_errors.clear()
	_is_valid = false

	if data.is_empty():
		_validation_errors.append("road_network data is empty")
		return _build_result()

	schema_version = int(data.get("schema_version", 1))
	driving_side = str(data.get("driving_side", ""))
	if driving_side != "left":
		_validation_errors.append("driving_side must be 'left' for Indian road rules, got '%s'" % driving_side)

	var raw_chunk_size: Variant = data.get("chunk_size_meters", 96.0)
	if not _is_finite_num(raw_chunk_size) or float(raw_chunk_size) <= 0.0:
		_validation_errors.append("chunk_size_meters must be a positive number")
	else:
		chunk_size_meters = float(raw_chunk_size)

	surface_y_default = float(data.get("surface_y_default", 0.08))
	ground_collision_y_default = float(data.get("ground_collision_y_default", 0.0))

	var raw_clearances: Variant = data.get("vehicle_clearances", {})
	vehicle_clearances = (raw_clearances as Dictionary).duplicate(true) if raw_clearances is Dictionary else {}

	var valid_chunk_keys: Dictionary = {}
	for cc: Vector2i in valid_chunk_coords:
		valid_chunk_keys["%d_%d" % [cc.x, cc.y]] = true

	_parse_junctions(data.get("junctions", null), valid_chunk_keys)
	_parse_crossings(data.get("crossings", null), valid_chunk_keys)
	_parse_segments(data.get("segments", null), valid_chunk_keys)
	_validate_cross_references()

	_is_valid = _validation_errors.is_empty()
	return _build_result()


func is_valid() -> bool:
	return _is_valid


func get_validation_errors() -> Array[String]:
	return _validation_errors.duplicate()


func get_segment(segment_id: String) -> Dictionary:
	if _segments_by_id.has(segment_id):
		return _segments_by_id[segment_id] as Dictionary
	return {}


func has_segment(segment_id: String) -> bool:
	return _segments_by_id.has(segment_id)


func get_all_segment_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _segments_by_id.keys():
		out.append(str(k))
	return out


func get_segment_count() -> int:
	return _segments_by_id.size()


func get_junction(junction_id: String) -> Dictionary:
	if _junctions_by_id.has(junction_id):
		return _junctions_by_id[junction_id] as Dictionary
	return {}


func get_junction_count() -> int:
	return _junctions_by_id.size()


func get_crossing_count() -> int:
	return _crossings_by_id.size()


func get_crossing(crossing_id: String) -> Dictionary:
	if _crossings_by_id.has(crossing_id):
		return _crossings_by_id[crossing_id] as Dictionary
	return {}


func get_all_crossings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k: Variant in _crossings_by_id.keys():
		out.append(_crossings_by_id[k] as Dictionary)
	return out


func get_spawn_segment_ids() -> Array[String]:
	return _spawn_segment_ids.duplicate()


func get_despawn_segment_ids() -> Array[String]:
	return _despawn_segment_ids.duplicate()


func get_segment_waypoints(segment_id: String) -> Array[Vector3]:
	var seg: Dictionary = get_segment(segment_id)
	if seg.is_empty():
		return []
	return parse_waypoints(seg.get("waypoints", null))


func get_segment_length(segment_id: String) -> float:
	return compute_polyline_length(get_segment_waypoints(segment_id))


func is_vehicle_type_allowed(segment_id: String, vehicle_type: String) -> bool:
	var seg: Dictionary = get_segment(segment_id)
	if seg.is_empty():
		return false
	var raw_allowed: Variant = seg.get("allowed_types", [])
	if not (raw_allowed is Array):
		return false
	for item: Variant in (raw_allowed as Array):
		if str(item) == vehicle_type:
			return true
	return false


func get_next_segments_for_vehicle(segment_id: String, vehicle_type: String) -> Array[String]:
	var out: Array[String] = []
	var seg: Dictionary = get_segment(segment_id)
	if seg.is_empty():
		return out
	var raw_next: Variant = seg.get("next_segments", [])
	if not (raw_next is Array):
		return out
	for item: Variant in (raw_next as Array):
		var next_id: String = str(item)
		if has_segment(next_id) and is_vehicle_type_allowed(next_id, vehicle_type):
			out.append(next_id)
	return out


func is_route_chain_valid(segment_ids: Array[String], vehicle_type: String) -> bool:
	if segment_ids.is_empty():
		return false
	for i: int in range(segment_ids.size()):
		var cur_id: String = segment_ids[i]
		if not has_segment(cur_id) or not is_vehicle_type_allowed(cur_id, vehicle_type):
			return false
		if i > 0:
			var prev_next: Array[String] = get_next_segments_for_vehicle(segment_ids[i - 1], vehicle_type)
			if not prev_next.has(cur_id):
				return false
	return true


func _parse_junctions(raw_junctions: Variant, valid_chunk_keys: Dictionary) -> void:
	if not (raw_junctions is Array):
		_validation_errors.append("'junctions' must be an Array")
		return
	for raw_j: Variant in (raw_junctions as Array):
		if not (raw_j is Dictionary):
			_validation_errors.append("junction entry must be a Dictionary")
			continue
		var j: Dictionary = raw_j as Dictionary
		var jid: String = str(j.get("id", ""))
		if jid.is_empty():
			_validation_errors.append("junction missing non-empty 'id'")
			continue
		if _junctions_by_id.has(jid):
			_validation_errors.append("duplicate junction id '%s'" % jid)
			continue
		var ctype: String = str(j.get("control_type", ""))
		if not VALID_JUNCTION_TYPES.has(ctype):
			_validation_errors.append("junction '%s' has invalid control_type '%s'" % [jid, ctype])
		var raw_center: Variant = j.get("center", null)
		if not (raw_center is Array) or (raw_center as Array).size() != 3:
			_validation_errors.append("junction '%s' center must be a 3-element array" % jid)
		var raw_chunk: Variant = j.get("chunk", null)
		if not _is_valid_chunk_coord(raw_chunk, valid_chunk_keys):
			_validation_errors.append("junction '%s' references invalid chunk" % jid)
		var hx: Variant = j.get("half_size_x", 0.0)
		var hz: Variant = j.get("half_size_z", 0.0)
		if not _is_finite_num(hx) or float(hx) <= 0.0 or not _is_finite_num(hz) or float(hz) <= 0.0:
			_validation_errors.append("junction '%s' half sizes must be positive" % jid)
		_junctions_by_id[jid] = j.duplicate(true)


func _parse_crossings(raw_crossings: Variant, valid_chunk_keys: Dictionary) -> void:
	if raw_crossings == null:
		return
	if not (raw_crossings is Array):
		_validation_errors.append("'crossings' must be an Array")
		return
	for raw_c: Variant in (raw_crossings as Array):
		if not (raw_c is Dictionary):
			_validation_errors.append("crossing entry must be a Dictionary")
			continue
		var c: Dictionary = raw_c as Dictionary
		var cid: String = str(c.get("id", ""))
		if cid.is_empty():
			_validation_errors.append("crossing missing non-empty 'id'")
			continue
		if _crossings_by_id.has(cid):
			_validation_errors.append("duplicate crossing id '%s'" % cid)
			continue
		if not _is_valid_chunk_coord(c.get("chunk", null), valid_chunk_keys):
			_validation_errors.append("crossing '%s' references invalid chunk" % cid)
		_crossings_by_id[cid] = c.duplicate(true)


func _parse_segments(raw_segments: Variant, valid_chunk_keys: Dictionary) -> void:
	if not (raw_segments is Array) or (raw_segments as Array).is_empty():
		_validation_errors.append("'segments' must be a non-empty Array")
		return
	for raw_s: Variant in (raw_segments as Array):
		if not (raw_s is Dictionary):
			_validation_errors.append("segment entry must be a Dictionary")
			continue
		var seg: Dictionary = raw_s as Dictionary
		var sid: String = str(seg.get("id", ""))
		if sid.is_empty():
			_validation_errors.append("segment missing non-empty 'id'")
			continue
		if _segments_by_id.has(sid):
			_validation_errors.append("duplicate segment id '%s'" % sid)
			continue

		var direction: String = str(seg.get("direction", ""))
		if not VALID_DIRECTIONS.has(direction):
			_validation_errors.append("segment '%s' has invalid direction '%s'" % [sid, direction])

		var wps: Array[Vector3] = parse_waypoints(seg.get("waypoints", null))
		if wps.size() < 2:
			_validation_errors.append("segment '%s' requires at least 2 valid waypoints" % sid)
		else:
			var seg_len: float = compute_polyline_length(wps)
			if seg_len < MIN_SEGMENT_LENGTH_M:
				_validation_errors.append("segment '%s' has near-zero length (%.3f m)" % [sid, seg_len])
			if VALID_DIRECTIONS.has(direction):
				var travel: Vector3 = wps[wps.size() - 1] - wps[0]
				travel.y = 0.0
				var dir_vec: Vector3 = get_direction_vector(direction)
				if travel.length_squared() > 0.01 and travel.normalized().dot(dir_vec) < 0.5:
					_validation_errors.append("segment '%s' waypoint heading disagrees with direction '%s'" % [sid, direction])

		var road_w: Variant = seg.get("road_width_m", 0.0)
		var lane_count: Variant = seg.get("lane_count", 0)
		var lane_w: Variant = seg.get("lane_width_m", 0.0)
		var lane_off: Variant = seg.get("lane_offset_m", -1.0)
		var speed_lim: Variant = seg.get("speed_limit_mps", 0.0)

		if not _is_finite_num(road_w) or float(road_w) <= 0.0:
			_validation_errors.append("segment '%s' road_width_m must be positive" % sid)
		if not _is_whole_int(lane_count) or int(lane_count) < 1:
			_validation_errors.append("segment '%s' lane_count must be >= 1" % sid)
		if not _is_finite_num(lane_w) or float(lane_w) <= 0.0:
			_validation_errors.append("segment '%s' lane_width_m must be positive" % sid)
		if not _is_finite_num(lane_off) or float(lane_off) < 0.0:
			_validation_errors.append("segment '%s' lane_offset_m must be >= 0" % sid)
		if not _is_finite_num(speed_lim) or float(speed_lim) <= 0.0:
			_validation_errors.append("segment '%s' speed_limit_mps must be positive" % sid)

		if _is_finite_num(road_w) and _is_whole_int(lane_count) and _is_finite_num(lane_w) and _is_finite_num(lane_off):
			var half_road: float = float(road_w) * 0.5
			if float(lane_off) + float(lane_w) * 0.5 > half_road + 0.01:
				_validation_errors.append("segment '%s' lane extends outside road_width_m (%.2f)" % [sid, float(road_w)])

		var raw_allowed: Variant = seg.get("allowed_types", null)
		var allows_car: bool = false
		if not (raw_allowed is Array) or (raw_allowed as Array).is_empty():
			_validation_errors.append("segment '%s' allowed_types must be a non-empty Array" % sid)
		else:
			for vt_var: Variant in (raw_allowed as Array):
				var vt: String = str(vt_var)
				if not VALID_VEHICLE_TYPES.has(vt):
					_validation_errors.append("segment '%s' has unknown vehicle type '%s'" % [sid, vt])
				elif vt == "car":
					allows_car = true

		if allows_car and _is_whole_int(lane_count) and int(lane_count) >= 2 and _is_finite_num(road_w):
			if float(road_w) < MIN_TWO_WAY_CAR_ROAD_WIDTH_M:
				_validation_errors.append("segment '%s' allows two-way cars on narrow road_width_m %.2f" % [sid, float(road_w)])

		var raw_chunks: Variant = seg.get("chunks", null)
		if not (raw_chunks is Array) or (raw_chunks as Array).is_empty():
			_validation_errors.append("segment '%s' chunks must be a non-empty Array" % sid)
		else:
			for cc_var: Variant in (raw_chunks as Array):
				if not _is_valid_chunk_coord(cc_var, valid_chunk_keys):
					_validation_errors.append("segment '%s' references invalid chunk coord" % sid)

		var is_spawn: bool = bool(seg.get("is_spawn_port", false))
		var is_despawn: bool = bool(seg.get("is_despawn_port", false))
		if is_spawn:
			_spawn_segment_ids.append(sid)
		if is_despawn:
			_despawn_segment_ids.append(sid)

		_segments_by_id[sid] = seg.duplicate(true)


func _validate_cross_references() -> void:
	for sid_var: Variant in _segments_by_id.keys():
		var sid: String = str(sid_var)
		var seg: Dictionary = _segments_by_id[sid] as Dictionary

		var from_j: String = str(seg.get("from_junction", ""))
		var to_j: String = str(seg.get("to_junction", ""))
		if not from_j.is_empty() and not _junctions_by_id.has(from_j):
			_validation_errors.append("segment '%s' references missing from_junction '%s'" % [sid, from_j])
		if not to_j.is_empty() and not _junctions_by_id.has(to_j):
			_validation_errors.append("segment '%s' references missing to_junction '%s'" % [sid, to_j])

		var raw_next: Variant = seg.get("next_segments", [])
		if not (raw_next is Array):
			_validation_errors.append("segment '%s' next_segments must be an Array" % sid)
			continue
		var next_arr: Array = raw_next as Array
		for item: Variant in next_arr:
			var next_id: String = str(item)
			if next_id == sid:
				_validation_errors.append("segment '%s' connects directly to itself" % sid)
			elif not _segments_by_id.has(next_id):
				_validation_errors.append("segment '%s' next_segments references missing segment '%s'" % [sid, next_id])

		var is_despawn: bool = bool(seg.get("is_despawn_port", false))
		if next_arr.is_empty() and not is_despawn:
			_validation_errors.append("segment '%s' has no next_segments and is not marked is_despawn_port" % sid)

	for jid_var: Variant in _junctions_by_id.keys():
		var jid: String = str(jid_var)
		var j: Dictionary = _junctions_by_id[jid] as Dictionary
		for list_key: String in ["incoming_segments", "outgoing_segments"]:
			var raw_list: Variant = j.get(list_key, [])
			if not (raw_list is Array) or (raw_list as Array).is_empty():
				_validation_errors.append("junction '%s' %s must be a non-empty Array" % [jid, list_key])
				continue
			for item: Variant in (raw_list as Array):
				var ref_id: String = str(item)
				if not _segments_by_id.has(ref_id):
					_validation_errors.append("junction '%s' %s references missing segment '%s'" % [jid, list_key, ref_id])


func _build_result() -> Dictionary:
	return {
		"ok": _validation_errors.is_empty(),
		"errors": _validation_errors.duplicate(),
		"segment_count": _segments_by_id.size(),
		"junction_count": _junctions_by_id.size(),
		"crossing_count": _crossings_by_id.size(),
		"spawn_ports": _spawn_segment_ids.size(),
		"despawn_ports": _despawn_segment_ids.size(),
	}


static func _is_finite_num(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		return is_finite(float(v))
	return false


static func _is_whole_int(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		var f: float = float(v)
		return is_finite(f) and absf(f - roundf(f)) < 0.0001
	return false


static func _is_valid_chunk_coord(raw_coord: Variant, valid_chunk_keys: Dictionary) -> bool:
	if not (raw_coord is Array) or (raw_coord as Array).size() != 2:
		return false
	var arr: Array = raw_coord as Array
	if not _is_whole_int(arr[0]) or not _is_whole_int(arr[1]):
		return false
	if valid_chunk_keys.is_empty():
		return true
	return valid_chunk_keys.has("%d_%d" % [int(arr[0]), int(arr[1])])
