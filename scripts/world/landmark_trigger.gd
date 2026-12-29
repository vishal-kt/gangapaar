# LandmarkTrigger — Lightweight Area3D announcing entry into named town landmarks.
# Layer 8 (mission_zone), Mask 2 (player).
class_name LandmarkTrigger
extends Area3D

@export var landmark_id: String = ""
@export var display_name: String = ""

var _player_inside: bool = false


func _ready() -> void:
	collision_layer = 128
	collision_mask = 2
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if _player_inside or not (body is CharacterBody3D):
		return
	_player_inside = true
	EventBus.landmark_entered.emit(landmark_id, display_name)


func _on_body_exited(body: Node3D) -> void:
	if body is CharacterBody3D:
		_player_inside = false
