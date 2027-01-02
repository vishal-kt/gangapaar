# EnvironmentManager — Integrates sky, daytime/evening grading, shadows, and MaterialLibrary quality
# directly with the EXISTING TimeOfDay signal (EventBus.world_time_changed).
# Strictly NO second independent day/night clock!
class_name EnvironmentManager
extends Node

const _MaterialLibrary := preload("res://scripts/graphics/material_library.gd")

@export var sun_light_path: NodePath
@export var world_environment_path: NodePath

var _sun_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _last_total_minutes: int = 480


func _ready() -> void:
	if not sun_light_path.is_empty():
		_sun_light = get_node_or_null(sun_light_path) as DirectionalLight3D
	if not world_environment_path.is_empty():
		_world_env = get_node_or_null(world_environment_path) as WorldEnvironment

	EventBus.world_time_changed.connect(_on_world_time_changed)
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.chunk_loaded.connect(_on_chunk_loaded)

	_apply_graphics_tier()
	apply_lighting_for_minutes(_last_total_minutes)


func _exit_tree() -> void:
	if EventBus.world_time_changed.is_connected(_on_world_time_changed):
		EventBus.world_time_changed.disconnect(_on_world_time_changed)
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if EventBus.chunk_loaded.is_connected(_on_chunk_loaded):
		EventBus.chunk_loaded.disconnect(_on_chunk_loaded)


func _on_world_time_changed(total_minutes: int, _hour: int, _minute: int) -> void:
	_last_total_minutes = total_minutes
	apply_lighting_for_minutes(total_minutes)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier":
		_apply_graphics_tier()
		apply_lighting_for_minutes(_last_total_minutes)
	elif setting_key == &"detail_maps" or setting_key == &"ao_enabled":
		_MaterialLibrary.apply_quality_preset(
			SettingsManager.detail_maps_enabled,
			SettingsManager.ao_enabled
		)


func _on_chunk_loaded(_coord: Vector2i, chunk_node: Node3D) -> void:
	# Re-apply shared quality preset on any newly loaded materials.
	if chunk_node != null:
		_MaterialLibrary.apply_quality_preset(
			SettingsManager.detail_maps_enabled,
			SettingsManager.ao_enabled
		)


static func compute_lighting_profile(total_minutes: int) -> Dictionary:
	# Pure static helper (unit-testable headless): blends Morning, Afternoon, Evening, and Dusk.
	var m: float = float(posmod(total_minutes, 1440))

	var morning_sun: Color = Color(1.0, 0.88, 0.72)
	var noon_sun: Color = Color(1.0, 0.96, 0.89)
	var evening_sun: Color = Color(1.0, 0.72, 0.48)
	var dusk_sun: Color = Color(0.55, 0.58, 0.78)

	var morning_fog: Color = Color(0.86, 0.82, 0.76)
	var noon_fog: Color = Color(0.76, 0.84, 0.92)
	var evening_fog: Color = Color(0.88, 0.70, 0.56)
	var dusk_fog: Color = Color(0.28, 0.31, 0.42)

	var phase: String = "morning"
	var sun_col: Color = morning_sun
	var fog_col: Color = morning_fog
	var sun_energy: float = 1.05
	var ambient_energy: float = 0.56
	var fog_density: float = 0.0055

	if m >= 360.0 and m < 630.0:
		var t: float = (m - 360.0) / 270.0
		phase = "morning"
		sun_col = morning_sun.lerp(noon_sun, t)
		fog_col = morning_fog.lerp(noon_fog, t)
		sun_energy = lerpf(0.95, 1.25, t)
		ambient_energy = lerpf(0.50, 0.62, t)
		fog_density = lerpf(0.0068, 0.0044, t)
	elif m >= 630.0 and m < 960.0:
		var t: float = (m - 630.0) / 330.0
		phase = "afternoon"
		sun_col = noon_sun.lerp(evening_sun, t * 0.45)
		fog_col = noon_fog.lerp(evening_fog, t * 0.35)
		sun_energy = lerpf(1.25, 1.12, t)
		ambient_energy = lerpf(0.62, 0.58, t)
		fog_density = lerpf(0.0044, 0.0052, t)
	elif m >= 960.0 and m < 1170.0:
		var t: float = (m - 960.0) / 210.0
		phase = "evening"
		sun_col = noon_sun.lerp(evening_sun, 0.45).lerp(dusk_sun, t * 0.55)
		fog_col = noon_fog.lerp(evening_fog, 0.35).lerp(dusk_fog, t * 0.6)
		sun_energy = lerpf(1.12, 0.58, t)
		ambient_energy = lerpf(0.58, 0.40, t)
		fog_density = lerpf(0.0052, 0.0072, t)
	elif m >= 1170.0 and m < 1260.0:
		# Smoothly blend end of evening into full dusk (avoids snap at 19:30).
		var t: float = (m - 1170.0) / 90.0
		phase = "dusk"
		var end_evening_sun: Color = noon_sun.lerp(evening_sun, 0.45).lerp(dusk_sun, 0.55)
		var end_evening_fog: Color = noon_fog.lerp(evening_fog, 0.35).lerp(dusk_fog, 0.6)
		sun_col = end_evening_sun.lerp(dusk_sun, t)
		fog_col = end_evening_fog.lerp(dusk_fog, t)
		sun_energy = lerpf(0.58, 0.42, t)
		ambient_energy = lerpf(0.40, 0.38, t)
		fog_density = lerpf(0.0072, 0.0075, t)
	elif m >= 270.0 and m < 360.0:
		# Smooth pre-dawn transition into morning (avoids snap at 06:00).
		var t: float = (m - 270.0) / 90.0
		phase = "dusk"
		sun_col = dusk_sun.lerp(morning_sun, t)
		fog_col = dusk_fog.lerp(morning_fog, t)
		sun_energy = lerpf(0.42, 0.95, t)
		ambient_energy = lerpf(0.38, 0.50, t)
		fog_density = lerpf(0.0075, 0.0068, t)
	else:
		phase = "dusk"
		sun_col = dusk_sun
		fog_col = dusk_fog
		sun_energy = 0.42
		ambient_energy = 0.38
		fog_density = 0.0075

	return {
		"phase": phase,
		"sun_color": sun_col,
		"sun_energy": sun_energy,
		"ambient_energy": ambient_energy,
		"fog_color": fog_col,
		"fog_density": fog_density,
	}


