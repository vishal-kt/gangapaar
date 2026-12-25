# HudController — Wires Phase 1 mobile touch controls, safe area margins, and optional test readout.
# Sends user intent strictly to InputManager / SettingsManager. Reads EventBus signals only.
class_name HudController
extends Control

@export_group("Action Buttons")
@export var jump_button_path: NodePath
@export var sprint_button_path: NodePath
@export var interact_button_path: NodePath
@export var right_buttons_root_path: NodePath

@export_group("Debug Readout")
@export var debug_panel_path: NodePath
@export var debug_label_path: NodePath
@export var debug_toggle_button_path: NodePath
@export var tier_toggle_button_path: NodePath

@export_group("Safe Area")
@export var safe_margin_container_path: NodePath

var _jump_button: Button = null
var _sprint_button: Button = null
var _interact_button: Button = null
var _right_buttons_root: Control = null
var _debug_panel: Control = null
var _debug_label: Label = null
var _debug_toggle_button: Button = null
var _tier_toggle_button: Button = null
var _safe_margin: MarginContainer = null

var _player_state: StringName = &"IDLE"
var _player_pos: Vector3 = Vector3.ZERO
var _player_grounded: bool = true
var _interact_feedback_timer: float = 0.0
var _debug_refresh_timer: float = 0.0


func _ready() -> void:
	_jump_button = get_node_or_null(jump_button_path) as Button
	_sprint_button = get_node_or_null(sprint_button_path) as Button
	_interact_button = get_node_or_null(interact_button_path) as Button
	_right_buttons_root = get_node_or_null(right_buttons_root_path) as Control
	_debug_panel = get_node_or_null(debug_panel_path) as Control
	_debug_label = get_node_or_null(debug_label_path) as Label
	_debug_toggle_button = get_node_or_null(debug_toggle_button_path) as Button
	_tier_toggle_button = get_node_or_null(tier_toggle_button_path) as Button
	_safe_margin = get_node_or_null(safe_margin_container_path) as MarginContainer

	_connect_buttons()
	_connect_events()
	_apply_safe_area()
	_apply_control_settings()
	_update_debug_visibility(SettingsManager.show_debug_hud)
	_update_tier_label()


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


func _connect_events() -> void:
	EventBus.player_state_changed.connect(_on_player_state_changed)
	EventBus.player_position_updated.connect(_on_player_position_updated)
	EventBus.debug_overlay_toggled.connect(_update_debug_visibility)
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.interact_requested.connect(_on_interact_requested)


func _process(delta: float) -> void:
	if _interact_feedback_timer > 0.0:
		_interact_feedback_timer = maxf(_interact_feedback_timer - delta, 0.0)
		if _interact_feedback_timer <= 0.0 and _interact_button != null:
			_interact_button.text = "INTERACT"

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
	# Confirms button signal wiring in Phase 1 before Phase 3 Interactable objects exist.
	if _interact_button != null:
		_interact_button.text = "NO TARGET"
		_interact_feedback_timer = 0.8


func _on_debug_toggle_pressed() -> void:
	SettingsManager.set_debug_hud_visible(not SettingsManager.show_debug_hud)


func _on_tier_toggle_pressed() -> void:
	var next_tier: String = (
		SettingsManager.TIER_MEDIUM
		if SettingsManager.graphics_tier == SettingsManager.TIER_LOW
		else SettingsManager.TIER_LOW
	)
	SettingsManager.set_graphics_tier(next_tier)
	_update_tier_label()


func _on_player_state_changed(state_name: StringName) -> void:
	_player_state = state_name


func _on_player_position_updated(world_position: Vector3, is_grounded: bool) -> void:
	_player_pos = world_position
	_player_grounded = is_grounded


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"button_scale" or setting_key == &"control_opacity":
		_apply_control_settings()
	elif setting_key == &"graphics_tier":
		_update_tier_label()


func _apply_control_settings() -> void:
	if _right_buttons_root != null:
		_right_buttons_root.modulate.a = SettingsManager.control_opacity
		_right_buttons_root.scale = Vector2.ONE * SettingsManager.button_scale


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
	_debug_label.text = (
		"Godot %s | %s\nFPS: %d | Draws: %d | Touches: %d\nState: %s | Grounded: %s\nPos: (%.1f, %.1f, %.1f)"
		% [
			GameManager.TARGET_GODOT_VERSION,
			SettingsManager.graphics_tier.to_upper(),
			fps,
			dc,
			touches,
			str(_player_state),
			"YES" if _player_grounded else "NO",
			_player_pos.x,
			_player_pos.y,
			_player_pos.z,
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
