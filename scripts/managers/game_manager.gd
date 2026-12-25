# GameManager — Top-level lifecycle state machine and runtime constants.
# Dependencies: EventBus, SettingsManager, InputManager.
extends Node

const TARGET_GODOT_VERSION: String = "4.3-stable"
const CHUNK_SIZE_METERS: float = 96.0

enum GameState {
	BOOT,
	PLAYING,
	PAUSED,
}

var current_state: GameState = GameState.BOOT


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.screen_set_keep_on(true)
	set_state(GameState.PLAYING)


func set_state(new_state: GameState) -> void:
	if new_state == current_state:
		return
	var previous: GameState = current_state
	current_state = new_state

	match current_state:
		GameState.PLAYING:
			get_tree().paused = false
		GameState.PAUSED:
			InputManager.clear_transient_inputs()
			get_tree().paused = true
		GameState.BOOT:
			get_tree().paused = false

	EventBus.game_state_changed.emit(current_state, previous)


func toggle_pause() -> void:
	if current_state == GameState.PLAYING:
		set_state(GameState.PAUSED)
	elif current_state == GameState.PAUSED:
		set_state(GameState.PLAYING)


func get_safe_area_rect() -> Rect2i:
	return DisplayServer.get_display_safe_area()
