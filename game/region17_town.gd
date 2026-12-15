extends RefCounted

const Mountains = preload("res://mountain_sites.gd")
const Terrain = preload("res://terrain_generator.gd")
const SEED := "41723"
const WorldData = preload("res://world_data.gd")
const REGION := WorldData.CRANE_REGION
const REGION_NAME := WorldData.CRANE_NAME
const SPAWN := Vector2i(24672, 85661)
const GROVE := Rect2i(24642, 85627, 55, 42)
const CITY := Rect2(24646, 85551, 92, 72)
const BLACK_CITY := Rect2(24620, 84558, 108, 82)
const JADE_OFFSET := Vector2(-250, 600)
const JADE_CITY := Rect2(BLACK_CITY.position + JADE_OFFSET, BLACK_CITY.size)
const CITY_NAMES := ["Город Белого Журавля", "Город Чёрного Журавля", "Город Нефритового Журавля"]
const DESTINATIONS := ["Белый Журавль", "Чёрный Журавль", "Нефритовый Журавль"]
const FROM_CITY := ["Белого Журавля", "Чёрного Журавля", "Нефритового Журавля"]
const CITY_COLORS := [Color("e2d9be"), Color("c29a71"), Color("7cd8b5")]
const GATE := Vector2(24672, 85622.5)
const NORTH_GATE := Vector2(24676.8, 85551.45)
const BLACK_SOUTH_GATE := Vector2(24672, 84639.55)
const BLACK_NORTH_GATE := Vector2(24672, 84558.45)
const RUINS := Vector2(24692, 85443)
const SECT_NAME := "Секта Трёх Ветвей"
const CRIMSON_NAME := "Секта Багровой Звезды"
const CRIMSON_COURT := Vector2(24672, 84410)
const VILLAGE_NAME := "Деревня травников «Лунный Луг»"
const VILLAGE := Vector2(23250, 83175)
const VILLAGE_CITY := 2
const VILLAGE_ROAD := [VILLAGE, Vector2(23250, 83230), Vector2(23600, 83780),
	Vector2(24070, 84700), Vector2(24280, 85080), Vector2(24422, 85128)]
