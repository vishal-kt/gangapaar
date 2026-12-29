# test_phase7_traffic_vehicles.gd — Focused Phase 7 Stage 3 headless checks (18 checks).
# Covers AI motorcycle & car foundations, kinematics, Indian LHT direction, anti-overshoot,
# invalid/disallowed segments, collision isolation, reset, and zero autoload coupling.
extends RefCounted

const _BikeScenePath: String = "res://scenes/traffic/vehicles/traffic_motorcycle.tscn"
const _CarScenePath: String = "res://scenes/traffic/vehicles/traffic_car.tscn"
const _PlayerBikeScenePath: String = "res://scenes/vehicles/motorcycle.tscn"
const _RoadNetPath: String = "res://data/locations/road_network.json"
const _ChunksPath: String = "res://data/locations/world_chunks.json"

const _TrafficScripts: Array[String] = [
	"res://scripts/traffic/vehicles/traffic_vehicle_data.gd",
	"res://scripts/traffic/vehicles/traffic_vehicle_math.gd",
	"res://scripts/traffic/vehicles/traffic_vehicle_base.gd",
	"res://scripts/traffic/vehicles/traffic_motorcycle.gd",
	"res://scripts/traffic/vehicles/traffic_car.gd",
]


static func run_all() -> Dictionary:
	var state: Dictionary = {"passed": 0, "failed": 0, "errors": []}
	var road_net: RoadNetwork = _load_real_road_network()

	_test_01_scenes_load_and_instantiate(state)
	_test_02_base_initialization_defaults(state)
	_test_03_vehicle_categories(state)
	_test_04_valid_segment_assignment(state, road_net)
	_test_05_waypoint_progression_to_completion(state, road_net)
	_test_06_movement_toward_target_position(state, road_net)
	_test_07_cardinal_directions_indian_lht(state, road_net)
	_test_08_acceleration_behavior(state)
	_test_09_deceleration_and_stop_request(state)
	_test_10_smooth_steering_turn_clamp(state)
	_test_11_short_segment_overshoot_prevention(state)
	_test_12_invalid_and_missing_segment_handling(state, road_net)
	_test_13_disallowed_category_rejection(state, road_net)
	_test_14_reset_vehicle_state(state, road_net)
	_test_15_dimensions_and_collision_isolation(state, road_net)
	_test_16_inactive_and_bad_delta_safety(state)
	_test_17_motorcycle_lean_and_wheel_spin(state)
	_test_18_player_bike_untouched_and_decoupled(state)
	return state


static func _assert(state: Dictionary, cond: bool, label: String) -> void:
	if cond:
		state["passed"] = int(state["passed"]) + 1
	else:
		state["failed"] = int(state["failed"]) + 1
		(state["errors"] as Array).append("Phase7.3: " + label)


static func _load_json_dict(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}


