# SaveCoordinator — Scene-level bridge connecting SaveManager autoload to live game systems.
# Collects/restores plain JSON snapshots without putting scene NodePaths inside SaveManager.
# Coordinates chunk-gated player restore, dirty-state triggers, autosave polling, and app lifecycle.
class_name SaveCoordinator
extends Node

const _SaveSchema := preload("res://scripts/save/save_schema.gd")
const _MathUtils := preload("res://scripts/utils/math_utils.gd")

@export var player_path: NodePath
@export var camera_rig_path: NodePath
@export var world_manager_path: NodePath
@export var world_state_store_path: NodePath
@export var time_of_day_path: NodePath
@export var shop_service_path: NodePath
@export var npc_spawner_path: NodePath
@export var dialogue_runner_path: NodePath
@export var motorcycle_path: NodePath

@export var chunk_wait_timeout_seconds: float = 8.0

var _player: CharacterBody3D = null
var _camera_rig: Node3D = null
var _world_manager: WorldManager = null
var _world_state: WorldStateStore = null
var _time_of_day: TimeOfDay = null
var _shop_service: ShopService = null
var _npc_spawner: NpcSpawner = null
var _dialogue_runner: DialogueRunner = null
var _motorcycle: MotorcycleController = null

var _awaiting_chunk: bool = false
var _pending_chunk_coord: Vector2i = Vector2i.ZERO
var _pending_spawn_pos: Vector3 = _SaveSchema.DEFAULT_SPAWN_POS
var _pending_spawn_yaw: float = 0.0
var _pending_used_fallback: bool = false
var _chunk_wait_elapsed: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_node_or_null(player_path) as CharacterBody3D
	_camera_rig = get_node_or_null(camera_rig_path) as Node3D
	_world_manager = get_node_or_null(world_manager_path) as WorldManager
	_world_state = get_node_or_null(world_state_store_path) as WorldStateStore
	_time_of_day = get_node_or_null(time_of_day_path) as TimeOfDay
	_shop_service = get_node_or_null(shop_service_path) as ShopService
	_npc_spawner = get_node_or_null(npc_spawner_path) as NpcSpawner
	_dialogue_runner = get_node_or_null(dialogue_runner_path) as DialogueRunner
	if not motorcycle_path.is_empty():
		_motorcycle = get_node_or_null(motorcycle_path) as MotorcycleController

	if _shop_service != null:
		_shop_service.purchase_completed.connect(_on_shop_purchase_completed)
	if _world_state != null:
		_world_state.flag_changed.connect(_on_world_flag_changed)

	EventBus.landmark_entered.connect(_on_landmark_entered)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	EventBus.chunk_loaded.connect(_on_chunk_loaded)
	EventBus.game_state_changed.connect(_on_game_state_changed)
	_sync_time_pause_state(GameManager.current_state)


func _exit_tree() -> void:
	if _shop_service != null and is_instance_valid(_shop_service) and _shop_service.purchase_completed.is_connected(_on_shop_purchase_completed):
		_shop_service.purchase_completed.disconnect(_on_shop_purchase_completed)
	if _world_state != null and is_instance_valid(_world_state) and _world_state.flag_changed.is_connected(_on_world_flag_changed):
		_world_state.flag_changed.disconnect(_on_world_flag_changed)
	if EventBus.landmark_entered.is_connected(_on_landmark_entered):
		EventBus.landmark_entered.disconnect(_on_landmark_entered)
	if EventBus.dialogue_ended.is_connected(_on_dialogue_ended):
		EventBus.dialogue_ended.disconnect(_on_dialogue_ended)
	if EventBus.chunk_loaded.is_connected(_on_chunk_loaded):
		EventBus.chunk_loaded.disconnect(_on_chunk_loaded)
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)


