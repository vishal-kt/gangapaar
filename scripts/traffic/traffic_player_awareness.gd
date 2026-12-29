# TrafficPlayerAwareness — Pure zero-autoload spatial yield & game-state policy for AI traffic.
# Protects player on foot, riding motorcycle, and parked motorcycle without altering collision masks.
class_name TrafficPlayerAwareness
extends RefCounted

const STOP_GAP_PLAYER_M: float = 5.0
const SLOW_GAP_PLAYER_M: float = 11.0
const STOP_GAP_BIKE_M: float = 5.8
const SLOW_GAP_BIKE_M: float = 12.0
const STOP_GAP_VEHICLE_M: float = 5.5
const SLOW_GAP_VEHICLE_M: float = 11.5
const FORWARD_CORRIDOR_HALF_WIDTH_M: float = 1.9


static func is_state_paused_for_traffic(game_state: int) -> bool:
	# Mirrors GameManager.GameState ordinals without autoload coupling:
	# BOOT=0, MAIN_MENU=1, LOADING=2, PLAYING=3, PAUSED=4, DIALOGUE=5, SHOP=6, RIDING=7
	return game_state == 0 or game_state == 1 or game_state == 2 or game_state == 4


static func is_state_interactive_overlay(game_state: int) -> bool:
	# DIALOGUE=5, SHOP=6
	return game_state == 5 or game_state == 6


static func evaluate_forward_obstacle(
	veh_pos: Vector3,
	veh_direction: String,
	veh_category: String,
	has_player: bool,
	player_pos: Vector3,
	has_player_bike: bool,
	player_bike_pos: Vector3,
	other_vehicle_positions: Array[Vector3]
) -> Dictionary:
	var fwd: Vector3 = RoadNetwork.get_direction_vector(veh_direction)
	if fwd == Vector3.ZERO:
		return {"action": "CRUISE", "speed_scale": 1.0, "reason": "no_dir"}

	var half_w: float = FORWARD_CORRIDOR_HALF_WIDTH_M if veh_category == "car" else 1.45
	var best_scale: float = 1.0
	var best_action: String = "CRUISE"
	var best_reason: String = "clear"

	if has_player:
		var pr: Dictionary = _check_obstacle(veh_pos, fwd, player_pos, half_w, STOP_GAP_PLAYER_M, SLOW_GAP_PLAYER_M, "player_ahead")
		if float(pr["speed_scale"]) < best_scale:
			best_scale = float(pr["speed_scale"])
			best_action = str(pr["action"])
			best_reason = str(pr["reason"])

	if has_player_bike:
		var br: Dictionary = _check_obstacle(veh_pos, fwd, player_bike_pos, half_w + 0.25, STOP_GAP_BIKE_M, SLOW_GAP_BIKE_M, "player_bike_ahead")
		if float(br["speed_scale"]) < best_scale:
			best_scale = float(br["speed_scale"])
			best_action = str(br["action"])
			best_reason = str(br["reason"])

	for other_pos: Vector3 in other_vehicle_positions:
		var vr: Dictionary = _check_obstacle(veh_pos, fwd, other_pos, half_w, STOP_GAP_VEHICLE_M, SLOW_GAP_VEHICLE_M, "vehicle_ahead")
		if float(vr["speed_scale"]) < best_scale:
			best_scale = float(vr["speed_scale"])
			best_action = str(vr["action"])
			best_reason = str(vr["reason"])

	return {
		"action": best_action,
		"speed_scale": best_scale,
		"reason": best_reason,
	}


static func _check_obstacle(
	veh_pos: Vector3,
	fwd: Vector3,
	obs_pos: Vector3,
	corridor_half_w: float,
	stop_dist_m: float,
	slow_dist_m: float,
	reason_tag: String
) -> Dictionary:
	var dx: float = obs_pos.x - veh_pos.x
	var dz: float = obs_pos.z - veh_pos.z
	# Ignore self (zero distance)
	if dx * dx + dz * dz < 0.04:
		return {"action": "CRUISE", "speed_scale": 1.0, "reason": "self"}
	var along: float = dx * fwd.x + dz * fwd.z
	if along <= 0.0 or along > slow_dist_m:
		return {"action": "CRUISE", "speed_scale": 1.0, "reason": "outside"}
	var lateral: float = absf(dx * (-fwd.z) + dz * fwd.x)
	if lateral > corridor_half_w:
		return {"action": "CRUISE", "speed_scale": 1.0, "reason": "adjacent_lane"}
	if along <= stop_dist_m:
		return {"action": "STOP", "speed_scale": 0.0, "reason": reason_tag + "_stop"}
	var t: float = clampf((along - stop_dist_m) / maxf(0.1, slow_dist_m - stop_dist_m), 0.0, 1.0)
	return {"action": "SLOW", "speed_scale": lerpf(0.25, 1.0, t), "reason": reason_tag + "_slow"}
