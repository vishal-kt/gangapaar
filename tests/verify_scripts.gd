# verify_scripts.gd — Explicit Godot 4.3 GDScript compilation check for all project & test scripts.
# Usage: godot --headless --path . res://tests/verify_scripts.tscn
# Runs inside a normal scene so all 7 project.godot autoloads are registered in GDScript scope.
extends Node

const SCAN_ROOTS: Array[String] = ["res://scripts", "res://tests"]


func _ready() -> void:
	call_deferred("_execute")


func _execute() -> void:
	print("=== Shuklaganj Streets — GDScript Compilation Check (Godot 4.3) ===")
	var start_ms: int = Time.get_ticks_msec()
	var paths: Array[String] = []
	for root_dir: String in SCAN_ROOTS:
		_collect_gd_files(root_dir, paths)
	paths.sort()

	var ok_count: int = 0
	var fail_count: int = 0
	var failures: Array[String] = []

	for path: String in paths:
		var res: Resource = load(path)
		if res == null or not (res is GDScript):
			fail_count += 1
			failures.append("Load failed: %s" % path)
			continue
		var gs: GDScript = res as GDScript
		if not gs.can_instantiate():
			fail_count += 1
			failures.append("Compile failed: %s" % path)
			continue
		ok_count += 1

	for f_msg: String in failures:
		push_error("COMPILE FAIL: " + f_msg)

	var duration_ms: int = Time.get_ticks_msec() - start_ms
	print("Scripts checked: %d | OK: %d | Failed: %d | Duration: %d ms" % [paths.size(), ok_count, fail_count, duration_ms])
	print("CompileResult: %d ok, %d failed" % [ok_count, fail_count])
	get_tree().quit(0 if ok_count > 0 and fail_count == 0 else 1)


func _collect_gd_files(dir_path: String, out_paths: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_gd_files(full, out_paths)
			elif entry.ends_with(".gd"):
				out_paths.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
