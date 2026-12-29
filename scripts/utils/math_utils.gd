# MathUtils — Pure chunk-grid coordinate, ring, and hysteresis helpers.
# Centered convention: chunk (0, 0) spans [-half, +half] on X and Z so (0, 0, 0) is the bazaar center.
# Supports arbitrary negative or positive chunk coordinates with no hard-coded grid bounds.
class_name MathUtils
extends RefCounted


static func world_to_chunk(world_pos: Vector3, chunk_size: float) -> Vector2i:
	var half: float = chunk_size * 0.5
	var cx: int = floori((world_pos.x + half) / chunk_size)
	var cz: int = floori((world_pos.z + half) / chunk_size)
	return Vector2i(cx, cz)


static func chunk_to_world_center(coord: Vector2i, chunk_size: float) -> Vector3:
	return Vector3(float(coord.x) * chunk_size, 0.0, float(coord.y) * chunk_size)


static func chunk_key(coord: Vector2i) -> String:
	return "%d_%d" % [coord.x, coord.y]


static func chebyshev_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func manhattan_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func get_ring_coords(center: Vector2i, radius: int, use_manhattan_cap: bool = false) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var clamped_r: int = maxi(radius, 0)
	for dz: int in range(-clamped_r, clamped_r + 1):
		for dx: int in range(-clamped_r, clamped_r + 1):
			var candidate: Vector2i = Vector2i(center.x + dx, center.y + dz)
			if use_manhattan_cap and manhattan_distance(center, candidate) > clamped_r:
				continue
			result.append(candidate)
	return result


static func sort_coords_by_distance(coords: Array[Vector2i], center: Vector2i) -> Array[Vector2i]:
	var copy: Array[Vector2i] = coords.duplicate()
	copy.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = (a.x - center.x) * (a.x - center.x) + (a.y - center.y) * (a.y - center.y)
		var db: int = (b.x - center.x) * (b.x - center.x) + (b.y - center.y) * (b.y - center.y)
		return da < db
	)
	return copy


static func is_beyond_unload_hysteresis(
	player_world_pos: Vector3,
	chunk_coord: Vector2i,
	chunk_size: float,
	active_radius: int,
	hysteresis_margin: float
) -> bool:
	var half: float = chunk_size * 0.5
	var center: Vector3 = chunk_to_world_center(chunk_coord, chunk_size)
	var dx: float = maxf(absf(player_world_pos.x - center.x) - half, 0.0)
	var dz: float = maxf(absf(player_world_pos.z - center.z) - half, 0.0)
	var max_edge_dist: float = maxf(dx, dz)
	var threshold: float = maxf(float(active_radius) * chunk_size, 0.0) + hysteresis_margin
	return max_edge_dist > threshold