static func _load_file_text(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var txt: String = f.get_as_text()
	f.close()
	return txt


static func _load_real_road_network() -> RoadNetwork:
	var chunks_dict: Dictionary = _load_json_dict(_ChunksPath)
	var chunk_coords: Array[Vector2i] = []
	var raw_chunks: Variant = chunks_dict.get("chunks", [])
	if raw_chunks is Array:
		for item: Variant in (raw_chunks as Array):
			if item is Dictionary:
				var d: Dictionary = item as Dictionary
				var coord_arr: Variant = d.get("coord", [])
				if coord_arr is Array and (coord_arr as Array).size() == 2:
					chunk_coords.append(Vector2i(int((coord_arr as Array)[0]), int((coord_arr as Array)[1])))
	var rn: RoadNetwork = RoadNetwork.new()
	rn.load_and_validate(_load_json_dict(_RoadNetPath), chunk_coords)
	return rn


static func _test_01_scenes_load_and_instantiate(state: Dictionary) -> void:
	var bike_res: Resource = load(_BikeScenePath)
	var car_res: Resource = load(_CarScenePath)
	var ok: bool = bike_res is PackedScene and car_res is PackedScene
	if ok:
		var bike: Node = (bike_res as PackedScene).instantiate()
		var car: Node = (car_res as PackedScene).instantiate()
		ok = bike is TrafficMotorcycle and bike is TrafficVehicleBase and car is TrafficCar and car is TrafficVehicleBase
		if bike != null:
			bike.free()
		if car != null:
			car.free()
	_assert(state, ok, "01 both AI traffic vehicle scenes load and instantiate as typed subclasses")


static func _test_02_base_initialization_defaults(state: Dictionary) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var car: TrafficCar = TrafficCar.new()
	var ok: bool = (
		not bike.is_active
		and not bike.is_route_completed
		and not bike.is_route_valid()
		and bike.current_segment_id.is_empty()
		and bike.current_speed_mps == 0.0
		and not car.is_active
		and not car.is_route_completed
		and not car.is_route_valid()
		and car.current_segment_id.is_empty()
		and car.current_speed_mps == 0.0
	)
	bike.free()
	car.free()
	_assert(state, ok, "02 fresh AI vehicles start inactive with zero speed and empty route")


static func _test_03_vehicle_categories(state: Dictionary) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var car: TrafficCar = TrafficCar.new()
	var ok: bool = (
		bike.get_vehicle_category() == "motorcycle"
		and car.get_vehicle_category() == "car"
		and bike.vehicle_data != null and bike.vehicle_data.is_config_valid()
		and car.vehicle_data != null and car.vehicle_data.is_config_valid()
	)
	bike.free()
	car.free()
	_assert(state, ok, "03 vehicle categories and default TrafficVehicleData configs are valid")


static func _test_04_valid_segment_assignment(state: Dictionary, rn: RoadNetwork) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var car: TrafficCar = TrafficCar.new()
	var b_ok: bool = bike.assign_road_segment(rn, "seg_main_bazaar_w_eb")
	var c_ok: bool = car.assign_road_segment(rn, "seg_main_bazaar_w_eb")
	var wps: Array[Vector3] = rn.get_segment_waypoints("seg_main_bazaar_w_eb")
	var ok: bool = (
		rn.is_valid()
		and b_ok and c_ok
		and bike.is_route_valid() and car.is_route_valid()
		and bike.travel_direction == "eb" and car.travel_direction == "eb"
		and bike.current_segment_id == "seg_main_bazaar_w_eb"
		and bike.waypoints.size() >= 2
		and absf(bike.position.x - wps[0].x) < 0.01
		and absf(bike.position.z - wps[0].z) < 0.01
	)
	bike.free()
	car.free()
	_assert(state, ok, "04 valid road_network.json segment assigns cleanly to both bike and car")


static func _test_05_waypoint_progression_to_completion(state: Dictionary, rn: RoadNetwork) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	bike.assign_road_segment(rn, "seg_main_bazaar_w_eb")
	bike.set_active(true)
	var completed_ids: Array[String] = []
	var wp_hits: Array[int] = []
	bike.segment_completed.connect(func(sid: String) -> void: completed_ids.append(sid))
	bike.waypoint_reached.connect(func(_sid: String, idx: int) -> void: wp_hits.append(idx))
	for _i: int in range(600):
		if bike.is_route_completed:
			break
		bike.step_movement(0.05)
	var last_wp: Vector3 = bike.waypoints[bike.waypoints.size() - 1]
	var end_dist: float = TrafficVehicleMath.horizontal_distance(bike.position, last_wp)
	var ok: bool = (
		bike.is_route_completed
		and completed_ids.size() == 1 and completed_ids[0] == "seg_main_bazaar_w_eb"
		and not wp_hits.is_empty()
		and end_dist < 0.01
		and bike.current_speed_mps == 0.0
	)
	bike.free()
	_assert(state, ok, "05 vehicle progresses through all waypoints and completes segment cleanly")


static func _test_06_movement_toward_target_position(state: Dictionary, rn: RoadNetwork) -> void:
	var car: TrafficCar = TrafficCar.new()
	car.assign_road_segment(rn, "seg_main_bazaar_e_wb")
	car.set_active(true)
	var target_wp: Vector3 = car.waypoints[1]
	var d_before: float = TrafficVehicleMath.horizontal_distance(car.position, target_wp)
	for _i: int in range(10):
		car.step_movement(0.1)
	var d_after: float = TrafficVehicleMath.horizontal_distance(car.position, target_wp)
	var ok: bool = d_after < d_before and absf(car.position.y - car.ground_collision_y) < 0.001
	car.free()
	_assert(state, ok, "06 active vehicle moves strictly toward next waypoint at ground_collision_y")


static func _test_07_cardinal_directions_indian_lht(state: Dictionary, rn: RoadNetwork) -> void:
	var yaw_eb: float = TrafficVehicleMath.compute_yaw_for_direction(RoadNetwork.get_direction_vector("eb"))
	var yaw_wb: float = TrafficVehicleMath.compute_yaw_for_direction(RoadNetwork.get_direction_vector("wb"))
	var yaw_sb: float = TrafficVehicleMath.compute_yaw_for_direction(RoadNetwork.get_direction_vector("sb"))
	var yaw_nb: float = TrafficVehicleMath.compute_yaw_for_direction(RoadNetwork.get_direction_vector("nb"))
	var eb_off: Vector2 = RoadNetwork.compute_left_hand_lane_offset("eb", 2.0)
	var wb_off: Vector2 = RoadNetwork.compute_left_hand_lane_offset("wb", 2.0)
	var sb_off: Vector2 = RoadNetwork.compute_left_hand_lane_offset("sb", 2.0)
	var nb_off: Vector2 = RoadNetwork.compute_left_hand_lane_offset("nb", 2.0)
	var ok: bool = (
		rn.driving_side == "left"
		and absf(yaw_eb - (-PI * 0.5)) < 0.001
		and absf(yaw_wb - (PI * 0.5)) < 0.001
		and absf(absf(yaw_sb) - PI) < 0.001
		and absf(yaw_nb) < 0.001
		and eb_off.y < 0.0 and wb_off.y > 0.0 and sb_off.x > 0.0 and nb_off.x < 0.0
	)
	_assert(state, ok, "07 yaw angles (-Z forward) and Indian LHT offsets match all four cardinal directions")


static func _test_08_acceleration_behavior(state: Dictionary) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var wps: Array[Vector3] = [Vector3(0, 0.08, -2), Vector3(100, 0.08, -2)]
	bike.assign_route_waypoints("test_accel", "eb", wps, 6.0)
	bike.set_active(true)
	bike.step_movement(0.2)
	var s1: float = bike.current_speed_mps
	bike.step_movement(0.2)
	var s2: float = bike.current_speed_mps
	for _i: int in range(30):
		bike.step_movement(0.2)
	var s_final: float = bike.current_speed_mps
	var ok: bool = s1 > 0.0 and s2 > s1 and s_final <= 6.0001 and absf(s_final - 6.0) < 0.05
	bike.free()
	_assert(state, ok, "08 vehicle accelerates monotonically and clamps to target/max speed")


static func _test_09_deceleration_and_stop_request(state: Dictionary) -> void:
	var car: TrafficCar = TrafficCar.new()
	var wps: Array[Vector3] = [Vector3(0, 0.08, -2), Vector3(120, 0.08, -2)]
	car.assign_route_waypoints("test_decel", "eb", wps, 6.0)
	car.set_active(true)
	for _i: int in range(25):
		car.step_movement(0.1)
	var peak: float = car.current_speed_mps
	car.request_stop(true)
	car.step_movement(0.1)
	var slowed: float = car.current_speed_mps
	for _i: int in range(30):
		car.step_movement(0.1)
	var ok: bool = peak > 4.0 and slowed < peak and car.current_speed_mps == 0.0
	car.free()
	_assert(state, ok, "09 request_stop smoothly decelerates vehicle to zero without negative speed")


static func _test_10_smooth_steering_turn_clamp(state: Dictionary) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var car: TrafficCar = TrafficCar.new()
	var start_yaw: float = 0.0 # facing -Z
	var target_yaw: float = -PI * 0.5 # facing +X (90 deg right turn)
	var dt: float = 0.1
	var next_car_yaw: float = TrafficVehicleMath.step_yaw_towards(start_yaw, target_yaw, car.vehicle_data.max_turn_rate_rad, dt)
	var delta_yaw: float = absf(TrafficVehicleMath.wrap_angle_diff(next_car_yaw, start_yaw))
	var ok: bool = (
		delta_yaw > 0.0
		and delta_yaw <= car.vehicle_data.max_turn_rate_rad * dt + 0.0001
		and delta_yaw < absf(target_yaw)
		and car.vehicle_data.max_turn_rate_rad < bike.vehicle_data.max_turn_rate_rad
	)
	bike.free()
	car.free()
	_assert(state, ok, "10 turning clamps per-step yaw change and car turns more conservatively than bike")


static func _test_11_short_segment_overshoot_prevention(state: Dictionary) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var wps: Array[Vector3] = [Vector3(0, 0.08, -2), Vector3(1.0, 0.08, -2)]
	var assigned: bool = bike.assign_route_waypoints("test_short", "eb", wps, 7.5)
	bike.set_active(true)
	bike.current_speed_mps = 7.5
	bike.step_movement(0.5) # 3.75 m raw budget >> 1.0 m segment length
	var ok: bool = (
		assigned
		and bike.is_route_completed
		and bike.position.x <= 1.0001
		and absf(bike.position.x - 1.0) < 0.01
		and bike.current_speed_mps == 0.0
	)
	bike.free()
	_assert(state, ok, "11 short segment with large step delta completes cleanly without overshooting")


static func _test_12_invalid_and_missing_segment_handling(state: Dictionary, rn: RoadNetwork) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var empty_wps: Array[Vector3] = []
	var one_wp: Array[Vector3] = [Vector3(0, 0, 0)]
	var nan_wps: Array[Vector3] = [Vector3(0, 0, 0), Vector3(NAN, 0, 5)]
	var zero_wps: Array[Vector3] = [Vector3(2, 0.08, 2), Vector3(2, 0.08, 2)]
	var valid_wps: Array[Vector3] = [Vector3(0, 0.08, 0), Vector3(10, 0.08, 0)]
	var ok: bool = (
		not bike.assign_road_segment(null, "seg_main_bazaar_w_eb")
		and not bike.assign_road_segment(rn, "")
		and not bike.assign_road_segment(rn, "seg_does_not_exist")
		and not bike.assign_route_waypoints("e", "eb", empty_wps, 5.0)
		and not bike.assign_route_waypoints("o", "eb", one_wp, 5.0)
		and not bike.assign_route_waypoints("n", "eb", nan_wps, 5.0)
		and not bike.assign_route_waypoints("z", "eb", zero_wps, 5.0)
		and not bike.assign_route_waypoints("d", "diagonal", valid_wps, 5.0)
		and not bike.is_route_valid()
		and bike.current_segment_id.is_empty()
	)
	bike.free()
	_assert(state, ok, "12 invalid, missing, NaN, zero-length, and bad-direction segments fail safely")


static func _test_13_disallowed_category_rejection(state: Dictionary, rn: RoadNetwork) -> void:
	var car: TrafficCar = TrafficCar.new()
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var car_rejected: bool = not car.assign_road_segment(rn, "seg_dirt_n_sb")
	var bike_accepted: bool = bike.assign_road_segment(rn, "seg_dirt_n_sb")
	var ok: bool = car_rejected and bike_accepted and not car.is_route_valid() and bike.is_route_valid()
	car.free()
	bike.free()
	_assert(state, ok, "13 narrow motorcycle-only segment rejects car and accepts motorcycle")


static func _test_14_reset_vehicle_state(state: Dictionary, rn: RoadNetwork) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	bike.assign_road_segment(rn, "seg_main_bazaar_w_eb")
	bike.set_active(true)
	bike.step_movement(0.25)
	bike.request_stop(true)
	bike.reset_vehicle_state()
	var ok: bool = (
		not bike.is_active
		and not bike.is_route_completed
		and not bike.is_route_valid()
		and not bike.stop_requested
		and bike.current_segment_id.is_empty()
		and bike.waypoints.is_empty()
		and bike.current_speed_mps == 0.0
		and bike.target_speed_mps == 0.0
		and bike.wheel_spin_rad == 0.0
		and bike.get_current_lean_rad() == 0.0
		and bike.velocity == Vector3.ZERO
	)
	bike.free()
	_assert(state, ok, "14 reset_vehicle_state clears route, flags, speed, lean, and wheel spin")


static func _test_15_dimensions_and_collision_isolation(state: Dictionary, rn: RoadNetwork) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var car: TrafficCar = TrafficCar.new()
	var bd: Vector3 = bike.get_vehicle_dimensions()
	var cd: Vector3 = car.get_vehicle_dimensions()
	var bike_clear: Dictionary = rn.vehicle_clearances.get("motorcycle", {}) as Dictionary
	var car_clear: Dictionary = rn.vehicle_clearances.get("car", {}) as Dictionary
	var ok: bool = (
		absf(bd.x - float(bike_clear.get("width_m", -1.0))) < 0.01
		and absf(bd.z - float(bike_clear.get("length_m", -1.0))) < 0.01
		and absf(cd.x - float(car_clear.get("width_m", -1.0))) < 0.01
		and absf(cd.z - float(car_clear.get("length_m", -1.0))) < 0.01
		and bike.collision_layer == 8 and bike.collision_mask == 1
		and car.collision_layer == 8 and car.collision_mask == 1
	)
	bike.free()
	car.free()
	_assert(state, ok, "15 dimensions match road_network clearances and collision mask stays world_static-only")


static func _test_16_inactive_and_bad_delta_safety(state: Dictionary) -> void:
	var bike: TrafficMotorcycle = TrafficMotorcycle.new()
	var wps: Array[Vector3] = [Vector3(0, 0.08, -2), Vector3(20, 0.08, -2)]
	bike.assign_route_waypoints("test_idle", "eb", wps, 5.0)
	var start_pos: Vector3 = bike.position
	var r_inactive: bool = bike.step_movement(0.1)
	bike.set_active(true)
	var r_zero: bool = bike.step_movement(0.0)
	var r_neg: bool = bike.step_movement(-0.2)
	var r_nan: bool = bike.step_movement(NAN)
	var ok: bool = (
		not r_inactive and not r_zero and not r_neg and not r_nan
		and bike.position == start_pos
	)
	bike.free()
	_assert(state, ok, "16 inactive vehicle and zero/negative/NaN delta perform no movement")


static func _test_17_motorcycle_lean_and_wheel_spin(state: Dictionary) -> void:
	var lean_left: float = TrafficVehicleMath.compute_lean_rad(0.0, 0.18, 7.5, 7.5, 12.0, 10.0, 0.1)
	var lean_right: float = TrafficVehicleMath.compute_lean_rad(0.0, -0.18, 7.5, 7.5, 12.0, 10.0, 0.1)
	var lean_cap: float = TrafficVehicleMath.compute_lean_rad(0.0, 2.0, 7.5, 7.5, 12.0, 10.0, 0.1)
	var spin: float = TrafficVehicleMath.compute_wheel_spin_rad(0.0, 0.6, 0.3)
	var ok: bool = (
		lean_left > 0.0
		and lean_right < 0.0
		and absf(lean_cap) <= deg_to_rad(12.0) + 0.001
		and spin < 0.0
		and absf(spin - (-2.0)) < 0.001
	)
	_assert(state, ok, "17 motorcycle lean signs/bounds and forward wheel spin match Godot -Z axes")


static func _test_18_player_bike_untouched_and_decoupled(state: Dictionary) -> void:
	var forbidden: Array[String] = [
		"InputManager",
		"TrafficManager",
		"SaveManager",
		"GameManager",
		"AudioManager",
		"MotorcycleController",
		"RigidBody3D",
		"RayCast3D",
		"AudioStreamPlayer",
	]
	var clean: bool = true
	for sp: String in _TrafficScripts:
		var src: String = _load_file_text(sp)
		if src.is_empty():
			clean = false
			break
		for line: String in src.split("\n"):
			var trimmed: String = line.strip_edges()
			if trimmed.begins_with("#"):
				continue
			for tok: String in forbidden:
				if trimmed.contains(tok):
					clean = false
	var bike_tscn: String = _load_file_text(_BikeScenePath)
	var car_tscn: String = _load_file_text(_CarScenePath)
	var no_scene_audio: bool = (
		not bike_tscn.contains("AudioStreamPlayer")
		and not car_tscn.contains("AudioStreamPlayer")
		and not bike_tscn.contains("RigidBody3D")
		and not car_tscn.contains("RigidBody3D")
	)
	var p_res: Resource = load(_PlayerBikeScenePath)
	var player_ok: bool = false
	if p_res is PackedScene:
		var pb: Node = (p_res as PackedScene).instantiate()
		if pb is CharacterBody3D:
			var cb: CharacterBody3D = pb as CharacterBody3D
			player_ok = cb.collision_layer == 8 and cb.collision_mask == 21
		if pb != null:
			pb.free()
	_assert(state, clean and no_scene_audio and player_ok, "18 zero autoload/input/audio coupling and player motorcycle mask unchanged (21)")
