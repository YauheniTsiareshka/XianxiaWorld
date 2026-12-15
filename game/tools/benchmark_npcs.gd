extends SceneTree

# Use a private copy of day 200 for every trial. No writes to the campaign.
const Sim = preload("res://world_simulation.gd")
const Save = preload("res://game_save.gd")
const Resident = Sim.TownResident
const CASES := [[403, 1.0 / 60.0, 180], [403, 0.125, 120], [403, 5.0, 40],
	[1000, 0.125, 12], [5000, 0.125, 12], [10000, 0.125, 12]]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Expected campaign directory [trials] [single] [stress|normal]")
		quit(1)
		return
	var repeats := maxi(1, args[1].to_int()) if args.size() > 1 and args[1].is_valid_int() else 3
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("continent.json")))
	var snapshot := Save.read(args[0].path_join("day-200.sav"))
	if not world is Dictionary or snapshot.is_empty():
		printerr("Missing map or day-200.sav")
		quit(1)
		return
	var sim := Sim.new()
	sim.load_map(world)
	print("population,step,steps,trial,total_us,p50_us,p95_us,worker_batches,sha256")
	for scenario in CASES:
		var count: int = scenario[0]
		if ("stress" in args and count == 403) or ("normal" in args and count != 403):
			continue
		var digest := ""
		for trial in repeats:
			if not sim.restore_state(snapshot.duplicate(true)) or not add_load(sim, count):
				printerr("Cannot prepare ", count)
				quit(1)
				return
			var society := sim.society
			if "single" in args:
				society.set("threaded_npcs", false)
			var samples := PackedInt64Array()
			var total := 0
			for i in scenario[2]:
				var start := Time.get_ticks_usec()
				sim.advance(scenario[1])
				var duration := Time.get_ticks_usec() - start
				samples.append(duration)
				total += duration
			samples.sort()
			var state := HashingContext.new()
			state.start(HashingContext.HASH_SHA256)
			state.update(var_to_bytes(sim.save_state()))
			var checksum := state.finish().hex_encode()
			var batches: Variant = society.get("npc_batches")
			print("%d,%s,%d,%d,%d,%d,%d,%d,%s" % [count, scenario[1], scenario[2], trial + 1,
				total, samples[ceili(samples.size() * 0.5) - 1], samples[ceili(samples.size() * 0.95) - 1],
				0 if batches == null else batches, checksum])
			if trial > 0 and digest != checksum:
				printerr("Different outcomes for identical inputs")
				quit(1)
				return
			digest = checksum
			sim.clear_combat_visuals()
	quit()

# Add a reproducible mix of travellers, resting settlers and cultivators.
# Keep the original population, trade, wildlife and combat in the simulation.
func add_load(sim: Sim, count: int) -> bool:
	var original := sim.residents.size()
	if count == 403:
		return original == count
	var id := 0
	for y in range(65000, 86000, 24):
		for x in range(21000, 36000, 24):
			if original + id >= count:
				return original + id == count
			var point := Vector2(x, y)
			if not Geometry2D.is_point_in_polygon(point, sim.region_outline) or not sim.is_regional_land(point):
				continue
			var destination := point + Vector2.RIGHT * 18
			if not sim.is_regional_land(destination) or sim.town.route_crossed(point, destination):
				continue
			var training := id % 3 == 0
			var person := Resident.new("Тест %d" % id, "Переселенец", "", point, 0, -1,
				Resident.BEGINNER if training else Resident.MORTAL)
			person.managed = true
			person.last_income_at = sim.elapsed
			person.task = &"settlement_wait"
			person.meditating = training
			if id % 3 == 1:
				person.task = &"visit_home"
				person.home_city = 1
				person.path.append(destination)
			sim.society.add_person(person)
			id += 1
	return false
