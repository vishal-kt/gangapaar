# NavSeamTest — Standalone verification scene for NavigationRegion3D stitching across chunk borders.
# Open scenes/tests/nav_seam_test.tscn in Godot 4.3-stable and press F6 to verify seam connectivity.
class_name NavSeamTest
extends Node3D

@export var chunk_a_scene: PackedScene
@export var chunk_b_scene: PackedScene
@export var edge_connection_margin: float = 0.5
@export var chunk_size: float = 96.0
@export var start_point: Vector3 = Vector3(-10.0, 0.1, 0.0)
@export var end_point: Vector3 = Vector3(110.0, 0.1, 0.0)
@export var result_label_path: NodePath

var _frames_waited: int = 0
var _tested: bool = false
var _result_label: Label = null


func _ready() -> void:
	_result_label = get_node_or_null(result_label_path) as Label
	var world_3d: World3D = get_world_3d()
	if world_3d != null and world_3d.navigation_map.is_valid():
		NavigationServer3D.map_set_edge_connection_margin(world_3d.navigation_map, edge_connection_margin)

	if chunk_a_scene != null:
		var a: Node3D = chunk_a_scene.instantiate() as Node3D
		a.position = Vector3.ZERO
		add_child(a)
	if chunk_b_scene != null:
		var b: Node3D = chunk_b_scene.instantiate() as Node3D
		b.position = Vector3(chunk_size, 0.0, 0.0)
		add_child(b)

	_set_status("Waiting for NavigationServer3D sync...")


func _physics_process(_delta: float) -> void:
	if _tested:
		return
	_frames_waited += 1
	# Wait 4 physics frames so NavigationServer3D registers & stitches both regions.
	if _frames_waited < 4:
		return

	_tested = true
	_run_path_check()


func _run_path_check() -> void:
	var world_3d: World3D = get_world_3d()
	if world_3d == null or not world_3d.navigation_map.is_valid():
		_set_status("FAIL: Invalid NavigationMap RID")
		return

	var map_rid: RID = world_3d.navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map_rid, start_point, end_point, true)
	if path.size() < 2:
		_set_status("FAIL: Path returned %d points across seam x=%.1f" % [path.size(), chunk_size * 0.5])
		push_error("NavSeamTest FAIL: insufficient path points (%d)" % path.size())
		return

	var final_point: Vector3 = path[path.size() - 1]
	var dist_to_goal: float = final_point.distance_to(end_point)
	var seam_x: float = chunk_size * 0.5
	var crossed_seam: bool = final_point.x > seam_x

	if crossed_seam and dist_to_goal < 1.5:
		var msg: String = "PASS: %d pts | crossed x=%.1f | goal dist=%.2fm" % [path.size(), seam_x, dist_to_goal]
		_set_status(msg)
		print("NavSeamTest " + msg)
	else:
		var msg: String = "FAIL: %d pts | crossed=%s | goal dist=%.2fm" % [path.size(), str(crossed_seam), dist_to_goal]
		_set_status(msg)
		push_error("NavSeamTest " + msg)


func _set_status(text: String) -> void:
	if _result_label != null:
		_result_label.text = "NavSeamTest: " + text
