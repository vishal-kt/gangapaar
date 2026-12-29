# NpcController — Reusable offline small-town NPC with FSM, staggered NavigationAgent3D,
# schedule awareness, simple player reaction, and low-poly Indian archetype visual styling.
class_name NpcController
extends CharacterBody3D

signal talk_requested(npc_id: String, npc_node: Node3D)

const _NpcSchedule := preload("res://scripts/npcs/npc_schedule.gd")
const _CrossingAdvisor := preload("res://scripts/traffic/pedestrian_crossing_advisor.gd")

enum NpcState {
	IDLE,
	WALK,
	TALK,
	REACT,
	SCHEDULE_WAIT,
}

@export var walk_speed: float = 1.65
@export var gravity: float = 14.0
@export var react_distance: float = 2.6

@export_group("Sub-Nodes")
@export var nav_agent_path: NodePath = NodePath("NavigationAgent3D")
@export var interactable_path: NodePath = NodePath("Interactable")
@export var visual_root_path: NodePath = NodePath("VisualRoot")

var npc_id: String = ""
var npc_name: String = ""
var archetype: String = "resident"
var home_chunk: Vector2i = Vector2i.ZERO
var current_state: NpcState = NpcState.IDLE
var is_active_in_world: bool = false
var has_talked: bool = false
var interaction_count: int = 0
var _persistent_flags: Dictionary = {}

var _profile: Dictionary = {}
var _anchor_pos: Vector3 = Vector3.ZERO
var _patrol_points: Array[Vector3] = []
var _patrol_index: int = 0
var _schedule_mode: String = "idle"
var _schedule_offset: Vector3 = Vector3.ZERO
var _repath_timer: float = 0.0
var _pause_timer: float = 0.0
var _walk_cycle: float = 0.0

var _nav_agent: NavigationAgent3D = null
var _interactable: Interactable = null
var _visual_root: Node3D = null
var _left_leg: MeshInstance3D = null
var _right_leg: MeshInstance3D = null
var _left_arm: MeshInstance3D = null
var _right_arm: MeshInstance3D = null
var _player_ref: Node3D = null
var _traffic_source: Node = null
var crossing_state: int = _CrossingAdvisor.CrossingState.WALKING
var active_crossing_id: String = ""
var _crossing_wait_sec: float = 0.0
var _traffic_check_timer: float = 0.3
var _traffic_yield_paused: bool = false


func _ready() -> void:
	_nav_agent = get_node_or_null(nav_agent_path) as NavigationAgent3D
	_interactable = get_node_or_null(interactable_path) as Interactable
	_visual_root = get_node_or_null(visual_root_path) as Node3D

	if _visual_root != null:
		_left_leg = _visual_root.get_node_or_null("LeftLeg") as MeshInstance3D
		_right_leg = _visual_root.get_node_or_null("RightLeg") as MeshInstance3D
		_left_arm = _visual_root.get_node_or_null("LeftArm") as MeshInstance3D
		_right_arm = _visual_root.get_node_or_null("RightArm") as MeshInstance3D

	if _interactable != null:
		_interactable.interacted.connect(_on_interacted)

	# Stagger initial repath timer across NPCs to avoid CPU spikes.
	_repath_timer = randf_range(0.15, 0.55)
	set_physics_process(false)


