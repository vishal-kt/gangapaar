# HudController — Wires Phase 1 mobile touch controls, safe area margins, and optional test readout.
# Sends user intent strictly to InputManager / SettingsManager. Reads EventBus signals only.
class_name HudController
extends Control

@export_group("Action Buttons")
@export var jump_button_path: NodePath
@export var sprint_button_path: NodePath
@export var interact_button_path: NodePath
@export var right_buttons_root_path: NodePath
@export var virtual_joystick_path: NodePath

@export_group("Debug Readout")
@export var debug_panel_path: NodePath
@export var debug_label_path: NodePath
@export var debug_toggle_button_path: NodePath
@export var tier_toggle_button_path: NodePath
@export var pause_button_path: NodePath

@export_group("Status Toast")
@export var toast_panel_path: NodePath
@export var toast_label_path: NodePath

@export_group("Safe Area")
@export var safe_margin_container_path: NodePath

var _jump_button: Button = null
var _sprint_button: Button = null
var _interact_button: Button = null
var _right_buttons_root: Control = null
var _virtual_joystick: Control = null
var _debug_panel: Control = null
var _debug_label: Label = null
var _debug_toggle_button: Button = null
var _tier_toggle_button: Button = null
var _pause_button: Button = null
var _toast_panel: Control = null
var _toast_label: Label = null
var _safe_margin: MarginContainer = null

var _player_state: StringName = &"IDLE"
var _player_pos: Vector3 = Vector3.ZERO
var _player_grounded: bool = true
var _player_chunk: Vector2i = Vector2i.ZERO
var _loaded_chunks_count: int = 0
var _active_npc_count: int = 0
var _clock_text: String = "08:00"
var _last_landmark_name: String = ""
var _prompt_available: bool = false
var _prompt_text: String = ""
var _interact_feedback_timer: float = 0.0
var _toast_timer: float = 0.0
var _debug_refresh_timer: float = 0.0


func _ready() -> void:
	_jump_button = get_node_or_null(jump_button_path) as Button
	_sprint_button = get_node_or_null(sprint_button_path) as Button
	_interact_button = get_node_or_null(interact_button_path) as Button
	_right_buttons_root = get_node_or_null(right_buttons_root_path) as Control
	_virtual_joystick = get_node_or_null(virtual_joystick_path) as Control
	_debug_panel = get_node_or_null(debug_panel_path) as Control
	_debug_label = get_node_or_null(debug_label_path) as Label
	_debug_toggle_button = get_node_or_null(debug_toggle_button_path) as Button
	_tier_toggle_button = get_node_or_null(tier_toggle_button_path) as Button
	_pause_button = get_node_or_null(pause_button_path) as Button
	_toast_panel = get_node_or_null(toast_panel_path) as Control
	_toast_label = get_node_or_null(toast_label_path) as Label
	_safe_margin = get_node_or_null(safe_margin_container_path) as MarginContainer

	_connect_buttons()
	_connect_events()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	_apply_control_settings()
	_refresh_interact_button_text()
	_update_debug_visibility(SettingsManager.show_debug_hud)
	_update_tier_label()
	if _toast_panel != null:
		_toast_panel.visible = false
	_sync_hud_visibility(GameManager.current_state)


func _connect_buttons() -> void:
	if _jump_button != null:
		_jump_button.button_down.connect(_on_jump_down)
	if _sprint_button != null:
		_sprint_button.button_down.connect(_on_sprint_down)
		_sprint_button.button_up.connect(_on_sprint_up)
	if _interact_button != null:
		_interact_button.pressed.connect(_on_interact_pressed)
	if _debug_toggle_button != null:
		_debug_toggle_button.pressed.connect(_on_debug_toggle_pressed)
	if _tier_toggle_button != null:
		_tier_toggle_button.pressed.connect(_on_tier_toggle_pressed)
	if _pause_button != null:
		_pause_button.pressed.connect(_on_pause_pressed)


func _connect_events() -> void:
	EventBus.player_state_changed.connect(_on_player_state_changed)
	EventBus.player_position_updated.connect(_on_player_position_updated)
	EventBus.player_chunk_changed.connect(_on_player_chunk_changed)
	EventBus.chunk_loaded.connect(_on_chunk_loaded)
	EventBus.chunk_unloading.connect(_on_chunk_unloading)
	EventBus.landmark_entered.connect(_on_landmark_entered)
	EventBus.world_time_changed.connect(_on_world_time_changed)
	EventBus.npc_spawned.connect(_on_npc_spawned)
	EventBus.npc_despawned.connect(_on_npc_despawned)
	EventBus.interact_prompt_changed.connect(_on_interact_prompt_changed)
	EventBus.game_state_changed.connect(_on_game_state_changed)
	EventBus.debug_overlay_toggled.connect(_update_debug_visibility)
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.toast_message.connect(_show_toast)
	EventBus.save_completed.connect(_on_save_completed)
	EventBus.save_failed.connect(_on_save_failed)
	EventBus.save_recovered.connect(_on_save_recovered)


