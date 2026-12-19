extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Distant = Sim.Distant
const Schedule = preload("res://npc_schedule.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var d := sim.distant
	check(d.areas.size() == 16 and not d.areas.has(7) and not d.areas.has(15) and not d.areas.has(17) and not d.areas.has(1), "No duplicate population in the detailed region")
	var legacy := sim.save_state()
	legacy.erase("distant")
	legacy.region.society.erase("pending_decisions")
	check(sim.restore_state(legacy), "Existing game initializes remote populations at the current date")
	# Independently exercise the trade model with every border reopened.
	d = Distant.new()
	d.setup(sim.region_layout, int(sim.seed), sim.elapsed/Sim.SECONDS_PER_DAY, Sim.SECONDS_PER_DAY, 17)
	d.relations.wars.clear()
	var start := sim.elapsed / Sim.SECONDS_PER_DAY
	d.advance(start + 1.0)
	var first: Dictionary = d.areas[1]
	var destination: Dictionary = d.areas[first.to]
	check(first.trip == Distant.Trip.OUTBOUND and first.goods == Distant.CARGO and first.sold == 0, "Cargo leaves before the first sale")
	var at: float = first.due
	d.advance(at - 0.00001)
	var before: int = destination.stock[first.product]
	var silver: int = destination.silver
	var origin: int = first.silver
	var midway := d.areas.duplicate(true)
	d.advance(at)
	check(first.trip == Distant.Trip.RETURNING and first.goods + first.lost + first.sold == Distant.CARGO, "No duplicated freight")
	check(first.sold > 0 and destination.stock[first.product] == before + first.sold and destination.silver == silver - first.cash, "Buyer pays on arrival")
	check(first.silver == origin and first.cash > 0, "Proceeds remain on the road")
	check(d.summary(1).contains("Из области"), "World map shows the return trip")
	var back := Distant.new()
	back.setup(sim.region_layout, int(sim.seed), at, Sim.SECONDS_PER_DAY, 17)
	back.relations.wars.clear()
	check(back.restore(d.areas, at), "Restore the return trip")
	var cargo_cash: int = first.cash
	var arrives: float = first.due
	back.advance(arrives - 0.00001)
	var before_return: int = back.areas[1].silver
	back.advance(arrives)
	var paid: int = back.areas[1].silver
	check(back.areas[1].cash == 0 and paid == before_return + cargo_cash, "Unload the returning caravan")
	back.advance(arrives)
	check(back.areas[1].silver == paid, "Replay the same date without paying twice")
	var restored := Distant.new()
	restored.setup(sim.region_layout, int(sim.seed), at - 0.00001, Sim.SECONDS_PER_DAY, 17)
	restored.relations.wars.clear()
	check(restored.restore(midway, at - 0.00001), "Restore a caravan in transit")
	midway[1].to = 17
	check(not restored.restore(midway, at - 0.00001), "Reject a nonexistent route")
	d.advance(at + 200)
	for tick in range(1, 2001):
		restored.advance(at + tick / 10.0)
	check(d.areas == restored.areas, "Same result from time skip and small advances")
	var total := 0
	for a in d.areas.values():
		total += a.silver + a.cash
		check(a.trained > 0 and a.deliveries > 0 and a.days >= 200, "Each distant region works and trades")
	check(total == Distant.INITIAL_SILVER * 19, "Silver is conserved including returning caravans")
	check(sim.restore_state(legacy), "Reset before live schedule test")
	var s := sim.society
	for i in Schedule.MIN_SPREAD:
		var p := s.new_traveler(Vector2(24500 + i, 85100))
		p.task = &"settlement_wait"
		p.activity = "Ожидает решения"
		s.add_person(p)
	s.next_decisions = sim.elapsed
	s.next_market_check = sim.elapsed
	sim.advance(0.05)
	check(s.schedule.pending() and s.schedule.market, "Busy world has queued decisions")
	var was := s.schedule.slot
	sim.advance(0.15)
	check(s.schedule.slot > was and s.schedule.pending(), "Decisions are spread over several ticks")
	var snapshot := sim.save_state()
	check(sim.restore_state(snapshot), "Reload the middle of a decision cycle")
	check(sim.save_state().region.society.pending_decisions == snapshot.region.society.pending_decisions, "Preserve remaining groups")
	var bad := snapshot.duplicate(true)
	bad.distant[2].silver += 1
	check(not sim.restore_state(bad) and sim.distant.areas == snapshot.distant, "Reject damaged regional accounts without changing the world")
	bad = snapshot.duplicate(true)
	bad.region.society.pending_decisions.batches[0] = PackedInt32Array([0, 0])
	check(not sim.restore_state(bad), "Reject duplicate scheduled residents")
	sim.advance(0.55)
	check(not sim.society.schedule.pending(), "Flush deferred decisions before the next cycle")
	if not failed:
		print("PASS: 19 regional economies, timed trade, money and cargo, calendar consistency, queued decisions and saves")
	quit(1 if failed else 0)
