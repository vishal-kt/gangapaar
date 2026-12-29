# SaveManager — Autoload orchestrating offline save slots, dirty tracking, debounce, and autosave timer.
# Keeps NO direct references to scene nodes, UI, GameManager, or SettingsManager (strictly acyclic).
# Dependencies: EventBus, SaveSchema, SaveStorage.
extends Node

const _SaveSchema := preload("res://scripts/save/save_schema.gd")
const _SaveStorage := preload("res://scripts/save/save_storage.gd")
const _SaveScheduler := preload("res://scripts/save/save_autosave_scheduler.gd")

const MAX_SLOTS: int = _SaveStorage.MAX_SLOTS
const AUTOSAVE_INTERVAL_SECONDS: float = _SaveScheduler.AUTOSAVE_INTERVAL_SECONDS
const AUTOSAVE_DEBOUNCE_SECONDS: float = _SaveScheduler.AUTOSAVE_DEBOUNCE_SECONDS

var active_slot: int = 1
var is_dirty: bool:
	get:
		return _scheduler.is_dirty
	set(value):
		_scheduler.is_dirty = value
var is_saving: bool:
	get:
		return _scheduler.is_saving
	set(value):
		_scheduler.is_saving = value
var is_loading: bool:
	get:
		return _scheduler.is_loading
	set(value):
		_scheduler.is_loading = value
var session_active: bool:
	get:
		return _scheduler.session_active
	set(value):
		_scheduler.session_active = value

var play_time_seconds: float = 0.0
var created_at_unix: int = 0
var last_saved_at_unix: int = 0
var last_status_message: String = ""
var last_error_code: String = ""
var last_recovered_from_backup: bool = false

var _storage: _SaveStorage = null
var _scheduler: _SaveScheduler = _SaveScheduler.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_storage = _SaveStorage.new(_SaveStorage.DEFAULT_BASE_DIR)


func get_storage() -> _SaveStorage:
	if _storage == null:
		_storage = _SaveStorage.new(_SaveStorage.DEFAULT_BASE_DIR)
	return _storage


func set_storage_dir_for_tests(dir_path: String) -> void:
	_storage = _SaveStorage.new(dir_path)


func begin_new_game_session(slot: int = 1) -> void:
	active_slot = clampi(slot, 1, MAX_SLOTS)
	play_time_seconds = 0.0
	created_at_unix = int(Time.get_unix_time_from_system())
	last_saved_at_unix = 0
	last_recovered_from_backup = false
	last_error_code = ""
	last_status_message = ""
	_scheduler.begin_session()


func mark_dirty(_reason: String = "", request_debounced_autosave: bool = false) -> void:
	_scheduler.mark_dirty(request_debounced_autosave)


func advance_session_clock(delta: float) -> void:
	if not _scheduler.session_active or _scheduler.is_loading or delta <= 0.0:
		return
	play_time_seconds += delta


func poll_autosave(delta: float, is_safe_state: bool) -> bool:
	return _scheduler.poll_autosave(delta, is_safe_state)


func build_metadata(location_label: String = "Central Bazaar Crossroad") -> Dictionary:
	var now_unix: int = int(Time.get_unix_time_from_system())
	if created_at_unix <= 0:
		created_at_unix = now_unix
	var game_ver: String = str(ProjectSettings.get_setting("application/config/version", "0.7.5"))
	return {
		"save_version": _SaveSchema.SAVE_VERSION,
		"game_version": game_ver,
		"created_at": created_at_unix,
		"last_saved_at": now_unix,
		"play_time_seconds": int(play_time_seconds),
		"location_label": location_label,
	}


func save_snapshot(slot: int, snapshot: Dictionary, is_autosave: bool = false) -> Dictionary:
	if _scheduler.is_saving:
		return {
			"ok": false,
			"error_code": "save_in_progress",
			"message": "A save operation is already running.",
		}
	if _scheduler.is_loading:
		return {
			"ok": false,
			"error_code": "load_in_progress",
			"message": "Cannot save while loading.",
		}

	_scheduler.mark_save_started()
	var res: Dictionary = get_storage().write_slot_atomic(slot, snapshot)
	var ok: bool = bool(res["ok"])
	_scheduler.mark_save_finished(ok)

	if ok:
		active_slot = slot
		var meta_raw: Variant = snapshot.get("metadata", {})
		var meta: Dictionary = meta_raw as Dictionary if meta_raw is Dictionary else {}
		last_saved_at_unix = int(meta.get("last_saved_at", int(Time.get_unix_time_from_system())))
		last_error_code = ""
		last_status_message = "Game saved."
		EventBus.save_completed.emit(slot, is_autosave)
	else:
		last_error_code = str(res["error_code"])
		last_status_message = "Save failed."
		EventBus.save_failed.emit(slot, last_error_code, str(res["message"]))

	return res


func load_slot(slot: int) -> Dictionary:
	if _scheduler.is_saving:
		return {
			"ok": false,
			"error_code": "save_in_progress",
			"message": "Wait for saving to finish before loading.",
		}
	if _scheduler.is_loading:
		return {
			"ok": false,
			"error_code": "load_in_progress",
			"message": "Already loading a save.",
		}

	_scheduler.mark_load_started()
	var res: Dictionary = get_storage().load_slot_with_recovery(slot, true)
	var ok: bool = bool(res["ok"])
	_scheduler.mark_load_finished(ok)

	if ok:
		active_slot = slot
		var data_raw: Variant = res["data"]
		var data: Dictionary = data_raw as Dictionary if data_raw is Dictionary else {}
		var meta_raw: Variant = data.get("metadata", {})
		var meta: Dictionary = meta_raw as Dictionary if meta_raw is Dictionary else {}
		created_at_unix = int(meta.get("created_at", int(Time.get_unix_time_from_system())))
		last_saved_at_unix = int(meta.get("last_saved_at", 0))
		play_time_seconds = float(meta.get("play_time_seconds", 0))
		last_recovered_from_backup = bool(res["recovered_from_backup"])
		last_error_code = ""
		last_status_message = "Save recovered from backup." if last_recovered_from_backup else "Save loaded."
		if last_recovered_from_backup:
			EventBus.save_recovered.emit(slot, str(res["warning"]))
		EventBus.save_loaded.emit(slot, last_recovered_from_backup)
	else:
		last_error_code = str(res["error_code"])
		last_status_message = str(res["message"])

	return res


func get_slot_summary(slot: int) -> Dictionary:
	return get_storage().get_slot_summary(slot)


func get_all_slot_summaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: int in range(1, MAX_SLOTS + 1):
		out.append(get_slot_summary(slot))
	return out


func has_any_valid_save() -> bool:
	return get_most_recent_valid_slot() != -1


func get_most_recent_valid_slot() -> int:
	var best_slot: int = -1
	var best_ts: int = -1
	for slot: int in range(1, MAX_SLOTS + 1):
		var s: Dictionary = get_slot_summary(slot)
		if bool(s["valid"]):
			var ts: int = int(s["last_saved_at"])
			if best_slot == -1 or ts > best_ts:
				best_ts = ts
				best_slot = slot
	return best_slot


func delete_slot(slot: int) -> bool:
	var ok: bool = get_storage().delete_slot(slot)
	if ok and slot == active_slot:
		_scheduler.end_session()
	return ok
