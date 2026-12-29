# TimeOfDay — Lightweight integer-minute town clock driving sun rotation & future NPC schedules.
# Dependencies: EventBus only. Zero heavy dynamic GI or volumetric cost.
class_name TimeOfDay
extends Node

const MINUTES_PER_DAY: int = 1440

@export var sun_light_path: NodePath
@export var start_minutes: int = 480 # 08:00 AM
@export var game_minutes_per_real_second: float = 0.5
@export var paused: bool = false

var total_minutes: int = 480
var day_count: int = 1

var _accum_seconds: float = 0.0
var _sun_light: DirectionalLight3D = null


func _ready() -> void:
	total_minutes = posmod(start_minutes, MINUTES_PER_DAY)
	if not sun_light_path.is_empty():
		_sun_light = get_node_or_null(sun_light_path) as DirectionalLight3D
	_update_sun_angle()
	call_deferred("_emit_initial_time")


func _emit_initial_time() -> void:
	EventBus.world_time_changed.emit(total_minutes, get_hour(), get_minute())


func _process(delta: float) -> void:
	if paused or game_minutes_per_real_second <= 0.0:
		return

	_accum_seconds += delta * game_minutes_per_real_second
	if _accum_seconds >= 1.0:
		var whole_minutes: int = int(floor(_accum_seconds))
		_accum_seconds -= float(whole_minutes)
		advance_minutes(whole_minutes)


func advance_minutes(amount: int) -> void:
	var new_total: int = total_minutes + amount
	while new_total >= MINUTES_PER_DAY:
		new_total -= MINUTES_PER_DAY
		day_count += 1
	while new_total < 0:
		new_total += MINUTES_PER_DAY
		day_count = maxi(1, day_count - 1)

	total_minutes = new_total
	_update_sun_angle()
	EventBus.world_time_changed.emit(total_minutes, get_hour(), get_minute())


func set_time(minutes: int, day: int = 1) -> void:
	total_minutes = posmod(minutes, MINUTES_PER_DAY)
	day_count = maxi(1, day)
	_accum_seconds = 0.0
	_update_sun_angle()
	EventBus.world_time_changed.emit(total_minutes, get_hour(), get_minute())


func get_hour() -> int:
	return int(total_minutes / 60)


func get_minute() -> int:
	return total_minutes % 60


func _update_sun_angle() -> void:
	if _sun_light == null:
		return
	# Map 06:00 (360) -> low east, 12:00 (720) -> high overhead, 18:00 (1080) -> low west.
	var day_progress: float = float(total_minutes - 360) / 720.0
	var pitch_deg: float = clampf(sin(clampf(day_progress, 0.0, 1.0) * PI) * 62.0 + 14.0, 14.0, 76.0)
	var yaw_deg: float = lerpf(-135.0, -45.0, clampf(day_progress, 0.0, 1.0))
	_sun_light.rotation_degrees = Vector3(-pitch_deg, yaw_deg, 0.0)
