# WorldManager — Expandable manifest-driven chunk streaming orchestrator.
# NO hard-coded grid bounds: any integer (cx, cz) in DataRegistry's world_chunks.json streams seamlessly.
# Dependencies: DataRegistry, SettingsManager, EventBus, ChunkLoader, WorldStateStore, MathUtils.
class_name WorldManager
extends Node3D

@export_group("Streaming Tuning")
@export var low_tier_radius: int = 1
@export var medium_tier_radius: int = 1
@export var low_tier_use_manhattan: bool = true
@export var unload_hysteresis_meters: float = 12.0
@export var eval_interval_seconds: float = 0.25
@export var nav_edge_connection_margin: float = 0.5

@export_group("Node References")
@export var player_path: NodePath
@export var chunks_container_path: NodePath
@export var chunk_loader_path: NodePath
@export var world_state_store_path: NodePath

var current_player_chunk: Vector2i = Vector2i.ZERO
var chunk_size: float = 96.0

var _player: Node3D = null
var _chunks_container: Node3D = null
var _chunk_loader: ChunkLoader = null
var _state_store: WorldStateStore = null
var _loaded_chunks: Dictionary = {} # key -> Node3D
var _failed_keys: Dictionary = {}
var _eval_timer: float = 0.0
var _initial_chunk_emitted: bool = false


func _ready() -> void:
	chunk_size = DataRegistry.chunk_size_meters
	_player = get_node_or_null(player_path) as Node3D
	_chunks_container = get_node_or_null(chunks_container_path) as Node3D
	_chunk_loader = get_node_or_null(chunk_loader_path) as ChunkLoader
	_state_store = get_node_or_null(world_state_store_path) as WorldStateStore

	if _chunk_loader != null:
		_chunk_loader.chunk_instantiated.connect(_on_chunk_instantiated)
		_chunk_loader.chunk_load_failed.connect(_on_chunk_load_failed)
	if _state_store != null:
		_state_store.flag_changed.connect(_on_world_state_flag_changed)

	EventBus.settings_changed.connect(_on_settings_changed)
	_configure_navigation_margin()

	if _player != null and is_instance_valid(_player):
		current_player_chunk = MathUtils.world_to_chunk(_player.global_position, chunk_size)
	_refresh_streaming_set(true)


func _exit_tree() -> void:
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if _chunk_loader != null and is_instance_valid(_chunk_loader):
		if _chunk_loader.chunk_instantiated.is_connected(_on_chunk_instantiated):
			_chunk_loader.chunk_instantiated.disconnect(_on_chunk_instantiated)
		if _chunk_loader.chunk_load_failed.is_connected(_on_chunk_load_failed):
			_chunk_loader.chunk_load_failed.disconnect(_on_chunk_load_failed)
	if _state_store != null and is_instance_valid(_state_store):
		if _state_store.flag_changed.is_connected(_on_world_state_flag_changed):
			_state_store.flag_changed.disconnect(_on_world_state_flag_changed)


func _process(delta: float) -> void:
	_eval_timer += delta
	if _eval_timer < eval_interval_seconds:
		return
	_eval_timer = 0.0
	_refresh_streaming_set(false)


func get_active_radius() -> int:
	if SettingsManager.graphics_tier == SettingsManager.TIER_MEDIUM or SettingsManager.graphics_tier == SettingsManager.TIER_HIGH:
		return medium_tier_radius
	return low_tier_radius


func get_loaded_chunk_count() -> int:
	return _loaded_chunks.size()


func is_chunk_loaded(coord: Vector2i) -> bool:
	return _loaded_chunks.has(MathUtils.chunk_key(coord))


func get_loaded_chunk(coord: Vector2i) -> Node3D:
	var key: String = MathUtils.chunk_key(coord)
	if _loaded_chunks.has(key):
		return _loaded_chunks[key] as Node3D
	return null


func ensure_chunk_requested(coord: Vector2i) -> bool:
	if not DataRegistry.has_chunk(coord):
		return false
	var key: String = MathUtils.chunk_key(coord)
	if _loaded_chunks.has(key):
		return true
	if _failed_keys.has(key):
		return false
	if _chunk_loader != null and not _chunk_loader.is_loading(coord):
		_chunk_loader.request_load(coord, DataRegistry.get_chunk_scene_path(coord))
	return true


func has_chunk_failed(coord: Vector2i) -> bool:
	return _failed_keys.has(MathUtils.chunk_key(coord))


func reapply_all_loaded_chunk_states() -> void:
	if _state_store == null:
		return
	for chunk_var: Variant in _loaded_chunks.values():
		if is_instance_valid(chunk_var) and chunk_var is ChunkData:
			(chunk_var as ChunkData).apply_world_state(_state_store)