func _exit_tree() -> void:
	if get_viewport() != null and get_viewport().size_changed.is_connected(_apply_safe_area):
		get_viewport().size_changed.disconnect(_apply_safe_area)
	if EventBus.player_state_changed.is_connected(_on_player_state_changed):
		EventBus.player_state_changed.disconnect(_on_player_state_changed)
	if EventBus.player_position_updated.is_connected(_on_player_position_updated):
		EventBus.player_position_updated.disconnect(_on_player_position_updated)
	if EventBus.player_chunk_changed.is_connected(_on_player_chunk_changed):
		EventBus.player_chunk_changed.disconnect(_on_player_chunk_changed)
	if EventBus.chunk_loaded.is_connected(_on_chunk_loaded):
		EventBus.chunk_loaded.disconnect(_on_chunk_loaded)
	if EventBus.chunk_unloading.is_connected(_on_chunk_unloading):
		EventBus.chunk_unloading.disconnect(_on_chunk_unloading)
	if EventBus.landmark_entered.is_connected(_on_landmark_entered):
		EventBus.landmark_entered.disconnect(_on_landmark_entered)
	if EventBus.world_time_changed.is_connected(_on_world_time_changed):
		EventBus.world_time_changed.disconnect(_on_world_time_changed)
	if EventBus.npc_spawned.is_connected(_on_npc_spawned):
		EventBus.npc_spawned.disconnect(_on_npc_spawned)
	if EventBus.npc_despawned.is_connected(_on_npc_despawned):
		EventBus.npc_despawned.disconnect(_on_npc_despawned)
	if EventBus.interact_prompt_changed.is_connected(_on_interact_prompt_changed):
		EventBus.interact_prompt_changed.disconnect(_on_interact_prompt_changed)
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)
	if EventBus.debug_overlay_toggled.is_connected(_update_debug_visibility):
		EventBus.debug_overlay_toggled.disconnect(_update_debug_visibility)
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if EventBus.interact_requested.is_connected(_on_interact_requested):
		EventBus.interact_requested.disconnect(_on_interact_requested)
	if EventBus.toast_message.is_connected(_show_toast):
		EventBus.toast_message.disconnect(_show_toast)
	if EventBus.save_completed.is_connected(_on_save_completed):
		EventBus.save_completed.disconnect(_on_save_completed)
	if EventBus.save_failed.is_connected(_on_save_failed):
		EventBus.save_failed.disconnect(_on_save_failed)
	if EventBus.save_recovered.is_connected(_on_save_recovered):
		EventBus.save_recovered.disconnect(_on_save_recovered)


func _process(delta: float) -> void:
	if _interact_feedback_timer > 0.0:
		_interact_feedback_timer = maxf(_interact_feedback_timer - delta, 0.0)
		if _interact_feedback_timer <= 0.0 and _interact_button != null:
			_refresh_interact_button_text()

	if _toast_timer > 0.0:
		_toast_timer = maxf(_toast_timer - delta, 0.0)
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false

	if _debug_panel != null and _debug_panel.visible:
		_debug_refresh_timer += delta
		if _debug_refresh_timer >= 0.2:
			_debug_refresh_timer = 0.0
			_refresh_debug_label()


func _on_jump_down() -> void:
	InputManager.request_jump()


func _on_sprint_down() -> void:
	InputManager.set_touch_sprint_pressed(true)


func _on_sprint_up() -> void:
	InputManager.set_touch_sprint_pressed(false)


func _on_interact_pressed() -> void:
	InputManager.request_interact()


func _on_interact_requested() -> void:
	if not _prompt_available and _interact_button != null:
		_interact_button.text = "NO TARGET"
		_interact_feedback_timer = 0.8


func _on_interact_prompt_changed(is_available: bool, prompt_text: String) -> void:
	_prompt_available = is_available
	_prompt_text = prompt_text
	_refresh_interact_button_text()


func _refresh_interact_button_text() -> void:
	if _interact_button == null:
		return
	if _prompt_available and not _prompt_text.is_empty():
		var upper: String = _prompt_text.to_upper()
		if _prompt_text.length() <= 14:
			_interact_button.text = _prompt_text
		elif upper.contains("MOTORCYCLE") or upper.contains("RIDE") or upper.contains("VEHICLE"):
			_interact_button.text = "RIDE"
		else:
			_interact_button.text = "TALK"
		_interact_button.modulate.a = 1.0
	else:
		_interact_button.text = "INTERACT"
		_interact_button.modulate.a = 0.50


func _on_game_state_changed(new_state: int, _prev: int) -> void:
	_sync_hud_visibility(new_state)


func _sync_hud_visibility(state: int) -> void:
	var on_foot: bool = (state == GameManager.GameState.PLAYING)
	var riding: bool = (state == GameManager.GameState.RIDING)
	visible = on_foot or riding
	if _right_buttons_root != null:
		_right_buttons_root.visible = on_foot
	if _virtual_joystick != null:
		_virtual_joystick.visible = on_foot


func _on_debug_toggle_pressed() -> void:
	AudioManager.play_ui("ui_tap")
	SettingsManager.set_debug_hud_visible(not SettingsManager.show_debug_hud)


