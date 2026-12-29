# test_suite_runner.gd — Shared fail-fast test suite loader & executor (Godot 4.3-stable).
# Uses dynamic load() so parse/compile errors are caught and reported instead of hanging.
# Tracks passed, failed, skipped, and unloaded suites explicitly; never fakes passing results.
extends RefCounted

const REQUIRED_AUTOLOADS: Array[String] = [
	"EventBus",
	"SettingsManager",
	"DataRegistry",
	"InputManager",
	"GameManager",
	"SaveManager",
	"AudioManager",
]

const SUITES: Array[Dictionary] = [
	{"name": "Phase 2", "path": "res://tests/test_chunk_math.gd"},
	{"name": "Phase 3", "path": "res://tests/test_phase3_systems.gd"},
	{"name": "Phase 4", "path": "res://tests/test_phase4_save.gd"},
	{"name": "Phase 5", "path": "res://tests/test_phase5_mobile.gd"},
	{"name": "Phase 6", "path": "res://tests/test_phase6_vehicles.gd"},
	{"name": "Phase 6.5", "path": "res://tests/test_phase6_5_regression.gd"},
	{"name": "Phase 7.2", "path": "res://tests/test_phase7_road_network.gd"},
	{"name": "Phase 7.3", "path": "res://tests/test_phase7_traffic_vehicles.gd"},
	{"name": "Phase 7.4", "path": "res://tests/test_phase7_stage4_manager.gd"},
	{"name": "Phase 7.5", "path": "res://tests/test_phase7_stage5_intersections.gd"},
	{"name": "Phase 7.6", "path": "res://tests/test_phase7_stage6_pedestrians.gd"},
	{"name": "Phase 7.7", "path": "res://tests/test_phase7_stage7_player_audio.gd"},
	{"name": "Phase 7.8", "path": "res://tests/test_phase7_stage8_optimization.gd"},
	{"name": "Phase 7.9", "path": "res://tests/test_phase7_stage9_integration.gd"},
]


static func get_missing_autoloads(root_node: Window) -> Array[String]:
	var missing: Array[String] = []
	if root_node == null:
		missing.assign(REQUIRED_AUTOLOADS)
		return missing
	for autoload_name: String in REQUIRED_AUTOLOADS:
		if root_node.get_node_or_null(NodePath(autoload_name)) == null:
			missing.append(autoload_name)
	return missing


static func _has_run_all_method(script: GDScript) -> bool:
	for method_info: Dictionary in script.get_script_method_list():
		if str(method_info.get("name", "")) == "run_all":
			return true
	return false


