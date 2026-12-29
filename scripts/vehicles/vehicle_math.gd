# VehicleMath — Pure arcade motorcycle kinematics, lean, audio, and dismount safety math.
# Zero autoload dependencies so all formulas are cleanly unit-testable headless.
class_name VehicleMath
extends RefCounted

const MPS_TO_KMH: float = 3.6
const DEFAULT_MAX_FORWARD_MPS: float = 12.5      # 45 km/h
const DEFAULT_MAX_REVERSE_MPS: float = 2.22      # 8 km/h
const DEFAULT_ACCEL_MPS2: float = 7.2
const DEFAULT_BRAKE_MPS2: float = 11.5
const DEFAULT_REVERSE_ACCEL_MPS2: float = 3.4
const DEFAULT_COAST_DRAG_MPS2: float = 3.8
const DEFAULT_MAX_STEER_RATE_RAD: float = 1.95
const DEFAULT_MAX_LEAN_DEG: float = 15.0
const DEFAULT_DISMOUNT_MAX_SPEED_MPS: float = 2.5 # 9 km/h


static func compute_next_speed(
	current_speed: float,
	throttle: float,
	brake: float,
	delta: float,
	max_forward: float = DEFAULT_MAX_FORWARD_MPS,
	max_reverse: float = DEFAULT_MAX_REVERSE_MPS,
	accel_rate: float = DEFAULT_ACCEL_MPS2,
	brake_rate: float = DEFAULT_BRAKE_MPS2,
	reverse_accel: float = DEFAULT_REVERSE_ACCEL_MPS2,
	coast_drag: float = DEFAULT_COAST_DRAG_MPS2
) -> float:
	var dt: float = maxf(delta, 0.0)
	var thr: float = clampf(throttle, 0.0, 1.0)
	var brk: float = clampf(brake, 0.0, 1.0)
	var spd: float = current_speed if is_finite(current_speed) else 0.0

	if brk > 0.05:
		if spd > 0.15:
			spd = maxf(spd - brake_rate * brk * dt, 0.0)
		elif thr <= 0.05:
			spd = move_toward(spd, -max_reverse * brk, reverse_accel * dt)
		else:
			spd = move_toward(spd, 0.0, brake_rate * brk * dt)
	elif thr > 0.05:
		if spd < -0.1:
			spd = minf(spd + brake_rate * thr * dt, 0.0)
		else:
			spd = move_toward(spd, max_forward * thr, accel_rate * thr * dt)
	else:
		spd = move_toward(spd, 0.0, coast_drag * dt)

	return clampf(spd, -max_reverse, max_forward)


static func compute_yaw_delta(
	steer_input: float,
	current_speed: float,
	delta: float,
	max_steer_rate: float = DEFAULT_MAX_STEER_RATE_RAD,
	max_forward: float = DEFAULT_MAX_FORWARD_MPS
) -> float:
	var dt: float = maxf(delta, 0.0)
	var steer: float = clampf(steer_input, -1.0, 1.0)
	var abs_spd: float = absf(current_speed)
	if abs_spd < 0.2 or absf(steer) < 0.01:
		return 0.0

	# Smoothly ramp turn authority from stationary to ~6 m/s, taper slightly at top speed for stability.
	var low_speed_factor: float = clampf(abs_spd / 3.2, 0.0, 1.0)
	var speed_ratio: float = clampf(abs_spd / maxf(max_forward, 1.0), 0.0, 1.0)
	var high_speed_damping: float = lerpf(1.0, 0.68, speed_ratio)
	var dir_sign: float = 1.0 if current_speed >= 0.0 else -1.0
	# Negative steer = left turn (+yaw in Godot); positive steer = right turn (-yaw).
	return -steer * dir_sign * max_steer_rate * low_speed_factor * high_speed_damping * dt


static func compute_target_lean_rad(
	steer_input: float,
	current_speed: float,
	max_lean_deg: float = DEFAULT_MAX_LEAN_DEG,
	max_forward: float = DEFAULT_MAX_FORWARD_MPS
) -> float:
	var steer: float = clampf(steer_input, -1.0, 1.0)
	var abs_spd: float = absf(current_speed)
	if abs_spd < 0.4:
		return 0.0
	var speed_factor: float = clampf(abs_spd / maxf(max_forward * 0.55, 1.0), 0.0, 1.0)
	# Turning left (steer < 0) rolls left (+Z in Godot facing -Z).
	var dir_sign: float = 1.0 if current_speed >= 0.0 else -1.0
	var deg_val: float = -steer * dir_sign * max_lean_deg * speed_factor
	return deg_to_rad(clampf(deg_val, -max_lean_deg, max_lean_deg))


static func speed_mps_to_kmh_int(speed_mps: float) -> int:
	if not is_finite(speed_mps):
		return 0
	return int(round(absf(speed_mps) * MPS_TO_KMH))


static func can_dismount_at_speed(
	speed_mps: float,
	max_dismount_speed_mps: float = DEFAULT_DISMOUNT_MAX_SPEED_MPS
) -> bool:
	if not is_finite(speed_mps):
		return false
	return absf(speed_mps) <= maxf(max_dismount_speed_mps, 0.0)


static func compute_engine_pitch(
	speed_mps: float,
	throttle: float,
	max_forward: float = DEFAULT_MAX_FORWARD_MPS
) -> float:
	var speed_ratio: float = clampf(absf(speed_mps) / maxf(max_forward, 1.0), 0.0, 1.0)
	var rev_boost: float = clampf(throttle, 0.0, 1.0) * 0.18
	return clampf(0.82 + speed_ratio * 0.95 + rev_boost, 0.75, 1.95)


static func compute_speed_fov_delta(
	speed_mps: float,
	max_forward: float = DEFAULT_MAX_FORWARD_MPS,
	max_fov_delta_deg: float = 5.5
) -> float:
	var ratio: float = clampf(absf(speed_mps) / maxf(max_forward, 1.0), 0.0, 1.0)
	return ratio * maxf(max_fov_delta_deg, 0.0)


static func should_freeze_when_chunk_unloads(
	vehicle_chunk: Vector2i,
	unloading_chunk: Vector2i,
	is_occupied: bool
) -> bool:
	if is_occupied:
		return false
	return vehicle_chunk == unloading_chunk


static func resolve_dismount_candidate(
	candidates: Array[Dictionary]
) -> Dictionary:
	# Pure selector for unit testing and deterministic priority (left -> right -> rear).
	for cand: Dictionary in candidates:
		var finite_ok: bool = bool(cand.get("is_finite", false))
		var in_bounds: bool = bool(cand.get("in_bounds", false))
		var has_ground: bool = bool(cand.get("has_ground", false))
		var is_clear: bool = bool(cand.get("is_clear", false))
		if finite_ok and in_bounds and has_ground and is_clear:
			return {
				"ok": true,
				"index": int(cand.get("index", 0)),
				"position": cand.get("position", Vector3.ZERO),
				"reason": "",
			}
	return {
		"ok": false,
		"index": -1,
		"position": Vector3.ZERO,
		"reason": "blocked",
	}
