extends RefCounted

const CHUNK_SIZE := 64
const METERS_PER_TILE := 1
const VARIANTS := 8
enum Ground { DEEP_WATER, SHALLOW_WATER, BEACH, SNOW, HIGHLANDS, FOREST, BAMBOO, PLAINS, STEPPE, DESERT, KARST, WETLANDS, TROPICS, WET_SAND, ICE, GLACIER, FROST_ROAD, WINTER_PLAZA, SPRING, SNOW_PINES, SNOW_RIDGE }
enum Feature { TREE, BAMBOO, ROCK, REEDS, PALM, FIR, BIRCH, PINE }

const WorldData = preload("res://world_data.gd")
const RegionStreams = preload("res://region17_streams.gd")
const BIOME_GROUND := {
	"snow": Ground.SNOW, "highlands": Ground.HIGHLANDS, "forest": Ground.FOREST,
	"bamboo": Ground.BAMBOO, "plains": Ground.PLAINS, "steppe": Ground.STEPPE,
	"desert": Ground.DESERT, "karst": Ground.KARST, "wetlands": Ground.WETLANDS,
	"tropics": Ground.TROPICS,
}
const SHORE_WARP := 13.0
const SHOAL := 20.0
const BEACH_WIDTH := 10.0
const WET_SAND_WIDTH := 2.5
const REGION_EDGE_TOLERANCE := 0.1

var coast := PackedVector2Array()
var regions: Array[Dictionary] = []
var shore_segments: Array[Rect2] = []
var terrain_noise := FastNoiseLite.new()
var detail_noise := FastNoiseLite.new()
var streams: RegionStreams
const Winter = preload("res://winter_land.gd")
var provinces := {}
const Sands = preload("res://sand_land.gd")
const Lake=preload("res://belozerye_land.gd")
var lake:Lake
var sands: Sands
var winter: Winter
var key: int

func _init(world: Dictionary) -> void:
	key = int(world.seed)
	terrain_noise.seed = key & 0x7fffffff
	terrain_noise.frequency = 0.024
	detail_noise.seed = (key ^ 0x119828) & 0x7fffffff
	detail_noise.frequency = 0.075
	coast = points_in_meters(world.coast)
	for index in coast.size():
		shore_segments.append(Rect2(coast[index], Vector2.ZERO).expand(coast[(index + 1) % coast.size()]).grow(0.01))
	for region in world.regions:
		var polygon := points_in_meters(region.polygon)
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for vertex in polygon:
			bounds = bounds.expand(vertex)
		regions.append({"points": polygon, "bounds": bounds, "ground": BIOME_GROUND[region.biome]})
		if key == 41723 and int(region.id) == Winter.ID and region.biome == "snow":
			winter = Winter.new(polygon)
			provinces[Winter.ID] = winter
		if key==41723 and int(region.id)==Lake.ID and region.biome=="forest":
			lake=Lake.new(polygon)
			provinces[Lake.ID]=lake
		if key == 41723 and int(region.id) == Sands.ID and region.biome == "desert":
			sands = Sands.new(polygon)
			provinces[Sands.ID] = sands
		if str(world.seed) == RegionStreams.WORLD_SEED and int(region.id) == RegionStreams.REGION_ID:
			streams = RegionStreams.new(detail_noise)

func generate_chunk(coordinate: Vector2i) -> PackedByteArray:
	return generate_area(coordinate * CHUNK_SIZE, Vector2i(CHUNK_SIZE, CHUNK_SIZE))

func warped_point(point: Vector2, land_noise: float) -> Vector2:
	return point + Vector2(land_noise, terrain_noise.get_noise_2d(point.y + 71.0, point.x)) * SHORE_WARP

