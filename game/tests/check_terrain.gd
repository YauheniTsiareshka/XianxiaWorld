extends SceneTree

const World = preload("res://world_generator.gd")
const Terrain = preload("res://terrain_generator.gd")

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
		if ground != Terrain.BIOME_GROUND[region.biome]:
			fail("Terrain at a region center must use its assigned biome.")
			return
	print("PASS: 64 × 64 chunks, generation order, matched seams, coastline, terrain in all 10 biomes")
	quit()

func fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
