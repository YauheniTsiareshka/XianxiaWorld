extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Resident = Sim.TownResident
const Schedule = preload("res://npc_schedule.gd")
var sim := Sim.new()
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	var s := sim.society
	s.next_decisions = sim.elapsed + 10.0
	var first := s.all_people.size()
	for i in Schedule.MIN_PARALLEL + 2:
		var point := sim.town.portals[1] + Vector2.RIGHT * 0.01 * i
		if i < 2:
			point = sim.hero_point + Vector2.UP * (10.0 if i == 0 else 240.0)
		var p := Resident.new("Практик %d" % i, "Горожанин", "", point, 0, -1, Resident.BEGINNER)
		p.managed = true
		p.task = &"settlement_wait"
		p.meditating = true
		s.add_person(p)
	var near := s.all_people[first]
	var middle := s.all_people[first + 1]
	var far := s.all_people[first + 2]
	sim.advance(0.0625)
	check(near.pending_practice == 0.0 and middle.pending_practice == 0.0625 and far.pending_practice == 0.0625, "Three practice tiers")
	sim.advance(0.0625)
	check(middle.pending_practice == 0.0 and far.pending_practice == 0.125, "Middle practice interval")
	var snapshot := sim.save_state()
	s.threaded_npcs = false
	sim.advance(0.375)
	check(far.pending_practice == 0.0 and far.cultivation.manual_progress[0] > 0.0, "Distant practice earns knowledge")
	var expected := var_to_bytes(far.cultivation.save_state())
	check(sim.restore_state(snapshot), "Reload a partially elapsed practice period")
	s = sim.society
	far = s.all_people[first + 2]
	check(far.pending_practice == 0.125, "Preserve time across load")
	sim.advance(0.375)
	check(OS.get_processor_count() <= 1 or s.npc_batches == 1, "Parallel group ran")
	check(expected == var_to_bytes(far.cultivation.save_state()), "Same cultivation after worker and serial processing")
	sim.advance(0.0625)
	var before := far.cultivation.manual_progress[0]
	s.damage_person(far, 1)
	check(far.pending_practice == 0.0 and far.cultivation.manual_progress[0] > before, "Damage settles elapsed practice")
	var invalid := snapshot.duplicate(true)
	invalid.region.society.people[first + 2].pending_practice = INF
	check(not sim.restore_state(invalid), "Reject invalid elapsed time")
	check(sim.restore_state(initial), "Reset before work")
	check_pay()
	check_spatial_index()
	check_walk()
	check_hunt_index()
	if not failed:
		print("PASS: three NPC tiers, serial and worker practice, interruption, save, shift events and collision cells")
	quit(1 if failed else 0)

func check_pay() -> void:
	var s := sim.society
	var worker := s.new_traveler(sim.town.portals[1])
	worker.home_city = 1
	worker.task = &"craft"
	worker.shift_ends_at = sim.elapsed + 1.0
	var wallet := worker.silver
	var id := s.all_people.size()
	s.add_person(worker)
	s.schedule.book(worker)
	s.schedule.book(worker)
	s.next_decisions = sim.elapsed
	sim.advance(0.25)
	check(worker.silver == wallet, "No early payment")
	check(sim.restore_state(sim.save_state()), "Load a booked job")
	s = sim.society
	worker = s.all_people[id]
	sim.advance(0.75, worker)
	check(worker.silver == wallet, "Postpone payment during conversation")
	sim.advance(0.75)
	check(worker.silver == wallet + s.CRAFT_WAGE and worker.shift_ends_at == 0.0, "Pay once after conversation")
	check(not s.schedule.due(sim.elapsed + 10.0).has(worker), "Do not repeat payment")
	worker.task = &"craft"
	worker.shift_ends_at = sim.elapsed + 1.0
	s.schedule.book(worker)
	worker.task = &"idle"
	check(not s.schedule.due(sim.elapsed + 2.0).has(worker), "Cancelled orders are discarded")

func check_spatial_index() -> void:
	var s := sim.society
	var start := sim.town.portals[1]
	var p := s.new_traveler(start)
	s.add_person(p)
	p.point += Vector2.RIGHT * 20.0
	s.sync_bodies()
	check(not s.nearby_bodies(start, Vector2.ONE).has(p), "No phantom collision after relocation")
	check(s.nearby_bodies(p.point, Vector2.ONE).count(p) == 1, "New cell contains one resident")
	s.damage_person(p, 1000000.0)
	check(not s.nearby_bodies(p.point, Vector2.ONE).has(p), "Dead body no longer blocks pedestrians")

func check_walk() -> void:
	var s := sim.society
	var origin := Vector2(24698, 85290)
	var walker := s.new_traveler(origin)
	walker.task = &"visit_home"
	walker.home_city = 0
	walker.path.append(origin + Vector2.UP * 14)
	s.add_person(walker)
	s.next_decisions = sim.elapsed + 10.0
	sim.advance(0.0625)
	check(walker.pending_walk == 0.0625 and walker.point == origin, "Quiet walker waits for a distant tick")
	sim.advance(0.0625)
	check(walker.pending_walk == 0.0 and walker.point.y < origin.y, "Distant walk resumes")
	sim.hero_point = walker.point + Vector2.RIGHT * 5.0
	var previous := walker.point
	sim.advance(0.03125)
	check(walker.pending_walk == 0.0 and walker.point != previous, "Approaching player wakes walker")

func check_hunt_index() -> void:
	var w := sim.wildlife
	var centre := Vector2(24000, 83200)
	var first := w.visible_beast(0)
	var second := w.visible_beast(1)
	first.point = centre + Vector2.RIGHT
	second.point = centre + Vector2.LEFT
	var eligible := func(b): return b == first or b == second
	var expected := w.hunt_target(centre, 10.0, eligible)
	w.begin_hunt_queries()
	check(w.hunt_target(centre, 10.0, eligible) == expected, "Cell boundary preserves tie order")
	w.strike_target(first.kind, first.id, 1000000.0, 0)
	check(w.hunt_target(centre, 10.0, eligible) == second, "Ignore a beast killed during decisions")
	w.end_hunt_queries()