func _on_tier_toggle_pressed() -> void:
	AudioManager.play_ui("ui_tap")
	SettingsManager.cycle_graphics_tier()
	_update_tier_label()


func _on_pause_pressed() -> void:
	AudioManager.play_ui("ui_tap")
	EventBus.pause_menu_requested.emit()


func _on_save_completed(_slot: int, is_autosave: bool) -> void:
	if not is_autosave:
		_show_toast("Game saved.")


func _on_save_failed(_slot: int, _error_code: String, _message: String) -> void:
	_show_toast("Save failed.")


func _on_save_recovered(_slot: int, _message: String) -> void:
	_show_toast("Save recovered from backup.")


func _show_toast(message: String) -> void:
	if _toast_label == null or _toast_panel == null or message.is_empty():
		return
	_toast_label.text = message
	_toast_panel.visible = true
	_toast_timer = 2.8


func _on_player_state_changed(state_name: StringName) -> void:
	_player_state = state_name


func _on_player_position_updated(world_position: Vector3, is_grounded: bool) -> void:
	_player_pos = world_position
	_player_grounded = is_grounded


func _on_player_chunk_changed(new_chunk: Vector2i, _previous_chunk: Vector2i) -> void:
	_player_chunk = new_chunk


func _on_chunk_loaded(_chunk_coord: Vector2i, _chunk_node: Node3D) -> void:
	_loaded_chunks_count += 1


func _on_chunk_unloading(_chunk_coord: Vector2i) -> void:
	_loaded_chunks_count = maxi(0, _loaded_chunks_count - 1)


func _on_npc_spawned(_npc_id: String, _archetype: String) -> void:
	_active_npc_count += 1


func _on_npc_despawned(_npc_id: String) -> void:
	_active_npc_count = maxi(0, _active_npc_count - 1)


func _on_world_time_changed(_total_minutes: int, hour: int, minute: int) -> void:
	_clock_text = "%02d:%02d" % [hour, minute]


func _on_landmark_entered(_landmark_id: String, display_name: String) -> void:
	_last_landmark_name = display_name


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"button_scale" or setting_key == &"control_opacity" or setting_key == &"control_layout":
		_apply_control_settings()
	elif setting_key == &"graphics_tier":
		_update_tier_label()


func _apply_control_settings() -> void:
	if _right_buttons_root != null:
		var layout_scale: float = 0.90 if SettingsManager.control_layout == SettingsManager.LAYOUT_COMPACT else 1.0
		_right_buttons_root.modulate.a = SettingsManager.control_opacity
		_right_buttons_root.scale = Vector2.ONE * (SettingsManager.button_scale * layout_scale)


func _update_debug_visibility(is_visible_flag: bool) -> void:
	if _debug_panel != null:
		_debug_panel.visible = is_visible_flag
	if _debug_toggle_button != null:
		_debug_toggle_button.text = "HUD: ON" if is_visible_flag else "HUD: OFF"


func _update_tier_label() -> void:
	if _tier_toggle_button != null:
		_tier_toggle_button.text = "GFX: %s" % SettingsManager.graphics_tier.to_upper()


func _refresh_debug_label() -> void:
	if _debug_label == null:
		return
	var fps: int = Engine.get_frames_per_second()
	var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var touches: int = InputManager.get_active_touch_count()
	var area_text: String = _last_landmark_name if not _last_landmark_name.is_empty() else "-"
	var prompt_line: String = _prompt_text if _prompt_available else "none"
	_debug_label.text = (
		"Godot %s | %s | %s\nFPS: %d | Draws: %d | Touches: %d\nChunk: (%d,%d) [%d] | NPCs: %d | State: %s\nArea: %s | Prompt: %s"
		% [
			GameManager.TARGET_GODOT_VERSION,
			SettingsManager.graphics_tier.to_upper(),
			_clock_text,
			fps,
			dc,
			touches,
			_player_chunk.x,
			_player_chunk.y,
			_loaded_chunks_count,
			_active_npc_count,
			str(_player_state),
			area_text,
			prompt_line,
		]
	)


func _apply_safe_area() -> void:
	if _safe_margin == null:
		return
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return

	var safe_rect: Rect2i = GameManager.get_safe_area_rect()
	if safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return

	var vp_size: Vector2 = get_viewport_rect().size
	var scale_x: float = vp_size.x / float(win_size.x)
	var scale_y: float = vp_size.y / float(win_size.y)

	var left_pad: int = maxi(16, int(float(safe_rect.position.x) * scale_x))
	var top_pad: int = maxi(16, int(float(safe_rect.position.y) * scale_y))
	var right_px: int = maxi(0, win_size.x - safe_rect.end.x)
	var bottom_px: int = maxi(0, win_size.y - safe_rect.end.y)
	var right_pad: int = maxi(16, int(float(right_px) * scale_x))
	var bottom_pad: int = maxi(16, int(float(bottom_px) * scale_y))

	_safe_margin.add_theme_constant_override("margin_left", left_pad)
	_safe_margin.add_theme_constant_override("margin_top", top_pad)
	_safe_margin.add_theme_constant_override("margin_right", right_pad)
	_safe_margin.add_theme_constant_override("margin_bottom", bottom_pad)
