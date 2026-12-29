# SaveStorage — Offline user:// slot file manager with safe tmp->verify->bak->main writes & recovery.
# Strictly refuses res:// paths. Pure RefCounted utility with zero autoload deps for headless testing.
class_name SaveStorage
extends RefCounted

const _SaveSchema := preload("res://scripts/save/save_schema.gd")

const DEFAULT_BASE_DIR: String = "user://saves"
const MAX_SLOTS: int = 3

var base_dir: String = DEFAULT_BASE_DIR


func _init(storage_dir: String = DEFAULT_BASE_DIR) -> void:
	set_base_dir(storage_dir)


func set_base_dir(storage_dir: String) -> void:
	var cleaned: String = storage_dir.strip_edges().rstrip("/")
	if cleaned.is_empty() or cleaned.begins_with("res://"):
		push_error("SaveStorage: refusing invalid or read-only storage path '%s'" % storage_dir)
		base_dir = DEFAULT_BASE_DIR
		return
	base_dir = cleaned


func is_valid_slot(slot: int) -> bool:
	return slot >= 1 and slot <= MAX_SLOTS


func get_slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [base_dir, slot]


func get_tmp_path(slot: int) -> String:
	return "%s/slot_%d.tmp" % [base_dir, slot]


func get_bak_path(slot: int) -> String:
	return "%s/slot_%d.bak" % [base_dir, slot]


func get_corrupt_path(slot: int) -> String:
	return "%s/slot_%d.corrupt" % [base_dir, slot]


func ensure_dir() -> Error:
	if base_dir.begins_with("res://"):
		return ERR_FILE_NO_PERMISSION
	var abs_path: String = ProjectSettings.globalize_path(base_dir)
	if DirAccess.dir_exists_absolute(abs_path):
		return OK
	return DirAccess.make_dir_recursive_absolute(abs_path)


func write_slot_atomic(slot: int, payload: Dictionary) -> Dictionary:
	if not is_valid_slot(slot):
		return _fail("invalid_slot", "Slot %d out of range 1..%d." % [slot, MAX_SLOTS])
	if base_dir.begins_with("res://"):
		return _fail("forbidden_path", "Saving into res:// is prohibited.")
	if not _SaveSchema.is_json_safe(payload):
		return _fail("non_serializable", "Save payload contains non-JSON-safe values.")

	var check: Dictionary = _SaveSchema.validate(payload)
	if not bool(check["ok"]):
		return _fail(str(check["error_code"]), str(check["message"]))

	var dir_err: Error = ensure_dir()
	if dir_err != OK:
		return _fail("dir_create_failed", "Could not create save directory (err %d)." % dir_err)

	var main_path: String = get_slot_path(slot)
	var tmp_path: String = get_tmp_path(slot)
	var bak_path: String = get_bak_path(slot)
	var json_text: String = JSON.stringify(payload, "\t")

	# Step 1: Write candidate save to .tmp and flush.
	var tmp_err: Error = _write_text_file(tmp_path, json_text)
	if tmp_err != OK:
		return _fail("tmp_write_failed", "Failed writing temporary save file (err %d)." % tmp_err)

	# Step 2: Re-read and verify .tmp before touching existing valid saves.
	var tmp_verify: Dictionary = _read_and_validate_file(tmp_path, false)
	if not bool(tmp_verify["ok"]):
		_remove_file_if_exists(tmp_path)
		return _fail("tmp_verify_failed", "Temporary save failed verification: %s" % str(tmp_verify["message"]))

	# Step 3: Preserve existing valid main save into .bak before replacing.
	var main_was_valid: bool = false
	if FileAccess.file_exists(main_path):
		var main_check: Dictionary = _read_and_validate_file(main_path, true)
		if bool(main_check["ok"]):
			main_was_valid = true
			var existing_text: String = _read_text_file(main_path)
			var bak_err: Error = _write_text_file(bak_path, existing_text)
			if bak_err != OK:
				_remove_file_if_exists(tmp_path)
				return _fail("backup_write_failed", "Failed updating backup file (err %d)." % bak_err)
			var bak_verify: Dictionary = _read_and_validate_file(bak_path, true)
			if not bool(bak_verify["ok"]):
				_remove_file_if_exists(tmp_path)
				return _fail("backup_verify_failed", "Backup verification failed; aborting replace.")
		elif str(main_check["error_code"]) == "unsupported_future_version":
			_remove_file_if_exists(tmp_path)
			return _fail("unsupported_future_version", "Refusing to overwrite a newer save version.")

	# Step 4: Replace main save using copy-and-verify (safer across Android filesystems than raw rename).
	var replace_err: Error = _write_text_file(main_path, json_text)
	if replace_err != OK:
		_remove_file_if_exists(tmp_path)
		if main_was_valid and FileAccess.file_exists(bak_path):
			_copy_file(bak_path, main_path)
		return _fail("main_write_failed", "Failed writing main save file (err %d)." % replace_err)

	# Step 5: Verify final main file. Restore .bak if final check fails.
	var final_verify: Dictionary = _read_and_validate_file(main_path, false)
	if not bool(final_verify["ok"]):
		_remove_file_if_exists(tmp_path)
		if main_was_valid and FileAccess.file_exists(bak_path):
			_copy_file(bak_path, main_path)
		return _fail("main_verify_failed", "Final save failed verification; backup preserved.")

	_remove_file_if_exists(tmp_path)
	return {
		"ok": true,
		"error_code": "",
		"message": "Game saved.",
		"path": main_path,
		"bytes": json_text.to_utf8_buffer().size(),
	}


