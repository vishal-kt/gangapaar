# BuildingFacadeBuilder — Adds modular architectural details (plinths, parapets, doors, windows,
# awning pillars, temple shikhara tiers, and readable signboards) to existing building StaticBody3D nodes.
# Purely visual (no CollisionShape3D added), preserving all Phase 7 physics and interaction triggers.
class_name BuildingFacadeBuilder
extends Node

const _MaterialLibrary := preload("res://scripts/graphics/material_library.gd")

enum Archetype {
	DHABA,
	SHOP_SOUTH_FACING,
	SHOP_NORTH_FACING,
	TEMPLE,
	SCHOOL_MAIN,
	SCHOOL_WING,
	HOUSE_SOUTH_FACING,
	HOUSE_NORTH_FACING,
}

@export var archetype: Archetype = Archetype.HOUSE_SOUTH_FACING
@export var building_size: Vector3 = Vector3(12.0, 4.2, 8.0)
@export var sign_text: String = ""
@export var sign_bg_color: Color = Color(0.16, 0.24, 0.34, 1.0)
@export var has_rooftop_tank: bool = false

static var _shared_dark_glass: StandardMaterial3D = null
static var _shared_door_wood: StandardMaterial3D = null
static var _shared_trim_cream: StandardMaterial3D = null
static var _shared_brass: StandardMaterial3D = null


func _ready() -> void:
	_build_facade()


