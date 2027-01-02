# ChunkEnvironmentPopulator — Deterministically populates trees, grass tufts, utility poles,
# market stalls, and local props per chunk using MultiMeshInstance3D to keep Mobile draw calls low.
# Respects LOW/MEDIUM/HIGH graphics presets and avoids roads, crossings, and spawn points.
class_name ChunkEnvironmentPopulator
extends Node3D

const _MaterialLibrary := preload("res://scripts/graphics/material_library.gd")

@export var biome: String = "bazaar"
@export var chunk_seed: int = 101
@export var has_ew_road: bool = false
@export var has_ns_road: bool = false

var _grass_mm: MultiMeshInstance3D = null
var _grass_transforms: Array[Transform3D] = []

static var _shared_trunk_mat: StandardMaterial3D = null
static var _shared_canopy_mat: StandardMaterial3D = null
static var _shared_grass_mat: StandardMaterial3D = null
static var _shared_lamp_glow_mat: StandardMaterial3D = null
static var _shared_tarp_orange_mat: StandardMaterial3D = null


func _ready() -> void:
	EventBus.settings_changed.connect(_on_settings_changed)
	_populate()


func _exit_tree() -> void:
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier":
		_apply_grass_density()


func _populate() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = chunk_seed

	var tree_positions: Array[Vector3] = []
	var tree_scales: Array[float] = []
	_grass_transforms.clear()

	match biome:
		"bazaar":
			_add_street_poles_ew([-38.0, -22.0, 22.0, 38.0], 5.1)
			_add_market_thela(Vector3(9.5, 0.0, -9.0), 0.15)
			_add_market_thela(Vector3(-10.5, 0.0, 9.5), -0.3)
			tree_positions = [
				Vector3(-36.0, 0.0, -14.0),
				Vector3(36.0, 0.0, -14.0),
				Vector3(-34.0, 0.0, 16.0),
				Vector3(34.0, 0.0, 16.0),
			]
			tree_scales = [1.05, 0.95, 1.15, 1.0]
			_generate_grass_tufts(rng, 28, true)
		"temple_road":
			_add_street_poles_ew([-36.0, -14.0, 16.0, 36.0], 5.1)
			_add_gate_pillars(Vector3(2.0, 0.0, -9.0), 4.6, 2.4)
			tree_positions = [
				Vector3(-11.0, 0.0, -15.0),
				Vector3(15.0, 0.0, -15.0),
				Vector3(-28.0, 0.0, 14.0),
				Vector3(26.0, 0.0, 16.0),
				Vector3(38.0, 0.0, -20.0),
			]
			tree_scales = [1.25, 1.2, 1.0, 0.95, 1.1]
			_generate_grass_tufts(rng, 42, true)
		"school_road":
			_add_street_poles_ew([-36.0, -16.0, 16.0, 36.0], 5.1)
			_add_gate_pillars(Vector3(-2.0, 0.0, -7.2), 5.2, 2.3)
			tree_positions = [
				Vector3(-22.0, 0.0, -18.0),
				Vector3(18.0, 0.0, -18.0),
				Vector3(-32.0, 0.0, 14.0),
				Vector3(24.0, 0.0, 15.0),
			]
			tree_scales = [1.15, 1.1, 0.95, 1.05]
			_generate_grass_tufts(rng, 38, true)
		"residential":
			if has_ew_road:
				_add_street_poles_ew([-34.0, -14.0, 14.0, 34.0], 3.8)
			tree_positions = [
				Vector3(-24.0, 0.0, -18.0),
				Vector3(24.0, 0.0, -18.0),
				Vector3(-24.0, 0.0, 18.0),
				Vector3(24.0, 0.0, 18.0),
				Vector3(-36.0, 0.0, 8.0),
			]
			tree_scales = [1.0, 1.1, 0.95, 1.05, 0.9]
			_generate_grass_tufts(rng, 36, true)
		_:
			# Farmland / countryside chunks
			for i: int in range(8):
				var tx: float = rng.randf_range(-40.0, 40.0)
				var tz: float = rng.randf_range(-40.0, 40.0)
				if _is_clear_of_roads(tx, tz, 7.5):
					tree_positions.append(Vector3(tx, 0.0, tz))
					tree_scales.append(rng.randf_range(0.85, 1.3))
			_generate_grass_tufts(rng, 64, false)

	_build_tree_multimeshes(tree_positions, tree_scales, rng)
	_build_grass_multimesh()


func _is_clear_of_roads(x: float, z: float, margin: float) -> bool:
	if has_ew_road and absf(z) < margin:
		return false
	if has_ns_road and absf(x) < margin:
		return false
	return true


