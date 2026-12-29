# SurfaceMaterialApplier — Assigns cached shared MaterialLibrary materials to greybox meshes by key.
# Keeps chunk scenes clean and ensures all surfaces automatically respond to Low/Medium preset switches.
class_name SurfaceMaterialApplier
extends Node

const _MaterialLibrary := preload("res://scripts/graphics/material_library.gd")

@export var assignments: Dictionary = {}


func _ready() -> void:
	apply_all()


func apply_all() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var detail: bool = SettingsManager.detail_maps_enabled
	var ao: bool = SettingsManager.ao_enabled

	for node_path_var: Variant in assignments.keys():
		var rel_path: String = str(node_path_var)
		var mat_key: String = str(assignments[node_path_var])
		var target: Node = parent_node.get_node_or_null(rel_path)
		if target is MeshInstance3D:
			(target as MeshInstance3D).material_override = _MaterialLibrary.get_material(mat_key, detail, ao)
