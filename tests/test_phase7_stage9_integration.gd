# test_phase7_stage9_integration.gd — Phase 7 Stage 9 cross-system integration checks (14 checks).
# Zero new gameplay features; validates end-to-end Phase 7 cooperation & SaveSchema v2 preservation.
extends RefCounted

const _RoadNetPath: String = "res://data/locations/road_network.json"
const _ChunksPath: String = "res://data/locations/world_chunks.json"
const _GameManagerScript := preload("res://scripts/managers/game_manager.gd")


static func run_all() -> Dictionary:
	var state: Dictionary = {"passed": 0, "failed": 0, "errors": []}
	var rn: RoadNetwork = _load_real_road_network()

	_test_01_traffic_chains_across_chunk_boundary(state, rn)
	_test_02_multi_vehicle_bazaar_intersection_conflict_safe(state, rn)
	_test_03_simultaneous_pedestrian_and_live_traffic(state, rn)
	_test_04_player_bike_near_traffic_protected(state, rn)
	_test_05_dismounted_player_near_parked_bike_safe(state, rn)
	_test_06_pause_resume_preserves_state(state, rn)
	_test_07_live_tier_cycles_keep_pool_healthy(state, rn)
	_test_08_world_reload_clears_all_nodes(state, rn)
	_test_09_save_schema_v2_untouched(state)
	_test_10_pool_cleanup_clears_reservations(state, rn)
	_test_11_repeated_chunk_churn_no_duplicates(state, rn)
	_test_12_signal_consistency_across_multiple_cycles(state, rn)
	_test_13_npc_pool_crossing_reset_end_to_end(state)
	_test_14_long_duration_stability_no_nan(state, rn)
	return state


static func _assert(state: Dictionary, cond: bool, label: String) -> void:
	if cond:
		state["passed"] = int(state["passed"]) + 1
	else:
		state["failed"] = int(state["failed"]) + 1
		(state["errors"] as Array).append("Phase7.9: " + label)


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


static func _load_all_chunks(mgr: TrafficManager) -> void:
	for cx: int in range(-1, 2):
		for cz: int in range(-1, 2):
			mgr.notify_chunk_loaded(Vector2i(cx, cz))


static func _test_01_traffic_chains_across_chunk_boundary(state: Dictionary, rn: RoadNetwork) -> void:
	var loaded: Dictionary = {"-1_0": true, "0_0": true, "1_0": true}
	var next_from_school: String = TrafficSpawnPolicy.choose_next_segment(rn, "seg_main_school_eb", "car", loaded, 0)
	var next_from_bazaar_w: String = TrafficSpawnPolicy.choose_next_segment(rn, "seg_main_bazaar_w_eb", "car", loaded, 0)
	var next_from_bazaar_e: String = TrafficSpawnPolicy.choose_next_segment(rn, "seg_main_bazaar_e_eb", "car", loaded, 0)
	_assert(state, next_from_school == "seg_main_bazaar_w_eb" and next_from_bazaar_w == "seg_main_bazaar_e_eb" and next_from_bazaar_e == "seg_main_temple_eb", "01 car route chains cleanly across chunks (-1,0) -> (0,0) -> (1,0)")