const VILLAGE_BOUNDS := Rect2(VILLAGE - Vector2(32, 22), Vector2(64, 46))
const SECT_GATE := Vector2(24599, 85436)
const SECT_COURT := Vector2(24599, 85440)
const COURT_RADIUS := 5.0
const SECT_HALL := Rect2(24588, 85423, 22, 12)
const SECT_PATH := [Vector2(24698, 85446), Vector2(24672, 85446), Vector2(24637, 85440), SECT_COURT, SECT_GATE]
const GATE_APPROACH := Rect2(GATE + Vector2(-2.4, 0.65), Vector2(4.8, 2.1))
const BOAT_LANDING := Vector2(24672, 85661)
const WHITE_STATUE := Vector2(24713, 85572)
const BLACK_STATUE := Vector2(24694, 84618)
const WHITE_PLAZA_RADIUS := 18.0
const STATUE_BASE_RADIUS := 1.30
const STATUE_RADIUS := 15.0
const STATUE_BONUS := 0.70
const CULTIVATION_SEATS := 16
const PAVED_BOUNDS := Rect2(24350, 84404, 396, 1267)
const TAVERN := 2
const TAVERN_TEA_STALL := Vector2(24660.6, 85606.25)
const TRADE := 3
const ALCHEMIST := 4
const LORD_HOUSE := 5
const BARRACKS := 6
const BLACK_TAVERN := 7
const BLACK_TRADE := 8
const BLACK_ALCHEMIST := 9
const BLACK_LORD_HOUSE := 10
const BLACK_BARRACKS := 11
const JADE_TAVERN := 14
const JADE_TRADE := 15
const JADE_ALCHEMIST := 16
const JADE_LORD_HOUSE := 17
const JADE_BARRACKS := 18
const BARRACKS_IDS := [BARRACKS, BLACK_BARRACKS, JADE_BARRACKS]
const WALL_THICKNESS := 0.9
const COLLISION_CELL := 8.0
const INDEX_MARGIN := 3.0
const GATE_WIDTH := 6.0
const GUARD_POST_X := 4.12
const GUARD_POST_INSET := 2.04
const WALL_RADII := [18.0, 21.0, 21.0]
const ARC_STEPS := 12
const STREET_WIDTH := 2.8
const DUEL_PAD_FRACTION := 0.30
const STREETS := [
	[Vector2(24660, 85664), Vector2(24660, 85658), Vector2(24670, 85657),
		Vector2(24673.5, 85655), Vector2(24673.5, 85649.5)],
	[Vector2(24666, 85657.5), Vector2(24665, 85640), Vector2(24672, 85624), Vector2(24672, 85598)],
	[Vector2(24653, 85598), Vector2(24696, 85598), Vector2(24696, 85593)],
	[Vector2(24658, 85598), Vector2(24658, 85593)],
	[Vector2(24678, 85598), Vector2(24678, 85593)],
	[Vector2(24661, 85610), Vector2(24661, 85616), Vector2(24692, 85616), Vector2(24692, 85612)],
	[Vector2(24653, 85598), Vector2(24651, 85598), Vector2(24651, 85572), Vector2(24700, 85572)],
	[Vector2(24696, 85598), Vector2(24720, 85598), Vector2(24720, 85588.5)],
	[Vector2(24692, 85616), Vector2(24726, 85616), Vector2(24726, 85598), Vector2(24720, 85598)],
	[BOAT_LANDING + Vector2(0, 4), BOAT_LANDING, Vector2(24666, 85657.5)],
	[Vector2(24672, 84599), Vector2(24672, 84548)],
	[Vector2(24632, 84599), Vector2(24724, 84599)],
	[Vector2(24635, 84599), Vector2(24635, 84581)],
	[Vector2(24652, 84599), Vector2(24652, 84594)],
	[Vector2(24635, 84583), Vector2(24703, 84583)],
	[Vector2(24655, 84583), Vector2(24655, 84577)],
	[Vector2(24703, 84583), Vector2(24703, 84578)],
	[Vector2(24691, 84599), Vector2(24691, 84591)],
	[Vector2(24714, 84599), Vector2(24714, 84591)],
	[Vector2(24724, 84599), Vector2(24724, 84628), Vector2(24718, 84628), Vector2(24718, 84624)],
	[Vector2(24645, 84599), Vector2(24645, 84606)],
	[Vector2(24672, 84618), Vector2(24679, 84618)],
	[Vector2(24672, 85611), Vector2(24677, 85611)],
]
const STREET_LANTERNS := [
	[
		GATE + Vector2(-4.2, -4.7), GATE + Vector2(4.2, -4.7),
		NORTH_GATE + Vector2(-4.2, 4.7), NORTH_GATE + Vector2(4.2, 4.7),
		Vector2(24662.5, 85613.5), Vector2(24682.2, 85614.6),
		Vector2(24670.0, 85607.0), Vector2(24667.7, 85597.0),
		Vector2(24655.0, 85596.5), Vector2(24692.0, 85596.3),
		Vector2(24668.5, 85571.0), Vector2(24702.0, 85585.0),
		Vector2(24724.0, 85585.0), Vector2(24713.0, 85554.5),
	],
	[
		BLACK_SOUTH_GATE + Vector2(-4.2, -4.7), BLACK_SOUTH_GATE + Vector2(4.2, -4.7),
		BLACK_NORTH_GATE + Vector2(-4.2, 4.7), BLACK_NORTH_GATE + Vector2(4.2, 4.7),
		Vector2(24666.5, 84596.8), Vector2(24669.0, 84608.0), Vector2(24675.5, 84616.0),
		Vector2(24647.0, 84596.5), Vector2(24689.0, 84596.0), Vector2(24717.0, 84596.0),
		Vector2(24682.5, 84629.0), Vector2(24695.0, 84633.0), Vector2(24707.0, 84628.5),
		Vector2(24662.5, 84612.0), Vector2(24654.0, 84580.0), Vector2(24702.0, 84581.0),
	],
]
const FOREST_PATCHES := [
	Rect2i(24592, 85523, 157, 52),
	Rect2i(24639, 85335, 122, 91),
	Rect2i(24588, 85110, 161, 98),
	Rect2i(24566, 84815, 157, 109),
	Rect2i(24588, 84647, 150, 88),
	Rect2i(24592, 84515, 159, 38),
	Rect2i(24754, 85530, 75, 92),
	Rect2i(24586, 85218, 96, 96),
	Rect2i(24722, 84946, 85, 110),
	Rect2i(24745, 84671, 99, 113),
	Rect2i(24619, 84440, 147, 65),
]
const RIDGE_NAMES := ["Гребень Серого Склона", "Зубцы Северного Ветра"]
const RIDGE_ROUTE_MARGIN := 0.30
# Each row traces the west flank, crest and east flank from north to south.
const RIDGE_PROFILES := [
	[
		[Vector2(24553, 85430), Vector2(24553, 85430), Vector2(24553, 85430)],
		[Vector2(24539, 85451), Vector2(24557, 85444), Vector2(24572, 85451)],
		[Vector2(24553, 85478), Vector2(24574, 85465), Vector2(24593, 85472)],
		[Vector2(24560, 85504), Vector2(24592, 85492), Vector2(24611, 85496)],
		[Vector2(24583, 85526), Vector2(24607, 85519), Vector2(24626, 85515)],
		[Vector2(24600, 85551), Vector2(24619, 85539), Vector2(24643, 85543)],
		[Vector2(24630, 85561), Vector2(24630, 85561), Vector2(24630, 85561)],
	],
	[
		[Vector2(24735, 84772), Vector2(24735, 84772), Vector2(24735, 84772)],
		[Vector2(24705, 84803), Vector2(24729, 84791), Vector2(24755, 84794)],
		[Vector2(24718, 84835), Vector2(24747, 84819), Vector2(24774, 84818)],
		[Vector2(24725, 84863), Vector2(24753, 84848), Vector2(24784, 84844)],
		[Vector2(24742, 84886), Vector2(24772, 84874), Vector2(24802, 84871)],
		[Vector2(24756, 84917), Vector2(24791, 84901), Vector2(24813, 84899)],
		[Vector2(24802, 84942), Vector2(24802, 84942), Vector2(24802, 84942)],
	],
]

