# SaveAutosaveScheduler — Pure dirty-state, debounce, interval, and overlap guard controller.
# Zero autoload dependencies so headless tests can exercise exact production behavior.
class_name SaveAutosaveScheduler
extends RefCounted

const AUTOSAVE_INTERVAL_SECONDS: float = 240.0 # 4 minutes (Android flash-friendly)
const AUTOSAVE_DEBOUNCE_SECONDS: float = 3.0

var is_dirty: bool = false
var is_saving: bool = false
var is_loading: bool = false
var session_active: bool = false

var _autosave_timer: float = 0.0
var _debounce_timer: float = 0.0
var _debounced_pending: bool = false


func begin_session() -> void:
	session_active = true
	is_dirty = true
	is_saving = false
	is_loading = false
	_reset_timers()


func end_session() -> void:
	session_active = false
	is_dirty = false
	_reset_timers()


func mark_dirty(request_debounced_autosave: bool = false) -> void:
	is_dirty = true
	if request_debounced_autosave:
		_debounced_pending = true
		_debounce_timer = AUTOSAVE_DEBOUNCE_SECONDS


func can_begin_save() -> bool:
	return not is_saving and not is_loading


func can_begin_load() -> bool:
	return not is_saving and not is_loading


func mark_save_started() -> bool:
	if not can_begin_save():
		return false
	is_saving = true
	return true


func mark_save_finished(success: bool) -> void:
	is_saving = false
	if success:
		is_dirty = false
		_reset_timers()
	# On failure, intentionally retain is_dirty = true so a later safe save retries.


func mark_load_started() -> bool:
	if not can_begin_load():
		return false
	is_loading = true
	return true


func mark_load_finished(success: bool) -> void:
	is_loading = false
	if success:
		is_dirty = false
		session_active = true
		_reset_timers()


func poll_autosave(delta: float, is_safe_state: bool) -> bool:
	if not session_active or not is_dirty or is_saving or is_loading or not is_safe_state:
		return false

	var dt: float = maxf(delta, 0.0)
	_autosave_timer += dt
	if _debounced_pending:
		_debounce_timer -= dt
		if _debounce_timer <= 0.0:
			_reset_timers()
			return true

	if _autosave_timer >= AUTOSAVE_INTERVAL_SECONDS:
		_reset_timers()
		return true

	return false


func is_debounced_pending() -> bool:
	return _debounced_pending


func get_debounce_remaining() -> float:
	return _debounce_timer


func _reset_timers() -> void:
	_autosave_timer = 0.0
	_debounce_timer = 0.0
	_debounced_pending = false
