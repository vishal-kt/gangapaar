# run_tests_scene.gd — Scene-based headless test entry point (Godot 4.3-stable).
# Usage: godot --headless --path . res://tests/run_tests.tscn
# Boots the full project SceneTree so all 7 project.godot autoloads are initialized before tests run.
extends Node

const _RUNNER_PATH: String = "res://tests/test_suite_runner.gd"


func _ready() -> void:
	call_deferred("_execute")


func _execute() -> void:
	var runner_res: Resource = load(_RUNNER_PATH)
	if runner_res == null or not (runner_res is GDScript):
		push_error("FAIL: Could not load %s" % _RUNNER_PATH)
		print("Result: 0 passed, 1 failed, 0 skipped (runner load error)")
		get_tree().quit(1)
		return
	var runner_script: GDScript = runner_res as GDScript
	if not runner_script.can_instantiate():
		push_error("FAIL: Failed to compile %s" % _RUNNER_PATH)
		print("Result: 0 passed, 1 failed, 0 skipped (runner compile error)")
		get_tree().quit(1)
		return
	var result: Dictionary = runner_script.call("run_all_suites", get_tree().root) as Dictionary
	var ok: bool = bool(result.get("ok", false))
	get_tree().quit(0 if ok else 1)