func get_chunk_label(coord: Vector2i) -> String:
	var entry: Dictionary = DataRegistry.get_chunk_entry(coord)
	if entry.is_empty():
		return "Shuklaganj"
	return str(entry.get("label", "Shuklaganj"))


func _configure_navigation_margin() -> void:
	var world_3d: World3D = get_world_3d()
	if world_3d == null:
		return
	var map_rid: RID = world_3d.navigation_map
	if map_rid.is_valid():
		NavigationServer3D.map_set_edge_connection_margin(map_rid, nav_edge_connection_margin)


func _refresh_streaming_set(force_emit: bool) -> void:
	if _player == null or not is_instance_valid(_player) or _chunk_loader == null or _chunks_container == null:
		return

	var player_pos: Vector3 = _player.global_position
	var new_chunk: Vector2i = MathUtils.world_to_chunk(player_pos, chunk_size)
	if force_emit or not _initial_chunk_emitted or new_chunk != current_player_chunk:
		var prev_chunk: Vector2i = current_player_chunk
		current_player_chunk = new_chunk
		_initial_chunk_emitted = true
		EventBus.player_chunk_changed.emit(current_player_chunk, prev_chunk)

	var active_radius: int = get_active_radius()
	var use_manhattan: bool = low_tier_use_manhattan and SettingsManager.use_manhattan_chunks()
	var desired_list: Array[Vector2i] = MathUtils.sort_coords_by_distance(
		MathUtils.get_ring_coords(current_player_chunk, active_radius, use_manhattan),
		current_player_chunk
	)
	var desired_keys: Dictionary = {}

	for coord: Vector2i in desired_list:
		if not DataRegistry.has_chunk(coord):
			continue
		var key: String = MathUtils.chunk_key(coord)
		desired_keys[key] = true
		if _loaded_chunks.has(key) or _failed_keys.has(key):
			continue
		if not _chunk_loader.is_loading(coord):
			_chunk_loader.request_load(coord, DataRegistry.get_chunk_scene_path(coord))

	_chunk_loader.cancel_except(desired_keys)

	var keys_to_unload: Array[String] = []
	for key_var: Variant in _loaded_chunks.keys():
		var key: String = str(key_var)
		if desired_keys.has(key):
			continue
		var chunk_node: Node3D = _loaded_chunks[key] as Node3D
		if not is_instance_valid(chunk_node):
			keys_to_unload.append(key)
			continue
		var coord: Vector2i = MathUtils.world_to_chunk(chunk_node.global_position, chunk_size)
		if MathUtils.is_beyond_unload_hysteresis(
			player_pos,
			coord,
			chunk_size,
			active_radius,
			unload_hysteresis_meters
		):
			keys_to_unload.append(key)

	for unload_key: String in keys_to_unload:
		_unload_chunk(unload_key)


func _on_chunk_instantiated(coord: Vector2i, chunk_node: Node3D) -> void:
	if _chunks_container == null:
		chunk_node.queue_free()
		return

	var key: String = MathUtils.chunk_key(coord)
	if _loaded_chunks.has(key):
		chunk_node.queue_free()
		return

	var world_center: Vector3 = MathUtils.chunk_to_world_center(coord, chunk_size)
	chunk_node.position = world_center
	if chunk_node is ChunkData:
		var chunk_data: ChunkData = chunk_node as ChunkData
		chunk_data.chunk_coord = coord
		chunk_data.chunk_size = chunk_size
		chunk_data.apply_world_state(_state_store)

	_chunks_container.add_child(chunk_node)
	_loaded_chunks[key] = chunk_node
	EventBus.chunk_loaded.emit(coord, chunk_node)


func _unload_chunk(key: String) -> void:
	if not _loaded_chunks.has(key):
		return
	var chunk_node: Node3D = _loaded_chunks[key] as Node3D
	if not is_instance_valid(chunk_node):
		_loaded_chunks.erase(key)
		return
	var coord: Vector2i = MathUtils.world_to_chunk(chunk_node.global_position, chunk_size)
	if chunk_node is ChunkData:
		var chunk_data: ChunkData = chunk_node as ChunkData
		coord = chunk_data.chunk_coord
		chunk_data.capture_world_state(_state_store)

	EventBus.chunk_unloading.emit(coord)
	_loaded_chunks.erase(key)
	chunk_node.queue_free()


func _on_world_state_flag_changed(flag_id: StringName, value: Variant) -> void:
	EventBus.world_state_flag_changed.emit(flag_id, value)


func _on_chunk_load_failed(coord: Vector2i, scene_path: String) -> void:
	_failed_keys[MathUtils.chunk_key(coord)] = scene_path


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier":
		_refresh_streaming_set(false)
