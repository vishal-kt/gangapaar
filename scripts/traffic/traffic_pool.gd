# TrafficPool — Reusable object pool for AI TrafficMotorcycle and TrafficCar instances.
# Zero autoload dependencies, prevents duplicate registrations, resets full state on reuse.
class_name TrafficPool
extends RefCounted

const VALID_CATEGORIES: Array[String] = ["motorcycle", "car"]

var _container: Node3D = null
var _scenes: Dictionary = {} # category -> PackedScene
var _inactive_by_cat: Dictionary = {
	"motorcycle": [],
	"car": [],
}
var _active_by_id: Dictionary = {} # vehicle_id (String) -> TrafficVehicleBase
var _id_by_instance: Dictionary = {} # instance_id (int) -> vehicle_id (String)
var _next_serial: int = 1
var _instantiated_count: int = 0
var _reused_count: int = 0


func configure(container: Node3D, bike_scene: PackedScene, car_scene: PackedScene) -> void:
	_container = container
	_scenes.clear()
	if bike_scene != null:
		_scenes["motorcycle"] = bike_scene
	if car_scene != null:
		_scenes["car"] = car_scene


func has_category(category: String) -> bool:
	return VALID_CATEGORIES.has(category)


func get_active_count() -> int:
	return _active_by_id.size()


func get_inactive_count(category: String = "") -> int:
	if category.is_empty():
		return (_inactive_by_cat["motorcycle"] as Array).size() + (_inactive_by_cat["car"] as Array).size()
	if not _inactive_by_cat.has(category):
		return 0
	return (_inactive_by_cat[category] as Array).size()


func get_total_instantiated_count() -> int:
	return _instantiated_count


func get_total_reused_count() -> int:
	return _reused_count


func get_active_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _active_by_id.keys():
		out.append(str(k))
	return out


func get_active_vehicle(vehicle_id: String) -> TrafficVehicleBase:
	if _active_by_id.has(vehicle_id):
		var v: Variant = _active_by_id[vehicle_id]
		if is_instance_valid(v):
			return v as TrafficVehicleBase
	return null


func get_active_vehicles() -> Array[TrafficVehicleBase]:
	var out: Array[TrafficVehicleBase] = []
	for v_var: Variant in _active_by_id.values():
		if is_instance_valid(v_var) and v_var is TrafficVehicleBase:
			out.append(v_var as TrafficVehicleBase)
	return out


func acquire(category: String) -> Dictionary:
	# Returns { "vehicle_id": String, "vehicle": TrafficVehicleBase } or {} on invalid/failure.
	if not VALID_CATEGORIES.has(category):
		return {}

	var vehicle: TrafficVehicleBase = _pop_inactive(category)
	if vehicle == null:
		vehicle = _instantiate_vehicle(category)
		if vehicle == null:
			return {}
		_instantiated_count += 1
	else:
		_reused_count += 1

	var inst_id: int = vehicle.get_instance_id()
	if _id_by_instance.has(inst_id):
		# Defensive anti-duplicate registration guard
		return {}

	vehicle.reset_vehicle_state()
	vehicle.collision_layer = TrafficVehicleBase.DEFAULT_COLLISION_LAYER
	vehicle.collision_mask = TrafficVehicleBase.DEFAULT_COLLISION_MASK
	vehicle.visible = true
	vehicle.process_mode = Node.PROCESS_MODE_INHERIT

	var vid: String = "tv_%s_%d" % [category, _next_serial]
	_next_serial += 1
	_active_by_id[vid] = vehicle
	_id_by_instance[inst_id] = vid
	return {
		"vehicle_id": vid,
		"vehicle": vehicle,
	}


func release(vehicle_id: String) -> bool:
	if not _active_by_id.has(vehicle_id):
		return false
	var v_var: Variant = _active_by_id[vehicle_id]
	_active_by_id.erase(vehicle_id)
	if not is_instance_valid(v_var):
		return true
	var vehicle: TrafficVehicleBase = v_var as TrafficVehicleBase
	var inst_id: int = vehicle.get_instance_id()
	_id_by_instance.erase(inst_id)

	var cat: String = vehicle.get_vehicle_category()
	if not _inactive_by_cat.has(cat):
		cat = "motorcycle"
	vehicle.reset_vehicle_state()
	vehicle.collision_layer = 0
	vehicle.collision_mask = 0
	vehicle.visible = false
	vehicle.process_mode = Node.PROCESS_MODE_DISABLED

	var bucket: Array = _inactive_by_cat[cat] as Array
	if not bucket.has(vehicle):
		bucket.append(vehicle)
	return true


func release_all() -> int:
	var ids: Array[String] = get_active_ids()
	var count: int = 0
	for vid: String in ids:
		if release(vid):
			count += 1
	return count


func clear_and_free() -> void:
	var active_vals: Array = _active_by_id.values().duplicate()
	_active_by_id.clear()
	_id_by_instance.clear()
	for v_var: Variant in active_vals:
		if is_instance_valid(v_var):
			(v_var as Node).free()
	for cat_var: Variant in _inactive_by_cat.keys():
		var bucket: Array = _inactive_by_cat[cat_var] as Array
		for v_var: Variant in bucket:
			if is_instance_valid(v_var):
				(v_var as Node).free()
		bucket.clear()
	_next_serial = 1
	_instantiated_count = 0
	_reused_count = 0


func _pop_inactive(category: String) -> TrafficVehicleBase:
	if not _inactive_by_cat.has(category):
		return null
	var bucket: Array = _inactive_by_cat[category] as Array
	while not bucket.is_empty():
		var candidate: Variant = bucket.pop_back()
		if is_instance_valid(candidate) and candidate is TrafficVehicleBase:
			return candidate as TrafficVehicleBase
	return null


func _instantiate_vehicle(category: String) -> TrafficVehicleBase:
	var instance: Node = null
	if _scenes.has(category):
		var packed: PackedScene = _scenes[category] as PackedScene
		if packed != null:
			instance = packed.instantiate()
	else:
		# Headless fallback when no PackedScene is supplied in unit tests
		instance = TrafficCar.new() if category == "car" else TrafficMotorcycle.new()
	if not (instance is TrafficVehicleBase):
		if instance != null:
			instance.free()
		return null
	var vehicle: TrafficVehicleBase = instance as TrafficVehicleBase
	if _container != null and is_instance_valid(_container):
		_container.add_child(vehicle)
	return vehicle
