# test_phase7_stage5_intersections.gd — Focused Phase 7 Stage 5 checks (14 checks).
# Covers Bazaar signal cycle, RED/AMBER/GREEN transitions, stop-line behavior, amber clearing,
# Mohalla priority/stop-line yield, conflict reservation, deadlock prevention, and lane rules.
extends RefCounted

const _RoadNetPath: String = "res://data/locations/road_network.json"
const _ChunksPath: String = "res://data/locations/world_chunks.json"


static func run_all() -> Dictionary:
	var state: Dictionary = {"passed": 0, "failed": 0, "errors": []}
	var rn: RoadNetwork = _load_real_road_network()

	_test_01_registers_exact_two_junctions(state, rn)
	_test_02_signal_cycle_ew_green_amber_red(state, rn)
	_test_03_signal_direction_consistency(state, rn)
	_test_04_red_light_stops_approaching_vehicle(state, rn)
	_test_05_green_light_permits_and_reserves(state, rn)
	_test_06_amber_stops_far_vehicle(state, rn)
	_test_07_amber_clears_committed_vehicle(state, rn)
	_test_08_active_reservation_clears_even_on_red(state, rn)
	_test_09_conflicting_axes_blocked(state, rn)
	_test_10_mohalla_priority_axis_ns(state, rn)
	_test_11_mohalla_non_priority_stops_then_proceeds(state, rn)
	_test_12_deadlock_prevention_timeout_and_release(state, rn)
	_test_13_open_road_ignores_junction_stop(state, rn)
	_test_14_narrow_road_restrictions_preserved(state, rn)
	return state


static func _assert(state: Dictionary, cond: bool, label: String) -> void:
	if cond:
		state["passed"] = int(state["passed"]) + 1
	else:
		state["failed"] = int(state["failed"]) + 1
		(state["errors"] as Array).append("Phase7.5: " + label)


static func _load_json_dict(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}


static func _load_real_road_network() -> RoadNetwork:
	var chunks_dict: Dictionary = _load_json_dict(_ChunksPath)
	var chunk_coords: Array[Vector2i] = []
	var raw_chunks: Variant = chunks_dict.get("chunks", [])
	if raw_chunks is Array:
		for item: Variant in (raw_chunks as Array):
			if item is Dictionary:
				var coord_arr: Variant = (item as Dictionary).get("coord", [])
				if coord_arr is Array and (coord_arr as Array).size() == 2:
					chunk_coords.append(Vector2i(int((coord_arr as Array)[0]), int((coord_arr as Array)[1])))
	var rn: RoadNetwork = RoadNetwork.new()
	rn.load_and_validate(_load_json_dict(_RoadNetPath), chunk_coords)
	return rn


static func _make_ctrl(rn: RoadNetwork) -> JunctionController:
	var jc: JunctionController = JunctionController.new()
	jc.setup(rn)
	return jc


