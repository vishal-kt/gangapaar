# test_phase4_save.gd — Pure headless tests covering all 32 Phase 4 save/load requirements.
# Uses an isolated user://test_saves_phase4 directory and cleans it up before/after execution.
# Zero autoload dependencies so it runs cleanly under: godot --headless -s res://tests/run_tests.gd
class_name TestPhase4Save
extends RefCounted

const _SaveSchema := preload("res://scripts/save/save_schema.gd")
const _SaveStorage := preload("res://scripts/save/save_storage.gd")
const _SaveScheduler := preload("res://scripts/save/save_autosave_scheduler.gd")
const _WorldStateStore := preload("res://scripts/world/world_state_store.gd")
const _NpcController := preload("res://scripts/npcs/npc_controller.gd")
const _NpcSchedule := preload("res://scripts/npcs/npc_schedule.gd")
const _ShopService := preload("res://scripts/economy/shop_service.gd")
const _MathUtils := preload("res://scripts/utils/math_utils.gd")

const TEST_DIR: String = "user://test_saves_phase4"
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
		_test_01_save_creation,
		_test_02_json_serialization_validity,
		_test_03_load_valid_save,
		_test_04_missing_save_handling,
		_test_05_empty_save_handling,
		_test_06_invalid_json_handling,
		_test_07_missing_required_fields,
		_test_08_wrong_data_types,
		_test_09_save_version_validation,
		_test_10_legacy_v0_to_v1_migration,
		_test_11_future_version_rejected_without_overwrite,
		_test_12_temp_file_write_and_cleanup,
		_test_13_backup_file_creation,
		_test_14_backup_recovery_on_corrupt_main,
		_test_15_failure_when_main_and_backup_corrupt,
		_test_16_previous_valid_save_preserved_on_failed_write,
		_test_17_player_position_restoration,
		_test_18_safe_fallback_spawn_handling,
		_test_19_world_state_store_round_trip,
		_test_20_chunk_aware_restoration_target,
		_test_21_npc_stable_id_persistent_state,
		_test_22_pooled_npc_reset_before_restore,
		_test_23_npc_dialogue_state_reset,
		_test_24_npc_schedule_recalculation_for_saved_time,
		_test_25_shop_balance_restoration,
		_test_26_shop_inventory_restoration,
		_test_27_settings_isolation_from_gameplay_saves,
		_test_28_clean_state_skips_autosave,
		_test_29_autosave_debounce_behavior,
		_test_30_overlapping_save_guard,
		_test_31_dirty_cleared_after_successful_save,
		_test_32_dirty_retained_after_failed_save,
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


static func _make_sample_save(money: int = 250, x: float = 4.0, z: float = 12.0, mins: int = 540) -> Dictionary:
	var doc: Dictionary = _SaveSchema.build_default_save("0.4.0", 1735370000)
	var player: Dictionary = doc["player"] as Dictionary
	player["position"] = [x, 0.25, z]
	player["rotation_y"] = 1.25
	player["money"] = money
	player["inventory"] = { "chai": 2, "samosa": 3 }
	var world: Dictionary = doc["world"] as Dictionary
	world["total_minutes"] = mins
	world["day_count"] = 2
	world["flags"] = { "met_dhaba": true }
	world["collected_world_pickups"] = ["pickup_01"]
	world["chunk_deltas"] = { "0_0": { "door_open": true } }
	world["unlocked_locations"] = ["loc_bazaar_market", "loc_ghat_lane"]
	doc["npcs"] = {
		"npc_ramesh": { "has_talked": true, "interaction_count": 3, "flags": { "greeted": true } },
	}
	return doc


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


# --- 1..11: Schema, Serialization, Validation, Migration ---

static func _test_01_save_creation() -> String:
	var st: _SaveStorage = _make_storage()
	var res: Dictionary = st.write_slot_atomic(1, _make_sample_save())
	if not bool(res["ok"]):
		return "01 save creation failed: %s" % str(res["message"])
	if not FileAccess.file_exists(st.get_slot_path(1)):
		return "01 main save file not created"
	return ""