var city_areas: Array[Rect2] = [CITY, BLACK_CITY, JADE_CITY]
var gates: Array[PackedVector2Array] = [
	PackedVector2Array([GATE, NORTH_GATE]),
	PackedVector2Array([BLACK_SOUTH_GATE, BLACK_NORTH_GATE]),
	PackedVector2Array([BLACK_SOUTH_GATE + JADE_OFFSET, BLACK_NORTH_GATE + JADE_OFFSET]),
]
var portals := PackedVector2Array([Vector2(24672, 85598), Vector2(24672, 84599), Vector2(24422, 85199)])
var statues := PackedVector2Array([WHITE_STATUE, BLACK_STATUE, BLACK_STATUE + JADE_OFFSET])
var arenas: Array[Rect2] = [Rect2(24675, 85602, 11, 14), Rect2(24632, 84606, 29, 18), Rect2(24382, 85206, 29, 18)]
var boat := Vector2(24665.5, 85668.5)
var city_outlines: Array[PackedVector2Array] = []
var walls: Array[PackedVector2Array] = []
var wall_bounds: Array[Rect2] = []
var wall_cells: Dictionary[Vector2i, Array] = {}
var building_cells: Dictionary[Vector2i, Array] = {}
var streets: Array[PackedVector2Array] = []
var ridges: Array[Dictionary] = []
var _terrain: Terrain
var _ridge_paths := AStar2D.new()
var _cultivation_seats: Array[PackedVector2Array] = []
var intercity_road := PackedVector2Array([
	Vector2(24672, 85598), Vector2(24671.4, 85596), Vector2(24671.4, 85585),
	Vector2(24672, 85581.45), Vector2(24672, 85572), NORTH_GATE, Vector2(24698, 85460),
	Vector2(24698, 85265), Vector2(24652, 85085), Vector2(24652, 84855),
	Vector2(24672, 84654), BLACK_SOUTH_GATE, Vector2(24672, 84599),
])

