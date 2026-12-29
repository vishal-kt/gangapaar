# VehicleHUDUI — Mobile-first landscape riding controls shown strictly in GameState.RIDING.
# Routes all steering/throttle/brake/dismount intent to InputManager and registers button rects
# with TouchCameraZone so multi-touch camera drag never fights driving buttons.
class_name VehicleHUDUI
extends Control

@export_group("Safe Area & Containers")
@export var safe_margin_path: NodePath
@export var left_controls_path: NodePath
@export var right_controls_path: NodePath
@export var camera_zone_path: NodePath

@export_group("Buttons & Readout")
@export var steer_left_button_path: NodePath
@export var steer_right_button_path: NodePath
@export var accel_button_path: NodePath
@export var brake_button_path: NodePath
@export var dismount_button_path: NodePath
@export var speed_label_path: NodePath

var _safe_margin: MarginContainer = null
var _left_controls: Control = null
var _right_controls: Control = null
var _camera_zone: TouchCameraZone = null
var _steer_left_btn: Button = null
var _steer_right_btn: Button = null
var _accel_btn: Button = null
var _brake_btn: Button = null
var _dismount_btn: Button = null
var _speed_label: Label = null

var _steer_left_held: bool = false
var _steer_right_held: bool = false
var _accel_held: bool = false
var _brake_held: bool = false
var _registered_exclusions: Array[Control] = []


func _ready() -> void:
	_safe_margin = get_node_or_null(safe_margin_path) as MarginContainer
	_left_controls = get_node_or_null(left_controls_path) as Control
	_right_controls = get_node_or_null(right_controls_path) as Control
	_camera_zone = get_node_or_null(camera_zone_path) as TouchCameraZone
	_steer_left_btn = get_node_or_null(steer_left_button_path) as Button
	_steer_right_btn = get_node_or_null(steer_right_button_path) as Button
	_accel_btn = get_node_or_null(accel_button_path) as Button
	_brake_btn = get_node_or_null(brake_button_path) as Button
	_dismount_btn = get_node_or_null(dismount_button_path) as Button
	_speed_label = get_node_or_null(speed_label_path) as Label

	_connect_buttons()
	_register_camera_exclusions()
	_connect_events()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_apply_safe_area)

	_apply_safe_area()
	_apply_control_settings()
	_update_speed_label(0)
	visible = (GameManager.current_state == GameManager.GameState.RIDING)


