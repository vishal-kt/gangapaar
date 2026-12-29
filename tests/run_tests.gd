# run_tests.gd — Headless Godot 4.3 SceneTree test runner entry point.
# Recommended usage (initializes all project.godot autoloads):
#   godot --headless --path . res://tests/run_tests.tscn
# Fallback script mode (always fails cleanly without hanging if autoloads are unavailable):
#   godot --headless -s res://tests/run_tests.gd
extends SceneTree

const _RUNNER_PATH: String = "res://tests/test_suite_runner.gd"


func _init() -> void:
	# Defer execution to _initialize() so SceneTree bootstrap finishes cleanly.
	pass


func _initialize() -> void:
	var runner_res: Resource = load(_RUNNER_PATH)
	if runner_res == null or not (runner_res is GDScript):
		push_error("FAIL: Could not load %s" % _RUNNER_PATH)
		print("Result: 0 passed, 1 failed, 0 skipped (runner load error)")
		quit(1)
		return
	var runner_script: GDScript = runner_res as GDScript
	if not runner_script.can_instantiate():
		push_error("FAIL: Failed to compile %s" % _RUNNER_PATH)
		print("Result: 0 passed, 1 failed, 0 skipped (runner compile error)")
		quit(1)
		return
	var result: Dictionary = runner_script.call("run_all_suites", root) as Dictionary
	var ok: bool = bool(result.get("ok", false))
	quit(0 if ok else 1)