static func run_all_suites(root_node: Window) -> Dictionary:
	print("=== Shuklaganj Streets — Headless Automated Test Suite ===")
	var start_ms: int = Time.get_ticks_msec()

	var missing_autoloads: Array[String] = get_missing_autoloads(root_node)
	if not missing_autoloads.is_empty():
		var msg: String = "Missing project autoloads: %s. Run with: godot --headless --path . res://tests/run_tests.tscn" % ", ".join(missing_autoloads)
		push_error("FAIL: " + msg)
		print("Result: 0 passed, 1 failed, %d skipped (Suites loaded: 0/%d — autoload bootstrap required)" % [SUITES.size(), SUITES.size()])
		return {
			"ok": false,
			"passed": 0,
			"failed": 1,
			"skipped": SUITES.size(),
			"suites_loaded": 0,
			"suites_total": SUITES.size(),
			"unloaded_suites": [],
			"errors": [msg],
			"duration_ms": Time.get_ticks_msec() - start_ms,
		}

	# Phase 1: Pre-flight load and compile check for every required suite before running any test.
	var loaded_suites: Array[Dictionary] = []
	var unloaded_suites: Array[String] = []
	var load_errors: Array[String] = []

	for entry: Dictionary in SUITES:
		var suite_name: String = str(entry["name"])
		var suite_path: String = str(entry["path"])
		if not FileAccess.file_exists(suite_path):
			unloaded_suites.append(suite_name)
			load_errors.append("Missing suite file: %s (%s)" % [suite_name, suite_path])
			continue
		var res: Resource = load(suite_path)
		if res == null or not (res is GDScript):
			unloaded_suites.append(suite_name)
			load_errors.append("Failed to load suite script: %s (%s)" % [suite_name, suite_path])
			continue
		var gs: GDScript = res as GDScript
		if not gs.can_instantiate():
			unloaded_suites.append(suite_name)
			load_errors.append("Suite script failed to compile: %s (%s)" % [suite_name, suite_path])
			continue
		if not _has_run_all_method(gs):
			unloaded_suites.append(suite_name)
			load_errors.append("Suite script missing static run_all(): %s (%s)" % [suite_name, suite_path])
			continue
		loaded_suites.append({"name": suite_name, "path": suite_path, "script": gs})

	if not unloaded_suites.is_empty():
		for err: String in load_errors:
			push_error("FAIL: " + err)
		var duration_fail_ms: int = Time.get_ticks_msec() - start_ms
		print("STOP: %d of %d test suites failed to load/compile; aborting test execution." % [unloaded_suites.size(), SUITES.size()])
		print("Result: 0 passed, %d failed, %d skipped (Suites loaded: %d/%d, duration: %d ms)" % [
			unloaded_suites.size(),
			loaded_suites.size(),
			loaded_suites.size(),
			SUITES.size(),
			duration_fail_ms,
		])
		return {
			"ok": false,
			"passed": 0,
			"failed": unloaded_suites.size(),
			"skipped": loaded_suites.size(),
			"suites_loaded": loaded_suites.size(),
			"suites_total": SUITES.size(),
			"unloaded_suites": unloaded_suites,
			"errors": load_errors,
			"duration_ms": duration_fail_ms,
		}

	# Phase 2: Execute all verified suites in order.
	var passed: int = 0
	var failed: int = 0
	var skipped: int = 0
	var errors: Array[String] = []
	var summary_parts: Array[String] = []

	for item: Dictionary in loaded_suites:
		var suite_name: String = str(item["name"])
		var gs: GDScript = item["script"] as GDScript
		var raw_result: Variant = gs.call("run_all")
		if not (raw_result is Dictionary):
			failed += 1
			errors.append("%s: run_all() returned invalid result (expected Dictionary)" % suite_name)
			summary_parts.append("%s: ERROR" % suite_name)
			continue
		var r: Dictionary = raw_result as Dictionary
		var p: int = int(r.get("passed", 0))
		var f: int = int(r.get("failed", 0))
		var s: int = int(r.get("skipped", 0))
		if p == 0 and f == 0 and s == 0:
			failed += 1
			errors.append("%s: executed 0 tests" % suite_name)
			summary_parts.append("%s: 0/0 (ERROR)" % suite_name)
			continue
		passed += p
		failed += f
		skipped += s
		var suite_errors: Variant = r.get("errors", [])
		if suite_errors is Array:
			for e: Variant in (suite_errors as Array):
				errors.append(str(e))
		if s > 0:
			summary_parts.append("%s: %d/%d (%d skipped)" % [suite_name, p, p + f + s, s])
		else:
			summary_parts.append("%s: %d/%d" % [suite_name, p, p + f])

	for err_msg: String in errors:
		push_error("FAIL: " + err_msg)

	var duration_ms: int = Time.get_ticks_msec() - start_ms
	print("Suites loaded: %d/%d | Duration: %d ms" % [loaded_suites.size(), SUITES.size(), duration_ms])
	print("Result: %d passed, %d failed, %d skipped (%s)" % [passed, failed, skipped, ", ".join(summary_parts)])

	var ok: bool = passed > 0 and failed == 0 and skipped == 0 and loaded_suites.size() == SUITES.size()
	return {
		"ok": ok,
		"passed": passed,
		"failed": failed,
		"skipped": skipped,
		"suites_loaded": loaded_suites.size(),
		"suites_total": SUITES.size(),
		"unloaded_suites": [],
		"errors": errors,
		"duration_ms": duration_ms,
	}
