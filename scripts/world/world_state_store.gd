# WorldStateStore — Tracks persistent runtime deltas across chunk unload and reload.
# Ready for Phase 4 SaveManager serialization via to_dict() / from_dict().
# Dependencies: MathUtils only (zero autoload dependencies for headless testability).
class_name WorldStateStore
extends Node

const _MathUtils := preload("res://scripts/utils/math_utils.gd")

signal flag_changed(flag_id: StringName, value: Variant)

var _flags: Dictionary = {}
var _collected_ids: Dictionary = {}
var _chunk_deltas: Dictionary = {}
var _unlocked_locations: Dictionary = {}


func set_flag(flag_id: StringName, value: Variant) -> void:
	_flags[String(flag_id)] = value
	flag_changed.emit(flag_id, value)


func get_flag(flag_id: StringName, default_value: Variant = null) -> Variant:
	var key: String = String(flag_id)
	if _flags.has(key):
		return _flags[key]
	return default_value


func has_flag(flag_id: StringName) -> bool:
	return _flags.has(String(flag_id))


func mark_collected(object_id: String) -> void:
	if object_id.is_empty():
		return
	_collected_ids[object_id] = true


func is_collected(object_id: String) -> bool:
	return _collected_ids.has(object_id)


func unlock_location(location_id: String) -> bool:
	if location_id.is_empty() or _unlocked_locations.has(location_id):
		return false
	_unlocked_locations[location_id] = true
	flag_changed.emit(&"location_unlocked", location_id)
	return true


func is_location_unlocked(location_id: String) -> bool:
	return _unlocked_locations.has(location_id)


func get_unlocked_locations() -> Array[String]:
	var out: Array[String] = []
	for key_var: Variant in _unlocked_locations.keys():
		out.append(str(key_var))
	return out


func set_chunk_value(chunk_coord: Vector2i, key: String, value: Variant) -> void:
	var ckey: String = _MathUtils.chunk_key(chunk_coord)
	if not _chunk_deltas.has(ckey):
		_chunk_deltas[ckey] = {}
	var bucket: Dictionary = _chunk_deltas[ckey] as Dictionary
	bucket[key] = value


func get_chunk_value(chunk_coord: Vector2i, key: String, default_value: Variant = null) -> Variant:
	var ckey: String = _MathUtils.chunk_key(chunk_coord)
	if not _chunk_deltas.has(ckey):
		return default_value
	var bucket: Dictionary = _chunk_deltas[ckey] as Dictionary
	if bucket.has(key):
		return bucket[key]
	return default_value


func get_chunk_deltas(chunk_coord: Vector2i) -> Dictionary:
	var ckey: String = _MathUtils.chunk_key(chunk_coord)
	if _chunk_deltas.has(ckey):
		return (_chunk_deltas[ckey] as Dictionary).duplicate(true)
	return {}


func to_dict() -> Dictionary:
	var collected_list: Array[String] = []
	for key: Variant in _collected_ids.keys():
		collected_list.append(str(key))
	return {
		"flags": _flags.duplicate(true),
		"collected_world_pickups": collected_list,
		"chunk_deltas": _chunk_deltas.duplicate(true),
		"unlocked_locations": get_unlocked_locations(),
	}


func from_dict(data: Dictionary) -> void:
	_flags.clear()
	_collected_ids.clear()
	_chunk_deltas.clear()
	_unlocked_locations.clear()

	var raw_flags: Variant = data.get("flags", {})
	if raw_flags is Dictionary:
		_flags = (raw_flags as Dictionary).duplicate(true)

	var raw_collected: Variant = data.get("collected_world_pickups", [])
	if raw_collected is Array:
		for item: Variant in (raw_collected as Array):
			var sid: String = str(item)
			if not sid.is_empty():
				_collected_ids[sid] = true

	var raw_chunks: Variant = data.get("chunk_deltas", {})
	if raw_chunks is Dictionary:
		_chunk_deltas = (raw_chunks as Dictionary).duplicate(true)

	var raw_unlocked: Variant = data.get("unlocked_locations", [])
	if raw_unlocked is Array:
		for item: Variant in (raw_unlocked as Array):
			var lid: String = str(item)
			if not lid.is_empty():
				_unlocked_locations[lid] = true


func clear_all() -> void:
	_flags.clear()
	_collected_ids.clear()
	_chunk_deltas.clear()
	_unlocked_locations.clear()
