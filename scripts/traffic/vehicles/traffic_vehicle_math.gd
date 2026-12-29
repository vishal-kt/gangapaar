# TrafficVehicleMath — Pure deterministic kinematic helpers for AI traffic vehicles.
# Zero autoloads, zero scene tree dependency, headless-testable.
# Forward axis convention matches Godot & Phase 6 motorcycle.tscn: local -Z is forward.
class_name TrafficVehicleMath
extends RefCounted

const EPSILON: float = 0.0001


static func is_finite_float(value: float) -> bool:
	return not is_nan(value) and not is_inf(value)


static func is_finite_vec3(v: Vector3) -> bool:
	return is_finite_float(v.x) and is_finite_float(v.y) and is_finite_float(v.z)


static func horizontal_distance(a: Vector3, b: Vector3) -> float:
	var dx: float = b.x - a.x
	var dz: float = b.z - a.z
	return sqrt(dx * dx + dz * dz)


static func horizontal_direction(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var dx: float = to_pos.x - from_pos.x
	var dz: float = to_pos.z - from_pos.z
	var len_sq: float = dx * dx + dz * dz
	if len_sq <= EPSILON * EPSILON or not is_finite_float(len_sq):
		return Vector3.ZERO
	var inv_len: float = 1.0 / sqrt(len_sq)
	return Vector3(dx * inv_len, 0.0, dz * inv_len)


static func compute_yaw_for_direction(dir: Vector3) -> float:
	# Local -Z forward => -basis.z = (-sin(yaw), 0, -cos(yaw))
	# eb (+X) -> -PI/2, wb (-X) -> +PI/2, sb (+Z) -> PI, nb (-Z) -> 0
	var hlen_sq: float = dir.x * dir.x + dir.z * dir.z
	if hlen_sq <= EPSILON * EPSILON or not is_finite_float(hlen_sq):
		return 0.0
	return atan2(-dir.x, -dir.z)


static func wrap_angle_diff(target_yaw: float, current_yaw: float) -> float:
	if not is_finite_float(target_yaw) or not is_finite_float(current_yaw):
		return 0.0
	var diff: float = fmod(target_yaw - current_yaw + PI, TAU)
	if diff < 0.0:
		diff += TAU
	return diff - PI


static func step_yaw_towards(
	current_yaw: float,
	target_yaw: float,
	max_turn_rate_rad: float,
	delta: float
) -> float:
	if delta <= 0.0 or not is_finite_float(delta):
		return current_yaw
	if max_turn_rate_rad <= 0.0 or not is_finite_float(max_turn_rate_rad):
		return current_yaw
	var diff: float = wrap_angle_diff(target_yaw, current_yaw)
	var max_step: float = max_turn_rate_rad * delta
	if absf(diff) <= max_step:
		return target_yaw
	return current_yaw + signf(diff) * max_step


static func compute_stop_limited_speed(
	desired_speed_mps: float,
	distance_to_target_m: float,
	deceleration_mps2: float,
	slowdown_distance_m: float
) -> float:
	if not is_finite_float(desired_speed_mps) or desired_speed_mps <= 0.0:
		return 0.0
	if not is_finite_float(distance_to_target_m) or distance_to_target_m <= 0.0:
		return 0.0
	if slowdown_distance_m <= 0.0 or distance_to_target_m >= slowdown_distance_m:
		return desired_speed_mps
	var decel: float = maxf(deceleration_mps2, EPSILON)
	var kinematic_cap: float = sqrt(2.0 * decel * distance_to_target_m)
	return minf(desired_speed_mps, kinematic_cap)


static func compute_next_speed(
	current_speed_mps: float,
	target_speed_mps: float,
	max_speed_mps: float,
	acceleration_mps2: float,
	deceleration_mps2: float,
	delta: float
) -> float:
	var cur: float = current_speed_mps if is_finite_float(current_speed_mps) else 0.0
	var max_s: float = maxf(max_speed_mps, 0.0) if is_finite_float(max_speed_mps) else 0.0
	var tgt: float = clampf(target_speed_mps if is_finite_float(target_speed_mps) else 0.0, 0.0, max_s)
	if delta <= 0.0 or not is_finite_float(delta):
		return clampf(cur, 0.0, max_s)
	if cur < tgt:
		var accel: float = maxf(acceleration_mps2, 0.0) if is_finite_float(acceleration_mps2) else 0.0
		return clampf(minf(cur + accel * delta, tgt), 0.0, max_s)
	if cur > tgt:
		var decel: float = maxf(deceleration_mps2, 0.0) if is_finite_float(deceleration_mps2) else 0.0
		return clampf(maxf(cur - decel * delta, tgt), 0.0, max_s)
	return clampf(cur, 0.0, max_s)


static func compute_step_distance(
	speed_mps: float,
	delta: float,
	distance_to_waypoint_m: float,
	allow_overshoot: bool = false
) -> float:
	if speed_mps <= 0.0 or delta <= 0.0:
		return 0.0
	if not is_finite_float(speed_mps) or not is_finite_float(delta):
		return 0.0
	var raw_step: float = speed_mps * delta
	if allow_overshoot:
		return raw_step
	var max_dist: float = maxf(distance_to_waypoint_m, 0.0) if is_finite_float(distance_to_waypoint_m) else 0.0
	return minf(raw_step, max_dist)


static func should_advance_waypoint(
	prev_pos: Vector3,
	next_pos: Vector3,
	waypoint: Vector3,
	reach_radius_m: float
) -> bool:
	var radius: float = maxf(reach_radius_m, 0.05)
	if horizontal_distance(next_pos, waypoint) <= radius:
		return true
	# Dot-product overshoot check on XZ plane (handles short segments & large delta)
	var to_wp_x: float = waypoint.x - prev_pos.x
	var to_wp_z: float = waypoint.z - prev_pos.z
	var wp_to_next_x: float = next_pos.x - waypoint.x
	var wp_to_next_z: float = next_pos.z - waypoint.z
	var step_len_sq: float = (next_pos.x - prev_pos.x) * (next_pos.x - prev_pos.x) + (next_pos.z - prev_pos.z) * (next_pos.z - prev_pos.z)
	if step_len_sq > EPSILON * EPSILON:
		var dot: float = to_wp_x * wp_to_next_x + to_wp_z * wp_to_next_z
		if dot >= 0.0:
			return true
	return false


static func compute_lean_rad(
	current_lean_rad: float,
	yaw_delta_rad: float,
	speed_mps: float,
	max_speed_mps: float,
	max_lean_deg: float,
	lean_smoothing: float,
	delta: float
) -> float:
	if delta <= 0.0 or not is_finite_float(delta):
		return current_lean_rad
	if max_lean_deg <= 0.0 or max_speed_mps <= EPSILON:
		return 0.0
	var speed_ratio: float = clampf(speed_mps / max_speed_mps, 0.0, 1.0)
	var yaw_rate: float = yaw_delta_rad / delta
	var turn_ratio: float = clampf(yaw_rate / 1.8, -1.0, 1.0)
	# Positive rotation.z tilts local +Y toward -X (left) when facing -Z, matching positive yaw_delta (left turn).
	var target_lean: float = deg_to_rad(max_lean_deg) * turn_ratio * speed_ratio
	var alpha: float = clampf(lean_smoothing * delta, 0.0, 1.0)
	return lerpf(current_lean_rad, target_lean, alpha)


static func compute_wheel_spin_rad(
	current_spin_rad: float,
	distance_travelled_m: float,
	wheel_radius_m: float
) -> float:
	if wheel_radius_m <= EPSILON or not is_finite_float(distance_travelled_m):
		return current_spin_rad
	# Negative X rotation rolls forward along -Z.
	return wrapf(current_spin_rad - (distance_travelled_m / wheel_radius_m), -PI, PI)


static func remaining_polyline_distance(current_pos: Vector3, wps: Array[Vector3], next_wp_index: int) -> float:
	if wps.is_empty() or next_wp_index >= wps.size():
		return 0.0
	var total: float = horizontal_distance(current_pos, wps[next_wp_index])
	for i: int in range(next_wp_index + 1, wps.size()):
		total += horizontal_distance(wps[i - 1], wps[i])
	return total
