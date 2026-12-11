extends RefCounted

signal beast_damage(point: Vector2, losses: Vector2)
signal beast_defeated(beast: Beast)
signal attack_started(source: Vector2, target: Vector2)

const Cultivation = preload("res://cultivation_state.gd")
const WalkingCollision = preload("res://walking_collision.gd")

const INITIAL_DENS := 10
const FOX_DENS := 2
const FOX_FOUNDER_RANK := Cultivation.LEVELS_PER_REALM + 1
const SPECIES := ["wolf", "bear", "fox"]
const SPECIES_NAMES := {"wolf": "Волк", "bear": "Медведь", "fox": "Лисица"}
const DEN_NAMES := {"wolf": "Волчье логово", "bear": "Медвежье логово", "fox": "Лисье логово"}
const MARKER_COLORS := {"wolf": Color("b4c0c6"), "bear": Color("bd855c"), "fox": Color("d68950")}
const SPECIES_STATS := {
	"wolf": {"attack": 77.0, "hp": 78.0, "pace": 5.3, "radius": 0.60},
	"bear": {"attack": 105.0, "hp": 140.0, "pace": 4.1, "radius": 0.85},
	"fox": {"attack": 65.0, "hp": 66.0, "pace": 5.8, "radius": 0.49},
}
const COHORT_SIZE := 5
const CYCLE_DAYS := 30
const RAID_SIZE := 50
const BEAST_HEART := "Сердце зверя"
const STEP := 0.125
const RAID_REACH := 6.5
const RAID_DURATION := 28.0
const DEN_HIT_RADIUS := 2.0
const ATTACK_WINDUP := 0.25
const SAVE_VERSION := 2
const SAVE_FIELDS := {
	"version": TYPE_INT, "day": TYPE_INT, "clock": TYPE_FLOAT, "time_buffer": TYPE_FLOAT,
	"next_den": TYPE_INT, "next_beast": TYPE_INT, "random_seed": TYPE_INT, "random_state": TYPE_INT,
	"dens": TYPE_ARRAY, "beasts": TYPE_ARRAY,
}
const DEN_FIELDS := {
	"id": TYPE_INT, "kind": TYPE_STRING, "point": TYPE_VECTOR2, "hp": TYPE_FLOAT,
	"next_birth": TYPE_INT, "replace_on": TYPE_INT, "claimed": TYPE_BOOL, "raid_city": TYPE_INT,
	"next_raid": TYPE_INT, "raid_ends": TYPE_FLOAT, "route": TYPE_PACKED_VECTOR2_ARRAY,
}
const BEAST_FIELDS := {
	"id": TYPE_INT, "den_id": TYPE_INT, "kind": TYPE_STRING, "born": TYPE_INT, "rank": TYPE_INT,
	"hp": TYPE_FLOAT, "point": TYPE_VECTOR2, "previous": TYPE_VECTOR2, "destination": TYPE_VECTOR2,
	"berserk": TYPE_BOOL, "search_at": TYPE_FLOAT, "attack_at": TYPE_FLOAT, "waypoint": TYPE_INT,
}

class Beast:
	var id: int
	var den_id: int
	var kind: String
	var born: int
	var starting_rank := 0
	var rank := 0
	var hp: float
	var qi := 0.0
	var point: Vector2
	var previous: Vector2
	var destination := Vector2.INF
	var berserk := false
	var target: Variant
	var search_at := 0.0
	var attack_at := 0.0
	var facing := Vector2.DOWN
	var attack_facing := Vector2.DOWN
	var attack_started_at := -INF
	var hurt_at := -INF
	var windup_until := -INF
	var waypoint := 0

	func attack() -> float:
		return SPECIES_STATS[kind].attack + 13.0 * rank + (15.0 if berserk else 0.0)

	func display_name(leader := false) -> String:
		return SPECIES_NAMES[kind] + (" · Вожак" if leader else "")

	func max_hp() -> float:
		return SPECIES_STATS[kind].hp + 7.0 * rank

	func max_qi() -> float:
		if rank <= 0:
			return 0.0
		return 135.0 + 34.0 * (rank - 1) if kind == "bear" else 80.0 + 24.0 * (rank - 1)

	func speed() -> float:
		return SPECIES_STATS[kind].pace * (1.2 if berserk else 1.0)

	func hit_radius() -> float:
		return SPECIES_STATS[kind].radius

	func face_toward(target: Vector2) -> void:
		if point.distance_squared_to(target) > 0.0001:
			facing = point.direction_to(target)

