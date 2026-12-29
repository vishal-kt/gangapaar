# test_phase7_stage4_manager.gd — Focused Phase 7 Stage 4 checks (14 checks).
# Covers TrafficPool reuse/reset, active caps (LOW=3/MED=6/HIGH=10), spawn/despawn ports,
# invalid routes, duplicate prevention, chunk load/unload, persistent ownership, and category rules.
extends RefCounted

const _RoadNetPath: String = "res://data/locations/road_network.json"
const _ChunksPath: String = "res://data/locations/world_chunks.json"
const _MainWorldPath: String = "res://scenes/boot/main_world.tscn"


static func run_all() -> Dictionary:
	var state: Dictionary = {"passed": 0, "failed": 0, "errors": []}
	var rn: RoadNetwork = _load_real_road_network()

	_test_01_pool_alloc_and_release(state)
	_test_02_pool_reuse_and_full_reset(state, rn)
	_test_03_pool_anti_duplicate_and_invalid_cat(state)
	_test_04_active_caps_all_three_tiers(state, rn)
	_test_05_spawn_port_validation(state, rn)
	_test_06_despawn_port_validation(state, rn)
	_test_07_invalid_route_and_unloaded_chunk(state, rn)
	_test_08_duplicate_spawn_position_blocked(state, rn)
	_test_09_player_spawn_clearance_and_front_cone(state, rn)
	_test_10_chunk_unload_releases_affected_only(state, rn)
	_test_11_vehicle_category_restrictions_enforced(state, rn)
	_test_12_distance_despawn_and_safe_recycle(state)
	_test_13_cleanup_frees_and_resets_pool(state, rn)
	_test_14_persistent_mainworld_ownership(state)
	return state


static func _assert(state: Dictionary, cond: bool, label: String) -> void:
	if cond:
		state["passed"] = int(state["passed"]) + 1
	else:
		state["failed"] = int(state["failed"]) + 1
		(state["errors"] as Array).append("Phase7.4: " + label)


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


static func _test_01_pool_alloc_and_release(state: Dictionary) -> void:
	var pool: TrafficPool = TrafficPool.new()
	var s1: Dictionary = pool.acquire("motorcycle")
	var s2: Dictionary = pool.acquire("car")
	var ok_acquire: bool = not s1.is_empty() and not s2.is_empty() and pool.get_active_count() == 2 and pool.get_inactive_count() == 0
	var r1: bool = pool.release(str(s1.get("vehicle_id", "")))
	var r_dup: bool = pool.release(str(s1.get("vehicle_id", "")))
	var ok: bool = ok_acquire and r1 and not r_dup and pool.get_active_count() == 1 and pool.get_inactive_count("motorcycle") == 1
	pool.clear_and_free()
	_assert(state, ok, "01 TrafficPool allocates, releases, and rejects double-release")


static func _test_02_pool_reuse_and_full_reset(state: Dictionary, rn: RoadNetwork) -> void:
	var pool: TrafficPool = TrafficPool.new()
	var s1: Dictionary = pool.acquire("motorcycle")
	var v1: TrafficVehicleBase = s1["vehicle"] as TrafficVehicleBase
	var id1: int = v1.get_instance_id()
	v1.assign_road_segment(rn, "seg_main_school_eb")
	v1.set_active(true)
	v1.step_movement(0.3)
	v1.request_stop(true)
	pool.release(str(s1["vehicle_id"]))
	var s2: Dictionary = pool.acquire("motorcycle")
	var v2: TrafficVehicleBase = s2["vehicle"] as TrafficVehicleBase
	var ok: bool = (
		v2.get_instance_id() == id1
		and pool.get_total_instantiated_count() == 1
		and pool.get_total_reused_count() == 1
		and not v2.is_active
		and not v2.stop_requested
		and v2.current_segment_id.is_empty()
		and v2.current_speed_mps == 0.0
		and v2.waypoints.is_empty()
		and v2.collision_layer == TrafficVehicleBase.DEFAULT_COLLISION_LAYER
		and v2.collision_mask == TrafficVehicleBase.DEFAULT_COLLISION_MASK
	)
	pool.clear_and_free()
	_assert(state, ok, "02 TrafficPool reuses released vehicle and resets all transient state")


