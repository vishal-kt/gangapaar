# VehicleAudioController — Lightweight engine loop and cues routed via the existing AudioManager SFX bus.
# Suspends cleanly during pause, menus, loading, and Android focus-out/background transitions.
class_name VehicleAudioController
extends Node

var _engine_player: AudioStreamPlayer = null
var _engine_active: bool = false
var _app_suspended: bool = false
var _current_pitch: float = 0.85


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "MotorcycleEngineLoop"
	_engine_player.bus = AudioManager.BUS_SFX
	_engine_player.stream = AudioManager.get_stream("engine_idle")
	_engine_player.volume_db = -8.0
	add_child(_engine_player)
	EventBus.game_state_changed.connect(_on_game_state_changed)


func _exit_tree() -> void:
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)
	_stop_engine_stream()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_app_suspended = true
		_sync_stream_state()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_app_suspended = false
		_sync_stream_state()


func on_mount() -> void:
	_engine_active = true
	_current_pitch = 0.85
	AudioManager.play_sfx("vehicle_mount", 0.03)
	_sync_stream_state()


func on_dismount() -> void:
	_engine_active = false
	_sync_stream_state()
	AudioManager.play_sfx("vehicle_dismount", 0.03)


func play_brake_cue() -> void:
	AudioManager.play_sfx("vehicle_brake", 0.06)


func update_engine_pitch(pitch_scale: float) -> void:
	_current_pitch = clampf(pitch_scale, 0.75, 1.95)
	if _engine_player != null and _engine_player.playing:
		_engine_player.pitch_scale = _current_pitch


func _on_game_state_changed(_new_state: int, _prev_state: int) -> void:
	_sync_stream_state()


func _sync_stream_state() -> void:
	if _engine_player == null:
		return
	var should_play: bool = (
		_engine_active
		and not _app_suspended
		and GameManager.current_state == GameManager.GameState.RIDING
	)
	if should_play:
		if _engine_player.stream == null:
			_engine_player.stream = AudioManager.get_stream("engine_idle")
		if _engine_player.stream != null:
			_engine_player.pitch_scale = _current_pitch
			if _engine_player.stream_paused:
				_engine_player.stream_paused = false
			elif not _engine_player.playing:
				_engine_player.play()
	else:
		if _engine_player.playing:
			_engine_player.stream_paused = true


func _stop_engine_stream() -> void:
	if _engine_player != null and is_instance_valid(_engine_player):
		_engine_player.stream_paused = false
		_engine_player.stop()
