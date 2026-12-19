extends RefCounted

const Roster = preload("res://crane_settlements.gd")

const Network = preload("res://crane_roads.gd")
static var network := Network.new(PackedVector2Array(Roster.city_values("portal")))
const Mountains = preload("res://mountain_sites.gd")
const Terrain = preload("res://terrain_generator.gd")
const SEED := "41723"
const WorldData = preload("res://world_data.gd")
const REGION := WorldData.CRANE_REGION
const REGION_NAME := WorldData.CRANE_NAME
const SPAWN := Vector2i(24672, 85661)
const GROVE := Rect2i(24642, 85627, 55, 42)
const CITY := Rect2(24646, 85551, 92, 72)
const BLACK_PORTAL: Vector2 = Roster.CITIES[1].portal
const BLACK_CITY := Rect2(BLACK_PORTAL + Vector2(-52, -41), Vector2(108, 82))
static var CITY_NAMES := Roster.city_names
static var DESTINATIONS := Roster.city_values("name")
static var FROM_CITY := Roster.city_values("from")
static var CITY_COLORS := Roster.city_values("color")
const GATE := Vector2(24672, 85622.5)
const NORTH_GATE := Vector2(24676.8, 85551.45)
const BLACK_SOUTH_GATE := BLACK_PORTAL + Vector2(0, 40.55)
const BLACK_NORTH_GATE := BLACK_PORTAL + Vector2(0, -40.55)
const RUINS := Vector2(24692, 85443)
# Keep the crossroads ruins for manuals and sect errands.
const ANCIENT_RING := Vector2(24180, 84650)
const RING_NAME := "Уединённая поляна"
const RUIN_SITES := {RUINS:"Руины", Vector2(22412,78608):"Руины чайного двора",
	Vector2(27716,70905):"Руины северной заставы", Vector2(26014,74896):"Руины Зала ветров",
	Vector2(25713,78507):"Руины дворца Журавля"}
static var HAMLETS := network.hamlets
const SECT_NAME: String = Roster.SECTS[0].name
static var CRIMSON_NAME: String = Roster.sect_names[1] if Roster.HAS_CRIMSON else "Секта Багровой Звезды"
static var CRIMSON_COURT := Roster.court(Roster.CRIMSON) if Roster.HAS_CRIMSON else Vector2.INF
const VILLAGE_NAME := "Деревня травников «Лунный Луг»"
const VILLAGE := Network.VILLAGE
const VILLAGE_CITY := 2 if Roster.HAS_JADE else 1
static var VILLAGE_ROAD := network.path(VILLAGE, network.entrances[VILLAGE_CITY])
const VILLAGE_BOUNDS := Rect2(VILLAGE - Vector2(32, 22), Vector2(64, 46))
const SECT_COURT: Vector2 = Roster.SECTS[0].court
const SECT_GATE := SECT_COURT + Vector2.UP * 4
const COURT_RADIUS := 5.0
static var SCHOOL_MARKERS := school_markers()

static func school_markers() -> Dictionary:
	var markers := {}
	for side in Roster.sect_ids:
		markers[SECT_GATE if side == Roster.BRANCHES else Roster.court(side)] = Roster.sect_names[side-Roster.CITY_COUNT]
	return markers

const SECT_HALL := Rect2(SECT_COURT - Vector2(11,17),Vector2(22,12))
const SECT_PATH := Network.SECT_PATH
const GATE_APPROACH := Rect2(GATE + Vector2(-2.4, 0.65), Vector2(4.8, 2.1))
const BOAT_LANDING := Vector2(24672, 85661)
const WHITE_STATUE := Vector2(24713, 85572)
const BLACK_STATUE := BLACK_PORTAL + Vector2(22, 19)
const WHITE_PLAZA_RADIUS := 18.0
const STATUE_BASE_RADIUS := 1.30
const STATUE_RADIUS := 15.0
const STATUE_BONUS := 0.70
const CULTIVATION_SEATS := 16
const ROAD_CELL := 64.0
var street_cells := {}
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
# Port and northern town have unique buildings. Every inland plan adds the same five offices.
const PLAN_SIZE := BLACK_BARRACKS - BLACK_TAVERN + 1
static var TAVERNS := office_ids(TAVERN)
static var TRADERS := office_ids(TRADE)
static var ALCHEMISTS := office_ids(ALCHEMIST)
static var LORD_HOUSES := office_ids(LORD_HOUSE)
static var BARRACKS_IDS := office_ids(BARRACKS)

static func office_ids(port_id: int) -> Array[int]:
	var ids: Array[int] = [port_id, BLACK_TAVERN + port_id - TAVERN]
	for city in range(2, Roster.CITY_COUNT):
		ids.append(JADE_TAVERN + (city - 2) * PLAN_SIZE + port_id - TAVERN)
	return ids

