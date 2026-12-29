# TrafficManager — Persistent unified AI traffic orchestrator under MainWorld/TrafficManager.
# Coordinates Stage 4 pooling/chunks, Stage 5 junctions/signals, Stage 6 crossing advisor,
# Stage 7 player/motorcycle protection & pooled audio, and Stage 8 LOD scheduling/caps.
# Zero new autoloads; never owns chunk scenes; never touches player motorcycle collision mask.
class_name TrafficManager
extends Node3D

@export_group("Scene & Node References")
@export var motorcycle_scene: PackedScene
@export var car_scene: PackedScene
@export var pool_container_path: NodePath = NodePath("ActivePool")
@export var player_path: NodePath
@export var player_motorcycle_path: NodePath
@export var world_manager_path: NodePath

@export_group("Simulation Tuning")
@export var spawn_interval_sec: float = 1.6
@export var auto_simulate: bool = true

var _pool_container: Node3D = null
var _player: Node3D = null
var _player_motorcycle: Node3D = null
var _world_manager: Node3D = null

var _road_net: RoadNetwork = null
var _pool: TrafficPool = TrafficPool.new()
var _junction_ctrl: JunctionController = JunctionController.new()
var _crossing_advisor: PedestrianCrossingAdvisor = PedestrianCrossingAdvisor.new()
var _lod_scheduler: TrafficLodScheduler = TrafficLodScheduler.new()
var _audio_pool: TrafficAudioPool = null
var _signal_visual_ew: TrafficSignalVisual = null
var _signal_visual_ns: TrafficSignalVisual = null

var _loaded_chunk_keys: Dictionary = {} # "cx_cz" -> true
var _last_far_flags: Dictionary = {} # vehicle_id -> bool
var _graphics_tier: String = "low"
var _active_cap: int = TrafficSpawnPolicy.CAP_LOW
var _spawn_timer: float = 0.0
var _spawn_cursor: int = 0
var _route_cursor: int = 0
var _category_cursor: int = 0
var _simulation_paused: bool = false
var _overlay_slowdown: bool = false
var _audio_timer: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	_pool_container = get_node_or_null(pool_container_path) as Node3D
	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as Node3D
	if not player_motorcycle_path.is_empty():
		_player_motorcycle = get_node_or_null(player_motorcycle_path) as Node3D
	if not world_manager_path.is_empty():
		_world_manager = get_node_or_null(world_manager_path) as Node3D

	_pool.configure(_pool_container, motorcycle_scene, car_scene)
	_road_net = DataRegistry.get_road_network()
	_junction_ctrl.setup(_road_net)
	_crossing_advisor.setup(_road_net)
	_graphics_tier = SettingsManager.graphics_tier
	_active_cap = SettingsManager.get_traffic_active_cap()
	_setup_audio_pool()
	_setup_signal_visuals()
	_sync_initial_loaded_chunks()
	_connect_events()
	_on_game_state_changed(GameManager.current_state, GameManager.current_state)
	_initialized = true


func _exit_tree() -> void:
	_disconnect_events()
	if _audio_pool != null and is_instance_valid(_audio_pool):
		_audio_pool.stop_all()
	_pool.clear_and_free()
	_lod_scheduler.clear()
	_last_far_flags.clear()


func _physics_process(delta: float) -> void:
	if not _initialized or not auto_simulate:
		return
	step_simulation(delta)


func configure_for_test(
	road_net: RoadNetwork,
	initial_tier: String = "low",
	pool_container: Node3D = null,
	bike_scene: PackedScene = null,
	car_scene: PackedScene = null
) -> void:
	_road_net = road_net
	_pool_container = pool_container
	_pool.clear_and_free()
	_pool.configure(_pool_container, bike_scene, car_scene)
	_junction_ctrl.setup(_road_net)
	_crossing_advisor.setup(_road_net)
	_lod_scheduler.clear()
	_last_far_flags.clear()
	_graphics_tier = initial_tier
	_active_cap = TrafficSpawnPolicy.get_cap_for_tier(initial_tier)
	_loaded_chunk_keys.clear()
	_spawn_timer = 0.0
	_spawn_cursor = 0
	_route_cursor = 0
	_category_cursor = 0
	_audio_timer = 0.0
	_simulation_paused = false
	_overlay_slowdown = false
	_initialized = true


func set_player_reference(player_node: Node3D) -> void:
	_player = player_node


