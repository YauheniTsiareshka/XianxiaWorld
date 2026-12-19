extends RefCounted

signal beast_damage(point: Vector2, losses: Vector2)
signal beast_defeated(beast: Beast)
signal rescue(target: Variant, attacker: Variant, point: Vector2)
signal beast_slain(id: int, attacker: Variant)
signal attack_started(source: Vector2, target: Vector2)

const Cultivation = preload("res://cultivation_state.gd")
const WalkingCollision = preload("res://walking_collision.gd")

const Town = preload("res://region17_town.gd")
const ANCIENT_RANKS := [21, 23, 25, 26, 28, 30]
const INITIAL_DENS := 10
const FOX_DENS := 2
const EXTRA_DENS := 6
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
const FOUNDERS := 5
const COHORT_SIZE := 7
const CYCLE_DAYS := 30
const RAID_SIZE := 50
const BEAST_HEART := "Сердце зверя"
const STEP := 0.125
const SLEEP := 60.0
const CULTIVATE := 30.0
const ROAM := 10.0
const HUNT := 3.0
const RAID := 2.0
const PURSUE := 0.5
# 1 MiB of tile samples. Evict one old block at a time as the packs travel.
const BLOCK_SIDE := 32
const CACHE_BLOCKS := 1024
const MEDIUM_TICKS := 8
const DISTANT_TICKS := 32
const FULL_RADIUS := 48.0
const HERO_RADIUS := 200.0
const MEDIUM_RADIUS := 300.0
# Count updates, including repeated patrols in a long skip. For small groups
# the scheduling cost exceeds the time saved by parallel movement.
const PARALLEL_MIN := 1536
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
	var pursuit_goal := Vector2.INF
	var wander_at := 0.0
	var patrol_at := 0.0
	var resting := false
	# Static terrain can reject the same five moves for an entire raid.
	var blocked_from := Vector2.INF
	var blocked_goal := Vector2.INF
	var retry_at := 0.0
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
		if starting_rank >= ANCIENT_RANKS[0]:
			return "Древний " + SPECIES_NAMES[kind].to_lower()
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
	var idle_ticks := 0
	var checked_radius := -1.0
	var open_ground := false

	func territory() -> float:
		return 25.0 + 1.8 * beasts.size()

var threaded := true
# Optional headless counters. Patrol workers and shared work stay outside these timings.
var profile_active:=false
var active_us:={}
var active_steps:={}
var open_area: Callable
var parallel_batches := 0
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
var _walkable_blocks: Dictionary[Vector2i, PackedByteArray] = {}
var _block_order: Array[Vector2i] = []
var _next_block := 0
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
	_clear_terrain_cache()
	parallel_batches = 0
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
	_seed_extra_dens(day)
	_seed_ancients(day)

func _seed_ancients(day: int) -> void:
	var sites: Array[Den] = []
	for den: Den in _dens.values():
		if den.kind == "fox" or Town.Roster.SECTS.any(func(s): return den.point.distance_to(s.court) < 225):
			continue
		var remote := true
		for city in _cities:
			if city.distance_to(den.point) < 225:
				remote = false
				break
		if remote:
			sites.append(den)
	var original_state := _random.state
	# Seed three hunts around the sects for one recipe, then place the rest in the wilderness.
	for i in mini(sites.size(), ANCIENT_RANKS.size()):
		var court: Vector2 = Town.Roster.SECTS[i % Town.Roster.SECT_COUNT].court
		var best := sites[0]
		for den in sites:
			var distance := court.distance_squared_to(den.point)
			var current := court.distance_squared_to(best.point)
			if (distance < current if i < 3 else distance > current):
				best = den
		_spawn_beasts(best, day, ANCIENT_RANKS[i], 1)
		sites.erase(best)
	_random.state = original_state

func _seed_extra_dens(day: int) -> void:
	if _region.size() < 3 or not _land.is_valid():
		return
	var original_state := _random.state
	for index in EXTRA_DENS:
		var near := _cities[index % _cities.size()] if not _cities.is_empty() else Vector2.INF
		var point := _find_den_site(near, 310.0, 740.0)
		if point.is_finite():
			_add_den(point, SPECIES[index % SPECIES.size()], day)
	_random.state = original_state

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
			"route": den.route.duplicate(), "idle_ticks": den.idle_ticks,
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
			"pursuit_goal": beast.pursuit_goal,
			"wander_at": beast.wander_at, "patrol_at": beast.patrol_at, "resting": beast.resting,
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
	_clear_terrain_cache()
	parallel_batches = 0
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
	var idle: Variant = record.get("idle_ticks", 0)
	if not idle is int or idle < 0 or idle >= DISTANT_TICKS:
		return null
	den.idle_ticks = idle
	return den

