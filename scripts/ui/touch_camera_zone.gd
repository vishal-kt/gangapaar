# TouchCameraZone — Right-side multi-touch drag surface for camera rotation.
# Ignores touches starting inside excluded action buttons and ignores left-side joystick fingers.
# Also supports right-mouse-button drag for desktop testing in the Godot editor.
class_name TouchCameraZone
extends Control

@export var excluded_control_paths: Array[NodePath] = []

var _excluded_controls: Array[Control] = []
var _touch_index: int = -1
var _mouse_dragging: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path: NodePath in excluded_control_paths:
		var node: Control = get_node_or_null(path) as Control
		if node != null:
			_excluded_controls.append(node)


func _input(event: InputEvent) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		_touch_index = -1
		_mouse_dragging = false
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
			InputManager.add_look_delta(drag.relative)

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_dragging = mb.pressed

	elif event is InputEventMouseMotion and _mouse_dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		InputManager.add_look_delta(mm.relative)


func _hits_excluded_control(global_pos: Vector2) -> bool:
	for ctrl: Control in _excluded_controls:
		if ctrl.is_visible_in_tree() and ctrl.get_global_rect().has_point(global_pos):
			return true
	return false