static func _test_03_pool_anti_duplicate_and_invalid_cat(state: Dictionary) -> void:
	var pool: TrafficPool = TrafficPool.new()
	var bad: Dictionary = pool.acquire("truck")
	var s1: Dictionary = pool.acquire("car")
	var s2: Dictionary = pool.acquire("car")
	var ok: bool = bad.is_empty() and str(s1["vehicle_id"]) != str(s2["vehicle_id"]) and pool.get_active_count() == 2
	pool.clear_and_free()
	_assert(state, ok, "03 TrafficPool rejects invalid category and issues unique IDs")


static func _test_04_active_caps_all_three_tiers(state: Dictionary, rn: RoadNetwork) -> void:
	var low_ok: bool = MobileControlMath.get_tier_profile("low")["traffic_active_cap"] == 3 and TrafficSpawnPolicy.get_cap_for_tier("low") == 3
	var med_ok: bool = MobileControlMath.get_tier_profile("medium")["traffic_active_cap"] == 6 and TrafficSpawnPolicy.get_cap_for_tier("medium") == 6
	var high_ok: bool = MobileControlMath.get_tier_profile("high")["traffic_active_cap"] == 10 and TrafficSpawnPolicy.get_cap_for_tier("high") == 10
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "low")
	_load_all_chunks(mgr)
	for _i: int in range(6):
		mgr.try_spawn_next()
	var capped_low: int = mgr.get_active_count()
	mgr.set_graphics_tier("medium")
	for _i: int in range(6):
		mgr.try_spawn_next()
	var capped_med: int = mgr.get_active_count()
	mgr.set_graphics_tier("low")
	var trimmed_low: int = mgr.get_active_count()
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, low_ok and med_ok and high_ok and capped_low <= 3 and capped_med <= 6 and trimmed_low <= 3, "04 active caps strictly enforce LOW=3, MEDIUM=6, HIGH=10 including live downgrade")


static func _test_05_spawn_port_validation(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	# seg_main_bazaar_w_eb is an interior segment (not a spawn port)
	var interior: String = mgr.try_spawn_on_segment("seg_main_bazaar_w_eb", "motorcycle", true)
	# seg_main_school_eb IS a spawn port
	var valid: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	var ok: bool = interior.is_empty() and not valid.is_empty() and rn.get_spawn_segment_ids().size() == 6
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "05 spawning permits only valid Stage 2 spawn ports (6 ports)")


static func _test_06_despawn_port_validation(state: Dictionary, rn: RoadNetwork) -> void:
	var ok: bool = (
		rn.get_despawn_segment_ids().size() == 6
		and TrafficSpawnPolicy.is_despawn_port(rn, "seg_main_temple_eb")
		and not TrafficSpawnPolicy.is_despawn_port(rn, "seg_main_school_eb")
		and not TrafficSpawnPolicy.is_despawn_port(rn, "nonexistent")
	)
	_assert(state, ok, "06 despawn port validation matches Stage 2 metadata")


static func _test_07_invalid_route_and_unloaded_chunk(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	# Do NOT load (-1, 0)
	var unloaded_spawn: String = mgr.try_spawn_on_segment("seg_main_school_eb", "car", true)
	var missing_spawn: String = mgr.try_spawn_on_segment("seg_missing", "motorcycle", true)
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, unloaded_spawn.is_empty() and missing_spawn.is_empty(), "07 spawning rejects unloaded chunks and missing segments")


static func _test_08_duplicate_spawn_position_blocked(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var first: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	var second: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	var ok: bool = not first.is_empty() and second.is_empty() and mgr.get_active_count() == 1
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "08 duplicate spawn at same occupied spawn port is prevented")


