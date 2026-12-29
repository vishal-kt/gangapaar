# GameManager — Top-level lifecycle state machine and runtime constants.
# Dependencies: EventBus, SettingsManager, InputManager.
extends Node

const TARGET_GODOT_VERSION: String = "4.3-stable"
const CHUNK_SIZE_METERS: float = 96.0

enum GameState {
	BOOT,
	MAIN_MENU,
	LOADING,
	PLAYING,
	PAUSED,
	DIALOGUE,
	SHOP,
	RIDING,
}

var current_state: GameState = GameState.BOOT
var _state_before_pause: GameState = GameState.PLAYING


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_keep_screen_on()
	EventBus.settings_changed.connect(_on_settings_changed)
	set_state(GameState.MAIN_MENU)


func _exit_tree() -> void:
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"keep_screen_on":
		_apply_keep_screen_on()


func _apply_keep_screen_on() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(SettingsManager.keep_screen_on)


func set_state(new_state: GameState) -> void:
	if new_state == current_state:
		return
	var previous: GameState = current_state
	current_state = new_state

	match current_state:
		GameState.PLAYING, GameState.RIDING:
			InputManager.gameplay_input_enabled = true
			get_tree().paused = false
		GameState.PAUSED:
			if previous == GameState.PLAYING or previous == GameState.RIDING:
				_state_before_pause = previous
			else:
				_state_before_pause = GameState.PLAYING
			InputManager.gameplay_input_enabled = false
			InputManager.clear_transient_inputs()
			get_tree().paused = true
		GameState.DIALOGUE, GameState.SHOP:
			# Keep NPC idle/world ambient alive while halting player locomotion.
			InputManager.gameplay_input_enabled = false
			InputManager.clear_transient_inputs()
			get_tree().paused = false
		GameState.BOOT, GameState.MAIN_MENU, GameState.LOADING:
			_state_before_pause = GameState.PLAYING
			InputManager.gameplay_input_enabled = false
			InputManager.clear_transient_inputs()
			get_tree().paused = false

	EventBus.game_state_changed.emit(current_state, previous)


func get_state_before_pause() -> GameState:
	return _state_before_pause


func resume_from_pause() -> void:
	if current_state != GameState.PAUSED:
		return
	var target: GameState = _state_before_pause
	if target != GameState.PLAYING and target != GameState.RIDING:
		target = GameState.PLAYING
	set_state(target)


func toggle_pause() -> void:
	if current_state == GameState.PLAYING or current_state == GameState.RIDING:
		set_state(GameState.PAUSED)
	elif current_state == GameState.PAUSED:
		resume_from_pause()


func get_safe_area_rect() -> Rect2i:
	return DisplayServer.get_display_safe_area()
