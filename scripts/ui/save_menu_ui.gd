# SaveMenuUI — Mobile-friendly Main Menu, Pause Menu, Save/Load Slot Picker, and Settings overlay.
# Runs with PROCESS_MODE_ALWAYS so buttons stay responsive while GameManager pauses gameplay.
# Delegates persistence strictly to SaveCoordinator / SaveManager / SettingsManager.
class_name SaveMenuUI
extends Control

enum ViewMode {
	HIDDEN,
	MAIN_MENU,
	PAUSE_MENU,
	SLOTS_SAVE,
	SLOTS_LOAD,
	SETTINGS,
	LOADING,
}

@export var save_coordinator_path: NodePath
@export var safe_margin_path: NodePath
@export var title_label_path: NodePath
@export var status_label_path: NodePath
@export var content_container_path: NodePath

const _SettingsBuilder := preload("res://scripts/ui/settings_panel_builder.gd")

var _coordinator: SaveCoordinator = null
var _safe_margin: MarginContainer = null
var _title_label: Label = null
var _status_label: Label = null
var _content_container: VBoxContainer = null
var _view: ViewMode = ViewMode.HIDDEN
var _return_view: ViewMode = ViewMode.MAIN_MENU
var _status_text: String = ""
var _settings_tab: String = "graphics"
var _pending_delete_slot: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_coordinator = get_node_or_null(save_coordinator_path) as SaveCoordinator
	_safe_margin = get_node_or_null(safe_margin_path) as MarginContainer
	_title_label = get_node_or_null(title_label_path) as Label
	_status_label = get_node_or_null(status_label_path) as Label
	_content_container = get_node_or_null(content_container_path) as VBoxContainer

	EventBus.game_state_changed.connect(_on_game_state_changed)
	EventBus.pause_menu_requested.connect(_on_pause_menu_requested)
	EventBus.save_completed.connect(_on_save_completed)
	EventBus.save_failed.connect(_on_save_failed)
	EventBus.save_recovered.connect(_on_save_recovered)
	if get_viewport() != null:
		get_viewport().size_changed.connect(_apply_safe_area)

	_apply_safe_area()
	_sync_from_game_state(GameManager.current_state)


func _exit_tree() -> void:
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)
	if EventBus.pause_menu_requested.is_connected(_on_pause_menu_requested):
		EventBus.pause_menu_requested.disconnect(_on_pause_menu_requested)
	if EventBus.save_completed.is_connected(_on_save_completed):
		EventBus.save_completed.disconnect(_on_save_completed)
	if EventBus.save_failed.is_connected(_on_save_failed):
		EventBus.save_failed.disconnect(_on_save_failed)
	if EventBus.save_recovered.is_connected(_on_save_recovered):
		EventBus.save_recovered.disconnect(_on_save_recovered)
	if get_viewport() != null and get_viewport().size_changed.is_connected(_apply_safe_area):
		get_viewport().size_changed.disconnect(_apply_safe_area)


func _on_game_state_changed(new_state: int, _prev_state: int) -> void:
	_sync_from_game_state(new_state)


func _sync_from_game_state(state: int) -> void:
	match state:
		GameManager.GameState.MAIN_MENU:
			_show_view(ViewMode.MAIN_MENU)
		GameManager.GameState.PAUSED:
			_show_view(ViewMode.PAUSE_MENU)
		GameManager.GameState.LOADING:
			_status_text = "Loading..."
			_show_view(ViewMode.LOADING)
		_:
			_show_view(ViewMode.HIDDEN)


func _on_pause_menu_requested() -> void:
	var st: int = GameManager.current_state
	if st == GameManager.GameState.PLAYING or st == GameManager.GameState.RIDING:
		_status_text = ""
		GameManager.set_state(GameManager.GameState.PAUSED)
	elif st == GameManager.GameState.PAUSED:
		if _view == ViewMode.SLOTS_SAVE or _view == ViewMode.SLOTS_LOAD or _view == ViewMode.SETTINGS:
			_show_view(_return_view)
		else:
			GameManager.resume_from_pause()
	elif st == GameManager.GameState.MAIN_MENU:
		if _view == ViewMode.SLOTS_LOAD or _view == ViewMode.SETTINGS:
			_show_view(ViewMode.MAIN_MENU)