class Den:
	var id: int
	var kind: String
	var point: Vector2
	var hp: float
	var next_birth: int
	var replace_on := -1
	var claimed := false
	var beasts: Array[Beast] = []
	var leader_id := -1
	var raid_city := -1
	var next_raid := 0
	var raid_ends := INF
	var route := PackedVector2Array()

	func territory() -> float:
		return 25.0 + 1.8 * beasts.size()

var _region := PackedVector2Array()
var _bounds := Rect2()
var _cities := PackedVector2Array()
var _land := Callable()
var _find_target := Callable()
var _target_position := Callable()
var _hit_target := Callable()
var _hit_city := Callable()
var _dens: Dictionary[int, Den] = {}
var _beasts: Dictionary[int, Beast] = {}
var _walkable_tiles: Dictionary[Vector2i, bool] = {}
var _random := RandomNumberGenerator.new()
var _day := 0
var _clock := 0.0
var _time_buffer := 0.0
var _next_den := 0
var _next_beast := 0

func setup(region: PackedVector2Array, land: Callable, cities: PackedVector2Array, seed: int, day := 0) -> void:
	_region = region
	_cities = cities
	_land = land
	_random.seed = seed ^ 0x71a10
	_day = day
	_dens.clear()
	_beasts.clear()
	_walkable_tiles.clear()
	_next_den = 0
	_next_beast = 0
	_clock = 0.0
	_time_buffer = 0.0
	if region.size() < 3 or not land.is_valid():
		return
	_bounds = Rect2(region[0], Vector2.ZERO)
	for vertex in region:
		_bounds = _bounds.expand(vertex)
	for index in INITIAL_DENS:
		var near := _cities[0] if not _cities.is_empty() and index < 2 else Vector2.INF
		var point := _find_den_site(near, 105.0 + index * 110.0, 205.0 + index * 180.0)
		if point.is_finite():
			_add_den(point, "wolf" if index % 2 == 0 else "bear", day)
	_seed_fox_dens(day)

func _seed_fox_dens(day: int) -> void:
	# Site selection for the added dens leaves the original wildlife RNG state intact.
	var original_state := _random.state
	for index in FOX_DENS:
		var near := _cities[index] if index < _cities.size() else Vector2.INF
		var point := _find_den_site(near, 275.0, 500.0)
		if point.is_finite():
			_add_den(point, "fox", day)
	_random.state = original_state

func set_combat(find_target: Callable, target_position: Callable, hit_target: Callable, hit_city: Callable) -> void:
	_find_target = find_target
	_target_position = target_position
	_hit_target = hit_target
	_hit_city = hit_city

func save_state(people: Array) -> Dictionary:
	var people_by_object := {}
	for index in people.size():
		var person: Variant = people[index]
		if person is Object and is_instance_valid(person):
			people_by_object[person] = index
	var den_records: Array[Dictionary] = []
	for den: Den in _dens.values():
		den_records.append({
			"id": den.id, "kind": den.kind, "point": den.point, "hp": den.hp,
			"leader_id": den.leader_id,
			"next_birth": den.next_birth, "replace_on": den.replace_on, "claimed": den.claimed,
			"raid_city": den.raid_city, "next_raid": den.next_raid, "raid_ends": den.raid_ends,
			"route": den.route.duplicate(),
		})
	var beast_records: Array[Dictionary] = []
	for beast: Beast in _beasts.values():
		var target: Variant = null
		if beast.target is StringName and beast.target == &"hero":
			target = &"hero"
		elif beast.target is Object and is_instance_valid(beast.target):
			target = people_by_object.get(beast.target)
		beast_records.append({
			"id": beast.id, "den_id": beast.den_id, "kind": beast.kind, "born": beast.born,
			"starting_rank": beast.starting_rank,
			"rank": beast.rank, "hp": beast.hp, "qi": beast.qi, "point": beast.point, "previous": beast.previous,
			"destination": beast.destination, "berserk": beast.berserk, "target": target,
			"search_at": beast.search_at, "attack_at": beast.attack_at, "waypoint": beast.waypoint,
		})
	return {
		"version": SAVE_VERSION, "day": _day, "clock": _clock, "time_buffer": _time_buffer,
		"next_den": _next_den, "next_beast": _next_beast, "random_seed": _random.seed,
		"random_state": _random.state, "dens": den_records, "beasts": beast_records,
	}

