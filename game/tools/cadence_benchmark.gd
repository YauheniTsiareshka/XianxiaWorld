extends SceneTree
# Compare builds against the same immutable checkpoint. Read only, no autosave.
const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Save = preload("res://game_save.gd")
const STEP := 5.0
var deliveries := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if args.is_empty() or not sim.restore_state(Save.read(args[0])):
		quit(1)
		return
	var initial := int(sim.migration.day)
	var days := int(args[1]) if args.size() > 1 else 5
	sim.society.freight_delivered.connect(func(_city, count): deliveries += count)
	sim.profile_ticks = true
	sim.society.profile_ticks = true
	var total := 0
	for d in range(initial + 1, initial + days + 1):
		var start := Time.get_ticks_usec()
		for i in roundi(Sim.SECONDS_PER_DAY / STEP):
			sim.advance(STEP)
		var us := Time.get_ticks_usec() - start
		total += us
		if sim.migration.day != d or sim.society.last_day != d:
			printerr("Clock mismatch at ",d)
			quit(1)
			return
		var beasts := 0
		var ranks := 0
		var fights := 0
		for den in sim.wildlife._dens.values():
			beasts += den.beasts.size()
		for p in sim.society.living:
			if p.cultivation != null:
				ranks += p.cultivation.rank
			if p.hurt_at >= sim.elapsed - Sim.SECONDS_PER_DAY:
				fights += 1
		print(JSON.stringify({"day":d,"us":us,"total":total,"timings":sim.timings,"residents":sim.society.timings,"living":sim.society.living.size(),"ranks":ranks,"hurt":fights,"beasts":beasts,"delivered":deliveries}))
	if args.has("--verify"):
		var due := 0
		var copy := Sim.new()
		copy.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
		if not copy.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))) or not copy.migration.unique_owners(copy.society,copy.provinces,copy.distant,copy.hero):
			printerr("FAIL snapshot round trip or ownership")
			quit(1)
			return
		for p in sim.society.living:
			var loaded = copy.society.all_people[p.social_id]
			if p.plan_at != loaded.plan_at or p.pending_practice != loaded.pending_practice:
				printerr("FAIL lost deadline or practice for ",p.uid)
				quit(1)
				return
			if loaded.plan_at > 0.0:
				if not copy.society.schedule.plans.get(loaded.plan_at,[]).has(loaded):
					printerr("FAIL unqueued plan")
					quit(1)
					return
				due += 1
		var start := copy.elapsed
		for i in 120:
			copy.advance(0.05)
		if not is_equal_approx(copy.elapsed - start,6.0):
			printerr("FAIL live clock")
			quit(1)
			return
		print("PASS restored ",due," plans and resumed with 120 short steps")
	quit()
