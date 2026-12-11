extends RefCounted

static func step_is_clear(from: Vector2, to: Vector2, body: Vector2, clearance: Vector2) -> bool:
	var start := (from - body) / clearance
	var finish := (to - body) / clearance
	if minf(start.x, finish.x) >= 1.0 or maxf(start.x, finish.x) <= -1.0 \
		or minf(start.y, finish.y) >= 1.0 or maxf(start.y, finish.y) <= -1.0:
		return true
	if start.length_squared() < 1.0:
		return start.dot(finish - start) >= 0.0 and finish.length_squared() > start.length_squared()
	var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, start, finish)
	return nearest.length_squared() >= 1.0
