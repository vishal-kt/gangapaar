# test_phase6_5_regression.gd — Targeted non-duplicate regression checks for Phase 6.5 stabilization.
# Zero autoload dependencies so it runs cleanly under: godot --headless -s res://tests/run_tests.gd
class_name TestPhase65Regression
extends RefCounted

const _SaveSchema := preload("res://scripts/save/save_schema.gd")
const _SaveStorage := preload("res://scripts/save/save_storage.gd")
const _SaveScheduler := preload("res://scripts/save/save_autosave_scheduler.gd")
const _VehicleMath := preload("res://scripts/vehicles/vehicle_math.gd")
const _WorldStateStore := preload("res://scripts/world/world_state_store.gd")

const TEST_DIR: String = "user://test_saves_phase6_5"
const TEST_VALID_CHUNKS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0),  Vector2i(0, 0),  Vector2i(1, 0),
	Vector2i(-1, 1),  Vector2i(0, 1),  Vector2i(1, 1),
]


static func run_all() -> Dictionary:
	_cleanup_test_dir()
	var passed: int = 0
	var failed: int = 0
	var messages: Array[String] = []

	var cases: Array[Callable] = [
		_test_01_v0_migration_produces_valid_v2_and_preserves_flags,
		_test_02_vehicle_pos_sanitizer_rejects_nan_inf_and_height_bounds,
		_test_03_vehicle_validation_rejects_bad_chunk_and_rotation,
		_test_04_v2_explicit_owned_false_round_trip,
		_test_05_vehicle_math_reverse_to_forward_and_stopped_lean,
		_test_06_world_state_clear_all_resets_everything,
		_test_07_autosave_scheduler_end_session_and_loading_gate,
		_test_08_export_and_project_version_sync,
	]

	for case_fn: Callable in cases:
		_cleanup_test_dir()
		var err_msg: String = str(case_fn.call())
		if err_msg.is_empty():
			passed += 1
		else:
			failed += 1
			messages.append(err_msg)

	_cleanup_test_dir()
	return {
		"passed": passed,
		"failed": failed,
		"errors": messages,
	}


static func _cleanup_test_dir() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var da: DirAccess = DirAccess.open(TEST_DIR)
	if da != null:
		da.list_dir_begin()
		var entry: String = da.get_next()
		while not entry.is_empty():
			if not da.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR + "/" + entry))
			entry = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


