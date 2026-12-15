extends RefCounted

const WORLD_SEED := "41723"
const REGION_ID := 17
const WET_BANK_WIDTH := 1.15
const BANK_WIDTH := 2.45
const BANK_VARIATION := 0.8
const TILE_CENTER := Vector2(0.5, 0.5)
# The third coordinate is the channel's half-width in meters.
const PROFILES := [
	[
		Vector3(24582.5, 85416.5, 1.1), Vector3(24551.5, 85421.5, 2.2),
		Vector3(24534.5, 85439.5, 2.7), Vector3(24516.5, 85465.5, 2.5),
		Vector3(24518.5, 85483.5, 2.4), Vector3(24524.5, 85496.5, 2.8),
		Vector3(24516.5, 85511.5, 3.2), Vector3(24499.5, 85517.5, 3.6),
		Vector3(24487.5, 85529.5, 4.0), Vector3(24470.5, 85543.5, 4.0),
	],
	[
		Vector3(24732.5, 85260.5, 1.0), Vector3(24728.5, 85281.5, 1.8),
		Vector3(24735.5, 85302.5, 2.3), Vector3(24727.5, 85321.5, 2.1),
		Vector3(24739.5, 85345.5, 2.8), Vector3(24733.5, 85368.5, 2.6),
		Vector3(24746.5, 85389.5, 2.5), Vector3(24737.5, 85412.5, 2.2),
		Vector3(24749.5, 85439.5, 2.9), Vector3(24760.5, 85458.5, 2.7),
		Vector3(24767.5, 85482.5, 2.3), Vector3(24777.5, 85502.5, 3.0),
		Vector3(24770.5, 85512.5, 4.3), Vector3(24765.5, 85520.5, 6.1),
	],
]

class Segment:
	var start: Vector2
	var end: Vector2
	var radius_start: float
	var radius_end: float
	var radius_max: float
	var bounds: Rect2
	var axis: Vector2
	var inverse_length_squared: float

	func _init(from: Vector2, to: Vector2, from_radius: float, to_radius: float) -> void:
		start = from
		end = to
		radius_start = from_radius
		radius_end = to_radius
		radius_max = maxf(from_radius, to_radius)
		axis = end - start
		inverse_length_squared = 1.0 / axis.length_squared()
		bounds = Rect2(start, Vector2.ZERO).expand(end).grow(radius_max + BANK_WIDTH + BANK_VARIATION)

	func edge_distance(point: Vector2) -> float:
		var offset := point - start
		var t := clampf(offset.dot(axis) * inverse_length_squared, 0.0, 1.0)
		return (offset - axis * t).length() - lerpf(radius_start, radius_end, t)

class Course:
	var segments: Array[Segment] = []
	var centerline := PackedVector2Array()
	var bounds: Rect2

var courses: Array[Course] = []
var bounds := Rect2()
var detour_points := PackedVector2Array()
var noise: FastNoiseLite

func _init(detail_noise: FastNoiseLite) -> void:
	noise = detail_noise
	for profile: Array in PROFILES:
		var course := Course.new()
		var curve := Curve2D.new()
		for i in profile.size():
			var point := planar(profile[i])
			var before := planar(profile[maxi(i - 1, 0)])
			var after := planar(profile[mini(i + 1, profile.size() - 1)])
			var tangent := (after - before) / 6.0
			curve.add_point(point, -tangent, tangent)
			if i % 2 == 0 or i == profile.size() - 1:
				var across: Vector2 = tangent.normalized().orthogonal() * (profile[i].z + BANK_WIDTH + 1.2)
				detour_points.append(point + across)
				detour_points.append(point - across)
		var start := curve.get_point_position(0)
		var end := curve.get_point_position(curve.point_count - 1)
		detour_points.append(start - curve.get_point_out(0).normalized() * (profile[0].z + BANK_WIDTH + 3.0))
		detour_points.append(end - curve.get_point_in(curve.point_count - 1).normalized() * (profile[-1].z + BANK_WIDTH + 3.0))
		course.centerline.append(start)
		for i in range(curve.point_count - 1):
			var steps := ceili(curve.get_point_position(i).distance_to(curve.get_point_position(i + 1)) / 5.0)
			for step in range(1, steps + 1):
				var t0 := float(step - 1) / steps
				var t1 := float(step) / steps
				var section := Segment.new(curve.sample(i, t0), curve.sample(i, t1),
					lerpf(profile[i].z, profile[i + 1].z, t0), lerpf(profile[i].z, profile[i + 1].z, t1))
				course.segments.append(section)
				course.centerline.append(section.end)
				course.bounds = course.bounds.merge(section.bounds) if course.bounds.has_area() else section.bounds
		courses.append(course)
		bounds = bounds.merge(course.bounds) if bounds.has_area() else course.bounds

