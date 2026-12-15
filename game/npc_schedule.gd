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
	for person in people:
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

static func interval(distance_squared: float) -> float:
	if distance_squared <= NEAR * NEAR:
		return 0.0
	return MIDDLE_INTERVAL if distance_squared <= FAR * FAR else FAR_INTERVAL

static func terrain(person: Resident, town: Town) -> float:
	if person.practice_point != person.point:
		person.practice_point = person.point
		person.practice_bonus = town.terrain_bonus(person.point)
	return person.practice_bonus