func _process(delta: float) -> void:
	if _awaiting_chunk:
		_process_pending_player_restore(delta)
		return

	if GameManager.current_state == GameManager.GameState.PLAYING or GameManager.current_state == GameManager.GameState.RIDING:
		SaveManager.advance_session_clock(delta)
		if SaveManager.poll_autosave(delta, true):
			save_game(SaveManager.active_slot, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_attempt_lifecycle_save()


func start_new_game(slot: int = 1) -> void:
	_awaiting_chunk = false
	GameManager.set_state(GameManager.GameState.LOADING)
	_close_transient_interactions()

	if _world_state != null:
		_world_state.clear_all()
		_world_state.unlock_location("loc_bazaar_market")
	if _world_manager != null:
		_world_manager.reapply_all_loaded_chunk_states()
	if _time_of_day != null:
		_time_of_day.set_time(_SaveSchema.DEFAULT_TIME_MINUTES, _SaveSchema.DEFAULT_DAY_COUNT)
	if _shop_service != null:
		_shop_service.from_dict({ "money": _shop_service.starting_money, "inventory": {} })
	if _npc_spawner != null:
		var start_hour: int = _time_of_day.get_hour() if _time_of_day != null else 8
		_npc_spawner.reset_all_for_new_game(start_hour)
	if _motorcycle != null and is_instance_valid(_motorcycle):
		_motorcycle.reset_for_new_game()

	SaveManager.begin_new_game_session(slot)
	_begin_chunk_gated_player_restore(_SaveSchema.DEFAULT_SPAWN_POS, _SaveSchema.DEFAULT_SPAWN_YAW, false)


func continue_game() -> Dictionary:
	var best_slot: int = SaveManager.get_most_recent_valid_slot()
	if best_slot == -1:
		return {
			"ok": false,
			"error_code": "missing_save",
			"message": "No save found.",
		}
	return load_game(best_slot)


func save_game(slot: int, is_autosave: bool = false) -> Dictionary:
	if _awaiting_chunk or GameManager.current_state == GameManager.GameState.LOADING or GameManager.current_state == GameManager.GameState.MAIN_MENU:
		return {
			"ok": false,
			"error_code": "unsafe_state",
			"message": "Cannot save during loading or menu.",
		}
	var snapshot: Dictionary = collect_snapshot()
	return SaveManager.save_snapshot(slot, snapshot, is_autosave)


func load_game(slot: int) -> Dictionary:
	var loaded: Dictionary = SaveManager.load_slot(slot)
	if not bool(loaded["ok"]):
		return loaded

	GameManager.set_state(GameManager.GameState.LOADING)
	_close_transient_interactions()

	var data_raw: Variant = loaded["data"]
	var data: Dictionary = data_raw as Dictionary if data_raw is Dictionary else {}
	var world_raw: Variant = data.get("world", {})
	var world_dict: Dictionary = world_raw as Dictionary if world_raw is Dictionary else {}
	var player_raw: Variant = data.get("player", {})
	var player_dict: Dictionary = player_raw as Dictionary if player_raw is Dictionary else {}
	var npcs_raw: Variant = data.get("npcs", {})
	var npcs_dict: Dictionary = npcs_raw as Dictionary if npcs_raw is Dictionary else {}

	# 1. Restore world state BEFORE player can interact with chunks.
	if _world_state != null:
		_world_state.from_dict(world_dict)
	if _world_manager != null:
		_world_manager.reapply_all_loaded_chunk_states()

	# 2. Restore existing TimeOfDay clock (drives EnvironmentManager & NPC schedules).
	var total_mins: int = int(world_dict.get("total_minutes", _SaveSchema.DEFAULT_TIME_MINUTES))
	var day_cnt: int = int(world_dict.get("day_count", _SaveSchema.DEFAULT_DAY_COUNT))
	if _time_of_day != null:
		_time_of_day.set_time(total_mins, day_cnt)

	# 3. Restore authoritative economy & owned item quantities.
	if _shop_service != null:
		_shop_service.from_dict({
			"money": int(player_dict.get("money", _shop_service.starting_money)),
			"inventory": player_dict.get("inventory", {}),
		})

	# 4. Restore persistent NPC flags keyed by stable IDs & recalculate schedules.
	if _npc_spawner != null:
		var hour: int = _time_of_day.get_hour() if _time_of_day != null else int(total_mins / 60)
		_npc_spawner.apply_persistent_states(npcs_dict, hour)

	var vehicles_raw: Variant = data.get("vehicles", {})
	var vehicles_dict: Dictionary = vehicles_raw as Dictionary if vehicles_raw is Dictionary else {}
	if _motorcycle != null and is_instance_valid(_motorcycle):
		var vid: String = _motorcycle.get_vehicle_id()
		var v_entry_raw: Variant = vehicles_dict.get(vid, _SaveSchema.build_default_vehicle_entry(true, true, false))
		var v_entry: Dictionary = v_entry_raw as Dictionary if v_entry_raw is Dictionary else _SaveSchema.build_default_vehicle_entry(true, true, false)
		_motorcycle.apply_save_dict(v_entry)

	# 5. Sanitize saved coordinates & wait for target chunk before placing player (always on foot / parked).
	var valid_chunks: Array[Vector2i] = DataRegistry.get_all_chunk_coords()
	var pos_check: Dictionary = _SaveSchema.sanitize_player_position(
		player_dict.get("position", null),
		valid_chunks,
		DataRegistry.chunk_size_meters
	)
	var target_pos: Vector3 = pos_check["position"] as Vector3
	var target_yaw: float = float(player_dict.get("rotation_y", 0.0))
	var used_fallback: bool = bool(pos_check["used_fallback"])

	_begin_chunk_gated_player_restore(target_pos, target_yaw, used_fallback)
	return loaded


func collect_snapshot() -> Dictionary:
	var pos: Vector3 = _SaveSchema.DEFAULT_SPAWN_POS
	var yaw: float = 0.0
	if _motorcycle != null and is_instance_valid(_motorcycle) and _motorcycle.is_occupied():
		# Always persist a safe parked player position when saving/autosaving while riding.
		pos = _motorcycle.get_safe_save_player_position()
		yaw = _motorcycle.rotation.y
	elif _player != null and is_instance_valid(_player):
		pos = _player.global_position
		if _player.has_method("get_facing_yaw"):
			yaw = float(_player.call("get_facing_yaw"))

	var location_label: String = "Central Bazaar Crossroad"
	if _world_manager != null:
		var c: Vector2i = _MathUtils.world_to_chunk(pos, DataRegistry.chunk_size_meters)
		location_label = _world_manager.get_chunk_label(c)

	var economy_dict: Dictionary = { "money": _SaveSchema.DEFAULT_MONEY, "inventory": {} }
	if _shop_service != null:
		economy_dict = _shop_service.to_dict()

	var world_dict: Dictionary = {
		"total_minutes": _time_of_day.total_minutes if _time_of_day != null else _SaveSchema.DEFAULT_TIME_MINUTES,
		"day_count": _time_of_day.day_count if _time_of_day != null else _SaveSchema.DEFAULT_DAY_COUNT,
		"flags": {},
		"collected_world_pickups": [],
		"chunk_deltas": {},
		"unlocked_locations": [],
	}
	if _world_state != null:
		var ws_snap: Dictionary = _world_state.to_dict()
		world_dict["flags"] = ws_snap.get("flags", {})
		world_dict["collected_world_pickups"] = ws_snap.get("collected_world_pickups", [])
		world_dict["chunk_deltas"] = ws_snap.get("chunk_deltas", {})
		world_dict["unlocked_locations"] = ws_snap.get("unlocked_locations", [])

	var npcs_dict: Dictionary = {}
	if _npc_spawner != null:
		npcs_dict = _npc_spawner.get_persistent_states()

	var vehicles_dict: Dictionary = {}
	if _motorcycle != null and is_instance_valid(_motorcycle):
		vehicles_dict[_motorcycle.get_vehicle_id()] = _motorcycle.to_save_dict()
	else:
		vehicles_dict[_SaveSchema.DEFAULT_VEHICLE_ID] = _SaveSchema.build_default_vehicle_entry(true, true, false)

	return {
		"metadata": SaveManager.build_metadata(location_label),
		"player": {
			"position": [pos.x, pos.y, pos.z],
			"rotation_y": yaw,
			"money": int(economy_dict.get("money", _SaveSchema.DEFAULT_MONEY)),
			"inventory": economy_dict.get("inventory", {}),
		},
		"world": world_dict,
		"npcs": npcs_dict,
		"shops": {},
		"vehicles": vehicles_dict,
	}


func _begin_chunk_gated_player_restore(pos: Vector3, yaw: float, used_fallback: bool) -> void:
	_pending_spawn_pos = pos
	_pending_spawn_yaw = yaw
	_pending_used_fallback = used_fallback
	_pending_chunk_coord = _MathUtils.world_to_chunk(pos, DataRegistry.chunk_size_meters)
	_chunk_wait_elapsed = 0.0

	if _world_manager == null or _world_manager.is_chunk_loaded(_pending_chunk_coord):
		_finalize_player_restore(_pending_spawn_pos, _pending_spawn_yaw)
		return

	var requested: bool = _world_manager.ensure_chunk_requested(_pending_chunk_coord)
	if not requested:
		# Target chunk failed or missing — fall back safely to chunk (0, 0).
		_pending_spawn_pos = _SaveSchema.DEFAULT_SPAWN_POS
		_pending_spawn_yaw = _SaveSchema.DEFAULT_SPAWN_YAW
		_pending_chunk_coord = Vector2i.ZERO
		_pending_used_fallback = true
		if _world_manager.is_chunk_loaded(Vector2i.ZERO):
			_finalize_player_restore(_pending_spawn_pos, _pending_spawn_yaw)
			return
		_world_manager.ensure_chunk_requested(Vector2i.ZERO)

	_awaiting_chunk = true


func _process_pending_player_restore(delta: float) -> void:
	_chunk_wait_elapsed += delta
	if _world_manager == null:
		_finalize_player_restore(_pending_spawn_pos, _pending_spawn_yaw)
		return
	if _world_manager.is_chunk_loaded(_pending_chunk_coord):
		_finalize_player_restore(_pending_spawn_pos, _pending_spawn_yaw)
		return
	if _world_manager.has_chunk_failed(_pending_chunk_coord) or _chunk_wait_elapsed >= chunk_wait_timeout_seconds:
		_pending_used_fallback = true
		_finalize_player_restore(_SaveSchema.DEFAULT_SPAWN_POS, _SaveSchema.DEFAULT_SPAWN_YAW)


func _finalize_player_restore(pos: Vector3, yaw: float) -> void:
	_awaiting_chunk = false
	if _player != null and is_instance_valid(_player):
		_player.global_position = pos
		if _player.has_method("reset_transient_state"):
			_player.call("reset_transient_state")
		if _player.has_method("set_facing_yaw"):
			_player.call("set_facing_yaw", yaw)
	if _camera_rig != null and is_instance_valid(_camera_rig) and _camera_rig.has_method("snap_to_target"):
		_camera_rig.call("snap_to_target", yaw)
	GameManager.set_state(GameManager.GameState.PLAYING)
	if _pending_used_fallback:
		EventBus.toast_message.emit("Restored to safe Bazaar spawn.")


func _close_transient_interactions() -> void:
	if _motorcycle != null and is_instance_valid(_motorcycle) and _motorcycle.is_occupied():
		_motorcycle.force_park_for_load_or_menu(_motorcycle.get_safe_save_player_position(), _motorcycle.rotation.y)
	if _dialogue_runner != null and is_instance_valid(_dialogue_runner):
		_dialogue_runner.end_dialogue()
	InputManager.clear_transient_inputs()


func _attempt_lifecycle_save() -> void:
	if not SaveManager.session_active or not SaveManager.is_dirty or _awaiting_chunk:
		return
	var st: GameManager.GameState = GameManager.current_state
	if (
		st == GameManager.GameState.PLAYING
		or st == GameManager.GameState.RIDING
		or st == GameManager.GameState.PAUSED
		or st == GameManager.GameState.DIALOGUE
		or st == GameManager.GameState.SHOP
	):
		save_game(SaveManager.active_slot, true)


func _on_chunk_loaded(chunk_coord: Vector2i, _chunk_node: Node3D) -> void:
	if _awaiting_chunk and chunk_coord == _pending_chunk_coord:
		_finalize_player_restore(_pending_spawn_pos, _pending_spawn_yaw)


func _on_shop_purchase_completed(_item_id: String, _price: int, _new_qty: int) -> void:
	if GameManager.current_state == GameManager.GameState.LOADING or GameManager.current_state == GameManager.GameState.MAIN_MENU:
		return
	SaveManager.mark_dirty("shop_purchase", true)


func _on_world_flag_changed(_flag_id: StringName, _value: Variant) -> void:
	if GameManager.current_state == GameManager.GameState.LOADING or GameManager.current_state == GameManager.GameState.MAIN_MENU:
		return
	SaveManager.mark_dirty("world_flag", true)


func _on_landmark_entered(landmark_id: String, _display_name: String) -> void:
	if GameManager.current_state == GameManager.GameState.LOADING or GameManager.current_state == GameManager.GameState.MAIN_MENU:
		return
	if _world_state != null and _world_state.unlock_location(landmark_id):
		SaveManager.mark_dirty("landmark_unlocked", true)


func _on_dialogue_ended(npc_id: String) -> void:
	if GameManager.current_state == GameManager.GameState.LOADING or GameManager.current_state == GameManager.GameState.MAIN_MENU:
		return
	if _npc_spawner != null and not npc_id.is_empty():
		_npc_spawner.record_npc_interaction(npc_id)
		SaveManager.mark_dirty("npc_interaction", false)


func _on_game_state_changed(new_state: int, _prev_state: int) -> void:
	_sync_time_pause_state(new_state as GameManager.GameState)


func _sync_time_pause_state(state: GameManager.GameState) -> void:
	if _time_of_day == null or not is_instance_valid(_time_of_day):
		return
	_time_of_day.paused = (
		state == GameManager.GameState.BOOT
		or state == GameManager.GameState.MAIN_MENU
		or state == GameManager.GameState.LOADING
	)