func activate_from_profile(profile: Dictionary, spawn_world_pos: Vector3, current_hour: int, player_node: Node3D) -> void:
	_profile = profile
	npc_id = str(profile.get("id", ""))
	npc_name = str(profile.get("name", "Resident"))
	archetype = str(profile.get("archetype", "resident"))
	_anchor_pos = spawn_world_pos
	_player_ref = player_node

	var home_arr: Variant = profile.get("home_chunk", [0, 0])
	if home_arr is Array and (home_arr as Array).size() == 2:
		home_chunk = Vector2i(int((home_arr as Array)[0]), int((home_arr as Array)[1]))

	_patrol_points.clear()
	var raw_patrol: Variant = profile.get("patrol_offsets", [])
	if raw_patrol is Array:
		for pt: Variant in (raw_patrol as Array):
			if pt is Array and (pt as Array).size() == 2:
				_patrol_points.append(_anchor_pos + Vector3(float((pt as Array)[0]), 0.0, float((pt as Array)[1])))
	_patrol_index = 0

	if is_inside_tree():
		global_position = spawn_world_pos
	else:
		position = spawn_world_pos
	velocity = Vector3.ZERO
	current_state = NpcState.IDLE
	_pause_timer = 0.0
	_walk_cycle = 0.0
	_repath_timer = randf_range(0.15, 0.55)
	_reset_limb_rotations()
	collision_layer = 4
	collision_mask = 1
	is_active_in_world = true
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	set_physics_process(true)

	if _interactable != null:
		_interactable.enabled = true
		_interactable.monitorable = true
		_interactable.interaction_id = "talk_" + npc_id
		_interactable.prompt_label = "Talk to %s" % npc_name
		_interactable.interaction_priority = 2 if archetype == "shopkeeper" else 1

	var raw_appearance: Variant = profile.get("appearance", {})
	_apply_appearance(raw_appearance as Dictionary if raw_appearance is Dictionary else {})
	apply_schedule_for_hour(current_hour)


func deactivate_to_pool() -> void:
	is_active_in_world = false
	visible = false
	velocity = Vector3.ZERO
	current_state = NpcState.IDLE
	_pause_timer = 0.0
	_walk_cycle = 0.0
	_patrol_index = 0
	_schedule_mode = "idle"
	_schedule_offset = Vector3.ZERO
	_player_ref = null
	has_talked = false
	interaction_count = 0
	_persistent_flags.clear()
	reset_crossing_state()
	_traffic_source = null
	_reset_limb_rotations()
	collision_layer = 0
	collision_mask = 0
	if _nav_agent != null and is_inside_tree():
		_nav_agent.target_position = global_position
	set_physics_process(false)
	process_mode = Node.PROCESS_MODE_DISABLED
	if _interactable != null:
		_interactable.enabled = false
		_interactable.monitorable = false


func set_traffic_awareness_source(source: Node) -> void:
	_traffic_source = source


func reset_crossing_state() -> void:
	crossing_state = _CrossingAdvisor.CrossingState.WALKING
	active_crossing_id = ""
	_crossing_wait_sec = 0.0
	_traffic_yield_paused = false
	_traffic_check_timer = randf_range(0.25, 0.40)


func get_persistent_state() -> Dictionary:
	return {
		"has_talked": has_talked,
		"interaction_count": interaction_count,
		"flags": _persistent_flags.duplicate(true),
	}


func apply_persistent_state(data: Dictionary) -> void:
	# Reset transient & previous identity state first (pool-safe).
	has_talked = false
	interaction_count = 0
	_persistent_flags.clear()
	if data.is_empty():
		return
	has_talked = bool(data.get("has_talked", false))
	interaction_count = maxi(0, int(data.get("interaction_count", 0)))
	var raw_flags: Variant = data.get("flags", {})
	if raw_flags is Dictionary:
		_persistent_flags = (raw_flags as Dictionary).duplicate(true)


func apply_schedule_for_hour(hour: int) -> void:
	var raw_sched: Variant = _profile.get("schedule", [])
	var sched: Array = raw_sched as Array if raw_sched is Array else []
	var block: Dictionary = _NpcSchedule.evaluate_block(sched, hour)
	_schedule_mode = str(block["mode"])
	_schedule_offset = block["offset"] as Vector3

	if current_state == NpcState.TALK:
		return

	if _schedule_mode == "patrol" and _patrol_points.size() >= 2:
		current_state = NpcState.WALK
		_set_nav_target(_patrol_points[_patrol_index])
	elif _schedule_mode == "wait":
		current_state = NpcState.SCHEDULE_WAIT
		_set_nav_target(_anchor_pos + _schedule_offset)
	else:
		current_state = NpcState.IDLE


func begin_talk(look_at_pos: Vector3) -> void:
	current_state = NpcState.TALK
	velocity.x = 0.0
	velocity.z = 0.0
	_face_position(look_at_pos, 1.0)


func end_talk(current_hour: int) -> void:
	current_state = NpcState.IDLE
	apply_schedule_for_hour(current_hour)


