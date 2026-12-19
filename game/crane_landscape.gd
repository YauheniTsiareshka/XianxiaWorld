extends RefCounted

const Town = preload("res://region17_town.gd")
const Terrain = preload("res://terrain_generator.gd")
const Mountains = preload("res://mountain_sites.gd")
const Abilities = preload("res://hero_abilities.gd")
const SHEET := "res://art/crane-landscape.png"
# The first two frames in the scenery palette are the original coastal trees.
enum Art { BAMBOO = 2, MAPLE, WILLOW, ARCH, PAVILION, STELE, REEDS, FLOWERS, LOG }
const SITES := [
	{"name": "Клён у пристани", "point": Vector2(24682, 85655), "art": Art.MAPLE, "width": 5.2},
	{"name": "Беседка южного ветра", "point": Vector2(24684, 85486), "art": Art.PAVILION, "width": 5.9},
	{"name": "Ивовая заводь", "point": Vector2(24753, 85518), "art": Art.WILLOW, "width": 5.7},
	{"name": "Стела журавля", "point": Vector2(24690, 85259), "art": Art.STELE, "width": 2.4},
	{"name": "Багряная роща", "point": Vector2(24553, 85319), "art": Art.MAPLE, "width": 6.1},
	{"name": "Бамбуковая балка", "point": Vector2(24545, 85041), "art": Art.BAMBOO, "width": 4.8},
	{"name": "Арка полумесяца", "point": Vector2(24668, 84768), "art": Art.ARCH, "width": 7.0},
	{"name": "Нефритовая веха", "point": Vector2(24431, 85257), "art": Art.STELE, "width": 2.0},
]

var town: Town
var terrain: Terrain
var chunks := {}
var occupied := {}

func _init(region_town: Town, generator: Terrain) -> void:
	town = region_town
	terrain = generator
	for site in SITES:
		add(site.point, site.art, site.width)
	for site in SITES:
		plant_site(site)
	for tree in town.trees:
		var foot: Vector2 = tree.foot
		if not spaced(foot, 1.6) or town.is_street(foot, tree.width * 0.5) or foot.distance_to(Town.CRIMSON_COURT) < 15:
			continue
		var art: int = tree.art
		var width: float = tree.width
		# Distinct stands instead of changing species at random on every tree.
		var cover := terrain.terrain_noise.get_noise_2dv(foot + Vector2(42, 91))
		if cover > 0.30:
			art = Art.BAMBOO
			width *= 0.77
		elif cover < -0.41:
			art = Art.MAPLE
		add(foot, art, width)
	plant_banks()
	plant_roads()

func spaced(point: Vector2, radius: float) -> bool:
	var key := Vector2i((point / 5.0).floor())
	for y in range(key.y - 1, key.y + 2):
		for x in range(key.x - 1, key.x + 2):
			for other: Vector3 in occupied.get(Vector2i(x, y), []):
				if point.distance_squared_to(Vector2(other.x, other.y)) < (radius + other.z) ** 2:
					return false
	return true

func add(point: Vector2, art: int, width: float) -> void:
	var key := Vector2i((point / 5.0).floor())
	if not occupied.has(key):
		occupied[key] = []
	occupied[key].append(Vector3(point.x, point.y, width * 0.35))
	var cell := Terrain.chunk_coordinate(Vector2i(point))
	if not chunks.has(cell):
		chunks[cell] = []
	chunks[cell].append({"foot": point, "art": art, "width": width})