static func _test_01_v0_migration_produces_valid_v2_and_preserves_flags() -> String:
	var v0: Dictionary = {
		"version": 0,
		"saved_at": 1700001234,
		"play_time": 120,
		"player_pos": [1.5, 0.2, 5.0],
		"player_yaw": 0.25,
		"money": 210,
		"inventory": { "item_masala_chai": 3 },
		"time_minutes": 615,
		"world_state": {
			"flags": { "temple_visited": true },
			"collected_world_pickups": ["pickup_coin_1"],
			"chunk_deltas": { "0_0": { "door_open": true } },
		},
	}
	var mig: Dictionary = _SaveSchema.migrate(v0)
	if not bool(mig["ok"]) or int(mig["migrated_from"]) != 0:
		return "6.5-01 v0->v2 migration failed: %s" % str(mig["message"])
	var out: Dictionary = mig["data"] as Dictionary
	var meta: Dictionary = out["metadata"] as Dictionary
	var world: Dictionary = out["world"] as Dictionary
	var moto: Dictionary = (out["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	if int(meta["save_version"]) != 2 or int(meta["play_time_seconds"]) != 120:
		return "6.5-01 migrated metadata mismatch"
	if not bool((world["flags"] as Dictionary).get("temple_visited", false)):
		return "6.5-01 migrated world flags lost"
	if (world["collected_world_pickups"] as Array).size() != 1:
		return "6.5-01 migrated collected pickups lost"
	if bool(moto["owned"]):
		return "6.5-01 v0 migration must not invent vehicle ownership"
	return ""


static func _test_02_vehicle_pos_sanitizer_rejects_nan_inf_and_height_bounds() -> String:
	var nan_res: Dictionary = _SaveSchema.sanitize_vehicle_position([NAN, 0.2, 0.0], TEST_VALID_CHUNKS, 96.0)
	var inf_res: Dictionary = _SaveSchema.sanitize_vehicle_position([0.0, 0.2, INF], TEST_VALID_CHUNKS, 96.0)
	var low_res: Dictionary = _SaveSchema.sanitize_vehicle_position([0.0, -5.0, 0.0], TEST_VALID_CHUNKS, 96.0)
	var high_res: Dictionary = _SaveSchema.sanitize_vehicle_position([0.0, 50.0, 0.0], TEST_VALID_CHUNKS, 96.0)
	var chunk10_res: Dictionary = _SaveSchema.sanitize_vehicle_position([90.0, 0.2, 4.0], TEST_VALID_CHUNKS, 96.0)
	if not bool(nan_res["used_fallback"]) or not bool(inf_res["used_fallback"]):
		return "6.5-02 NAN/INF vehicle positions must trigger fallback"
	if not bool(low_res["used_fallback"]) or not bool(high_res["used_fallback"]):
		return "6.5-02 out-of-range Y vehicle positions must trigger fallback"
	if bool(chunk10_res["used_fallback"]):
		return "6.5-02 valid chunk (1,0) vehicle position must be preserved"
	var preserved: Vector3 = chunk10_res["position"] as Vector3
	if not is_equal_approx(preserved.x, 90.0):
		return "6.5-02 preserved vehicle x coordinate mismatch"
	return ""


static func _test_03_vehicle_validation_rejects_bad_chunk_and_rotation() -> String:
	var bad_len: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370000)
	((bad_len["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary)["chunk"] = [0]
	if bool(_SaveSchema.validate(bad_len)["ok"]):
		return "6.5-03 validator must reject 1-element vehicle chunk array"

	var bad_float: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370000)
	((bad_float["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary)["chunk"] = [0.5, 0]
	if bool(_SaveSchema.validate(bad_float)["ok"]):
		return "6.5-03 validator must reject non-integer vehicle chunk coordinates"

	var bad_rot: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370000)
	((bad_rot["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary)["rotation_y"] = NAN
	if bool(_SaveSchema.validate(bad_rot)["ok"]):
		return "6.5-03 validator must reject non-finite vehicle rotation_y"
	return ""


static func _test_04_v2_explicit_owned_false_round_trip() -> String:
	var st: _SaveStorage = _SaveStorage.new(TEST_DIR)
	var doc: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370500)
	var moto: Dictionary = (doc["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	moto["exists"] = true
	moto["available"] = true
	moto["owned"] = false
	var wr: Dictionary = st.write_slot_atomic(1, doc)
	if not bool(wr["ok"]):
		return "6.5-04 write failed"
	var ld: Dictionary = st.load_slot_with_recovery(1, true)
	if not bool(ld["ok"]):
		return "6.5-04 load failed"
	var loaded_moto: Dictionary = ((ld["data"] as Dictionary)["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	if not bool(loaded_moto["exists"]) or not bool(loaded_moto["available"]) or bool(loaded_moto["owned"]):
		return "6.5-04 v2 round-trip must preserve exists=true, available=true, owned=false"
	return ""


static func _test_05_vehicle_math_reverse_to_forward_and_stopped_lean() -> String:
	var spd: float = _VehicleMath.compute_next_speed(-2.0, 1.0, 0.0, 0.1)
	if spd <= -2.0 or spd > 0.0:
		return "6.5-05 throttle from reverse should brake cleanly toward 0 before accelerating, got %.2f" % spd
	var lean_stopped: float = _VehicleMath.compute_target_lean_rad(1.0, 0.2)
	if not is_zero_approx(lean_stopped):
		return "6.5-05 near-stationary motorcycle must not lean, got %.4f" % lean_stopped
	return ""


static func _test_06_world_state_clear_all_resets_everything() -> String:
	var ws: Node = _WorldStateStore.new()
	ws.call("set_flag", &"quest_started", true)
	ws.call("mark_collected", "pickup_alpha")
	ws.call("set_chunk_value", Vector2i(0, 0), "shutter_open", true)
	ws.call("unlock_location", "loc_gokul_baba_temple")
	ws.call("clear_all")
	var snap: Dictionary = ws.call("to_dict") as Dictionary
	ws.free()
	if not (snap["flags"] as Dictionary).is_empty():
		return "6.5-06 clear_all did not clear flags"
	if not (snap["collected_world_pickups"] as Array).is_empty():
		return "6.5-06 clear_all did not clear collected pickups"
	if not (snap["chunk_deltas"] as Dictionary).is_empty():
		return "6.5-06 clear_all did not clear chunk deltas"
	if not (snap["unlocked_locations"] as Array).is_empty():
		return "6.5-06 clear_all did not clear unlocked locations"
	return ""


static func _test_07_autosave_scheduler_end_session_and_loading_gate() -> String:
	var sched: _SaveScheduler = _SaveScheduler.new()
	sched.begin_session()
	sched.mark_dirty(true)
	sched.mark_load_started()
	if sched.poll_autosave(5.0, true):
		return "6.5-07 autosave must never fire while loading"
	sched.mark_load_finished(false)
	sched.end_session()
	if sched.session_active or sched.is_dirty or sched.is_debounced_pending():
		return "6.5-07 end_session must clear active, dirty, and debounced flags"
	if sched.poll_autosave(300.0, true):
		return "6.5-07 ended session must never trigger autosave"
	return ""


static func _test_08_export_and_project_version_sync() -> String:
	var proj_ver: String = str(ProjectSettings.get_setting("application/config/version", ""))
	if proj_ver.is_empty():
		return "6.5-08 project.godot application/config/version missing"
	var f: FileAccess = FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	if f == null:
		return "6.5-08 export_presets.cfg unreadable"
	var txt: String = f.get_as_text()
	f.close()
	if not txt.contains("version/name=\"" + proj_ver):
		return "6.5-08 export_presets.cfg version/name must start with project version '%s'" % proj_ver
	if not txt.contains("permissions/internet=false") or not txt.contains("architectures/arm64-v8a=true"):
		return "6.5-08 export_presets.cfg offline/arm64 guard violated"
	return ""
