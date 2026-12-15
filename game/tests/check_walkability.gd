extends SceneTree

const Generator = preload("res://world_generator.gd")
const Terrain = preload("res://terrain_generator.gd")
const Town = preload("res://region17_town.gd")
const Wildlife = preload("res://region_wildlife.gd")

var land_queries := 0

func sample_land(point: Vector2, terrain: Terrain) -> bool:
	land_queries += 1
	return terrain.is_land_tile(Vector2i(point.floor()))

func _initialize() -> void:
	var world: Dictionary = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var terrain := Terrain.new(world)
	var town := Town.from_world(world, terrain) as Town
	if not terrain.has_method("is_land_tile"):
		printerr("FAIL: simulation lacks a land-only tile query")
		quit(1)
		return
	# Compare the cheap test against actual drawn terrain at shores, stream banks and inland.
	for origin in [Vector2i(24640, 85635), Vector2i(24705, 85275), Vector2i(24514, 85416), Vector2i(24625, 84590), Vector2i.ZERO]:
		var tiles := terrain.generate_area(origin, Vector2i(64, 64))
		for y in 64:
			for x in 64:
				var point: Vector2i = origin + Vector2i(x, y)
				if terrain.is_land_tile(point) != (tiles[y * 64 + x] >= Terrain.Ground.BEACH * Terrain.VARIANTS):
					printerr("FAIL: water mismatch at ", point)
					quit(1)
					return
	var random := RandomNumberGenerator.new()
	random.seed = 41723
	var points := PackedVector2Array([Town.GATE, Town.GATE + Vector2(3, 0), Town.NORTH_GATE, Town.BLACK_NORTH_GATE, Town.BLACK_SOUTH_GATE])
	for city in town.city_areas:
		for i in 1500:
			points.append(city.position + Vector2(random.randf(), random.randf()) * city.size * 1.5 - Vector2(15, 15))
	for building in town.buildings:
		points.append(building.footprint.position)
		points.append(building.footprint.end)
	for section in town.walls:
		points.append(section[0])
		points.append(section[0].lerp(section[1], 0.5))
	for point in points:
		for margin: float in [0.0, 0.22, 0.67, 2.8, 6.0]:
			var building := -1
			for i in town.buildings.size():
				if town.buildings[i].footprint.grow(margin).has_point(point):
					building = i
					break
			var wall := false
			var reach := Town.WALL_THICKNESS * 0.5 + margin
			for section in town.walls:
				var nearest := Geometry2D.get_closest_point_to_segment(point, section[0], section[1])
				if nearest.distance_squared_to(point) <= reach * reach:
					wall = true
					break
			if town.wall_at(point, margin) != wall or town.building_at(point, margin) != building:
				printerr("FAIL: collision mismatch at ", point, " margin ", margin)
				quit(1)
				return
	# A day's roaming across the starting packs visits about 32k different tiles.
	var wildlife := Wildlife.new()
	var bounds := Rect2(24500, 85000, 400, 400)
	var region := PackedVector2Array([bounds.position, Vector2(24900, 85000), bounds.end, Vector2(24500, 85400)])
	wildlife.setup(region, sample_land.bind(terrain), PackedVector2Array([bounds.get_center()]), 41723)
	for pass_index in 2:
		land_queries = 0
		for i in 32000:
			wildlife._walkable(bounds.position + Vector2(i % 200, floori(i / 200.0)))
		if pass_index == 1 and land_queries > 0:
			printerr("FAIL: repeated wildlife route recomputed ", land_queries, " terrain samples")
			quit(1)
			return
	# Fill the ring and evict one block. The newest sample must survive.
	wildlife._clear_terrain_cache()
	for i in Wildlife.CACHE_BLOCKS - 1:
		wildlife._walkable(Vector2(-1 - i * Wildlife.BLOCK_SIDE, -1))
	wildlife._walkable(bounds.get_center())
	wildlife._walkable(Vector2(-1, -1000))
	land_queries = 0
	wildlife._walkable(bounds.get_center())
	if land_queries != 0 or wildlife._walkable_blocks.size() != Wildlife.CACHE_BLOCKS:
		printerr("FAIL: terrain cache evicted a recent sample or grew past its limit")
		quit(1)
		return
	print("PASS: terrain, walls, gate openings, buildings and cached wildlife routes")
	quit()