func restore_state(data: Variant, people: Array) -> bool:
	if not _has_save_fields(data, SAVE_FIELDS) or data.version not in [1, SAVE_VERSION]:
		return false
	var legacy: bool = data.version == 1
	if data.day < 0 or data.next_den < 0 or data.next_beast < 0 or not _is_timer(data.clock):
		return false
	if not _is_timer(data.time_buffer) or data.time_buffer >= STEP:
		return false
	var dens: Dictionary[int, Den] = {}
	var beasts: Dictionary[int, Beast] = {}
	for record: Variant in data.dens:
		var den := _restore_den(record, data.day, data.next_den, legacy)
		if den == null or dens.has(den.id):
			return false
		dens[den.id] = den
	for record: Variant in data.beasts:
		if not _has_save_fields(record, BEAST_FIELDS) or not record.has("target"):
			return false
		var den: Den = dens.get(record.den_id)
		if den == null or beasts.has(record.id):
			return false
		var beast := _restore_beast(record, den, data.day, data.next_beast, people, legacy)
		if beast == null:
			return false
		den.beasts.append(beast)
		beasts[beast.id] = beast
	for den: Den in dens.values():
		if den.kind != "fox" or den.beasts.is_empty():
			if den.leader_id != -1:
				return false
		else:
			var leader: Beast = beasts.get(den.leader_id)
			if leader == null or leader.den_id != den.id:
				return false
	# Commit only after every record and reference has been checked.
	_dens = dens
	_beasts = beasts
	_day = data.day
	_clock = data.clock
	_time_buffer = data.time_buffer
	_next_den = data.next_den
	_next_beast = data.next_beast
	_random.seed = data.random_seed
	_random.state = data.random_state
	_walkable_tiles.clear()
	if legacy:
		_seed_fox_dens(_day)
	return true

func _restore_den(record: Variant, day: int, next_den: int, legacy: bool) -> Den:
	if not _has_save_fields(record, DEN_FIELDS):
		return null
	if record.id < 0 or record.id >= next_den or record.kind not in SPECIES or (legacy and record.kind == "fox"):
		return null
	var leader_id: Variant = -1 if legacy else record.get("leader_id")
	if not leader_id is int or leader_id < -1:
		return null
	if not _saved_position(record.point) or not _is_timer(record.hp):
		return null
	if record.next_birth < 0 or record.replace_on < -1 or record.next_raid < 0:
		return null
	if record.raid_city < -1 or record.raid_city >= _cities.size():
		return null
	if record.raid_ends != INF and not _is_timer(record.raid_ends):
		return null
	if record.hp > 0.0:
		if record.replace_on != -1 or record.next_birth <= day:
			return null
	elif record.raid_city != -1 or record.claimed:
		return null
	if record.route.is_empty() != (record.raid_city == -1):
		return null
	for point: Vector2 in record.route:
		if not _saved_position(point):
			return null
	var den := Den.new()
	den.id = record.id
	den.kind = record.kind
	den.point = record.point
	den.hp = record.hp
	den.leader_id = leader_id
	den.next_birth = record.next_birth
	den.replace_on = record.replace_on
	den.claimed = record.claimed
	den.raid_city = record.raid_city
	den.next_raid = record.next_raid
	den.raid_ends = record.raid_ends
	den.route = record.route.duplicate()
	return den

