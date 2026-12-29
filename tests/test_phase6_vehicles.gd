# test_phase6_vehicles.gd — Headless tests covering Phase 6 motorcycle math, dismount safety,
# chunk lifecycle freeze logic, audio synthesis, and v1->v2 save migration / ownership separation.
# Zero autoload dependencies so it runs cleanly under: godot --headless -s res://tests/run_tests.gd
class_name TestPhase6Vehicles
extends RefCounted

const _VehicleMath := preload("res://scripts/vehicles/vehicle_math.gd")
const _SaveSchema := preload("res://scripts/save/save_schema.gd")
const _SaveStorage := preload("res://scripts/save/save_storage.gd")
const _ProceduralSfx := preload("res://scripts/audio/procedural_sfx.gd")

const TEST_DIR: String = "user://test_saves_phase6"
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
		_test_01_acceleration_and_max_forward_clamp,
		_test_02_braking_and_reverse_clamp,
		_test_03_coast_drag_returns_to_zero,
		_test_04_steering_requires_motion,
		_test_05_steering_sign_left_positive_yaw,
		_test_06_lean_angle_bounded_and_direction,
		_test_07_speed_kmh_conversion,
		_test_08_dismount_speed_threshold_gate,
		_test_09_dismount_candidate_priority_left_first,
		_test_10_dismount_skips_blocked_and_no_ground,
		_test_11_dismount_rejects_all_blocked,
		_test_12_engine_pitch_bounds,
		_test_13_speed_fov_delta_bounds,
		_test_14_chunk_unload_never_freezes_occupied,
		_test_15_chunk_unload_freezes_parked_matching_chunk,
		_test_16_procedural_vehicle_audio_clips,
		_test_17_new_game_default_vehicle_fields,
		_test_18_v1_to_v2_migration_does_not_invent_ownership,
		_test_19_v0_to_v2_migration_preserves_progress_without_ownership,
		_test_20_vehicle_validation_rejects_missing_bool_fields,
		_test_21_vehicle_position_sanitizer_fallback,
		_test_22_save_slot_round_trip_parked_and_riding_snapshot,
		_test_23_save_slot_switching_isolates_vehicle_state,
		_test_24_future_save_v3_rejected_without_overwrite,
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


static func _make_storage() -> _SaveStorage:
	return _SaveStorage.new(TEST_DIR)