func _restore_beast(record: Dictionary, den: Den, day: int, next_beast: int, people: Array, legacy: bool) -> Beast:
	if record.id < 0 or record.id >= next_beast or record.kind != den.kind:
		return null
	if record.born < 0 or record.born > day or record.rank < 0 or record.rank > 30:
		return null
	var starting_rank: Variant = 0 if legacy else record.get("starting_rank")
	if not starting_rank is int or starting_rank > record.rank:
		return null
	if starting_rank != 0 and (starting_rank != FOX_FOUNDER_RANK if den.kind == "fox" else starting_rank not in ANCIENT_RANKS):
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
	var patrol: Variant = record.get("patrol_at", 0.0)
	if not patrol is float or not _is_timer(patrol) or not record.get("resting", false) is bool:
		return null
	var pursuit: Variant = record.get("pursuit_goal", Vector2.INF)
	if not pursuit is Vector2 or (pursuit != Vector2.INF and not pursuit.is_finite()):
		return null
	beast.pursuit_goal = pursuit
	var wander: Variant = record.get("wander_at", 0.0)
	if not wander is float or not _is_timer(wander):
		return null
	beast.wander_at = wander
	beast.patrol_at = patrol
	beast.resting = record.get("resting", false)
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

# An empty observer list supplied by the world is meaningful. Standalone
# callers without visibility information retain full simulation.
func advance(delta: float, day: int, observers: Variant = null, hero := Vector2.INF) -> void:
	if day > _day:
		_day = day
		_advance_days()
	_time_buffer += maxf(0.0, delta)
	var ticks := floori(_time_buffer / STEP)
	if ticks == 0:
		return
	_time_buffer -= ticks * STEP
	var active: Array[Den] = []
	var positions := PackedVector2Array()
	if observers != null:
		for person in observers:
			if person.alive:
				positions.append(person.point)
	var batch := PatrolBatch.new()
	var coastal: Array[Patrol] = []
	for den: Den in _dens.values():
		if den.beasts.is_empty():
			continue
		var stride := 1 if observers == null else _detail(den, positions, hero)
		if stride == 1:
			den.idle_ticks = 0
			active.append(den)
			continue
		# Never apply a distant movement backlog next to a newly arrived player.
		den.idle_ticks = mini(den.idle_ticks, stride - 1)
		var first_tick := roundi(_clock / STEP) + stride - den.idle_ticks
		den.idle_ticks += ticks
		if den.idle_ticks < stride:
			continue
		@warning_ignore("integer_division")
		var count := den.idle_ticks / stride
		den.idle_ticks %= stride
		var radius := den.territory() + 4.0
		if den.checked_radius != radius:
			den.checked_radius = radius
			den.open_ground = open_area.is_valid() and open_area.call(den.point, radius)
		var job := Patrol.new(den, first_tick, stride, count, _random.seed)
		if den.open_ground:
			batch.jobs.append(job)
			batch.updates += den.beasts.size() * count
		else:
			coastal.append(job)
	var group := -1
	if threaded and batch.jobs.size() >= 2 and batch.updates >= PARALLEL_MIN and OS.get_processor_count() > 1:
		group = WorkerThreadPool.add_group_task(batch.run, batch.jobs.size(), 2, true, "Wildlife patrols")
		parallel_batches += 1
	# Only the main thread queries the terrain. Do it while workers patrol
	# the open ground, then join before any targeting or combat callbacks.
	for job in coastal:
		job.run(_walkable)
	if group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(group)
	else:
		for job in batch.jobs:
			job.run()
	var groups := split_march(active, positions, hero, ticks if observers != null else 0)
	for tick in ticks:
		_clock += STEP
		for i in active.size():
			var den := active[i]
			if den.raid_city >= 0 and _clock >= den.raid_ends:
				_stop_raid(den)
			var started:=Time.get_ticks_usec() if profile_active else 0
			for beast: Beast in groups[i]:
				_advance_beast(beast, den)
			if profile_active:
				active_us[den.kind]=active_us.get(den.kind,0)+Time.get_ticks_usec()-started
				active_steps[den.kind]=active_steps.get(den.kind,0)+groups[i].size()