func _on_save_completed(_slot: int, is_autosave: bool) -> void:
	if not is_autosave:
		_set_status("Game saved.")
		if _view == ViewMode.SLOTS_SAVE:
			_rebuild_current_view()


func _on_save_failed(_slot: int, _error_code: String, message: String) -> void:
	_set_status("Save failed: %s" % message)


func _on_save_recovered(slot: int, _message: String) -> void:
	_set_status("Save recovered from backup (Slot %d)." % slot)


func _set_status(msg: String) -> void:
	_status_text = msg
	if _status_label != null:
		_status_label.text = msg
		_status_label.visible = not msg.is_empty()


func _show_view(mode: ViewMode) -> void:
	_view = mode
	if mode != ViewMode.SLOTS_SAVE and mode != ViewMode.SLOTS_LOAD:
		_pending_delete_slot = -1
	visible = (mode != ViewMode.HIDDEN)
	if not visible:
		return
	_rebuild_current_view()


func _rebuild_current_view() -> void:
	if _content_container == null:
		return
	for child: Node in _content_container.get_children():
		child.queue_free()

	_set_status(_status_text)

	match _view:
		ViewMode.MAIN_MENU:
			_set_title("Shuklaganj Streets")
			var best_slot: int = SaveManager.get_most_recent_valid_slot()
			_add_button("New Game", func() -> void:
				_set_status("Loading...")
				if _coordinator != null:
					var target_slot: int = SaveManager.active_slot if SaveManager.active_slot >= 1 else 1
					_coordinator.start_new_game(target_slot)
			)
			var cont_btn: Button = _add_button(
				"Continue (Slot %d)" % best_slot if best_slot != -1 else "Continue (No Save)",
				func() -> void:
					if _coordinator == null:
						return
					_set_status("Loading...")
					var res: Dictionary = _coordinator.continue_game()
					if not bool(res["ok"]):
						_set_status(str(res.get("message", "No save found.")))
			)
			cont_btn.disabled = (best_slot == -1)
			_add_button("Load Game", func() -> void:
				_return_view = ViewMode.MAIN_MENU
				_show_view(ViewMode.SLOTS_LOAD)
			)
			_add_button("Settings", func() -> void:
				_return_view = ViewMode.MAIN_MENU
				_show_view(ViewMode.SETTINGS)
			)

		ViewMode.PAUSE_MENU:
			_set_title("Paused")
			_add_button("Resume", func() -> void:
				GameManager.resume_from_pause()
			)
			_add_button("Save Game", func() -> void:
				_return_view = ViewMode.PAUSE_MENU
				_show_view(ViewMode.SLOTS_SAVE)
			)
			_add_button("Load Game", func() -> void:
				_return_view = ViewMode.PAUSE_MENU
				_show_view(ViewMode.SLOTS_LOAD)
			)
			_add_button("Settings", func() -> void:
				_return_view = ViewMode.PAUSE_MENU
				_show_view(ViewMode.SETTINGS)
			)
			_add_button("Main Menu", func() -> void:
				_status_text = ""
				GameManager.set_state(GameManager.GameState.MAIN_MENU)
			)

		ViewMode.SLOTS_SAVE:
			_set_title("Save Game")
			_build_slot_rows(true)
			_add_button("Back", func() -> void: _show_view(_return_view))

		ViewMode.SLOTS_LOAD:
			_set_title("Load Game")
			_build_slot_rows(false)
			_add_button("Back", func() -> void: _show_view(_return_view))

		ViewMode.SETTINGS:
			_set_title("Settings (Global)")
			_SettingsBuilder.build_into(
				_content_container,
				_settings_tab,
				func(tab_id: String) -> void:
					_settings_tab = tab_id
					_rebuild_current_view(),
				func() -> void: _rebuild_current_view(),
				func(msg: String) -> void: _set_status(msg)
			)
			_add_button("Back", func() -> void: _show_view(_return_view))

		ViewMode.LOADING:
			_set_title("Loading World...")
			var info: Label = Label.new()
			info.text = "Restoring world state and nearby chunk..."
			info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_content_container.add_child(info)


