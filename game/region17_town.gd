extends RefCounted

const Terrain = preload("res://terrain_generator.gd")
const SEED := "41723"
const REGION := 17
const SPAWN := Vector2i(24672, 85661)
const BOUNDS := Rect2i(24642, 85578, 66, 91)
const GROVE := Rect2i(24642, 85627, 55, 42)
const CITY := Rect2(24646, 85581, 58, 42)
const GATE := Vector2(24672, 85622.5)
const GATE_APPROACH := Rect2(GATE + Vector2(-2.4, 0.65), Vector2(4.8, 2.1))
const TAVERN := 2
const TRADE := 3
const ALCHEMIST := 4
const LORD_HOUSE := 5
const BARRACKS := 6
const WALLS := [
	Rect2(24646, 85581, 58, 0.9),
	Rect2(24646, 85581, 0.9, 42),
	Rect2(24703.1, 85581, 0.9, 42),
	Rect2(24646, 85622, 23, 1),
	Rect2(24675, 85622, 29, 1),
]
const STREET_WIDTH := 2.8
const STREETS := [
	[Vector2(24660, 85664), Vector2(24660, 85658), Vector2(24670, 85657),
		Vector2(24673.5, 85655), Vector2(24673.5, 85649.5)],
	[Vector2(24666, 85657.5), Vector2(24665, 85640), Vector2(24672, 85624), Vector2(24672, 85598)],
	[Vector2(24653, 85598), Vector2(24696, 85598), Vector2(24696, 85593)],
	[Vector2(24658, 85598), Vector2(24658, 85593)],
	[Vector2(24678, 85598), Vector2(24678, 85593)],
	[Vector2(24661, 85610), Vector2(24661, 85616), Vector2(24692, 85616), Vector2(24692, 85612)],
]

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
]
var trees: Array[Dictionary] = []

func _init(region: PackedVector2Array, terrain: Terrain) -> void:
	var ground := terrain.generate_area(GROVE.position, GROVE.size)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(SEED)
	for y in range(2, GROVE.size.y - 2, 4):
		for x in range(2, GROVE.size.x - 2, 4):
			var local := Vector2i(x + rng.randi_range(-1, 1), y + rng.randi_range(-1, 1))
			@warning_ignore("integer_division")
			var material := ground[local.y * GROVE.size.x + local.x] / Terrain.VARIANTS
			if material != Terrain.Ground.PLAINS:
				continue
			var foot := Vector2(GROVE.position + local) + Vector2(0.5, 0.5)
			if not Geometry2D.is_point_in_polygon(foot, region) or foot.distance_to(Vector2(SPAWN)) < 3.2:
				continue
			if blocks(foot, 2.8) or is_street(foot, 2.1):
				continue
			trees.append({"foot": foot, "width": rng.randf_range(3.0, 5.2), "art": rng.randi_range(0, 1)})

static func from_world(world: Dictionary, terrain: Terrain) -> RefCounted:
	if world.seed != SEED:
		return null
	for region in world.regions:
		if region.id == REGION:
			return new(Terrain.points_in_meters(region.polygon), terrain)
	return null

func blocks(point: Vector2, margin: float = 0.0) -> bool:
	return building_at(point, margin) >= 0

func wall_at(point: Vector2, margin: float = 0.0) -> bool:
	for wall: Rect2 in WALLS:
		if wall.grow(margin).has_point(point):
			return true
	return false

func building_at(point: Vector2, margin: float) -> int:
	for index in buildings.size():
		var footprint: Rect2 = buildings[index].footprint
		if footprint.grow(margin).has_point(point):
			return index
	return -1

func is_street(point: Vector2, margin: float = 0.0) -> bool:
	var radius := STREET_WIDTH * 0.5 + margin
	for street: Array in STREETS:
		for index in range(street.size() - 1):
			var closest := Geometry2D.get_closest_point_to_segment(point, street[index], street[index + 1])
			if point.distance_squared_to(closest) <= radius * radius:
				return true
	return false