func _build_facade() -> void:
	var parent_body: Node3D = get_parent() as Node3D
	if parent_body == null:
		return

	var half: Vector3 = building_size * 0.5
	var trim_mat: Material = _get_trim_material()
	var roof_mat: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_ROOF_TRIM, false, false)
	var pole_mat: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_METAL_POLE, false, false)
	var glass_mat: Material = _get_dark_glass_material()
	var door_mat: Material = _get_door_material()

	# 1. Plinth base (sits flush at ground y = -half.y).
	_add_box(
		parent_body,
		"Plinth",
		Vector3(building_size.x + 0.5, 0.32, building_size.z + 0.5),
		Vector3(0.0, -half.y + 0.16, 0.0),
		roof_mat,
		false
	)

	# 2. Roof parapet rim (4 low walls around top perimeter).
	var p_h: float = 0.48
	var p_t: float = 0.28
	var top_y: float = half.y + p_h * 0.5
	_add_box(parent_body, "ParapetN", Vector3(building_size.x + 0.16, p_h, p_t), Vector3(0.0, top_y, -half.z + p_t * 0.5), trim_mat, true)
	_add_box(parent_body, "ParapetS", Vector3(building_size.x + 0.16, p_h, p_t), Vector3(0.0, top_y, half.z - p_t * 0.5), trim_mat, true)
	_add_box(parent_body, "ParapetW", Vector3(p_t, p_h, building_size.z), Vector3(-half.x + p_t * 0.5, top_y, 0.0), trim_mat, true)
	_add_box(parent_body, "ParapetE", Vector3(p_t, p_h, building_size.z), Vector3(half.x - p_t * 0.5, top_y, 0.0), trim_mat, true)

	match archetype:
		Archetype.DHABA:
			_add_door_and_windows(parent_body, half, 1.0, door_mat, glass_mat, trim_mat)
			_add_awning_posts(parent_body, half, 1.0, 5.2, 6.7, pole_mat)
			_add_signboard(parent_body, Vector3(0.0, half.y - 0.15, half.z + 0.18), 0.0, 6.4, 0.95)
		Archetype.SHOP_SOUTH_FACING:
			_add_awning_posts(parent_body, half, 1.0, 4.6, 6.2, pole_mat)
			_add_window(parent_body, Vector3(-4.2, 0.1, half.z + 0.04), 0.0, 1.4, 1.2, glass_mat, trim_mat)
			_add_window(parent_body, Vector3(4.2, 0.1, half.z + 0.04), 0.0, 1.4, 1.2, glass_mat, trim_mat)
			_add_signboard(parent_body, Vector3(0.0, half.y - 0.15, half.z + 0.18), 0.0, 6.0, 0.92)
		Archetype.SHOP_NORTH_FACING:
			_add_awning_posts(parent_body, half, -1.0, 4.6, 6.2, pole_mat)
			_add_window(parent_body, Vector3(-4.2, 0.1, -half.z - 0.04), PI, 1.4, 1.2, glass_mat, trim_mat)
			_add_window(parent_body, Vector3(4.2, 0.1, -half.z - 0.04), PI, 1.4, 1.2, glass_mat, trim_mat)
			_add_signboard(parent_body, Vector3(0.0, half.y - 0.15, -half.z - 0.18), PI, 6.2, 0.92)
		Archetype.TEMPLE:
			# Front entrance arch & pillars facing +Z toward MainRoadEW.
			_add_box(parent_body, "TemplePorchRoof", Vector3(5.6, 0.35, 2.2), Vector3(0.0, 1.4, half.z + 1.0), trim_mat, true)
			_add_box(parent_body, "TemplePillarL", Vector3(0.45, 3.8, 0.45), Vector3(-2.2, -0.6, half.z + 1.7), trim_mat, true)
			_add_box(parent_body, "TemplePillarR", Vector3(0.45, 3.8, 0.45), Vector3(2.2, -0.6, half.z + 1.7), trim_mat, true)
			_add_box(parent_body, "TempleDoor", Vector3(2.0, 2.8, 0.14), Vector3(0.0, -half.y + 1.4, half.z + 0.05), door_mat, false)
			# Stepped Shikhara crown above the spire box (spire box sits at local y=5.0 relative to hall, top at y=9.5).
			var spire_mat: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_PLASTER_TEMPLE_SPIRE, false, false)
			_add_box(parent_body, "ShikharaTier1", Vector3(4.2, 1.6, 4.2), Vector3(0.0, half.y + 7.6, 0.0), spire_mat, true)
			_add_box(parent_body, "ShikharaTier2", Vector3(2.6, 1.5, 2.6), Vector3(0.0, half.y + 9.1, 0.0), spire_mat, true)
			_add_box(parent_body, "ShikharaKalash", Vector3(0.65, 1.2, 0.65), Vector3(0.0, half.y + 10.4, 0.0), _get_brass_material(), false)
			_add_signboard(parent_body, Vector3(0.0, half.y - 0.1, half.z + 0.2), 0.0, 6.0, 0.9)
		Archetype.SCHOOL_MAIN:
			_add_box(parent_body, "SchoolPorch", Vector3(5.2, 0.35, 2.0), Vector3(0.0, 0.4, half.z + 0.9), trim_mat, true)
			_add_box(parent_body, "SchoolDoor", Vector3(2.2, 2.6, 0.12), Vector3(0.0, -half.y + 1.3, half.z + 0.05), door_mat, false)
			for x_off: float in [-9.5, -5.0, 5.0, 9.5]:
				_add_window(parent_body, Vector3(x_off, -0.4, half.z + 0.04), 0.0, 2.0, 1.3, glass_mat, trim_mat)
				_add_window(parent_body, Vector3(x_off, 1.5, half.z + 0.04), 0.0, 2.0, 1.2, glass_mat, trim_mat)
			_add_signboard(parent_body, Vector3(0.0, half.y - 0.2, half.z + 0.2), 0.0, 7.6, 0.95)
		Archetype.SCHOOL_WING:
			for z_off: float in [-4.0, 0.0, 4.0]:
				_add_window(parent_body, Vector3(half.x + 0.04, 0.3, z_off), PI * 0.5, 1.8, 1.2, glass_mat, trim_mat)
		Archetype.HOUSE_SOUTH_FACING:
			_add_door_and_windows(parent_body, half, 1.0, door_mat, glass_mat, trim_mat)
			if has_rooftop_tank:
				_add_rooftop_tank(parent_body, half, pole_mat)
		Archetype.HOUSE_NORTH_FACING:
			_add_door_and_windows(parent_body, half, -1.0, door_mat, glass_mat, trim_mat)
			if has_rooftop_tank:
				_add_rooftop_tank(parent_body, half, pole_mat)


func _add_door_and_windows(
	parent_body: Node3D,
	half: Vector3,
	dir_z: float,
	door_mat: Material,
	glass_mat: Material,
	trim_mat: Material
) -> void:
	var face_z: float = (half.z + 0.04) * dir_z
	var yaw: float = 0.0 if dir_z > 0.0 else PI
	_add_box(parent_body, "FrontDoor", Vector3(1.3, 2.25, 0.12), Vector3(0.0, -half.y + 1.125, face_z), door_mat, false)
	_add_box(parent_body, "DoorChhajja", Vector3(1.8, 0.14, 0.55), Vector3(0.0, -half.y + 2.38, face_z + 0.22 * dir_z), trim_mat, false)
	_add_window(parent_body, Vector3(-half.x * 0.55, 0.15, face_z), yaw, 1.35, 1.15, glass_mat, trim_mat)
	_add_window(parent_body, Vector3(half.x * 0.55, 0.15, face_z), yaw, 1.35, 1.15, glass_mat, trim_mat)


