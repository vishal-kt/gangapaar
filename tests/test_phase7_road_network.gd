# test_phase7_road_network.gd — Focused headless tests for Phase 7 Stage 2 RoadNetwork foundation.
# Zero autoload dependencies so it runs cleanly under: godot --headless -s res://tests/run_tests.gd
class_name TestPhase7RoadNetwork
extends RefCounted

const _JsonLoader := preload("res://scripts/utils/json_loader.gd")
const _RoadNetwork := preload("res://scripts/traffic/road_network.gd")

const ROAD_NET_PATH: String = "res://data/locations/road_network.json"
const VALID_CHUNKS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0),  Vector2i(0, 0),  Vector2i(1, 0),
	Vector2i(-1, 1),  Vector2i(0, 1),  Vector2i(1, 1),
]


static func run_all() -> Dictionary:
	var passed: int = 0
	var failed: int = 0
	var messages: Array[String] = []

	var cases: Array[Callable] = [
		_test_01_road_json_parses_and_validates,
		_test_02_left_hand_lane_offsets_all_four_directions,
		_test_03_junctions_and_crossings_present,
		_test_04_actual_road_widths_and_narrow_restrictions,
		_test_05_car_routes_have_no_dead_ends,
		_test_06_motorcycle_can_traverse_all_26_segments,
		_test_07_rejects_invalid_direction,
		_test_08_rejects_duplicate_segment_id,
		_test_09_rejects_missing_junction_reference,
		_test_10_rejects_invalid_chunk_reference,
		_test_11_rejects_zero_length_segment,
		_test_12_rejects_lane_extending_outside_road_width,
		_test_13_rejects_two_way_cars_on_narrow_road,
		_test_14_rejects_invalid_route_chain_and_self_loop,
	]

	for case_fn: Callable in cases:
		var err_msg: String = str(case_fn.call())
		if err_msg.is_empty():
			passed += 1
		else:
			failed += 1
			messages.append(err_msg)

	return {
		"passed": passed,
		"failed": failed,
		"errors": messages,
	}


static func _load_real_network() -> _RoadNetwork:
	var net: _RoadNetwork = _RoadNetwork.new()
	var doc: Dictionary = _JsonLoader.load_dictionary(ROAD_NET_PATH)
	net.load_and_validate(doc, VALID_CHUNKS)
	return net


static func _make_minimal_valid_doc() -> Dictionary:
	return {
		"schema_version": 1,
		"driving_side": "left",
		"chunk_size_meters": 96.0,
		"junctions": [
			{
				"id": "j_test",
				"control_type": "priority",
				"chunk": [0, 0],
				"center": [0.0, 0.08, 0.0],
				"half_size_x": 4.0,
				"half_size_z": 4.0,
				"incoming_segments": ["s_a"],
				"outgoing_segments": ["s_b"],
			}
		],
		"crossings": [],
		"segments": [
			{
				"id": "s_a",
				"direction": "eb",
				"road_width_m": 8.0,
				"lane_count": 2,
				"lane_width_m": 3.6,
				"lane_offset_m": 1.9,
				"speed_limit_mps": 7.0,
				"allowed_types": ["motorcycle", "car"],
				"chunks": [[0, 0]],
				"from_junction": "",
				"to_junction": "j_test",
				"is_spawn_port": true,
				"is_despawn_port": false,
				"waypoints": [[-40.0, 0.08, -1.9], [-4.5, 0.08, -1.9]],
				"next_segments": ["s_b"],
			},
			{
				"id": "s_b",
				"direction": "eb",
				"road_width_m": 8.0,
				"lane_count": 2,
				"lane_width_m": 3.6,
				"lane_offset_m": 1.9,
				"speed_limit_mps": 7.0,
				"allowed_types": ["motorcycle", "car"],
				"chunks": [[0, 0]],
				"from_junction": "j_test",
				"to_junction": "",
				"is_spawn_port": false,
				"is_despawn_port": true,
				"waypoints": [[4.5, 0.08, -1.9], [40.0, 0.08, -1.9]],
				"next_segments": [],
			},
		],
	}