func _generate_grass_tufts(rng: RandomNumberGenerator, count: int, avoid_center: bool) -> void:
	for i: int in range(count):
		var gx: float = rng.randf_range(-44.0, 44.0)
		var gz: float = rng.randf_range(-44.0, 44.0)
		if not _is_clear_of_roads(gx, gz, 5.5):
			continue
		if avoid_center and Vector2(gx, gz).length() < 22.0:
			continue
		var yaw: float = rng.randf_range(0.0, TAU)
		var s: float = rng.randf_range(0.7, 1.35)
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.75, 1.25), s))
		_grass_transforms.append(Transform3D(basis, Vector3(gx, 0.14, gz)))


func _build_tree_multimeshes(positions: Array[Vector3], scales: Array[float], rng: RandomNumberGenerator) -> void:
	if positions.is_empty():
		return
	var count: int = positions.size()

	var trunk_mm: MultiMesh = MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.instance_count = count
	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.26
	trunk_mesh.height = 2.8
	trunk_mesh.radial_segments = 7
	trunk_mm.mesh = trunk_mesh

	var canopy_mm: MultiMesh = MultiMesh.new()
	canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
	canopy_mm.instance_count = count
	var canopy_mesh: SphereMesh = SphereMesh.new()
	canopy_mesh.radius = 1.75
	canopy_mesh.height = 2.8
	canopy_mesh.radial_segments = 9
	canopy_mesh.rings = 5
	canopy_mm.mesh = canopy_mesh

	for i: int in range(count):
		var p: Vector3 = positions[i]
		var s: float = scales[i]
		var yaw: float = rng.randf_range(0.0, TAU)
		var t_basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s))
		trunk_mm.set_instance_transform(i, Transform3D(t_basis, p + Vector3(0.0, 1.4 * s, 0.0)))
		var c_basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s * 1.1, s * 0.95, s * 1.1))
		canopy_mm.set_instance_transform(i, Transform3D(c_basis, p + Vector3(0.0, 3.2 * s, 0.0)))

	var trunk_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	trunk_inst.name = "TreeTrunks"
	trunk_inst.multimesh = trunk_mm
	trunk_inst.material_override = _get_trunk_material()
	add_child(trunk_inst)

	var canopy_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	canopy_inst.name = "TreeCanopies"
	canopy_inst.multimesh = canopy_mm
	canopy_inst.material_override = _get_canopy_material()
	add_child(canopy_inst)


func _build_grass_multimesh() -> void:
	if _grass_transforms.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = _grass_transforms.size()
	var tuft_mesh: BoxMesh = BoxMesh.new()
	tuft_mesh.size = Vector3(0.45, 0.28, 0.45)
	mm.mesh = tuft_mesh

	for i: int in range(_grass_transforms.size()):
		mm.set_instance_transform(i, _grass_transforms[i])

	_grass_mm = MultiMeshInstance3D.new()
	_grass_mm.name = "GrassTufts"
	_grass_mm.multimesh = mm
	_grass_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass_mm.material_override = _get_grass_material()
	add_child(_grass_mm)
	_apply_grass_density()


func _apply_grass_density() -> void:
	if _grass_mm == null or _grass_mm.multimesh == null:
		return
	var total: int = _grass_transforms.size()
	if SettingsManager.graphics_tier == SettingsManager.TIER_LOW:
		_grass_mm.multimesh.visible_instance_count = maxi(0, int(total * 0.35))
	elif SettingsManager.graphics_tier == SettingsManager.TIER_MEDIUM:
		_grass_mm.multimesh.visible_instance_count = maxi(0, int(total * 0.70))
	else:
		_grass_mm.multimesh.visible_instance_count = total


func _add_street_poles_ew(x_coords: Array[float], z_offset: float) -> void:
	var pole_mat: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_METAL_POLE, false, false)
	var lamp_mat: Material = _get_lamp_material()
	for i: int in range(x_coords.size()):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var px: float = x_coords[i]
		var pz: float = side * z_offset

		var pole: MeshInstance3D = MeshInstance3D.new()
		pole.name = "StreetPole_%d" % i
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.06
		cyl.bottom_radius = 0.09
		cyl.height = 4.6
		cyl.radial_segments = 6
		pole.mesh = cyl
		pole.position = Vector3(px, 2.3, pz)
		pole.material_override = pole_mat
		add_child(pole)

		var arm: MeshInstance3D = MeshInstance3D.new()
		arm.name = "PoleArm_%d" % i
		var arm_mesh: BoxMesh = BoxMesh.new()
		arm_mesh.size = Vector3(0.08, 0.08, 0.85)
		arm.mesh = arm_mesh
		arm.position = Vector3(px, 4.5, pz - side * 0.4)
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.material_override = pole_mat
		add_child(arm)

		var lamp: MeshInstance3D = MeshInstance3D.new()
		lamp.name = "PoleLamp_%d" % i
		var lamp_mesh: BoxMesh = BoxMesh.new()
		lamp_mesh.size = Vector3(0.24, 0.08, 0.32)
		lamp.mesh = lamp_mesh
		lamp.position = Vector3(px, 4.44, pz - side * 0.72)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.material_override = lamp_mat
		add_child(lamp)