var buildings: Array[Dictionary] = [
	{"name": "Портовый склад", "foot": Vector2(24658.5, 85655.5), "width": 8.5,
		"interior": 0,
		"footprint": Rect2(24655, 85651, 7, 4.5)},
	{"name": "Постоялый двор", "foot": Vector2(24673.5, 85649.5), "width": 9.0,
		"interior": 1,
		"footprint": Rect2(24669.5, 85644.5, 8, 5)},
	{"name": "Таверна «Два весла»", "foot": Vector2(24661, 85610), "width": 18.0,
		"interior": 1,
		"footprint": Rect2(24653, 85599, 16, 11)},
	{"name": "Торговый пост", "foot": Vector2(24696, 85593), "width": 10.0,
		"interior": 0,
		"footprint": Rect2(24691.8, 85587.5, 8.4, 5.5)},
	{"name": "Лавка алхимика", "foot": Vector2(24658, 85593), "width": 10.0,
		"interior": 2,
		"footprint": Rect2(24653.5, 85587.3, 9.0, 5.7)},
	{"name": "Дом лорда", "foot": Vector2(24678, 85593), "width": 13.0,
		"interior": 3,
		"footprint": Rect2(24672.15, 85585.5, 11.7, 7.5)},
	{"name": "Казарма", "foot": Vector2(24692, 85612), "width": 12.0,
		"interior": 4,
		"footprint": Rect2(24686.6, 85605, 10.8, 7.0)},
	{"name": "Таверна «Зёрна и дым»", "foot": Vector2(24652, 84594), "width": 17.0,
		"interior": 1, "footprint": Rect2(24644.5, 84583.8, 15, 10.2)},
	{"name": "Торговый двор", "foot": Vector2(24714, 84591), "width": 13.0,
		"interior": 0, "footprint": Rect2(24708.4, 84583.9, 11.2, 7.1)},
	{"name": "Лавка алхимика", "foot": Vector2(24691, 84591), "width": 11.0,
		"interior": 2, "footprint": Rect2(24686.05, 84584.75, 9.9, 6.25)},
	{"name": "Дом лорда", "foot": Vector2(24635, 84581), "width": 16.0,
		"interior": 3, "footprint": Rect2(24627.8, 84571.75, 14.4, 9.25)},
	{"name": "Казарма", "foot": Vector2(24718, 84624), "width": 12.0,
		"interior": 4, "footprint": Rect2(24712.6, 84617, 10.8, 7.0)},
	{"name": "Пагода Пепельных Облаков", "foot": Vector2(24655, 84577), "width": 12.0,
		"interior": -1, "footprint": Rect2(24649, 84569, 12, 8), "pagoda_art": "res://art/pagoda-ash-clouds.png"},
	{"name": "Пагода Восьми Ветров", "foot": Vector2(24703, 84578), "width": 15.0,
		"interior": -1, "footprint": Rect2(24695.5, 84568, 15, 10), "pagoda_art": "res://art/pagoda-eight-winds.png"},
]
var trees: Array[Dictionary] = []
var region_outline: PackedVector2Array
var roads := {}
var freight_distances := PackedFloat64Array()
var lanterns := STREET_LANTERNS.duplicate(true)

func road(origin: int, destination: int) -> PackedVector2Array:
	var path: PackedVector2Array = roads[Vector2i(mini(origin, destination), maxi(origin, destination))].duplicate()
	if destination < origin:
		path.reverse()
	return path

func build_jade_city() -> void:
	# Both inland towns share the same street grid. Keep old building IDs intact.
	for index in range(BLACK_TAVERN, BLACK_BARRACKS + 1):
		var building := buildings[index].duplicate()
		building.foot += JADE_OFFSET
		building.footprint.position += JADE_OFFSET
		buildings.append(building)
	buildings[JADE_TAVERN].name = "Таверна «Зелёный чай»"
	var lights := PackedVector2Array()
	for point: Vector2 in STREET_LANTERNS[1]:
		lights.append(point + JADE_OFFSET)
	lanterns.append(lights)
	for street: Array in STREETS:
		if BLACK_CITY.has_point(street[0]):
			var shifted := PackedVector2Array()
			for point: Vector2 in street:
				shifted.append(point + JADE_OFFSET)
			streets.append(shifted)
	var south := intercity_road.slice(0, intercity_road.find(Vector2(24698, 85265)) + 1)
	south.append_array(PackedVector2Array([Vector2(24540, 85310), Vector2(24422, 85265), gates[2][0], portals[2]]))
	var north := intercity_road.slice(intercity_road.find(Vector2(24652, 85085)))
	north.reverse()
	north.append_array(PackedVector2Array([Vector2(24555, 85052), Vector2(24422, 85128), gates[2][1], portals[2]]))
	roads = {Vector2i(0, 1): intercity_road, Vector2i(0, 2): south, Vector2i(1, 2): north}
	streets.append(south.slice(intercity_road.find(Vector2(24698, 85265))))
	streets.append(north.slice(north.find(Vector2(24652, 85085))))