static func _test_01_road_json_parses_and_validates() -> String:
	var doc: Dictionary = _JsonLoader.load_dictionary(ROAD_NET_PATH)
	if doc.is_empty():
		return "7.2-01 road_network.json missing or invalid JSON"
	var net: _RoadNetwork = _RoadNetwork.new()
	var res: Dictionary = net.load_and_validate(doc, VALID_CHUNKS)
	if not bool(res["ok"]) or not net.is_valid():
		return "7.2-01 road_network.json failed validation: %s" % str(res["errors"])
	if net.get_segment_count() != 26:
		return "7.2-01 expected 26 directed road segments, got %d" % net.get_segment_count()
	if net.get_spawn_segment_ids().size() != 6 or net.get_despawn_segment_ids().size() != 6:
		return "7.2-01 expected 6 spawn ports and 6 despawn ports"
	return ""


static func _test_02_left_hand_lane_offsets_all_four_directions() -> String:
	var eb: Vector2 = _RoadNetwork.compute_left_hand_lane_offset("eb", 1.9)
	var wb: Vector2 = _RoadNetwork.compute_left_hand_lane_offset("wb", 1.9)
	var sb: Vector2 = _RoadNetwork.compute_left_hand_lane_offset("sb", 1.45)
	var nb: Vector2 = _RoadNetwork.compute_left_hand_lane_offset("nb", 1.45)
	if not is_equal_approx(eb.y, -1.9) or not is_zero_approx(eb.x):
		return "7.2-02 eb must offset to negative Z"
	if not is_equal_approx(wb.y, 1.9) or not is_zero_approx(wb.x):
		return "7.2-02 wb must offset to positive Z"
	if not is_equal_approx(sb.x, 1.45) or not is_zero_approx(sb.y):
		return "7.2-02 sb must offset to positive X"
	if not is_equal_approx(nb.x, -1.45) or not is_zero_approx(nb.y):
		return "7.2-02 nb must offset to negative X"
	return ""


static func _test_03_junctions_and_crossings_present() -> String:
	var net: _RoadNetwork = _load_real_network()
	var bazaar: Dictionary = net.get_junction("junc_bazaar_central")
	var mohalla: Dictionary = net.get_junction("junc_mohalla_cross")
	if bazaar.is_empty() or str(bazaar.get("control_type", "")) != "signal":
		return "7.2-03 missing or mistyped junc_bazaar_central"
	if mohalla.is_empty() or str(mohalla.get("control_type", "")) != "priority":
		return "7.2-03 missing or mistyped junc_mohalla_cross"
	if net.get_crossing_count() != 4:
		return "7.2-03 expected 4 crossing metadata entries"
	return ""


static func _test_04_actual_road_widths_and_narrow_restrictions() -> String:
	var net: _RoadNetwork = _load_real_network()
	if not is_equal_approx(float(net.get_segment("seg_main_bazaar_w_eb")["road_width_m"]), 8.0):
		return "7.2-04 MainRoadEW must be 8.0 m wide"
	if not is_equal_approx(float(net.get_segment("seg_market_s_sb")["road_width_m"]), 6.0):
		return "7.2-04 MarketLaneNS must be 6.0 m wide"
	for narrow_id: String in ["seg_dirt_n_sb", "seg_mohalla_w_eb", "seg_lane_sw_eb", "seg_field_se_eb"]:
		var seg: Dictionary = net.get_segment(narrow_id)
		if not is_equal_approx(float(seg["road_width_m"]), 5.0):
			return "7.2-04 %s must be 5.0 m wide" % narrow_id
		if net.is_vehicle_type_allowed(narrow_id, "car"):
			return "7.2-04 narrow 5 m road '%s' must not allow two-way cars" % narrow_id
		if not net.is_vehicle_type_allowed(narrow_id, "motorcycle"):
			return "7.2-04 narrow 5 m road '%s' must allow motorcycles" % narrow_id
	return ""


static func _test_05_car_routes_have_no_dead_ends() -> String:
	var net: _RoadNetwork = _load_real_network()
	for sid: String in net.get_all_segment_ids():
		if not net.is_vehicle_type_allowed(sid, "car"):
			continue
		var seg: Dictionary = net.get_segment(sid)
		if bool(seg.get("is_despawn_port", false)):
			continue
		var next_for_car: Array[String] = net.get_next_segments_for_vehicle(sid, "car")
		if next_for_car.is_empty():
			return "7.2-05 car-allowed non-despawn segment '%s' has no car continuation" % sid
	return ""