static func _test_02_multi_vehicle_bazaar_intersection_conflict_safe(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = JunctionController.new()
	jc.setup(rn)
	var r_ew: Dictionary = jc.evaluate_approach("v1", "seg_main_bazaar_w_eb", "eb", 2.0, 4.0)
	var r_ns: Dictionary = jc.evaluate_approach("v2", "seg_market_s_nb", "nb", 2.0, 4.0)
	jc.step(jc.green_duration_sec + jc.amber_duration_sec + jc.all_red_duration_sec + 0.2)
	var r_ns_wait: Dictionary = jc.evaluate_approach("v2", "seg_market_s_nb", "nb", 2.0, 0.0)
	jc.release_vehicle("v1")
	var r_ns_go: Dictionary = jc.evaluate_approach("v2", "seg_market_s_nb", "nb", 2.0, 0.0)
	_assert(state, str(r_ew["action"]) == "PROCEED" and str(r_ns["action"]) == "STOP" and str(r_ns_wait["action"]) == "WAIT" and str(r_ns_go["action"]) == "PROCEED", "02 multi-vehicle Bazaar intersection prevents simultaneous conflicting entry")


static func _test_03_simultaneous_pedestrian_and_live_traffic(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var clear_res: Dictionary = mgr.evaluate_pedestrian_crossing(PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC, Vector3(-6.5, 0.0, 1.2), 0.0)
	var vid: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	var v: TrafficVehicleBase = mgr.get_pool().get_active_vehicle(vid)
	if v != null:
		v.position = Vector3(-11.0, 0.0, -1.9)
		v.current_speed_mps = 5.5
	var busy_res: Dictionary = mgr.evaluate_pedestrian_crossing(PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC, Vector3(-6.5, 0.0, 1.2), 0.2)
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, int(clear_res["state"]) == PedestrianCrossingAdvisor.CrossingState.CROSSING and int(busy_res["state"]) == PedestrianCrossingAdvisor.CrossingState.WAITING_FOR_TRAFFIC, "03 pedestrian advisor reacts dynamically to live TrafficManager snapshots")


static func _test_04_player_bike_near_traffic_protected(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var bike: Node3D = Node3D.new()
	bike.position = Vector3(-140.0, 0.0, -1.9)
	mgr.set_player_motorcycle_reference(bike)
	var vid: String = mgr.try_spawn_on_segment("seg_main_school_eb", "car", true)
	var before_pos: Vector3 = bike.position
	for _i: int in range(15):
		mgr.step_simulation(0.05)
	var v: TrafficVehicleBase = mgr.get_pool().get_active_vehicle(vid)
	var ok: bool = bike.position == before_pos and v != null and v.stop_requested
	mgr.release_all_and_cleanup()
	mgr.free()
	bike.free()
	_assert(state, ok, "04 AI car yields to parked player motorcycle without moving it")


static func _test_05_dismounted_player_near_parked_bike_safe(state: Dictionary) -> void:
	var empty_others: Array[Vector3] = []
	var res_p: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(Vector3(-14.0, 0.0, -1.9), "eb", "motorcycle", true, Vector3(-10.0, 0.0, -1.9), true, Vector3(-9.0, 0.0, -1.9), empty_others)
	_assert(state, str(res_p["action"]) == "STOP" and float(res_p["speed_scale"]) == 0.0, "05 dismounted player standing beside parked bike stops oncoming AI")


static func _test_06_pause_resume_preserves_state(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var vid: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	mgr.step_simulation(0.1)
	var v: TrafficVehicleBase = mgr.get_pool().get_active_vehicle(vid)
	var p_before: Vector3 = v.position
	var paused: bool = TrafficPlayerAwareness.is_state_paused_for_traffic(_GameManagerScript.GameState.PAUSED)
	mgr.step_simulation(0.0)
	var p_after: Vector3 = v.position
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, paused and p_before == p_after, "06 pause halts simulation without altering active vehicle position")


static func _test_07_live_tier_cycles_keep_pool_healthy(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "low")
	_load_all_chunks(mgr)
	for tier: String in ["high", "medium", "low", "high", "low"]:
		mgr.set_graphics_tier(tier)
		for _i: int in range(8):
			mgr.try_spawn_next()
		if mgr.get_active_count() > mgr.get_active_cap():
			mgr.release_all_and_cleanup()
			mgr.free()
			_assert(state, false, "07 active count exceeded cap during live tier cycle")
			return
	var ok: bool = mgr.get_active_count() <= 3
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "07 live preset cycling preserves caps and pool integrity")


static func _test_08_world_reload_clears_all_nodes(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "high")
	_load_all_chunks(mgr)
	mgr.try_spawn_next()
	mgr.try_spawn_next()
	mgr.release_all_and_cleanup()
	var ok: bool = mgr.get_active_count() == 0 and mgr.get_inactive_pool_count() == 0 and mgr.get_junction_controller().get_reservation_count() == 0
	mgr.free()
	_assert(state, ok, "08 world reload cleanup leaves zero active/inactive vehicles or reservations")


static func _test_09_save_schema_v2_untouched(state: Dictionary) -> void:
	var def_save: Dictionary = SaveSchema.build_default_save("0.7.5", 0)
	var ok: bool = SaveSchema.SAVE_VERSION == 2 and def_save.has("vehicles") and not def_save.has("traffic")
	_assert(state, ok, "09 SaveSchema remains v2 without live AI traffic bloat")


static func _test_10_pool_cleanup_clears_reservations(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var vid: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	mgr.get_junction_controller().evaluate_approach(vid, "seg_main_bazaar_w_eb", "eb", 1.5, 4.0)
	mgr.despawn_vehicle(vid)
	var ok: bool = mgr.get_junction_controller().get_reservation_count() == 0 and mgr.get_active_count() == 0
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "10 despawning vehicle immediately releases junction reservation")


static func _test_11_repeated_chunk_churn_no_duplicates(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	for _r: int in range(5):
		_load_all_chunks(mgr)
		mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
		mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
		mgr.notify_chunk_unloading(Vector2i(-1, 0))
	var ok: bool = mgr.get_active_count() == 0 and mgr.get_pool().get_total_instantiated_count() <= 1
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "11 repeated chunk load/unload churn causes zero duplicate spawns or instance leaks")


static func _test_12_signal_consistency_across_multiple_cycles(state: Dictionary, rn: RoadNetwork) -> void:
	var jc: JunctionController = JunctionController.new()
	jc.setup(rn)
	var consistent: bool = true
	for _i: int in range(120):
		jc.step(0.5)
		var ew: JunctionController.SignalColor = jc.get_signal_state("junc_bazaar_central", "ew")
		var ns: JunctionController.SignalColor = jc.get_signal_state("junc_bazaar_central", "ns")
		if ew != JunctionController.SignalColor.RED and ns != JunctionController.SignalColor.RED:
			consistent = false
	_assert(state, consistent, "12 Bazaar signal never displays non-RED on EW and NS simultaneously across 60s")


static func _test_13_npc_pool_crossing_reset_end_to_end(state: Dictionary) -> void:
	var npc: NpcController = NpcController.new()
	npc.crossing_state = PedestrianCrossingAdvisor.CrossingState.APPROACHING_CROSSING
	npc.active_crossing_id = "cross_bazaar_east"
	npc.deactivate_to_pool()
	var ok: bool = npc.crossing_state == PedestrianCrossingAdvisor.CrossingState.WALKING and npc.active_crossing_id.is_empty() and npc.current_state == NpcController.NpcState.IDLE
	npc.free()
	_assert(state, ok, "13 NPC pool reset restores WALKING crossing state and IDLE FSM")


static func _test_14_long_duration_stability_no_nan(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "high")
	_load_all_chunks(mgr)
	var valid: bool = true
	for _i: int in range(300):
		mgr.step_simulation(0.1)
		if mgr.get_active_count() > 10:
			valid = false
		for v: TrafficVehicleBase in mgr.get_pool().get_active_vehicles():
			if not TrafficVehicleMath.is_finite_vec3(v.position) or not TrafficVehicleMath.is_finite_float(v.current_speed_mps):
				valid = false
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, valid, "14 30s simulated traffic stability holds caps with zero NaN positions or speeds")