func _physics_process(delta: float) -> void:
	if not is_active_in_world:
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	var player_valid: bool = _player_ref != null and is_instance_valid(_player_ref)

	match current_state:
		NpcState.TALK:
			velocity.x = 0.0
			velocity.z = 0.0
			if player_valid:
				_face_position(_player_ref.global_position, delta * 8.0)
			_animate_limbs(0.0, delta)
		NpcState.IDLE, NpcState.SCHEDULE_WAIT:
			velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
			if player_valid and global_position.distance_to(_player_ref.global_position) < react_distance:
				_face_position(_player_ref.global_position, delta * 4.5)
			_animate_limbs(0.0, delta)
		NpcState.REACT:
			_pause_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			if player_valid:
				_face_position(_player_ref.global_position, delta * 6.0)
			_animate_limbs(0.0, delta)
			if _pause_timer <= 0.0:
				current_state = NpcState.WALK if _schedule_mode == "patrol" else NpcState.IDLE
		NpcState.WALK:
			_process_walking(delta)

	move_and_slide()


func _process_walking(delta: float) -> void:
	# Simple awareness reaction if player steps right in front of a walking NPC.
	if _player_ref != null and is_instance_valid(_player_ref) and global_position.distance_to(_player_ref.global_position) < 1.9:
		current_state = NpcState.REACT
		_pause_timer = 1.2
		return

	# Staggered lightweight traffic-crossing check (zero raycasts, skips shopkeepers/dialogue).
	if archetype != "shopkeeper" and _traffic_source != null and is_instance_valid(_traffic_source):
		_traffic_check_timer -= delta
		if _traffic_yield_paused:
			_crossing_wait_sec += delta
		if _traffic_check_timer <= 0.0:
			_traffic_check_timer = randf_range(0.25, 0.40)
			if _traffic_source.has_method("evaluate_pedestrian_crossing"):
				var res: Dictionary = _traffic_source.call(
					"evaluate_pedestrian_crossing",
					crossing_state,
					global_position,
					_crossing_wait_sec
				) as Dictionary
				crossing_state = int(res.get("state", _CrossingAdvisor.CrossingState.WALKING))
				active_crossing_id = str(res.get("crossing_id", ""))
				_traffic_yield_paused = bool(res.get("should_pause", false))
				if bool(res.get("reset_wait", false)):
					_crossing_wait_sec = 0.0
		if _traffic_yield_paused:
			velocity.x = 0.0
			velocity.z = 0.0
			_animate_limbs(0.0, delta)
			return

	if _patrol_points.size() < 2:
		current_state = NpcState.IDLE
		return

	var target: Vector3 = _patrol_points[_patrol_index]
	var horiz_dist: float = Vector2(global_position.x - target.x, global_position.z - target.z).length()
	if horiz_dist < 1.0:
		_patrol_index = (_patrol_index + 1) % _patrol_points.size()
		_set_nav_target(_patrol_points[_patrol_index])
		_pause_timer = 1.5
		current_state = NpcState.REACT
		return

	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = randf_range(0.32, 0.52)
		_set_nav_target(target)

	var next_pos: Vector3 = target
	if _nav_agent != null and not _nav_agent.is_navigation_finished():
		next_pos = _nav_agent.get_next_path_position()

	var dir: Vector3 = next_pos - global_position
	dir.y = 0.0
	if dir.length_squared() > 0.01:
		dir = dir.normalized()
		velocity.x = dir.x * walk_speed
		velocity.z = dir.z * walk_speed
		_face_position(global_position + dir, delta * 7.0)
		_animate_limbs(1.0, delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		_animate_limbs(0.0, delta)


func _set_nav_target(pos: Vector3) -> void:
	if _nav_agent != null:
		_nav_agent.target_position = pos


func _face_position(world_pos: Vector3, weight: float) -> void:
	if _visual_root == null:
		return
	var dir: Vector3 = world_pos - global_position
	dir.y = 0.0
	if dir.length_squared() <= 0.001:
		return
	var target_yaw: float = atan2(dir.x, dir.z)
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, clampf(weight, 0.0, 1.0))