func _build_slot_rows(is_save_mode: bool) -> void:
	for summary: Dictionary in SaveManager.get_all_slot_summaries():
		var slot: int = int(summary["slot"])
		var exists: bool = bool(summary["exists"])
		var valid: bool = bool(summary["valid"])
		var err_code: String = str(summary["error_code"])

		var card: PanelContainer = PanelContainer.new()
		var v: VBoxContainer = VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)

		var header: Label = Label.new()
		header.add_theme_font_size_override("font_size", 16)
		var detail: Label = Label.new()
		detail.add_theme_font_size_override("font_size", 13)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

		if valid:
			var rec_tag: String = " [BACKUP]" if bool(summary["recovered_from_backup"]) else ""
			header.text = "Slot %d — %s%s" % [slot, str(summary["location_label"]), rec_tag]
			detail.text = "Saved: %s  |  Playtime: %s  |  v%d" % [
				_format_unix(int(summary["last_saved_at"])),
				_format_playtime(int(summary["play_time_seconds"])),
				int(summary["save_version"]),
			]
		elif exists:
			header.text = "Slot %d — Unavailable (%s)" % [slot, err_code]
			detail.text = "Cannot load this slot safely." if err_code == "unsupported_future_version" else "Corrupted save file."
		else:
			header.text = "Slot %d — Empty" % slot
			detail.text = "No saved progress."

		v.add_child(header)
		v.add_child(detail)

		var btn_row: HBoxContainer = HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 10)
		if is_save_mode:
			var save_btn: Button = _make_action_button("Save Here", func() -> void:
				if _coordinator == null:
					return
				_set_status("Saving...")
				var res: Dictionary = _coordinator.save_game(slot, false)
				if not bool(res["ok"]):
					_set_status("Save failed: %s" % str(res.get("message", "Unknown error")))
			)
			save_btn.disabled = (err_code == "unsupported_future_version")
			btn_row.add_child(save_btn)
		else:
			var load_btn: Button = _make_action_button("Load", func() -> void:
				if _coordinator == null:
					return
				_set_status("Loading...")
				var res: Dictionary = _coordinator.load_game(slot)
				if not bool(res["ok"]):
					_set_status(str(res.get("message", "Load failed.")))
			)
			load_btn.disabled = not valid
			btn_row.add_child(load_btn)

		if exists:
			if _pending_delete_slot == slot:
				var confirm_btn: Button = _make_action_button("Confirm Delete", func() -> void:
					SaveManager.delete_slot(slot)
					_pending_delete_slot = -1
					_set_status("Slot %d deleted." % slot)
					_rebuild_current_view()
				)
				btn_row.add_child(confirm_btn)
				btn_row.add_child(_make_action_button("Cancel", func() -> void:
					_pending_delete_slot = -1
					_rebuild_current_view()
				))
			else:
				var del_btn: Button = _make_action_button("Delete", func() -> void:
					_pending_delete_slot = slot
					_set_status("Tap Confirm Delete to remove Slot %d." % slot)
					_rebuild_current_view()
				)
				del_btn.disabled = (err_code == "unsupported_future_version")
				btn_row.add_child(del_btn)

		v.add_child(btn_row)
		card.add_child(v)
		_content_container.add_child(card)


func _set_title(text: String) -> void:
	if _title_label != null:
		_title_label.text = text


func _add_button(label_text: String, callback: Callable) -> Button:
	var btn: Button = _make_action_button(label_text, callback)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_container.add_child(btn)
	return btn


func _make_action_button(label_text: String, callback: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(96, 48)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 16)
	btn.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_tap")
		callback.call()
	)
	return btn


func _format_playtime(total_sec: int) -> String:
	var s: int = maxi(0, total_sec)
	var hours: int = int(s / 3600)
	var mins: int = int((s % 3600) / 60)
	var secs: int = s % 60
	if hours > 0:
		return "%dh %02dm" % [hours, mins]
	return "%dm %02ds" % [mins, secs]


func _format_unix(unix_ts: int) -> String:
	if unix_ts <= 0:
		return "Unknown"
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	return "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]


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
	_safe_margin.add_theme_constant_override("margin_left", maxi(20, int(float(safe_rect.position.x) * scale_x)))
	_safe_margin.add_theme_constant_override("margin_top", maxi(16, int(float(safe_rect.position.y) * scale_y)))
	_safe_margin.add_theme_constant_override("margin_right", maxi(20, int(float(maxi(0, win_size.x - safe_rect.end.x)) * scale_x)))
	_safe_margin.add_theme_constant_override("margin_bottom", maxi(16, int(float(maxi(0, win_size.y - safe_rect.end.y)) * scale_y)))
