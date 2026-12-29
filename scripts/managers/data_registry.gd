# DataRegistry — Loads and validates offline JSON definitions once at startup.
# Dependencies: JsonLoader, MathUtils only (zero UI or WorldManager deps).
extends Node

const WORLD_CHUNKS_PATH: String = "res://data/locations/world_chunks.json"
const LANDMARKS_PATH: String = "res://data/locations/landmarks.json"
const NPCS_PATH: String = "res://data/npc_profiles/npcs.json"
const ITEMS_PATH: String = "res://data/items/items.json"
const SHOPS_PATH: String = "res://data/locations/shops.json"
const ROAD_NETWORK_PATH: String = "res://data/locations/road_network.json"

const _RoadNetwork := preload("res://scripts/traffic/road_network.gd")

var chunk_size_meters: float = 96.0
var is_loaded: bool = false

var _chunks_by_key: Dictionary = {}
var _chunk_coords: Array[Vector2i] = []
var _landmarks_by_id: Dictionary = {}
var _landmarks_by_chunk_key: Dictionary = {}
var _npcs_by_id: Dictionary = {}
var _items_by_id: Dictionary = {}
var _shops_by_id: Dictionary = {}
var _dialogues_by_path: Dictionary = {}
var _road_network: _RoadNetwork = _RoadNetwork.new()


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	_chunks_by_key.clear()
	_chunk_coords.clear()
	_landmarks_by_id.clear()
	_landmarks_by_chunk_key.clear()
	_npcs_by_id.clear()
	_items_by_id.clear()
	_shops_by_id.clear()
	_dialogues_by_path.clear()

	_load_world_chunks(WORLD_CHUNKS_PATH)
	_load_landmarks(LANDMARKS_PATH)
	_load_items(ITEMS_PATH)
	_load_shops(SHOPS_PATH)
	_load_npcs(NPCS_PATH)
	_load_road_network(ROAD_NETWORK_PATH)
	is_loaded = true


func _load_world_chunks(path: String) -> void:
	var data: Dictionary = JsonLoader.load_dictionary(path)
	if data.is_empty():
		return

	chunk_size_meters = float(data.get("chunk_size_meters", 96.0))
	var entries: Variant = data.get("chunks", [])
	if not (entries is Array):
		push_error("DataRegistry: 'chunks' must be an Array in %s" % path)
		return

	for raw_entry: Variant in (entries as Array):
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var coord_arr: Variant = entry.get("coord", [])
		var scene_path: String = str(entry.get("scene_path", ""))
		if not (coord_arr is Array) or (coord_arr as Array).size() != 2:
			push_warning("DataRegistry: skipping chunk entry with invalid 'coord'")
			continue
		if scene_path.is_empty():
			push_warning("DataRegistry: skipping chunk entry with empty 'scene_path'")
			continue

		var cx: int = int((coord_arr as Array)[0])
		var cz: int = int((coord_arr as Array)[1])
		var coord: Vector2i = Vector2i(cx, cz)
		var key: String = MathUtils.chunk_key(coord)
		if _chunks_by_key.has(key):
			push_warning("DataRegistry: duplicate chunk coord %s overwritten" % key)
		else:
			_chunk_coords.append(coord)

		_chunks_by_key[key] = entry


func _load_landmarks(path: String) -> void:
	var data: Dictionary = JsonLoader.load_dictionary(path)
	if data.is_empty():
		return

	var entries: Variant = data.get("landmarks", [])
	if not (entries is Array):
		push_error("DataRegistry: 'landmarks' must be an Array in %s" % path)
		return

	for raw_entry: Variant in (entries as Array):
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var lid: String = str(entry.get("id", ""))
		if lid.is_empty():
			continue
		_landmarks_by_id[lid] = entry

		var coord_arr: Variant = entry.get("chunk", [])
		if coord_arr is Array and (coord_arr as Array).size() == 2:
			var key: String = MathUtils.chunk_key(
				Vector2i(int((coord_arr as Array)[0]), int((coord_arr as Array)[1]))
			)
			if not _landmarks_by_chunk_key.has(key):
				var list: Array[Dictionary] = []
				_landmarks_by_chunk_key[key] = list
			(_landmarks_by_chunk_key[key] as Array).append(entry)


func _load_items(path: String) -> void:
	var data: Dictionary = JsonLoader.load_dictionary(path)
	var raw_items: Variant = data.get("items", [])
	if not (raw_items is Array):
		return
	for raw_item: Variant in (raw_items as Array):
		if raw_item is Dictionary:
			var item: Dictionary = raw_item as Dictionary
			var iid: String = str(item.get("id", ""))
			if not iid.is_empty():
				_items_by_id[iid] = item


