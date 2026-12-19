extends RefCounted

const Resident = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const DAY := 600.0
const NEAR := 120.0
const FAR := 400.0
const MIDDLE_INTERVAL := 0.125
const FAR_INTERVAL := 0.5
const MIN_PARALLEL := 384
const CHUNK := 64
const PERIOD := 0.75
const SLOTS := 10
const MIN_SPREAD := 128

const PLAN_SECONDS := [30.0, 15.0, 7.5, 3.75, 1.5, PERIOD]
const ROUTINES := [&"", &"idle", &"camp", &"sect", &"crimson", &"settlement_wait"]

static func plan_interval(rank: int) -> float:
	return PLAN_SECONDS[clampi(ceili(rank / 10.0), 0, PLAN_SECONDS.size()-1)]

# Limit discretionary choices only. Never defer a job, a fight or an order.
static func quiet(p: Resident, now: float) -> bool:
	return p.task in ROUTINES and p.path.is_empty() and not p.walk_goal.is_finite() \
		and not p.paid_guard and not p.guard_defending and p.den_order < 0 and p.rival == null \
		and not p.admission.pending() and p.shift_ends_at <= 0.0 and p.office != &"portal" \
		and (p.merits == null or p.merits.band.is_empty()) and now - maxf(p.hurt_at, p.strike_at) >= 3.0

# Deadlines are absolute game times. Rebuild buckets from the individual saves.
# Task changes invalidate old entries by clearing plan_at. A stale entry can
# never release an NPC booked for a later time.
var plan_times: Array[float] = []
var plans := {}

func enqueue(p: Resident) -> void:
	if not plans.has(p.plan_at):
		plan_times.insert(plan_times.bsearch(p.plan_at), p.plan_at)
		plans[p.plan_at] = []
	plans[p.plan_at].append(p)

func release(now: float) -> void:
	while not plan_times.is_empty() and plan_times[0] <= now:
		var deadline: float = plan_times.pop_front()
		for p: Resident in plans[deadline]:
			if p.plan_at == deadline:
				p.plan_at = 0.0
		plans.erase(deadline)

static func distance_factor(squared: float) -> int:
	if squared <= NEAR * NEAR:
		return 1
	if squared <= 500.0 * 500.0:
		return 2
	return 4 if squared <= 2000.0 * 2000.0 else 8

static func approach(p: Resident, hero: Vector2) -> void:
	if p.plan_at > 0.0 and p.plan_factor > 1 and distance_factor(p.point.distance_squared_to(hero)) < p.plan_factor:
		p.plan_at = 0.0

func plan_due(p: Resident, now: float, hero := Vector2.ZERO) -> bool:
	if not quiet(p, now):
		p.plan_at = 0.0
		return true
	if p.plan_at > now:
		return false
	p.plan_factor = distance_factor(p.point.distance_squared_to(hero))
	var interval := plan_interval(p.cultivation.rank if p.cultivation != null else 0) * p.plan_factor
	# Stable phase by roster id, without consuming gameplay RNG. Subsequent
	# deadlines stay aligned when a coarse simulation step overshoots a slot.
	var phase := posmod(p.social_id * 37, maxi(1, roundi(interval / PERIOD))) * PERIOD
	p.plan_at = (floor((now - phase) / interval) + 1.0) * interval + phase
	# Timetabled lessons and workshop shifts take priority over a long wait.
	if p.task in [&"sect", &"crimson"]:
		var day_start := floorf(now / DAY) * DAY
		for hour in [2, 6, 10, 14, 18, 21, 24]:
			var change: float = day_start + hour * DAY / 24.0
			if change > now:
				p.plan_at = minf(p.plan_at, change)
				break
	enqueue(p)
	return true

# Round-robin within one decision period. Hold references, not positions
# in the living array, which changes when someone dies.
var groups: Array[Array] = []
var slot := SLOTS
var market := false

func pending() -> bool:
	return slot < SLOTS

func start(check_market: bool) -> void:
	slot = 0
	market = check_market
	groups.clear()
	for i in SLOTS:
		var members: Array[Resident] = []
		groups.append(members)

func snapshot(indices: Dictionary) -> Dictionary:
	if not pending():
		return {}
	var batches := []
	for i in range(slot, SLOTS):
		var ids := PackedInt32Array()
		for p: Resident in groups[i]:
			if p.alive:
				ids.append(indices[p])
		batches.append(ids)
	return {"market": market, "batches": batches}