func set_player_motorcycle_reference(bike_node: Node3D) -> void:
	_player_motorcycle = bike_node


func set_graphics_tier(tier: String) -> void:
	_graphics_tier = tier
	_active_cap = TrafficSpawnPolicy.get_cap_for_tier(tier)
	_apply_shadow_tier_to_active()
	enforce_active_cap()


func get_active_cap() -> int:
	return _active_cap


func get_active_count() -> int:
	return _pool.get_active_count()


func get_inactive_pool_count() -> int:
	return _pool.get_inactive_count()


func get_pool() -> TrafficPool:
	return _pool


func get_junction_controller() -> JunctionController:
	return _junction_ctrl


func get_crossing_advisor() -> PedestrianCrossingAdvisor:
	return _crossing_advisor


func get_lod_scheduler() -> TrafficLodScheduler:
	return _lod_scheduler


func is_chunk_marked_loaded(coord: Vector2i) -> bool:
	return _loaded_chunk_keys.has(TrafficSpawnPolicy.chunk_key(coord))


func notify_chunk_loaded(coord: Vector2i) -> void:
	_loaded_chunk_keys[TrafficSpawnPolicy.chunk_key(coord)] = true


func notify_chunk_unloading(coord: Vector2i) -> void:
	_loaded_chunk_keys.erase(TrafficSpawnPolicy.chunk_key(coord))
	if _road_net == null:
		return
	var to_release: Array[String] = []
	for vid: String in _pool.get_active_ids():
		var v: TrafficVehicleBase = _pool.get_active_vehicle(vid)
		if v == null:
			to_release.append(vid)
			continue
		if not TrafficSpawnPolicy.are_segment_chunks_loaded(_road_net, v.current_segment_id, _loaded_chunk_keys):
			to_release.append(vid)
	for vid: String in to_release:
		despawn_vehicle(vid)


func try_spawn_on_segment(segment_id: String, category: String, force_ignore_player_dist: bool = false) -> String:
	if _road_net == null or not _road_net.is_valid():
		return ""
	if _pool.get_active_count() >= _active_cap:
		return ""
	var has_p: bool = _has_valid_player() and not force_ignore_player_dist
	var p_pos: Vector3 = _get_player_position()
	var p_fwd: Vector3 = _get_player_forward()
	var existing: Array[Vector3] = _collect_active_positions(not force_ignore_player_dist)

	if not TrafficSpawnPolicy.is_valid_spawn_candidate(
		_road_net,
		segment_id,
		category,
		_loaded_chunk_keys,
		has_p,
		p_pos,
		p_fwd,
		existing
	):
		return ""

	var slot: Dictionary = _pool.acquire(category)
	if slot.is_empty():
		return ""
	var vid: String = str(slot["vehicle_id"])
	var vehicle: TrafficVehicleBase = slot["vehicle"] as TrafficVehicleBase
	if not vehicle.assign_road_segment(_road_net, segment_id, true):
		_pool.release(vid)
		return ""
	_apply_shadow_tier(vehicle)
	vehicle.set_active(true)
	return vid


func try_spawn_next() -> String:
	if _road_net == null or not _road_net.is_valid():
		return ""
	if _pool.get_active_count() >= _active_cap:
		return ""
	var spawn_ids: Array[String] = _road_net.get_spawn_segment_ids()
	if spawn_ids.is_empty():
		return ""

	var cat: String = "motorcycle" if (_category_cursor % 3 != 0) else "car"
	_category_cursor += 1
	var tries: int = spawn_ids.size()
	for i: int in range(tries):
		var seg_id: String = spawn_ids[(_spawn_cursor + i) % tries]
		var vid: String = try_spawn_on_segment(seg_id, cat)
		if vid.is_empty() and cat == "car":
			vid = try_spawn_on_segment(seg_id, "motorcycle")
		if not vid.is_empty():
			_spawn_cursor = (_spawn_cursor + i + 1) % tries
			return vid
	return ""


func despawn_vehicle(vehicle_id: String) -> bool:
	_junction_ctrl.release_vehicle(vehicle_id)
	_lod_scheduler.forget_vehicle(vehicle_id)
	_last_far_flags.erase(vehicle_id)
	return _pool.release(vehicle_id)


