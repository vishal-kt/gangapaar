# JunctionController — Pure zero-autoload controller for Bazaar signalized & Mohalla priority intersections.
# Uses ONLY junctions defined in RoadNetwork (junc_bazaar_central, junc_mohalla_cross).
# Zero per-frame raycasts; deterministic anti-deadlock reservations.
class_name JunctionController
extends RefCounted

enum SignalColor {
	RED,
	AMBER,
	GREEN,
}

const DEFAULT_GREEN_SEC: float = 10.0
const DEFAULT_AMBER_SEC: float = 2.5
const DEFAULT_ALL_RED_SEC: float = 1.5
const STOP_LINE_APPROACH_M: float = 5.5
const PRIORITY_MAX_WAIT_SEC: float = 4.5
const RESERVATION_TIMEOUT_SEC: float = 16.0

var green_duration_sec: float = DEFAULT_GREEN_SEC
var amber_duration_sec: float = DEFAULT_AMBER_SEC
var all_red_duration_sec: float = DEFAULT_ALL_RED_SEC

var _road_net: RoadNetwork = null
var _junctions: Dictionary = {} # junc_id -> Dictionary metadata
var _signal_timers: Dictionary = {} # junc_id -> float elapsed in cycle
var _reservations: Dictionary = {} # vehicle_id -> { junction_id, axis, entered_at }
var _wait_times: Dictionary = {} # vehicle_id -> float seconds waiting
var _wait_queue: Dictionary = {} # junc_id -> Array[String] vehicle_ids
var _sim_time_sec: float = 0.0


static func axis_for_direction(direction: String) -> String:
	if direction == "eb" or direction == "wb":
		return "ew"
	if direction == "sb" or direction == "nb":
		return "ns"
	return ""


static func signal_color_name(color: SignalColor) -> String:
	match color:
		SignalColor.GREEN:
			return "GREEN"
		SignalColor.AMBER:
			return "AMBER"
		_:
			return "RED"


func setup(road_net: RoadNetwork) -> void:
	_road_net = road_net
	_junctions.clear()
	_signal_timers.clear()
	_reservations.clear()
	_wait_times.clear()
	_wait_queue.clear()
	_sim_time_sec = 0.0
	if _road_net == null:
		return
	for junc_id: String in ["junc_bazaar_central", "junc_mohalla_cross"]:
		var junc: Dictionary = _road_net.get_junction(junc_id)
		if junc.is_empty():
			continue
		_junctions[junc_id] = junc
		_signal_timers[junc_id] = 0.0
		var empty_q: Array[String] = []
		_wait_queue[junc_id] = empty_q


func get_registered_junction_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _junctions.keys():
		out.append(str(k))
	return out


func get_reservation_count() -> int:
	return _reservations.size()


func step(delta: float) -> void:
	if delta <= 0.0 or not TrafficVehicleMath.is_finite_float(delta):
		return
	_sim_time_sec += delta
	var cycle_len: float = _get_cycle_length_sec()
	for jid_var: Variant in _junctions.keys():
		var jid: String = str(jid_var)
		var junc: Dictionary = _junctions[jid] as Dictionary
		if str(junc.get("control_type", "")) == "signal" and cycle_len > 0.0:
			var t: float = fmod(float(_signal_timers[jid]) + delta, cycle_len)
			_signal_timers[jid] = t

	# Anti-deadlock cleanup for stale reservations
	var stale: Array[String] = []
	for vid_var: Variant in _reservations.keys():
		var entry: Dictionary = _reservations[vid_var] as Dictionary
		if (_sim_time_sec - float(entry.get("entered_at", _sim_time_sec))) > RESERVATION_TIMEOUT_SEC:
			stale.append(str(vid_var))
	for vid: String in stale:
		release_vehicle(vid)

	for vid_var: Variant in _wait_times.keys():
		_wait_times[vid_var] = float(_wait_times[vid_var]) + delta


func get_signal_state(junction_id: String, axis: String) -> SignalColor:
	if not _junctions.has(junction_id):
		return SignalColor.GREEN
	var junc: Dictionary = _junctions[junction_id] as Dictionary
	if str(junc.get("control_type", "")) != "signal":
		return SignalColor.GREEN
	if axis != "ew" and axis != "ns":
		return SignalColor.RED

	var phase_len: float = green_duration_sec + amber_duration_sec + all_red_duration_sec
	var t: float = float(_signal_timers.get(junction_id, 0.0))
	var active_axis: String = "ew" if t < phase_len else "ns"
	var local_t: float = t if t < phase_len else t - phase_len

	if axis != active_axis:
		return SignalColor.RED
	if local_t < green_duration_sec:
		return SignalColor.GREEN
	if local_t < green_duration_sec + amber_duration_sec:
		return SignalColor.AMBER
	return SignalColor.RED