func load_slot_with_recovery(slot: int, preserve_corrupt: bool = true) -> Dictionary:
	if not is_valid_slot(slot):
		return _fail("invalid_slot", "Slot %d out of range 1..%d." % [slot, MAX_SLOTS])

	var main_path: String = get_slot_path(slot)
	var bak_path: String = get_bak_path(slot)
	var main_exists: bool = FileAccess.file_exists(main_path)
	var bak_exists: bool = FileAccess.file_exists(bak_path)

	if not main_exists and not bak_exists:
		return _fail("missing_save", "No save found in slot %d." % slot)

	var main_err_code: String = ""
	var main_err_msg: String = ""
	if main_exists:
		var main_res: Dictionary = _read_and_validate_file(main_path, true)
		if bool(main_res["ok"]):
			return {
				"ok": true,
				"error_code": "",
				"message": "Save loaded.",
				"data": main_res["data"],
				"recovered_from_backup": false,
				"migrated_from": int(main_res["migrated_from"]),
				"warning": str(main_res.get("message", "")),
			}
		main_err_code = str(main_res["error_code"])
		main_err_msg = str(main_res["message"])
		# Never overwrite or silently downgrade a newer future save version!
		if main_err_code == "unsupported_future_version":
			return _fail("unsupported_future_version", main_err_msg)
		# Preserve invalid main file once for diagnostics before recovering.
		if preserve_corrupt:
			_preserve_corrupt_file(slot, main_path)

	if bak_exists:
		var bak_res: Dictionary = _read_and_validate_file(bak_path, true)
		if bool(bak_res["ok"]):
			return {
				"ok": true,
				"error_code": "",
				"message": "Save recovered from backup.",
				"data": bak_res["data"],
				"recovered_from_backup": true,
				"migrated_from": int(bak_res["migrated_from"]),
				"warning": "Main save failed (%s: %s); restored backup." % [main_err_code, main_err_msg],
			}
		if str(bak_res["error_code"]) == "unsupported_future_version":
			return _fail("unsupported_future_version", str(bak_res["message"]))
		return _fail(
			"all_copies_corrupt",
			"Main (%s) and backup (%s) saves are invalid." % [main_err_code, str(bak_res["error_code"])]
		)

	return _fail(
		main_err_code if not main_err_code.is_empty() else "corrupt_save",
		main_err_msg if not main_err_msg.is_empty() else "Save file is corrupted and no backup exists."
	)