static func _test_02_json_serialization_validity() -> String:
	var st: _SaveStorage = _make_storage()
	var res: Dictionary = st.write_slot_atomic(1, _make_sample_save())
	if not bool(res["ok"]):
		return "02 write failed"
	var text: String = _read_raw(st.get_slot_path(1))
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return "02 written save is not valid JSON object"
	if _SaveSchema.is_json_safe({ "bad": Vector3.ZERO }):
		return "02 Vector3 should not be marked JSON-safe"
	return ""


static func _test_03_load_valid_save() -> String:
	var st: _SaveStorage = _make_storage()
	st.write_slot_atomic(2, _make_sample_save(420, 8.0, -5.0, 615))
	var loaded: Dictionary = st.load_slot_with_recovery(2, true)
	if not bool(loaded["ok"]) or bool(loaded["recovered_from_backup"]):
		return "03 expected clean load of slot 2"
	var data: Dictionary = loaded["data"] as Dictionary
	var player: Dictionary = data["player"] as Dictionary
	if int(player["money"]) != 420:
		return "03 money mismatch on load"
	return ""


static func _test_04_missing_save_handling() -> String:
	var st: _SaveStorage = _make_storage()
	var loaded: Dictionary = st.load_slot_with_recovery(3, true)
	if bool(loaded["ok"]) or str(loaded["error_code"]) != "missing_save":
		return "04 expected missing_save error"
	return ""


static func _test_05_empty_save_handling() -> String:
	var st: _SaveStorage = _make_storage()
	_write_raw(st.get_slot_path(1), "   \n\t ")
	var loaded: Dictionary = st.load_slot_with_recovery(1, true)
	if bool(loaded["ok"]) or str(loaded["error_code"]) != "empty_save":
		return "05 expected empty_save error, got %s" % str(loaded["error_code"])
	return ""


static func _test_06_invalid_json_handling() -> String:
	var st: _SaveStorage = _make_storage()
	_write_raw(st.get_slot_path(1), "{broken json!!!")
	var loaded: Dictionary = st.load_slot_with_recovery(1, true)
	if bool(loaded["ok"]) or str(loaded["error_code"]) != "invalid_json":
		return "06 expected invalid_json error, got %s" % str(loaded["error_code"])
	return ""


static func _test_07_missing_required_fields() -> String:
	var bad: Dictionary = _make_sample_save()
	bad.erase("world")
	var chk: Dictionary = _SaveSchema.validate(bad)
	if bool(chk["ok"]) or str(chk["error_code"]) != "missing_section":
		return "07 missing 'world' section should fail validation"
	return ""


static func _test_08_wrong_data_types() -> String:
	var bad: Dictionary = _make_sample_save()
	var player: Dictionary = bad["player"] as Dictionary
	player["money"] = "rich"
	var chk: Dictionary = _SaveSchema.validate(bad)
	if bool(chk["ok"]) or str(chk["error_code"]) != "invalid_type":
		return "08 non-integer money should fail validation"
	return ""


static func _test_09_save_version_validation() -> String:
	var bad: Dictionary = _make_sample_save()
	var meta: Dictionary = bad["metadata"] as Dictionary
	meta["save_version"] = -3
	var chk: Dictionary = _SaveSchema.migrate(bad)
	if bool(chk["ok"]) or str(chk["error_code"]) != "invalid_version":
		return "09 negative version should be rejected"
	return ""


static func _test_10_legacy_v0_to_v1_migration() -> String:
	var legacy: Dictionary = {
		"version": 0,
		"saved_at": 1700000000,
		"play_time": 120,
		"player_pos": [3.0, 0.2, 5.0],
		"player_yaw": 0.5,
		"money": 180,
		"inventory": { "chai": 1 },
		"time_minutes": 720,
		"world_state": { "flags": { "legacy_flag": true } },
	}
	var mig: Dictionary = _SaveSchema.migrate(legacy)
	if not bool(mig["ok"]) or int(mig["migrated_from"]) != 0:
		return "10 v0 migration failed: %s" % str(mig["message"])
	var out: Dictionary = mig["data"] as Dictionary
	var meta: Dictionary = out["metadata"] as Dictionary
	if int(meta["save_version"]) != _SaveSchema.SAVE_VERSION:
		return "10 migrated save_version should be %d" % _SaveSchema.SAVE_VERSION
	return ""


