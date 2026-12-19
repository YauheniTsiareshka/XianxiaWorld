extends RefCounted

const Resident = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
# Authored destinations use stable roster keys. Additional towns use
# their local forest camp, both for navigation and arrival detection.
const FORESTS := {"white":6, "black":4, "jade":7}

static func camp(city: int) -> Vector2:
	return Town.Roster.CITIES[city].portal + (Vector2(35,-65) if city==0 else Vector2(34,95))

static func forest_area(city: int) -> Rect2:
	var key: String=Town.Roster.CITIES[city].key
	if FORESTS.has(key):
		return Rect2(Town.FOREST_PATCHES[FORESTS[key]])
	return Rect2(camp(city)-Vector2(32,32),Vector2(64,64))

# Prefer the guard closest to the south gate. A guard out of town cannot answer.
static func officer(s, city: int) -> Resident:
	var best: Resident
	var gate: Vector2 = s.town.gates[city][0]
	for p: Resident in s.living:
		if not p.paid_guard or p.home_city != city or s.town.city_at(p.point) != city:
			continue
		if best == null or gate.distance_squared_to(p.point) < gate.distance_squared_to(best.point):
			best = p
	return best

static func vacancy(s, p: Resident, slots: PackedInt32Array, guard: Resident) -> int:
	# Prefer a recent report brought by a traveler. A rumor is advice, not a
	# reservation: the last actual bed may have been taken in the meantime.
	var best := -1
	var reported := 0
	for city in slots.size():
		if slots[city] <= 0 or p.oath.enemy_of(city):
			continue
		if best < 0:
			best = city
		if guard == null:
			continue
		var packet: Dictionary = s.news.latest(guard.home_city, city)
		if packet.get("beds", -1) > reported and s.WorldNews.fresh(packet,s.now - s.WorldNews.RUMOR_DAYS * s.DAY):
			reported = packet.beds
			best = city
	return best

static func ask(s, p: Resident) -> void:
	var guard := officer(s, 0)
	var slots: PackedInt32Array = s.settlement_slots()
	if guard == null or slots[0] > 0:
		p.task = &"arrival"
		p.market_city = 0
		s.route_arrival(p)
		return
	var other := vacancy(s, p, slots, guard)
	if other >= 0:
		transfer(s, p, 0, other, guard)
	else:
		disperse(s, p, 0, guard)

# Reserve actual beds for people already on the road before assigning any
# to the crowd at the gate. Nobody is moved instantly, including on load.
static func review(s, loading := false) -> void:
	var slots: PackedInt32Array = s.free_beds()
	var watch := {}
	for city in slots.size():
		var guard := officer(s, city)
		if guard != null:
			watch[city] = guard
	var closed := watch.has(0) and slots[0] <= 0
	var queue: Array[Resident] = []
	var incoming: Array[Resident] = []
	for p: Resident in s.living:
		if p.home_city >= 0:
			continue
		if p.task == &"settlement_wait":
			queue.append(p)
		elif p.task == &"arrival":
			if closed and (p.leaving_south_gate or (loading and Town.CITY.grow(10.0).has_point(p.point))):
				incoming.append(p)
			else:
				slots[p.market_city] -= 1
	# Give residents already waiting in their preferred town first refusal.
	for p in queue:
		if slots[p.market_city] > 0 and not p.oath.enemy_of(p.market_city) and s.town.city_at(p.point) == p.market_city:
			slots[p.market_city] -= 1
			p.task = &"arrival"
			p.path.clear()
			p.path_index = 0
	queue = queue.filter(func(p: Resident) -> bool: return p.task == &"settlement_wait")
	queue.append_array(incoming)
	var orders := {}
	for p in queue:
		var origin := 0 if p.task == &"arrival" else p.market_city
		var guard: Resident = watch.get(origin)
		var dest := p.market_city
		if slots[dest] <= 0 or p.oath.enemy_of(dest):
			dest = vacancy(s, p, slots, guard)
		if dest >= 0:
			slots[dest] -= 1
			transfer(s, p, origin, dest, guard)
		elif guard != null and (p.task == &"arrival" or (p.path.is_empty() and s.town.city_at(p.point) == origin)):
			disperse(s, p, origin, guard)
		else:
			continue
		if guard != null:
			orders[origin] = orders.get(origin, 0) + 1
	if not loading:
		for city: int in orders:
			announce(s, watch[city], orders[city])

static func announce(s, guard: Resident, count: int) -> void:
	var city := guard.home_city
	s.news_recorded.emit("%s · Стражник %s велел освободить ворота. К страже за советом о переселении обратились путники — %d." % [Town.CITY_NAMES[city], guard.person_name, count], guard, city)

static func transfer(s, p: Resident, origin: int, dest: int, guard: Resident) -> void:
	p.task = &"arrival"
	p.market_city = dest
	p.leaving_south_gate = false
	p.reset_walk_recovery()
	if origin != dest and s.town.city_at(p.point) < 0:
		bypass(s, p, origin, dest)
		p.activity = "Идёт в обход стен в " + Town.DESTINATIONS[dest]
	elif origin == 0 and dest != 0 and guard != null:
		s.route_between_cities(p, s.arrival_destination(p), dest)
	else:
		s.route_arrival(p)
	if guard != null:
		p.activity = "Стражник %s подсказал, где есть жильё · идёт в %s" % [guard.person_name, Town.DESTINATIONS[dest]]