static func _test_01_registers_exact_two_junctions(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	var ids: Array[String] = jc.get_registered_junction_ids()
	_assert(state, ids.size() == 2 and ids.has("junc_bazaar_central") and ids.has("junc_mohalla_cross"), "01 registers exact two Stage 2 junctions")


static func _test_02_signal_cycle_ew_green_amber_red(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	var s_g: JunctionController.SignalColor = jc.get_signal_state("junc_bazaar_central", "ew")
	jc.step(jc.green_duration_sec + 0.1)
	var s_a: JunctionController.SignalColor = jc.get_signal_state("junc_bazaar_central", "ew")
	jc.step(jc.amber_duration_sec + 0.1)
	var s_r: JunctionController.SignalColor = jc.get_signal_state("junc_bazaar_central", "ew")
	jc.step(jc.all_red_duration_sec + 0.1)
	var ns_g: JunctionController.SignalColor = jc.get_signal_state("junc_bazaar_central", "ns")
	_assert(state, s_g == JunctionController.SignalColor.GREEN and s_a == JunctionController.SignalColor.AMBER and s_r == JunctionController.SignalColor.RED and ns_g == JunctionController.SignalColor.GREEN, "02 Bazaar signal cycles GREEN -> AMBER -> ALL_RED -> NS GREEN")


static func _test_03_signal_direction_consistency(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	var ew_ok: bool = JunctionController.axis_for_direction("eb") == "ew" and JunctionController.axis_for_direction("wb") == "ew"
	var ns_ok: bool = JunctionController.axis_for_direction("sb") == "ns" and JunctionController.axis_for_direction("nb") == "ns"
	var opposing_red: bool = jc.get_signal_state("junc_bazaar_central", "ew") == JunctionController.SignalColor.GREEN and jc.get_signal_state("junc_bazaar_central", "ns") == JunctionController.SignalColor.RED
	_assert(state, ew_ok and ns_ok and opposing_red, "03 opposite directions share axis phase and cross axis is RED")


static func _test_04_red_light_stops_approaching_vehicle(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	# At t=0 EW is GREEN, NS is RED
	var res: Dictionary = jc.evaluate_approach("v_ns", "seg_market_s_nb", "nb", 2.5, 4.0)
	_assert(state, str(res["action"]) == "STOP" and str(res["signal"]) == "RED", "04 red signal stops approaching vehicle at stop line")


static func _test_05_green_light_permits_and_reserves(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	var res: Dictionary = jc.evaluate_approach("v_ew", "seg_main_bazaar_w_eb", "eb", 2.0, 4.0)
	_assert(state, str(res["action"]) == "PROCEED" and jc.is_vehicle_inside_junction("v_ew") and jc.get_reservation_count() == 1, "05 green signal permits entry and records reservation")


static func _test_06_amber_stops_far_vehicle(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	jc.step(jc.green_duration_sec + 0.1) # EW AMBER
	var res: Dictionary = jc.evaluate_approach("v_ew_far", "seg_main_bazaar_w_eb", "eb", 4.0, 4.0)
	_assert(state, str(res["action"]) == "STOP" and str(res["signal"]) == "AMBER", "06 amber signal stops vehicle still outside commitment zone")


static func _test_07_amber_clears_committed_vehicle(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	jc.step(jc.green_duration_sec + 0.1) # EW AMBER
	var res: Dictionary = jc.evaluate_approach("v_ew_close", "seg_main_bazaar_w_eb", "eb", 0.8, 4.5)
	_assert(state, str(res["action"]) == "PROCEED" and str(res["reason"]) == "amber_clear", "07 amber lets committed fast vehicle clear safely")


static func _test_08_active_reservation_clears_even_on_red(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	jc.evaluate_approach("v_hold", "seg_main_bazaar_w_eb", "eb", 2.0, 4.0)
	jc.step(jc.green_duration_sec + jc.amber_duration_sec + jc.all_red_duration_sec + 0.5) # EW now RED
	var res: Dictionary = jc.evaluate_approach("v_hold", "seg_main_bazaar_w_eb", "eb", 0.1, 4.0)
	_assert(state, str(res["action"]) == "PROCEED" and str(res["reason"]) == "clearing_intersection", "08 vehicle holding reservation keeps clearing after phase turns RED")


static func _test_09_conflicting_axes_blocked(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	jc.evaluate_approach("v_ew", "seg_main_bazaar_w_eb", "eb", 2.0, 4.0)
	# Switch to NS green while v_ew still occupies box
	jc.step(jc.green_duration_sec + jc.amber_duration_sec + jc.all_red_duration_sec + 0.2)
	var ns_res: Dictionary = jc.evaluate_approach("v_ns", "seg_market_s_nb", "nb", 2.0, 3.0)
	_assert(state, str(ns_res["action"]) == "WAIT" and str(ns_res["reason"]) == "conflict_clearing", "09 conflicting axis waits until active reservation clears")


static func _test_10_mohalla_priority_axis_ns(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	var ns_res: Dictionary = jc.evaluate_approach("v_m_ns", "seg_mohalla_n_sb", "sb", 2.5, 4.0)
	_assert(state, str(ns_res["action"]) == "PROCEED" and str(ns_res["reason"]) == "priority_granted", "10 Mohalla NS priority axis proceeds when clear")


static func _test_11_mohalla_non_priority_stops_then_proceeds(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	var r1: Dictionary = jc.evaluate_approach("v_m_ew", "seg_mohalla_w_eb", "eb", 2.0, 3.0)
	jc.step(1.0)
	var r2: Dictionary = jc.evaluate_approach("v_m_ew", "seg_mohalla_w_eb", "eb", 2.0, 0.0)
	_assert(state, str(r1["action"]) == "STOP" and str(r2["action"]) == "PROCEED", "11 Mohalla EW vehicle stops briefly at stop line then proceeds")


static func _test_12_deadlock_prevention_timeout_and_release(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	jc.evaluate_approach("v_stale", "seg_main_bazaar_w_eb", "eb", 2.0, 4.0)
	jc.step(JunctionController.RESERVATION_TIMEOUT_SEC + 0.5)
	_assert(state, not jc.is_vehicle_inside_junction("v_stale") and jc.get_reservation_count() == 0, "12 stale reservation auto-expires to prevent permanent deadlock")


static func _test_13_open_road_ignores_junction_stop(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = _make_ctrl(rn)
	var res: Dictionary = jc.evaluate_approach("v_open", "seg_main_school_eb", "eb", 1.0, 6.0)
	_assert(state, str(res["action"]) == "PROCEED" and str(res["reason"]) == "open_road", "13 open road segments without to_junction always proceed")


static func _test_14_narrow_road_restrictions_preserved(state: Dictionary, rn: RoadNetwork) -> void:
	var car_next: Array[String] = rn.get_next_segments_for_vehicle("seg_main_bazaar_w_eb", "car")
	var ok: bool = not car_next.is_empty()
	for sid: String in car_next:
		if not rn.is_vehicle_type_allowed(sid, "car"):
			ok = false
	_assert(state, ok and not car_next.has("seg_market_n_nb"), "14 junction outgoing lane routing never sends cars into motorcycle-only lanes")
