# run_tests.gd — Headless Godot 4.3 test runner.
# Usage: godot --headless -s res://tests/run_tests.gd
extends SceneTree

const _TestChunkMath := preload("res://tests/test_chunk_math.gd")
const _TestPhase3Systems := preload("res://tests/test_phase3_systems.gd")
const _TestPhase4Save := preload("res://tests/test_phase4_save.gd")
const _TestPhase5Mobile := preload("res://tests/test_phase5_mobile.gd")
const _TestPhase6Vehicles := preload("res://tests/test_phase6_vehicles.gd")
const _TestPhase65Regression := preload("res://tests/test_phase6_5_regression.gd")
const _TestPhase7RoadNet := preload("res://tests/test_phase7_road_network.gd")
const _TestPhase7Vehicles := preload("res://tests/test_phase7_traffic_vehicles.gd")
const _TestPhase7Stage4 := preload("res://tests/test_phase7_stage4_manager.gd")
const _TestPhase7Stage5 := preload("res://tests/test_phase7_stage5_intersections.gd")
const _TestPhase7Stage6 := preload("res://tests/test_phase7_stage6_pedestrians.gd")
const _TestPhase7Stage7 := preload("res://tests/test_phase7_stage7_player_audio.gd")
const _TestPhase7Stage8 := preload("res://tests/test_phase7_stage8_optimization.gd")
const _TestPhase7Stage9 := preload("res://tests/test_phase7_stage9_integration.gd")


func _init() -> void:
	print("=== Shuklaganj Streets — Headless Static/Logic Tests ===")
	var suites: Array[Dictionary] = [
		{"name": "Phase 2", "res": _TestChunkMath.run_all()},
		{"name": "Phase 3", "res": _TestPhase3Systems.run_all()},
		{"name": "Phase 4", "res": _TestPhase4Save.run_all()},
		{"name": "Phase 5", "res": _TestPhase5Mobile.run_all()},
		{"name": "Phase 6", "res": _TestPhase6Vehicles.run_all()},
		{"name": "Phase 6.5", "res": _TestPhase65Regression.run_all()},
		{"name": "Phase 7.2", "res": _TestPhase7RoadNet.run_all()},
		{"name": "Phase 7.3", "res": _TestPhase7Vehicles.run_all()},
		{"name": "Phase 7.4", "res": _TestPhase7Stage4.run_all()},
		{"name": "Phase 7.5", "res": _TestPhase7Stage5.run_all()},
		{"name": "Phase 7.6", "res": _TestPhase7Stage6.run_all()},
		{"name": "Phase 7.7", "res": _TestPhase7Stage7.run_all()},
		{"name": "Phase 7.8", "res": _TestPhase7Stage8.run_all()},
		{"name": "Phase 7.9", "res": _TestPhase7Stage9.run_all()},
	]

	var passed: int = 0
	var failed: int = 0
	var errors: Array = []
	var summary_parts: Array[String] = []
	for entry: Dictionary in suites:
		var r: Dictionary = entry["res"] as Dictionary
		var p: int = int(r["passed"])
		var f: int = int(r["failed"])
		passed += p
		failed += f
		errors.append_array(r["errors"] as Array)
		summary_parts.append("%s: %d/%d" % [str(entry["name"]), p, p + f])

	for err: Variant in errors:
		push_error("FAIL: " + str(err))

	print("Result: %d passed, %d failed (%s)" % [passed, failed, ", ".join(summary_parts)])
	quit(0 if failed == 0 else 1)
