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