static func _write_raw(path: String, text: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.flush()
		f.close()


static func _read_raw(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var text: String = f.get_as_text()
	f.close()
	return text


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


static func _test_01_acceleration_and_max_forward_clamp() -> String:
	var spd: float = 0.0
	for _i: int in range(60):
		spd = _VehicleMath.compute_next_speed(spd, 1.0, 0.0, 0.1)
	if not is_equal_approx(spd, _VehicleMath.DEFAULT_MAX_FORWARD_MPS):
		return "01 expected clamped max forward speed %.2f, got %.2f" % [_VehicleMath.DEFAULT_MAX_FORWARD_MPS, spd]
	return ""


static func _test_02_braking_and_reverse_clamp() -> String:
	var spd: float = 8.0
	spd = _VehicleMath.compute_next_speed(spd, 0.0, 1.0, 0.5)
	if spd >= 8.0 or spd < 0.0:
		return "02 braking from 8 m/s should slow cleanly toward 0, got %.2f" % spd
	var rev: float = 0.0
	for _i: int in range(40):
		rev = _VehicleMath.compute_next_speed(rev, 0.0, 1.0, 0.1)
	if not is_equal_approx(rev, -_VehicleMath.DEFAULT_MAX_REVERSE_MPS):
		return "02 reverse must clamp to -%.2f, got %.2f" % [_VehicleMath.DEFAULT_MAX_REVERSE_MPS, rev]
	return ""


static func _test_03_coast_drag_returns_to_zero() -> String:
	var spd: float = 6.0
	for _i: int in range(40):
		spd = _VehicleMath.compute_next_speed(spd, 0.0, 0.0, 0.1)
	if not is_zero_approx(spd):
		return "03 coasting should decelerate smoothly to 0, got %.2f" % spd
	return ""


static func _test_04_steering_requires_motion() -> String:
	var dyaw: float = _VehicleMath.compute_yaw_delta(1.0, 0.0, 0.016)
	if not is_zero_approx(dyaw):
		return "04 stationary bike must not spin in place"
	return ""


static func _test_05_steering_sign_left_positive_yaw() -> String:
	var left_dyaw: float = _VehicleMath.compute_yaw_delta(-1.0, 6.0, 0.1)
	var right_dyaw: float = _VehicleMath.compute_yaw_delta(1.0, 6.0, 0.1)
	if left_dyaw <= 0.0 or right_dyaw >= 0.0:
		return "05 expected left steer +yaw and right steer -yaw"
	return ""


static func _test_06_lean_angle_bounded_and_direction() -> String:
	var lean_left: float = _VehicleMath.compute_target_lean_rad(-1.0, 12.0, 15.0)
	var lean_right: float = _VehicleMath.compute_target_lean_rad(1.0, 12.0, 15.0)
	var max_rad: float = deg_to_rad(15.0)
	if lean_left <= 0.0 or lean_right >= 0.0:
		return "06 lean direction inverted"
	if absf(lean_left) > max_rad + 0.001 or absf(lean_right) > max_rad + 0.001:
		return "06 lean exceeded +/-15 deg limit"
	return ""


static func _test_07_speed_kmh_conversion() -> String:
	if _VehicleMath.speed_mps_to_kmh_int(12.5) != 45 or _VehicleMath.speed_mps_to_kmh_int(-2.22) != 8:
		return "07 speed m/s -> km/h conversion mismatch"
	return ""


static func _test_08_dismount_speed_threshold_gate() -> String:
	if not _VehicleMath.can_dismount_at_speed(0.0) or not _VehicleMath.can_dismount_at_speed(2.5):
		return "08 dismount should succeed at or below threshold"
	if _VehicleMath.can_dismount_at_speed(2.6) or _VehicleMath.can_dismount_at_speed(-5.0):
		return "08 dismount must be rejected above threshold"
	if _VehicleMath.can_dismount_at_speed(NAN):
		return "08 NAN speed must reject dismount"
	return ""


static func _test_09_dismount_candidate_priority_left_first() -> String:
	var cands: Array[Dictionary] = [
		{ "index": 0, "is_finite": true, "in_bounds": true, "has_ground": true, "is_clear": true, "position": Vector3(-1, 0, 0) },
		{ "index": 1, "is_finite": true, "in_bounds": true, "has_ground": true, "is_clear": true, "position": Vector3(1, 0, 0) },
	]
	var res: Dictionary = _VehicleMath.resolve_dismount_candidate(cands)
	if not bool(res["ok"]) or int(res["index"]) != 0:
		return "09 expected first valid candidate (left) to win"
	return ""


static func _test_10_dismount_skips_blocked_and_no_ground() -> String:
	var cands: Array[Dictionary] = [
		{ "index": 0, "is_finite": true, "in_bounds": true, "has_ground": true, "is_clear": false, "position": Vector3(-1, 0, 0) },
		{ "index": 1, "is_finite": true, "in_bounds": true, "has_ground": false, "is_clear": true, "position": Vector3(1, 0, 0) },
		{ "index": 2, "is_finite": true, "in_bounds": true, "has_ground": true, "is_clear": true, "position": Vector3(0, 0, 2) },
	]
	var res: Dictionary = _VehicleMath.resolve_dismount_candidate(cands)
	if not bool(res["ok"]) or int(res["index"]) != 2:
		return "10 expected rear fallback candidate index 2"
	return ""


static func _test_11_dismount_rejects_all_blocked() -> String:
	var cands: Array[Dictionary] = [
		{ "index": 0, "is_finite": true, "in_bounds": false, "has_ground": true, "is_clear": true, "position": Vector3.ZERO },
		{ "index": 1, "is_finite": false, "in_bounds": true, "has_ground": true, "is_clear": true, "position": Vector3.ZERO },
	]
	var res: Dictionary = _VehicleMath.resolve_dismount_candidate(cands)
	if bool(res["ok"]) or int(res["index"]) != -1:
		return "11 all invalid/blocked dismount spots must fail safely"
	return ""


static func _test_12_engine_pitch_bounds() -> String:
	var idle: float = _VehicleMath.compute_engine_pitch(0.0, 0.0)
	var max_rev: float = _VehicleMath.compute_engine_pitch(20.0, 1.0)
	if idle < 0.75 or max_rev > 1.95 or max_rev <= idle:
		return "12 engine pitch out of expected range"
	return ""


static func _test_13_speed_fov_delta_bounds() -> String:
	if not is_zero_approx(_VehicleMath.compute_speed_fov_delta(0.0, 12.5, 5.5)):
		return "13 stationary FOV delta should be 0"
	if not is_equal_approx(_VehicleMath.compute_speed_fov_delta(20.0, 12.5, 5.5), 5.5):
		return "13 FOV delta should clamp to max_fov_delta_deg"
	return ""


static func _test_14_chunk_unload_never_freezes_occupied() -> String:
	if _VehicleMath.should_freeze_when_chunk_unloads(Vector2i(0, 0), Vector2i(0, 0), true):
		return "14 occupied motorcycle must never freeze when chunk unloads"
	return ""


static func _test_15_chunk_unload_freezes_parked_matching_chunk() -> String:
	if not _VehicleMath.should_freeze_when_chunk_unloads(Vector2i(0, 0), Vector2i(0, 0), false):
		return "15 parked motorcycle should freeze when its own chunk unloads"
	if _VehicleMath.should_freeze_when_chunk_unloads(Vector2i(1, 0), Vector2i(0, 0), false):
		return "15 parked motorcycle in another chunk must not freeze"
	return ""


static func _test_16_procedural_vehicle_audio_clips() -> String:
	var bank: Dictionary = _ProceduralSfx.build_bank()
	for k: String in ["engine_idle", "vehicle_mount", "vehicle_dismount", "vehicle_brake"]:
		if not bank.has(k) or not (bank[k] is AudioStreamWAV):
			return "16 missing procedural vehicle audio clip '%s'" % k
	var eng: AudioStreamWAV = bank["engine_idle"] as AudioStreamWAV
	if eng.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		return "16 engine_idle must loop forward"
	return ""


static func _test_17_new_game_default_vehicle_fields() -> String:
	var doc: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370000)
	var vehs: Dictionary = doc["vehicles"] as Dictionary
	if not vehs.has("motorcycle_01"):
		return "17 default new-game save missing motorcycle_01"
	var m: Dictionary = vehs["motorcycle_01"] as Dictionary
	if not bool(m["exists"]) or not bool(m["available"]) or not bool(m["owned"]):
		return "17 starter new-game motorcycle flags mismatch"
	return ""


static func _test_18_v1_to_v2_migration_does_not_invent_ownership() -> String:
	var v1: Dictionary = {
		"metadata": { "save_version": 1, "game_version": "0.5.0", "last_saved_at": 1735000000, "play_time_seconds": 400 },
		"player": { "position": [2.0, 0.2, 4.0], "rotation_y": 0.4, "money": 325, "inventory": { "chai": 1 } },
		"world": { "total_minutes": 600, "day_count": 3, "flags": { "hi": true }, "collected_world_pickups": [], "chunk_deltas": {}, "unlocked_locations": ["loc_bazaar_market"] },
		"npcs": { "npc_ramesh": { "has_talked": true, "interaction_count": 2, "flags": {} } },
		"shops": {},
	}
	var mig: Dictionary = _SaveSchema.migrate(v1)
	if not bool(mig["ok"]) or int(mig["migrated_from"]) != 1:
		return "18 v1 -> v2 migration failed: %s" % str(mig["message"])
	var out: Dictionary = mig["data"] as Dictionary
	if int((out["metadata"] as Dictionary)["save_version"]) != 2:
		return "18 migrated save version must be 2"
	if int((out["player"] as Dictionary)["money"]) != 325:
		return "18 migration overwrote existing player money"
	var moto: Dictionary = (out["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	if not bool(moto["exists"]) or not bool(moto["available"]) or bool(moto["owned"]):
		return "18 v1->v2 migration must separate flags and MUST NOT invent owned=true"
	return ""


static func _test_19_v0_to_v2_migration_preserves_progress_without_ownership() -> String:
	var v0: Dictionary = {
		"version": 0,
		"saved_at": 1700000000,
		"play_time": 90,
		"player_pos": [3.0, 0.2, 5.0],
		"player_yaw": 0.5,
		"money": 180,
		"inventory": { "samosa": 2 },
		"time_minutes": 720,
		"world_state": { "flags": { "legacy_flag": true } },
	}
	var mig: Dictionary = _SaveSchema.migrate(v0)
	if not bool(mig["ok"]) or int(mig["migrated_from"]) != 0:
		return "19 v0 -> v2 migration failed"
	var out: Dictionary = mig["data"] as Dictionary
	var moto: Dictionary = (out["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	if bool(moto["owned"]):
		return "19 v0->v2 migration must NOT invent owned=true"
	if int((out["player"] as Dictionary)["money"]) != 180:
		return "19 v0->v2 migration altered money"
	return ""


static func _test_20_vehicle_validation_rejects_missing_bool_fields() -> String:
	var bad: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370000)
	var moto: Dictionary = (bad["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	moto.erase("owned")
	var chk: Dictionary = _SaveSchema.validate(bad)
	if bool(chk["ok"]):
		return "20 validation must reject vehicle missing 'owned' bool field"
	return ""


static func _test_21_vehicle_position_sanitizer_fallback() -> String:
	var inside_building: Dictionary = _SaveSchema.sanitize_vehicle_position([-18.0, 0.2, -16.0], TEST_VALID_CHUNKS, 96.0)
	var outside: Dictionary = _SaveSchema.sanitize_vehicle_position([500.0, 0.2, 0.0], TEST_VALID_CHUNKS, 96.0)
	var ok_road: Dictionary = _SaveSchema.sanitize_vehicle_position([10.0, 0.2, 2.0], TEST_VALID_CHUNKS, 96.0)
	if not bool(inside_building["used_fallback"]) or not bool(outside["used_fallback"]) or bool(ok_road["used_fallback"]):
		return "21 vehicle position sanitizer fallback behavior wrong"
	if (inside_building["position"] as Vector3) != _SaveSchema.DEFAULT_VEHICLE_POS:
		return "21 vehicle fallback must match DEFAULT_VEHICLE_POS"
	return ""


static func _test_22_save_slot_round_trip_parked_and_riding_snapshot() -> String:
	var st: _SaveStorage = _make_storage()
	var doc: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370100)
	var moto: Dictionary = (doc["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	moto["position"] = [22.0, 0.2, 2.0]
	moto["rotation_y"] = 1.57
	moto["chunk"] = [0, 0]
	(doc["player"] as Dictionary)["position"] = [20.6, 0.2, 2.0] # Safe parked offset
	var wr: Dictionary = st.write_slot_atomic(1, doc)
	if not bool(wr["ok"]):
		return "22 write failed"
	var ld: Dictionary = st.load_slot_with_recovery(1, true)
	if not bool(ld["ok"]):
		return "22 load failed"
	var loaded_moto: Dictionary = ((ld["data"] as Dictionary)["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	if not is_equal_approx(float((loaded_moto["position"] as Array)[0]), 22.0):
		return "22 loaded motorcycle x coordinate mismatch"
	return ""


static func _test_23_save_slot_switching_isolates_vehicle_state() -> String:
	var st: _SaveStorage = _make_storage()
	var slot_a: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370100)
	((slot_a["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary)["position"] = [-8.0, 0.2, 6.0]
	var slot_b: Dictionary = _SaveSchema.build_default_save("0.6.0", 1735370200)
	var mb: Dictionary = (slot_b["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	mb["position"] = [14.0, 0.2, -3.0]
	mb["owned"] = false
	st.write_slot_atomic(1, slot_a)
	st.write_slot_atomic(2, slot_b)
	var la: Dictionary = ((st.load_slot_with_recovery(1, true)["data"] as Dictionary)["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	var lb: Dictionary = ((st.load_slot_with_recovery(2, true)["data"] as Dictionary)["vehicles"] as Dictionary)["motorcycle_01"] as Dictionary
	if not bool(la["owned"]) or bool(lb["owned"]):
		return "23 slot switching bled vehicle ownership state across slots"
	if is_equal_approx(float((la["position"] as Array)[0]), float((lb["position"] as Array)[0])):
		return "23 slot switching bled vehicle position across slots"
	return ""


static func _test_24_future_save_v3_rejected_without_overwrite() -> String:
	var st: _SaveStorage = _make_storage()
	var future_doc: Dictionary = _SaveSchema.build_default_save("0.7.0", 1735370999)
	(future_doc["metadata"] as Dictionary)["save_version"] = 3
	var raw_txt: String = JSON.stringify(future_doc, "\t")
	_write_raw(st.get_slot_path(3), raw_txt)
	var res: Dictionary = st.load_slot_with_recovery(3, true)
	if bool(res["ok"]) or str(res["error_code"]) != "unsupported_future_version":
		return "24 future v3 save must be rejected"
	var wr: Dictionary = st.write_slot_atomic(3, _SaveSchema.build_default_save("0.6.0", 1735371000))
	if bool(wr["ok"]) or _read_raw(st.get_slot_path(3)) != raw_txt:
		return "24 future v3 save must never be overwritten"
	return ""
