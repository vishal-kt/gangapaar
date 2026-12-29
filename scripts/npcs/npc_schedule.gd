# NpcSchedule — Pure offline schedule evaluator keyed by TimeOfDay hour (0..23).
# Zero autoload dependencies so it is cleanly unit-testable headless.
class_name NpcSchedule
extends RefCounted


static func evaluate_block(schedule: Array, hour: int) -> Dictionary:
	var h: int = posmod(hour, 24)
	for raw_entry: Variant in schedule:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var start_h: int = int(entry.get("start_hour", 0))
		var end_h: int = int(entry.get("end_hour", 24))

		if _hour_in_range(h, start_h, end_h):
			var raw_off: Variant = entry.get("offset", [0.0, 0.0])
			var off_vec: Vector3 = Vector3.ZERO
			if raw_off is Array and (raw_off as Array).size() == 2:
				off_vec = Vector3(float((raw_off as Array)[0]), 0.0, float((raw_off as Array)[1]))
			return {
				"mode": str(entry.get("mode", "idle")),
				"offset": off_vec,
			}

	return {
		"mode": "idle",
		"offset": Vector3.ZERO,
	}


static func _hour_in_range(hour: int, start_h: int, end_h: int) -> bool:
	if start_h == 0 and end_h == 24:
		return true
	if start_h <= end_h:
		return hour >= start_h and hour < end_h
	# Overnight wrap (e.g., 21..7)
	return hour >= start_h or hour < end_h
