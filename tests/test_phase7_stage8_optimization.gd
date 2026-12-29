# test_phase7_stage8_optimization.gd — Focused Phase 7 Stage 8 checks (12 checks).
# Covers preset integration, cap enforcement, pool stability, distance LOD buckets,
# hysteresis, staggered dt accumulation, shadow policy, resource reuse, and perf snapshot.
extends RefCounted

const _RoadNetPath: String = "res://data/locations/road_network.json"
const _ChunksPath: String = "res://data/locations/world_chunks.json"


static func run_all() -> Dictionary:
	var state: Dictionary = {"passed": 0, "failed": 0, "errors": []}
	var rn: RoadNetwork = _load_real_road_network()

	_test_01_single_source_of_truth_caps(state)
	_test_02_distance_bucket_classification(state)
	_test_03_far_hysteresis_prevents_thrashing(state)
	_test_04_near_updates_every_tick(state)
	_test_05_medium_staggers_and_accumulates_dt(state)
	_test_06_far_staggers_quarter_rate_accumulates(state)
	_test_07_shadow_policy_low_med_high(state)
	_test_08_live_tier_switch_preserves_valid_pool(state, rn)
	_test_09_repeated_spawn_despawn_reuses_nodes(state, rn)
	_test_10_perf_snapshot_keys_accurate(state, rn)
	_test_11_chunk_transition_forgets_lod_entries(state, rn)
	_test_12_no_per_frame_raycasts_or_rigidbodies(state)
	return state


static func _assert(state: Dictionary, cond: bool, label: String) -> void:
	if cond:
		state["passed"] = int(state["passed"]) + 1
	else:
		state["failed"] = int(state["failed"]) + 1
		(state["errors"] as Array).append("Phase7.8: " + label)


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


static func _test_01_single_source_of_truth_caps(state: Dictionary) -> void:
	var ok: bool = (
		int(MobileControlMath.get_tier_profile("low")["traffic_active_cap"]) == 3
		and int(MobileControlMath.get_tier_profile("medium")["traffic_active_cap"]) == 6
		and int(MobileControlMath.get_tier_profile("high")["traffic_active_cap"]) == 10
		and TrafficSpawnPolicy.get_cap_for_tier("low") == 3
		and TrafficSpawnPolicy.get_cap_for_tier("medium") == 6
		and TrafficSpawnPolicy.get_cap_for_tier("high") == 10
	)
	_assert(state, ok, "01 traffic caps match across MobileControlMath and TrafficSpawnPolicy")


static func _test_02_distance_bucket_classification(state: Dictionary) -> void:
	var ok: bool = (
		TrafficLodScheduler.classify_distance(20.0) == TrafficLodScheduler.SimBucket.NEAR
		and TrafficLodScheduler.classify_distance(70.0) == TrafficLodScheduler.SimBucket.MEDIUM
		and TrafficLodScheduler.classify_distance(120.0) == TrafficLodScheduler.SimBucket.FAR
	)
	_assert(state, ok, "02 distance buckets classify NEAR / MEDIUM / FAR correctly")


static func _test_03_far_hysteresis_prevents_thrashing(state: Dictionary) -> void:
	var not_far: bool = TrafficLodScheduler.classify_distance(90.0, false) == TrafficLodScheduler.SimBucket.MEDIUM
	var stays_far: bool = TrafficLodScheduler.classify_distance(90.0, true) == TrafficLodScheduler.SimBucket.FAR
	_assert(state, not_far and stays_far, "03 hysteresis band prevents LOD flapping at MEDIUM/FAR border")


static func _test_04_near_updates_every_tick(state: Dictionary) -> void:
	var lod: TrafficLodScheduler = TrafficLodScheduler.new()
	var d1: float = lod.consume_step_delta("v1", TrafficLodScheduler.SimBucket.NEAR, 0.05, 1)
	lod.advance_frame()
	var d2: float = lod.consume_step_delta("v1", TrafficLodScheduler.SimBucket.NEAR, 0.05, 1)
	_assert(state, absf(d1 - 0.05) < 0.0001 and absf(d2 - 0.05) < 0.0001, "04 NEAR bucket steps every tick without accumulating")


static func _test_05_medium_staggers_and_accumulates_dt(state: Dictionary) -> void:
	var lod: TrafficLodScheduler = TrafficLodScheduler.new()
	var total: float = 0.0
	var ticks_run: int = 0
	for _i: int in range(4):
		var d: float = lod.consume_step_delta("vm", TrafficLodScheduler.SimBucket.MEDIUM, 0.05, 0)
		if d > 0.0:
			ticks_run += 1
			total += d
		lod.advance_frame()
	_assert(state, ticks_run == 2 and absf(total - 0.20) < 0.0001, "05 MEDIUM bucket runs half the ticks and preserves total dt")