func _restore_beast(record: Dictionary, den: Den, day: int, next_beast: int, people: Array, legacy: bool) -> Beast:
	if record.id < 0 or record.id >= next_beast or record.kind != den.kind:
		return null
	if record.born < 0 or record.born > day or record.rank < 0 or record.rank > 30:
		return null
	var starting_rank: Variant = 0 if legacy else record.get("starting_rank")
	if not starting_rank is int or (starting_rank != 0 and (den.kind != "fox" or starting_rank != FOX_FOUNDER_RANK or starting_rank > record.rank)):
		return null
	if not is_finite(record.hp) or record.hp <= 0.0 or record.berserk != (den.hp == 0.0):
		return null
	if not _saved_position(record.point) or not _saved_position(record.previous):
		return null
	if record.destination != Vector2.INF and not _saved_position(record.destination):
		return null
	if not _is_timer(record.search_at) or not _is_timer(record.attack_at):
		return null
	if record.waypoint < 0 or (den.raid_city >= 0 and record.waypoint >= den.route.size()):
		return null
	var target: Variant = record.target
	if target is int:
		if target < 0 or target >= people.size():
			return null
		target = people[target]
		if not target is Object or not is_instance_valid(target):
			return null
	elif target != null and (not target is StringName or target != &"hero"):
		return null
	var beast := Beast.new()
	beast.id = record.id
	beast.den_id = den.id
	beast.kind = record.kind
	beast.born = record.born
	beast.starting_rank = starting_rank
	beast.rank = record.rank
	beast.hp = record.hp
	var saved_qi: Variant = record.get("qi", beast.max_qi())
	if not saved_qi is float or not is_finite(saved_qi) or saved_qi < 0.0 or saved_qi > beast.max_qi():
		return null
	beast.qi = saved_qi
	beast.point = record.point
	beast.previous = record.previous
	beast.face_toward(beast.point + (beast.point - beast.previous))
	beast.destination = record.destination
	beast.berserk = record.berserk
	beast.target = target
	beast.search_at = record.search_at
	beast.attack_at = record.attack_at
	beast.waypoint = record.waypoint
	return beast

func _saved_position(point: Vector2) -> bool:
	return point.is_finite() and _bounds.has_point(point)

static func _has_save_fields(record: Variant, fields: Dictionary) -> bool:
	if not record is Dictionary:
		return false
	for key in fields:
		if not record.has(key) or typeof(record[key]) != fields[key]:
			return false
	return true

static func _is_timer(value: float) -> bool:
	return is_finite(value) and value >= 0.0

func advance(delta: float, day: int) -> void:
	if day > _day:
		_day = day
		_advance_days()
	_time_buffer += maxf(0.0, delta)
	while _time_buffer >= STEP:
		_time_buffer -= STEP
		_clock += STEP
		for den: Den in _dens.values():
			if den.raid_city >= 0 and _clock >= den.raid_ends:
				_stop_raid(den)
			for beast in den.beasts:
				_advance_beast(beast, den)

func den_point(id: int) -> Vector2:
	var den: Den = _dens.get(id)
	return den.point if den != null and den.hp > 0.0 else Vector2.INF

func take_cleanup_order(city_index: int, reach: float) -> int:
	if city_index < 0 or city_index >= _cities.size():
		return -1
	var best := reach * reach
	var answer := -1
	for den: Den in _dens.values():
		if den.hp <= 0.0 or den.claimed:
			continue
		var distance := den.point.distance_squared_to(_cities[city_index])
		if distance <= best:
			best = distance
			answer = den.id
	if answer >= 0:
		_dens[answer].claimed = true
	return answer

func release_cleanup(id: int) -> void:
	if _dens.has(id):
		_dens[id].claimed = false

func cleanup_target(id: int, origin: Vector2, reach: float) -> Dictionary:
	var den: Den = _dens.get(id)
	if den == null or den.hp <= 0.0:
		return {}
	var best := reach * reach
	var animal: Beast
	for beast in den.beasts:
		var distance := beast.point.distance_squared_to(origin)
		if distance <= best:
			best = distance
			animal = beast
	if animal != null:
		return _target(animal.kind, animal.id, animal.point)
	if den.point.distance_squared_to(origin) <= reach * reach:
		return _target("den", den.id, den.point)
	return {}