# Sand, shoals and colour variants do not change which side of the waterline a tile is on.
func is_land_tile(tile: Vector2i) -> bool:
	var point := Vector2(tile) + Vector2(0.5, 0.5)
	var warped := warped_point(point, terrain_noise.get_noise_2dv(point))
	if ground_at(warped, regions) < Ground.BEACH:
		return false
	if lake!=null and lake.bounds.has_point(point) and lake.surface(point,terrain_noise.get_noise_2dv(point))=="lake":
		return false
	if streams == null or not streams.bounds.has_point(point):
		return true
	var nearby := streams.segments_near(Rect2(Vector2(tile), Vector2.ONE))
	return nearby.is_empty() or streams.edge_distance(point, nearby) >= 0.0

func generate_area(origin: Vector2i, dimensions: Vector2i) -> PackedByteArray:
	var area := Rect2(Vector2(origin), Vector2(dimensions))
	var bounds := area.grow(SHORE_WARP + SHOAL)
	var river_segments: Array[RegionStreams.Segment] = []
	if streams != null:
		river_segments = streams.segments_near(area)
	var nearby_regions: Array[Dictionary] = []
	for region in regions:
		if bounds.intersects(region.bounds):
			nearby_regions.append(region)
	var shoreline := PackedInt32Array()
	for index in shore_segments.size():
		if bounds.intersects(shore_segments[index]):
			shoreline.append(index)
	var cells := PackedByteArray()
	cells.resize(dimensions.x * dimensions.y)
	for y in dimensions.y:
		for x in dimensions.x:
			var tile := origin + Vector2i(x, y)
			var point := Vector2(tile) + Vector2(0.5, 0.5)
			var land_noise := terrain_noise.get_noise_2dv(point)
			var warped := warped_point(point, land_noise)
			var ground := ground_at(warped, nearby_regions)
			var beach := SHOAL if ground == Ground.DEEP_WATER else BEACH_WIDTH
			var distance := beach * beach
			for edge in shoreline:
				var closest := Geometry2D.get_closest_point_to_segment(warped, coast[edge], coast[(edge + 1) % coast.size()])
				distance = minf(distance, closest.distance_squared_to(warped))
			if distance < beach * beach:
				if ground == Ground.DEEP_WATER:
					ground = Ground.SHALLOW_WATER
				else:
					ground = Ground.WET_SAND if distance < WET_SAND_WIDTH * WET_SAND_WIDTH else Ground.BEACH
			if ground >= Ground.BEACH and not river_segments.is_empty():
				var edge := streams.edge_distance(point, river_segments)
				if edge < 0.0:
					ground = Ground.SHALLOW_WATER
				elif edge < RegionStreams.WET_BANK_WIDTH:
					ground = Ground.WET_SAND
				elif edge < RegionStreams.BANK_WIDTH and ground != Ground.WET_SAND:
					ground = Ground.BEACH
			if ground == Ground.SNOW and winter != null and winter.bounds.has_point(point):
				match winter.surface(point, land_noise):
					"river","lake": ground = Ground.ICE
					"glacier": ground = Ground.GLACIER
					"road": ground = Ground.FROST_ROAD
					"town","ruin","mine": ground = Ground.WINTER_PLAZA
					"spring": ground = Ground.SPRING
					"forest": ground = Ground.SNOW_PINES
					"peak","cave": ground = Ground.SNOW_RIDGE
			if ground==Ground.FOREST and lake!=null and lake.bounds.has_point(point):
				match lake.surface(point,land_noise):
					"lake": ground=Ground.SHALLOW_WATER
					"town","ruin": ground=Ground.STEPPE
					"road": ground=Ground.BEACH
			if ground == Ground.DESERT and sands != null and sands.bounds.has_point(point):
				match sands.surface(point, land_noise):
					"spring": ground = Ground.SPRING
					"oasis": ground = Ground.PLAINS
					"dune","mine": ground = Ground.HIGHLANDS
					"town","ruin": ground = Ground.STEPPE
					"road": ground = Ground.BEACH
			var tone := clampi(floori(2.0 + land_noise * 3.2 + detail_noise.get_noise_2dv(point) * 1.1), 0, 3)
			var variant := tone * 2 + (tile_hash(tile) & 1)
			cells[y * dimensions.x + x] = ground * VARIANTS + variant
	return cells