func enforce_active_cap() -> int:
	var active_count: int = _pool.get_active_count()
	if active_count <= _active_cap:
		return 0
	var ids: Array[String] = _pool.get_active_ids()
	if _has_valid_player():
		var p_pos: Vector3 = _get_player_position()
		ids.sort_custom(func(a: String, b: String) -> bool:
			var va: TrafficVehicleBase = _pool.get_active_vehicle(a)
			var vb: TrafficVehicleBase = _pool.get_active_vehicle(b)
			var da: float = TrafficVehicleMath.horizontal_distance(va.position, p_pos) if va != null else INF
			var db: float = TrafficVehicleMath.horizontal_distance(vb.position, p_pos) if vb != null else INF
			return da > db
		)
	var removed: int = 0
	var idx: int = 0
	while _pool.get_active_count() > _active_cap and idx < ids.size():
		if despawn_vehicle(ids[idx]):
			removed += 1
		idx += 1
	return removed


func get_vehicle_snapshots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v: TrafficVehicleBase in _pool.get_active_vehicles():
		if v != null and is_instance_valid(v):
			out.append(v.get_state_snapshot())
	return out


func evaluate_pedestrian_crossing(current_crossing_state: int, ped_pos: Vector3, waited_sec: float) -> Dictionary:
	return _crossing_advisor.evaluate_pedestrian_crossing_state(
		current_crossing_state as PedestrianCrossingAdvisor.CrossingState,
		ped_pos,
		get_vehicle_snapshots(),
		waited_sec
	)


func get_perf_snapshot() -> Dictionary:
	var near_c: int = 0
	var med_c: int = 0
	var far_c: int = 0
	var has_p: bool = _has_valid_player()
	var p_pos: Vector3 = _get_player_position()
	for vid: String in _pool.get_active_ids():
		var v: TrafficVehicleBase = _pool.get_active_vehicle(vid)
		if v == null:
			continue
		var d: float = TrafficVehicleMath.horizontal_distance(v.position, p_pos) if has_p else 0.0
		var b: TrafficLodScheduler.SimBucket = TrafficLodScheduler.classify_distance(d, bool(_last_far_flags.get(vid, false)))
		if b == TrafficLodScheduler.SimBucket.NEAR:
			near_c += 1
		elif b == TrafficLodScheduler.SimBucket.MEDIUM:
			med_c += 1
		else:
			far_c += 1
	return {
		"tier": _graphics_tier,
		"active_count": _pool.get_active_count(),
		"inactive_count": _pool.get_inactive_count(),
		"active_cap": _active_cap,
		"instantiated_total": _pool.get_total_instantiated_count(),
		"reused_total": _pool.get_total_reused_count(),
		"near_count": near_c,
		"medium_count": med_c,
		"far_count": far_c,
		"junction_reservations": _junction_ctrl.get_reservation_count(),
		"audio_voices_active": _audio_pool.get_active_voice_count() if _audio_pool != null else 0,
	}


