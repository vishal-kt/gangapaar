# SettingsManager — Local user://settings.cfg persistence and graphics/control/audio tier applier.
# Single global settings store (isolated from gameplay save slots).
# Dependencies: EventBus, MobileControlMath.
extends Node

const _ControlMath := preload("res://scripts/utils/mobile_control_math.gd")

const SETTINGS_PATH: String = "user://settings.cfg"

const TIER_LOW: String = "low"
const TIER_MEDIUM: String = "medium"
const TIER_HIGH: String = "high"

const LAYOUT_STANDARD: String = "standard"
const LAYOUT_COMPACT: String = "compact"

var graphics_tier: String = TIER_LOW
var camera_sensitivity: float = 1.0
var camera_max_pitch_deg: float = 60.0
var invert_y: bool = false
var joystick_sensitivity: float = 1.0
var joystick_scale: float = 1.0
var button_scale: float = 1.0
var control_opacity: float = 0.85
var control_layout: String = LAYOUT_STANDARD
var show_debug_hud: bool = false
var sprint_toggle_mode: bool = false
var dust_particles_enabled: bool = false
var detail_maps_enabled: bool = false
var ao_enabled: bool = false
var target_fps: int = 30
var keep_screen_on: bool = true

var master_volume: float = 0.85
var sfx_volume: float = 0.90
var ambient_volume: float = 0.45
var ui_volume: float = 0.80
var audio_muted: bool = false


func _ready() -> void:
	load_settings()
	apply_graphics_settings()


func load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	var err: Error = config.load(SETTINGS_PATH)
	if err != OK:
		_sync_flags_from_tier()
		save_settings()
		return

	graphics_tier = str(config.get_value("graphics", "tier", TIER_LOW))
	if graphics_tier != TIER_LOW and graphics_tier != TIER_MEDIUM and graphics_tier != TIER_HIGH:
		graphics_tier = TIER_LOW
	var prof: Dictionary = _ControlMath.get_tier_profile(graphics_tier)
	dust_particles_enabled = bool(config.get_value("graphics", "dust_particles", bool(prof["dust_enabled"])))
	detail_maps_enabled = bool(config.get_value("graphics", "detail_maps", bool(prof["detail_maps"])))
	ao_enabled = bool(config.get_value("graphics", "ao_enabled", bool(prof["ao_enabled"])))
	var saved_fps: int = int(config.get_value("graphics", "target_fps", int(prof["default_fps_cap"])))
	target_fps = 60 if saved_fps >= 45 else 30

	camera_sensitivity = clampf(float(config.get_value("controls", "camera_sensitivity", 1.0)), _ControlMath.MIN_CAMERA_SENSITIVITY, _ControlMath.MAX_CAMERA_SENSITIVITY)
	camera_max_pitch_deg = clampf(float(config.get_value("controls", "camera_max_pitch_deg", 60.0)), _ControlMath.MIN_CAMERA_MAX_PITCH_DEG, _ControlMath.MAX_CAMERA_MAX_PITCH_DEG)
	invert_y = bool(config.get_value("controls", "invert_y", false))
	joystick_sensitivity = clampf(float(config.get_value("controls", "joystick_sensitivity", 1.0)), _ControlMath.MIN_JOYSTICK_SENSITIVITY, _ControlMath.MAX_JOYSTICK_SENSITIVITY)
	joystick_scale = clampf(float(config.get_value("controls", "joystick_scale", 1.0)), _ControlMath.MIN_CONTROL_SCALE, _ControlMath.MAX_CONTROL_SCALE)
	button_scale = clampf(float(config.get_value("controls", "button_scale", 1.0)), _ControlMath.MIN_CONTROL_SCALE, _ControlMath.MAX_CONTROL_SCALE)
	control_opacity = clampf(float(config.get_value("controls", "control_opacity", 0.85)), _ControlMath.MIN_CONTROL_OPACITY, _ControlMath.MAX_CONTROL_OPACITY)
	control_layout = str(config.get_value("controls", "control_layout", LAYOUT_STANDARD))
	if control_layout != LAYOUT_STANDARD and control_layout != LAYOUT_COMPACT:
		control_layout = LAYOUT_STANDARD
	sprint_toggle_mode = bool(config.get_value("controls", "sprint_toggle_mode", false))

	master_volume = _ControlMath.clamp_volume(float(config.get_value("audio", "master_volume", 0.85)))
	sfx_volume = _ControlMath.clamp_volume(float(config.get_value("audio", "sfx_volume", 0.90)))
	ambient_volume = _ControlMath.clamp_volume(float(config.get_value("audio", "ambient_volume", 0.45)))
	ui_volume = _ControlMath.clamp_volume(float(config.get_value("audio", "ui_volume", 0.80)))
	audio_muted = bool(config.get_value("audio", "muted", false))

	keep_screen_on = bool(config.get_value("system", "keep_screen_on", true))
	show_debug_hud = bool(config.get_value("debug", "show_debug_hud", false))


