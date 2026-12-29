# DialogueUI — Touch-friendly offline branching dialogue overlay driven by EventBus & DialogueRunner.
class_name DialogueUI
extends Control

@export var dialogue_runner_path: NodePath
@export var speaker_label_path: NodePath
@export var role_label_path: NodePath
@export var text_label_path: NodePath
@export var choices_container_path: NodePath

var _runner: DialogueRunner = null
var _speaker_label: Label = null
var _role_label: Label = null
var _text_label: Label = null
var _choices_container: VBoxContainer = null


func _ready() -> void:
	visible = false
	if not dialogue_runner_path.is_empty():
		_runner = get_node_or_null(dialogue_runner_path) as DialogueRunner
	_speaker_label = get_node_or_null(speaker_label_path) as Label
	_role_label = get_node_or_null(role_label_path) as Label
	_text_label = get_node_or_null(text_label_path) as Label
	_choices_container = get_node_or_null(choices_container_path) as VBoxContainer

	EventBus.dialogue_started.connect(_on_dialogue_started)
	EventBus.dialogue_line_changed.connect(_on_dialogue_line_changed)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	EventBus.game_state_changed.connect(_on_game_state_changed)


func _exit_tree() -> void:
	if EventBus.dialogue_started.is_connected(_on_dialogue_started):
		EventBus.dialogue_started.disconnect(_on_dialogue_started)
	if EventBus.dialogue_line_changed.is_connected(_on_dialogue_line_changed):
		EventBus.dialogue_line_changed.disconnect(_on_dialogue_line_changed)
	if EventBus.dialogue_ended.is_connected(_on_dialogue_ended):
		EventBus.dialogue_ended.disconnect(_on_dialogue_ended)
	if EventBus.game_state_changed.is_connected(_on_game_state_changed):
		EventBus.game_state_changed.disconnect(_on_game_state_changed)


func _on_dialogue_started(_npc_id: String, speaker_name: String, speaker_role: String) -> void:
	if _speaker_label != null:
		_speaker_label.text = speaker_name
	if _role_label != null:
		_role_label.text = speaker_role.to_upper()
	visible = true


func _on_dialogue_line_changed(text: String, choices: Array) -> void:
	if _text_label != null:
		_text_label.text = text
	_rebuild_choices(choices)


func _on_dialogue_ended(_npc_id: String) -> void:
	visible = false
	_clear_choices()


func _on_game_state_changed(new_state: int, _prev_state: int) -> void:
	if visible and new_state != GameManager.GameState.DIALOGUE:
		visible = false
		_clear_choices()


func _rebuild_choices(choices: Array) -> void:
	_clear_choices()
	if _choices_container == null:
		return

	if choices.is_empty():
		var close_btn: Button = _make_choice_button("Close", -1)
		_choices_container.add_child(close_btn)
		return

	for i: int in range(choices.size()):
		if not (choices[i] is Dictionary):
			continue
		var choice_dict: Dictionary = choices[i] as Dictionary
		var label_text: String = str(choice_dict.get("label", "Continue"))
		_choices_container.add_child(_make_choice_button(label_text, i))


func _make_choice_button(text_label: String, idx: int) -> Button:
	var btn: Button = Button.new()
	btn.text = text_label
	btn.custom_minimum_size = Vector2(0, 48)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 16)
	btn.pressed.connect(func() -> void:
		if _runner == null:
			return
		if idx < 0:
			_runner.end_dialogue()
		else:
			_runner.choose_option(idx)
	)
	return btn


func _clear_choices() -> void:
	if _choices_container == null:
		return
	for child: Node in _choices_container.get_children():
		child.queue_free()