func target_in_segment(from: Vector2, to: Vector2, width: float) -> Dictionary:
	var span := from.distance_to(to)
	var direction := from.direction_to(to)
	var best := INF
	var answer := {}
	for den: Den in _dens.values():
		if den.hp > 0.0:
			var distance := _contact(from, direction, span, den.point, DEN_HIT_RADIUS + width)
			if distance < best:
				best = distance
				answer = _target("den", den.id, from + direction * distance)
		for beast in den.beasts:
			var distance := _contact(from, direction, span, beast.point, beast.hit_radius() + width)
			if distance < best:
				best = distance
				answer = _target(beast.kind, beast.id, from + direction * distance)
	return answer

func beast_at(point: Vector2, reach: float) -> Dictionary:
	var best := reach * reach
	var answer := {}
	for beast: Beast in _beasts.values():
		var distance := point.distance_squared_to(beast.point)
		if distance <= best:
			best = distance
			answer = _target(beast.kind, beast.id, beast.point)
	return answer

func hero_step_is_clear(from: Vector2, to: Vector2, hero_radius: float) -> bool:
	var candidates := Rect2(from.min(to), (to - from).abs()).grow(1.0 + hero_radius)
	for beast: Beast in _beasts.values():
		if candidates.has_point(beast.point):
			var radius := hero_radius + beast.hit_radius() * 0.75
			if not WalkingCollision.step_is_clear(from, to, beast.point, Vector2.ONE * radius):
				return false
	return true

func hunt_target(origin: Vector2, reach: float, eligible: Callable) -> Beast:
	var best := reach * reach
	var nearest: Beast
	for beast: Beast in _beasts.values():
		var distance := origin.distance_squared_to(beast.point)
		if distance < best and eligible.call(beast):
			nearest = beast
			best = distance
	return nearest

func strike_segment(from: Vector2, to: Vector2, width: float, damage: float, day: int) -> Dictionary:
	var hit := target_in_segment(from, to, width)
	if not hit.is_empty():
		strike_target(hit.type, hit.id, damage, day)
	return hit

func strike_den(origin: Vector2, reach: float, damage: float, day: int) -> bool:
	var best := reach * reach
	var answer := -1
	for den: Den in _dens.values():
		var distance := den.point.distance_squared_to(origin)
		if den.hp > 0.0 and distance <= best:
			best = distance
			answer = den.id
	return answer >= 0 and strike_target("den", answer, damage, day)

func strike_target(type: String, id: int, damage: float, day: int, attacker: Variant = null) -> bool:
	if damage <= 0.0:
		return false
	if type == "den":
		var den: Den = _dens.get(id)
		if den == null or den.hp <= 0.0:
			return false
		den.hp = maxf(0.0, den.hp - damage)
		if den.hp <= 0.0:
			_destroy_den(den, day)
		return true
	var beast: Beast = _beasts.get(id)
	if beast == null or beast.kind != type:
		return false
	var losses := Cultivation.split_damage(beast.qi, beast.hp, damage)
	beast.qi -= losses.x
	beast.hp -= losses.y
	beast.hurt_at = _clock
	beast_damage.emit(beast.point, losses)
	if beast.hp <= 0.0:
		var den: Den = _dens[beast.den_id]
		den.beasts.erase(beast)
		_beasts.erase(beast.id)
		if den.leader_id == beast.id:
			_choose_fox_leader(den)
		beast_defeated.emit(beast)
	elif attacker != null and beast.target == null:
		beast.target = attacker
	return true

func visible_beast(id: int) -> Beast:
	return _beasts.get(id)

func is_pack_leader(beast: Beast) -> bool:
	var den: Den = _dens.get(beast.den_id)
	return den != null and den.leader_id == beast.id

func animation_time() -> float:
	return _clock + _time_buffer

func display_point(beast: Beast) -> Vector2:
	return beast.previous.lerp(beast.point, _time_buffer / STEP)