func river_at(point: Vector2, margin: float = 0.0) -> bool:
	return streams != null and streams.bank_contains(point, margin)

func river_crossed(from: Vector2, to: Vector2) -> bool:
	return streams != null and from.is_finite() and to.is_finite() and streams.water_crossed(from, to)

func ground_at(point: Vector2, nearby_regions: Array[Dictionary]) -> int:
	for region in nearby_regions:
		if region.bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, region.points):
			return region.ground
	# Independently clipped region polygons can differ by millimeters on a shared edge.
	if nearby_regions.is_empty() or not Geometry2D.is_point_in_polygon(point, coast):
		return Ground.DEEP_WATER
	var result := Ground.DEEP_WATER
	var best := REGION_EDGE_TOLERANCE * REGION_EDGE_TOLERANCE
	for region in nearby_regions:
		if not region.bounds.grow(REGION_EDGE_TOLERANCE).has_point(point):
			continue
		var polygon: PackedVector2Array = region.points
		for i in polygon.size():
			var closest := Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()])
			var distance := closest.distance_squared_to(point)
			if distance < best:
				best = distance
				result = region.ground
	return result

func feature_at(tile: Vector2i, ground: int) -> int:
	var random := (tile_hash(tile) >> 3) & 255
	if random > 23:
		return -1
	var cover := terrain_noise.get_noise_2d(tile.x + 583.0, tile.y + 172.0)
	match ground:
		Ground.TROPICS: return Feature.PALM if cover > -0.14 else -1
		Ground.FOREST:
			if cover<=-0.15:
				return -1
			if lake!=null and lake.contains(Vector2(tile)):
				if Vector2(tile).distance_squared_to(Lake.BIRCH)<690*690: return Feature.BIRCH
				if Vector2(tile).distance_squared_to(Lake.PINES)<490*490: return Feature.PINE
				return Feature.BIRCH if terrain_noise.get_noise_2dv(Vector2(tile)*0.27)>0 else Feature.PINE
			return Feature.TREE
		Ground.BAMBOO: return Feature.BAMBOO if cover > -0.19 else -1
		Ground.WETLANDS: return Feature.REEDS if cover > -0.08 else -1
		Ground.HIGHLANDS, Ground.KARST: return Feature.ROCK if cover > 0.07 else -1
		Ground.PLAINS, Ground.STEPPE: return Feature.REEDS if random < 7 and cover > 0.07 else -1
		Ground.SNOW_PINES: return Feature.FIR
		Ground.SNOW_RIDGE: return Feature.ROCK
		Ground.SNOW:
			if winter != null and winter.bounds.has_point(Vector2(tile)) and cover > 0.21:
				return Feature.FIR
			return Feature.ROCK if random < 4 and cover > 0.09 else -1
		Ground.DESERT: return Feature.ROCK if random < 4 and cover > 0.09 else -1
	return -1

func tile_hash(tile: Vector2i) -> int:
	return hash(Vector3i(tile.x, tile.y, key & 0x7fffffff))

func coastal_preview() -> Vector2i:
	var target := Vector2(75000, 77000)
	var nearest := coast[0]
	for index in coast.size():
		var point := Geometry2D.get_closest_point_to_segment(target, coast[index], coast[(index + 1) % coast.size()])
		if point.distance_squared_to(target) < nearest.distance_squared_to(target):
			nearest = point
	return Vector2i(nearest.move_toward(Vector2(50000, 50000), 12.0))

static func chunk_coordinate(tile: Vector2i) -> Vector2i:
	return Vector2i(floori(float(tile.x) / CHUNK_SIZE), floori(float(tile.y) / CHUNK_SIZE))

static func points_in_meters(raw: Array) -> PackedVector2Array:
	var result := WorldData.decode_points(raw)
	for index in result.size():
		result[index] *= 1000.0
	return result