func apply_lighting_for_minutes(total_minutes: int) -> void:
	var profile: Dictionary = compute_lighting_profile(total_minutes)
	if _sun_light != null:
		_sun_light.light_color = profile["sun_color"] as Color
		_sun_light.light_energy = float(profile["sun_energy"])

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.ambient_light_energy = float(profile["ambient_energy"])
		env.fog_light_color = profile["fog_color"] as Color
		env.fog_density = float(profile["fog_density"])
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
			var fog_c: Color = profile["fog_color"] as Color
			var phase_str: String = str(profile["phase"])
			sky_mat.sky_horizon_color = fog_c.lightened(0.08)
			sky_mat.ground_horizon_color = fog_c.darkened(0.06)
			if phase_str == "dusk":
				sky_mat.sky_top_color = Color(0.11, 0.16, 0.30, 1.0)
			elif phase_str == "evening":
				sky_mat.sky_top_color = Color(0.24, 0.38, 0.64, 1.0)
			else:
				sky_mat.sky_top_color = Color(0.22, 0.50, 0.84, 1.0)


func _apply_graphics_tier() -> void:
	_MaterialLibrary.apply_quality_preset(
		SettingsManager.detail_maps_enabled,
		SettingsManager.ao_enabled
	)

	var is_low: bool = SettingsManager.graphics_tier == SettingsManager.TIER_LOW
	var is_high: bool = SettingsManager.graphics_tier == SettingsManager.TIER_HIGH
	if _sun_light != null:
		_sun_light.directional_shadow_max_distance = SettingsManager.get_shadow_distance()
		_sun_light.directional_shadow_mode = (
			DirectionalLight3D.SHADOW_ORTHOGONAL
			if is_low
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		)
		_sun_light.shadow_blur = 0.7 if is_low else (1.8 if is_high else 1.4)
		_sun_light.shadow_bias = 0.05 if is_low else 0.035
		_sun_light.shadow_normal_bias = 1.8 if is_low else 1.4
		_sun_light.directional_shadow_fade_start = 0.8

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.fog_sky_affect = 0.05 if is_low else 0.12
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.02 if is_low else (1.07 if is_high else 1.05)
		env.adjustment_saturation = 1.0 if is_low else (1.12 if is_high else 1.08)
		env.adjustment_brightness = 1.02
