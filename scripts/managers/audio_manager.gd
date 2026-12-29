# AudioManager — Pooled offline audio autoload with SFX, Ambient, and UI buses.
# Handles Android pause/focus muting cleanly and keeps RAM minimal via procedural WAVs.
# Dependencies: EventBus, SettingsManager, ProceduralSfx, MobileControlMath.
extends Node

const _ProceduralSfx := preload("res://scripts/audio/procedural_sfx.gd")
const _ControlMath := preload("res://scripts/utils/mobile_control_math.gd")

const SFX_POOL_SIZE: int = 6
const BUS_MASTER: StringName = &"Master"
const BUS_SFX: StringName = &"SFX"
const BUS_AMBIENT: StringName = &"Ambient"
const BUS_UI: StringName = &"UI"

var _bank: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _ui_player: AudioStreamPlayer = null
var _ambient_player: AudioStreamPlayer = null
var _pool_cursor: int = 0
var _app_suspended: bool = false
var _audio_ready: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	_ensure_buses()
	_bank = _ProceduralSfx.build_bank()
	_setup_players()
	apply_volume_settings()
	_connect_events()
	_start_ambient()
	_audio_ready = true


func _exit_tree() -> void:
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)
	if EventBus.interact_requested.is_connected(_on_interact_requested):
		EventBus.interact_requested.disconnect(_on_interact_requested)
	if EventBus.dialogue_started.is_connected(_on_dialogue_started):
		EventBus.dialogue_started.disconnect(_on_dialogue_started)
	if EventBus.shop_opened.is_connected(_on_shop_opened):
		EventBus.shop_opened.disconnect(_on_shop_opened)
	if EventBus.save_completed.is_connected(_on_save_completed):
		EventBus.save_completed.disconnect(_on_save_completed)
	if EventBus.save_failed.is_connected(_on_save_failed):
		EventBus.save_failed.disconnect(_on_save_failed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_app_suspended = true
		apply_volume_settings()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_app_suspended = false
		apply_volume_settings()


func _ensure_buses() -> void:
	for bus_name: StringName in [BUS_SFX, BUS_AMBIENT, BUS_UI]:
		var idx: int = AudioServer.get_bus_index(bus_name)
		if idx == -1:
			AudioServer.add_bus()
			var new_idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(new_idx, bus_name)
			AudioServer.set_bus_send(new_idx, BUS_MASTER)


func _setup_players() -> void:
	for i: int in range(SFX_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		p.bus = BUS_SFX
		add_child(p)
		_sfx_pool.append(p)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.name = "UiPlayer"
	_ui_player.bus = BUS_UI
	add_child(_ui_player)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "AmbientPlayer"
	_ambient_player.bus = BUS_AMBIENT
	add_child(_ambient_player)


func _connect_events() -> void:
	EventBus.settings_changed.connect(_on_settings_changed)
	EventBus.interact_requested.connect(_on_interact_requested)
	EventBus.dialogue_started.connect(_on_dialogue_started)
	EventBus.shop_opened.connect(_on_shop_opened)
	EventBus.save_completed.connect(_on_save_completed)
	EventBus.save_failed.connect(_on_save_failed)


func _start_ambient() -> void:
	if _ambient_player == null or not _bank.has("ambient_town"):
		return
	_ambient_player.stream = _bank["ambient_town"] as AudioStream
	_ambient_player.play()


func apply_volume_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var master_muted: bool = SettingsManager.audio_muted or _app_suspended
	_set_bus_volume(BUS_MASTER, SettingsManager.master_volume, master_muted)
	_set_bus_volume(BUS_SFX, SettingsManager.sfx_volume, master_muted)
	_set_bus_volume(BUS_AMBIENT, SettingsManager.ambient_volume, master_muted)
	_set_bus_volume(BUS_UI, SettingsManager.ui_volume, master_muted)


func _set_bus_volume(bus_name: StringName, linear: float, force_mute: bool) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var db: float = _ControlMath.linear_to_db_safe(linear, force_mute)
	AudioServer.set_bus_volume_db(idx, db)
	AudioServer.set_bus_mute(idx, force_mute or linear <= 0.001)


func play_sfx(sound_id: String, pitch_jitter: float = 0.0) -> void:
	if not _audio_ready or _sfx_pool.is_empty() or not _bank.has(sound_id):
		return
	var player: AudioStreamPlayer = _sfx_pool[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _sfx_pool.size()
	player.stream = _bank[sound_id] as AudioStream
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 1.0
	player.play()


func play_ui(sound_id: String = "ui_tap") -> void:
	if not _audio_ready or _ui_player == null or not _bank.has(sound_id):
		return
	_ui_player.stream = _bank[sound_id] as AudioStream
	_ui_player.pitch_scale = 1.0
	_ui_player.play()


func get_stream(sound_id: String) -> AudioStream:
	if not _bank.has(sound_id):
		return null
	return _bank[sound_id] as AudioStream


func _on_settings_changed(setting_key: StringName) -> void:
	if (
		setting_key == &"master_volume"
		or setting_key == &"sfx_volume"
		or setting_key == &"ambient_volume"
		or setting_key == &"ui_volume"
		or setting_key == &"audio_muted"
	):
		apply_volume_settings()


func _on_interact_requested() -> void:
	play_sfx("interact", 0.04)


func _on_dialogue_started(_npc_id: String, _speaker_name: String, _speaker_role: String) -> void:
	play_ui("ui_confirm")


func _on_shop_opened(_shop_id: String, _shop_name: String) -> void:
	play_ui("ui_confirm")


func _on_save_completed(_slot: int, is_autosave: bool) -> void:
	if not is_autosave:
		play_ui("save_done")


func _on_save_failed(_slot: int, _error_code: String, _message: String) -> void:
	play_ui("ui_error")
