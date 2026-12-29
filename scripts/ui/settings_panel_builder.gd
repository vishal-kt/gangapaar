# SettingsPanelBuilder — Builds organized, touch-friendly (>=48dp) Graphics/Controls/Audio/System
# sections inside SaveMenuUI's ScrollContainer using the existing SettingsManager autoload.
class_name SettingsPanelBuilder
extends RefCounted


static func build_into(
	container: VBoxContainer,
	active_tab: String,
	on_select_tab: Callable,
	on_refresh: Callable,
	on_status: Callable
) -> void:
	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	for tab_id: String in ["graphics", "controls", "audio", "system"]:
		var btn: Button = Button.new()
		btn.text = tab_id.capitalize()
		btn.custom_minimum_size = Vector2(72, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 14)
		btn.disabled = (tab_id == active_tab)
		var captured: String = tab_id
		btn.pressed.connect(func() -> void:
			AudioManager.play_ui("ui_tap")
			on_select_tab.call(captured)
		)
		tab_row.add_child(btn)
	container.add_child(tab_row)

	match active_tab:
		"graphics":
			_build_graphics(container, on_refresh, on_status)
		"controls":
			_build_controls(container, on_refresh, on_status)
		"audio":
			_build_audio(container, on_refresh, on_status)
		_:
			_build_system(container, on_refresh, on_status)


static func _build_graphics(container: VBoxContainer, on_refresh: Callable, on_status: Callable) -> void:
	var preset_row: HBoxContainer = HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	for tier: String in [SettingsManager.TIER_LOW, SettingsManager.TIER_MEDIUM, SettingsManager.TIER_HIGH]:
		var btn: Button = Button.new()
		btn.text = tier.to_upper()
		btn.custom_minimum_size = Vector2(84, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 15)
		btn.disabled = (SettingsManager.graphics_tier == tier)
		var t: String = tier
		btn.pressed.connect(func() -> void:
			AudioManager.play_ui("ui_tap")
			SettingsManager.set_graphics_tier(t)
			on_status.call("Graphics preset: %s (saved globally)." % t.to_upper())
			on_refresh.call()
		)
		preset_row.add_child(btn)
	container.add_child(preset_row)

	_add_toggle(container, "Target FPS: %d" % SettingsManager.target_fps, func() -> void:
		SettingsManager.set_target_fps(60 if SettingsManager.target_fps <= 30 else 30)
		on_refresh.call()
	)
	_add_toggle(container, "Dust Particles: %s" % _onoff(SettingsManager.dust_particles_enabled), func() -> void:
		SettingsManager.set_dust_particles_enabled(not SettingsManager.dust_particles_enabled)
		on_refresh.call()
	)
	_add_toggle(container, "Detail / Normal Maps: %s" % _onoff(SettingsManager.detail_maps_enabled), func() -> void:
		SettingsManager.set_detail_maps_enabled(not SettingsManager.detail_maps_enabled)
		on_refresh.call()
	)
	_add_toggle(container, "Procedural AO: %s" % _onoff(SettingsManager.ao_enabled), func() -> void:
		SettingsManager.set_ao_enabled(not SettingsManager.ao_enabled)
		on_refresh.call()
	)


