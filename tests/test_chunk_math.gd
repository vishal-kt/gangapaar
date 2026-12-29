# test_chunk_math.gd — Pure-logic verification suite for chunk math, hysteresis, WorldStateStore, and JSON manifests.
class_name TestChunkMath
extends RefCounted

const _MathUtils := preload("res://scripts/utils/math_utils.gd")
const _JsonLoader := preload("res://scripts/utils/json_loader.gd")
const _WorldStateStore := preload("res://scripts/world/world_state_store.gd")


static func run_all() -> Dictionary:
	var passed: int = 0
	var failed: int = 0
	var messages: Array[String] = []

	var cases: Array[Callable] = [
		_test_world_to_chunk_centered,
		_test_ring_coords_expandable,
		_test_hysteresis_guard,
		_test_world_state_roundtrip,
		_test_json_manifests_valid,
	]

	for case_fn: Callable in cases:
		var err_msg: String = str(case_fn.call())
		if err_msg.is_empty():
			passed += 1
		else:
			failed += 1
			messages.append(err_msg)

	return {
		"passed": passed,
		"failed": failed,
		"errors": messages,
	}


static func _test_world_to_chunk_centered() -> String:
	var cs: float = 96.0
	if _MathUtils.world_to_chunk(Vector3(0.0, 0.0, 0.0), cs) != Vector2i(0, 0):
		return "origin should map to (0, 0)"
	if _MathUtils.world_to_chunk(Vector3(47.9, 0.0, -47.9), cs) != Vector2i(0, 0):
		return "(47.9, -47.9) should map to (0, 0)"
	if _MathUtils.world_to_chunk(Vector3(48.1, 0.0, 0.0), cs) != Vector2i(1, 0):
		return "(48.1, 0) should map to (1, 0)"
	if _MathUtils.world_to_chunk(Vector3(-48.1, 0.0, 0.0), cs) != Vector2i(-1, 0):
		return "(-48.1, 0) should map to (-1, 0)"
	if _MathUtils.world_to_chunk(Vector3(0.0, 0.0, 96.0), cs) != Vector2i(0, 1):
		return "(0, 96) should map to (0, 1)"
	if _MathUtils.chunk_to_world_center(Vector2i(-2, 3), cs) != Vector3(-192.0, 0.0, 288.0):
		return "chunk_to_world_center(-2, 3) mismatch"
	return ""


static func _test_ring_coords_expandable() -> String:
	var cheb_1: Array[Vector2i] = _MathUtils.get_ring_coords(Vector2i(0, 0), 1, false)
	if cheb_1.size() != 9:
		return "expected 9 chunks in Chebyshev radius 1, got %d" % cheb_1.size()
	var manh_1: Array[Vector2i] = _MathUtils.get_ring_coords(Vector2i(0, 0), 1, true)
	if manh_1.size() != 5:
		return "expected 5 chunks in Manhattan radius 1, got %d" % manh_1.size()
	var cheb_2: Array[Vector2i] = _MathUtils.get_ring_coords(Vector2i(4, -3), 2, false)
	if cheb_2.size() != 25:
		return "expected 25 chunks in expandable radius 2, got %d" % cheb_2.size()
	return ""


static func _test_hysteresis_guard() -> String:
	# Player just stepped past x=48 into chunk (1,0) at x=50. chunk (-1,0) edge is at x=-48 (dist 98m).
	# Active radius 1 threshold = 96 + 12 = 108m -> must NOT unload yet!
	if _MathUtils.is_beyond_unload_hysteresis(Vector3(50.0, 0.0, 0.0), Vector2i(-1, 0), 96.0, 1, 12.0):
		return "chunk (-1,0) unloaded too early inside hysteresis margin"
	# Player at x=61 -> edge dist = 61 - (-48) = 109m > 108m -> SHOULD unload.
	if not _MathUtils.is_beyond_unload_hysteresis(Vector3(61.0, 0.0, 0.0), Vector2i(-1, 0), 96.0, 1, 12.0):
		return "chunk (-1,0) failed to unload beyond hysteresis margin"
	return ""


static func _test_world_state_roundtrip() -> String:
	var store: Node = _WorldStateStore.new()
	store.call("mark_collected", "pickup_test_01")
	store.call("set_chunk_value", Vector2i(1, 0), "door_open", true)
	var snapshot: Dictionary = store.call("to_dict") as Dictionary

	var restored: Node = _WorldStateStore.new()
	restored.call("from_dict", snapshot)
	if not bool(restored.call("is_collected", "pickup_test_01")):
		store.free()
		restored.free()
		return "collected ID lost across WorldStateStore round-trip"
	if bool(restored.call("get_chunk_value", Vector2i(1, 0), "door_open", false)) != true:
		store.free()
		restored.free()
		return "chunk delta lost across WorldStateStore round-trip"
	store.free()
	restored.free()
	return ""


static func _test_json_manifests_valid() -> String:
	var chunks_doc: Dictionary = _JsonLoader.load_dictionary("res://data/locations/world_chunks.json")
	if chunks_doc.is_empty():
		return "world_chunks.json missing or invalid"
	var chunks: Array = chunks_doc.get("chunks", []) as Array
	if chunks.size() < 9:
		return "expected at least 9 chunks in world_chunks.json"
	for raw_c: Variant in chunks:
		var c: Dictionary = raw_c as Dictionary
		var scene_path: String = str(c.get("scene_path", ""))
		if not ResourceLoader.exists(scene_path):
			return "missing chunk scene referenced in manifest: %s" % scene_path

	var landmarks_doc: Dictionary = _JsonLoader.load_dictionary("res://data/locations/landmarks.json")
	if landmarks_doc.is_empty():
		return "landmarks.json missing or invalid"
	var landmarks: Array = landmarks_doc.get("landmarks", []) as Array
	if landmarks.size() < 9:
		return "expected at least 9 landmark categories in landmarks.json"
	return ""
