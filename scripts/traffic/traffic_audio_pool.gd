# TrafficAudioPool — Shared bounded audio pool (max 2 AudioStreamPlayer3D voices) for AI traffic.
# Reuses AudioManager.BUS_SFX and ProceduralSfx 'engine_idle'. Zero per-vehicle audio nodes.
class_name TrafficAudioPool
extends Node

const MAX_VOICES: int = 2
const AUDIBLE_RADIUS_M: float = 28.0
const UNIT_SIZE_M: float = 5.0

var _voices: Array[AudioStreamPlayer3D] = []
var _audio_ready: bool = false
var _muted_or_paused: bool = false
var _active_voice_count: int = 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream: AudioStream = AudioManager.get_stream("engine_idle")
	if stream == null:
		return
	for i: int in range(MAX_VOICES):
		var p: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p.name = "TrafficVoice_%d" % i
		p.bus = AudioManager.BUS_SFX
		p.stream = stream
		p.unit_size = UNIT_SIZE_M
		p.max_distance = AUDIBLE_RADIUS_M
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.volume_db = -10.0
		p.autoplay = false
		add_child(p)
		_voices.append(p)
	_audio_ready = true


func _exit_tree() -> void:
	stop_all()


func get_max_voices() -> int:
	return MAX_VOICES


func get_active_voice_count() -> int:
	return _active_voice_count


func set_suspended(suspended: bool) -> void:
	_muted_or_paused = suspended
	if _muted_or_paused:
		stop_all()


func stop_all() -> void:
	_active_voice_count = 0
	for p: AudioStreamPlayer3D in _voices:
		if is_instance_valid(p) and p.playing:
			p.stop()


func update_nearest_vehicles(player_pos: Vector3, active_vehicles: Array[TrafficVehicleBase]) -> void:
	if _muted_or_paused or SettingsManager.audio_muted or active_vehicles.is_empty():
		stop_all()
		return

	var moving: Array[TrafficVehicleBase] = []
	for v: TrafficVehicleBase in active_vehicles:
		if v == null or not is_instance_valid(v) or not v.is_active:
			continue
		if v.current_speed_mps < 0.4:
			continue
		var d: float = TrafficVehicleMath.horizontal_distance(v.position, player_pos)
		if d <= AUDIBLE_RADIUS_M:
			moving.append(v)

	moving.sort_custom(func(a: TrafficVehicleBase, b: TrafficVehicleBase) -> bool:
		return TrafficVehicleMath.horizontal_distance(a.position, player_pos) < TrafficVehicleMath.horizontal_distance(b.position, player_pos)
	)

	var desired: int = mini(MAX_VOICES, moving.size())
	_active_voice_count = desired
	if not _audio_ready:
		return

	for i: int in range(_voices.size()):
		var p: AudioStreamPlayer3D = _voices[i]
		if not is_instance_valid(p):
			continue
		if i < desired:
			var veh: TrafficVehicleBase = moving[i]
			p.global_position = veh.global_position if veh.is_inside_tree() else veh.position
			var ratio: float = clampf(veh.current_speed_mps / maxf(1.0, veh.vehicle_data.max_speed_mps), 0.0, 1.0)
			p.pitch_scale = lerpf(0.85, 1.32, ratio) if veh.get_vehicle_category() == "motorcycle" else lerpf(0.70, 1.05, ratio)
			if not p.playing:
				p.play()
		elif p.playing:
			p.stop()
