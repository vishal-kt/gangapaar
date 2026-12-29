# VirtualJoystick — Multi-touch safe left-side movement joystick.
# Tracks its own finger index globally via _input so sliding outside the ring never drops movement.
class_name VirtualJoystick
extends Control

const _ControlMath := preload("res://scripts/utils/mobile_control_math.gd")

@export var max_radius: float = 68.0
@export var deadzone_ratio: float = 0.14
@export var floating_origin: bool = false

@export_group("Nodes")
@export var base_path: NodePath
@export var knob_path: NodePath

var _base: Control = null
var _knob: Control = null
var _touch_index: int = -1
var _rest_center_local: Vector2 = Vector2.ZERO
var _active_center_global: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base = get_node_or_null(base_path) as Control
	_knob = get_node_or_null(knob_path) as Control
	if _base != null:
		_rest_center_local = _base.position + (_base.size * 0.5)
	_apply_visual_settings()
	_reset_knob()
	EventBus.settings_changed.connect(_on_settings_changed)
	visibility_changed.connect(_on_visibility_changed)


func _exit_tree() -> void:
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.disconnect(_on_visibility_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _touch_index != -1:
			_release_touch()


func _on_visibility_changed() -> void:
	if not visible and _touch_index != -1:
		_release_touch()


func _input(event: InputEvent) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING or not is_visible_in_tree():
		if _touch_index != -1:
			_release_touch()
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			if get_global_rect().has_point(touch.position):
				_touch_index = touch.index
				if floating_origin and _base != null:
					_active_center_global = touch.position
					_base.global_position = _active_center_global - (_base.size * 0.5)
				elif _base != null:
					_active_center_global = _base.global_position + (_base.size * 0.5)
				else:
					_active_center_global = touch.position
				_update_stick(touch.position)
		elif not touch.pressed and touch.index == _touch_index:
			_release_touch()

	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_stick(drag.position)


func _update_stick(finger_global_pos: Vector2) -> void:
	var offset: Vector2 = finger_global_pos - _active_center_global
	var clamped: Vector2 = offset.limit_length(max_radius)
	var move_vec: Vector2 = _ControlMath.compute_joystick_vector(
		offset,
		max_radius,
		deadzone_ratio,
		SettingsManager.joystick_sensitivity
	)
	InputManager.set_touch_move_vector(move_vec)

	if _knob != null and _base != null:
		_knob.position = (_base.size * 0.5) + clamped - (_knob.size * 0.5)


func _release_touch() -> void:
	_touch_index = -1
	InputManager.set_touch_move_vector(Vector2.ZERO)
	_reset_knob()


func _reset_knob() -> void:
	if _base != null:
		_base.position = _rest_center_local - (_base.size * 0.5)
	if _knob != null and _base != null:
		_knob.position = (_base.size * 0.5) - (_knob.size * 0.5)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"joystick_scale" or setting_key == &"control_opacity" or setting_key == &"control_layout":
		_apply_visual_settings()


func _apply_visual_settings() -> void:
	var layout_scale: float = 0.90 if SettingsManager.control_layout == SettingsManager.LAYOUT_COMPACT else 1.0
	modulate.a = SettingsManager.control_opacity
	pivot_offset = size * 0.5
	scale = Vector2.ONE * (SettingsManager.joystick_scale * layout_scale)