func segments_near(area: Rect2) -> Array[Segment]:
	var result: Array[Segment] = []
	for course in courses:
		if course.bounds.intersects(area):
			for section in course.segments:
				if section.bounds.intersects(area):
					result.append(section)
	return result

func edge_distance(point: Vector2, nearby: Array[Segment]) -> float:
	var nearest := INF
	for section in nearby:
		if section.bounds.has_point(point):
			nearest = minf(nearest, section.edge_distance(point))
	return nearest - noise.get_noise_2dv(point) * BANK_VARIATION if is_finite(nearest) else nearest

func bank_contains(point: Vector2, margin: float) -> bool:
	var padding := maxf(margin, 0.0) + 0.01
	var nearby := segments_near(Rect2(point, Vector2.ZERO).grow(padding))
	if nearby.is_empty():
		return false
	var threshold := BANK_WIDTH + margin + noise.get_noise_2dv(point) * BANK_VARIATION
	for section in nearby:
		if section.edge_distance(point) <= threshold:
			return true
	return false

func water_crossed(from: Vector2, to: Vector2) -> bool:
	var sweep := Rect2(from, Vector2.ZERO).expand(to).grow(0.72)
	if not bounds.intersects(sweep):
		return false
	var nearby := segments_near(sweep)
	if nearby.is_empty():
		return false
	var length := from.distance_to(to)
	var direction := from.direction_to(to)
	for section in nearby:
		# Only sample the part of the movement segment alongside this patch of water.
		var first := (section.start - from).dot(direction)
		var last := (section.end - from).dot(direction)
		var reach := section.radius_max + BANK_VARIATION + 0.72
		var enter := maxf(0.0, minf(first, last) - reach)
		var leave := minf(length, maxf(first, last) + reach)
		if enter <= leave and crosses_wet_tile(section, from + direction * enter, from + direction * leave):
			return true
	return false

func crosses_wet_tile(section: Segment, from: Vector2, to: Vector2) -> bool:
	var tile := from.floor()
	var last_tile := to.floor()
	var direction := to - from
	var step := direction.sign()
	var crossing := Vector2(INF, INF)
	var interval := Vector2(INF, INF)
	if tile.x != last_tile.x:
		crossing.x = (tile.x + (1.0 if step.x > 0 else 0.0) - from.x) / direction.x
		interval.x = 1.0 / absf(direction.x)
	if tile.y != last_tile.y:
		crossing.y = (tile.y + (1.0 if step.y > 0 else 0.0) - from.y) / direction.y
		interval.y = 1.0 / absf(direction.y)
	# Visit each tile in crossing order, including short visits beside tile corners.
	while true:
		var center := tile + TILE_CENTER
		if section.bounds.has_point(center) and section.edge_distance(center) < noise.get_noise_2dv(center) * BANK_VARIATION:
			return true
		if tile == last_tile:
			return false
		var cross_x := tile.x != last_tile.x and (tile.y == last_tile.y or crossing.x <= crossing.y)
		var cross_y := tile.y != last_tile.y and (tile.x == last_tile.x or crossing.y <= crossing.x)
		if cross_x:
			tile.x += step.x
			crossing.x += interval.x
		if cross_y:
			tile.y += step.y
			crossing.y += interval.y
	return false

static func planar(point: Vector3) -> Vector2:
	return Vector2(point.x, point.y)