func step_simulation(delta: float) -> void:
	if _simulation_paused or delta <= 0.0 or not TrafficVehicleMath.is_finite_float(delta):
		if _audio_pool != null:
			_audio_pool.set_suspended(true)
		return
	if _road_net == null or not _road_net.is_valid():
		return
	if _audio_pool != null:
		_audio_pool.set_suspended(false)

	_junction_ctrl.step(delta)
	_update_signal_visuals()
	_lod_scheduler.advance_frame()

	var has_p: bool = _has_valid_player()
	var p_pos: Vector3 = _get_player_position()
	var has_bike: bool = _player_motorcycle != null and is_instance_valid(_player_motorcycle)
	var bike_pos: Vector3 = (_player_motorcycle.global_position if _player_motorcycle.is_inside_tree() else _player_motorcycle.position) if has_bike else Vector3.ZERO
	var other_positions: Array[Vector3] = []
	for v: TrafficVehicleBase in _pool.get_active_vehicles():
		other_positions.append(v.position)

	var to_despawn: Array[String] = []
	var active_ids: Array[String] = _pool.get_active_ids()

	for vid: String in active_ids:
		var v: TrafficVehicleBase = _pool.get_active_vehicle(vid)
		if v == null or not v.is_route_valid():
			to_despawn.append(vid)
			continue
		if not TrafficSpawnPolicy.are_segment_chunks_loaded(_road_net, v.current_segment_id, _loaded_chunk_keys):
			to_despawn.append(vid)
			continue
		if TrafficSpawnPolicy.should_despawn_for_distance(v.position, has_p, p_pos):
			to_despawn.append(vid)
			continue

		var dist_p: float = TrafficVehicleMath.horizontal_distance(v.position, p_pos) if has_p else 0.0
		var bucket: TrafficLodScheduler.SimBucket = TrafficLodScheduler.classify_distance(dist_p, bool(_last_far_flags.get(vid, false)))
		_last_far_flags[vid] = (bucket == TrafficLodScheduler.SimBucket.FAR)
		var eff_delta: float = _lod_scheduler.consume_step_delta(vid, bucket, delta, vid.hash())
		if eff_delta <= 0.0:
			continue

		# Stage 5: Junction stop-line / signal / priority rule evaluation
		var dist_to_end: float = TrafficVehicleMath.remaining_polyline_distance(v.position, v.waypoints, v.current_waypoint_index)
		var junc_res: Dictionary = _junction_ctrl.evaluate_approach(
			vid,
			v.current_segment_id,
			v.travel_direction,
			dist_to_end,
			v.current_speed_mps
		)
		var must_stop: bool = str(junc_res.get("action", "PROCEED")) != "PROCEED"

		# Stage 7: Player, parked/riding motorcycle, and lead-vehicle protection
		var obs_res: Dictionary = TrafficPlayerAwareness.evaluate_forward_obstacle(
			v.position,
			v.travel_direction,
			v.get_vehicle_category(),
			has_p,
			p_pos,
			has_bike,
			bike_pos,
			other_positions
		)
		var speed_scale: float = float(obs_res.get("speed_scale", 1.0))
		if str(obs_res.get("action", "CRUISE")) == "STOP":
			must_stop = true
		if _overlay_slowdown:
			speed_scale *= 0.55

		var seg_limit: float = float(_road_net.get_segment(v.current_segment_id).get("speed_limit_mps", v.vehicle_data.max_speed_mps))
		v.request_stop(must_stop)
		v.set_target_speed(seg_limit * speed_scale)
		v.step_movement(eff_delta)

		if v.is_route_completed:
			var cur_seg: String = v.current_segment_id
			_junction_ctrl.release_vehicle(vid)
			if TrafficSpawnPolicy.is_despawn_port(_road_net, cur_seg):
				if TrafficSpawnPolicy.can_safely_recycle_near_player(v.position, has_p, p_pos):
					to_despawn.append(vid)
				continue
			var next_seg: String = TrafficSpawnPolicy.choose_next_segment(
				_road_net,
				cur_seg,
				v.get_vehicle_category(),
				_loaded_chunk_keys,
				_route_cursor
			)
			_route_cursor += 1
			if next_seg.is_empty():
				to_despawn.append(vid)
			else:
				var prev_speed: float = v.current_speed_mps
				if v.assign_road_segment(_road_net, next_seg, true):
					v.current_speed_mps = prev_speed
					v.set_active(true)
				else:
					to_despawn.append(vid)

	for vid: String in to_despawn:
		despawn_vehicle(vid)

	_spawn_timer += delta
	if _spawn_timer >= spawn_interval_sec:
		_spawn_timer = 0.0
		if _pool.get_active_count() < _active_cap:
			try_spawn_next()

	_audio_timer += delta
	if _audio_pool != null and _audio_timer >= 0.15:
		_audio_timer = 0.0
		_audio_pool.update_nearest_vehicles(p_pos, _pool.get_active_vehicles())


func clear_active_traffic() -> void:
	if _audio_pool != null and is_instance_valid(_audio_pool):
		_audio_pool.stop_all()
	for vid: String in _pool.get_active_ids():
		despawn_vehicle(vid)
	_spawn_timer = 0.0
	_audio_timer = 0.0


func release_all_and_cleanup() -> void:
	if _audio_pool != null and is_instance_valid(_audio_pool):
		_audio_pool.stop_all()
	for vid: String in _pool.get_active_ids():
		_junction_ctrl.release_vehicle(vid)
	_pool.clear_and_free()
	_lod_scheduler.clear()
	_last_far_flags.clear()
	_loaded_chunk_keys.clear()
	_spawn_timer = 0.0
	_audio_timer = 0.0


func _setup_audio_pool() -> void:
	_audio_pool = TrafficAudioPool.new()
	_audio_pool.name = "TrafficAudioPool"
	add_child(_audio_pool)