const WALL_THICKNESS := 0.9
const COLLISION_CELL := 8.0
const INDEX_MARGIN := 3.0
const GATE_WIDTH := 6.0
const GUARD_POST_X := 4.12
const GUARD_POST_INSET := 2.04
const PORT_RADIUS := 18.0
const INLAND_RADIUS := 21.0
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
	[BLACK_PORTAL + Vector2(0, 0), BLACK_PORTAL + Vector2(0, -51)],
	[BLACK_PORTAL + Vector2(-40, 0), BLACK_PORTAL + Vector2(52, 0)],
	[BLACK_PORTAL + Vector2(-37, 0), BLACK_PORTAL + Vector2(-37, -18)],
	[BLACK_PORTAL + Vector2(-20, 0), BLACK_PORTAL + Vector2(-20, -5)],
	[BLACK_PORTAL + Vector2(-37, -16), BLACK_PORTAL + Vector2(31, -16)],
	[BLACK_PORTAL + Vector2(-17, -16), BLACK_PORTAL + Vector2(-17, -22)],
	[BLACK_PORTAL + Vector2(31, -16), BLACK_PORTAL + Vector2(31, -21)],
	[BLACK_PORTAL + Vector2(19, 0), BLACK_PORTAL + Vector2(19, -8)],
	[BLACK_PORTAL + Vector2(42, 0), BLACK_PORTAL + Vector2(42, -8)],
	[BLACK_PORTAL + Vector2(52, 0), BLACK_PORTAL + Vector2(52, 29), BLACK_PORTAL + Vector2(46, 29), BLACK_PORTAL + Vector2(46, 25)],
	[BLACK_PORTAL + Vector2(-27, 0), BLACK_PORTAL + Vector2(-27, 7)],
	[BLACK_PORTAL + Vector2(0, 19), BLACK_PORTAL + Vector2(7, 19)],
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
		BLACK_PORTAL + Vector2(-5.5, -2.2), BLACK_PORTAL + Vector2(-3, 9), BLACK_PORTAL + Vector2(3.5, 17),
		BLACK_PORTAL + Vector2(-25, -2.5), BLACK_PORTAL + Vector2(17, -3), BLACK_PORTAL + Vector2(45, -3),
		BLACK_PORTAL + Vector2(10.5, 30), BLACK_PORTAL + Vector2(23, 34), BLACK_PORTAL + Vector2(35, 29.5),
		BLACK_PORTAL + Vector2(-9.5, 13), BLACK_PORTAL + Vector2(-18, -19), BLACK_PORTAL + Vector2(30, -18),
	],
]
const FOREST_PATCHES := [
	Rect2i(24592, 85523, 157, 52),
	Rect2i(24639, 85335, 122, 91),
	Rect2i(23930, 70710, 161, 98),
	Rect2i(23910, 70830, 157, 109),
	Rect2i(33216, 70848, 150, 88),
	Rect2i(33220, 70716, 159, 38),
	Rect2i(24754, 85530, 75, 92),
	Rect2i(21780, 77919, 96, 96),
	Rect2i(24722, 84946, 85, 110),
	Rect2i(24745, 84671, 99, 113),
	Rect2i(27047, 65735, 147, 65),
]
const RIDGE_NAMES := ["Гребень Серого Склона", "Зубцы Северного Ветра",
	"Чёрные угли","Дождевая гряда","Медная гора","Серебряный хребет","Ласточкина скала",
	"Чайные горы","Сонная вершина","Облачный перевал","Рудный утёс","Лисья сопка",
	"Зелёные зубцы","Красная гряда","Семь ступеней","Сливовый склон","Одинокий пик",
	"Спина дракона","Колокольная гора","Крыло журавля"]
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

