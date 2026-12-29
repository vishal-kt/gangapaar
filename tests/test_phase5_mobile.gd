# test_phase5_mobile.gd — Pure headless tests for Phase 5 mobile controls, audio, presets, and config.
# Zero autoload dependencies so it runs cleanly under: godot --headless -s res://tests/run_tests.gd
class_name TestPhase5Mobile
extends RefCounted

const _ControlMath := preload("res://scripts/utils/mobile_control_math.gd")
const _ProceduralSfx := preload("res://scripts/audio/procedural_sfx.gd")


static func run_all() -> Dictionary:
	var passed: int = 0
	var failed: int = 0
	var messages: Array[String] = []

	var cases: Array[Callable] = [
		_test_01_joystick_deadzone_zero,
		_test_02_joystick_smooth_ramp_past_deadzone,
		_test_03_joystick_diagonal_clamped_unit,
		_test_04_joystick_sensitivity_scaling,
		_test_05_joystick_zero_radius_safe,
		_test_06_joystick_release_zero,
		_test_07_look_delta_clamps_spikes,
		_test_08_look_delta_rejects_nan_inf,
		_test_09_sprint_requires_movement_threshold,
		_test_10_sprint_toggle_and_hold_modes,
		_test_11_volume_clamp_bounds,
		_test_12_volume_rejects_nan_inf,
		_test_13_linear_to_db_mute_floor,
		_test_14_linear_to_db_unity_and_half,
		_test_15_procedural_sfx_bank_complete,
		_test_16_procedural_sfx_wav_format_16bit_mono,
		_test_17_procedural_sfx_ambient_loop_enabled,
		_test_18_procedural_sfx_total_ram_budget,
		_test_19_graphics_tier_profiles_exist,
		_test_20_graphics_tier_low_targets_budget,
		_test_21_graphics_tier_monotonic_scaling,
		_test_22_graphics_tier_unknown_falls_back_low,
		_test_23_project_godot_offline_and_pinned,
		_test_24_export_presets_offline_arm64,
	]

	for case_fn: Callable in cases:
		var err_msg: String = str(case_fn.call())
		if err_msg.is_empty():
			passed += 1
		else:
			failed += 1
			messages.append(err_msg)

	return {
		"passed": passed,
		"failed": failed,
		"errors": messages,
	}


static func _test_01_joystick_deadzone_zero() -> String:
	var v: Vector2 = _ControlMath.compute_joystick_vector(Vector2(6.0, 4.0), 68.0, 0.14, 1.0)
	if v != Vector2.ZERO:
		return "01 small joystick deflection inside deadzone must return ZERO"
	return ""


static func _test_02_joystick_smooth_ramp_past_deadzone() -> String:
	var v_low: Vector2 = _ControlMath.compute_joystick_vector(Vector2(15.0, 0.0), 68.0, 0.14, 1.0)
	var v_mid: Vector2 = _ControlMath.compute_joystick_vector(Vector2(40.0, 0.0), 68.0, 0.14, 1.0)
	if v_low.x <= 0.0 or v_mid.x <= v_low.x:
		return "02 joystick magnitude must ramp smoothly past deadzone"
	return ""


static func _test_03_joystick_diagonal_clamped_unit() -> String:
	var v: Vector2 = _ControlMath.compute_joystick_vector(Vector2(100.0, 100.0), 68.0, 0.14, 1.5)
	if v.length() > 1.001:
		return "03 diagonal joystick vector exceeded unit length: %f" % v.length()
	if not is_equal_approx(v.x, v.y):
		return "03 diagonal joystick should remain symmetric"
	return ""


static func _test_04_joystick_sensitivity_scaling() -> String:
	var slow: Vector2 = _ControlMath.compute_joystick_vector(Vector2(34.0, 0.0), 68.0, 0.14, 0.6)
	var fast: Vector2 = _ControlMath.compute_joystick_vector(Vector2(34.0, 0.0), 68.0, 0.14, 1.6)
	if fast.x <= slow.x:
		return "04 higher joystick sensitivity must increase response magnitude"
	return ""