static func _build_controls(container: VBoxContainer, on_refresh: Callable, _on_status: Callable) -> void:
	_add_stepper(container, "Camera Sens: %.2f" % SettingsManager.camera_sensitivity,
		func() -> void:
			SettingsManager.set_camera_sensitivity(SettingsManager.camera_sensitivity - 0.15)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_camera_sensitivity(SettingsManager.camera_sensitivity + 0.15)
			on_refresh.call()
	)
	_add_stepper(container, "Joystick Sens: %.2f" % SettingsManager.joystick_sensitivity,
		func() -> void:
			SettingsManager.set_joystick_sensitivity(SettingsManager.joystick_sensitivity - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_joystick_sensitivity(SettingsManager.joystick_sensitivity + 0.1)
			on_refresh.call()
	)
	_add_stepper(container, "Joystick Size: %.2f" % SettingsManager.joystick_scale,
		func() -> void:
			SettingsManager.set_joystick_scale(SettingsManager.joystick_scale - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_joystick_scale(SettingsManager.joystick_scale + 0.1)
			on_refresh.call()
	)
	_add_stepper(container, "Button Size: %.2f" % SettingsManager.button_scale,
		func() -> void:
			SettingsManager.set_button_scale(SettingsManager.button_scale - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_button_scale(SettingsManager.button_scale + 0.1)
			on_refresh.call()
	)
	_add_stepper(container, "Control Opacity: %d%%" % int(round(SettingsManager.control_opacity * 100.0)),
		func() -> void:
			SettingsManager.set_control_opacity(SettingsManager.control_opacity - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_control_opacity(SettingsManager.control_opacity + 0.1)
			on_refresh.call()
	)
	_add_stepper(container, "Max Pitch: %d°" % int(round(SettingsManager.camera_max_pitch_deg)),
		func() -> void:
			SettingsManager.set_camera_max_pitch_deg(SettingsManager.camera_max_pitch_deg - 5.0)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_camera_max_pitch_deg(SettingsManager.camera_max_pitch_deg + 5.0)
			on_refresh.call()
	)
	_add_toggle(container, "Control Layout: %s" % SettingsManager.control_layout.to_upper(), func() -> void:
		var next: String = SettingsManager.LAYOUT_COMPACT if SettingsManager.control_layout == SettingsManager.LAYOUT_STANDARD else SettingsManager.LAYOUT_STANDARD
		SettingsManager.set_control_layout(next)
		on_refresh.call()
	)
	_add_toggle(container, "Invert Camera Y: %s" % _onoff(SettingsManager.invert_y), func() -> void:
		SettingsManager.set_invert_y(not SettingsManager.invert_y)
		on_refresh.call()
	)
	_add_toggle(container, "Sprint Toggle Mode: %s" % _onoff(SettingsManager.sprint_toggle_mode), func() -> void:
		SettingsManager.set_sprint_toggle_mode(not SettingsManager.sprint_toggle_mode)
		on_refresh.call()
	)


static func _build_audio(container: VBoxContainer, on_refresh: Callable, _on_status: Callable) -> void:
	_add_toggle(container, "Audio Muted: %s" % _onoff(SettingsManager.audio_muted), func() -> void:
		SettingsManager.set_audio_muted(not SettingsManager.audio_muted)
		on_refresh.call()
	)
	_add_stepper(container, "Master: %d%%" % int(round(SettingsManager.master_volume * 100.0)),
		func() -> void:
			SettingsManager.set_master_volume(SettingsManager.master_volume - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_master_volume(SettingsManager.master_volume + 0.1)
			on_refresh.call()
	)
	_add_stepper(container, "SFX: %d%%" % int(round(SettingsManager.sfx_volume * 100.0)),
		func() -> void:
			SettingsManager.set_sfx_volume(SettingsManager.sfx_volume - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_sfx_volume(SettingsManager.sfx_volume + 0.1)
			on_refresh.call()
	)
	_add_stepper(container, "Ambient: %d%%" % int(round(SettingsManager.ambient_volume * 100.0)),
		func() -> void:
			SettingsManager.set_ambient_volume(SettingsManager.ambient_volume - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_ambient_volume(SettingsManager.ambient_volume + 0.1)
			on_refresh.call()
	)
	_add_stepper(container, "UI: %d%%" % int(round(SettingsManager.ui_volume * 100.0)),
		func() -> void:
			SettingsManager.set_ui_volume(SettingsManager.ui_volume - 0.1)
			on_refresh.call(),
		func() -> void:
			SettingsManager.set_ui_volume(SettingsManager.ui_volume + 0.1)
			on_refresh.call()
	)


static func _build_system(container: VBoxContainer, on_refresh: Callable, on_status: Callable) -> void:
	_add_toggle(container, "Keep Screen On: %s" % _onoff(SettingsManager.keep_screen_on), func() -> void:
		SettingsManager.set_keep_screen_on(not SettingsManager.keep_screen_on)
		on_refresh.call()
	)
	_add_toggle(container, "Debug HUD: %s" % _onoff(SettingsManager.show_debug_hud), func() -> void:
		SettingsManager.set_debug_hud_visible(not SettingsManager.show_debug_hud)
		on_refresh.call()
	)
	_add_toggle(container, "Reset All Settings to Defaults", func() -> void:
		SettingsManager.reset_to_defaults()
		on_status.call("Settings reset to mobile-safe defaults.")
		on_refresh.call()
	)


static func _add_toggle(container: VBoxContainer, label_text: String, cb: Callable) -> void:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(96, 48)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 15)
	btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_tap")
		cb.call()
	)
	container.add_child(btn)


static func _add_stepper(container: VBoxContainer, label_text: String, on_minus: Callable, on_plus: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 15)
	row.add_child(lbl)

	var minus_btn: Button = Button.new()
	minus_btn.text = "−"
	minus_btn.custom_minimum_size = Vector2(64, 48)
	minus_btn.add_theme_font_size_override("font_size", 18)
	minus_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_tap")
		on_minus.call()
	)
	row.add_child(minus_btn)

	var plus_btn: Button = Button.new()
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(64, 48)
	plus_btn.add_theme_font_size_override("font_size", 18)
	plus_btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_tap")
		on_plus.call()
	)
	row.add_child(plus_btn)

	container.add_child(row)


static func _onoff(flag: bool) -> String:
	return "ON" if flag else "OFF"