static func _test_06_motorcycle_can_traverse_all_26_segments() -> String:
	var net: _RoadNetwork = _load_real_network()
	for sid: String in net.get_all_segment_ids():
		if not net.is_vehicle_type_allowed(sid, "motorcycle"):
			return "7.2-06 motorcycle should be allowed on '%s'" % sid
		if net.get_segment_length(sid) < 10.0:
			return "7.2-06 unexpected short segment '%s'" % sid
	return ""


static func _test_07_rejects_invalid_direction() -> String:
	var doc: Dictionary = _make_minimal_valid_doc()
	((doc["segments"] as Array)[0] as Dictionary)["direction"] = "diag"
	var net: _RoadNetwork = _RoadNetwork.new()
	if bool(net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-07 validator must reject invalid direction"
	return ""


static func _test_08_rejects_duplicate_segment_id() -> String:
	var doc: Dictionary = _make_minimal_valid_doc()
	((doc["segments"] as Array)[1] as Dictionary)["id"] = "s_a"
	var net: _RoadNetwork = _RoadNetwork.new()
	if bool(net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-08 validator must reject duplicate segment IDs"
	return ""


static func _test_09_rejects_missing_junction_reference() -> String:
	var doc: Dictionary = _make_minimal_valid_doc()
	((doc["segments"] as Array)[0] as Dictionary)["to_junction"] = "j_missing"
	var net: _RoadNetwork = _RoadNetwork.new()
	if bool(net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-09 validator must reject missing junction reference"
	return ""


static func _test_10_rejects_invalid_chunk_reference() -> String:
	var doc: Dictionary = _make_minimal_valid_doc()
	((doc["segments"] as Array)[0] as Dictionary)["chunks"] = [[99, 99]]
	var net: _RoadNetwork = _RoadNetwork.new()
	if bool(net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-10 validator must reject chunk outside manifest"
	return ""


static func _test_11_rejects_zero_length_segment() -> String:
	var doc: Dictionary = _make_minimal_valid_doc()
	((doc["segments"] as Array)[0] as Dictionary)["waypoints"] = [[-5.0, 0.08, -1.9], [-5.0, 0.08, -1.9]]
	var net: _RoadNetwork = _RoadNetwork.new()
	if bool(net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-11 validator must reject zero-length segment"
	return ""


static func _test_12_rejects_lane_extending_outside_road_width() -> String:
	var doc: Dictionary = _make_minimal_valid_doc()
	var s0: Dictionary = (doc["segments"] as Array)[0] as Dictionary
	s0["lane_offset_m"] = 3.2
	s0["lane_width_m"] = 3.6
	var net: _RoadNetwork = _RoadNetwork.new()
	if bool(net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-12 validator must reject lane extending past road edge"
	return ""


static func _test_13_rejects_two_way_cars_on_narrow_road() -> String:
	var doc: Dictionary = _make_minimal_valid_doc()
	var s0: Dictionary = (doc["segments"] as Array)[0] as Dictionary
	s0["road_width_m"] = 5.0
	s0["lane_width_m"] = 2.2
	s0["lane_offset_m"] = 1.15
	var net: _RoadNetwork = _RoadNetwork.new()
	if bool(net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-13 validator must reject two-way cars on 5 m road"
	return ""


static func _test_14_rejects_invalid_route_chain_and_self_loop() -> String:
	var net: _RoadNetwork = _load_real_network()
	var bad_chain: Array[String] = ["seg_main_school_eb", "seg_field_se_eb"]
	if net.is_route_chain_valid(bad_chain, "motorcycle"):
		return "7.2-14 disconnected route chain must be rejected"
	var bad_car_chain: Array[String] = ["seg_main_bazaar_w_eb", "seg_market_n_nb"]
	if net.is_route_chain_valid(bad_car_chain, "car"):
		return "7.2-14 car route entering motorcycle-only segment must be rejected"
	var good_chain: Array[String] = ["seg_main_school_eb", "seg_main_bazaar_w_eb", "seg_market_s_sb", "seg_mohalla_n_sb"]
	if not net.is_route_chain_valid(good_chain, "car"):
		return "7.2-14 valid car route chain was rejected"

	var doc: Dictionary = _make_minimal_valid_doc()
	((doc["segments"] as Array)[0] as Dictionary)["next_segments"] = ["s_a"]
	var loop_net: _RoadNetwork = _RoadNetwork.new()
	if bool(loop_net.load_and_validate(doc, VALID_CHUNKS)["ok"]):
		return "7.2-14 validator must reject direct self-loop segment connection"
	return ""
