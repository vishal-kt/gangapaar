# NpcSpawner — Pooled offline NPC manager reacting to chunk_loaded / chunk_unloading / TimeOfDay.
# Enforces SettingsManager Low (12) / Medium (24) simulation caps to protect Android frame budgets.
class_name NpcSpawner
extends Node3D

@export var npc_scene: PackedScene
@export var player_path: NodePath
@export var pool_container_path: NodePath = NodePath("ActivePool")
@export var dialogue_runner_path: NodePath
@export var traffic_manager_path: NodePath

var _pool_container: Node3D = null
var _player: Node3D = null
var _dialogue_runner: Node = null
var _traffic_manager: Node = null
var _inactive_pool: Array[NpcController] = []
var _active_by_id: Dictionary = {} # npc_id -> NpcController
var _persistent_states: Dictionary = {} # stable npc_id -> { has_talked, interaction_count, flags }
var _current_hour: int = 8


func _ready() -> void:
	_pool_container = get_node_or_null(pool_container_path) as Node3D
	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as Node3D
	if not dialogue_runner_path.is_empty():
		_dialogue_runner = get_node_or_null(dialogue_runner_path)
	if not traffic_manager_path.is_empty():
		_traffic_manager = get_node_or_null(traffic_manager_path)

	EventBus.chunk_loaded.connect(_on_chunk_loaded)
	EventBus.chunk_unloading.connect(_on_chunk_unloading)
	EventBus.world_time_changed.connect(_on_world_time_changed)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	EventBus.settings_changed.connect(_on_settings_changed)


func _exit_tree() -> void:
	if EventBus.chunk_loaded.is_connected(_on_chunk_loaded):
		EventBus.chunk_loaded.disconnect(_on_chunk_loaded)
	if EventBus.chunk_unloading.is_connected(_on_chunk_unloading):
		EventBus.chunk_unloading.disconnect(_on_chunk_unloading)
	if EventBus.world_time_changed.is_connected(_on_world_time_changed):
		EventBus.world_time_changed.disconnect(_on_world_time_changed)
	if EventBus.dialogue_ended.is_connected(_on_dialogue_ended):
		EventBus.dialogue_ended.disconnect(_on_dialogue_ended)
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)


func get_active_count() -> int:
	return _active_by_id.size()


func get_pool_size() -> int:
	return _inactive_pool.size()


func _on_chunk_loaded(chunk_coord: Vector2i, chunk_node: Node3D) -> void:
	var cap: int = SettingsManager.get_npc_active_cap()
	var markers: Array[Marker3D] = []
	if chunk_node is ChunkData:
		markers = (chunk_node as ChunkData).get_npc_spawn_markers()

	var marker_by_name: Dictionary = {}
	for m: Marker3D in markers:
		marker_by_name[m.name] = m

	for profile: Dictionary in DataRegistry.get_all_npc_profiles():
		if _active_by_id.size() >= cap:
			break
		var npc_id: String = str(profile.get("id", ""))
		if npc_id.is_empty() or _active_by_id.has(npc_id):
			continue
		var home_arr: Variant = profile.get("home_chunk", [0, 0])
		if not (home_arr is Array) or (home_arr as Array).size() != 2:
			continue
		var home_coord: Vector2i = Vector2i(int((home_arr as Array)[0]), int((home_arr as Array)[1]))
		if home_coord != chunk_coord:
			continue

		var marker_name: String = str(profile.get("spawn_marker", ""))
		if not marker_by_name.has(marker_name):
			continue
		var spawn_pos: Vector3 = (marker_by_name[marker_name] as Marker3D).global_position

		var npc: NpcController = _acquire_npc()
		if npc == null:
			continue
		npc.activate_from_profile(profile, spawn_pos, _current_hour, _player)
		npc.set_traffic_awareness_source(_traffic_manager)
		npc.apply_persistent_state(_get_saved_state(npc_id))
		_active_by_id[npc_id] = npc
		EventBus.npc_spawned.emit(npc_id, str(profile.get("archetype", "resident")))


func _on_chunk_unloading(chunk_coord: Vector2i) -> void:
	var active_dlg_npc: String = _get_active_dialogue_npc_id()
	var to_release: Array[String] = []
	for npc_id_var: Variant in _active_by_id.keys():
		var npc_id: String = str(npc_id_var)
		var npc: NpcController = _active_by_id[npc_id] as NpcController
		if not is_instance_valid(npc) or npc.home_chunk == chunk_coord:
			to_release.append(npc_id)

	for npc_id: String in to_release:
		if npc_id == active_dlg_npc and _dialogue_runner != null and _dialogue_runner.has_method("end_dialogue"):
			_dialogue_runner.call("end_dialogue")
		_release_npc(npc_id)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier":
		_enforce_active_cap()


func _enforce_active_cap() -> void:
	var cap: int = SettingsManager.get_npc_active_cap()
	if _active_by_id.size() <= cap:
		return
	var active_dlg_npc: String = _get_active_dialogue_npc_id()
	var candidates: Array[String] = []
	for npc_id_var: Variant in _active_by_id.keys():
		var npc_id: String = str(npc_id_var)
		if npc_id != active_dlg_npc:
			candidates.append(npc_id)
	var player_valid: bool = _player != null and is_instance_valid(_player)
	if player_valid:
		var player_pos: Vector3 = _player.global_position
		candidates.sort_custom(func(a: String, b: String) -> bool:
			var na: NpcController = _active_by_id[a] as NpcController
			var nb: NpcController = _active_by_id[b] as NpcController
			var da: float = na.global_position.distance_squared_to(player_pos) if is_instance_valid(na) else INF
			var db: float = nb.global_position.distance_squared_to(player_pos) if is_instance_valid(nb) else INF
			return da > db
		)
	var idx: int = 0
	while _active_by_id.size() > cap and idx < candidates.size():
		_release_npc(candidates[idx])
		idx += 1


