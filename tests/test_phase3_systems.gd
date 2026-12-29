# test_phase3_systems.gd — Pure headless tests for Phase 3 graphics, environment, NPCs, dialogues, and shop.
class_name TestPhase3Systems
extends RefCounted

const _JsonLoader := preload("res://scripts/utils/json_loader.gd")
const _MaterialLibrary := preload("res://scripts/graphics/material_library.gd")
const _EnvironmentManager := preload("res://scripts/graphics/environment_manager.gd")
const _NpcSchedule := preload("res://scripts/npcs/npc_schedule.gd")
const _NpcController := preload("res://scripts/npcs/npc_controller.gd")
const _ShopService := preload("res://scripts/economy/shop_service.gd")


static func run_all() -> Dictionary:
	var passed: int = 0
	var failed: int = 0
	var messages: Array[String] = []

	var cases: Array[Callable] = [
		_test_material_library_shaders_exist,
		_test_material_library_caching_and_presets,
		_test_environment_lighting_continuity,
		_test_npc_profiles_and_archetypes,
		_test_dialogue_trees_integrity,
		_test_dialogue_shop_actions_valid,
		_test_npc_schedule_logic,
		_test_npc_schedule_boundaries,
		_test_npc_pool_state_reset,
		_test_shop_service_transactions,
		_test_shop_service_edge_cases_and_serialization,
		_test_shops_reference_valid_items,
	]

	for case_fn: Callable in cases:
		var err_msg: String = str(case_fn.call())
		if err_msg.is_empty():
			passed += 1
		else:
			failed += 1
			messages.append(err_msg)

	return {
		"passed": passed,
		"failed": failed,
		"errors": messages,
	}


static func _test_material_library_shaders_exist() -> String:
	var shader_paths: Array[String] = [
		_MaterialLibrary.SHADER_ROAD_PATH,
		_MaterialLibrary.SHADER_BRICK_PATH,
		_MaterialLibrary.SHADER_PLASTER_PATH,
		_MaterialLibrary.SHADER_SHUTTER_PATH,
	]
	for sp: String in shader_paths:
		if not FileAccess.file_exists(sp):
			return "missing shader file: %s" % sp
	return ""


static func _test_material_library_caching_and_presets() -> String:
	_MaterialLibrary.clear_cache()
	var keys: Array[String] = _MaterialLibrary.get_all_keys()
	if keys.size() < 7:
		return "expected at least 7 material keys, got %d" % keys.size()
	var mat_a: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_CONCRETE_ROAD, false, false)
	var mat_b: Material = _MaterialLibrary.get_material(_MaterialLibrary.KEY_CONCRETE_ROAD, true, false)
	if mat_a != mat_b:
		return "MaterialLibrary failed to reuse cached material instance"
	_MaterialLibrary.apply_quality_preset(true, true)
	return ""


static func _test_npc_profiles_and_archetypes() -> String:
	var doc: Dictionary = _JsonLoader.load_dictionary("res://data/npc_profiles/npcs.json")
	if doc.is_empty():
		return "npcs.json missing or invalid"
	var npcs: Array = doc.get("npcs", []) as Array
	if npcs.size() < 5:
		return "expected at least 5 NPC profiles"

	var required_archetypes: Dictionary = {
		"shopkeeper": false,
		"student": false,
		"teacher": false,
		"pedestrian": false,
		"resident": false,
	}
	var seen_ids: Dictionary = {}
	for raw_n: Variant in npcs:
		var n: Dictionary = raw_n as Dictionary
		var nid: String = str(n.get("id", ""))
		if nid.is_empty() or seen_ids.has(nid):
			return "empty or duplicate NPC id: %s" % nid
		seen_ids[nid] = true
		var arch: String = str(n.get("archetype", ""))
		if required_archetypes.has(arch):
			required_archetypes[arch] = true
		var dlg_path: String = str(n.get("dialogue_path", ""))
		if not FileAccess.file_exists(dlg_path):
			return "NPC %s references missing dialogue %s" % [nid, dlg_path]

	for arch_key: Variant in required_archetypes.keys():
		if not bool(required_archetypes[arch_key]):
			return "missing required NPC archetype: %s" % str(arch_key)
	return ""


static func _test_dialogue_trees_integrity() -> String:
	var doc: Dictionary = _JsonLoader.load_dictionary("res://data/npc_profiles/npcs.json")
	for raw_n: Variant in (doc.get("npcs", []) as Array):
		var n: Dictionary = raw_n as Dictionary
		var dlg_path: String = str(n.get("dialogue_path", ""))
		var dlg: Dictionary = _JsonLoader.load_dictionary(dlg_path)
		var start_id: String = str(dlg.get("start_node", ""))
		var nodes: Dictionary = dlg.get("nodes", {}) as Dictionary
		if not nodes.has(start_id):
			return "dialogue %s missing start_node '%s'" % [dlg_path, start_id]
		for node_key: Variant in nodes.keys():
			var node: Dictionary = nodes[node_key] as Dictionary
			for raw_c: Variant in (node.get("choices", []) as Array):
				var c: Dictionary = raw_c as Dictionary
				var next_id: String = str(c.get("next", ""))
				if not next_id.is_empty() and not nodes.has(next_id):
					return "dialogue %s choice points to missing node '%s'" % [dlg_path, next_id]
	return ""


