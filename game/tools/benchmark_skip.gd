extends SceneTree

const Sim = preload("res://world_simulation.gd")
const View = preload("res://world_view.gd")
const Generator = preload("res://world_generator.gd")

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	sim.hero.learn_manual(0)
	sim.hero_point = Vector2(24713, 85575)
	sim.toggle_hero_meditation()
	var days := OS.get_cmdline_user_args()
	var count := maxi(1, days[0].to_int()) if not days.is_empty() else 2
	for day in count:
		var start := Time.get_ticks_usec()
		var end := sim.elapsed + Sim.SECONDS_PER_DAY
		while sim.elapsed < end:
			sim.advance(minf(View.SKIP_STEP, end - sim.elapsed))
		var ms := (Time.get_ticks_usec() - start) / 1000.0
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes(sim.save_state()))
		print("day=%d ms=%.1f events=%d sha256=%s" % [day + 1, ms, sim.world_events.size(), digest.finish().hex_encode()])
	quit()