func _animate_limbs(speed_ratio: float, delta: float) -> void:
	if speed_ratio > 0.05:
		_walk_cycle += delta * 7.0
		var swing: float = sin(_walk_cycle) * 0.42
		if _left_leg != null:
			_left_leg.rotation.x = swing
		if _right_leg != null:
			_right_leg.rotation.x = -swing
		if _left_arm != null:
			_left_arm.rotation.x = -swing * 0.7
		if _right_arm != null:
			_right_arm.rotation.x = swing * 0.7
	else:
		if _left_leg != null:
			_left_leg.rotation.x = move_toward(_left_leg.rotation.x, 0.0, delta * 5.0)
		if _right_leg != null:
			_right_leg.rotation.x = move_toward(_right_leg.rotation.x, 0.0, delta * 5.0)
		if _left_arm != null:
			_left_arm.rotation.x = move_toward(_left_arm.rotation.x, 0.0, delta * 5.0)
		if _right_arm != null:
			_right_arm.rotation.x = move_toward(_right_arm.rotation.x, 0.0, delta * 5.0)


func _reset_limb_rotations() -> void:
	if _left_leg != null:
		_left_leg.rotation.x = 0.0
	if _right_leg != null:
		_right_leg.rotation.x = 0.0
	if _left_arm != null:
		_left_arm.rotation.x = 0.0
	if _right_arm != null:
		_right_arm.rotation.x = 0.0


func _on_interacted(_actor: Node3D) -> void:
	if not is_active_in_world:
		return
	talk_requested.emit(npc_id, self)


func _apply_appearance(appearance: Dictionary) -> void:
	if _visual_root == null:
		return
	var skin_col: Color = Color(str(appearance.get("skin_hex", "#c9966f")))
	var top_col: Color = Color(str(appearance.get("top_hex", "#6a88a8")))
	var bot_col: Color = Color(str(appearance.get("bottom_hex", "#3b3e46")))
	var acc_col: Color = Color(str(appearance.get("accent_hex", "#b84a2a")))
	var accessory: String = str(appearance.get("accessory", "none"))

	_tint_mesh(_visual_root.get_node_or_null("Head") as MeshInstance3D, skin_col)
	_tint_mesh(_visual_root.get_node_or_null("Torso") as MeshInstance3D, top_col)
	_tint_mesh(_left_arm, top_col)
	_tint_mesh(_right_arm, top_col)
	_tint_mesh(_left_leg, bot_col)
	_tint_mesh(_right_leg, bot_col)

	var acc_apron: MeshInstance3D = _visual_root.get_node_or_null("AccApron") as MeshInstance3D
	var acc_cap: MeshInstance3D = _visual_root.get_node_or_null("AccCap") as MeshInstance3D
	var acc_glasses: MeshInstance3D = _visual_root.get_node_or_null("AccGlasses") as MeshInstance3D
	var acc_bag: MeshInstance3D = _visual_root.get_node_or_null("AccBackpack") as MeshInstance3D
	var acc_dupatta: MeshInstance3D = _visual_root.get_node_or_null("AccDupatta") as MeshInstance3D

	if acc_apron != null:
		acc_apron.visible = (accessory == "apron")
		_tint_mesh(acc_apron, acc_col)
	if acc_cap != null:
		acc_cap.visible = (accessory == "cap")
		_tint_mesh(acc_cap, acc_col)
	if acc_glasses != null:
		acc_glasses.visible = (accessory == "glasses")
	if acc_bag != null:
		acc_bag.visible = (accessory == "backpack")
		_tint_mesh(acc_bag, acc_col)
	if acc_dupatta != null:
		acc_dupatta.visible = (accessory == "dupatta")
		_tint_mesh(acc_dupatta, acc_col)


static var _tint_cache: Dictionary = {}


func _tint_mesh(mesh_node: MeshInstance3D, col: Color) -> void:
	if mesh_node == null:
		return
	var hex_key: String = col.to_html(false)
	if not _tint_cache.has(hex_key):
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.85
		_tint_cache[hex_key] = mat
	mesh_node.material_override = _tint_cache[hex_key] as Material