func build_herbalist_village() -> void:
	var foot := VILLAGE + Vector2(0, -7)
	buildings.append({"name": "Общий склад", "foot": foot, "width": 8.5, "interior": 0,
		"footprint": Rect2(foot - Vector2(3.5, 4.5), Vector2(7, 4.5))})
	for side in [-1, 1]:
		for i in 2:
			foot = VILLAGE + Vector2(side * (11 + i * 11), -8 - i * 2)
			buildings.append({"name": "Дом старосты" if side < 0 and i == 0 else "Дом травников",
				"foot": foot, "width": 9.0, "interior": 1,
				"footprint": Rect2(foot - Vector2(4, 5), Vector2(8, 5))})
	streets.append(PackedVector2Array([VILLAGE + Vector2(-23, -5), VILLAGE + Vector2(23, -5)]))
	streets.append(PackedVector2Array([VILLAGE + Vector2(0, -7), VILLAGE]))
	var path := PackedVector2Array(VILLAGE_ROAD)
	path.append(gates[VILLAGE_CITY][1])
	streets.append(path)

func _init(region: PackedVector2Array, terrain: Terrain) -> void:
	region_outline = region
	_terrain = terrain
	build_jade_city()
	build_herbalist_village()
	freight_distances.resize(city_areas.size())
	for destination in range(1, city_areas.size()):
		var path := road(0, destination)
		for step in range(1, path.size()):
			freight_distances[destination] += path[step - 1].distance_to(path[step])
	for index in buildings.size():
		index_obstacle(building_cells, buildings[index].footprint, index)
	for city in city_areas.size():
		build_walls(city)
	for street: Array in STREETS:
		streets.append(PackedVector2Array(street))
	streets.append(intercity_road)
	streets.append(PackedVector2Array(SECT_PATH))
	streets.append(PackedVector2Array([BLACK_NORTH_GATE, CRIMSON_COURT]))
	for id in RIDGE_PROFILES.size():
		var profile: Array = RIDGE_PROFILES[id]
		var outline := PackedVector2Array()
		var crest := PackedVector2Array()
		for row: Array in profile:
			outline.append(row[0])
			crest.append(row[1])
		for index in range(profile.size() - 2, 0, -1):
			outline.append(profile[index][2])
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for point in outline:
			bounds = bounds.expand(point)
		ridges.append({"name": RIDGE_NAMES[id], "outline": outline, "crest": crest, "bounds": bounds, "profile": profile})
	build_ridge_paths(region, terrain)
	for city in city_areas.size():
		_cultivation_seats.append(place_cultivation_seats(city))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(SEED)
	plant_grove(GROVE, 4, region, terrain, rng, false)
	for patch: Rect2i in FOREST_PATCHES:
		plant_grove(patch, 5, region, terrain, rng, true)

func plant_grove(bounds: Rect2i, spacing: int, region: PackedVector2Array, terrain: Terrain, rng: RandomNumberGenerator, natural_edges: bool) -> void:
	var ground := terrain.generate_area(bounds.position, bounds.size)
	for y in range(2, bounds.size.y - 2, spacing):
		for x in range(2, bounds.size.x - 2, spacing):
			var local := Vector2i(x + rng.randi_range(-1, 1), y + rng.randi_range(-1, 1))
			@warning_ignore("integer_division")
			var material := ground[local.y * bounds.size.x + local.x] / Terrain.VARIANTS
			if material != Terrain.Ground.PLAINS:
				continue
			var foot := Vector2(bounds.position + local) + Vector2(0.5, 0.5)
			if not Geometry2D.is_point_in_polygon(foot, region) or foot.distance_to(Vector2(SPAWN)) < 3.2:
				continue
			if natural_edges:
				var cover := terrain.terrain_noise.get_noise_2dv(foot + Vector2(583, 172))
				var edge := ((foot - Vector2(bounds.get_center())) / (Vector2(bounds.size) * 0.5)).length_squared()
				if cover < lerpf(-0.49, 0.14, edge):
					continue
			if CITY.grow(3.0).has_point(foot) or BLACK_CITY.grow(3.0).has_point(foot) \
					or blocks(foot, 2.8) or is_street(foot, 2.1) or ridge_at(foot, 1.5) or terrain.river_at(foot, 1.35):
				continue
			trees.append({"foot": foot, "width": rng.randf_range(3.0, 5.2), "art": rng.randi_range(0, 1)})