static func _test_npc_schedule_logic() -> String:
	var sched: Array = [
		{ "start_hour": 7, "end_hour": 21, "mode": "patrol", "offset": [1.0, 2.0] },
		{ "start_hour": 21, "end_hour": 7, "mode": "wait", "offset": [0.0, -1.0] },
	]
	var day_block: Dictionary = _NpcSchedule.evaluate_block(sched, 12)
	if str(day_block["mode"]) != "patrol":
		return "expected patrol at 12:00"
	var night_block: Dictionary = _NpcSchedule.evaluate_block(sched, 23)
	if str(night_block["mode"]) != "wait":
		return "expected wait at 23:00 (overnight wrap)"
	var early_block: Dictionary = _NpcSchedule.evaluate_block(sched, 5)
	if str(early_block["mode"]) != "wait":
		return "expected wait at 05:00 (overnight wrap)"
	return ""


static func _test_shop_service_transactions() -> String:
	var shop: Node = _ShopService.new()
	shop.set("money", 50)
	if not bool(shop.call("buy_item", "item_masala_chai", 15)):
		shop.free()
		return "expected valid purchase to succeed"
	if int(shop.get("money")) != 35:
		shop.free()
		return "expected balance 35 after purchase"
	if int(shop.call("get_item_quantity", "item_masala_chai")) != 1:
		shop.free()
		return "expected owned qty 1 after purchase"
	if bool(shop.call("buy_item", "item_jalebi_box", 60)):
		shop.free()
		return "expected insufficient-funds purchase to fail"
	shop.free()
	return ""


static func _test_shops_reference_valid_items() -> String:
	var items_doc: Dictionary = _JsonLoader.load_dictionary("res://data/items/items.json")
	var valid_items: Dictionary = {}
	for raw_item: Variant in (items_doc.get("items", []) as Array):
		var it: Dictionary = raw_item as Dictionary
		valid_items[str(it.get("id", ""))] = true

	var shops_doc: Dictionary = _JsonLoader.load_dictionary("res://data/locations/shops.json")
	for raw_s: Variant in (shops_doc.get("shops", []) as Array):
		var s: Dictionary = raw_s as Dictionary
		for raw_st: Variant in (s.get("stock", []) as Array):
			var st: Dictionary = raw_st as Dictionary
			var iid: String = str(st.get("item_id", ""))
			if not valid_items.has(iid):
				return "shop %s references unknown item '%s'" % [str(s.get("id", "")), iid]
			var price: int = int(st.get("price", -1))
			if price < 0:
				return "shop %s item '%s' has negative price %d" % [str(s.get("id", "")), iid, price]
	return ""


static func _test_environment_lighting_continuity() -> String:
	var p_dawn_before: Dictionary = _EnvironmentManager.compute_lighting_profile(359)
	var p_dawn_after: Dictionary = _EnvironmentManager.compute_lighting_profile(360)
	if absf(float(p_dawn_before["sun_energy"]) - float(p_dawn_after["sun_energy"])) > 0.02:
		return "dawn transition discontinuity at minute 360"
	var p_dusk_before: Dictionary = _EnvironmentManager.compute_lighting_profile(1169)
	var p_dusk_after: Dictionary = _EnvironmentManager.compute_lighting_profile(1170)
	if absf(float(p_dusk_before["sun_energy"]) - float(p_dusk_after["sun_energy"])) > 0.02:
		return "evening->dusk discontinuity at minute 1170"
	var p_wrap_pos: Dictionary = _EnvironmentManager.compute_lighting_profile(1440 + 480)
	var p_base: Dictionary = _EnvironmentManager.compute_lighting_profile(480)
	if absf(float(p_wrap_pos["sun_energy"]) - float(p_base["sun_energy"])) > 0.001:
		return "lighting profile failed to wrap past 1440 minutes"
	var p_wrap_neg: Dictionary = _EnvironmentManager.compute_lighting_profile(-60)
	var p_2300: Dictionary = _EnvironmentManager.compute_lighting_profile(1380)
	if absf(float(p_wrap_neg["sun_energy"]) - float(p_2300["sun_energy"])) > 0.001:
		return "lighting profile failed to wrap negative minutes"
	return ""


