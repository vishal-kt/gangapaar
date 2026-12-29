# DustEffectController — Applies Low/Medium density & visibility toggles to lightweight outdoor dust motes.
class_name DustEffectController
extends CPUParticles3D


func _ready() -> void:
	EventBus.settings_changed.connect(_on_settings_changed)
	_apply_settings()


func _exit_tree() -> void:
	if EventBus.settings_changed.is_connected(_on_settings_changed):
		EventBus.settings_changed.disconnect(_on_settings_changed)


func _on_settings_changed(setting_key: StringName) -> void:
	if setting_key == &"graphics_tier" or setting_key == &"dust_particles":
		_apply_settings()


func _apply_settings() -> void:
	var count: int = SettingsManager.get_dust_particle_amount()
	if count <= 0:
		emitting = false
		visible = false
	else:
		amount = count
		visible = true
		emitting = true
