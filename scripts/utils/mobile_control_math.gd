# MobileControlMath — Pure math helpers for mobile joystick, camera drag, sprint, and audio dB.
# Zero autoload dependencies so headless tests can verify exact production behavior.
class_name MobileControlMath
extends RefCounted

const MIN_JOYSTICK_SENSITIVITY: float = 0.5
const MAX_JOYSTICK_SENSITIVITY: float = 1.8
const MIN_CAMERA_SENSITIVITY: float = 0.25
const MAX_CAMERA_SENSITIVITY: float = 3.0
const MIN_CONTROL_SCALE: float = 0.7
const MAX_CONTROL_SCALE: float = 1.5
const MIN_CONTROL_OPACITY: float = 0.35
const MAX_CONTROL_OPACITY: float = 1.0
const MIN_CAMERA_MAX_PITCH_DEG: float = 35.0
const MAX_CAMERA_MAX_PITCH_DEG: float = 75.0
const MAX_LOOK_STEP_PX: float = 96.0
const MUTE_FLOOR_DB: float = -80.0


static func compute_joystick_vector(
	raw_offset: Vector2,
	max_radius: float,
	deadzone_ratio: float,
	sensitivity: float = 1.0
) -> Vector2:
	if max_radius <= 0.001:
		return Vector2.ZERO
	var dz: float = clampf(deadzone_ratio, 0.0, 0.6)
	var sens: float = clampf(sensitivity, MIN_JOYSTICK_SENSITIVITY, MAX_JOYSTICK_SENSITIVITY)

	var clamped: Vector2 = raw_offset.limit_length(max_radius)
	var normalized: Vector2 = clamped / max_radius
	var mag: float = normalized.length()
	if mag < dz or not is_finite(mag):
		return Vector2.ZERO

	var remapped: float = (mag - dz) / (1.0 - dz)
	var scaled: float = clampf(remapped * sens, 0.0, 1.0)
	return normalized.normalized() * scaled


static func clamp_look_delta(delta: Vector2, max_step_px: float = MAX_LOOK_STEP_PX) -> Vector2:
	if not is_finite(delta.x) or not is_finite(delta.y):
		return Vector2.ZERO
	var limit: float = maxf(1.0, max_step_px)
	return Vector2(clampf(delta.x, -limit, limit), clampf(delta.y, -limit, limit))


static func compute_sprint_active(
	toggle_mode: bool,
	toggled_on: bool,
	held: bool,
	move_len: float
) -> bool:
	if move_len <= 0.45:
		return false
	return toggled_on if toggle_mode else held


static func clamp_volume(value: float) -> float:
	if not is_finite(value):
		return 0.0
	return clampf(value, 0.0, 1.0)


static func linear_to_db_safe(linear: float, muted: bool = false) -> float:
	var v: float = clamp_volume(linear)
	if muted or v <= 0.001:
		return MUTE_FLOOR_DB
	return maxf(MUTE_FLOOR_DB, 20.0 * log(v) / log(10.0))


static func get_tier_profile(tier: String) -> Dictionary:
	match tier:
		"high":
			return {
				"tier": "high",
				"scaling_3d": 1.0,
				"shadow_atlas": 2048,
				"shadow_distance": 90.0,
				"npc_active_cap": 32,
				"npc_nav_cap": 18,
				"traffic_active_cap": 10,
				"camera_far": 360.0,
				"dust_amount": 36,
				"use_fxaa": true,
				"default_fps_cap": 60,
				"detail_maps": true,
				"ao_enabled": true,
				"dust_enabled": true,
				"manhattan_chunks": false,
			}
		"medium":
			return {
				"tier": "medium",
				"scaling_3d": 0.88,
				"shadow_atlas": 1024,
				"shadow_distance": 65.0,
				"npc_active_cap": 24,
				"npc_nav_cap": 14,
				"traffic_active_cap": 6,
				"camera_far": 280.0,
				"dust_amount": 28,
				"use_fxaa": true,
				"default_fps_cap": 60,
				"detail_maps": true,
				"ao_enabled": true,
				"dust_enabled": true,
				"manhattan_chunks": false,
			}
		_:
			return {
				"tier": "low",
				"scaling_3d": 0.72,
				"shadow_atlas": 512,
				"shadow_distance": 38.0,
				"npc_active_cap": 12,
				"npc_nav_cap": 6,
				"traffic_active_cap": 3,
				"camera_far": 190.0,
				"dust_amount": 10,
				"use_fxaa": false,
				"default_fps_cap": 30,
				"detail_maps": false,
				"ao_enabled": false,
				"dust_enabled": false,
				"manhattan_chunks": true,
			}
