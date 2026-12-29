# ChunkData — Root metadata & lifecycle hook attached to every modular world chunk scene.
# Supports editor-baked NavigationMesh as well as deterministic flat fallback for greybox testing.
class_name ChunkData
extends Node3D

@export var chunk_coord: Vector2i = Vector2i.ZERO
@export var chunk_id: String = ""
@export var biome: String = "generic"
@export var chunk_size: float = 96.0
@export var build_flat_navmesh_if_empty: bool = true

@export_group("Standard Sub-Nodes")
@export var nav_region_path: NodePath = NodePath("NavigationRegion3D")
@export var npc_spawns_path: NodePath = NodePath("SpawnPoints/NPCSpawns")
@export var vehicle_spawns_path: NodePath = NodePath("SpawnPoints/VehicleSpawns")
@export var interactables_path: NodePath = NodePath("Interactables")

var _nav_region: NavigationRegion3D = null


func _ready() -> void:
	_nav_region = get_node_or_null(nav_region_path) as NavigationRegion3D
	if _nav_region != null and _nav_region.navigation_mesh == null and build_flat_navmesh_if_empty:
		_nav_region.navigation_mesh = _create_flat_edge_matched_navmesh(chunk_size * 0.5)


func get_navigation_region() -> NavigationRegion3D:
	if _nav_region == null and not nav_region_path.is_empty():
		_nav_region = get_node_or_null(nav_region_path) as NavigationRegion3D
	return _nav_region


func get_npc_spawn_markers() -> Array[Marker3D]:
	return _collect_markers(npc_spawns_path)


func get_vehicle_spawn_markers() -> Array[Marker3D]:
	return _collect_markers(vehicle_spawns_path)


func apply_world_state(store: WorldStateStore) -> void:
	if store == null:
		return
	var interactables_root: Node = get_node_or_null(interactables_path)
	if interactables_root == null:
		return
	for child: Node in interactables_root.get_children():
		if child.has_meta("world_object_id"):
			var obj_id: String = str(child.get_meta("world_object_id"))
			if store.is_collected(obj_id):
				child.visible = false
				if child is Node3D:
					(child as Node3D).process_mode = Node.PROCESS_MODE_DISABLED


func capture_world_state(store: WorldStateStore) -> void:
	if store == null:
		return
	store.set_chunk_value(chunk_coord, "last_unloaded_unix", int(Time.get_unix_time_from_system()))


func _collect_markers(path: NodePath) -> Array[Marker3D]:
	var markers: Array[Marker3D] = []
	var root: Node = get_node_or_null(path)
	if root == null:
		return markers
	for child: Node in root.get_children():
		if child is Marker3D:
			markers.append(child as Marker3D)
	return markers


func _create_flat_edge_matched_navmesh(half_extent: float) -> NavigationMesh:
	# Counter-clockwise winding facing +Y so edge seams align flush at +/- half_extent.
	var nav_mesh: NavigationMesh = NavigationMesh.new()
	nav_mesh.set_vertices(PackedVector3Array([
		Vector3(-half_extent, 0.05, -half_extent),
		Vector3(-half_extent, 0.05, half_extent),
		Vector3(half_extent, 0.05, half_extent),
		Vector3(half_extent, 0.05, -half_extent),
	]))
	nav_mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	return nav_mesh