func markers(bounds: Rect2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for den: Den in _dens.values():
		var color: Color = MARKER_COLORS[den.kind]
		if den.hp > 0.0 and bounds.has_point(den.point):
			result.append({"point": den.point, "type": "den", "id": den.id, "radius": den.territory(),
				"hit_radius": DEN_HIT_RADIUS, "hp": den.hp, "color": color, "species": den.kind,
				"count": den.beasts.size(), "label": "%s · %d" % [DEN_NAMES[den.kind], den.beasts.size()],
				"raiding": den.raid_city >= 0})
		for beast in den.beasts:
			var point := display_point(beast)
			if not bounds.has_point(point):
				continue
			var cultivation := BEAST_HEART if beast.rank > 0 else ""
			var is_leader := den.leader_id == beast.id
			result.append({"point": point, "type": beast.kind, "id": beast.id,
				"radius": beast.hit_radius(), "hp": beast.hp, "berserk": beast.berserk,
				"age": _day - beast.born, "cultivation": cultivation, "rank": beast.rank,
				"color": Color("e26053") if beast.berserk else color,
				"label": beast.display_name(is_leader), "is_leader": is_leader,
				"raiding": den.raid_city >= 0})
	return result

func _advance_days() -> void:
	for den: Den in _dens.values():
		if den.hp <= 0.0 and den.replace_on >= 0 and den.replace_on <= _day:
			var point := _find_den_site(den.point, 95.0, 450.0)
			if not point.is_finite() and _valid_den_site(den.point, 15.0):
				point = den.point
			if point.is_finite():
				_add_den(point, den.kind, den.replace_on)
				den.replace_on = -1
	for den: Den in _dens.values():
		if den.hp > 0.0:
			while den.next_birth <= _day:
				_spawn_beasts(den, den.next_birth)
				den.next_birth += CYCLE_DAYS
			if den.raid_city < 0 and den.beasts.size() >= RAID_SIZE and _day >= den.next_raid:
				_start_raid(den)
		elif den.replace_on < 0 and den.beasts.is_empty():
			_dens.erase(den.id)
		for beast in den.beasts:
			@warning_ignore("integer_division")
			var rank := mini(30, beast.starting_rank + (_day - beast.born) / CYCLE_DAYS)
			var old_capacity := beast.max_qi()
			beast.hp += 7.0 * (rank - beast.rank)
			beast.rank = rank
			beast.qi = clampf(beast.qi + beast.max_qi() - old_capacity, 0.0, beast.max_qi())

func _add_den(point: Vector2, kind: String, born: int) -> void:
	var den := Den.new()
	den.id = _next_den
	_next_den += 1
	den.point = point
	den.kind = kind
	den.hp = 475.0 if kind == "bear" else 390.0
	den.next_birth = born + CYCLE_DAYS
	_dens[den.id] = den
	_spawn_beasts(den, born, FOX_FOUNDER_RANK if kind == "fox" else 0)

func _spawn_beasts(den: Den, born: int, founder_rank := 0) -> void:
	for index in COHORT_SIZE:
		var beast := Beast.new()
		beast.id = _next_beast
		_next_beast += 1
		beast.den_id = den.id
		beast.kind = den.kind
		beast.born = born
		beast.starting_rank = founder_rank if index == 0 else 0
		beast.rank = beast.starting_rank
		beast.hp = beast.max_hp()
		beast.qi = beast.max_qi()
		beast.point = _roam_point(den.point, minf(den.territory(), 28.0))
		beast.previous = beast.point
		beast.search_at = _clock + _random.randf_range(0.0, 1.0)
		beast.attack_at = _clock + _random.randf_range(0.0, 1.6)
		den.beasts.append(beast)
		_beasts[beast.id] = beast
	if den.kind == "fox" and den.leader_id == -1:
		_choose_fox_leader(den)

func _choose_fox_leader(den: Den) -> void:
	var leader: Beast
	for beast in den.beasts:
		if leader == null or beast.rank > leader.rank or (beast.rank == leader.rank and beast.id < leader.id):
			leader = beast
	den.leader_id = leader.id if leader != null else -1

func _destroy_den(den: Den, day: int) -> void:
	_stop_raid(den)
	den.claimed = false
	den.replace_on = maxi(_day, day) + CYCLE_DAYS
	for beast in den.beasts:
		beast.berserk = true
		beast.target = null
		beast.destination = Vector2.INF
		beast.search_at = _clock

func _find_den_site(near: Vector2, closest: float, farthest: float) -> Vector2:
	if near.is_finite():
		for attempt in 96:
			var candidate := near + Vector2.from_angle(_random.randf_range(0.0, TAU)) * _random.randf_range(closest, farthest)
			if _valid_den_site(candidate):
				return candidate
	for separation: float in [85.0, 36.0, 15.0]:
		for attempt in 256:
			var candidate := _bounds.position + _bounds.size * Vector2(_random.randf(), _random.randf())
			if _valid_den_site(candidate, separation):
				return candidate
	return Vector2.INF

func _valid_den_site(point: Vector2, separation := 85.0) -> bool:
	for city in _cities:
		if point.distance_squared_to(city) < 85.0 * 85.0:
			return false
	for den: Den in _dens.values():
		if den.hp > 0.0 and point.distance_squared_to(den.point) < separation * separation:
			return false
	return _on_land(point)

func _roam_point(origin: Vector2, reach: float) -> Vector2:
	for attempt in 8:
		var point := origin + Vector2.from_angle(_random.randf_range(0.0, TAU)) * _random.randf_range(2.0, reach)
		if _on_land(point):
			return point
	return origin

func _on_land(point: Vector2) -> bool:
	return _bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, _region) and bool(_land.call(point))

