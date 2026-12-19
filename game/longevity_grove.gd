extends RefCounted

const Town = preload("res://region17_town.gd")
const Calendar = preload("res://world_calendar.gd")
const Alchemy = preload("res://alchemy.gd")
const TREE := 0
const ROOTS := 8
const FRUIT_DAYS := 5 * Calendar.DAYS_PER_YEAR
const ROOT_DAYS := Calendar.DAYS_PER_YEAR
var layout_seed := 0
var points := PackedVector2Array()
var ready := PackedInt32Array()

func setup(town: Town, land: Callable, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	layout_seed = seed_value
	rng.seed = hash(Vector2i(seed_value, 17081))
	points.clear()
	# Both sects can approach the central woods from the intercity road.
	var forests := [rng.randi_range(2, 3), 0, 1, 2, 3, 4, 6, 8, 10]
	for patch in forests:
		var area := Rect2(Town.FOREST_PATCHES[patch]).grow(-5)
		for trial in 480:
			if trial == 160:
				area = Rect2(Town.FOREST_PATCHES[3]).grow(-5)
			var p := (area.position + Vector2(rng.randf(), rng.randf()) * area.size).floor() + Vector2.ONE * 0.5
			if not town.has_landscape(p) or town.city_at(p) >= 0 or town.is_street(p, 1.5) or town.ridge_at(p, 2.0) or not land.call(p):
				continue
			if points.is_empty() and absf(p.x - Town.Network.FOREST.x) > 35:
				continue
			var clear := true
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				if not land.call(p + d * 1.5):
					clear = false
			for other in points:
				if other.distance_squared_to(p) < 144:
					clear = false
			if clear:
				points.append(p)
				break
	ready.resize(points.size())
	ready.fill(0)

func restore(data: Variant, day: int) -> bool:
	if not data is PackedInt32Array or data.size() != points.size():
		return false
	for i in points.size():
		if data[i] < 0 or data[i] > day + (FRUIT_DAYS if i == TREE else ROOT_DAYS):
			return false
	ready = data.duplicate()
	return true

func nearby(p: Vector2, reach: float, day: int) -> int:
	for i in points.size():
		if ready[i] <= day and points[i].distance_squared_to(p) <= reach * reach:
			return i
	return -1

static func name_for(i: int) -> String:
	return Alchemy.RARE[int(i == TREE)]

func harvest(i: int, bag: PackedInt32Array, day: int) -> bool:
	if i < 0 or i >= points.size() or ready[i] > day:
		return false
	bag[3 + int(i == TREE)] += 1
	ready[i] = day + (FRUIT_DAYS if i == TREE else ROOT_DAYS)
	return true

func markers(bounds: Rect2, day: int, result: Array[Dictionary], holder: int, contested: bool) -> void:
	for i in points.size():
		if bounds.grow(6.0).has_point(points[i]) and (i == TREE or day >= ready[i]):
			var ripe := day >= ready[i]
			result.append({"type": "life_tree" if i == TREE else "ginseng", "point": points[i],
				"holder": holder if i == TREE else -1, "contested": i == TREE and contested,
				"label": name_for(i) if ripe else "Дерево долголетия", "ripe": ripe, "color": Color("ffd580")})
