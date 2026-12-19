extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Save = preload("res://game_save.gd")
const DAYS := 1000
const STEP := 5.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Expected directory containing continent.json and day-200.sav")
		quit(1)
		return
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("continent.json")))
	var snapshot := Save.read(args[0].path_join("day-200.sav"))
	if not world is Dictionary or snapshot.is_empty():
		quit(1)
		return
	var sim := Sim.new()
	sim.load_map(world)
	if not sim.restore_state(snapshot.duplicate(true)) or sim.distant.areas.size() != 19:
		quit(1)
		return
	var count := 0
	for a in sim.distant.areas.values():
		count += a.people
	print("detailed=", sim.residents.size(), " aggregate=", count, " total=", count + sim.residents.size())
	print("regions,trial,days,elapsed_us,deliveries,units_sold,units_lost")
	# The long test advances ONLY regional accounts. The paired shorter test
	# includes the full simulation of the Crane region, including animals.
	for trial in 3:
		var d := sim.distant
		var start := sim.elapsed
		var t := Time.get_ticks_usec()
		for i in range(1, roundi(DAYS * Sim.SECONDS_PER_DAY / STEP) + 1):
			d.advance((start + STEP * i) / Sim.SECONDS_PER_DAY)
		report(d, 19, trial, DAYS, Time.get_ticks_usec() - t)
		if not sim.restore_state(snapshot.duplicate(true)):
			quit(1)
			return
	var reference := PackedByteArray()
	for trial in 3:
		for enabled in ([false, true] if trial % 2 == 0 else [true, false]):
			if not sim.restore_state(snapshot.duplicate(true)):
				quit(1)
				return
			if not enabled:
				sim.distant = Sim.Distant.new()
			var t := Time.get_ticks_usec()
			for i in roundi(Sim.SECONDS_PER_DAY / STEP):
				sim.advance(STEP)
			report(sim.distant, 20 if enabled else 1, trial, 1, Time.get_ticks_usec() - t)
			var result := sim.save_state()
			result.erase("distant")
			var bytes := var_to_bytes(result)
			if not reference.is_empty() and reference != bytes:
				printerr("Regional accounts changed the detailed simulation")
				quit(1)
				return
			reference = bytes
	quit()

func report(d: Sim.Distant, regions: int, trial: int, days: int, duration: int) -> void:
	var arrivals := 0
	var sold := 0
	var lost := 0
	for a in d.areas.values():
		arrivals += a.deliveries
		sold += a.sold
		lost += a.lost
	print("%d,%d,%d,%d,%d,%d,%d" % [regions, trial + 1, days, duration, arrivals, sold, lost])
