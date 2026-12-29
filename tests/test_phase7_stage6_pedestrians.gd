# test_phase7_stage6_pedestrians.gd — Focused Phase 7 Stage 6 checks (12 checks).
# Covers 4 Stage 2 crossings, approach/wait/cross/resume states, traffic detection,
# invalid crossing metadata, deadlock timeout, NPC pool reset, chunk unload, and Raju patrol safety.
extends RefCounted

const _RoadNetPath: String = "res://data/locations/road_network.json"
const _ChunksPath: String = "res://data/locations/world_chunks.json"
const _NpcsPath: String = "res://data/npc_profiles/npcs.json"


static func run_all() -> Dictionary:
	var state: Dictionary = {"passed": 0, "failed": 0, "errors": []}
	var rn: RoadNetwork = _load_real_road_network()

	_test_01_loads_four_valid_crossings(state, rn)
	_test_02_invalid_crossing_metadata_rejected(state)
	_test_03_approaching_crossing_with_moving_traffic(state, rn)
	_test_04_waiting_when_vehicle_near_and_approaching(state, rn)
	_test_05_safe_crossing_when_no_traffic(state, rn)
	_test_06_vehicle_already_past_crossing_is_safe(state, rn)
	_test_07_crossing_completion_resumes_walk(state, rn)
	_test_08_deadlock_prevention_max_wait(state, rn)
	_test_09_npc_pool_reset_clears_crossing_state(state)
	_test_10_chunk_unload_safety_during_crossing(state)
	_test_11_stationary_vehicle_does_not_block_crossing(state, rn)
	_test_12_raju_patrol_and_shopkeepers_intact(state)
	return state


static func _assert(state: Dictionary, cond: bool, label: String) -> void:
	if cond:
		state["passed"] = int(state["passed"]) + 1
	else:
		state["failed"] = int(state["failed"]) + 1
		(state["errors"] as Array).append("Phase7.6: " + label)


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


static func _make_advisor(rn: RoadNetwork) -> PedestrianCrossingAdvisor:
	var adv: PedestrianCrossingAdvisor = PedestrianCrossingAdvisor.new()
	adv.setup(rn)
	return adv


