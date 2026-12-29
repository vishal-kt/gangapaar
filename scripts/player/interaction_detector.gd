# InteractionDetector — Scans nearby Interactables at 10 Hz and triggers the best match on Interact.
# Placed as a child of Player. Reads InputManager; emits prompt state via EventBus.
class_name InteractionDetector
extends Area3D

@export var scan_interval_seconds: float = 0.1
@export var interact_cooldown_seconds: float = 0.25

var _candidates: Array[Interactable] = []
var _focused: Interactable = null
var _scan_timer: float = 0.0
var _cooldown_timer: float = 0.0
var _owner_body: Node3D = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 32
	monitoring = true
	monitorable = false
	_owner_body = get_parent() as Node3D

	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func _physics_process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)

	var pressed: bool = InputManager.consume_interact_pressed()
	if GameManager.current_state != GameManager.GameState.PLAYING:
		if _focused != null:
			_focused = null
			EventBus.interact_prompt_changed.emit(false, "")
		return
	if pressed and _cooldown_timer <= 0.0:
		if _focused != null and is_instance_valid(_focused) and _focused.enabled:
			_cooldown_timer = interact_cooldown_seconds
			_focused.interact(_owner_body)

	_scan_timer += delta
	if _scan_timer < scan_interval_seconds:
		return
	_scan_timer = 0.0
	_update_focus()


func get_focused() -> Interactable:
	return _focused


func _on_area_entered(area: Area3D) -> void:
	if area is Interactable:
		var inter: Interactable = area as Interactable
		if not _candidates.has(inter):
			_candidates.append(inter)
		_update_focus()


func _on_area_exited(area: Area3D) -> void:
	if area is Interactable:
		_candidates.erase(area as Interactable)
		_update_focus()


func _update_focus() -> void:
	var best: Interactable = null
	var best_score: float = -10000.0
	var origin: Vector3 = _owner_body.global_position if _owner_body != null else global_position

	var i: int = _candidates.size() - 1
	while i >= 0:
		var cand: Interactable = _candidates[i]
		if not is_instance_valid(cand) or not cand.is_visible_in_tree():
			_candidates.remove_at(i)
			i -= 1
			continue
		if cand.enabled:
			var dist: float = origin.distance_to(cand.global_position)
			var score: float = float(cand.interaction_priority) * 4.0 - dist
			if score > best_score:
				best_score = score
				best = cand
		i -= 1

	if best != _focused:
		_focused = best
		if _focused != null:
			EventBus.interact_prompt_changed.emit(true, _focused.get_display_prompt())
		else:
			EventBus.interact_prompt_changed.emit(false, "")