static func from_world(world: Dictionary, terrain: Terrain) -> RefCounted:
	if world.seed != SEED:
		return null
	for region in world.regions:
		if region.id == REGION:
			return new(Terrain.points_in_meters(region.polygon), terrain)
	return null

func has_landscape(point: Vector2) -> bool:
	# The hand-built dock and inn extend past the region polygon into the coastal forest.
	return GROVE.has_point(Vector2i(point)) or Geometry2D.is_point_in_polygon(point, region_outline)

# Only certify disks entirely on open ground. The two noise components can
# each shift a land sample by SHORE_WARP, plus rounding to the tile centre.
func open_roaming_area(center: Vector2, radius: float) -> bool:
	var area := Rect2(center, Vector2.ZERO).grow(radius + 2.0)
	if area.intersects(SECT_HALL) or area.intersects(VILLAGE_BOUNDS) or area.intersects(Rect2(GROVE)):
		return false
	if _terrain.streams != null and area.intersects(_terrain.streams.bounds):
		return false
	for city in city_areas:
		if area.intersects(city):
			return false
	for ridge in ridges:
		if area.intersects(ridge.bounds):
			return false
	if not Geometry2D.is_point_in_polygon(center, region_outline):
		return false
	var clearance := radius + 2.0 + Terrain.SHORE_WARP * sqrt(2.0)
	for i in region_outline.size():
		if center.distance_to(Geometry2D.get_closest_point_to_segment(center, region_outline[i - 1], region_outline[i])) <= clearance:
			return false
	return true

func blocks(point: Vector2, margin: float = 0.0) -> bool:
	return building_at(point, margin) >= 0

func build_walls(city: int) -> void:
	var bounds := city_areas[city].grow(-WALL_THICKNESS * 0.5)
	var radius: float = WALL_RADII[city]
	var near := bounds.position + Vector2.ONE * radius
	var far := bounds.end - Vector2.ONE * radius
	var centers := [near, Vector2(far.x, near.y), far, Vector2(near.x, far.y)]
	var outline := PackedVector2Array()
	for corner in centers.size():
		for step in range(ARC_STEPS + 1):
			var angle := PI + (corner + float(step) / ARC_STEPS) * PI * 0.5
			outline.append(centers[corner] + Vector2.from_angle(angle) * radius)
	city_outlines.append(outline)
	for index in outline.size():
		var from := outline[index]
		var to := outline[(index + 1) % outline.size()]
		var opening := Vector2.INF
		if from.y == to.y:
			for gate in gates[city]:
				if absf(gate.y - from.y) <= WALL_THICKNESS * 0.5 and gate.x > minf(from.x, to.x) and gate.x < maxf(from.x, to.x):
					opening = Vector2(gate.x, from.y)
					break
		if opening.is_finite():
			var half_gap := Vector2(GATE_WIDTH * 0.5 * signf(to.x - from.x), 0)
			add_wall_section(from, opening - half_gap)
			add_wall_section(opening + half_gap, to)
		else:
			add_wall_section(from, to)

func add_wall_section(from: Vector2, to: Vector2) -> void:
	walls.append(PackedVector2Array([from, to]))
	wall_bounds.append(Rect2(from.min(to), (to - from).abs()))
	index_obstacle(wall_cells, wall_bounds.back().grow(WALL_THICKNESS * 0.5 + 0.01), walls.size() - 1)