static func _test_09_player_spawn_clearance_and_front_cone(state: Dictionary, rn: RoadNetwork) -> void:
	var loaded: Dictionary = {"-1_0": true}
	var empty_pos: Array[Vector3] = []
	var spawn_pt: Vector3 = rn.get_segment_waypoints("seg_main_school_eb")[0]
	var near_ok: bool = TrafficSpawnPolicy.is_valid_spawn_candidate(rn, "seg_main_school_eb", "motorcycle", loaded, true, spawn_pt + Vector3(5, 0, 0), Vector3(0, 0, -1), empty_pos)
	var front_ok: bool = TrafficSpawnPolicy.is_valid_spawn_candidate(rn, "seg_main_school_eb", "motorcycle", loaded, true, spawn_pt + Vector3(25, 0, 0), Vector3(-1, 0, 0), empty_pos)
	var far_ok: bool = TrafficSpawnPolicy.is_valid_spawn_candidate(rn, "seg_main_school_eb", "motorcycle", loaded, true, spawn_pt + Vector3(60, 0, 0), Vector3(1, 0, 0), empty_pos)
	_assert(state, not near_ok and not front_ok and far_ok, "09 spawning respects player clearance radius and front facing cone")


static func _test_10_chunk_unload_releases_affected_only(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var v_west: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	var v_east: String = mgr.try_spawn_on_segment("seg_main_temple_wb", "motorcycle", true)
	mgr.notify_chunk_unloading(Vector2i(-1, 0))
	var ok: bool = (
		not v_west.is_empty() and not v_east.is_empty()
		and mgr.get_active_count() == 1
		and mgr.get_pool().get_active_vehicle(v_west) == null
		and mgr.get_pool().get_active_vehicle(v_east) != null
	)
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "10 unloading chunk (-1, 0) releases only vehicles on that chunk")


static func _test_11_vehicle_category_restrictions_enforced(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var car_narrow: String = mgr.try_spawn_on_segment("seg_dirt_n_sb", "car", true)
	var bike_narrow: String = mgr.try_spawn_on_segment("seg_dirt_n_sb", "motorcycle", true)
	var next_car: String = TrafficSpawnPolicy.choose_next_segment(rn, "seg_main_bazaar_w_eb", "car", {"0_0": true, "1_0": true}, 2)
	var ok: bool = car_narrow.is_empty() and not bike_narrow.is_empty() and (next_car.is_empty() or rn.is_vehicle_type_allowed(next_car, "car"))
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "11 narrow motorcycle-only segments block cars in spawn and route chaining")


static func _test_12_distance_despawn_and_safe_recycle(state: Dictionary) -> void:
	var too_far: bool = TrafficSpawnPolicy.should_despawn_for_distance(Vector3(250, 0, 0), true, Vector3.ZERO)
	var close_ok: bool = not TrafficSpawnPolicy.should_despawn_for_distance(Vector3(40, 0, 0), true, Vector3.ZERO)
	var block_pop: bool = not TrafficSpawnPolicy.can_safely_recycle_near_player(Vector3(6, 0, 0), true, Vector3.ZERO)
	var allow_recycle: bool = TrafficSpawnPolicy.can_safely_recycle_near_player(Vector3(30, 0, 0), true, Vector3.ZERO)
	_assert(state, too_far and close_ok and block_pop and allow_recycle, "12 distance despawn and anti-pop near-player recycle rules work")


static func _test_13_cleanup_frees_and_resets_pool(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	mgr.try_spawn_on_segment("seg_main_temple_wb", "car", true)
	mgr.release_all_and_cleanup()
	var ok: bool = mgr.get_active_count() == 0 and mgr.get_inactive_pool_count() == 0 and mgr.get_pool().get_total_instantiated_count() == 0
	mgr.free()
	_assert(state, ok, "13 release_all_and_cleanup empties active and inactive pools cleanly")


static func _test_14_persistent_mainworld_ownership(state: Dictionary) -> void:
	var f: FileAccess = FileAccess.open(_MainWorldPath, FileAccess.READ)
	var txt: String = f.get_as_text() if f != null else ""
	if f != null:
		f.close()
	var ok: bool = (
		txt.contains('[node name="TrafficManager" type="Node3D" parent="."]')
		and txt.contains('[node name="ActivePool" type="Node3D" parent="TrafficManager"]')
		and txt.contains('player_motorcycle_path = NodePath("../Vehicles/Motorcycle")')
	)
	_assert(state, ok, "14 TrafficManager/ActivePool lives persistently under MainWorld outside chunk scenes")
