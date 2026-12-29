# VehicleInteraction — Thin adapter wiring Interactable(VEHICLE) to MotorcycleController.
class_name VehicleInteraction
extends Node

@export var vehicle_path: NodePath
@export var interactable_path: NodePath

var _vehicle: MotorcycleController = null
var _interactable: Interactable = null


func _ready() -> void:
	_vehicle = get_node_or_null(vehicle_path) as MotorcycleController
	_interactable = get_node_or_null(interactable_path) as Interactable
	if _interactable != null:
		_interactable.interaction_type = Interactable.InteractionType.VEHICLE
		if _vehicle != null and _vehicle.vehicle_data != null:
			_interactable.interaction_id = _vehicle.get_vehicle_id()
			_interactable.prompt_label = _vehicle.vehicle_data.prompt_label
		_interactable.interacted.connect(_on_interacted)


func _exit_tree() -> void:
	if _interactable != null and is_instance_valid(_interactable) and _interactable.interacted.is_connected(_on_interacted):
		_interactable.interacted.disconnect(_on_interacted)


func _on_interacted(actor: Node3D) -> void:
	if _vehicle == null or not is_instance_valid(_vehicle):
		return
	_vehicle.try_mount(actor)