func _load_shops(path: String) -> void:
	var data: Dictionary = JsonLoader.load_dictionary(path)
	var raw_shops: Variant = data.get("shops", [])
	if not (raw_shops is Array):
		return
	for raw_shop: Variant in (raw_shops as Array):
		if raw_shop is Dictionary:
			var shop: Dictionary = raw_shop as Dictionary
			var sid: String = str(shop.get("id", ""))
			if not sid.is_empty():
				_shops_by_id[sid] = shop


func _load_npcs(path: String) -> void:
	var data: Dictionary = JsonLoader.load_dictionary(path)
	var raw_npcs: Variant = data.get("npcs", [])
	if not (raw_npcs is Array):
		return
	for raw_npc: Variant in (raw_npcs as Array):
		if raw_npc is Dictionary:
			var npc: Dictionary = raw_npc as Dictionary
			var nid: String = str(npc.get("id", ""))
			if not nid.is_empty():
				_npcs_by_id[nid] = npc
				var dlg_path: String = str(npc.get("dialogue_path", ""))
				if not dlg_path.is_empty() and not _dialogues_by_path.has(dlg_path):
					var dlg_doc: Dictionary = JsonLoader.load_dictionary(dlg_path)
					if not dlg_doc.is_empty():
						_dialogues_by_path[dlg_path] = dlg_doc


func has_chunk(coord: Vector2i) -> bool:
	return _chunks_by_key.has(MathUtils.chunk_key(coord))


func get_chunk_entry(coord: Vector2i) -> Dictionary:
	var key: String = MathUtils.chunk_key(coord)
	if _chunks_by_key.has(key):
		return _chunks_by_key[key] as Dictionary
	return {}


func get_chunk_scene_path(coord: Vector2i) -> String:
	var entry: Dictionary = get_chunk_entry(coord)
	return str(entry.get("scene_path", ""))


func get_all_chunk_coords() -> Array[Vector2i]:
	return _chunk_coords.duplicate()


func get_chunk_count() -> int:
	return _chunk_coords.size()


func get_landmark(landmark_id: String) -> Dictionary:
	if _landmarks_by_id.has(landmark_id):
		return _landmarks_by_id[landmark_id] as Dictionary
	return {}


func get_all_landmarks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: Variant in _landmarks_by_id.keys():
		out.append(_landmarks_by_id[key] as Dictionary)
	return out


func get_landmarks_for_chunk(coord: Vector2i) -> Array[Dictionary]:
	var key: String = MathUtils.chunk_key(coord)
	if not _landmarks_by_chunk_key.has(key):
		return []
	var out: Array[Dictionary] = []
	for entry: Variant in (_landmarks_by_chunk_key[key] as Array):
		out.append(entry as Dictionary)
	return out


func get_npc_profile(npc_id: String) -> Dictionary:
	if _npcs_by_id.has(npc_id):
		return _npcs_by_id[npc_id] as Dictionary
	return {}


func get_all_npc_profiles() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: Variant in _npcs_by_id.keys():
		out.append(_npcs_by_id[key] as Dictionary)
	return out


func get_item(item_id: String) -> Dictionary:
	if _items_by_id.has(item_id):
		return _items_by_id[item_id] as Dictionary
	return {}


func get_shop(shop_id: String) -> Dictionary:
	if _shops_by_id.has(shop_id):
		return _shops_by_id[shop_id] as Dictionary
	return {}


func get_dialogue(dialogue_path: String) -> Dictionary:
	if _dialogues_by_path.has(dialogue_path):
		return _dialogues_by_path[dialogue_path] as Dictionary
	var loaded: Dictionary = JsonLoader.load_dictionary(dialogue_path)
	if not loaded.is_empty():
		_dialogues_by_path[dialogue_path] = loaded
	return loaded


func _load_road_network(path: String) -> void:
	_road_network = _RoadNetwork.new()
	var data: Dictionary = JsonLoader.load_dictionary(path)
	if data.is_empty():
		push_warning("DataRegistry: road_network JSON missing or empty at %s" % path)
		return
	var res: Dictionary = _road_network.load_and_validate(data, _chunk_coords)
	if not bool(res["ok"]):
		for err_msg: Variant in (res["errors"] as Array):
			push_warning("DataRegistry: road_network validation error: %s" % str(err_msg))


func get_road_network() -> _RoadNetwork:
	return _road_network
