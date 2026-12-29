# TouchCameraZone — Right-side multi-touch drag surface for camera rotation.
# Ignores touches starting inside excluded action buttons and ignores left-side joystick fingers.
# Also supports right-mouse-button drag for desktop testing in the Godot editor.
class_name TouchCameraZone
extends Control

const _ControlMath := preload("res://scripts/utils/mobile_control_math.gd")

@export var excluded_control_paths: Array[NodePath] = []
@export var max_drag_step_px: float = 96.0

var _excluded_controls: Array[Control] = []
var _touch_index: int = -1
var _mouse_dragging: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path: NodePath in excluded_control_paths:
		var node: Control = get_node_or_null(path) as Control
		if node != null:
			_excluded_controls.append(node)
	visibility_changed.connect(_on_visibility_changed)


func _exit_tree() -> void:
	if visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.disconnect(_on_visibility_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_reset_drag_state()


func _on_visibility_changed() -> void:
	if not visible:
		_reset_drag_state()


func _reset_drag_state() -> void:
	_touch_index = -1
	_mouse_dragging = false


func register_excluded_control(ctrl: Control) -> void:
	if ctrl != null and not _excluded_controls.has(ctrl):
		_excluded_controls.append(ctrl)


func unregister_excluded_control(ctrl: Control) -> void:
	if ctrl != null:
		_excluded_controls.erase(ctrl)


func _input(event: InputEvent) -> void:
	var st: int = GameManager.current_state
	var allowed: bool = (st == GameManager.GameState.PLAYING or st == GameManager.GameState.RIDING)
	if not allowed or not is_visible_in_tree():
		_reset_drag_state()
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			if get_global_rect().has_point(touch.position) and not _hits_excluded_control(touch.position):
				_touch_index = touch.index
		elif not touch.pressed and touch.index == _touch_index:
			_touch_index = -1

	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		if drag.index == _touch_index:
			InputManager.add_look_delta(_ControlMath.clamp_look_delta(drag.relative, max_drag_step_px))

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_dragging = mb.pressed

	elif event is InputEventMouseMotion and _mouse_dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		InputManager.add_look_delta(_ControlMath.clamp_look_delta(mm.relative, max_drag_step_px))


func _hits_excluded_control(global_pos: Vector2) -> bool:
	var i: int = _excluded_controls.size() - 1
	while i >= 0:
		var ctrl: Control = _excluded_controls[i]
		if not is_instance_valid(ctrl):
			_excluded_controls.remove_at(i)
			i -= 1
			continue
		if ctrl.is_visible_in_tree() and ctrl.get_global_rect().has_point(global_pos):
			return true
		i -= 1
	return false