func get_slot_summary(slot: int) -> Dictionary:
	var summary: Dictionary = {
		"slot": slot,
		"exists": false,
		"valid": false,
		"error_code": "missing_save",
		"last_saved_at": 0,
		"play_time_seconds": 0,
		"save_version": 0,
		"location_label": "",
		"recovered_from_backup": false,
	}
	if not is_valid_slot(slot):
		summary["error_code"] = "invalid_slot"
		return summary

	var main_exists: bool = FileAccess.file_exists(get_slot_path(slot))
	var bak_exists: bool = FileAccess.file_exists(get_bak_path(slot))
	summary["exists"] = main_exists or bak_exists
	if not bool(summary["exists"]):
		return summary

	var loaded: Dictionary = load_slot_with_recovery(slot, false)
	if not bool(loaded["ok"]):
		summary["error_code"] = str(loaded["error_code"])
		return summary

	var data: Dictionary = loaded["data"] as Dictionary
	var meta_raw: Variant = data.get("metadata", {})
	var meta: Dictionary = meta_raw as Dictionary if meta_raw is Dictionary else {}
	summary["valid"] = true
	summary["error_code"] = ""
	summary["last_saved_at"] = int(meta.get("last_saved_at", 0))
	summary["play_time_seconds"] = int(meta.get("play_time_seconds", 0))
	summary["save_version"] = int(meta.get("save_version", _SaveSchema.SAVE_VERSION))
	summary["location_label"] = str(meta.get("location_label", "Shuklaganj"))
	summary["recovered_from_backup"] = bool(loaded["recovered_from_backup"])
	return summary


func delete_slot(slot: int) -> bool:
	if not is_valid_slot(slot):
		return false
	var ok: bool = true
	for path: String in [get_slot_path(slot), get_tmp_path(slot), get_bak_path(slot), get_corrupt_path(slot)]:
		if FileAccess.file_exists(path):
			if _remove_file_if_exists(path) != OK:
				ok = false
	return ok


func _read_and_validate_file(path: String, allow_migration: bool) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("missing_save", "File missing: %s" % path)
	var text: String = _read_text_file(path)
	if text.strip_edges().is_empty():
		return _fail("empty_save", "Save file is empty: %s" % path)

	var parser: JSON = JSON.new()
	var err: Error = parser.parse(text)
	if err != OK:
		return _fail("invalid_json", "JSON parse error at line %d: %s" % [parser.get_error_line(), parser.get_error_message()])

	if allow_migration:
		return _SaveSchema.migrate(parser.data)

	var check: Dictionary = _SaveSchema.validate(parser.data)
	if not bool(check["ok"]):
		return {
			"ok": false,
			"error_code": str(check["error_code"]),
			"message": str(check["message"]),
			"data": {},
			"migrated_from": -1,
		}
	return {
		"ok": true,
		"error_code": "",
		"message": "",
		"data": parser.data as Dictionary,
		"migrated_from": _SaveSchema.SAVE_VERSION,
	}


func _write_text_file(path: String, content: String) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(content)
	file.flush()
	var err: Error = file.get_error()
	file.close()
	return err


func _read_text_file(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


func _copy_file(src_path: String, dst_path: String) -> Error:
	var text: String = _read_text_file(src_path)
	if text.is_empty():
		return ERR_FILE_CANT_READ
	return _write_text_file(dst_path, text)


func _preserve_corrupt_file(slot: int, src_path: String) -> void:
	var corrupt_path: String = get_corrupt_path(slot)
	var text: String = _read_text_file(src_path)
	if not text.is_empty():
		_write_text_file(corrupt_path, text)


func _remove_file_if_exists(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return OK
	var abs_path: String = ProjectSettings.globalize_path(path)
	return DirAccess.remove_absolute(abs_path)


func _fail(code: String, msg: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": code,
		"message": msg,
		"data": {},
		"recovered_from_backup": false,
		"migrated_from": -1,
	}