func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("graphics", "tier", graphics_tier)
	config.set_value("graphics", "dust_particles", dust_particles_enabled)
	config.set_value("graphics", "detail_maps", detail_maps_enabled)
	config.set_value("graphics", "ao_enabled", ao_enabled)
	config.set_value("graphics", "target_fps", target_fps)

	config.set_value("controls", "camera_sensitivity", camera_sensitivity)
	config.set_value("controls", "camera_max_pitch_deg", camera_max_pitch_deg)
	config.set_value("controls", "invert_y", invert_y)
	config.set_value("controls", "joystick_sensitivity", joystick_sensitivity)
	config.set_value("controls", "joystick_scale", joystick_scale)
	config.set_value("controls", "button_scale", button_scale)
	config.set_value("controls", "control_opacity", control_opacity)
	config.set_value("controls", "control_layout", control_layout)
	config.set_value("controls", "sprint_toggle_mode", sprint_toggle_mode)

	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("audio", "ambient_volume", ambient_volume)
	config.set_value("audio", "ui_volume", ui_volume)
	config.set_value("audio", "muted", audio_muted)

	config.set_value("system", "keep_screen_on", keep_screen_on)
	config.set_value("debug", "show_debug_hud", show_debug_hud)

	var err: Error = config.save(SETTINGS_PATH)
	if err != OK:
		push_warning("SettingsManager: failed to save %s (error %d)" % [SETTINGS_PATH, err])


func reset_to_defaults() -> void:
	graphics_tier = TIER_LOW
	_sync_flags_from_tier()
	camera_sensitivity = 1.0
	camera_max_pitch_deg = 60.0
	invert_y = false
	joystick_sensitivity = 1.0
	joystick_scale = 1.0
	button_scale = 1.0
	control_opacity = 0.85
	control_layout = LAYOUT_STANDARD
	sprint_toggle_mode = false
	master_volume = 0.85
	sfx_volume = 0.90
	ambient_volume = 0.45
	ui_volume = 0.80
	audio_muted = false
	keep_screen_on = true
	show_debug_hud = false
	apply_graphics_settings()
	save_settings()
	EventBus.settings_changed.emit(&"graphics_tier")
	EventBus.settings_changed.emit(&"joystick_scale")
	EventBus.settings_changed.emit(&"button_scale")
	EventBus.settings_changed.emit(&"control_opacity")
	EventBus.settings_changed.emit(&"control_layout")
	EventBus.settings_changed.emit(&"master_volume")
	EventBus.settings_changed.emit(&"keep_screen_on")
	EventBus.debug_overlay_toggled.emit(show_debug_hud)


func _sync_flags_from_tier() -> void:
	var prof: Dictionary = _ControlMath.get_tier_profile(graphics_tier)
	dust_particles_enabled = bool(prof["dust_enabled"])
	detail_maps_enabled = bool(prof["detail_maps"])
	ao_enabled = bool(prof["ao_enabled"])
	target_fps = int(prof["default_fps_cap"])


func get_shadow_atlas_size() -> int:
	return int(_ControlMath.get_tier_profile(graphics_tier)["shadow_atlas"])


func get_shadow_distance() -> float:
	return float(_ControlMath.get_tier_profile(graphics_tier)["shadow_distance"])


func get_camera_far() -> float:
	return float(_ControlMath.get_tier_profile(graphics_tier)["camera_far"])


func get_npc_active_cap() -> int:
	return int(_ControlMath.get_tier_profile(graphics_tier)["npc_active_cap"])


func get_npc_nav_cap() -> int:
	return int(_ControlMath.get_tier_profile(graphics_tier)["npc_nav_cap"])


func get_traffic_active_cap() -> int:
	return int(_ControlMath.get_tier_profile(graphics_tier)["traffic_active_cap"])


func get_dust_particle_amount() -> int:
	if not dust_particles_enabled:
		return 0
	return int(_ControlMath.get_tier_profile(graphics_tier)["dust_amount"])


func use_manhattan_chunks() -> bool:
	return bool(_ControlMath.get_tier_profile(graphics_tier)["manhattan_chunks"])


func apply_graphics_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Engine.max_fps = target_fps
	var root_vp: Viewport = get_viewport()
	if root_vp == null:
		return

	var prof: Dictionary = _ControlMath.get_tier_profile(graphics_tier)
	root_vp.scaling_3d_scale = float(prof["scaling_3d"])
	root_vp.screen_space_aa = (
		Viewport.SCREEN_SPACE_AA_FXAA
		if bool(prof["use_fxaa"])
		else Viewport.SCREEN_SPACE_AA_DISABLED
	)
	RenderingServer.directional_shadow_atlas_set_size(int(prof["shadow_atlas"]), true)