func _release_npc(npc_id: String) -> void:
	if not _active_by_id.has(npc_id):
		return
	var npc: NpcController = _active_by_id[npc_id] as NpcController
	_active_by_id.erase(npc_id)
	if is_instance_valid(npc):
		var st: Dictionary = npc.get_persistent_state()
		if _has_meaningful_state(st):
			_persistent_states[npc_id] = st
		npc.deactivate_to_pool()
		_inactive_pool.append(npc)
	EventBus.npc_despawned.emit(npc_id)


func record_npc_interaction(npc_id: String) -> void:
	if npc_id.is_empty():
		return
	var entry: Dictionary = _get_saved_state(npc_id).duplicate(true)
	if _active_by_id.has(npc_id):
		var active_npc: NpcController = _active_by_id[npc_id] as NpcController
		if is_instance_valid(active_npc):
			active_npc.has_talked = true
			active_npc.interaction_count += 1
			_persistent_states[npc_id] = active_npc.get_persistent_state()
			return
	entry["has_talked"] = true
	entry["interaction_count"] = maxi(0, int(entry.get("interaction_count", 0))) + 1
	if not (entry.get("flags", null) is Dictionary):
		entry["flags"] = {}
	_persistent_states[npc_id] = entry


func get_persistent_states() -> Dictionary:
	# Flush currently active NPC states into compact dictionary keyed by stable ID.
	for npc_id_var: Variant in _active_by_id.keys():
		var npc_id: String = str(npc_id_var)
		var npc: NpcController = _active_by_id[npc_id] as NpcController
		if is_instance_valid(npc):
			var st: Dictionary = npc.get_persistent_state()
			if _has_meaningful_state(st):
				_persistent_states[npc_id] = st
	return _persistent_states.duplicate(true)


func apply_persistent_states(states: Dictionary, current_hour: int) -> void:
	_current_hour = posmod(current_hour, 24)
	_persistent_states.clear()
	for key_var: Variant in states.keys():
		var npc_id: String = str(key_var)
		var raw_val: Variant = states[key_var]
		if not npc_id.is_empty() and raw_val is Dictionary:
			_persistent_states[npc_id] = (raw_val as Dictionary).duplicate(true)

	# Re-apply cleanly to any already-active NPCs and recalculate schedule from world clock.
	for npc_id_var: Variant in _active_by_id.keys():
		var npc_id: String = str(npc_id_var)
		var npc: NpcController = _active_by_id[npc_id] as NpcController
		if is_instance_valid(npc):
			npc.apply_persistent_state(_get_saved_state(npc_id))
			npc.end_talk(_current_hour)


func _get_saved_state(npc_id: String) -> Dictionary:
	var raw_st: Variant = _persistent_states.get(npc_id, null)
	if raw_st is Dictionary:
		return raw_st as Dictionary
	return {}


func _has_meaningful_state(st: Dictionary) -> bool:
	if bool(st.get("has_talked", false)) or int(st.get("interaction_count", 0)) > 0:
		return true
	var raw_flags: Variant = st.get("flags", null)
	return raw_flags is Dictionary and not (raw_flags as Dictionary).is_empty()


func reset_all_for_new_game(current_hour: int) -> void:
	apply_persistent_states({}, current_hour)


func _on_world_time_changed(_total_minutes: int, hour: int, _minute: int) -> void:
	if hour == _current_hour:
		return
	_current_hour = hour
	for npc_var: Variant in _active_by_id.values():
		var npc: NpcController = npc_var as NpcController
		if is_instance_valid(npc):
			npc.apply_schedule_for_hour(_current_hour)


func _on_dialogue_ended(npc_id: String) -> void:
	if _active_by_id.has(npc_id):
		var npc: NpcController = _active_by_id[npc_id] as NpcController
		if is_instance_valid(npc):
			npc.end_talk(_current_hour)


func _get_active_dialogue_npc_id() -> String:
	if _dialogue_runner != null and is_instance_valid(_dialogue_runner) and _dialogue_runner.has_method("get_active_npc_id"):
		return str(_dialogue_runner.call("get_active_npc_id"))
	return ""


func _acquire_npc() -> NpcController:
	while not _inactive_pool.is_empty():
		var pooled: NpcController = _inactive_pool.pop_back() as NpcController
		if is_instance_valid(pooled):
			return pooled
	if npc_scene == null or _pool_container == null:
		return null
	var instance: Node = npc_scene.instantiate()
	if not (instance is NpcController):
		instance.queue_free()
		return null
	var npc: NpcController = instance as NpcController
	if not npc.talk_requested.is_connected(_on_npc_talk_requested):
		npc.talk_requested.connect(_on_npc_talk_requested)
	_pool_container.add_child(npc)
	return npc


func _on_npc_talk_requested(npc_id: String, npc_node: Node3D) -> void:
	if _dialogue_runner == null or not _dialogue_runner.has_method("start_npc_dialogue"):
		return
	var started: bool = bool(_dialogue_runner.call("start_npc_dialogue", npc_id))
	if started and npc_node is NpcController and is_instance_valid(npc_node):
		var look_pos: Vector3 = _player.global_position if (_player != null and is_instance_valid(_player)) else npc_node.global_position
		(npc_node as NpcController).begin_talk(look_pos)