func _add_window(
	parent_body: Node3D,
	pos: Vector3,
	yaw: float,
	w: float,
	h: float,
	glass_mat: Material,
	trim_mat: Material
) -> void:
	var root: Node3D = Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent_body.add_child(root)

	_add_box(root, "Glass", Vector3(w, h, 0.08), Vector3.ZERO, glass_mat, false)
	_add_box(root, "Sill", Vector3(w + 0.22, 0.12, 0.24), Vector3(0.0, -h * 0.5 - 0.06, 0.08), trim_mat, false)
	_add_box(root, "Chhajja", Vector3(w + 0.28, 0.10, 0.36), Vector3(0.0, h * 0.5 + 0.07, 0.14), trim_mat, false)


func _add_awning_posts(
	parent_body: Node3D,
	half: Vector3,
	dir_z: float,
	span_x: float,
	post_z_abs: float,
	pole_mat: Material
) -> void:
	var post_h: float = half.y + 0.7
	var post_y: float = -half.y + post_h * 0.5
	for side: float in [-1.0, 1.0]:
		_add_box(
			parent_body,
			"AwningPost",
			Vector3(0.14, post_h, 0.14),
			Vector3(side * span_x, post_y, post_z_abs * dir_z),
			pole_mat,
			false
		)


func _add_rooftop_tank(parent_body: Node3D, half: Vector3, pole_mat: Material) -> void:
	var cyl: MeshInstance3D = MeshInstance3D.new()
	cyl.name = "RooftopTank"
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.55
	mesh.bottom_radius = 0.55
	mesh.height = 1.25
	mesh.radial_segments = 10
	cyl.mesh = mesh
	cyl.position = Vector3(-half.x * 0.45, half.y + 0.625, -half.z * 0.35)
	cyl.material_override = pole_mat
	parent_body.add_child(cyl)


func _add_signboard(parent_body: Node3D, pos: Vector3, yaw: float, w: float, h: float) -> void:
	if sign_text.is_empty():
		return
	var board_root: Node3D = Node3D.new()
	board_root.name = "Signboard"
	board_root.position = pos
	board_root.rotation.y = yaw
	parent_body.add_child(board_root)

	var bg_mat: StandardMaterial3D = StandardMaterial3D.new()
	bg_mat.albedo_color = sign_bg_color
	bg_mat.roughness = 0.65
	_add_box(board_root, "Board", Vector3(w, h, 0.10), Vector3.ZERO, bg_mat, false)

	var lbl: Label3D = Label3D.new()
	lbl.name = "Label"
	lbl.text = sign_text
	lbl.position = Vector3(0.0, 0.0, 0.065)
	lbl.font_size = 42
	lbl.pixel_size = 0.011
	lbl.outline_size = 6
	lbl.modulate = Color(0.98, 0.96, 0.88, 1.0)
	lbl.outline_modulate = Color(0.08, 0.08, 0.10, 1.0)
	board_root.add_child(lbl)


func _add_box(
	parent_node: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	cast_shadows: bool
) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(mi)


static func _get_dark_glass_material() -> StandardMaterial3D:
	if _shared_dark_glass == null:
		_shared_dark_glass = StandardMaterial3D.new()
		_shared_dark_glass.albedo_color = Color(0.11, 0.16, 0.22, 1.0)
		_shared_dark_glass.roughness = 0.22
	return _shared_dark_glass


static func _get_door_material() -> StandardMaterial3D:
	if _shared_door_wood == null:
		_shared_door_wood = StandardMaterial3D.new()
		_shared_door_wood.albedo_color = Color(0.32, 0.20, 0.12, 1.0)
		_shared_door_wood.roughness = 0.82
	return _shared_door_wood


static func _get_trim_material() -> StandardMaterial3D:
	if _shared_trim_cream == null:
		_shared_trim_cream = StandardMaterial3D.new()
		_shared_trim_cream.albedo_color = Color(0.91, 0.88, 0.80, 1.0)
		_shared_trim_cream.roughness = 0.85
	return _shared_trim_cream


static func _get_brass_material() -> StandardMaterial3D:
	if _shared_brass == null:
		_shared_brass = StandardMaterial3D.new()
		_shared_brass.albedo_color = Color(0.86, 0.67, 0.22, 1.0)
		_shared_brass.metallic = 0.72
		_shared_brass.roughness = 0.28
	return _shared_brass