func clear(point: Vector2, width: float, reeds := false) -> bool:
	var radius := width * 0.5
	if Town.VILLAGE_BOUNDS.grow(radius).has_point(point):
		return false
	if not town.has_landscape(point) or not spaced(point, radius * 0.75):
		return false
	if Town.GROVE.has_point(Vector2i(point)) and (point.distance_to(Vector2(Town.SPAWN)) < 5.0 + radius \
			or point.distance_to(Abilities.TARGET_POINT) < 3.0 + radius or point.y >= Town.SPAWN.y + 2):
		return false
	for city in town.city_areas:
		if city.grow(radius + 2.0).has_point(point):
			return false
	if town.is_street(point, radius + 0.55) or town.blocks(point, radius) or town.ridge_at(point, radius):
		return false
	if point.distance_to(Town.ANCIENT_RING) < radius+6.0:
		return false
	if point.distance_to(Town.SECT_COURT) < 14.0 or point.distance_to(Town.RUINS) < 8.0 or point.distance_to(Town.CRIMSON_COURT) < 15:
		return false
	for site: Vector2 in Mountains.DOORS + Mountains.FALLS:
		if point.distance_to(site) < 7.0:
			return false
	return terrain.is_land_tile(Vector2i(point)) and not terrain.river_at(point, -1.9 if reeds else radius * 0.5)

func plant_site(site: Dictionary) -> void:
	var point: Vector2 = site.point
	var stand: int = site.art
	if stand in [Art.PAVILION, Art.STELE]:
		stand = Art.BAMBOO
	elif stand == Art.ARCH:
		stand = Art.MAPLE
	var dense: bool = site.art in [Art.BAMBOO, Art.MAPLE, Art.WILLOW]
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.tile_hash(Vector2i(point))
	for i in (27 if dense else 12):
		var delta := Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(3.0, 12.0 if dense else 8.0)
		var tall := i < (10 if dense else 4) and (delta.y < 0 or absf(delta.x) > 4.0)
		var art := stand if tall else (Art.LOG if i % 6 == 0 else Art.FLOWERS)
		var width := rng.randf_range(2.6, 4.6) if tall else rng.randf_range(0.85, 2.1)
		if clear(point + delta, width):
			add(point + delta, art, width)

func plant_banks() -> void:
	if terrain.streams == null:
		return
	for stream in terrain.streams.courses:
		for i in stream.segments.size():
			var segment := stream.segments[i]
			var across := segment.axis.normalized().orthogonal()
			for side: int in [-1, 1]:
				var roll := terrain.tile_hash(Vector2i(segment.start)) + side * 3
				var willow := posmod(roll, 9) == 0
				var width := 4.7 if willow else 1.1 + posmod(roll, 6) * 0.15
				var point := segment.start + across * float(side) * (segment.radius_start + (5.0 if willow else 1.25))
				if clear(point, width, not willow):
					add(point, Art.WILLOW if willow else Art.REEDS, width)

func plant_roads() -> void:
	for route: PackedVector2Array in town.roads.values():
		for index in range(1, route.size()):
			var start := route[index - 1]
			var axis := route[index] - start
			var side := axis.normalized().orthogonal()
			for distance in range(7, int(axis.length()), 11):
				var point := start + axis.normalized() * distance
				var roll := terrain.tile_hash(Vector2i(point))
				var art: int = [Art.FLOWERS, Art.LOG, Art.BAMBOO, Art.MAPLE, Art.FLOWERS][roll % 5]
				var width := (1.1 if art >= Art.REEDS else 3.2) + (roll % 7) * 0.16
				point += side * (-1 if roll & 1 else 1) * (4.4 + (roll % 13) * 0.36)
				if clear(point, width):
					add(point, art, width)

# Generate small details beyond the settled roads only when their chunk enters
# the camera. No simulation RNG, NPC obstacles or persistent save records.
func wild_props(cell: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.tile_hash(cell)
	for i in 16:
		var point := Vector2(cell * Terrain.CHUNK_SIZE) + Vector2(i % 4, floori(i / 4.0)) * 16.0
		point += Vector2(rng.randf_range(3.0, 13.0), rng.randf_range(3.0, 13.0))
		var roll := terrain.tile_hash(Vector2i(point))
		var cover := terrain.terrain_noise.get_noise_2dv(point)
		var art := Art.LOG if roll % 3 == 0 else Art.FLOWERS
		if cover > 0.31:
			art = Art.BAMBOO
		elif cover < -0.37:
			art = Art.MAPLE
		var width := (1.1 if art >= Art.REEDS else 3.1) + (roll % 7) * 0.17
		if clear(point, width):
			result.append({"foot": point, "art": art, "width": width})
	return result
