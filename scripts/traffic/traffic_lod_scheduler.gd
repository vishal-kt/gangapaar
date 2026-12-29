# TrafficLodScheduler — Pure zero-autoload distance simulation & staggered tick scheduler.
# Keeps low-end ~4 GB RAM Android CPU/GPU budgets bounded with zero allocations per frame.
class_name TrafficLodScheduler
extends RefCounted

enum SimBucket {
	NEAR,
	MEDIUM,
	FAR,
}

const NEAR_DIST_M: float = 45.0
const MEDIUM_DIST_M: float = 95.0
const FAR_HYSTERESIS_M: float = 12.0

var _tick_index: int = 0
var _accum_dt: Dictionary = {} # vehicle_id -> float accumulated delta


static func classify_distance(dist_m: float, was_far: bool = false) -> SimBucket:
	if not TrafficVehicleMath.is_finite_float(dist_m) or dist_m < 0.0:
		return SimBucket.NEAR
	if dist_m <= NEAR_DIST_M:
		return SimBucket.NEAR
	var med_limit: float = MEDIUM_DIST_M - FAR_HYSTERESIS_M if was_far else MEDIUM_DIST_M
	if dist_m <= med_limit:
		return SimBucket.MEDIUM
	return SimBucket.FAR


static func should_cast_shadows(tier: String) -> bool:
	return tier == "high"


func advance_frame() -> void:
	_tick_index = (_tick_index + 1) % 600


func consume_step_delta(vehicle_id: String, bucket: SimBucket, raw_delta: float, slot_hash: int) -> float:
	# Returns > 0.0 delta to step this frame, or 0.0 if staggered to next frame.
	if raw_delta <= 0.0 or not TrafficVehicleMath.is_finite_float(raw_delta):
		return 0.0
	var prev_acc: float = float(_accum_dt.get(vehicle_id, 0.0))
	match bucket:
		SimBucket.NEAR:
			_accum_dt.erase(vehicle_id)
			return raw_delta + prev_acc
		SimBucket.MEDIUM:
			if ((_tick_index + absi(slot_hash)) % 2) == 0:
				_accum_dt.erase(vehicle_id)
				return raw_delta + prev_acc
			_accum_dt[vehicle_id] = prev_acc + raw_delta
			return 0.0
		_:
			if ((_tick_index + absi(slot_hash)) % 4) == 0:
				_accum_dt.erase(vehicle_id)
				return raw_delta + prev_acc
			_accum_dt[vehicle_id] = prev_acc + raw_delta
			return 0.0


func forget_vehicle(vehicle_id: String) -> void:
	_accum_dt.erase(vehicle_id)


func clear() -> void:
	_accum_dt.clear()
	_tick_index = 0
