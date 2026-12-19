extends RefCounted

const Data = preload("res://crane_roster.gd")
const CITIES := Data.CITIES
const SECTS := Data.SECTS
const CITY_COUNT := len(CITIES)
const SECT_COUNT := len(SECTS)
const COUNT := CITY_COUNT + SECT_COUNT
const HAS_JADE := CITY_COUNT > 2
const HAS_CRIMSON := SECT_COUNT > 1
const BRANCHES := CITY_COUNT
const CRIMSON := CITY_COUNT + 1
static var sect_ids := range(CITY_COUNT,COUNT)
static var council_order := range(COUNT-1,CITY_COUNT-1,-1)
static var sect_names := SECTS.map(func(s): return s.name)
static var by_school := school_index()
static var city_names := CITIES.map(func(c): return "Город " + c.from)
static var keys := CITIES.map(func(c): return "city/" + c.key) + SECTS.map(func(s): return "sect/" + s.key)

static func city(id: Variant) -> bool:
	return id is int and id >= 0 and id < CITY_COUNT

static func sect(id: Variant) -> bool:
	return id is int and id >= CITY_COUNT and id < COUNT

static func school_index() -> Dictionary:
	var ids := {}
	for side in sect_ids:
		ids[StringName(SECTS[side-CITY_COUNT].name)] = side
	return ids

static func sect_id(title: StringName) -> int:
	return by_school.get(title, -1)

static func valid() -> bool:
	# The port, northern town and founding school have hand-authored layouts.
	if CITY_COUNT < 2 or SECT_COUNT < 1 or by_school.size() != SECT_COUNT:
		return false
	if CITIES[0].key != "white" or CITIES[1].key != "black" or SECTS[0].key != "branches":
		return false
	if (HAS_JADE and keys[2] != "city/jade") or (HAS_CRIMSON and keys[CRIMSON] != "sect/crimson"):
		return false
	var seen := {}
	var places := {}
	for side in COUNT:
		var record: Dictionary = CITIES[side] if city(side) else SECTS[side-CITY_COUNT]
		var point: Vector2 = record.portal if city(side) else record.court
		if record.key.is_empty() or seen.has(keys[side]) or places.has(point) or not point.is_finite():
			return false
		seen[keys[side]] = true
		places[point] = true
		if city(side):
			if record.capacity < 1 or record.keepers.size() != 2 or (side >= 2 and record.staff.size() != 4):
				return false
		elif side > CRIMSON and (record.manuals.is_empty() or (record.founders.is_empty() and not record.get("vacant",false))):
			return false
	return true

static func court(side: int) -> Vector2:
	return SECTS[side-CITY_COUNT].court

static func mine(side: int) -> int:
	return CITIES[side].mine if side < CITY_COUNT else SECTS[side-CITY_COUNT].mine

static func ints(size: int, value := 0) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(size)
	if value != 0:
		result.fill(value)
	return result

static func city_values(field: String) -> Array:
	return CITIES.map(func(c): return c[field])

static func sect_counters() -> Dictionary:
	var counts := {}
	for side in sect_ids:
		counts[side] = 0
	return counts