func _add_market_thela(pos: Vector3, yaw: float) -> void:
	var root: Node3D = Node3D.new()
	root.name = "MarketThela"
	root.position = pos
	root.rotation.y = yaw
	add_child(root)

	var wood_mat: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_WOOD_BENCH, false, false)
	var bed: MeshInstance3D = MeshInstance3D.new()
	var bed_mesh: BoxMesh = BoxMesh.new()
	bed_mesh.size = Vector3(1.8, 0.16, 1.1)
	bed.mesh = bed_mesh
	bed.position = Vector3(0.0, 0.82, 0.0)
	bed.material_override = wood_mat
	root.add_child(bed)

	var tarp: MeshInstance3D = MeshInstance3D.new()
	var tarp_mesh: BoxMesh = BoxMesh.new()
	tarp_mesh.size = Vector3(1.9, 0.08, 1.2)
	tarp.mesh = tarp_mesh
	tarp.position = Vector3(0.0, 1.95, 0.0)
	tarp.material_override = _get_tarp_orange_material()
	root.add_child(tarp)

	var pole_mat: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_METAL_POLE, false, false)
	for sx: float in [-0.82, 0.82]:
		for sz: float in [-0.46, 0.46]:
			var post: MeshInstance3D = MeshInstance3D.new()
			var pm: BoxMesh = BoxMesh.new()
			pm.size = Vector3(0.06, 1.95, 0.06)
			post.mesh = pm
			post.position = Vector3(sx, 0.975, sz)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			post.material_override = pole_mat
			root.add_child(post)


func _add_gate_pillars(center: Vector3, gap: float, height: float) -> void:
	var trim_mat: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_ROOF_TRIM, false, false)
	for side: float in [-1.0, 1.0]:
		var pillar: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.55, height, 0.55)
		pillar.mesh = bm
		pillar.position = center + Vector3(side * gap * 0.5, height * 0.5, 0.0)
		pillar.material_override = trim_mat
		add_child(pillar)


static func _get_trunk_material() -> StandardMaterial3D:
	if _shared_trunk_mat == null:
		_shared_trunk_mat = StandardMaterial3D.new()
		_shared_trunk_mat.albedo_color = Color(0.36, 0.25, 0.16, 1.0)
		_shared_trunk_mat.roughness = 0.92
	return _shared_trunk_mat


static func _get_canopy_material() -> StandardMaterial3D:
	if _shared_canopy_mat == null:
		_shared_canopy_mat = StandardMaterial3D.new()
		_shared_canopy_mat.albedo_color = Color(0.24, 0.45, 0.20, 1.0)
		_shared_canopy_mat.roughness = 0.88
	return _shared_canopy_mat


static func _get_grass_material() -> StandardMaterial3D:
	if _shared_grass_mat == null:
		_shared_grass_mat = StandardMaterial3D.new()
		_shared_grass_mat.albedo_color = Color(0.36, 0.52, 0.24, 1.0)
		_shared_grass_mat.roughness = 0.92
	return _shared_grass_mat


static func _get_lamp_material() -> StandardMaterial3D:
	if _shared_lamp_glow_mat == null:
		_shared_lamp_glow_mat = StandardMaterial3D.new()
		_shared_lamp_glow_mat.albedo_color = Color(0.98, 0.92, 0.72, 1.0)
		_shared_lamp_glow_mat.emission_enabled = true
		_shared_lamp_glow_mat.emission = Color(0.98, 0.88, 0.58, 1.0)
		_shared_lamp_glow_mat.emission_energy_multiplier = 0.45
	return _shared_lamp_glow_mat


static func _get_tarp_orange_material() -> StandardMaterial3D:
	if _shared_tarp_orange_mat == null:
		_shared_tarp_orange_mat = StandardMaterial3D.new()
		_shared_tarp_orange_mat.albedo_color = Color(0.84, 0.44, 0.18, 1.0)
		_shared_tarp_orange_mat.roughness = 0.78
	return _shared_tarp_orange_mat
