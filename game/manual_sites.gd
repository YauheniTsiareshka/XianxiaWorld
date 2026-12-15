extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const Town = preload("res://region17_town.gd")
const Mountains = preload("res://mountain_sites.gd")
const BRANCH_COUNT := 10
const COUNT := BRANCH_COUNT + 4
const Alchemy = preload("res://alchemy.gd")

static func recipe_for(index: int, book: int) -> int:
	# A usable first formula travels with each alchemy manual.
	if book in Cultivation.ALCHEMY_BOOKS:
		return 0
	return posmod(index * 3 + book, Alchemy.RECIPES.size())

var points := PackedVector2Array()
var books := PackedInt32Array()
var caves := PackedInt32Array()
# One shared search per waterfall per day. The result is fixed before anyone arrives.
var searched := PackedInt32Array([-1, -1])
var star_seed := 0

static func search_chance(rank: int) -> int:
	return (rank - 20) * 5 if rank >= 21 and rank <= 30 else 0

func search(id: int, day: int) -> bool:
	if id < 0 or id >= searched.size() or day <= searched[id]:
		return false
	searched[id] = day
	return posmod(hash(Vector3i(star_seed, day, id)), 100) < 5

func nearby_search(point: Vector2, day: int, reach: float) -> int:
	for id in searched.size():
		if searched[id] < day and point.distance_to(Mountains.SPOTS[id]) <= reach:
			return id
	return -1

func generate(town: Town, outline: PackedVector2Array, land: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	star_seed = rng.randi()
	for i in Mountains.CENTERS.size():
		caves.append(roll(rng))
	# Four combat books and two beginners’ alchemy books near travelled routes.
	for i in COUNT:
		var city := i % 3
		var road := town.road(city, (city + 1) % 3)
		for attempt in 400:
			var point: Vector2
			if (i < 4 or i in [BRANCH_COUNT, BRANCH_COUNT + 1]) and attempt < 160 and road.size() > 1:
				var k := rng.randi_range(1, road.size() - 1)
				point = road[k - 1].lerp(road[k], rng.randf_range(0.1, 0.9))
				point += Vector2.from_angle(rng.randf() * TAU) * 1.4
			else:
				point = town.portals[city] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(90.0, 620.0)
			if not Geometry2D.is_point_in_polygon(point, outline) or town.city_at(point) >= 0:
				continue
			if point.distance_to(Town.RUINS) < 12.0 or point.distance_to(Town.SECT_COURT) < 25.0:
				continue
			if not land.call(point) or town.ridge_at(point, 2.0) or town.water_crossed(point - Vector2.ONE, point + Vector2.ONE):
				continue
			if not separated(point):
				continue
			points.append(point)
			if i < BRANCH_COUNT:
				books.append(roll(rng))
			else:
				books.append(Cultivation.SOUL_ALCHEMY if i == COUNT - 1 else Cultivation.ALCHEMY)
			break

func separated(point: Vector2) -> bool:
	for other in points:
		if other.distance_squared_to(point) < 25.0 * 25.0:
			return false
	return true

static func roll(rng: RandomNumberGenerator) -> int:
	return Cultivation.BRANCHES[rng.randi_range(0, Cultivation.BRANCHES.size() - 1)]

func save_state() -> Dictionary:
	return {"points": points.duplicate(), "books": books.duplicate(), "caves": caves.duplicate(), "searched": searched.duplicate(), "star_seed": star_seed}

func restore(data: Variant, legacy: int) -> bool:
	if data == null:
		points = PackedVector2Array([Town.RUINS])
		books = PackedInt32Array([legacy])
		caves = PackedInt32Array([Cultivation.FIRE, Cultivation.STEEL])
		return true
	if not data is Dictionary or not data.get("points") is PackedVector2Array or not data.get("books") is PackedInt32Array or not data.get("caves") is PackedInt32Array:
		return false
	if data.points.size() > COUNT or data.books.size() != data.points.size() or data.caves.size() != Mountains.CENTERS.size():
		return false
	for book in data.books:
		if book != -1 and book not in Cultivation.BRANCHES and book not in Cultivation.ALCHEMY_BOOKS:
			return false
	for book in data.caves:
		if book != -1 and book not in Cultivation.BRANCHES:
			return false
	for point: Vector2 in data.points:
		if not point.is_finite() or not separated(point):
			return false
		points.append(point)
	var history: Variant = data.get("searched", searched)
	if not history is PackedInt32Array or history.size() != searched.size() or not data.get("star_seed", 0) is int:
		return false
	searched = history.duplicate()
	star_seed = data.get("star_seed", 0)
	books = data.books.duplicate()
	caves = data.caves.duplicate()
	return true

func take(index: int) -> int:
	var book := books[index]
	books[index] = -1
	return book

func take_cave(id: int, c: Cultivation) -> int:
	if id < 0 or id >= caves.size() or c.rank != 20 or not c.needs_higher_manual():
		return -1
	if c.injured or c.hp <= 0 or c.breaking_through():
		return -1
	var book := caves[id]
	caves[id] = -1
	return book
