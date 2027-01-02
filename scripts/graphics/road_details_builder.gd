# RoadDetailsBuilder — Generates batched road markings, zebra crossings, and non-blocking roadside shoulders.
# Uses a single SurfaceTool ArrayMesh per material to keep Mobile renderer draw calls minimal.
class_name RoadDetailsBuilder
extends Node3D

const _MaterialLibrary := preload("res://scripts/graphics/material_library.gd")

@export var has_ew_main_road: bool = true
@export var ew_road_width: float = 8.0
@export var has_ns_road: bool = false
@export var ns_road_width: float = 6.0
@export var is_bazaar_junction: bool = false
@export var is_mohalla_junction: bool = false
@export var add_ew_shoulders: bool = true


func _ready() -> void:
	_build_details()


func _build_details() -> void:
	var st_white: SurfaceTool = SurfaceTool.new()
	st_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_white: bool = false

	var st_shoulder: SurfaceTool = SurfaceTool.new()
	st_shoulder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_shoulder: bool = false

	var marking_y: float = 0.088
	var shoulder_y: float = 0.032

	if has_ew_main_road:
		# Dashed center line along MainRoadEW (skipping junction center if present).
		var x_pos: float = -45.0
		while x_pos <= 42.0:
			var in_junction: bool = (is_bazaar_junction and absf(x_pos + 1.5) < 8.5)
			if not in_junction:
				_add_quad(st_white, Vector3(x_pos, marking_y, -0.09), Vector3(x_pos + 3.0, marking_y, 0.09))
				has_white = true
			x_pos += 6.0

		if add_ew_shoulders:
			var half_w: float = ew_road_width * 0.5
			if is_bazaar_junction:
				# Break shoulders at MarketLaneNS intersection (x in [-3.2, 3.2]).
				_add_box_top(st_shoulder, Vector3(-48.0, shoulder_y, -half_w - 0.55), Vector3(-3.2, shoulder_y + 0.03, -half_w))
				_add_box_top(st_shoulder, Vector3(3.2, shoulder_y, -half_w - 0.55), Vector3(48.0, shoulder_y + 0.03, -half_w))
				_add_box_top(st_shoulder, Vector3(-48.0, shoulder_y, half_w), Vector3(-3.2, shoulder_y + 0.03, half_w + 0.55))
				_add_box_top(st_shoulder, Vector3(3.2, shoulder_y, half_w), Vector3(48.0, shoulder_y + 0.03, half_w + 0.55))
			else:
				_add_box_top(st_shoulder, Vector3(-48.0, shoulder_y, -half_w - 0.55), Vector3(48.0, shoulder_y + 0.03, -half_w))
				_add_box_top(st_shoulder, Vector3(-48.0, shoulder_y, half_w), Vector3(48.0, shoulder_y + 0.03, half_w + 0.55))
			has_shoulder = true

	if is_bazaar_junction:
		# Zebra crossings matching data/locations/road_network.json:
		# cross_bazaar_west (-6.5, 0), cross_bazaar_east (+6.5, 0), cross_bazaar_south (0, +6.5).
		_add_zebra_ns(st_white, -6.5, ew_road_width - 1.2, marking_y)
		_add_zebra_ns(st_white, 6.5, ew_road_width - 1.2, marking_y)
		_add_zebra_ew(st_white, 6.5, ns_road_width - 1.0, marking_y)
		# Stop lines for left-hand traffic approaches.
		_add_quad(st_white, Vector3(-8.4, marking_y, -3.7), Vector3(-8.05, marking_y, -0.2))
		_add_quad(st_white, Vector3(8.05, marking_y, 0.2), Vector3(8.4, marking_y, 3.7))
		_add_quad(st_white, Vector3(-2.7, marking_y, 8.05), Vector3(-0.2, marking_y, 8.4))
		_add_quad(st_white, Vector3(0.2, marking_y, -5.6), Vector3(2.7, marking_y, -5.25))
		has_white = true

		# Compacted bazaar plaza apron around the crossroad.
		var plaza: MeshInstance3D = MeshInstance3D.new()
		plaza.name = "BazaarPlazaApron"
		var plaza_mesh: BoxMesh = BoxMesh.new()
		plaza_mesh.size = Vector3(44.0, 0.03, 40.0)
		plaza.mesh = plaza_mesh
		plaza.position = Vector3(0.0, 0.005, 0.0)
		plaza.material_override = _MaterialLibrary.get_material(
			_MaterialLibrary.KEY_BAZAAR_GROUND,
			SettingsManager.detail_maps_enabled,
			SettingsManager.ao_enabled
		)
		add_child(plaza)

	if is_mohalla_junction:
		# cross_mohalla_north at world z=90.0 -> local z=-6.0 in chunk_0_1.
		_add_zebra_ew(st_white, -6.0, ns_road_width - 1.0, marking_y)
		has_white = true

	if has_white:
		var mark_inst: MeshInstance3D = MeshInstance3D.new()
		mark_inst.name = "RoadMarkings"
		mark_inst.mesh = st_white.commit()
		mark_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark_inst.material_override = _MaterialLibrary.get_material(_MaterialLibrary.KEY_ROAD_MARKING_WHITE, false, false)
		add_child(mark_inst)

	if has_shoulder:
		var shoulder_inst: MeshInstance3D = MeshInstance3D.new()
		shoulder_inst.name = "RoadShoulders"
		shoulder_inst.mesh = st_shoulder.commit()
		shoulder_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shoulder_inst.material_override = _MaterialLibrary.get_material(_MaterialLibrary.KEY_ROOF_TRIM, false, false)
		add_child(shoulder_inst)


func _add_zebra_ns(st: SurfaceTool, center_x: float, span_z: float, y: float) -> void:
	var half_z: float = span_z * 0.5
	var z_cur: float = -half_z + 0.35
	while z_cur < half_z - 0.2:
		_add_quad(st, Vector3(center_x - 0.9, y, z_cur - 0.22), Vector3(center_x + 0.9, y, z_cur + 0.22))
		z_cur += 0.95


func _add_zebra_ew(st: SurfaceTool, center_z: float, span_x: float, y: float) -> void:
	var half_x: float = span_x * 0.5
	var x_cur: float = -half_x + 0.35
	while x_cur < half_x - 0.2:
		_add_quad(st, Vector3(x_cur - 0.22, y, center_z - 0.9), Vector3(x_cur + 0.22, y, center_z + 0.9))
		x_cur += 0.95


func _add_quad(st: SurfaceTool, min_p: Vector3, max_p: Vector3) -> void:
	var y: float = min_p.y
	var p0: Vector3 = Vector3(min_p.x, y, min_p.z)
	var p1: Vector3 = Vector3(max_p.x, y, min_p.z)
	var p2: Vector3 = Vector3(max_p.x, y, max_p.z)
	var p3: Vector3 = Vector3(min_p.x, y, max_p.z)
	st.set_normal(Vector3.UP)
	st.add_vertex(p0)
	st.set_normal(Vector3.UP)
	st.add_vertex(p1)
	st.set_normal(Vector3.UP)
	st.add_vertex(p2)
	st.set_normal(Vector3.UP)
	st.add_vertex(p0)
	st.set_normal(Vector3.UP)
	st.add_vertex(p2)
	st.set_normal(Vector3.UP)
	st.add_vertex(p3)


func _add_box_top(st: SurfaceTool, min_p: Vector3, max_p: Vector3) -> void:
	# Top face + inner/outer curb faces for clean visual edge without bottom face.
	_add_quad(st, Vector3(min_p.x, max_p.y, min_p.z), Vector3(max_p.x, max_p.y, max_p.z))
