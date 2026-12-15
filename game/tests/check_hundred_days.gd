extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Injury = preload("res://injury.gd")
const STEP := 5.0
const DAYS := 100
var sim := Sim.new()
var deliveries := [0, 0, 0]
var units := [0, 0, 0]
var hires := 0
var peak := 0
var cases := [0, 0, 0]
var recovered := 0
var previous := {}
var last_delivery := [0.0, 0.0, 0.0]
var failed := false

func _initialize() -> void:
	run.call_deferred()

func watch() -> void:
	sim.society.freight_delivered.connect(func(city: int, count: int) -> void:
		deliveries[city] += 1
		units[city] += count
		last_delivery[city] = sim.elapsed)
	sim.society.news_recorded.connect(func(message: String, _person, _city: int) -> void:
		if message.contains("нанял охрану"):
			hires += 1
			peak = maxi(peak, sim.society.escorts.size()))

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message, " at ", sim.elapsed)
		failed = true

func sample() -> void:
	var people := sim.society.all_people
	for i in people.size():
		var person := people[i]
		if not person.alive:
			continue
		var severity := person.injury().severity
		if severity != previous.get(i, 0):
			if severity == Injury.Severity.NONE:
				recovered += 1
			else:
				cases[severity] += 1
			previous[i] = severity

func report(day: int) -> void:
	var active := [0, 0, 0]
	var merchants := 0
	var guards := 0
	for person in sim.residents:
		check(person.point.is_finite() and person.silver >= 0 and person.health() > 0 and person.medicines[0] >= 0, person.person_name)
		active[person.injury().severity] += 1
		if person.task == &"merchant":
			merchants += 1
		if person.task == &"escort":
			guards += 1
	var pairs := sim.society.escorts
	check(guards == pairs.size(), "Orphan escort")
	for client in pairs:
		var guard := pairs[client]
		check(client.alive and client.task == &"merchant" and guard.alive and guard.task == &"escort" and pairs.find_key(guard) == client, "Invalid contract")
	print("day=", day, " time=", sim.clock_text(), " alive=", sim.residents.size(), " dead=", sim.society.all_people.size() - sim.residents.size(),
		" merchants=", merchants, " hires=", hires, " peak=", peak, " deliveries=", deliveries, " units=", units,
		" cases=", cases, " recovered=", recovered, " active=", active, " wall=", Time.get_ticks_msec() / 1000.0)
	if day % 10 == 0:
		for person in sim.residents:
			if person.task == &"merchant":
				print("  ", person.person_name, " ", person.point, " ", person.activity, " cargo=", person.medicines[0], " wallet=", person.silver)

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var start := sim.elapsed
	watch()
	report(0)
	for day in range(1, DAYS + 1):
		for tick in int(Sim.SECONDS_PER_DAY / STEP):
			sim.advance(STEP)
			sample()
		report(day)
		if day == 50:
			var state := sim.save_state()
			if sim.restore_state(bytes_to_var(var_to_bytes(state))):
				watch()
			else:
				check(false, "Day 50 reload")
	check(sim.elapsed == start + DAYS * Sim.SECONDS_PER_DAY, "Duration")
	check(units[1] > 0 and units[2] > 0, "Both import markets supplied")
	print("Last delivery times in elapsed days ", (last_delivery[1] - start) / Sim.SECONDS_PER_DAY, " ", (last_delivery[2] - start) / Sim.SECONDS_PER_DAY)
	if not failed:
		print("PASS: 100 days of world simulation")
	quit(1 if failed else 0)