static func _test_01_loads_four_valid_crossings(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	_assert(state, adv.get_crossing_count() == 4, "01 loads all 4 Stage 2 crossing metadata entries")


static func _test_02_invalid_crossing_metadata_rejected(state: Dictionary) -> void:
	var bad_empty: bool = not PedestrianCrossingAdvisor.is_crossing_entry_valid({})
	var bad_axis: bool = not PedestrianCrossingAdvisor.is_crossing_entry_valid({"id": "c", "axis": "diag", "center": [0, 0, 0], "width_m": 6.0})
	var bad_width: bool = not PedestrianCrossingAdvisor.is_crossing_entry_valid({"id": "c", "axis": "ns", "center": [0, 0, 0], "width_m": 0.0})
	var bad_center: bool = not PedestrianCrossingAdvisor.is_crossing_entry_valid({"id": "c", "axis": "ns", "center": [NAN, 0, 0], "width_m": 6.0})
	_assert(state, bad_empty and bad_axis and bad_width and bad_center, "02 malformed crossing metadata safely rejected")


static func _test_03_approaching_crossing_with_moving_traffic(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	# cross_bazaar_west is at (-6.5, 0.08, 0.0)
	var vehs: Array[Dictionary] = [{"position": [-12.0, 0.0, -1.9], "current_speed_mps": 5.0, "direction": "eb"}]
	var res: Dictionary = adv.evaluate_pedestrian_crossing_state(PedestrianCrossingAdvisor.CrossingState.WALKING, Vector3(-6.5, 0.0, 4.2), vehs, 0.0)
	_assert(state, int(res["state"]) == PedestrianCrossingAdvisor.CrossingState.APPROACHING_CROSSING and not bool(res["should_pause"]), "03 approaching crossing transitions to APPROACHING_CROSSING")


static func _test_04_waiting_when_vehicle_near_and_approaching(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	var vehs: Array[Dictionary] = [{"position": [-11.5, 0.0, -1.9], "current_speed_mps": 5.5, "direction": "eb"}]
	var res: Dictionary = adv.evaluate_pedestrian_crossing_state(PedestrianCrossingAdvisor.CrossingState.APPROACHING_CROSSING, Vector3(-6.5, 0.0, 1.5), vehs, 0.5)
	_assert(state, int(res["state"]) == PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC and bool(res["should_pause"]), "04 pedestrian waits when moving vehicle approaches crossing")


static func _test_05_safe_crossing_when_no_traffic(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	var empty_vehs: Array[Dictionary] = []
	var res: Dictionary = adv.evaluate_pedestrian_crossing_state(PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC, Vector3(-6.5, 0.0, 1.5), empty_vehs, 0.5)
	_assert(state, int(res["state"]) == PedestrianCrossingAdvisor.CrossingState.CROSSING and not bool(res["should_pause"]), "05 pedestrian crosses safely when road is clear")


static func _test_06_vehicle_already_past_crossing_is_safe(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	# Eastbound vehicle already at x=-1.0 has passed cross_bazaar_west (-6.5)
	var vehs: Array[Dictionary] = [{"position": [-1.0, 0.0, -1.9], "current_speed_mps": 6.0, "direction": "eb"}]
	var res: Dictionary = adv.evaluate_pedestrian_crossing_state(PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC, Vector3(-6.5, 0.0, 1.2), vehs, 0.2)
	_assert(state, int(res["state"]) == PedestrianCrossingAdvisor.CrossingState.CROSSING, "06 vehicle already past crossing does not stall pedestrian")


static func _test_07_crossing_completion_resumes_walk(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	var empty_vehs: Array[Dictionary] = []
	var res: Dictionary = adv.evaluate_pedestrian_crossing_state(PedestrianCrossingAdvisor.CrossingState.CROSSING, Vector3(-6.5, 0.0, 4.5), empty_vehs, 0.0)
	_assert(state, int(res["state"]) == PedestrianCrossingAdvisor.CrossingState.RESUMING_WALK and bool(res["reset_wait"]), "07 leaving crossing transitions to RESUMING_WALK and resets wait timer")


static func _test_08_deadlock_prevention_max_wait(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	var vehs: Array[Dictionary] = [{"position": [-11.5, 0.0, -1.9], "current_speed_mps": 5.0, "direction": "eb"}]
	var res: Dictionary = adv.evaluate_pedestrian_crossing_state(PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC, Vector3(-6.5, 0.0, 1.5), vehs, PedestrianCrossingAdvisor.MAX_WAIT_DEADLOCK_SEC + 0.2)
	_assert(state, int(res["state"]) == PedestrianCrossingAdvisor.CrossingState.CROSSING, "08 max wait timeout prevents permanent pedestrian deadlock")


static func _test_09_npc_pool_reset_clears_crossing_state(state: Dictionary) -> void:
	var npc: NpcController = NpcController.new()
	npc.crossing_state = PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC
	npc.active_crossing_id = "cross_bazaar_west"
	npc.deactivate_to_pool()
	var ok: bool = npc.crossing_state == PedestrianCrossingAdvisor.CrossingState.WALKING and npc.active_crossing_id.is_empty()
	npc.free()
	_assert(state, ok, "09 NPC pool deactivation resets crossing_state and active_crossing_id")


static func _test_10_chunk_unload_safety_during_crossing(state: Dictionary) -> void:
	var npc: NpcController = NpcController.new()
	npc.crossing_state = PedestrianCrossingAdvisor.CrossingState.CROSSING
	npc.active_crossing_id = "cross_mohalla_north"
	npc.deactivate_to_pool()
	var ok: bool = not npc.is_active_in_world and npc.crossing_state == PedestrianCrossingAdvisor.CrossingState.WALKING and npc.collision_layer == 0
	npc.free()
	_assert(state, ok, "10 chunk unload during crossing cleanly releases and resets NPC")


static func _test_11_stationary_vehicle_does_not_block_crossing(state: Dictionary, rn: RoadNetwork) -> void:
	var adv: PedestrianCrossingAdvisor = _make_advisor(rn)
	var vehs: Array[Dictionary] = [{"position": [-8.0, 0.0, -1.9], "current_speed_mps": 0.0, "direction": "eb"}]
	var res: Dictionary = adv.evaluate_pedestrian_crossing_state(PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC, Vector3(-6.5, 0.0, 1.2), vehs, 0.0)
	_assert(state, int(res["state"]) == PedestrianCrossingAdvisor.CrossingState.CROSSING, "11 stopped vehicle at red light lets pedestrian cross")


static func _test_12_raju_patrol_and_shopkeepers_intact(state: Dictionary) -> void:
	var npcs_doc: Dictionary = _load_json_dict(_NpcsPath)
	var raw: Variant = npcs_doc.get("npcs", [])
	var raju_ok: bool = false
	var shops_ok: int = 0
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is Dictionary:
				var d: Dictionary = item as Dictionary
				if str(d.get("id", "")) == "npc_pedestrian_raju":
					raju_ok = (d.get("patrol_offsets", []) as Array).size() >= 4
				elif str(d.get("archetype", "")) == "shopkeeper":
					shops_ok += 1
	_assert(state, raju_ok and shops_ok >= 3, "12 npc_pedestrian_raju patrol and shopkeeper profiles remain intact")