func _exit_tree() -> void:
	_release_all_inputs()
	if _camera_zone != null and is_instance_valid(_camera_zone):
		for ctrl: Control in _registered_exclusions:
			if is_instance_valid(ctrl):
				_camera_zone.unregister_excluded_control(ctrl)
	_registered_exclusions.clear()

	if get_viewport() != null and get_viewport().size_changed.is_connected(_apply_safe_area):
		get_viewport().size_changed.disconnect(_apply_safe_area)
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)
	if EventBus.vehicle_speed_updated.is_connected(_on_vehicle_speed_updated):
		EventBus.vehicle_speed_updated.disconnect(_on_vehicle_speed_updated)
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.disconnect(_on_visibility_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all_inputs()


func _connect_buttons() -> void:
	if _steer_left_btn != null:
		_steer_left_btn.button_down.connect(_on_steer_left_down)
		_steer_left_btn.button_up.connect(_on_steer_left_up)
	if _steer_right_btn != null:
		_steer_right_btn.button_down.connect(_on_steer_right_down)
		_steer_right_btn.button_up.connect(_on_steer_right_up)
	if _accel_btn != null:
		_accel_btn.button_down.connect(_on_accel_down)
		_accel_btn.button_up.connect(_on_accel_up)
	if _brake_btn != null:
		_brake_btn.button_down.connect(_on_brake_down)
		_brake_btn.button_up.connect(_on_brake_up)
	if _dismount_btn != null:
		_dismount_btn.pressed.connect(_on_dismount_pressed)


func _register_camera_exclusions() -> void:
	if _camera_zone == null:
		return
	for btn: Button in [_steer_left_btn, _steer_right_btn, _accel_btn, _brake_btn, _dismount_btn]:
		if btn != null:
			_camera_zone.register_excluded_control(btn)
			_registered_exclusions.append(btn)


func _connect_events() -> void:
	EventBus.game_state_changed.connect(_on_game_state_changed)
	EventBus.vehicle_speed_updated.connect(_on_vehicle_speed_updated)
	EventBus.settings_changed.connect(_on_settings_changed)
	visibility_changed.connect(_on_visibility_changed)


func _on_game_state_changed(new_state: int, _prev: int) -> void:
	var riding: bool = (new_state == GameManager.GameState.RIDING)
	visible = riding
	if not riding:
		_release_all_inputs()


func _on_visibility_changed() -> void:
	if not visible:
		_release_all_inputs()


func _on_steer_left_down() -> void:
	_steer_left_held = true
	_push_steer()


func _on_steer_left_up() -> void:
	_steer_left_held = false
	_push_steer()


func _on_steer_right_down() -> void:
	_steer_right_held = true
	_push_steer()


func _on_steer_right_up() -> void:
	_steer_right_held = false
	_push_steer()


func _on_accel_down() -> void:
	_accel_held = true
	InputManager.set_vehicle_throttle(1.0)


func _on_accel_up() -> void:
	_accel_held = false
	InputManager.set_vehicle_throttle(0.0)


func _on_brake_down() -> void:
	_brake_held = true
	InputManager.set_vehicle_brake(1.0)


func _on_brake_up() -> void:
	_brake_held = false
	InputManager.set_vehicle_brake(0.0)


func _on_dismount_pressed() -> void:
	AudioManager.play_ui("ui_tap")
	InputManager.request_dismount()


func _push_steer() -> void:
	var steer: float = 0.0
	if _steer_left_held:
		steer -= 1.0
	if _steer_right_held:
		steer += 1.0
	InputManager.set_vehicle_steer(steer)


func _release_all_inputs() -> void:
	_steer_left_held = false
	_steer_right_held = false
	_accel_held = false
	_brake_held = false
	InputManager.set_vehicle_throttle(0.0)
	InputManager.set_vehicle_brake(0.0)
	InputManager.set_vehicle_steer(0.0)


func _on_vehicle_speed_updated(speed_kmh: int, _speed_mps: float, _max_mps: float) -> void:
	_update_speed_label(speed_kmh)


func _update_speed_label(speed_kmh: int) -> void:
	if _speed_label != null:
		_speed_label.text = "%d km/h" % maxi(0, speed_kmh)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"button_scale" or setting_key == &"control_opacity" or setting_key == &"control_layout":
		_apply_control_settings()


func _apply_control_settings() -> void:
	var layout_scale: float = 0.90 if SettingsManager.control_layout == SettingsManager.LAYOUT_COMPACT else 1.0
	var s: float = SettingsManager.button_scale * layout_scale
	if _left_controls != null:
		_left_controls.modulate.a = SettingsManager.control_opacity
		_left_controls.scale = Vector2.ONE * s
	if _right_controls != null:
		_right_controls.modulate.a = SettingsManager.control_opacity
		_right_controls.scale = Vector2.ONE * s


func _apply_safe_area() -> void:
	if _safe_margin == null or DisplayServer.get_name() == "headless":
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
	_safe_margin.add_theme_constant_override("margin_left", maxi(16, int(float(safe_rect.position.x) * scale_x)))
	_safe_margin.add_theme_constant_override("margin_top", maxi(16, int(float(safe_rect.position.y) * scale_y)))
	_safe_margin.add_theme_constant_override("margin_right", maxi(16, int(float(maxi(0, win_size.x - safe_rect.end.x)) * scale_x)))
	_safe_margin.add_theme_constant_override("margin_bottom", maxi(16, int(float(maxi(0, win_size.y - safe_rect.end.y)) * scale_y)))