static func _test_11_future_version_rejected_without_overwrite() -> String:
	var st: _SaveStorage = _make_storage()
	var future_doc: Dictionary = _make_sample_save()
	var meta: Dictionary = future_doc["metadata"] as Dictionary
	meta["save_version"] = _SaveSchema.SAVE_VERSION + 5
	var future_text: String = JSON.stringify(future_doc, "\t")
	_write_raw(st.get_slot_path(1), future_text)

	var load_res: Dictionary = st.load_slot_with_recovery(1, true)
	if bool(load_res["ok"]) or str(load_res["error_code"]) != "unsupported_future_version":
		return "11 future version should be rejected on load"

	var write_res: Dictionary = st.write_slot_atomic(1, _make_sample_save())
	if bool(write_res["ok"]) or str(write_res["error_code"]) != "unsupported_future_version":
		return "11 write must refuse overwriting future version"

	if _read_raw(st.get_slot_path(1)) != future_text:
		return "11 future version save file was altered"
	return ""


# --- 12..16: Atomic Write Safety & Backup Recovery ---

static func _test_12_temp_file_write_and_cleanup() -> String:
	var st: _SaveStorage = _make_storage()
	var res: Dictionary = st.write_slot_atomic(1, _make_sample_save())
	if not bool(res["ok"]):
		return "12 save failed"
	if FileAccess.file_exists(st.get_tmp_path(1)):
		return "12 temporary .tmp file was not cleaned up after successful write"
	return ""


static func _test_13_backup_file_creation() -> String:
	var st: _SaveStorage = _make_storage()
	st.write_slot_atomic(1, _make_sample_save(100))
	st.write_slot_atomic(1, _make_sample_save(300))
	if not FileAccess.file_exists(st.get_bak_path(1)):
		return "13 .bak file was not created when overwriting valid save"
	var bak_check: Dictionary = _SaveSchema.validate(JSON.parse_string(_read_raw(st.get_bak_path(1))))
	if not bool(bak_check["ok"]):
		return "13 .bak file failed schema validation"
	return ""


static func _test_14_backup_recovery_on_corrupt_main() -> String:
	var st: _SaveStorage = _make_storage()
	st.write_slot_atomic(1, _make_sample_save(275))
	st.write_slot_atomic(1, _make_sample_save(500))
	_write_raw(st.get_slot_path(1), "{corrupted_main")

	var loaded: Dictionary = st.load_slot_with_recovery(1, true)
	if not bool(loaded["ok"]) or not bool(loaded["recovered_from_backup"]):
		return "14 expected backup recovery when main save is corrupted"
	if not FileAccess.file_exists(st.get_corrupt_path(1)):
		return "14 corrupt main file was not preserved as .corrupt"
	var data: Dictionary = loaded["data"] as Dictionary
	var player: Dictionary = data["player"] as Dictionary
	if int(player["money"]) != 275:
		return "14 recovered backup did not hold previous valid state (275)"
	return ""


static func _test_15_failure_when_main_and_backup_corrupt() -> String:
	var st: _SaveStorage = _make_storage()
	_write_raw(st.get_slot_path(1), "{bad_main")
	_write_raw(st.get_bak_path(1), "{bad_bak")
	var loaded: Dictionary = st.load_slot_with_recovery(1, true)
	if bool(loaded["ok"]) or str(loaded["error_code"]) != "all_copies_corrupt":
		return "15 expected all_copies_corrupt, got %s" % str(loaded["error_code"])
	return ""


static func _test_16_previous_valid_save_preserved_on_failed_write() -> String:
	var st: _SaveStorage = _make_storage()
	st.write_slot_atomic(1, _make_sample_save(350))
	var invalid_payload: Dictionary = _make_sample_save(999)
	(invalid_payload["player"] as Dictionary)["position"] = [NAN, 0.2, 0.0]
	var fail_res: Dictionary = st.write_slot_atomic(1, invalid_payload)
	if bool(fail_res["ok"]):
		return "16 invalid NAN write should have failed"
	var loaded: Dictionary = st.load_slot_with_recovery(1, true)
	if not bool(loaded["ok"]) or int(((loaded["data"] as Dictionary)["player"] as Dictionary)["money"]) != 350:
		return "16 previous valid save (350) was not preserved after failed write"
	return ""


# --- 17..20: Player Position, Fallback Spawn, WorldStateStore, Chunk Coord ---

