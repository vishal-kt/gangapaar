# InputManager — Unified multi-touch mobile + desktop debug input state.
# Gameplay scripts read ONLY from this autoload; they never touch UI controls directly.
# Dependencies: SettingsManager, EventBus.
extends Node

const DEADZONE_MOVE: float = 0.12

var gameplay_input_enabled: bool = true

var _touch_move_vector: Vector2 = Vector2.ZERO
var _pending_look_delta: Vector2 = Vector2.ZERO
var _touch_sprint_held: bool = false
var _sprint_toggled_on: bool = false
var _jump_buffered: bool = false
var _interact_buffered: bool = false
var _vehicle_throttle: float = 0.0
var _vehicle_brake: float = 0.0
var _vehicle_steer: float = 0.0
var _dismount_buffered: bool = false
var _active_touch_indices: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		clear_transient_inputs()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		SettingsManager.set_debug_hud_visible(not SettingsManager.show_debug_hud)
	if event.is_action_pressed("ui_cancel"):
		EventBus.pause_menu_requested.emit()
		return
	if not gameplay_input_enabled:
		return
	if event.is_action_pressed("jump"):
		request_jump()
	if event.is_action_pressed("interact"):
		request_interact()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if touch_event.pressed:
			_active_touch_indices[touch_event.index] = touch_event.position
		else:
			_active_touch_indices.erase(touch_event.index)
	elif event is InputEventScreenDrag:
		var drag_event: InputEventScreenDrag = event as InputEventScreenDrag
		_active_touch_indices[drag_event.index] = drag_event.position


func set_touch_move_vector(vec: Vector2) -> void:
	if vec.length() < DEADZONE_MOVE:
		_touch_move_vector = Vector2.ZERO
	else:
		_touch_move_vector = vec.limit_length(1.0)


func add_look_delta(delta: Vector2) -> void:
	var y_sign: float = -1.0 if SettingsManager.invert_y else 1.0
	_pending_look_delta += Vector2(delta.x, delta.y * y_sign)


func consume_look_delta() -> Vector2:
	var delta: Vector2 = _pending_look_delta
	_pending_look_delta = Vector2.ZERO
	return delta


func set_touch_sprint_pressed(pressed: bool) -> void:
	if SettingsManager.sprint_toggle_mode:
		if pressed:
			_sprint_toggled_on = not _sprint_toggled_on
	else:
		_touch_sprint_held = pressed


func request_jump() -> void:
	if not gameplay_input_enabled:
		return
	_jump_buffered = true


func consume_jump_pressed() -> bool:
	var fired: bool = _jump_buffered
	_jump_buffered = false
	return fired


func request_interact() -> void:
	if not gameplay_input_enabled:
		return
	_interact_buffered = true
	EventBus.interact_requested.emit()


func consume_interact_pressed() -> bool:
	var fired: bool = _interact_buffered
	_interact_buffered = false
	return fired


func get_move_vector() -> Vector2:
	if not gameplay_input_enabled:
		return Vector2.ZERO
	var kb_vec: Vector2 = Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_forward", "move_backward")
	)
	if kb_vec.length_squared() > 0.001:
		return kb_vec.limit_length(1.0)
	return _touch_move_vector


func is_sprinting() -> bool:
	if not gameplay_input_enabled:
		return false
	if Input.is_action_pressed("sprint"):
		return true
	if SettingsManager.sprint_toggle_mode:
		return _sprint_toggled_on
	return _touch_sprint_held


func set_vehicle_throttle(value: float) -> void:
	_vehicle_throttle = clampf(value, 0.0, 1.0)


func set_vehicle_brake(value: float) -> void:
	_vehicle_brake = clampf(value, 0.0, 1.0)


func set_vehicle_steer(value: float) -> void:
	_vehicle_steer = clampf(value, -1.0, 1.0)


func get_vehicle_throttle() -> float:
	if not gameplay_input_enabled:
		return 0.0
	var kb: float = maxf(0.0, -Input.get_axis("move_forward", "move_backward"))
	return maxf(kb, _vehicle_throttle)


func get_vehicle_brake() -> float:
	if not gameplay_input_enabled:
		return 0.0
	var kb: float = maxf(0.0, Input.get_axis("move_forward", "move_backward"))
	return maxf(kb, _vehicle_brake)


func get_vehicle_steer() -> float:
	if not gameplay_input_enabled:
		return 0.0
	var kb: float = Input.get_axis("move_left", "move_right")
	if absf(kb) > 0.01:
		return clampf(kb, -1.0, 1.0)
	return _vehicle_steer


func request_dismount() -> void:
	if not gameplay_input_enabled:
		return
	_dismount_buffered = true


func consume_dismount_pressed() -> bool:
	var fired: bool = _dismount_buffered
	_dismount_buffered = false
	return fired


func get_active_touch_count() -> int:
	return _active_touch_indices.size()


func clear_transient_inputs() -> void:
	_touch_move_vector = Vector2.ZERO
	_pending_look_delta = Vector2.ZERO
	_touch_sprint_held = false
	_sprint_toggled_on = false
	_jump_buffered = false
	_interact_buffered = false
	_vehicle_throttle = 0.0
	_vehicle_brake = 0.0
	_vehicle_steer = 0.0
	_dismount_buffered = false
	_active_touch_indices.clear()
