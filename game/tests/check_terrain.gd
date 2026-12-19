extends SceneTree

const World = preload("res://world_generator.gd")
const Terrain = preload("res://terrain_generator.gd")
const Town = preload("res://region17_town.gd")
const Simulation = preload("res://world_simulation.gd")

func _initialize() -> void:
	var map := World.generate(41723)
	var terrain := Terrain.new(map)
	var cold_start := Terrain.new(map)
	var origin := Terrain.chunk_coordinate(terrain.coastal_preview())
	var around := {}
	var seen := {}
	for y in range(-1, 2):
		for x in range(-1, 2):
			var position := origin + Vector2i(x, y)
			var chunk := terrain.generate_chunk(position)
			if chunk.size() != Terrain.CHUNK_SIZE * Terrain.CHUNK_SIZE:
				fail("Every chunk must contain 64 × 64 cells.")
				return
			around[position] = chunk
			for cell in chunk:
				@warning_ignore("integer_division")
				var material := cell / Terrain.VARIANTS
				seen[material] = true
	var reverse := around.keys()
	reverse.reverse()
	for position in reverse:
		if cold_start.generate_chunk(position) != around[position]:
			fail("Chunk data changed with generation order.")
			return
	var sample_origin := origin * Terrain.CHUNK_SIZE + Vector2i(60, 60)
	var sample := terrain.generate_area(sample_origin, Vector2i(8, 8))
	for y in 8:
		for x in 8:
			var tile := sample_origin + Vector2i(x, y)
			var chunk := Terrain.chunk_coordinate(tile)
			var offset := tile - chunk * Terrain.CHUNK_SIZE
			if sample[y * 8 + x] != around[chunk][offset.y * Terrain.CHUNK_SIZE + offset.x]:
				fail("A continuous area and four adjoining chunks disagree at a seam.")
				return
	for material in [Terrain.Ground.DEEP_WATER, Terrain.Ground.SHALLOW_WATER, Terrain.Ground.BEACH]:
		if not seen.has(material):
			fail("The coast preview must contain beach, shoal and open water.")
			return
	if seen.size() <= 3:
		fail("The coast preview must contain land as well as shoreline.")
		return
	for region in map.regions:
		var tile := Vector2i(Vector2(region.center[0], region.center[1]) * 1000.0)
		@warning_ignore("integer_division")
		var ground := terrain.generate_area(tile, Vector2i.ONE)[0] / Terrain.VARIANTS
		if region.id == Terrain.Winter.ID:
			if ground != Terrain.Ground.FROST_ROAD or ground_at(terrain, tile+Vector2i(70,0)) != Terrain.Ground.SNOW:
				fail("The capital square must sit in snow")
				return
		elif ground != Terrain.BIOME_GROUND[region.biome]:
			fail("Terrain at a region center must use its assigned biome.")
			return
	if not check_region_streams(map, terrain):
		return
	print("PASS: deterministic terrain and chunk seams, coastline, 10 biomes, both streams, dry intercity routes and pre-stream saves")
	quit()

func check_region_streams(map: Dictionary, terrain: Terrain) -> bool:
	for center in [Vector2i(24576, 85416), Vector2i(24735, 85302)]:
		if ground_at(terrain, center) != Terrain.Ground.SHALLOW_WATER:
			fail("Both Region 17 streams must have shallow water at their centers.")
			return false
		var sample_origin: Vector2i = center - Vector2i(13, 13)
		var size := Vector2i(27, 27)
		var sample := terrain.generate_area(sample_origin, size)
		var materials := {}
		var chunks := {}
		for y in size.y:
			for x in size.x:
				var tile := sample_origin + Vector2i(x, y)
				var coordinate := Terrain.chunk_coordinate(tile)
				if not chunks.has(coordinate):
					chunks[coordinate] = terrain.generate_chunk(coordinate)
				var offset := tile - coordinate * Terrain.CHUNK_SIZE
				var cell := sample[y * size.x + x]
				if cell != chunks[coordinate][offset.y * Terrain.CHUNK_SIZE + offset.x]:
					fail("A stream bank differed between adjoining chunks and a continuous area.")
					return false
				@warning_ignore("integer_division")
				materials[cell / Terrain.VARIANTS] = true
		for material in [Terrain.Ground.SHALLOW_WATER, Terrain.Ground.WET_SAND, Terrain.Ground.BEACH, Terrain.Ground.PLAINS]:
			if not materials.has(material):
				fail("A stream must grade from shallow water through wet and dry bank to grass.")
				return false
	var town := Town.from_world(map, terrain) as Town
	for i in range(1, town.intercity_road.size()):
		if not segment_is_dry(terrain, town.intercity_road[i - 1], town.intercity_road[i]):
			fail("The streams must leave the intercity road passable.")
			return false
	var crossings := [
		[Vector2(24500, 85474.5), Vector2(24536, 85474.5)],
		[Vector2(24721, 85302.5), Vector2(24750, 85302.5)],
	]
	for banks: Array in crossings:
		if segment_is_dry(terrain, banks[0], banks[1]):
			fail("The off-road test route must cross a wet channel.")
			return false
		if not route_is_dry(terrain, banks[0], banks[1], town.ridge_detour(banks[0], banks[1])):
			fail("Residents must find a dry roundabout path to either opposite bank.")
			return false
	return check_pre_stream_save(map, terrain, crossings[1][0], crossings[1][1])

func check_pre_stream_save(map: Dictionary, terrain: Terrain, west: Vector2, east: Vector2) -> bool:
	var simulation := Simulation.new()
	simulation.load_map(map)
	simulation.hero_point = Vector2(24765.5, 85520.5)
	var resident = simulation.residents[0]
	resident.point = west
	resident.room = -1
	resident.path = PackedVector2Array([east])
	resident.path_index = 0
	var stranded_resident = simulation.residents[1]
	stranded_resident.point = Vector2(24551.5, 85421.5)
	stranded_resident.room = -1
	stranded_resident.path.clear()
	stranded_resident.path_index = 0
	var sample_tile := func(tile: Vector2i) -> int: return terrain.generate_area(tile, Vector2i.ONE)[0]
	if simulation.has_solid_ground(simulation.hero_point, sample_tile):
		fail("The old hero position must now be blocked by water.")
		return false
	if not simulation.restore_state(simulation.save_state()):
		fail("The world must restore a save from before the streams were added.")
		return false
	if not simulation.has_solid_ground(simulation.hero_point, sample_tile):
		fail("A hero saved at the stream must resume on solid ground.")
		return false
	if not simulation.has_solid_ground(simulation.residents[1].point, sample_tile):
		fail("A resident saved at the stream must resume on solid ground.")
		return false
	var restored = simulation.residents[0]
	if restored.point != west or not route_is_dry(terrain, west, east, restored.path):
		fail("A resident saved on dry ground must retain their destination and reroute around water.")
		return false
	return true

func route_is_dry(terrain: Terrain, from: Vector2, destination: Vector2, route: PackedVector2Array) -> bool:
	if route.size() < 2 or route[-1] != destination:
		return false
	for point in route:
		if not segment_is_dry(terrain, from, point):
			return false
		from = point
	return true

func segment_is_dry(terrain: Terrain, from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) * 2.0))
	for i in range(steps + 1):
		var point := from.lerp(to, float(i) / steps)
		if ground_at(terrain, Vector2i(point.floor())) < Terrain.Ground.BEACH:
			return false
	return true

func ground_at(terrain: Terrain, tile: Vector2i) -> int:
	@warning_ignore("integer_division")
	return terrain.generate_area(tile, Vector2i.ONE)[0] / Terrain.VARIANTS

func fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