func evaluate_approach(
	vehicle_id: String,
	segment_id: String,
	direction: String,
	distance_to_stop_line_m: float,
	current_speed_mps: float
) -> Dictionary:
	if _road_net == null or not _road_net.has_segment(segment_id):
		return {"action": "PROCEED", "junction_id": "", "signal": "GREEN", "reason": "no_segment"}

	# Already holding a reservation inside a junction -> clear safely regardless of signal change!
	if _reservations.has(vehicle_id):
		var held: Dictionary = _reservations[vehicle_id] as Dictionary
		var held_jid: String = str(held.get("junction_id", ""))
		return {
			"action": "PROCEED",
			"junction_id": held_jid,
			"signal": signal_color_name(get_signal_state(held_jid, str(held.get("axis", "")))),
			"reason": "clearing_intersection",
		}

	var seg: Dictionary = _road_net.get_segment(segment_id)
	var jid: String = str(seg.get("to_junction", ""))
	if jid.is_empty() or not _junctions.has(jid):
		return {"action": "PROCEED", "junction_id": "", "signal": "GREEN", "reason": "open_road"}

	var axis: String = axis_for_direction(direction)
	var junc: Dictionary = _junctions[jid] as Dictionary
	var control_type: String = str(junc.get("control_type", "priority"))

	if distance_to_stop_line_m > STOP_LINE_APPROACH_M:
		return {
			"action": "PROCEED",
			"junction_id": jid,
			"signal": signal_color_name(get_signal_state(jid, axis)),
			"reason": "far_from_stop_line",
		}

	if control_type == "signal":
		var sig: SignalColor = get_signal_state(jid, axis)
		if sig == SignalColor.GREEN:
			if _can_reserve(jid, axis, vehicle_id):
				_reserve(jid, axis, vehicle_id)
				return {"action": "PROCEED", "junction_id": jid, "signal": "GREEN", "reason": "signal_green"}
			return {"action": "WAIT", "junction_id": jid, "signal": "GREEN", "reason": "conflict_clearing"}
		if sig == SignalColor.AMBER and distance_to_stop_line_m < 1.2 and current_speed_mps > 2.5:
			# Already committed across stop line on amber -> clear safely
			_reserve(jid, axis, vehicle_id)
			return {"action": "PROCEED", "junction_id": jid, "signal": "AMBER", "reason": "amber_clear"}
		_mark_waiting(jid, vehicle_id)
		return {
			"action": "STOP",
			"junction_id": jid,
			"signal": signal_color_name(sig),
			"reason": "signal_" + signal_color_name(sig).to_lower(),
		}

	# Priority / stop-controlled intersection (junc_mohalla_cross)
	var priority_axis: String = str(junc.get("priority_axis", "ns"))
	var waited_sec: float = float(_wait_times.get(vehicle_id, 0.0))
	var has_conflict: bool = _has_conflicting_reservation(jid, axis, vehicle_id)
	if has_conflict:
		_mark_waiting(jid, vehicle_id)
		return {"action": "WAIT", "junction_id": jid, "signal": "RED", "reason": "conflict_active"}

	# Non-priority axis yields briefly unless deadlock timeout promotes it
	if axis != priority_axis and waited_sec < 0.8:
		_mark_waiting(jid, vehicle_id)
		return {"action": "STOP", "junction_id": jid, "signal": "AMBER", "reason": "stop_line_yield"}

	if waited_sec >= PRIORITY_MAX_WAIT_SEC or _is_first_in_queue(jid, vehicle_id) or axis == priority_axis:
		_reserve(jid, axis, vehicle_id)
		return {"action": "PROCEED", "junction_id": jid, "signal": "GREEN", "reason": "priority_granted"}

	_mark_waiting(jid, vehicle_id)
	return {"action": "WAIT", "junction_id": jid, "signal": "AMBER", "reason": "fifo_wait"}


func is_axis_clear_of_vehicles(junction_id: String, axis: String) -> bool:
	for entry_var: Variant in _reservations.values():
		var entry: Dictionary = entry_var as Dictionary
		if str(entry.get("junction_id", "")) == junction_id and str(entry.get("axis", "")) != axis:
			return false
	return true


func is_vehicle_inside_junction(vehicle_id: String) -> bool:
	return _reservations.has(vehicle_id)


func release_vehicle(vehicle_id: String) -> void:
	_reservations.erase(vehicle_id)
	_wait_times.erase(vehicle_id)
	for jid_var: Variant in _wait_queue.keys():
		var q: Array = _wait_queue[jid_var] as Array
		q.erase(vehicle_id)


func _get_cycle_length_sec() -> float:
	return 2.0 * (green_duration_sec + amber_duration_sec + all_red_duration_sec)


func _has_conflicting_reservation(junction_id: String, axis: String, vehicle_id: String) -> bool:
	for vid_var: Variant in _reservations.keys():
		if str(vid_var) == vehicle_id:
			continue
		var entry: Dictionary = _reservations[vid_var] as Dictionary
		if str(entry.get("junction_id", "")) == junction_id and str(entry.get("axis", "")) != axis:
			return true
	return false


func _can_reserve(junction_id: String, axis: String, vehicle_id: String) -> bool:
	return not _has_conflicting_reservation(junction_id, axis, vehicle_id)


func _reserve(junction_id: String, axis: String, vehicle_id: String) -> void:
	_wait_times.erase(vehicle_id)
	if _wait_queue.has(junction_id):
		(_wait_queue[junction_id] as Array).erase(vehicle_id)
	_reservations[vehicle_id] = {
		"junction_id": junction_id,
		"axis": axis,
		"entered_at": _sim_time_sec,
	}


func _mark_waiting(junction_id: String, vehicle_id: String) -> void:
	if not _wait_times.has(vehicle_id):
		_wait_times[vehicle_id] = 0.0
	if _wait_queue.has(junction_id):
		var q: Array = _wait_queue[junction_id] as Array
		if not q.has(vehicle_id):
			q.append(vehicle_id)


func _is_first_in_queue(junction_id: String, vehicle_id: String) -> bool:
	if not _wait_queue.has(junction_id):
		return true
	var q: Array = _wait_queue[junction_id] as Array
	return q.is_empty() or str(q[0]) == vehicle_id