static func _test_05_joystick_zero_radius_safe() -> String:
	var v: Vector2 = _ControlMath.compute_joystick_vector(Vector2(10.0, 10.0), 0.0, 0.14, 1.0)
	if v != Vector2.ZERO:
		return "05 zero radius must safely return ZERO"
	return ""


static func _test_06_joystick_release_zero() -> String:
	var v: Vector2 = _ControlMath.compute_joystick_vector(Vector2.ZERO, 68.0, 0.14, 1.0)
	if v != Vector2.ZERO:
		return "06 released joystick must return ZERO"
	return ""


static func _test_07_look_delta_clamps_spikes() -> String:
	var clamped: Vector2 = _ControlMath.clamp_look_delta(Vector2(450.0, -320.0), 96.0)
	if clamped != Vector2(96.0, -96.0):
		return "07 touch drag spike not clamped to +-96px"
	return ""


static func _test_08_look_delta_rejects_nan_inf() -> String:
	var bad: Vector2 = _ControlMath.clamp_look_delta(Vector2(NAN, INF), 96.0)
	if bad != Vector2.ZERO:
		return "08 non-finite look delta must return ZERO"
	return ""


static func _test_09_sprint_requires_movement_threshold() -> String:
	if _ControlMath.compute_sprint_active(false, false, true, 0.2):
		return "09 sprint should not activate below 0.45 move length"
	return ""


static func _test_10_sprint_toggle_and_hold_modes() -> String:
	if not _ControlMath.compute_sprint_active(true, true, false, 0.9):
		return "10 toggle mode failed when toggled_on=true"
	if _ControlMath.compute_sprint_active(true, false, true, 0.9):
		return "10 toggle mode should ignore held state"
	if not _ControlMath.compute_sprint_active(false, false, true, 0.9):
		return "10 hold mode failed when held=true"
	return ""


static func _test_11_volume_clamp_bounds() -> String:
	if _ControlMath.clamp_volume(-0.5) != 0.0 or _ControlMath.clamp_volume(1.8) != 1.0:
		return "11 volume clamping failed"
	return ""


static func _test_12_volume_rejects_nan_inf() -> String:
	if _ControlMath.clamp_volume(NAN) != 0.0 or _ControlMath.clamp_volume(INF) != 0.0:
		return "12 non-finite volume should clamp to 0.0"
	return ""


static func _test_13_linear_to_db_mute_floor() -> String:
	if _ControlMath.linear_to_db_safe(0.9, true) != _ControlMath.MUTE_FLOOR_DB:
		return "13 muted flag must force -80 dB floor"
	if _ControlMath.linear_to_db_safe(0.0, false) != _ControlMath.MUTE_FLOOR_DB:
		return "13 zero linear volume must return -80 dB floor"
	return ""


static func _test_14_linear_to_db_unity_and_half() -> String:
	var unity: float = _ControlMath.linear_to_db_safe(1.0, false)
	var half: float = _ControlMath.linear_to_db_safe(0.5, false)
	if not is_equal_approx(unity, 0.0) or half > -5.5 or half < -6.5:
		return "14 expected ~0 dB at 1.0 and ~-6 dB at 0.5 (got %f, %f)" % [unity, half]
	return ""


static func _test_15_procedural_sfx_bank_complete() -> String:
	var bank: Dictionary = _ProceduralSfx.build_bank()
	var required: Array[String] = [
		"ui_tap", "ui_confirm", "ui_error", "footstep",
		"jump", "land", "interact", "shop_buy", "save_done", "ambient_town",
	]
	for key: String in required:
		if not bank.has(key) or not (bank[key] is AudioStreamWAV):
			return "15 missing or invalid AudioStreamWAV for '%s'" % key
	return ""


static func _test_16_procedural_sfx_wav_format_16bit_mono() -> String:
	var bank: Dictionary = _ProceduralSfx.build_bank()
	var wav: AudioStreamWAV = bank["ui_tap"] as AudioStreamWAV
	if wav.format != AudioStreamWAV.FORMAT_16_BITS or wav.stereo or wav.data.is_empty():
		return "16 ui_tap WAV must be non-empty 16-bit mono PCM"
	if wav.mix_rate != _ProceduralSfx.SAMPLE_RATE:
		return "16 unexpected WAV mix rate: %d" % wav.mix_rate
	return ""