# Preserve original ordering within cells, including overlapping building margins.
func index_obstacle(cells: Dictionary, bounds: Rect2, index: int) -> void:
	var padded := bounds.grow(INDEX_MARGIN)
	var first := Vector2i((padded.position / COLLISION_CELL).floor())
	var last := Vector2i((padded.end / COLLISION_CELL).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if not cells.has(cell):
				cells[cell] = []
			cells[cell].append(index)

func wall_at(point: Vector2, margin: float = 0.0) -> bool:
	var reach := maxf(WALL_THICKNESS * 0.5 + margin, 0.0)
	var cell := Vector2i((point / COLLISION_CELL).floor())
	var candidates: Array = wall_cells.get(cell, []) if margin <= INDEX_MARGIN else range(walls.size())
	for index: int in candidates:
		if wall_bounds[index].grow(reach + 0.001).has_point(point):
			var section := walls[index]
			var contact := Geometry2D.get_closest_point_to_segment(point, section[0], section[1])
			if contact.distance_squared_to(point) <= reach * reach:
				return true
	return false

func building_at(point: Vector2, margin: float) -> int:
	var cell := Vector2i((point / COLLISION_CELL).floor())
	var candidates: Array = building_cells.get(cell, []) if margin <= INDEX_MARGIN else range(buildings.size())
	for index: int in candidates:
		var footprint: Rect2 = buildings[index].footprint
		if footprint.grow(margin).has_point(point):
			return index
	return -1

func is_street(point: Vector2, margin: float = 0.0) -> bool:
	var radius := STREET_WIDTH * 0.5 + margin
	for street in streets:
		for index in range(street.size() - 1):
			var closest := Geometry2D.get_closest_point_to_segment(point, street[index], street[index + 1])
			if point.distance_squared_to(closest) <= radius * radius:
				return true
	return false

func ridge_at(point: Vector2, margin: float = 0.0) -> bool:
	return ridge_crossed(point, point, margin)

func ridge_crossed(from: Vector2, to: Vector2, margin: float = 0.0) -> bool:
	var sweep := Rect2(from, Vector2.ZERO).expand(to).grow(margin)
	var distance_squared := margin * margin
	for ridge in ridges:
		var bounds: Rect2 = ridge.bounds
		if not bounds.intersects(sweep, true):
			continue
		var outline: PackedVector2Array = ridge.outline
		if Geometry2D.is_point_in_polygon(from, outline) or Geometry2D.is_point_in_polygon(to, outline):
			return true
		for index in outline.size():
			var a := outline[index]
			var b := outline[(index + 1) % outline.size()]
			if Geometry2D.segment_intersects_segment(from, to, a, b) != null:
				return true
			var on_edge := Geometry2D.get_closest_point_to_segment(from, a, b)
			if from.distance_squared_to(on_edge) <= distance_squared:
				return true
			if from == to:
				continue
			on_edge = Geometry2D.get_closest_point_to_segment(to, a, b)
			var near_a := Geometry2D.get_closest_point_to_segment(a, from, to)
			var near_b := Geometry2D.get_closest_point_to_segment(b, from, to)
			if to.distance_squared_to(on_edge) <= distance_squared or a.distance_squared_to(near_a) <= distance_squared or b.distance_squared_to(near_b) <= distance_squared:
				return true
	return false

func build_ridge_paths(region: PackedVector2Array, terrain: Terrain) -> void:
	for ridge in ridges:
		for outline in Geometry2D.offset_polygon(ridge.outline, 1.8):
			for point in outline:
				if not Geometry2D.is_point_in_polygon(point, region) or ridge_at(point, RIDGE_ROUTE_MARGIN):
					continue
				var tile := terrain.generate_area(Vector2i(point.floor()), Vector2i.ONE)[0]
				if tile >= Terrain.Ground.BEACH * Terrain.VARIANTS:
					add_ridge_path_point(point)
	if terrain.streams != null:
		for point in terrain.streams.detour_points:
			if not Geometry2D.is_point_in_polygon(point, region) or ridge_at(point, RIDGE_ROUTE_MARGIN):
				continue
			var tile := terrain.generate_area(Vector2i(point.floor()), Vector2i.ONE)[0]
			if tile >= Terrain.Ground.BEACH * Terrain.VARIANTS:
				add_ridge_path_point(point)

func add_ridge_path_point(point: Vector2) -> int:
	var id := _ridge_paths.get_available_point_id()
	var existing := _ridge_paths.get_point_ids()
	_ridge_paths.add_point(id, point)
	for peer in existing:
		if not route_crossed(point, _ridge_paths.get_point_position(peer)):
			_ridge_paths.connect_points(id, peer)
	return id

func route_crossed(from: Vector2, to: Vector2) -> bool:
	return ridge_crossed(from, to, RIDGE_ROUTE_MARGIN) or water_crossed(from, to)

func water_crossed(from: Vector2, to: Vector2) -> bool:
	return _terrain.river_crossed(from, to)

func ridge_detour(from: Vector2, to: Vector2) -> PackedVector2Array:
	if not from.is_finite() or not to.is_finite():
		return PackedVector2Array()
	if not route_crossed(from, to):
		return PackedVector2Array([to])
	if route_crossed(from, from) or route_crossed(to, to):
		return PackedVector2Array()
	var start := add_ridge_path_point(from)
	var finish := add_ridge_path_point(to)
	var path := _ridge_paths.get_point_path(start, finish)
	_ridge_paths.remove_point(start)
	_ridge_paths.remove_point(finish)
	if not path.is_empty():
		path.remove_at(0)
	return path

func city_at(point: Vector2) -> int:
	for city in city_areas.size():
		if city_areas[city].has_point(point) and Geometry2D.is_point_in_polygon(point, city_outlines[city]):
			return city
	return -1

func terrain_bonus(point: Vector2) -> float:
	if Mountains.lotus_at(point) >= 0:
		return STATUE_BONUS
	if point.distance_squared_to(SECT_COURT) <= COURT_RADIUS * COURT_RADIUS:
		return STATUE_BONUS
	for statue in statues:
		if point.distance_squared_to(statue) <= STATUE_RADIUS * STATUE_RADIUS:
			return STATUE_BONUS
	return 0.0

func statue_base_at(point: Vector2, margin: float = 0.0) -> bool:
	var radius := maxf(STATUE_BASE_RADIUS + margin, 0.0)
	for statue in statues:
		if point.distance_squared_to(statue) <= radius * radius:
			return true
	return false

func place_cultivation_seats(city: int) -> PackedVector2Array:
	const PER_RING := CULTIVATION_SEATS / 2
	var seats := PackedVector2Array()
	for ring in 2:
		var radius := 5.2 if ring == 0 else (9.2 if city == 0 else 9.8)
		var phase := 0.0 if city == 0 and ring == 0 else PI / PER_RING
		for ordinal in PER_RING:
			var angle := phase + TAU * float(ordinal) / PER_RING
			for shift in [0.0, -0.10, 0.10, -0.20, 0.20]:
				var seat := statues[city] + Vector2.from_angle(angle + shift) * radius
				if not seat_is_clear(city, seat, seats):
					continue
				seats.append(seat)
				break
	return seats

func seat_is_clear(city: int, seat: Vector2, seats: PackedVector2Array) -> bool:
	if not city_areas[city].has_point(seat) or wall_at(seat, 0.7) or blocks(seat, 0.7) or statue_base_at(seat, 0.7):
		return false
	if portals[city].distance_squared_to(seat) <= 3.6 * 3.6 or arenas[city].grow(0.7).has_point(seat):
		return false
	for placed in seats:
		if placed.distance_squared_to(seat) <= 2.0 * 2.0:
			return false
	return true

func cultivation_seat(city: int, ordinal: int) -> Vector2:
	var seats := _cultivation_seats[city]
	return seats[posmod(ordinal, seats.size())] if not seats.is_empty() else Vector2.INF

func duel_pad(city: int, opponent: bool) -> Vector2:
	var arena := arenas[city]
	var offset := arena.size.y * DUEL_PAD_FRACTION
	return arena.get_center() + Vector2(0, -offset if opponent else offset)

func paved_at(point: Vector2) -> bool:
	if not PAVED_BOUNDS.has_point(point):
		if point.x < VILLAGE_BOUNDS.position.x or point.x > VILLAGE_ROAD[-1].x + 2.0 or point.y < VILLAGE_BOUNDS.position.y or point.y > VILLAGE_ROAD[-1].y + 2.0:
			return false
		if VILLAGE_BOUNDS.has_point(point):
			return is_street(point) or blocks(point, 0.6)
		# Outside town only the long northern trail needs to be sampled.
		for i in range(1, VILLAGE_ROAD.size()):
			var a: Vector2 = VILLAGE_ROAD[i - 1]
			var b: Vector2 = VILLAGE_ROAD[i]
			if point.y >= a.y - 2 and point.y <= b.y + 2 and point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)) <= STREET_WIDTH * 0.5:
				return true
		return false
	if point.distance_squared_to(SECT_COURT) <= COURT_RADIUS * COURT_RADIUS or point.distance_squared_to(RUINS) <= 24.0:
		return true
	if point.distance_squared_to(WHITE_STATUE) <= WHITE_PLAZA_RADIUS * WHITE_PLAZA_RADIUS or is_street(point) or blocks(point, 0.6):
		return true
	for city in city_areas.size():
		if point.distance_squared_to(portals[city]) <= 16.0 or arenas[city].has_point(point):
			return true
	return false