func restore(data: Variant, people: Array[Resident]) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	if not data.get("market") is bool or not data.get("batches") is Array \
			or data.batches.is_empty() or data.batches.size() > SLOTS:
		return false
	start(data.market)
	slot = SLOTS - data.batches.size()
	var seen := {}
	for i in data.batches.size():
		var ids: Variant = data.batches[i]
		if not ids is PackedInt32Array:
			return false
		for id in ids:
			if id < 0 or id >= people.size() or not people[id].alive or seen.has(id):
				return false
			seen[id] = true
			groups[slot + i].append(people[id])
	return true

# Only independent practice is allowed on workers. Each cultivation state
# belongs to one resident. Notifications, breakthroughs and payments run
# in the original resident order after the barrier.
class Practice:
	var pupils: Array[Resident] = []
	var durations := PackedFloat64Array()
	var bonuses := PackedFloat64Array()
	var ranks := PackedInt32Array()

	func add(p: Resident, seconds: float, bonus: float) -> void:
		pupils.append(p)
		durations.append(seconds / DAY)
		bonuses.append(bonus)
		ranks.append(p.cultivation.rank)

	func chunk(index: int) -> void:
		for i in range(index * CHUNK, mini(pupils.size(), (index + 1) * CHUNK)):
			pupils[i].practice(durations[i], bonuses[i])

	func run(threaded: bool) -> bool:
		var chunks := ceili(float(pupils.size()) / CHUNK)
		if threaded and pupils.size() >= MIN_PARALLEL and OS.get_processor_count() > 1:
			var group := WorkerThreadPool.add_group_task(chunk, chunks, 2, true, "NPC practice")
			WorkerThreadPool.wait_for_group_task_completion(group)
			return true
		for i in chunks:
			chunk(i)
		return false

# A pending shift is also recorded on its owner. Rebuild the transient
# calendar on load, including changes to the saved clock scale.
var deadlines: Array[float] = []
var orders := {}

func book(person: Resident) -> void:
	var deadline := person.shift_ends_at
	if deadline <= 0.0:
		return
	if not orders.has(deadline):
		deadlines.insert(deadlines.bsearch(deadline), deadline)
		orders[deadline] = {}
	orders[deadline][person] = person.task

func rebuild(people: Array[Resident], shifts: Array[StringName]) -> void:
	deadlines.clear()
	orders.clear()
	plans.clear()
	plan_times.clear()
	for person in people:
		if person.plan_at > 0.0:
			enqueue(person)
		if person.task == &"craft" or person.task in shifts:
			book(person)

func due(now: float) -> Dictionary:
	var ready := {}
	while not deadlines.is_empty() and deadlines[0] <= now:
		var deadline: float = deadlines.pop_front()
		var jobs: Dictionary = orders[deadline]
		orders.erase(deadline)
		for p: Resident in jobs:
			if p.alive and p.task == jobs[p] and p.shift_ends_at == deadline:
				ready[p] = true
	return ready

# Do not defer across a rank, a readiness threshold or a court reward.
# The learned secondary manual can only shorten the time spent on the primary.
static func practice_span(p: Resident, bonus: float) -> float:
	var c := p.cultivation
	if c == null or c.injured or c.ready_for_pill():
		return 0.0
	var span := Resident.PRACTICE_LIMIT
	if c.can_gain_knowledge():
		var rate := c.manual_knowledge_rate(1.0, bonus)
		if rate > 0.0:
			var left := c.BREAKTHROUGH_TARGET - c.breakthrough if c.awaiting_breakthrough() else c.knowledge_target() - c.manual_progress[c.active_manual]
			span = minf(span, DAY * maxf(0.0, left) / rate)
	if p.merits != null and p.office == &"disciple":
		if p.merits.task == Resident.Merits.Task.COURT:
			span = minf(span, Resident.Merits.PRACTICE_TIME - p.merits.progress)
		elif p.merits.available(Resident.Merits.Task.COURT, p.life.today):
			span = minf(span, Resident.Merits.PRACTICE_TIME)
	return span

static func interval(distance_squared: float) -> float:
	if distance_squared <= NEAR * NEAR:
		return 0.0
	return MIDDLE_INTERVAL if distance_squared <= FAR * FAR else FAR_INTERVAL

static func terrain(person: Resident, town: Town) -> float:
	if person.practice_point != person.point:
		person.practice_point = person.point
		person.practice_bonus = town.terrain_bonus(person.point)
	return person.practice_bonus
