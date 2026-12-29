# EventBus — Autoload singleton for decoupled typed signal communication.
# Strict rule: Zero dependencies on other autoloads, gameplay, or UI nodes.
extends Node

# --- Application & Settings ---
signal game_state_changed(new_state: int, previous_state: int)
signal settings_changed(setting_key: StringName)

# --- Player & Interaction ---
signal player_state_changed(state_name: StringName)
signal player_position_updated(world_position: Vector3, is_grounded: bool)
signal interact_requested()
signal interact_prompt_changed(is_available: bool, prompt_text: String)

# --- Input / Debug ---
signal debug_overlay_toggled(is_visible: bool)

# --- World Streaming & Clock (Phase 2) ---
signal chunk_loaded(chunk_coord: Vector2i, chunk_node: Node3D)
signal chunk_unloading(chunk_coord: Vector2i)
signal player_chunk_changed(new_chunk: Vector2i, previous_chunk: Vector2i)
signal world_time_changed(total_minutes: int, hour: int, minute: int)
signal world_state_flag_changed(flag_id: StringName, value: Variant)
signal landmark_entered(landmark_id: String, display_name: String)

# --- Interaction, NPCs, Dialogue & Shop (Phase 3) ---
signal dialogue_started(npc_id: String, speaker_name: String, speaker_role: String)
signal dialogue_line_changed(text: String, choices: Array)
signal dialogue_ended(npc_id: String)
signal shop_opened(shop_id: String, shop_name: String)
signal shop_closed(shop_id: String)
signal wallet_changed(new_balance: int)
signal npc_spawned(npc_id: String, archetype: String)
signal npc_despawned(npc_id: String)
signal toast_message(message: String)

# --- Save / Load & Menus (Phase 4) ---
signal save_completed(slot: int, is_autosave: bool)
signal save_failed(slot: int, error_code: String, message: String)
signal save_recovered(slot: int, message: String)
signal save_loaded(slot: int, recovered: bool)
signal pause_menu_requested()

# --- Vehicles (Phase 6) ---
signal vehicle_mounted(vehicle_id: String, vehicle_node: Node3D)
signal vehicle_dismounted(vehicle_id: String)
signal vehicle_speed_updated(speed_kmh: int, speed_mps: float, max_mps: float)

