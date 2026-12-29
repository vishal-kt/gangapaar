# Interactable — Reusable Area3D trigger attached to NPCs, shops, doors, items, or future vehicles.
# Layer 6 (interactable = 32), Mask 2 (player = 2).
class_name Interactable
extends Area3D

signal interacted(actor: Node3D)

enum InteractionType {
	TALK,
	SHOP,
	TEMPLE,
	PICKUP,
	MISSION,
	VEHICLE,
	DOOR,
}

@export var interaction_id: String = ""
@export var interaction_type: InteractionType = InteractionType.TALK
@export var prompt_label: String = "Interact"
@export var interaction_priority: int = 1
@export var enabled: bool = true
@export var payload: Dictionary = {}


func _ready() -> void:
	collision_layer = 32
	collision_mask = 2
	monitoring = false
	monitorable = true


func interact(actor: Node3D) -> void:
	if not enabled:
		return
	interacted.emit(actor)


func get_display_prompt() -> String:
	return prompt_label