static func _test_17_player_position_restoration() -> String:
	var chk: Dictionary = _SaveSchema.sanitize_player_position([12.5, 0.4, -3.5], TEST_VALID_CHUNKS, 96.0)
	if bool(chk["used_fallback"]):
		return "17 valid road coordinate should not trigger fallback"
	var pos: Vector3 = chk["position"] as Vector3
	if not is_equal_approx(pos.x, 12.5) or not is_equal_approx(pos.z, -3.5):
		return "17 restored position mismatch"
	return ""


static func _test_18_safe_fallback_spawn_handling() -> String:
	var out_of_world: Dictionary = _SaveSchema.sanitize_player_position([9999.0, 0.2, 0.0], TEST_VALID_CHUNKS, 96.0)
	var inside_dhaba: Dictionary = _SaveSchema.sanitize_player_position([-18.0, 0.2, -16.0], TEST_VALID_CHUNKS, 96.0)
	var bad_y: Dictionary = _SaveSchema.sanitize_player_position([0.0, -50.0, 0.0], TEST_VALID_CHUNKS, 96.0)
	if not bool(out_of_world["used_fallback"]) or not bool(inside_dhaba["used_fallback"]) or not bool(bad_y["used_fallback"]):
		return "18 invalid coordinates must fall back to safe spawn"
	if (inside_dhaba["position"] as Vector3) != _SaveSchema.DEFAULT_SPAWN_POS:
		return "18 fallback position should equal DEFAULT_SPAWN_POS"
	return ""


static func _test_19_world_state_store_round_trip() -> String:
	var ws_a: _WorldStateStore = _WorldStateStore.new()
	ws_a.set_flag(&"gate_open", true)
	ws_a.mark_collected("coin_01")
	ws_a.set_chunk_value(Vector2i(1, 0), "vendor_state", "closed")
	ws_a.unlock_location("loc_temple")
	var snap: Dictionary = ws_a.to_dict()
	ws_a.free()

	var ws_b: _WorldStateStore = _WorldStateStore.new()
	ws_b.from_dict(snap)
	var ok: bool = (
		bool(ws_b.get_flag(&"gate_open", false))
		and ws_b.is_collected("coin_01")
		and str(ws_b.get_chunk_value(Vector2i(1, 0), "vendor_state", "")) == "closed"
		and ws_b.is_location_unlocked("loc_temple")
	)
	ws_b.free()
	if not ok:
		return "19 WorldStateStore round-trip lost delta or unlocked location"
	return ""


static func _test_20_chunk_aware_restoration_target() -> String:
	var saved_pos: Vector3 = Vector3(110.0, 0.2, -100.0)
	var target_chunk: Vector2i = _MathUtils.world_to_chunk(saved_pos, 96.0)
	if target_chunk != Vector2i(1, -1):
		return "20 expected chunk (1, -1), got %s" % str(target_chunk)
	return ""


# --- 21..26: NPC Pool Safety, Dialogue Reset, Schedules, Shop Economy ---

static func _test_21_npc_stable_id_persistent_state() -> String:
	var npc: _NpcController = _NpcController.new()
	npc.npc_id = "npc_ramesh"
	npc.apply_persistent_state({ "has_talked": true, "interaction_count": 4, "flags": { "friend": true } })
	var state: Dictionary = npc.get_persistent_state()
	npc.free()
	if not bool(state["has_talked"]) or int(state["interaction_count"]) != 4:
		return "21 NPC persistent state mismatch"
	return ""


static func _test_22_pooled_npc_reset_before_restore() -> String:
	var npc: _NpcController = _NpcController.new()
	npc.npc_id = "npc_old"
	npc.has_talked = true
	npc.interaction_count = 7
	npc.deactivate_to_pool()
	if npc.has_talked or npc.interaction_count != 0:
		npc.free()
		return "22 deactivate_to_pool must clear persistent fields before reuse"
	npc.apply_persistent_state({ "has_talked": true, "interaction_count": 1, "flags": {} })
	var fresh: Dictionary = npc.get_persistent_state()
	npc.free()
	if int(fresh["interaction_count"]) != 1:
		return "22 old identity count bled into reused NPC"
	return ""


static func _test_23_npc_dialogue_state_reset() -> String:
	var npc: _NpcController = _NpcController.new()
	npc.current_state = _NpcController.NpcState.TALK
	npc.deactivate_to_pool()
	var reset_ok: bool = (npc.current_state == _NpcController.NpcState.IDLE)
	npc.free()
	if not reset_ok:
		return "23 pooled reset must leave TALK state and return to IDLE"
	return ""