func _setup_signal_visuals() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var junc: Dictionary = _road_net.get_junction("junc_bazaar_central") if _road_net != null else {}
	if junc.is_empty():
		return
	_signal_visual_ew = TrafficSignalVisual.new()
	_signal_visual_ew.name = "BazaarSignalEW"
	_signal_visual_ew.position = Vector3(-4.8, 0.0, -5.6)
	add_child(_signal_visual_ew)
	_signal_visual_ns = TrafficSignalVisual.new()
	_signal_visual_ns.name = "BazaarSignalNS"
	_signal_visual_ns.position = Vector3(4.8, 0.0, 5.6)
	add_child(_signal_visual_ns)
	_update_signal_visuals()


func _update_signal_visuals() -> void:
	if _signal_visual_ew != null and is_instance_valid(_signal_visual_ew):
		_signal_visual_ew.apply_signal_state(_junction_ctrl.get_signal_state("junc_bazaar_central", "ew"))
	if _signal_visual_ns != null and is_instance_valid(_signal_visual_ns):
		_signal_visual_ns.apply_signal_state(_junction_ctrl.get_signal_state("junc_bazaar_central", "ns"))


func _apply_shadow_tier_to_active() -> void:
	for v: TrafficVehicleBase in _pool.get_active_vehicles():
		_apply_shadow_tier(v)


func _apply_shadow_tier(vehicle: TrafficVehicleBase) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var cast_mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if TrafficLodScheduler.should_cast_shadows(_graphics_tier)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for child: Node in vehicle.find_children("*", "MeshInstance3D", true, false):
		if child is MeshInstance3D:
			(child as MeshInstance3D).cast_shadow = cast_mode


func _connect_events() -> void:
	EventBus.chunk_loaded.connect(_on_chunk_loaded)
	EventBus.chunk_unloading.connect(_on_chunk_unloading)
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.game_state_changed.connect(_on_game_state_changed)


func _disconnect_events() -> void:
	if EventBus.chunk_loaded.is_connected(_on_chunk_loaded):
		EventBus.chunk_loaded.disconnect(_on_chunk_loaded)
	if EventBus.chunk_unloading.is_connected(_on_chunk_unloading):
		EventBus.chunk_unloading.disconnect(_on_chunk_unloading)
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)


func _sync_initial_loaded_chunks() -> void:
	if _world_manager == null or not is_instance_valid(_world_manager):
		return
	if not _world_manager.has_method("is_chunk_loaded"):
		return
	for coord: Vector2i in DataRegistry.get_all_chunk_coords():
		if bool(_world_manager.call("is_chunk_loaded", coord)):
			notify_chunk_loaded(coord)


func _on_chunk_loaded(chunk_coord: Vector2i, _chunk_node: Node3D) -> void:
	notify_chunk_loaded(chunk_coord)


func _on_chunk_unloading(chunk_coord: Vector2i) -> void:
	notify_chunk_unloading(chunk_coord)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier":
		set_graphics_tier(SettingsManager.graphics_tier)


func _on_game_state_changed(new_state: int, _previous_state: int) -> void:
	_simulation_paused = TrafficPlayerAwareness.is_state_paused_for_traffic(new_state)
	_overlay_slowdown = TrafficPlayerAwareness.is_state_interactive_overlay(new_state)
	if new_state == GameManager.GameState.LOADING:
		clear_active_traffic()
	if _audio_pool != null and is_instance_valid(_audio_pool):
		_audio_pool.set_suspended(_simulation_paused)


func _collect_active_positions(include_player_motorcycle: bool = true) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for v: TrafficVehicleBase in _pool.get_active_vehicles():
		out.append(v.position)
	if include_player_motorcycle and _player_motorcycle != null and is_instance_valid(_player_motorcycle):
		out.append(_player_motorcycle.global_position if _player_motorcycle.is_inside_tree() else _player_motorcycle.position)
	return out


func _has_valid_player() -> bool:
	return _player != null and is_instance_valid(_player)


func _get_player_position() -> Vector3:
	if not _has_valid_player():
		return Vector3.ZERO
	return _player.global_position if _player.is_inside_tree() else _player.position


func _get_player_forward() -> Vector3:
	if not _has_valid_player():
		return Vector3(0.0, 0.0, -1.0)
	if _player.is_inside_tree():
		return -_player.global_transform.basis.z
	return -_player.transform.basis.z
