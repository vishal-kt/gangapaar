# TrafficSignalVisual — Lightweight unshaded signal pole visual for Bazaar intersection.
# Built dynamically under MainWorld/TrafficManager (zero edits to chunk_0_0.tscn).
class_name TrafficSignalVisual
extends Node3D

var _ew_red: MeshInstance3D = null
var _ew_amber: MeshInstance3D = null
var _ew_green: MeshInstance3D = null

var _mat_red_on: StandardMaterial3D = null
var _mat_amber_on: StandardMaterial3D = null
var _mat_green_on: StandardMaterial3D = null
var _mat_off: StandardMaterial3D = null


func _ready() -> void:
	_mat_red_on = _make_lamp_mat(Color(0.95, 0.16, 0.12), true)
	_mat_amber_on = _make_lamp_mat(Color(0.98, 0.72, 0.12), true)
	_mat_green_on = _make_lamp_mat(Color(0.16, 0.88, 0.28), true)
	_mat_off = _make_lamp_mat(Color(0.14, 0.14, 0.16), false)

	var pole_mat: StandardMaterial3D = StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.22, 0.24, 0.26)
	pole_mat.roughness = 0.75

	var pole_mesh: CylinderMesh = CylinderMesh.new()
	pole_mesh.top_radius = 0.08
	pole_mesh.bottom_radius = 0.1
	pole_mesh.height = 4.2
	pole_mesh.radial_segments = 8
	pole_mesh.material = pole_mat
	var pole: MeshInstance3D = MeshInstance3D.new()
	pole.mesh = pole_mesh
	pole.position = Vector3(0.0, 2.1, 0.0)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pole)

	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = Vector3(0.38, 1.05, 0.34)
	box_mesh.material = pole_mat
	var housing: MeshInstance3D = MeshInstance3D.new()
	housing.mesh = box_mesh
	housing.position = Vector3(0.0, 3.8, 0.0)
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(housing)

	_ew_red = _add_lamp(Vector3(0.0, 4.1, 0.0), _mat_red_on)
	_ew_amber = _add_lamp(Vector3(0.0, 3.8, 0.0), _mat_off)
	_ew_green = _add_lamp(Vector3(0.0, 3.5, 0.0), _mat_off)


func apply_signal_state(color: JunctionController.SignalColor) -> void:
	if _ew_red == null or _ew_amber == null or _ew_green == null:
		return
	_ew_red.material_override = _mat_red_on if color == JunctionController.SignalColor.RED else _mat_off
	_ew_amber.material_override = _mat_amber_on if color == JunctionController.SignalColor.AMBER else _mat_off
	_ew_green.material_override = _mat_green_on if color == JunctionController.SignalColor.GREEN else _mat_off


func _make_lamp_mat(col: Color, lit: bool) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if lit else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return mat


func _add_lamp(pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	mesh.radial_segments = 8
	mesh.rings = 4
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst
