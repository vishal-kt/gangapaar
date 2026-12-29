# SaveSchema — Versioned offline JSON schema, validation, migration, and coordinate sanitizer.
# Pure RefCounted utility with zero autoload dependencies for deterministic headless testing.
class_name SaveSchema
extends RefCounted

const _MathUtils := preload("res://scripts/utils/math_utils.gd")

const SAVE_VERSION: int = 2
const MIN_SUPPORTED_VERSION: int = 0
const DEFAULT_SPAWN_POS: Vector3 = Vector3(0.0, 0.2, 6.0)
const DEFAULT_SPAWN_YAW: float = 0.0
const DEFAULT_VEHICLE_ID: String = "motorcycle_01"
const DEFAULT_VEHICLE_POS: Vector3 = Vector3(-8.0, 0.2, 6.0)
const DEFAULT_VEHICLE_YAW: float = 0.0
const DEFAULT_TIME_MINUTES: int = 480
const DEFAULT_DAY_COUNT: int = 1
const DEFAULT_MONEY: int = 250
const DEFAULT_CHUNK_SIZE: float = 96.0
const MAX_PLAY_TIME_SECONDS: int = 36000000 # ~10,000 hours sanity bound
const MIN_VALID_Y: float = -2.0
const MAX_VALID_Y: float = 40.0

# Approximate solid building footprints in chunk (0, 0) to prevent restoring inside walls.
const CHUNK_0_0_BLOCKERS: Array[Dictionary] = [
	{ "min_x": -24.5, "max_x": -11.5, "min_z": -22.5, "max_z": -12.0 }, # Ganga Raam Dhaba
	{ "min_x": 10.5, "max_x": 22.5, "min_z": -21.5, "max_z": -11.5 },   # Kirana Store
	{ "min_x": 11.5, "max_x": 23.5, "min_z": 11.5, "max_z": 21.5 },     # Bholenath Sweets
]


static func build_default_vehicle_entry(
	exists: bool = true,
	available: bool = true,
	owned: bool = true
) -> Dictionary:
	return {
		"exists": exists,
		"available": available,
		"owned": owned,
		"position": [DEFAULT_VEHICLE_POS.x, DEFAULT_VEHICLE_POS.y, DEFAULT_VEHICLE_POS.z],
		"rotation_y": DEFAULT_VEHICLE_YAW,
		"chunk": [0, 0],
	}


static func build_default_save(game_version: String = "0.6.0", now_unix: int = 0) -> Dictionary:
	return {
		"metadata": {
			"save_version": SAVE_VERSION,
			"game_version": game_version,
			"created_at": now_unix,
			"last_saved_at": now_unix,
			"play_time_seconds": 0,
			"location_label": "Central Bazaar Crossroad",
		},
		"player": {
			"position": [DEFAULT_SPAWN_POS.x, DEFAULT_SPAWN_POS.y, DEFAULT_SPAWN_POS.z],
			"rotation_y": DEFAULT_SPAWN_YAW,
			"money": DEFAULT_MONEY,
			"inventory": {},
		},
		"world": {
			"total_minutes": DEFAULT_TIME_MINUTES,
			"day_count": DEFAULT_DAY_COUNT,
			"flags": {},
			"collected_world_pickups": [],
			"chunk_deltas": {},
			"unlocked_locations": ["loc_bazaar_market"],
		},
		"npcs": {},
		"shops": {},
		"vehicles": {
			DEFAULT_VEHICLE_ID: build_default_vehicle_entry(true, true, true),
		},
	}


static func is_json_safe(value: Variant) -> bool:
	var t: int = typeof(value)
	if t == TYPE_NIL or t == TYPE_BOOL or t == TYPE_INT or t == TYPE_STRING:
		return true
	if t == TYPE_FLOAT:
		var f: float = float(value)
		return is_finite(f)
	if t == TYPE_ARRAY:
		for item: Variant in (value as Array):
			if not is_json_safe(item):
				return false
		return true
	if t == TYPE_DICTIONARY:
		for key: Variant in (value as Dictionary).keys():
			if typeof(key) != TYPE_STRING:
				return false
			if not is_json_safe((value as Dictionary)[key]):
				return false
		return true
	return false


static func _is_number(value: Variant) -> bool:
	var t: int = typeof(value)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		return is_finite(float(value))
	return false


static func _is_whole_int(value: Variant) -> bool:
	var t: int = typeof(value)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		var f: float = float(value)
		return is_finite(f) and absf(f - roundf(f)) < 0.0001
	return false


static func read_version(data: Variant) -> int:
	if not (data is Dictionary):
		return -1
	var root: Dictionary = data as Dictionary
	var meta_raw: Variant = root.get("metadata", null)
	if meta_raw is Dictionary:
		var ver_raw: Variant = (meta_raw as Dictionary).get("save_version", null)
		if _is_whole_int(ver_raw):
			return int(ver_raw)
	# Legacy v0 prototype format had top-level "version": 0 or omitted metadata.
	var legacy_ver: Variant = root.get("version", null)
	if _is_whole_int(legacy_ver):
		return int(legacy_ver)
	return -1


static func migrate(raw_data: Variant) -> Dictionary:
	if not (raw_data is Dictionary):
		return {
			"ok": false,
			"error_code": "invalid_root",
			"message": "Save root must be a JSON object.",
			"data": {},
			"migrated_from": -1,
		}

	var src: Dictionary = (raw_data as Dictionary).duplicate(true)
	var ver: int = read_version(src)
	if ver < MIN_SUPPORTED_VERSION:
		return {
			"ok": false,
			"error_code": "invalid_version",
			"message": "Missing or invalid save version.",
			"data": {},
			"migrated_from": ver,
		}
	if ver > SAVE_VERSION:
		return {
			"ok": false,
			"error_code": "unsupported_future_version",
			"message": "Save version %d is newer than supported version %d." % [ver, SAVE_VERSION],
			"data": {},
			"migrated_from": ver,
		}

	var working: Dictionary = src
	var original_ver: int = ver

	# v0 (legacy flat prototype layout) -> v1 (structured sections).
	if ver == 0:
		working = _migrate_v0_to_v1(working)
		ver = 1

	# v1 -> v2 (additive vehicles section; do NOT invent ownership on migrated saves).
	if ver == 1:
		working = _migrate_v1_to_v2(working)
		ver = 2

	var check: Dictionary = validate(working)
	if not bool(check["ok"]):
		return {
			"ok": false,
			"error_code": str(check["error_code"]),
			"message": str(check["message"]),
			"data": {},
			"migrated_from": original_ver,
		}

	return {
		"ok": true,
		"error_code": "",
		"message": "Migrated from v%d to v%d" % [original_ver, ver] if original_ver != ver else "",
		"data": working,
		"migrated_from": original_ver,
	}


static func _migrate_v0_to_v1(src: Dictionary) -> Dictionary:
	var out: Dictionary = build_default_save("0.4.0", int(src.get("saved_at", 0)))
	var meta: Dictionary = out["metadata"] as Dictionary
	meta["play_time_seconds"] = maxi(0, int(src.get("play_time", 0)))
	meta["created_at"] = int(src.get("saved_at", 0))
	meta["last_saved_at"] = int(src.get("saved_at", 0))

	var player: Dictionary = out["player"] as Dictionary
	var raw_pos: Variant = src.get("player_pos", null)
	if raw_pos is Array and (raw_pos as Array).size() == 3:
		player["position"] = (raw_pos as Array).duplicate()
	if _is_number(src.get("player_yaw", null)):
		player["rotation_y"] = float(src["player_yaw"])
	if _is_whole_int(src.get("money", null)):
		player["money"] = maxi(0, int(src["money"]))
	if src.get("inventory", null) is Dictionary:
		player["inventory"] = (src["inventory"] as Dictionary).duplicate(true)

	var world: Dictionary = out["world"] as Dictionary
	if _is_whole_int(src.get("time_minutes", null)):
		world["total_minutes"] = posmod(int(src["time_minutes"]), 1440)
	if src.get("world_state", null) is Dictionary:
		var ws: Dictionary = src["world_state"] as Dictionary
		if ws.get("flags", null) is Dictionary:
			world["flags"] = (ws["flags"] as Dictionary).duplicate(true)
		if ws.get("collected_world_pickups", null) is Array:
			world["collected_world_pickups"] = (ws["collected_world_pickups"] as Array).duplicate(true)
		if ws.get("chunk_deltas", null) is Dictionary:
			world["chunk_deltas"] = (ws["chunk_deltas"] as Dictionary).duplicate(true)

	meta["save_version"] = 1
	meta["game_version"] = "0.4.0"
	out.erase("vehicles")
	return out


static func _migrate_v1_to_v2(src: Dictionary) -> Dictionary:
	var out: Dictionary = src.duplicate(true)
	var meta: Dictionary = out.get("metadata", {}) as Dictionary
	meta["save_version"] = 2
	out["metadata"] = meta
	if not out.has("vehicles") or not (out["vehicles"] is Dictionary):
		# Separate existence, availability, and ownership: never grant ownership on migration.
		out["vehicles"] = {
			DEFAULT_VEHICLE_ID: build_default_vehicle_entry(true, true, false),
		}
	return out


static func validate(data: Variant) -> Dictionary:
	if not (data is Dictionary):
		return _err("invalid_root", "Save data must be a Dictionary.")

	var root: Dictionary = data as Dictionary
	for req_key: String in ["metadata", "player", "world", "npcs", "shops", "vehicles"]:
		if not root.has(req_key):
			return _err("missing_section", "Missing required section '%s'." % req_key)

	if not (root["metadata"] is Dictionary):
		return _err("invalid_type", "'metadata' must be a Dictionary.")
	var meta: Dictionary = root["metadata"] as Dictionary
	var ver: Variant = meta.get("save_version", null)
	if not _is_whole_int(ver):
		return _err("invalid_version", "'metadata.save_version' must be an integer.")
	var ver_int: int = int(ver)
	if ver_int > SAVE_VERSION:
		return _err("unsupported_future_version", "Save version %d is newer than %d." % [ver_int, SAVE_VERSION])
	if ver_int != SAVE_VERSION:
		return _err("invalid_version", "Expected save version %d, got %d." % [SAVE_VERSION, ver_int])

	if not meta.has("last_saved_at") or not _is_number(meta["last_saved_at"]):
		return _err("invalid_type", "'metadata.last_saved_at' must be numeric.")
	if meta.has("play_time_seconds"):
		if not _is_number(meta["play_time_seconds"]) or float(meta["play_time_seconds"]) < 0.0 or float(meta["play_time_seconds"]) > float(MAX_PLAY_TIME_SECONDS):
			return _err("invalid_type", "'metadata.play_time_seconds' out of range.")

	if not (root["player"] is Dictionary):
		return _err("invalid_type", "'player' must be a Dictionary.")
	var player: Dictionary = root["player"] as Dictionary
	var raw_pos: Variant = player.get("position", null)
	if not (raw_pos is Array) or (raw_pos as Array).size() != 3:
		return _err("invalid_type", "'player.position' must be a 3-element array.")
	for comp: Variant in (raw_pos as Array):
		if not _is_number(comp):
			return _err("invalid_position", "'player.position' contains non-finite or non-numeric value.")

	if not player.has("rotation_y") or not _is_number(player["rotation_y"]):
		return _err("invalid_type", "'player.rotation_y' must be a finite number.")
	if not player.has("money") or not _is_whole_int(player["money"]) or int(player["money"]) < 0:
		return _err("invalid_type", "'player.money' must be a non-negative integer.")
	if player.has("inventory"):
		if not (player["inventory"] is Dictionary):
			return _err("invalid_type", "'player.inventory' must be a Dictionary.")
		for key_var: Variant in (player["inventory"] as Dictionary).keys():
			if typeof(key_var) != TYPE_STRING or str(key_var).is_empty():
				return _err("invalid_type", "'player.inventory' keys must be non-empty strings.")
			var qty: Variant = (player["inventory"] as Dictionary)[key_var]
			if not _is_whole_int(qty) or int(qty) < 0:
				return _err("invalid_type", "'player.inventory' quantities must be non-negative ints.")

	if not (root["world"] is Dictionary):
		return _err("invalid_type", "'world' must be a Dictionary.")
	var world: Dictionary = root["world"] as Dictionary
	if not world.has("total_minutes") or not _is_whole_int(world["total_minutes"]):
		return _err("invalid_type", "'world.total_minutes' must be an integer.")
	var mins: int = int(world["total_minutes"])
	if mins < 0 or mins >= 1440:
		return _err("invalid_range", "'world.total_minutes' must be in 0..1439.")
	if world.has("day_count") and (not _is_whole_int(world["day_count"]) or int(world["day_count"]) < 1):
		return _err("invalid_range", "'world.day_count' must be >= 1.")
	if world.has("flags") and not (world["flags"] is Dictionary):
		return _err("invalid_type", "'world.flags' must be a Dictionary.")
	if world.has("collected_world_pickups") and not (world["collected_world_pickups"] is Array):
		return _err("invalid_type", "'world.collected_world_pickups' must be an Array.")
	if world.has("chunk_deltas") and not (world["chunk_deltas"] is Dictionary):
		return _err("invalid_type", "'world.chunk_deltas' must be a Dictionary.")
	if world.has("unlocked_locations") and not (world["unlocked_locations"] is Array):
		return _err("invalid_type", "'world.unlocked_locations' must be an Array.")

	if not (root["npcs"] is Dictionary):
		return _err("invalid_type", "'npcs' must be a Dictionary.")
	for npc_key: Variant in (root["npcs"] as Dictionary).keys():
		if typeof(npc_key) != TYPE_STRING or str(npc_key).is_empty():
			return _err("invalid_type", "'npcs' keys must be non-empty strings.")
		if not ((root["npcs"] as Dictionary)[npc_key] is Dictionary):
			return _err("invalid_type", "'npcs[%s]' must be a Dictionary." % str(npc_key))

	if not (root["shops"] is Dictionary):
		return _err("invalid_type", "'shops' must be a Dictionary.")
	for shop_key: Variant in (root["shops"] as Dictionary).keys():
		if typeof(shop_key) != TYPE_STRING or str(shop_key).is_empty():
			return _err("invalid_type", "'shops' keys must be non-empty strings.")
		if not ((root["shops"] as Dictionary)[shop_key] is Dictionary):
			return _err("invalid_type", "'shops[%s]' must be a Dictionary." % str(shop_key))

	if not (root["vehicles"] is Dictionary):
		return _err("invalid_type", "'vehicles' must be a Dictionary.")
	for veh_key: Variant in (root["vehicles"] as Dictionary).keys():
		if typeof(veh_key) != TYPE_STRING or str(veh_key).is_empty():
			return _err("invalid_type", "'vehicles' keys must be non-empty strings.")
		var veh_val: Variant = (root["vehicles"] as Dictionary)[veh_key]
		if not (veh_val is Dictionary):
			return _err("invalid_type", "'vehicles[%s]' must be a Dictionary." % str(veh_key))
		var veh: Dictionary = veh_val as Dictionary
		for bool_field: String in ["exists", "available", "owned"]:
			if not veh.has(bool_field) or typeof(veh[bool_field]) != TYPE_BOOL:
				return _err("invalid_type", "'vehicles[%s].%s' must be a bool." % [str(veh_key), bool_field])
		var vpos: Variant = veh.get("position", null)
		if not (vpos is Array) or (vpos as Array).size() != 3:
			return _err("invalid_type", "'vehicles[%s].position' must be a 3-element array." % str(veh_key))
		for comp: Variant in (vpos as Array):
			if not _is_number(comp):
				return _err("invalid_position", "'vehicles[%s].position' contains non-finite value." % str(veh_key))
		if not veh.has("rotation_y") or not _is_number(veh["rotation_y"]):
			return _err("invalid_type", "'vehicles[%s].rotation_y' must be a finite number." % str(veh_key))
		if veh.has("chunk"):
			var chk: Variant = veh["chunk"]
			if not (chk is Array) or (chk as Array).size() != 2 or not _is_whole_int((chk as Array)[0]) or not _is_whole_int((chk as Array)[1]):
				return _err("invalid_type", "'vehicles[%s].chunk' must be a 2-int array." % str(veh_key))

	return { "ok": true, "error_code": "", "message": "" }


static func sanitize_player_position(
	raw_pos: Variant,
	valid_chunks: Array[Vector2i],
	chunk_size: float = DEFAULT_CHUNK_SIZE
) -> Dictionary:
	if not (raw_pos is Array) or (raw_pos as Array).size() != 3:
		return { "position": DEFAULT_SPAWN_POS, "used_fallback": true, "reason": "invalid_array" }

	var arr: Array = raw_pos as Array
	for comp: Variant in arr:
		if not _is_number(comp):
			return { "position": DEFAULT_SPAWN_POS, "used_fallback": true, "reason": "non_finite" }

	var pos: Vector3 = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	if pos.y < MIN_VALID_Y or pos.y > MAX_VALID_Y:
		return { "position": DEFAULT_SPAWN_POS, "used_fallback": true, "reason": "invalid_height" }

	var target_chunk: Vector2i = _MathUtils.world_to_chunk(pos, chunk_size)
	if not valid_chunks.is_empty() and not valid_chunks.has(target_chunk):
		return { "position": DEFAULT_SPAWN_POS, "used_fallback": true, "reason": "outside_world" }

	if target_chunk == Vector2i.ZERO:
		for box: Dictionary in CHUNK_0_0_BLOCKERS:
			if (
				pos.x >= float(box["min_x"]) and pos.x <= float(box["max_x"])
				and pos.z >= float(box["min_z"]) and pos.z <= float(box["max_z"])
			):
				return { "position": DEFAULT_SPAWN_POS, "used_fallback": true, "reason": "inside_building" }

	# Keep spawn slightly above ground plane to prevent floor clipping on reload.
	if pos.y < 0.05:
		pos.y = 0.2
	return { "position": pos, "used_fallback": false, "reason": "" }


static func sanitize_vehicle_position(
	raw_pos: Variant,
	valid_chunks: Array[Vector2i],
	chunk_size: float = DEFAULT_CHUNK_SIZE
) -> Dictionary:
	return _sanitize_world_position(raw_pos, valid_chunks, chunk_size, DEFAULT_VEHICLE_POS)


static func _sanitize_world_position(
	raw_pos: Variant,
	valid_chunks: Array[Vector2i],
	chunk_size: float,
	fallback_pos: Vector3
) -> Dictionary:
	if not (raw_pos is Array) or (raw_pos as Array).size() != 3:
		return { "position": fallback_pos, "used_fallback": true, "reason": "invalid_array" }

	var arr: Array = raw_pos as Array
	for comp: Variant in arr:
		if not _is_number(comp):
			return { "position": fallback_pos, "used_fallback": true, "reason": "non_finite" }

	var pos: Vector3 = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	if pos.y < MIN_VALID_Y or pos.y > MAX_VALID_Y:
		return { "position": fallback_pos, "used_fallback": true, "reason": "invalid_height" }

	var target_chunk: Vector2i = _MathUtils.world_to_chunk(pos, chunk_size)
	if not valid_chunks.is_empty() and not valid_chunks.has(target_chunk):
		return { "position": fallback_pos, "used_fallback": true, "reason": "outside_world" }

	if target_chunk == Vector2i.ZERO:
		for box: Dictionary in CHUNK_0_0_BLOCKERS:
			if (
				pos.x >= float(box["min_x"]) and pos.x <= float(box["max_x"])
				and pos.z >= float(box["min_z"]) and pos.z <= float(box["max_z"])
			):
				return { "position": fallback_pos, "used_fallback": true, "reason": "inside_building" }

	if pos.y < 0.05:
		pos.y = 0.2
	return { "position": pos, "used_fallback": false, "reason": "" }


static func _err(code: String, msg: String) -> Dictionary:
	return { "ok": false, "error_code": code, "message": msg }
