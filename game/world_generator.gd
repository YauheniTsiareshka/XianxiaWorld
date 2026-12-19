extends RefCounted

const WorldData = preload("res://world_data.gd")
const CLIMATE_ANCHORS := {
	"desert": [Vector2(44, 55), Vector2(57, 57)],
	"snow": [Vector2(34, 15), Vector2(59, 15)],
	"highlands": [Vector2(73, 24), Vector2(52, 33)],
	"wetlands": [Vector2(82, 71), Vector2(69, 84)],
	"tropics": [Vector2(38, 84), Vector2(54, 90)],
	"karst": [Vector2(84, 49), Vector2(70, 56)],
	"bamboo": [Vector2(57, 69), Vector2(69, 69)],
	"forest": [Vector2(37, 34), Vector2(81, 35)],
	"steppe": [Vector2(19, 39), Vector2(34, 51)],
	"plains": [Vector2(26, 59), Vector2(40, 70)],
}

static func generate(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var orientation := rng.randf_range(-0.2, 0.2)
	var coast := make_coast(rng)
	var polygons := partition(coast, WorldData.REGION_COUNT, orientation)
	if polygons.size() != WorldData.REGION_COUNT:
		return {}
	var regions: Array[Dictionary] = []
	for polygon in polygons:
		var center := interior_center(polygon)
		regions.append({"center": [center.x, center.y], "polygon": WorldData.encode_points(polygon), "area_km2": polygon_area(polygon)})
	regions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.center[1] + a.center[0] * 0.15 < b.center[1] + b.center[0] * 0.15
	)
	var unassigned := range(regions.size())
	for biome in CLIMATE_ANCHORS:
		for anchor in CLIMATE_ANCHORS[biome]:
			var candidates := unassigned
			if biome == "desert":
				candidates = unassigned.filter(func(index: int) -> bool:
					return not touches_coast(WorldData.decode_points(regions[index].polygon), coast)
				)
				if candidates.is_empty():
					candidates = unassigned
			var nearest: int = candidates[0]
			var best := INF
			for index in candidates:
				var center: Array = regions[index].center
				var distance: float = anchor.distance_squared_to(Vector2(center[0], center[1]))
				if distance < best:
					best = distance
					nearest = index
			regions[nearest]["biome"] = biome
			unassigned.erase(nearest)
	for index in regions.size():
		regions[index]["id"] = index + 1
		if index + 1 == WorldData.CRANE_REGION:
			regions[index]["name"] = WorldData.CRANE_NAME
		elif index + 1 == WorldData.WINTER_REGION and regions[index].biome == "snow":
			regions[index]["name"] = WorldData.WINTER_NAME
		elif index+1==WorldData.LAKE_REGION and regions[index].biome=="forest":
			regions[index]["name"]=WorldData.LAKE_NAME
		elif index + 1 == WorldData.SAND_REGION and regions[index].biome == "desert":
			regions[index]["name"] = WorldData.SAND_NAME
	return {
		"version": WorldData.VERSION, "seed": str(seed_value), "size_km": [100, 100],
		"coast": WorldData.encode_points(coast), "regions": regions,
	}

static func touches_coast(polygon: PackedVector2Array, coast: PackedVector2Array) -> bool:
	for vertex in polygon:
		for index in coast.size():
			var closest := Geometry2D.get_closest_point_to_segment(vertex, coast[index], coast[(index + 1) % coast.size()])
			if vertex.distance_squared_to(closest) < 0.000001:
				return true
	return false

static func make_coast(rng: RandomNumberGenerator) -> PackedVector2Array:
	var phases := Vector4(rng.randf_range(0, TAU), rng.randf_range(0, TAU),
		rng.randf_range(0, TAU), rng.randf_range(0, TAU))
	var pitch := rng.randf_range(-0.35, 0.35)
	var polygon := PackedVector2Array()
	for index in 112:
		var angle := TAU * index / 112.0
		var radius := 1.0 + 0.125 * sin(angle * 3 + phases.x) + 0.068 * sin(angle * 5 + phases.y)
		radius += 0.036 * sin(angle * 9 + phases.z) + 0.014 * sin(angle * 17 + phases.w)
		var offset := Vector2(37 * cos(angle), 37 * sin(angle)).rotated(pitch) * radius
		polygon.append(Vector2(50, 50) + offset)
	return polygon

static func partition(polygon: PackedVector2Array, count: int, rotation: float) -> Array[PackedVector2Array]:
	if count == 1:
		return [polygon]
	@warning_ignore("integer_division")
	var left_count := count / 2
	var desired_area := polygon_area(polygon) * float(left_count) / count
	var directions: Array[Vector3] = []
	for index in 12:
		var axis := Vector2.from_angle(rotation + PI * index / 12.0)
		var extent := projection_extent(polygon, axis)
		directions.append(Vector3(axis.x, axis.y, extent.y - extent.x))
	directions.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	for direction in directions:
		var axis := Vector2(direction.x, direction.y)
		var extent := projection_extent(polygon, axis)
		var low := extent.x
		var high := extent.y
		for iteration in 22:
			var midpoint := (low + high) * 0.5
			var area := 0.0
			for piece in clip_half(polygon, axis, midpoint):
				area += polygon_area(piece)
			if area < desired_area:
				low = midpoint
			else:
				high = midpoint
		var offset := (low + high) * 0.5
		var left := clip_half(polygon, axis, offset)
		var right := clip_half(polygon, -axis, -offset)
		if left.size() != 1 or right.size() != 1:
			continue
		var first := partition(left[0], left_count, rotation + 0.21)
		var second := partition(right[0], count - left_count, rotation - 0.16)
		if first.size() == left_count and second.size() == count - left_count:
			first.append_array(second)
			return first
	return []

static func projection_extent(polygon: PackedVector2Array, axis: Vector2) -> Vector2:
	var extent := Vector2(INF, -INF)
	for point in polygon:
		var projection := point.dot(axis)
		extent.x = minf(extent.x, projection)
		extent.y = maxf(extent.y, projection)
	return extent

static func clip_half(polygon: PackedVector2Array, axis: Vector2, offset: float) -> Array[PackedVector2Array]:
	var edge := axis * offset
	var side := axis.orthogonal() * 200.0
	var far := -axis * 200.0
	return Geometry2D.intersect_polygons(polygon, PackedVector2Array([far - side, edge - side, edge + side, far + side]))

static func polygon_area(polygon: PackedVector2Array) -> float:
	var total := 0.0
	for index in polygon.size():
		total += polygon[index].cross(polygon[(index + 1) % polygon.size()])
	return absf(total * 0.5)

static func interior_center(polygon: PackedVector2Array) -> Vector2:
	var weighted := Vector2.ZERO
	var twice_area := 0.0
	for index in polygon.size():
		var a := polygon[index]
		var b := polygon[(index + 1) % polygon.size()]
		var cross := a.cross(b)
		weighted += (a + b) * cross
		twice_area += cross
	var center := weighted / (3.0 * twice_area)
	if Geometry2D.is_point_in_polygon(center, polygon):
		return center
	var triangles := Geometry2D.triangulate_polygon(polygon)
	var greatest := 0.0
	for index in range(0, triangles.size(), 3):
		var a := polygon[triangles[index]]
		var b := polygon[triangles[index + 1]]
		var c := polygon[triangles[index + 2]]
		var area := absf((b - a).cross(c - a))
		if area > greatest:
			greatest = area
			center = (a + b + c) / 3.0
	return center