func set_graphics_tier(tier: String) -> void:
	if tier != TIER_LOW and tier != TIER_MEDIUM and tier != TIER_HIGH:
		return
	graphics_tier = tier
	_sync_flags_from_tier()
	apply_graphics_settings()
	save_settings()
	EventBus.settings_changed.emit(&"graphics_tier")


func cycle_graphics_tier() -> String:
	var next_tier: String = TIER_MEDIUM
	if graphics_tier == TIER_MEDIUM:
		next_tier = TIER_HIGH
	elif graphics_tier == TIER_HIGH:
		next_tier = TIER_LOW
	set_graphics_tier(next_tier)
	return graphics_tier


func set_target_fps(fps: int) -> void:
	target_fps = 60 if fps >= 45 else 30
	apply_graphics_settings()
	save_settings()
	EventBus.settings_changed.emit(&"target_fps")


func set_camera_sensitivity(value: float) -> void:
	camera_sensitivity = clampf(value, _ControlMath.MIN_CAMERA_SENSITIVITY, _ControlMath.MAX_CAMERA_SENSITIVITY)
	save_settings()
	EventBus.settings_changed.emit(&"camera_sensitivity")


func set_camera_max_pitch_deg(deg: float) -> void:
	camera_max_pitch_deg = clampf(deg, _ControlMath.MIN_CAMERA_MAX_PITCH_DEG, _ControlMath.MAX_CAMERA_MAX_PITCH_DEG)
	save_settings()
	EventBus.settings_changed.emit(&"camera_max_pitch_deg")


func set_joystick_sensitivity(value: float) -> void:
	joystick_sensitivity = clampf(value, _ControlMath.MIN_JOYSTICK_SENSITIVITY, _ControlMath.MAX_JOYSTICK_SENSITIVITY)
	save_settings()
	EventBus.settings_changed.emit(&"joystick_sensitivity")


func set_joystick_scale(value: float) -> void:
	joystick_scale = clampf(value, _ControlMath.MIN_CONTROL_SCALE, _ControlMath.MAX_CONTROL_SCALE)
	save_settings()
	EventBus.settings_changed.emit(&"joystick_scale")


func set_button_scale(value: float) -> void:
	button_scale = clampf(value, _ControlMath.MIN_CONTROL_SCALE, _ControlMath.MAX_CONTROL_SCALE)
	save_settings()
	EventBus.settings_changed.emit(&"button_scale")


func set_control_opacity(value: float) -> void:
	control_opacity = clampf(value, _ControlMath.MIN_CONTROL_OPACITY, _ControlMath.MAX_CONTROL_OPACITY)
	save_settings()
	EventBus.settings_changed.emit(&"control_opacity")


func set_control_layout(layout: String) -> void:
	if layout != LAYOUT_STANDARD and layout != LAYOUT_COMPACT:
		return
	control_layout = layout
	save_settings()
	EventBus.settings_changed.emit(&"control_layout")


func set_debug_hud_visible(visible_flag: bool) -> void:
	show_debug_hud = visible_flag
	save_settings()
	EventBus.debug_overlay_toggled.emit(show_debug_hud)


func set_invert_y(enabled: bool) -> void:
	invert_y = enabled
	save_settings()
	EventBus.settings_changed.emit(&"invert_y")


func set_sprint_toggle_mode(enabled: bool) -> void:
	sprint_toggle_mode = enabled
	save_settings()
	EventBus.settings_changed.emit(&"sprint_toggle_mode")


func set_dust_particles_enabled(enabled: bool) -> void:
	dust_particles_enabled = enabled
	save_settings()
	EventBus.settings_changed.emit(&"dust_particles")


func set_detail_maps_enabled(enabled: bool) -> void:
	detail_maps_enabled = enabled
	save_settings()
	EventBus.settings_changed.emit(&"detail_maps")


func set_ao_enabled(enabled: bool) -> void:
	ao_enabled = enabled
	save_settings()
	EventBus.settings_changed.emit(&"ao_enabled")


func set_master_volume(value: float) -> void:
	master_volume = _ControlMath.clamp_volume(value)
	save_settings()
	EventBus.settings_changed.emit(&"master_volume")


func set_sfx_volume(value: float) -> void:
	sfx_volume = _ControlMath.clamp_volume(value)
	save_settings()
	EventBus.settings_changed.emit(&"sfx_volume")


func set_ambient_volume(value: float) -> void:
	ambient_volume = _ControlMath.clamp_volume(value)
	save_settings()
	EventBus.settings_changed.emit(&"ambient_volume")


func set_ui_volume(value: float) -> void:
	ui_volume = _ControlMath.clamp_volume(value)
	save_settings()
	EventBus.settings_changed.emit(&"ui_volume")


func set_audio_muted(muted: bool) -> void:
	audio_muted = muted
	save_settings()
	EventBus.settings_changed.emit(&"audio_muted")


func set_keep_screen_on(enabled: bool) -> void:
	keep_screen_on = enabled
	save_settings()
	EventBus.settings_changed.emit(&"keep_screen_on")