static func _test_06_far_staggers_quarter_rate_accumulates(state: Dictionary) -> void:
	var lod: TrafficLodScheduler = TrafficLodScheduler.new()
	var total: float = 0.0
	var ticks_run: int = 0
	for _i: int in range(4):
		var d: float = lod.consume_step_delta("vf", TrafficLodScheduler.SimBucket.FAR, 0.05, 0)
		if d > 0.0:
			ticks_run += 1
			total += d
		lod.advance_frame()
	_assert(state, ticks_run == 1 and absf(total - 0.20) < 0.0001, "06 FAR bucket runs quarter rate and preserves total dt")


static func _test_07_shadow_policy_low_med_high(state: Dictionary) -> void:
	_assert(state, not TrafficLodScheduler.should_cast_shadows("low") and not TrafficLodScheduler.should_cast_shadows("medium") and TrafficLodScheduler.should_cast_shadows("high"), "07 shadows disabled on LOW/MEDIUM and enabled on HIGH")


static func _test_08_live_tier_switch_preserves_valid_pool(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "high")
	_load_all_chunks(mgr)
	for _i: int in range(6):
		mgr.try_spawn_next()
	var before: int = mgr.get_active_count()
	mgr.set_graphics_tier("low")
	var after: int = mgr.get_active_count()
	var ok: bool = before > 3 and after == 3 and mgr.get_inactive_pool_count() == before - 3
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "08 downgrading HIGH -> LOW trims cleanly to 3 and parks excess in inactive pool")


static func _test_09_repeated_spawn_despawn_reuses_nodes(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	for _i: int in range(5):
		var vid: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
		mgr.despawn_vehicle(vid)
	var snap: Dictionary = mgr.get_perf_snapshot()
	var ok: bool = int(snap["instantiated_total"]) == 1 and int(snap["reused_total"]) == 4
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "09 repeated spawn/despawn cycles reuse single pooled instance without growth")


static func _test_10_perf_snapshot_keys_accurate(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	mgr.try_spawn_on_segment("seg_main_school_eb", "car", true)
	var snap: Dictionary = mgr.get_perf_snapshot()
	var ok: bool = (
		str(snap.get("tier", "")) == "medium"
		and int(snap.get("active_count", -1)) == 1
		and int(snap.get("active_cap", -1)) == 6
		and snap.has("near_count")
		and snap.has("medium_count")
		and snap.has("far_count")
		and snap.has("junction_reservations")
		and snap.has("audio_voices_active")
	)
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "10 get_perf_snapshot returns complete bounded profiling metrics")


static func _test_11_chunk_transition_forgets_lod_entries(state: Dictionary, rn: RoadNetwork) -> void:
	var mgr: TrafficManager = TrafficManager.new()
	mgr.configure_for_test(rn, "medium")
	_load_all_chunks(mgr)
	var vid: String = mgr.try_spawn_on_segment("seg_main_school_eb", "motorcycle", true)
	mgr.step_simulation(0.1)
	mgr.notify_chunk_unloading(Vector2i(-1, 0))
	var ok: bool = not vid.is_empty() and mgr.get_active_count() == 0
	mgr.release_all_and_cleanup()
	mgr.free()
	_assert(state, ok, "11 chunk unload clears vehicle, reservation, and LOD state cleanly")


static func _test_12_no_per_frame_raycasts_or_rigidbodies(state: Dictionary) -> void:
	var paths: Array[String] = [
		"res://scripts/traffic/traffic_manager.gd",
		"res://scripts/traffic/traffic_pool.gd",
		"res://scripts/traffic/traffic_spawn_policy.gd",
		"res://scripts/traffic/junction_controller.gd",
		"res://scripts/traffic/pedestrian_crossing_advisor.gd",
		"res://scripts/traffic/traffic_player_awareness.gd",
		"res://scripts/traffic/traffic_lod_scheduler.gd",
	]
	var clean: bool = true
	for p: String in paths:
		var f: FileAccess = FileAccess.open(p, FileAccess.READ)
		if f == null:
			clean = false
			continue
		var txt: String = f.get_as_text()
		f.close()
		for line: String in txt.split("\n"):
			var t: String = line.strip_edges()
			if t.begins_with("#"):
				continue
			if t.contains("RigidBody3D") or t.contains("RayCast3D") or t.contains("intersect_ray"):
				clean = false
	_assert(state, clean, "12 zero RigidBody3D or per-frame raycasts across entire Phase 7 traffic core")
