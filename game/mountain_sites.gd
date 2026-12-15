extends RefCounted

# The floors occupy sealed parts of the ridges. Only door transitions
# can reach them. World navigation and the outside collision mesh stay intact.
const NAMES := ["Грот Тихого Лотоса", "Пещера Синего Инея"]
const DOORS := [Vector2(24572, 85517), Vector2(24779, 84931)]
const FALLS := [Vector2(24591, 85538), Vector2(24761, 84920)]
const CENTERS := [Vector2(24578, 85487), Vector2(24750, 84850)]
const STAIRS := Vector2(0, 5.5)
const ARRIVAL := Vector2(0, 4)
const ALTAR_RADIUS := 2.0
const LOTUS_INSIGHTS := [
	"Вода стекает с лепестков, и ты понимаешь, как направить ци без усилия.",
	"В узорах инея ты различаешь пути, по которым ци собирается в одной точке.",
]
const REGROW_DAYS := 7
const VISIT_TASKS := [&"star_exit", &"star_search", &"star_return", &"mountain_spring", &"mountain_door", &"cave_plant", &"cave_lotus", &"cave_exit", &"mountain_home"]
const INDOOR_TASKS := [&"cave_plant", &"cave_lotus", &"cave_exit"]
const PRACTICE_TIME := 90.0
const HERBS := ["Лилия ясности", "Киноварная ягода"]
const DESCRIPTIONS := ["До +45 познания активной техники.", "Восстанавливает по 50% от максимума здоровья и ци."]
# Persistent spot IDs. Each mountain has a spring and a sheltered plant.
const SPOTS := [FALLS[0] + Vector2(-2.2, 1.3), FALLS[1] + Vector2(-2.2, 1.3),
	CENTERS[0] + Vector2(-6, 0), CENTERS[1] + Vector2(6, 0)]
const KINDS := [1, 0, 0, 1]

static func empty_stock() -> PackedInt32Array:
	return PackedInt32Array([0, 0])

static func new_harvest() -> PackedInt32Array:
	var days := PackedInt32Array()
	days.resize(SPOTS.size())
	return days

static func lotus_at(point: Vector2) -> int:
	for id in CENTERS.size():
		if point.distance_squared_to(CENTERS[id]) <= ALTAR_RADIUS * ALTAR_RADIUS:
			return id
	return -1

static func cave_at(point: Vector2) -> int:
	for i in CENTERS.size():
		var offset: Vector2 = point - CENTERS[i]
		if absf(offset.x) > 9.4 or absf(offset.y) > 6.5:
			continue
		if absf(offset.x) <= 1.1 and offset.y >= 4.0:
			return i
		if ((offset - Vector2(0, 0.65)) / Vector2(9.4, 4.35)).length_squared() <= 1.0:
			return i
	return -1

static func surface(point: Vector2) -> Vector2:
	var id := cave_at(point)
	return DOORS[id] if id >= 0 else point

static func nearby_plant(point: Vector2, ready_on: PackedInt32Array, day: int, reach: float) -> int:
	for i in SPOTS.size():
		if ready_on[i] <= day and point.distance_squared_to(SPOTS[i]) <= reach * reach:
			return i
	return -1

static func harvest(spot: int, stock: PackedInt32Array, ready_on: PackedInt32Array, day: int) -> bool:
	if spot < 0 or ready_on[spot] > day:
		return false
	stock[KINDS[spot]] += 1
	ready_on[spot] = day + REGROW_DAYS
	return true

static func nearby_door(point: Vector2, reach: float) -> int:
	var inside := cave_at(point)
	if inside >= 0:
		return inside if point.distance_to(CENTERS[inside] + STAIRS) <= 2.0 else -1
	for i in DOORS.size():
		if point.distance_to(DOORS[i]) <= reach:
			return i
	return -1