func _walkable(point: Vector2) -> bool:
	var tile := Vector2i(point.floor())
	if _walkable_tiles.has(tile):
		return _walkable_tiles[tile] and Geometry2D.is_point_in_polygon(point, _region)
	if _walkable_tiles.size() >= 16384:
		_walkable_tiles.clear()
	var walkable := _on_land(Vector2(tile) + Vector2(0.5, 0.5))
	_walkable_tiles[tile] = walkable
	return walkable and Geometry2D.is_point_in_polygon(point, _region)

func _advance_beast(beast: Beast, den: Den) -> void:
	beast.previous = beast.point
	var moving_to_city := den.raid_city >= 0
	if beast.rank > 0 and not moving_to_city and beast.target == null and _clock - beast.hurt_at >= 4.0:
		beast.qi = minf(beast.max_qi(), beast.qi + beast.max_qi() * 0.06 * STEP)
	var territory := den.territory() + 4.0
	var territorial := not moving_to_city and not beast.berserk
	var range_to_find := 12.0
	if beast.berserk:
		range_to_find = INF
	elif moving_to_city:
		range_to_find = 15.0
	var inside_territory := beast.point.distance_squared_to(den.point) <= territory * territory
	if beast.target == null and (not territorial or inside_territory) and _find_target.is_valid() and _clock >= beast.search_at:
		beast.target = _find_target.call(beast.point, range_to_find, beast.berserk)
		beast.search_at = _clock + _random.randf_range(0.7, 1.7)
	if beast.target != null and _target_position.is_valid():
		var target: Vector2 = _target_position.call(beast.target)
		var within_range := beast.berserk or beast.point.distance_squared_to(target) <= 23.0 * 23.0
		var inside_leash := not territorial or target.distance_squared_to(den.point) <= territory * territory
		if target.is_finite() and within_range and inside_leash:
			if beast.point.distance_squared_to(target) <= 1.75 * 1.75:
				if _hit_target.is_valid() and attack_ready(beast, target):
					_hit_target.call(beast.target, beast.attack(), beast.point)
			else:
				cancel_attack_windup(beast)
				_move(beast, target)
			return
		beast.target = null
		cancel_attack_windup(beast)
	if moving_to_city:
		_advance_raid(beast, den)
		return
	if not beast.destination.is_finite() or beast.point.distance_squared_to(beast.destination) < 0.75 * 0.75:
		beast.destination = _roam_point(den.point, den.territory() * (2.5 if beast.berserk else 1.0))
	_move(beast, beast.destination)

func _move(beast: Beast, destination: Vector2) -> void:
	var candidate := beast.point.move_toward(destination, beast.speed() * STEP)
	if _walkable(candidate):
		beast.face_toward(candidate)
		beast.point = candidate
		return
	var offset := candidate - beast.point
	for angle: float in [0.7, -0.7, 1.35, -1.35]:
		candidate = beast.point + offset.rotated(angle)
		if _walkable(candidate):
			beast.face_toward(candidate)
			beast.point = candidate
			return
	beast.destination = Vector2.INF

