extends SceneTree

const Generator = preload("res://world_generator.gd")
const BIOMES := ["snow", "tropics", "steppe", "desert", "forest", "plains", "bamboo", "wetlands", "highlands", "karst"]

func _initialize() -> void:
	var first := Generator.generate(41723)
	if first.is_empty():
		fail("Generator returned no continent.")
		return
	if first != Generator.generate(41723) or first.get("coast") == Generator.generate(41724).get("coast"):
		fail("A seed must reproduce its geometry; a different seed must change it.")
		return
	for seed_value in [41723, 41724, 41725, 0, -19, 8001] + range(40):
		var message := check_map(Generator.generate(seed_value))
		if not message.is_empty():
			fail("Seed %d: %s" % [seed_value, message])
			return
	print("PASS: 46 seeds, 20 connected equal-area regions, inland deserts, complete land coverage, 10 biomes, reproducible geometry")
	quit()

func check_map(data: Dictionary) -> String:
	if data.get("size_km") != [100, 100] or data.get("regions", []).size() != 20:
		return "Expected a 100 × 100 km map with 20 regions."
	var coast := points(data.coast)
	for point in coast:
		if not Rect2(1, 1, 98, 98).has_point(point):
			return "The coast must have a water margin on every side."
	var land_area := area(coast)
	var total_area := 0.0
	var polygons: Array[PackedVector2Array] = []
	var counts := {}
	for region in data.regions:
		if region.id == 17 and region.get("name") != "Область Журавля":
			return "Region 17 must be named."
		var polygon := points(region.polygon)
		var region_area := area(polygon)
		var center := Vector2(region.center[0], region.center[1])
		if Geometry2D.triangulate_polygon(polygon).is_empty() or not Geometry2D.is_point_in_polygon(center, polygon):
			return "A region must have a simple polygon and an interior label."
		if absf(region_area - land_area / 20) > land_area * 0.00005:
			return "Region area deviates by more than 0.1% from the mean."
		if region.biome == "desert":
			if center.distance_to(Vector2(50, 50)) > 24.0:
				return "Desert regions must lie near the center of the continent."
			for vertex in polygon:
				for index in coast.size():
					var shoreline := Geometry2D.get_closest_point_to_segment(vertex, coast[index], coast[(index + 1) % coast.size()])
					if vertex.distance_to(shoreline) < 0.001:
						return "A desert region must not touch the coast."
		var inside := 0.0
		for clipped in Geometry2D.intersect_polygons(polygon, coast):
			inside += area(clipped)
		if absf(inside - region_area) > 0.003:
			return "A region extends past the coast."
		for other in polygons:
			for overlap in Geometry2D.intersect_polygons(polygon, other):
				if area(overlap) > 0.003:
					return "Two regions overlap."
		polygons.append(polygon)
		total_area += region_area
		counts[region.biome] = counts.get(region.biome, 0) + 1
	if absf(total_area - land_area) > 0.006:
		return "The regions must cover the entire continent."
	for biome in BIOMES:
		if counts.get(biome) != 2:
			return "Every biome must have two regions."
	return ""

func points(raw: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for pair in raw:
		result.append(Vector2(pair[0], pair[1]))
	return result

func area(polygon: PackedVector2Array) -> float:
	var sum := 0.0
	for i in polygon.size():
		sum += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return absf(sum) * 0.5

func fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