# Join the existing road beyond the source gate, without visiting its portal.
# The ferry approaches White Crane from the south.
static func bypass(s, p: Resident, origin: int, dest: int) -> void:
	var road: PackedVector2Array = s.merchant_route(p, origin, dest)
	var gate: Vector2 = s.town.gates[origin][0]
	var lane := posmod(p.person_name.hash(), 5) * 1.25
	var path := south_approach(s, p, origin, lane)
	var area: Rect2 = s.town.city_areas[origin]
	var i := 0
	while i < road.size() and area.has_point(road[i]):
		i += 1
	if i < road.size() and road[i].y < area.position.y:
		var east := area.end.x + 5.0 + lane
		path.append(Vector2(east, gate.y + 8.0 + lane))
		path.append(Vector2(east, area.position.y - 6.0 - lane))
		i += 1
	path.append_array(road.slice(i))
	s.set_route(p, path)

static func south_approach(s, p: Resident, city: int, lane: float) -> PackedVector2Array:
	var gate: Vector2 = s.town.gates[city][0]
	var path := PackedVector2Array()
	var offset := p.point - gate
	if offset.y < 6.0 and absf(offset.x) > Town.GATE_WIDTH * 0.5:
		# Some passengers in old saves are already outside the curved wall.
		path.append(Vector2(p.point.x, gate.y + 8.0 + lane))
	elif city == 0 and offset.y > 20.0 and absf(offset.x) < 9.0:
		path.append(Vector2(gate.x + lane - 2.5, gate.y + 10.0))
	return path

static func disperse(s, p: Resident, city: int, guard: Resident) -> void:
	p.task = &"forest_exile"
	p.market_city = city
	p.leaving_south_gate = false
	p.reset_walk_recovery()
	p.activity = "Спросил стражника %s · мест нет, уходит в лес" % guard.person_name
	var gate: Vector2 = s.town.gates[city][0]
	var lane := posmod(p.person_name.hash(), 5) * 1.25
	var path := PackedVector2Array()
	if s.town.city_at(p.point) == city:
		var exit := gate + Vector2((lane - 2.5) * 0.8, 0)
		var room: int = s.town.building_at(p.point, 0.0)
		if room >= 0:
			var door: Vector2 = s.town.buildings[room].foot
			path.append(door + Vector2.DOWN)
		elif p.point.y > gate.y - 1.0 and absf(p.point.x - gate.x) > Town.GATE_WIDTH * 0.5:
			# Old saves can start inside the masonry. Approach the opening from
			# the town side instead of snapping to an outdoor navigation cell.
			path.append(Vector2(p.point.x, gate.y - 2.0))
		var start := p.point if path.is_empty() else path[-1]
		path.append_array(s.departure_path(city, start, exit, Vector2.UP))
	else:
		path = south_approach(s, p, city, lane)
	var area: Rect2 = s.town.city_areas[city]
	var center: Vector2 = s.forest_camp(city)
	if city != 1:
		path.append(Vector2(area.end.x + 6.0 + lane, gate.y + 8.0 + lane))
		center = forest_area(city).get_center().floor()
	var id: int = s.all_people.find(p)
	var offset := Vector2(posmod(id * 17, 43) - 21, posmod(id * 13, 47) - 23)
	path.append(center + offset)
	s.set_route(p, path)

static func reached_forest(p: Resident, target: Vector2) -> bool:
	if p.point.distance_squared_to(target) <= 5.0 * 5.0:
		return true
	# The exact tree is not important once a camp blocks the way inside
	# this forest. Keep the assigned destination while the path is clear.
	var forest := forest_area(p.market_city)
	return p.walk_detour_attempts > 0 and forest.grow(-5.0).has_point(p.point)

static func exit_target(s, p: Resident, target: Vector2) -> Vector2:
	var gate: Vector2 = s.town.gates[p.market_city][0]
	var offset := p.point - gate
	var east: float = s.town.city_areas[p.market_city].end.x
	# At a rounded corner the nearest grid cell may lie beyond the wall.
	# Recover from the town side if the approach has since cleared.
	if p.walk_detour_attempts >= 2 and absf(offset.x) > Town.GATE_WIDTH and s.town.city_at(p.point) == p.market_city:
		var approach := gate + Vector2.UP * 4.0
		if s.local_segment_clear(p.point, approach):
			var path := PackedVector2Array([approach, gate, gate + Vector2.DOWN * s.GATE_PASS_DEPTH])
			if p.path[-1].x > east:
				path.append(Vector2(east + 8.0, gate.y + 10.0))
			path.append(p.path[-1])
			s.set_route(p, path)
			p.reset_walk_recovery()
			return approach
	if target.x > east and p.point.x > east + 1.0 and p.path[p.path_index + 1].x > east:
		return Vector2.INF
	# Use the whole opening. Do not turn back for a lane already passed.
	if absf(target.x - gate.x) < Town.GATE_WIDTH * 0.5 and absf(target.y - gate.y) <= s.GATE_PASS_DEPTH + 0.05:
		var aligned := absf(offset.x) < Town.GATE_WIDTH * 0.5 - 0.55 and offset.y > -5.0
		if offset.y > s.GATE_PASS_DEPTH or (aligned and target.y < gate.y + 0.1):
			return Vector2.INF
		if aligned:
			target.x = p.point.x
	return target

static func in_forest(s, p: Resident) -> void:
	p.task = &"camp"
	p.role = "Изгнанник"
	var seeks_sect := p.personality.contains("собирать ци") or posmod(p.person_name.hash(), 4) == 0
	if seeks_sect:
		if s.apply_to_preferred_school(p):
			p.activity = "Идёт на испытание · " + p.admission.sect_name()
			return
	p.task = &"band_seek"
	p.activity = "Ищет разбойников в лесу"
	s.join_band(p)