func _start_raid(den: Den) -> void:
	var order := range(_cities.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return den.point.distance_squared_to(_cities[a]) < den.point.distance_squared_to(_cities[b]))
	for index: int in order:
		var route := _route(den.point, _cities[index])
		if route.is_empty():
			continue
		den.raid_city = index
		den.route = route
		den.raid_ends = INF
		for beast in den.beasts:
			beast.waypoint = 0
			beast.target = null
		return
	den.next_raid = _day + CYCLE_DAYS

func _stop_raid(den: Den) -> void:
	den.raid_city = -1
	den.next_raid = _day + CYCLE_DAYS
	den.route.clear()
	for beast in den.beasts:
		beast.destination = Vector2.INF

func _advance_raid(beast: Beast, den: Den) -> void:
	var city := _cities[den.raid_city]
	if beast.point.distance_squared_to(city) <= RAID_REACH * RAID_REACH:
		den.raid_ends = minf(den.raid_ends, _clock + RAID_DURATION)
		if _hit_city.is_valid() and attack_ready(beast, city):
			_hit_city.call(den.raid_city, beast.attack(), beast.point)
		return
	cancel_attack_windup(beast)
	var goal := den.route[beast.waypoint]
	if beast.waypoint < den.route.size() - 1 and beast.point.distance_squared_to(goal) < 2.0 * 2.0:
		beast.waypoint += 1
		goal = den.route[beast.waypoint]
	_move(beast, goal)

func attack_ready(beast: Beast, target: Vector2) -> bool:
	beast.face_toward(target)
	if _clock < beast.attack_at:
		return false
	if not is_finite(beast.windup_until):
		beast.attack_started_at = _clock
		beast.attack_facing = beast.facing
		beast.windup_until = _clock + ATTACK_WINDUP
		attack_started.emit(beast.point, target)
		return false
	if _clock < beast.windup_until:
		return false
	beast.windup_until = -INF
	beast.attack_at = _clock + _random.randf_range(1.35, 2.2)
	return true

func cancel_attack_windup(beast: Beast) -> void:
	if is_finite(beast.windup_until):
		beast.windup_until = -INF
		beast.attack_started_at = -INF

func _route(from: Vector2, to: Vector2) -> PackedVector2Array:
	if _can_cross(from, to):
		return PackedVector2Array([to])
	# Triangle centers offer interior waypoints when the direct path crosses the coast.
	var graph := AStar2D.new()
	graph.add_point(0, from)
	graph.add_point(1, to)
	var triangles := Geometry2D.triangulate_polygon(_region)
	for index in range(0, triangles.size(), 3):
		var point := (_region[triangles[index]] + _region[triangles[index + 1]] + _region[triangles[index + 2]]) / 3.0
		if _on_land(point):
			graph.add_point(graph.get_available_point_id(), point)
	var points := graph.get_point_ids()
	for first in points:
		for second in points:
			if first < second and _can_cross(graph.get_point_position(first), graph.get_point_position(second)):
				graph.connect_points(first, second)
	var path := graph.get_point_path(0, 1)
	return path.slice(1) if not path.is_empty() else path

func _can_cross(from: Vector2, to: Vector2) -> bool:
	if not _on_land(from) or not _on_land(to):
		return false
	for index in _region.size():
		var next := (index + 1) % _region.size()
		if Geometry2D.segment_intersects_segment(from, to, _region[index], _region[next]) != null:
			return false
	var cuts := ceili(from.distance_to(to) / 30.0)
	for step in range(1, cuts):
		if not _on_land(from.lerp(to, float(step) / cuts)):
			return false
	return true

static func _target(type: String, id: int, point: Vector2) -> Dictionary:
	return {"point": point, "type": type, "id": id}

static func _contact(from: Vector2, direction: Vector2, span: float, center: Vector2, radius: float) -> float:
	var offset := center - from
	if offset.length_squared() <= radius * radius:
		return 0.0
	if span <= 0.0:
		return INF
	var projection := offset.dot(direction)
	var perpendicular := offset.length_squared() - projection * projection
	if projection < 0.0 or perpendicular > radius * radius:
		return INF
	var entry := projection - sqrt(maxf(0.0, radius * radius - perpendicular))
	return entry if entry <= span else INF
