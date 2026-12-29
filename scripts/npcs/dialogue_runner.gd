# DialogueRunner — Offline JSON branching dialogue engine (zero live AI or internet).
# Emits dialogue/shop signals via EventBus; switches GameManager to DIALOGUE/SHOP states.
class_name DialogueRunner
extends Node

var _active_npc_id: String = ""
var _active_dialogue: Dictionary = {}
var _current_node_id: String = ""
var _current_choices: Array = []


func _exit_tree() -> void:
	if not _active_npc_id.is_empty():
		var finished_npc: String = _active_npc_id
		_clear_active()
		if GameManager.current_state == GameManager.GameState.DIALOGUE:
			GameManager.set_state(GameManager.GameState.PLAYING)
		EventBus.dialogue_ended.emit(finished_npc)


func get_active_npc_id() -> String:
	return _active_npc_id


func start_npc_dialogue(npc_id: String) -> bool:
	if not _active_npc_id.is_empty() or GameManager.current_state != GameManager.GameState.PLAYING:
		return false

	var profile: Dictionary = DataRegistry.get_npc_profile(npc_id)
	if profile.is_empty():
		push_warning("DialogueRunner: unknown NPC id '%s'" % npc_id)
		return false

	var dlg_path: String = str(profile.get("dialogue_path", ""))
	var dlg_doc: Dictionary = DataRegistry.get_dialogue(dlg_path)
	if dlg_doc.is_empty():
		push_warning("DialogueRunner: missing dialogue '%s' for '%s'" % [dlg_path, npc_id])
		return false

	_active_npc_id = npc_id
	_active_dialogue = dlg_doc
	_current_node_id = str(dlg_doc.get("start_node", "greet"))

	GameManager.set_state(GameManager.GameState.DIALOGUE)
	EventBus.dialogue_started.emit(
		npc_id,
		str(profile.get("name", "Resident")),
		str(profile.get("role_label", "Local"))
	)
	_emit_current_node()
	return true


func choose_option(index: int) -> void:
	if _active_npc_id.is_empty():
		return
	if index < 0 or index >= _current_choices.size():
		end_dialogue()
		return

	var raw_choice: Variant = _current_choices[index]
	if not (raw_choice is Dictionary):
		end_dialogue()
		return
	var choice: Dictionary = raw_choice as Dictionary
	var action: String = str(choice.get("action", ""))
	var next_id: String = str(choice.get("next", ""))

	if action == "open_shop":
		var shop_id: String = str(choice.get("shop_id", ""))
		var finished_npc: String = _active_npc_id
		_clear_active()
		EventBus.dialogue_ended.emit(finished_npc)
		_open_shop(shop_id)
		return

	if next_id.is_empty():
		end_dialogue()
		return

	_current_node_id = next_id
	_emit_current_node()


func end_dialogue() -> void:
	if _active_npc_id.is_empty():
		return
	var finished_npc: String = _active_npc_id
	_clear_active()
	if GameManager.current_state == GameManager.GameState.DIALOGUE:
		GameManager.set_state(GameManager.GameState.PLAYING)
	EventBus.dialogue_ended.emit(finished_npc)


func _emit_current_node() -> void:
	var raw_nodes: Variant = _active_dialogue.get("nodes", {})
	if not (raw_nodes is Dictionary):
		end_dialogue()
		return
	var nodes: Dictionary = raw_nodes as Dictionary
	if not nodes.has(_current_node_id):
		end_dialogue()
		return
	var raw_node: Variant = nodes[_current_node_id]
	if not (raw_node is Dictionary):
		end_dialogue()
		return
	var node: Dictionary = raw_node as Dictionary
	var text: String = str(node.get("text", ""))
	var raw_choices: Variant = node.get("choices", [])
	_current_choices = raw_choices as Array if raw_choices is Array else []
	EventBus.dialogue_line_changed.emit(text, _current_choices)


func _open_shop(shop_id: String) -> void:
	var shop: Dictionary = DataRegistry.get_shop(shop_id)
	if shop.is_empty():
		GameManager.set_state(GameManager.GameState.PLAYING)
		return
	GameManager.set_state(GameManager.GameState.SHOP)
	EventBus.shop_opened.emit(shop_id, str(shop.get("name", "Shop")))


func _clear_active() -> void:
	_active_npc_id = ""
	_active_dialogue = {}
	_current_node_id = ""
	_current_choices = []