# Residents stay in place during the internal 1/8 s wildlife steps. A raid
# farther than the maximum travel plus sight radius from anyone can march
# directly on certified open ground. Near towns and terrain use normal steps.
const MARCH_CELL := 64.0

func split_march(active: Array[Den], positions: PackedVector2Array, hero: Vector2, ticks: int) -> Array[Array]:
	var groups: Array[Array] = []
	var duration := ticks * STEP
	var occupied := {}
	var batch := ticks >= 4 and duration <= 5.0 and open_area.is_valid()
	if batch:
		for point in positions:
			occupied[Vector2i((point / MARCH_CELL).floor())] = true
	for den in active:
		if not batch or den.raid_city < 0 or den.raid_ends <= _clock + duration:
			groups.append(den.beasts)
			continue
		var detailed: Array[Beast] = []
		for b in den.beasts:
			if not march(b, den, occupied, hero, duration):
				detailed.append(b)
		groups.append(detailed)
	return groups

func march(b: Beast, den: Den, occupied: Dictionary, hero: Vector2, duration: float) -> bool:
	if b.target != null or b.berserk or is_finite(b.windup_until) or _clock - b.hurt_at < 4.0:
		return false
	var travel := b.speed() * duration
	var goal := den.route[b.waypoint]
	if travel + 16.0 >= MARCH_CELL or b.point.distance_to(hero) <= HERO_RADIUS + travel \
			or b.point.distance_to(_cities[den.raid_city]) <= travel + RAID_REACH \
			or b.point.distance_to(goal) <= travel + 2.0:
		return false
	var cell := Vector2i((b.point / MARCH_CELL).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			if occupied.has(Vector2i(x, y)):
				return false
	if not open_area.call(b.point, travel):
		return false
	b.face_toward(goal)
	b.previous = b.point.move_toward(goal, travel - b.speed() * STEP)
	b.point = b.point.move_toward(goal, travel)
	b.search_at = _clock + duration
	b.patrol_at = 0.0
	b.resting = false
	return true

func _detail(den: Den, positions: PackedVector2Array, hero: Vector2) -> int:
	if den.raid_city >= 0 or den.hp <= 0.0 or den.claimed:
		return 1
	var radius := den.territory() + 4.0
	var closest := den.point.distance_squared_to(hero)
	if closest <= (radius + HERO_RADIUS) ** 2:
		return 1
	var near := (radius + FULL_RADIUS) ** 2
	for point in positions:
		closest = minf(closest, den.point.distance_squared_to(point))
		if closest <= near:
			return 1
	for beast in den.beasts:
		if beast.target != null or beast.berserk or is_finite(beast.windup_until) or _clock - beast.hurt_at < 4.0:
			return 1
		# Displaced animals (e.g. after a raid) can encounter people far from home.
		if beast.point.distance_squared_to(den.point) > radius * radius:
			return 1
	return MEDIUM_TICKS if closest <= (radius + MEDIUM_RADIUS) ** 2 else DISTANT_TICKS

# Each job owns a disjoint pack until the barrier. No scene nodes, signals,
# world RNG, shared dictionaries or land callbacks on the pool.
class PatrolBatch:
	var jobs: Array[Patrol] = []
	var updates := 0

	func run(index: int) -> void:
		jobs[index].run()

class Patrol:
	var pack: Den
	var first: int
	var stride: int
	var count: int
	var world_seed: int

	func _init(den: Den, tick: int, interval: int, steps: int, key: int) -> void:
		pack = den
		first = tick
		stride = interval
		count = steps
		world_seed = key

	static func rest_time(beast: Beast, home: Vector2, seconds: float) -> float:
		if beast.point.distance_squared_to(home) > 12.0 * 12.0:
			return 0.0
		if beast.rank > 0 and beast.qi < beast.max_qi():
			return CULTIVATE
		# Wildlife time starts at the world's 08:00 spawn.
		var hour := fposmod(seconds * 24.0 / 600.0 + 8.0, 24.0)
		return SLEEP if hour >= 22.0 or hour < 5.0 else 0.0

	func run(walkable := Callable()) -> void:
		var random := RandomNumberGenerator.new()
		var radius := pack.territory()
		var duration := stride * STEP
		for i in count:
			# Same choices regardless of scheduling and outer time-step grouping.
			random.seed = world_seed ^ (pack.id * 1000000007) ^ (first + stride * i)
			var seconds := (first + stride * i) * STEP
			for beast in pack.beasts:
				if beast.rank > 0:
					var capacity := beast.max_qi()
					beast.qi = minf(capacity, beast.qi + capacity * 0.06 * duration)
				# Only unobserved, peaceful dens can rest. Keep movement and
				# qi accrual on the patrol clock between choices.
				if seconds >= beast.patrol_at:
					var pause := rest_time(beast, pack.point, seconds)
					beast.resting = pause > 0.0
					beast.patrol_at = seconds + (pause if beast.resting else ROAM)
					if not beast.resting:
						beast.destination = Vector2.INF
				if beast.resting or beast.point.distance_squared_to(beast.destination) < 0.5625:
					beast.previous = beast.point
					continue
				if not beast.destination.is_finite() or beast.point.distance_squared_to(beast.destination) < 0.5625 \
						or beast.destination.distance_squared_to(pack.point) > radius * radius:
					beast.destination = pack.point + Vector2.from_angle(random.randf_range(0, TAU)) * random.randf_range(2.0, radius)
					if walkable.is_valid() and not walkable.call(beast.destination):
						beast.destination = Vector2.INF
						continue
				var goal := beast.point.move_toward(beast.destination, beast.speed() * duration)
				if walkable.is_valid():
					var samples := ceili(beast.point.distance_to(goal) / 0.6)
					for j in range(1, samples + 1):
						if not walkable.call(beast.point.lerp(goal, float(j) / samples)):
							goal = beast.point
							beast.destination = Vector2.INF
							break
				beast.face_toward(goal)
				beast.point = goal
				beast.previous = goal

# A scout can see nearby dens only. Suggest a waypoint only when both legs
# clear the territory, so the party cannot keep re-routing around the same den.
func scout_detour(origin: Vector2, goal: Vector2) -> Vector2:
	for den: Den in _dens.values():
		if den.hp <= 0.0 or den.beasts.is_empty() or origin.distance_squared_to(den.point) > 80.0 * 80.0:
			continue
		var safe := den.territory() + 8.0
		var foot := Geometry2D.get_closest_point_to_segment(den.point, origin, goal)
		if foot.distance_to(den.point) >= safe or foot == origin or foot == goal:
			continue
		var side := den.point.direction_to(foot) if foot != den.point else origin.direction_to(goal).orthogonal()
		var via := den.point + side * (safe + 12.0)
		if via.distance_to(foot) > 60.0:
			continue
		if Geometry2D.get_closest_point_to_segment(den.point, origin, via).distance_to(den.point) >= safe \
				and Geometry2D.get_closest_point_to_segment(den.point, via, goal).distance_to(den.point) >= safe:
			return via
	return Vector2.INF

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

const HUNT_CELL := 160.0
var _hunt_cells: Dictionary[Vector2i, Array] = {}
var _index_hunts := false

# No wildlife movement takes place during the society decision phase.
# A kill can remove an animal, so verify membership before selecting it.
func begin_hunt_queries() -> void:
	_index_hunts = true

func end_hunt_queries() -> void:
	_index_hunts = false
	_hunt_cells.clear()

func hunt_target(origin: Vector2, reach: float, eligible: Callable) -> Beast:
	var best := reach * reach
	var nearest: Beast
	if not _index_hunts or reach > HUNT_CELL * 3.0:
		for beast: Beast in _beasts.values():
			var distance := origin.distance_squared_to(beast.point)
			if distance < best and eligible.call(beast):
				nearest = beast
				best = distance
		return nearest
	if _hunt_cells.is_empty():
		for beast: Beast in _beasts.values():
			var cell := Vector2i((beast.point / HUNT_CELL).floor())
			if not _hunt_cells.has(cell):
				_hunt_cells[cell] = []
			_hunt_cells[cell].append(beast)
	var low := Vector2i(((origin - Vector2.ONE * reach) / HUNT_CELL).floor())
	var high := Vector2i(((origin + Vector2.ONE * reach) / HUNT_CELL).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			if not _hunt_cells.has(cell):
				continue
			for beast: Beast in _hunt_cells[cell]:
				var distance := origin.distance_squared_to(beast.point)
				if distance > best or not _beasts.has(beast.id):
					continue
				if distance == best and (nearest == null or beast.id > nearest.id):
					continue
				if eligible.call(beast):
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
		if beast.target!=null and attacker!=null:
			rescue.emit(beast.target,attacker,beast.point)
		beast_slain.emit(beast.id,attacker)
	elif attacker != null and beast.target == null:
		beast.pursuit_goal = Vector2.INF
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

static func rank_for_age(starting_rank: int, age: int) -> int:
	# 1.3 levels per cycle. Round only the total, never each cycle.
	@warning_ignore("integer_division")
	return mini(30, starting_rank + (age * 13) / (CYCLE_DAYS * 10))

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
			var rank := rank_for_age(beast.starting_rank, _day - beast.born)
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
	_spawn_beasts(den, born, FOX_FOUNDER_RANK if kind == "fox" else 0, FOUNDERS)

func _spawn_beasts(den: Den, born: int, founder_rank := 0, count := COHORT_SIZE) -> void:
	for index in count:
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

func _clear_terrain_cache() -> void:
	_walkable_blocks.clear()
	_block_order.clear()
	_next_block = 0

func _walkable(point: Vector2) -> bool:
	var tile := Vector2i(point.floor())
	var key := Vector2i((point / BLOCK_SIDE).floor())
	var local := tile - key * BLOCK_SIDE
	var index := local.y * BLOCK_SIDE + local.x
	var block: PackedByteArray = _walkable_blocks.get(key, PackedByteArray())
	if block.is_empty():
		if _block_order.size() == CACHE_BLOCKS:
			_walkable_blocks.erase(_block_order[_next_block])
			_block_order[_next_block] = key
			_next_block = (_next_block + 1) % CACHE_BLOCKS
		else:
			_block_order.append(key)
		block.resize(BLOCK_SIDE * BLOCK_SIDE)
		_walkable_blocks[key] = block
	if block[index] == 0:
		block[index] = 2 if _on_land(Vector2(tile) + Vector2(0.5, 0.5)) else 1
	return block[index] == 2 and Geometry2D.is_point_in_polygon(point, _region)

func _advance_beast(beast: Beast, den: Den) -> void:
	beast.previous = beast.point
	if beast.patrol_at > 0.0:
		beast.resting = false
		beast.patrol_at = 0.0
		beast.wander_at = 0.0
		beast.search_at = _clock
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
		beast.pursuit_goal = Vector2.INF
		beast.target = _find_target.call(beast.point, range_to_find, beast.berserk)
		beast.search_at = _clock + (PURSUE if beast.berserk else (RAID if moving_to_city else HUNT))
	if beast.target != null and _target_position.is_valid():
		var target: Vector2 = _target_position.call(beast.target)
		var within_range := beast.berserk or beast.point.distance_squared_to(target) <= 23.0 * 23.0
		var inside_leash := not territorial or target.distance_squared_to(den.point) <= territory * territory
		if target.is_finite() and within_range and inside_leash:
			if beast.point.distance_squared_to(target) <= 1.75 * 1.75:
				beast.pursuit_goal = Vector2.INF
				if _hit_target.is_valid() and attack_ready(beast, target):
					_hit_target.call(beast.target, beast.attack(), beast.point)
			else:
				cancel_attack_windup(beast)
				# Check actual reach and target validity every combat tick.
				# Refresh the pursuit order twice per second or on obstruction.
				if _clock >= beast.search_at or not beast.pursuit_goal.is_finite() \
						or beast.point == beast.blocked_from or beast.point == beast.pursuit_goal:
					beast.pursuit_goal = target
					beast.search_at = _clock + PURSUE
				_move(beast, beast.pursuit_goal)
			return
		beast.target = null
		beast.pursuit_goal = Vector2.INF
		beast.search_at = _clock
		cancel_attack_windup(beast)
	if moving_to_city:
		_advance_raid(beast, den)
		return
	if not beast.destination.is_finite() or beast.point.distance_squared_to(beast.destination) < 0.75 * 0.75:
		if _clock < beast.wander_at and beast.destination.is_finite() and not beast.berserk:
			return
		beast.wander_at = _clock + ROAM
		beast.destination = _roam_point(den.point, den.territory() * (2.5 if beast.berserk else 1.0))
	_move(beast, beast.destination)

func _move(beast: Beast, destination: Vector2) -> void:
	if beast.point == beast.blocked_from and destination == beast.blocked_goal and _clock < beast.retry_at:
		return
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
	beast.blocked_from = beast.point
	beast.blocked_goal = destination
	beast.retry_at = _clock + (PURSUE if beast.target != null else RAID)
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
			beast.search_at = _clock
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