var city_areas: Array[Rect2] = [CITY, BLACK_CITY]
var gates: Array[PackedVector2Array] = [
	PackedVector2Array([GATE, NORTH_GATE]),
	PackedVector2Array([BLACK_SOUTH_GATE, BLACK_NORTH_GATE]),
]
var portals := PackedVector2Array(Roster.city_values("portal"))
var statues := PackedVector2Array([WHITE_STATUE, BLACK_STATUE])
var arenas: Array[Rect2] = [Rect2(24675, 85602, 11, 14), Rect2(BLACK_PORTAL + Vector2(-40, 7), Vector2(29, 18))]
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
var intercity_road := PackedVector2Array()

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
	{"name": "Таверна «Зёрна и дым»", "foot": BLACK_PORTAL + Vector2(-20, -5), "width": 17.0,
		"interior": 1, "footprint": Rect2(BLACK_PORTAL + Vector2(-27.5, -15.2), Vector2(15, 10.2))},
	{"name": "Торговый двор", "foot": BLACK_PORTAL + Vector2(42, -8), "width": 13.0,
		"interior": 0, "footprint": Rect2(BLACK_PORTAL + Vector2(36.4, -15.1), Vector2(11.2, 7.1))},
	{"name": "Лавка алхимика", "foot": BLACK_PORTAL + Vector2(19, -8), "width": 11.0,
		"interior": 2, "footprint": Rect2(BLACK_PORTAL + Vector2(14.05, -14.25), Vector2(9.9, 6.25))},
	{"name": "Дом лорда", "foot": BLACK_PORTAL + Vector2(-37, -18), "width": 16.0,
		"interior": 3, "footprint": Rect2(BLACK_PORTAL + Vector2(-44.2, -27.25), Vector2(14.4, 9.25))},
	{"name": "Казарма", "foot": BLACK_PORTAL + Vector2(46, 25), "width": 12.0,
		"interior": 4, "footprint": Rect2(BLACK_PORTAL + Vector2(40.6, 18), Vector2(10.8, 7.0))},
	{"name": "Пагода Пепельных Облаков", "foot": BLACK_PORTAL + Vector2(-17, -22), "width": 12.0,
		"interior": -1, "footprint": Rect2(BLACK_PORTAL + Vector2(-23, -30), Vector2(12, 8)), "pagoda_art": "res://art/pagoda-ash-clouds.png"},
	{"name": "Пагода Восьми Ветров", "foot": BLACK_PORTAL + Vector2(31, -21), "width": 15.0,
		"interior": -1, "footprint": Rect2(BLACK_PORTAL + Vector2(23.5, -31), Vector2(15, 10)), "pagoda_art": "res://art/pagoda-eight-winds.png"},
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

func build_inland_city(city: int) -> void:
	var offset := portals[city] - portals[1]
	city_areas.append(Rect2(BLACK_CITY.position + offset, BLACK_CITY.size))
	gates.append(PackedVector2Array([BLACK_SOUTH_GATE + offset, BLACK_NORTH_GATE + offset]))
	statues.append(BLACK_STATUE + offset)
	arenas.append(Rect2(arenas[1].position + offset, arenas[1].size))
	assert(buildings.size() == TAVERNS[city])
	for index in range(BLACK_TAVERN, BLACK_BARRACKS + 1):
		var building := buildings[index].duplicate()
		building.foot += offset
		building.footprint.position += offset
		buildings.append(building)
	buildings[TAVERNS[city]].name = Roster.CITIES[city].tavern
	var lights := PackedVector2Array()
	for point: Vector2 in STREET_LANTERNS[1]:
		lights.append(point + offset)
	lanterns.append(lights)
	for street: Array in STREETS:
		if BLACK_CITY.has_point(street[0]):
			var shifted := PackedVector2Array()
			for point: Vector2 in street:
				shifted.append(point + offset)
			streets.append(shifted)

func build_roads() -> void:
	var approaches: Array[PackedVector2Array] = [PackedVector2Array([
		portals[0],Vector2(24671.4,85596),Vector2(24671.4,85585),Vector2(24672,85581.45),
		Vector2(24672,85572),NORTH_GATE,Vector2(NORTH_GATE.x,85542)])]
	for city in range(1, portals.size()):
		approaches.append(PackedVector2Array([portals[city],gates[city][0]]))
	streets.append_array(network.lines)
	for city in portals.size():
		var approach := approaches[city].duplicate()
		approach.append(network.entrances[city])
		streets.append(approach)
		for other in city:
			var route := approaches[other].duplicate()
			route.append_array(network.path(network.entrances[other],network.entrances[city]))
			var tail := approaches[city].duplicate()
			tail.reverse()
			route.append_array(tail)
			roads[Vector2i(other,city)] = route
	intercity_road = roads[Vector2i(0,1)]

func road_gate(city: int) -> Vector2:
	return gates[city][1 if city == 0 else 0]

func village_km() -> float:
	var meters := VILLAGE_ROAD[-1].distance_to(road_gate(VILLAGE_CITY))
	for i in range(1,VILLAGE_ROAD.size()):
		meters += VILLAGE_ROAD[i-1].distance_to(VILLAGE_ROAD[i])
	return meters / 1000.0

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
	for village in HAMLETS:
		var square: Vector2 = village.point
		for i in 3:
			foot = square + Vector2((i-1)*11,-5)
			buildings.append({"name": ("Сушильня · " + village.specialty) if i == 1 else "Дом травника",
				"foot":foot, "width":8.0, "interior":0 if i == 1 else 1,
				"footprint":Rect2(foot-Vector2(3.5,4.5),Vector2(7,4.5))})
		streets.append(PackedVector2Array([square+Vector2(-16,0),square+Vector2(16,0)]))

