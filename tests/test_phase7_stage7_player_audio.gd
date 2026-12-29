# test_phase7_stage7_player_audio.gd — Focused Phase 7 Stage 7 checks (12 checks).
# Covers player walking/riding/parked bike protection, following distance, braking,
# pause/dialogue/shop gating, audio pool voice cap & cleanup, camera/mask preservation.
extends RefCounted

const _PlayerBikePath: String = "res://scenes/vehicles/motorcycle.tscn"
const _PlayerPath: String = "res://scenes/player/player.tscn"
const _GameManagerScript := preload("res://scripts/managers/game_manager.gd")


static func run_all() -> Dictionary:
	var state: Dictionary = {"passed": 0, "failed": 0, "errors": []}
	_test_01_player_walking_ahead_stops(state)
	_test_02_player_walking_ahead_slows(state)
	_test_03_adjacent_lane_does_not_block(state)
	_test_04_parked_player_motorcycle_protected(state)
	_test_05_following_distance_behind_ai_vehicle(state)
	_test_06_behind_vehicle_ignored(state)
	_test_07_pause_and_menu_states_halt_traffic(state)
	_test_08_dialogue_and_shop_flagged_overlay(state)
	_test_09_audio_pool_bounded_to_two_voices(state)
	_test_10_audio_pool_stops_on_suspend_or_empty(state)
	_test_11_player_motorcycle_collision_unchanged(state)
	_test_12_player_collision_mask_unchanged(state)
	return state


static func _assert(state: Dictionary, cond: bool, label: String) -> void:
	if cond:
		state["passed"] = int(state["passed"]) + 1
	else:
		state["failed"] = int(state["failed"]) + 1
		(state["errors"] as Array).append("Phase7.7: " + label)


static func _load_text(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var txt: String = f.get_as_text()
	f.close()
	return txt


static func _test_01_player_walking_ahead_stops(state: Dictionary) -> void:
	var empty_others: Array[Vector3] = []
	var res: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(Vector3(0, 0, -1.9), "eb", "car", true, Vector3(3.5, 0, -1.9), false, Vector3.ZERO, empty_others)
	_assert(state, str(res["action"]) == "STOP" and float(res["speed_scale"]) == 0.0, "01 AI stops safely for player directly ahead")


static func _test_02_player_walking_ahead_slows(state: Dictionary) -> void:
	var empty_others: Array[Vector3] = []
	var res: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(Vector3(0, 0, -1.9), "eb", "car", true, Vector3(8.5, 0, -1.9), false, Vector3.ZERO, empty_others)
	_assert(state, str(res["action"]) == "SLOW" and float(res["speed_scale"]) > 0.0 and float(res["speed_scale"]) < 1.0, "02 AI slows smoothly when approaching player")


static func _test_03_adjacent_lane_does_not_block(state: Dictionary) -> void:
	var empty_others: Array[Vector3] = []
	var res: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(Vector3(0, 0, -1.9), "eb", "motorcycle", true, Vector3(4.0, 0, 1.9), false, Vector3.ZERO, empty_others)
	_assert(state, str(res["action"]) == "CRUISE" and float(res["speed_scale"]) == 1.0, "03 player in opposite Indian LHT lane does not stop AI")


static func _test_04_parked_player_motorcycle_protected(state: Dictionary) -> void:
	var empty_others: Array[Vector3] = []
	var res: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(Vector3(0, 0, -1.9), "eb", "car", false, Vector3.ZERO, true, Vector3(4.0, 0, -1.9), empty_others)
	_assert(state, str(res["action"]) == "STOP" and str(res["reason"]) == "player_bike_ahead_stop", "04 parked player motorcycle triggers protective AI stop")


static func _test_05_following_distance_behind_ai_vehicle(state: Dictionary) -> void:
	var others: Array[Vector3] = [Vector3(4.2, 0, -1.9)]
	var res: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(Vector3(0, 0, -1.9), "eb", "car", false, Vector3.ZERO, false, Vector3.ZERO, others)
	_assert(state, str(res["action"]) == "STOP" and str(res["reason"]) == "vehicle_ahead_stop", "05 AI maintains safe following distance behind lead vehicle")


static func _test_06_behind_vehicle_ignored(state: Dictionary) -> void:
	var others: Array[Vector3] = [Vector3(-4.0, 0, -1.9)]
	var res: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(Vector3(0, 0, -1.9), "eb", "car", true, Vector3(-5.0, 0, -1.9), false, Vector3.ZERO, others)
	_assert(state, str(res["action"]) == "CRUISE", "06 obstacles behind AI vehicle do not cause unnecessary braking")


static func _test_07_pause_and_menu_states_halt_traffic(state: Dictionary) -> void:
	var ok: bool = (
		TrafficPlayerAwareness.is_state_paused_for_traffic(_GameManagerScript.GameState.BOOT)
		and TrafficPlayerAwareness.is_state_paused_for_traffic(_GameManagerScript.GameState.MAIN_MENU)
		and TrafficPlayerAwareness.is_state_paused_for_traffic(_GameManagerScript.GameState.LOADING)
		and TrafficPlayerAwareness.is_state_paused_for_traffic(_GameManagerScript.GameState.PAUSED)
		and not TrafficPlayerAwareness.is_state_paused_for_traffic(_GameManagerScript.GameState.PLAYING)
		and not TrafficPlayerAwareness.is_state_paused_for_traffic(_GameManagerScript.GameState.RIDING)
	)
	_assert(state, ok, "07 pause and menu states halt simulation while PLAYING and RIDING run")


static func _test_08_dialogue_and_shop_flagged_overlay(state: Dictionary) -> void:
	var ok: bool = (
		TrafficPlayerAwareness.is_state_interactive_overlay(_GameManagerScript.GameState.DIALOGUE)
		and TrafficPlayerAwareness.is_state_interactive_overlay(_GameManagerScript.GameState.SHOP)
		and not TrafficPlayerAwareness.is_state_interactive_overlay(_GameManagerScript.GameState.PLAYING)
	)
	_assert(state, ok, "08 DIALOGUE and SHOP recognized as interactive overlays")


static func _test_09_audio_pool_bounded_to_two_voices(state: Dictionary) -> void:
	var ap: TrafficAudioPool = TrafficAudioPool.new()
	var ok: bool = ap.get_max_voices() == 2 and ap.get_active_voice_count() == 0
	ap.free()
	_assert(state, ok, "09 shared TrafficAudioPool caps voices at 2")


static func _test_10_audio_pool_stops_on_suspend_or_empty(state: Dictionary) -> void:
	var ap: TrafficAudioPool = TrafficAudioPool.new()
	ap.set_suspended(true)
	var empty: Array[TrafficVehicleBase] = []
	ap.update_nearest_vehicles(Vector3.ZERO, empty)
	var ok: bool = ap.get_active_voice_count() == 0
	ap.free()
	_assert(state, ok, "10 TrafficAudioPool stops voices cleanly on suspend or empty traffic")


static func _test_11_player_motorcycle_collision_unchanged(state: Dictionary) -> void:
	var txt: String = _load_text(_PlayerBikePath)
	_assert(state, txt.contains("collision_layer = 8") and txt.contains("collision_mask = 21"), "11 player motorcycle collision mask remains 21 untouched")


static func _test_12_player_collision_mask_unchanged(state: Dictionary) -> void:
	var txt: String = _load_text(_PlayerPath)
	_assert(state, txt.contains("collision_layer = 2") and txt.contains("collision_mask = 29"), "12 player collision mask remains 29 untouched")
