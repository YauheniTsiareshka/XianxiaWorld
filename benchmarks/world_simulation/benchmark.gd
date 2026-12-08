extends SceneTree

const World = preload("res://world.gd")
const DEFAULT_POPULATION := 10000
const SEED := 714235
const PERIOD := 50.0

var population := DEFAULT_POPULATION

func _initialize() -> void:
	# Defer until the viewport can accept a Camera2D for the independence check.
	run.call_deferred()

func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not arguments.is_empty():
		var value := arguments[0].trim_prefix("--population=")
		if arguments.size() != 1 or value == arguments[0] or not value.is_valid_int() or int(value) < DEFAULT_POPULATION:
			printerr("Expected --population=<integer of at least 10000> after --.")
			quit(2)
			return
		population = int(value)
	var report := {
		"engine": Engine.get_version_info().string,
		"cpu": OS.get_processor_name(),
		"population": population,
		"sites": ceili(float(population) / World.AGENTS_PER_SITE),
		"world_size_m": [World.WORLD_SIZE_M, World.WORLD_SIZE_M],
		"ticks_per_second": World.TICKS_PER_SECOND,
		"seed": SEED,
		"everyday": measure("everyday", 320),
		"route_burst": measure("everyday", 150, 1000),
		"combat": measure("combat", 320),
		"mixed": measure("mixed", 320),
		"mixed_route_burst": measure("mixed", 150, 1000),
	}
	var proportional_valid := true
	if population > DEFAULT_POPULATION:
		@warning_ignore("integer_division")
		var scaled_burst := population / 10
		var scaled := measure("mixed", 150, scaled_burst)
		report["mixed_scaled_route_burst"] = scaled
		proportional_valid = (
			scaled.forced_path_queries == scaled_burst * 20
			and scaled.counters.paths >= scaled.initial_path_queries + scaled_burst * 20
			and scaled.counters.hits > 0
		)
	report["camera"] = compare_camera_paths()
	print("BENCHMARK_JSON ", JSON.stringify(report))
	var valid: bool = (
		report.everyday.counters.alive == population
		and report.everyday.counters.moved > 0
		and report.everyday.counters.meditation_ticks > 0
		and report.route_burst.forced_path_queries == 20000
		and report.route_burst.counters.paths >= report.route_burst.initial_path_queries + 20000
		and report.combat.counters.hits > 0
		and report.combat.counters.alive < population
		and report.mixed.counters.hits > 0
		and report.mixed.counters.moved > 0
		and report.mixed_route_burst.counters.hits > 0
		and report.mixed_route_burst.counters.paths >= report.mixed_route_burst.initial_path_queries + 20000
		and report.camera.matching_checksums
		and report.camera.visible_a > 0
		and report.camera.visible_b == 0
		and proportional_valid
	)
	quit(0 if valid else 1)

func measure(scenario: String, ticks: int, burst: int = 0) -> Dictionary:
	var world = World.new(population, SEED, scenario)
	var initial_paths: int = world.path_queries
	var timings := PackedInt64Array()
	var spike_timings := PackedInt64Array()
	var forced_path_queries := 0
	for index in range(ticks):
		var route_budget := burst if index >= 30 and index % 6 == 0 else 0
		var started := Time.get_ticks_usec()
		world.step(route_budget)
		var elapsed := Time.get_ticks_usec() - started
		if index >= 20:
			timings.append(elapsed)
		if route_budget > 0:
			spike_timings.append(elapsed)
			forced_path_queries += route_budget
	var result := {
		"timings": summarize(timings),
		"counters": world.counters(),
		"initial_path_queries": initial_paths,
	}
	if burst > 0:
		result["spike_timings"] = summarize(spike_timings)
		result["forced_path_queries"] = forced_path_queries
		result["queries_per_spike"] = burst
	return result

func summarize(timings: PackedInt64Array) -> Dictionary:
	var budget_misses := 0
	for timing in timings:
		if timing > PERIOD * 1000.0:
			budget_misses += 1
	timings.sort()
	return {
		"timed_ticks": timings.size(),
		"median_ms": timings[ceili(timings.size() * 0.50) - 1] / 1000.0,
		"p95_ms": timings[ceili(timings.size() * 0.95) - 1] / 1000.0,
		"max_ms": timings[-1] / 1000.0,
		"over_50ms": budget_misses,
	}

func compare_camera_paths() -> Dictionary:
	var world_a = World.new(population, SEED, "mixed")
	var world_b = World.new(population, SEED, "mixed")
	var camera := Camera2D.new()
	root.add_child(camera)
	var visible_a := 0
	var visible_b := 0
	var checks := 0
	var matching := world_a.digest() == world_b.digest()
	for index in range(120):
		world_a.step()
		world_b.step()
		var site_center: Vector2 = world_a.site_centers[(index * 73) % world_a.site_centers.size()]
		camera.position = site_center
		visible_a += world_a.visible_agents(Vector2i(camera.position)).size()
		camera.position = site_center + Vector2(0, world_b.site_spacing * 0.5)
		visible_b += world_b.visible_agents(Vector2i(camera.position)).size()
		if (index + 1) % 20 == 0:
			checks += 1
			matching = world_a.digest() == world_b.digest() and matching
	camera.queue_free()
	return {
		"visible_a": visible_a,
		"visible_b": visible_b,
		"checkpoints": checks,
		"matching_checksums": matching,
		"sha256": world_a.digest(),
	}