static func ridge_profile(id: int) -> Array:
	if id < RIDGE_PROFILES.size():
		return RIDGE_PROFILES[id]
	var center: Vector2 = Mountains.CENTERS[id]
	var tip := center + Vector2(4*(id%5-2),-34-id%7)
	var foot := center + Vector2(0,27)
	var width := 20 + id%6
	return [
		[tip,tip,tip],
		[center+Vector2(-width,-15),center+Vector2(-4,-18),center+Vector2(width-3,-13)],
		[center+Vector2(-width-2,1),center,center+Vector2(width+2,-2)],
		[center+Vector2(-15,14),center+Vector2(3,14),center+Vector2(17,15)],
		[foot,foot,foot],
	]

func _init(region: PackedVector2Array, terrain: Terrain) -> void:
	assert(Roster.valid(), "Invalid regional roster in crane_roster.gd")
	region_outline = region
	_terrain = terrain
	for city in range(2, Roster.CITY_COUNT):
		build_inland_city(city)
	build_roads()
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
	streets.append(PackedVector2Array([SECT_COURT, SECT_GATE]))
	index_streets()
	for id in Mountains.CENTERS.size():
		var profile := ridge_profile(id)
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
	for village in HAMLETS:
		if area.grow(18).has_point(village.point):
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
	var radius: float = PORT_RADIUS if city == 0 else INLAND_RADIUS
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

# Bucket short pieces of long roads, including a margin for trees and ground tiles.
func index_streets() -> void:
	for street in streets:
		for i in range(1,street.size()):
			var start := street[i-1]
			var finish := street[i]
			var pieces := maxi(1,ceili(start.distance_to(finish) / ROAD_CELL))
			for j in pieces:
				var a := start.lerp(finish,float(j) / pieces)
				var b := start.lerp(finish,float(j+1) / pieces)
				var bounds := Rect2(a,Vector2.ZERO).expand(b).grow(6.0)
				var lo := Vector2i((bounds.position / ROAD_CELL).floor())
				var hi := Vector2i((bounds.end / ROAD_CELL).floor())
				for x in range(lo.x,hi.x+1):
					for y in range(lo.y,hi.y+1):
						var key := Vector2i(x,y)
						if not street_cells.has(key):
							street_cells[key] = []
						street_cells[key].append([a,b])

func is_street(point: Vector2, margin: float = 0.0) -> bool:
	var radius := STREET_WIDTH * 0.5 + margin
	var key := Vector2i((point / ROAD_CELL).floor())
	if radius <= 6.0:
		if not street_cells.has(key):
			return false
		for segment: Array in street_cells[key]:
			if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,segment[0],segment[1])) <= radius * radius:
				return true
		return false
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
	for id in ridges.size():
		var ridge := ridges[id]
		if id >= RIDGE_PROFILES.size():
			# Isolated summits have clear margins, unlike the two coastal ridges.
			var box: Rect2 = ridge.bounds.grow(2)
			for point in [box.position,Vector2(box.position.x,box.end.y),box.end,Vector2(box.end.x,box.position.y)]:
				add_ridge_path_point(point)
			continue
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

func in_city_bounds(point: Vector2) -> bool:
	for area in city_areas:
		if area.has_point(point):
			return true
	return false

func city_at(point: Vector2) -> int:
	for city in city_areas.size():
		if city_areas[city].has_point(point) and Geometry2D.is_point_in_polygon(point, city_outlines[city]):
			return city
	return -1

func terrain_bonus(point: Vector2) -> float:
	if Mountains.lotus_at(point) >= 0:
		return STATUE_BONUS
	for side in Roster.sect_ids:
		if point.distance_squared_to(Roster.court(side)) <= COURT_RADIUS * COURT_RADIUS:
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

func cultivation_seats(city: int) -> PackedVector2Array:
	return _cultivation_seats[city]

func cultivation_seat(city: int, ordinal: int) -> Vector2:
	var seats := _cultivation_seats[city]
	return seats[posmod(ordinal, seats.size())] if not seats.is_empty() else Vector2.INF

func duel_pad(city: int, opponent: bool) -> Vector2:
	var arena := arenas[city]
	var offset := arena.size.y * DUEL_PAD_FRACTION
	return arena.get_center() + Vector2(0, -offset if opponent else offset)

func paved_at(point: Vector2) -> bool:
	if point.distance_squared_to(ANCIENT_RING)<=4.5*4.5 or is_street(point):
		return true
	if not street_cells.has(Vector2i((point / ROAD_CELL).floor())):
		return false
	if point.distance_squared_to(SECT_COURT) <= COURT_RADIUS * COURT_RADIUS or point.distance_squared_to(RUINS) <= 24.0:
		return true
	if point.distance_squared_to(WHITE_STATUE) <= WHITE_PLAZA_RADIUS * WHITE_PLAZA_RADIUS or blocks(point, 0.6):
		return true
	for city in city_areas.size():
		if point.distance_squared_to(portals[city]) <= 16.0 or arenas[city].has_point(point):
			return true
	return false
