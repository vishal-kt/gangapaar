# SettingsManager — Local user://settings.cfg persistence and graphics tier applier.
# Dependencies: EventBus only.
extends Node

const SETTINGS_PATH: String = "user://settings.cfg"

const TIER_LOW: String = "low"
const TIER_MEDIUM: String = "medium"

var graphics_tier: String = TIER_LOW
var camera_sensitivity: float = 1.0
var invert_y: bool = false
var joystick_scale: float = 1.0
var button_scale: float = 1.0
var control_opacity: float = 0.85
var show_debug_hud: bool = true
var sprint_toggle_mode: bool = false


func _ready() -> void:
	load_settings()
	apply_graphics_settings()


func load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	var err: Error = config.load(SETTINGS_PATH)
	if err != OK:
		# First launch or missing file: keep safe low-end-friendly defaults.
		save_settings()
		return

	graphics_tier = str(config.get_value("graphics", "tier", TIER_LOW))
	camera_sensitivity = clampf(float(config.get_value("controls", "camera_sensitivity", 1.0)), 0.25, 3.0)
	invert_y = bool(config.get_value("controls", "invert_y", false))
	joystick_scale = clampf(float(config.get_value("controls", "joystick_scale", 1.0)), 0.7, 1.5)
	button_scale = clampf(float(config.get_value("controls", "button_scale", 1.0)), 0.7, 1.5)
	control_opacity = clampf(float(config.get_value("controls", "control_opacity", 0.85)), 0.35, 1.0)
	show_debug_hud = bool(config.get_value("debug", "show_debug_hud", true))
	sprint_toggle_mode = bool(config.get_value("controls", "sprint_toggle_mode", false))


func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("graphics", "tier", graphics_tier)
	config.set_value("controls", "camera_sensitivity", camera_sensitivity)
	config.set_value("controls", "invert_y", invert_y)
	config.set_value("controls", "joystick_scale", joystick_scale)
	config.set_value("controls", "button_scale", button_scale)
	config.set_value("controls", "control_opacity", control_opacity)
	config.set_value("controls", "sprint_toggle_mode", sprint_toggle_mode)
	config.set_value("debug", "show_debug_hud", show_debug_hud)
	config.save(SETTINGS_PATH)


func apply_graphics_settings() -> void:
	var root_vp: Viewport = get_viewport()
	if root_vp == null:
		return

	if graphics_tier == TIER_MEDIUM:
		root_vp.scaling_3d_scale = 0.9
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
	else:
		# Low tier default tuned for 4 GB Android RAM headroom.
		root_vp.scaling_3d_scale = 0.75
		RenderingServer.directional_shadow_atlas_set_size(512, true)


func set_camera_sensitivity(value: float) -> void:
	camera_sensitivity = clampf(value, 0.25, 3.0)
	save_settings()
	EventBus.settings_changed.emit(&"camera_sensitivity")


func set_graphics_tier(tier: String) -> void:
	if tier != TIER_LOW and tier != TIER_MEDIUM:
		return
	graphics_tier = tier
	apply_graphics_settings()
	save_settings()
	EventBus.settings_changed.emit(&"graphics_tier")


func set_debug_hud_visible(visible_flag: bool) -> void:
	show_debug_hud = visible_flag
	save_settings()
	EventBus.debug_overlay_toggled.emit(show_debug_hud)