static func _test_17_procedural_sfx_ambient_loop_enabled() -> String:
	var bank: Dictionary = _ProceduralSfx.build_bank()
	var amb: AudioStreamWAV = bank["ambient_town"] as AudioStreamWAV
	if amb.loop_mode != AudioStreamWAV.LOOP_FORWARD or amb.loop_end <= amb.loop_begin:
		return "17 ambient_town WAV must have forward loop range configured"
	return ""


static func _test_18_procedural_sfx_total_ram_budget() -> String:
	var bank: Dictionary = _ProceduralSfx.build_bank()
	var total_bytes: int = 0
	for k: Variant in bank.keys():
		var wav: AudioStreamWAV = bank[k] as AudioStreamWAV
		total_bytes += wav.data.size()
	if total_bytes <= 0 or total_bytes > 512 * 1024:
		return "18 procedural audio bank exceeded 512 KB budget: %d bytes" % total_bytes
	return ""


static func _test_19_graphics_tier_profiles_exist() -> String:
	for tier: String in ["low", "medium", "high"]:
		var p: Dictionary = _ControlMath.get_tier_profile(tier)
		if str(p.get("tier", "")) != tier:
			return "19 profile mismatch for tier '%s'" % tier
	return ""


static func _test_20_graphics_tier_low_targets_budget() -> String:
	var low: Dictionary = _ControlMath.get_tier_profile("low")
	if int(low["shadow_atlas"]) > 512 or int(low["npc_active_cap"]) > 12 or int(low["default_fps_cap"]) != 30:
		return "20 LOW tier exceeded 4 GB Android conservative budget"
	if bool(low["use_fxaa"]) or not bool(low["manhattan_chunks"]):
		return "20 LOW tier should disable FXAA and use Manhattan chunks"
	return ""


static func _test_21_graphics_tier_monotonic_scaling() -> String:
	var low: Dictionary = _ControlMath.get_tier_profile("low")
	var med: Dictionary = _ControlMath.get_tier_profile("medium")
	var high: Dictionary = _ControlMath.get_tier_profile("high")
	if not (float(low["scaling_3d"]) < float(med["scaling_3d"]) and float(med["scaling_3d"]) < float(high["scaling_3d"])):
		return "21 scaling_3d must increase LOW < MEDIUM < HIGH"
	if not (int(low["shadow_atlas"]) < int(med["shadow_atlas"]) and int(med["shadow_atlas"]) < int(high["shadow_atlas"])):
		return "21 shadow_atlas must increase LOW < MEDIUM < HIGH"
	if not (int(low["npc_active_cap"]) < int(med["npc_active_cap"]) and int(med["npc_active_cap"]) < int(high["npc_active_cap"])):
		return "21 npc_active_cap must increase LOW < MEDIUM < HIGH"
	return ""


static func _test_22_graphics_tier_unknown_falls_back_low() -> String:
	var fb: Dictionary = _ControlMath.get_tier_profile("ultra_bogus")
	if str(fb["tier"]) != "low":
		return "22 unknown graphics tier must safely fall back to 'low'"
	return ""


static func _test_23_project_godot_offline_and_pinned() -> String:
	var f: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	if f == null:
		return "23 could not open project.godot"
	var text: String = f.get_as_text()
	f.close()
	if not text.contains('PackedStringArray("4.3", "Mobile")'):
		return "23 Godot 4.3 / Mobile feature pin missing"
	if not text.contains('AudioManager="*res://scripts/managers/audio_manager.gd"'):
		return "23 AudioManager autoload missing from project.godot"
	return ""


static func _test_24_export_presets_offline_arm64() -> String:
	var f: FileAccess = FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	if f == null:
		return "24 could not open export_presets.cfg"
	var text: String = f.get_as_text()
	f.close()
	if not text.contains("permissions/internet=false") or not text.contains("permissions/access_network_state=false"):
		return "24 Android export preset must keep offline permissions disabled"
	if not text.contains("architectures/arm64-v8a=true") or not text.contains("screen/immersive_mode=true"):
		return "24 Android export preset missing arm64-v8a or immersive_mode"
	return ""
