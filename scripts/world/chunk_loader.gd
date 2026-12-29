# ChunkLoader — Threaded background PackedScene loader with per-frame instantiation budget.
# Never stalls the main thread by instantiating multiple chunks in a single frame.
class_name ChunkLoader
extends Node

signal chunk_instantiated(chunk_coord: Vector2i, chunk_node: Node3D)
signal chunk_load_failed(chunk_coord: Vector2i, scene_path: String)

@export var max_instantiations_per_frame: int = 1

var _pending_requests: Dictionary = {} # key -> { coord: Vector2i, path: String }
var _request_order: Array[String] = []


func request_load(coord: Vector2i, scene_path: String) -> void:
	var key: String = MathUtils.chunk_key(coord)
	if _pending_requests.has(key):
		return
	if not ResourceLoader.exists(scene_path):
		push_error("ChunkLoader: chunk scene missing: %s" % scene_path)
		chunk_load_failed.emit(coord, scene_path)
		return

	var err: Error = ResourceLoader.load_threaded_request(scene_path, "PackedScene")
	if err != OK:
		push_error("ChunkLoader: threaded request failed for %s (error %d)" % [scene_path, err])
		chunk_load_failed.emit(coord, scene_path)
		return

	_pending_requests[key] = {
		"coord": coord,
		"path": scene_path,
	}
	_request_order.append(key)


func cancel_load(coord: Vector2i) -> void:
	var key: String = MathUtils.chunk_key(coord)
	if _pending_requests.has(key):
		_pending_requests.erase(key)
		_request_order.erase(key)


func cancel_except(desired_keys: Dictionary) -> void:
	var i: int = _request_order.size() - 1
	while i >= 0:
		var key: String = _request_order[i]
		if not desired_keys.has(key):
			_pending_requests.erase(key)
			_request_order.remove_at(i)
		i -= 1


func is_loading(coord: Vector2i) -> bool:
	return _pending_requests.has(MathUtils.chunk_key(coord))


func get_pending_count() -> int:
	return _pending_requests.size()


func _process(_delta: float) -> void:
	if _request_order.is_empty():
		return

	var instantiated_this_frame: int = 0
	var index: int = 0
	while index < _request_order.size() and instantiated_this_frame < max_instantiations_per_frame:
		var key: String = _request_order[index]
		if not _pending_requests.has(key):
			_request_order.remove_at(index)
			continue

		var entry: Dictionary = _pending_requests[key] as Dictionary
		var coord: Vector2i = entry["coord"] as Vector2i
		var path: String = str(entry["path"])
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)

		match status:
			ResourceLoader.THREAD_LOAD_LOADED:
				var res: Resource = ResourceLoader.load_threaded_get(path)
				_pending_requests.erase(key)
				_request_order.remove_at(index)
				if res is PackedScene:
					var instance: Node = (res as PackedScene).instantiate()
					if instance is Node3D:
						chunk_instantiated.emit(coord, instance as Node3D)
						instantiated_this_frame += 1
					else:
						instance.queue_free()
						chunk_load_failed.emit(coord, path)
				else:
					chunk_load_failed.emit(coord, path)
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_error("ChunkLoader: threaded load failed for %s (status %d)" % [path, status])
				_pending_requests.erase(key)
				_request_order.remove_at(index)
				chunk_load_failed.emit(coord, path)
			_:
				index += 1