static func _test_24_npc_schedule_recalculation_for_saved_time() -> String:
	var schedule: Array = [
		{ "start_hour": 6, "end_hour": 14, "mode": "patrol", "offset": [4.0, 0.0] },
		{ "start_hour": 21, "end_hour": 6, "mode": "wait", "offset": [0.0, -2.0] },
	]
	var morning: Dictionary = _NpcSchedule.evaluate_block(schedule, 9)
	var night: Dictionary = _NpcSchedule.evaluate_block(schedule, 23)
	if str(morning["mode"]) != "patrol" or str(night["mode"]) != "wait":
		return "24 schedule did not recalculate cleanly across saved hours"
	return ""


static func _test_25_shop_balance_restoration() -> String:
	var shop: _ShopService = _ShopService.new()
	shop.from_dict({ "money": 175, "inventory": {} })
	var ok: bool = (shop.money == 175)
	shop.free()
	if not ok:
		return "25 ShopService balance did not restore to 175"
	return ""


static func _test_26_shop_inventory_restoration() -> String:
	var shop: _ShopService = _ShopService.new()
	shop.from_dict({ "money": 90, "inventory": { "chai": 3, "invalid_neg": -2, "": 5 } })
	var ok: bool = (shop.get_item_quantity("chai") == 3 and shop.get_item_quantity("invalid_neg") == 0)
	shop.free()
	if not ok:
		return "26 ShopService inventory did not restore or sanitize cleanly"
	return ""


# --- 27..32: Settings Isolation, Autosave Scheduler, Overlap Guard, Dirty State ---

static func _test_27_settings_isolation_from_gameplay_saves() -> String:
	var doc: Dictionary = _make_sample_save()
	for forbidden_key: String in ["settings", "graphics_tier", "camera_sensitivity", "control_opacity"]:
		if doc.has(forbidden_key):
			return "27 gameplay save must not embed global setting '%s'" % forbidden_key
	return ""


static func _test_28_clean_state_skips_autosave() -> String:
	var sched: _SaveScheduler = _SaveScheduler.new()
	sched.begin_session()
	sched.mark_save_finished(true) # Now clean
	if sched.poll_autosave(300.0, true):
		return "28 clean session must not trigger autosave"
	return ""


static func _test_29_autosave_debounce_behavior() -> String:
	var sched: _SaveScheduler = _SaveScheduler.new()
	sched.begin_session()
	sched.mark_save_finished(true)
	sched.mark_dirty(true)
	if sched.poll_autosave(1.0, true):
		return "29 autosave fired before debounce elapsed"
	# Another rapid change resets debounce window.
	sched.mark_dirty(true)
	if sched.poll_autosave(2.0, true):
		return "29 debounce window did not reset on subsequent change"
	if not sched.poll_autosave(1.5, true):
		return "29 autosave did not fire once debounce window completed"
	return ""


static func _test_30_overlapping_save_guard() -> String:
	var sched: _SaveScheduler = _SaveScheduler.new()
	sched.begin_session()
	if not sched.mark_save_started():
		return "30 first save should be allowed"
	if sched.mark_save_started():
		return "30 overlapping second save must be blocked"
	if sched.mark_load_started():
		return "30 overlapping load during save must be blocked"
	if sched.poll_autosave(300.0, true):
		return "30 autosave must not fire while save is already active"
	sched.mark_save_finished(true)
	return ""


static func _test_31_dirty_cleared_after_successful_save() -> String:
	var sched: _SaveScheduler = _SaveScheduler.new()
	sched.begin_session()
	sched.mark_dirty(true)
	sched.mark_save_started()
	sched.mark_save_finished(true)
	if sched.is_dirty or sched.is_debounced_pending():
		return "31 dirty flag and debounce must clear on successful save"
	return ""


static func _test_32_dirty_retained_after_failed_save() -> String:
	var sched: _SaveScheduler = _SaveScheduler.new()
	sched.begin_session()
	sched.mark_dirty(false)
	sched.mark_save_started()
	sched.mark_save_finished(false)
	if not sched.is_dirty:
		return "32 dirty flag must remain set after failed save"
	return ""