static func _test_dialogue_shop_actions_valid() -> String:
	var shops_doc: Dictionary = _JsonLoader.load_dictionary("res://data/locations/shops.json")
	var valid_shops: Dictionary = {}
	for raw_s: Variant in (shops_doc.get("shops", []) as Array):
		var s: Dictionary = raw_s as Dictionary
		valid_shops[str(s.get("id", ""))] = true

	var npcs_doc: Dictionary = _JsonLoader.load_dictionary("res://data/npc_profiles/npcs.json")
	for raw_n: Variant in (npcs_doc.get("npcs", []) as Array):
		var n: Dictionary = raw_n as Dictionary
		var dlg_path: String = str(n.get("dialogue_path", ""))
		var dlg: Dictionary = _JsonLoader.load_dictionary(dlg_path)
		var nodes: Dictionary = dlg.get("nodes", {}) as Dictionary
		for node_key: Variant in nodes.keys():
			var node: Dictionary = nodes[node_key] as Dictionary
			for raw_c: Variant in (node.get("choices", []) as Array):
				var c: Dictionary = raw_c as Dictionary
				if str(c.get("action", "")) == "open_shop":
					var sid: String = str(c.get("shop_id", ""))
					if not valid_shops.has(sid):
						return "dialogue %s open_shop references unknown shop '%s'" % [dlg_path, sid]
	return ""


static func _test_npc_schedule_boundaries() -> String:
	var sched: Array = [
		"invalid_entry",
		{ "start_hour": 6, "end_hour": 22, "mode": "idle", "offset": [0.0, 0.0] },
		{ "start_hour": 22, "end_hour": 6, "mode": "wait", "offset": [0.0, -2.0] },
	]
	if str(_NpcSchedule.evaluate_block(sched, 6)["mode"]) != "idle":
		return "expected idle at inclusive start hour 6"
	if str(_NpcSchedule.evaluate_block(sched, 21)["mode"]) != "idle":
		return "expected idle at hour 21"
	if str(_NpcSchedule.evaluate_block(sched, 22)["mode"]) != "wait":
		return "expected wait at inclusive overnight start hour 22"
	if str(_NpcSchedule.evaluate_block(sched, 0)["mode"]) != "wait":
		return "expected wait at midnight hour 0"
	if str(_NpcSchedule.evaluate_block(sched, 24)["mode"]) != "wait":
		return "expected hour 24 to wrap to midnight wait"
	if str(_NpcSchedule.evaluate_block(sched, -1)["mode"]) != "wait":
		return "expected hour -1 to wrap to 23 wait"
	if str(_NpcSchedule.evaluate_block([], 12)["mode"]) != "idle":
		return "expected empty schedule fallback to idle"
	return ""


static func _test_npc_pool_state_reset() -> String:
	var npc: CharacterBody3D = _NpcController.new()
	var profile: Dictionary = {
		"id": "npc_test",
		"name": "Test NPC",
		"archetype": "resident",
		"home_chunk": [0, 0],
		"schedule": [{ "start_hour": 0, "end_hour": 24, "mode": "idle", "offset": [0.0, 0.0] }],
		"patrol_offsets": [],
		"appearance": {},
	}
	npc.call("activate_from_profile", profile, Vector3.ZERO, 10, null)
	npc.call("begin_talk", Vector3(2.0, 0.0, 2.0))
	npc.call("deactivate_to_pool")
	if int(npc.get("current_state")) != _NpcController.NpcState.IDLE:
		npc.free()
		return "expected deactivate_to_pool to reset current_state to IDLE"
	if npc.collision_layer != 0 or npc.collision_mask != 0:
		npc.free()
		return "expected pooled NPC collision_layer/mask to be disabled"

	npc.call("activate_from_profile", profile, Vector3(1.0, 0.0, 1.0), 10, null)
	if npc.collision_layer != 4 or npc.collision_mask != 1:
		npc.free()
		return "expected reactivated NPC collision_layer=4, mask=1"
	if int(npc.get("current_state")) == _NpcController.NpcState.TALK:
		npc.free()
		return "reactivated NPC remained stuck in TALK state"
	npc.free()
	return ""


static func _test_shop_service_edge_cases_and_serialization() -> String:
	var shop: Node = _ShopService.new()
	shop.set("money", 40)
	if bool(shop.call("buy_item", "", 10)):
		shop.free()
		return "empty item_id should fail"
	if bool(shop.call("buy_item", "item_samosa", -5)):
		shop.free()
		return "negative price should fail"
	if not bool(shop.call("buy_item", "item_samosa", 0)):
		shop.free()
		return "zero-price promotional item should succeed"
	if not bool(shop.call("buy_item", "item_samosa", 12)):
		shop.free()
		return "second valid purchase should succeed"
	if int(shop.call("get_item_quantity", "item_samosa")) != 2:
		shop.free()
		return "expected cumulative qty 2"

	var snap: Dictionary = shop.call("to_dict") as Dictionary
	var restored: Node = _ShopService.new()
	restored.call("from_dict", snap)
	if int(restored.get("money")) != 28 or int(restored.call("get_item_quantity", "item_samosa")) != 2:
		shop.free()
		restored.free()
		return "ShopService to_dict/from_dict round-trip mismatch"

	restored.call("from_dict", { "money": -99, "inventory": { "item_x": -2, "item_ok": 3, "": 4 } })
	if int(restored.get("money")) != 0:
		shop.free()
		restored.free()
		return "negative saved money should clamp to 0"
	if int(restored.call("get_item_quantity", "item_x")) != 0 or int(restored.call("get_item_quantity", "item_ok")) != 3:
		shop.free()
		restored.free()
		return "malformed inventory entries were not sanitized"

	shop.free()
	restored.free()
	return ""
