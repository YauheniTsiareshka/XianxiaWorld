extends SceneTree

# godot --headless --path game --script res://tools/benchmark_wildlife.gd -- <campaign directory> [repeats] [single] [frames]
const Sim = preload("res://world_simulation.gd")
const Save = preload("res://game_save.gd")
const CASES := [[0, 5.0, 40], [150, 5.0, 40], [200, 5.0, 40], [200, 0.125, 120]]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not FileAccess.file_exists(args[0].path_join("continent.json")):
		printerr("Expected a directory with continent.json, day-150.sav and day-200.sav")
		quit(1)
		return
	var repeats := maxi(1, args[1].to_int()) if args.size() > 1 and args[1].is_valid_int() else 3
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("continent.json")))
	if not world is Dictionary:
		printerr("Invalid continent.json")
		quit(1)
		return
	print("day,step,steps,trial,microseconds,residents,beasts,worker_batches,sha256")
	var cases := [[200, 1.0 / 60.0, 600]] if "frames" in args else CASES
	for entry in cases:
		var sim := Sim.new()
		sim.load_map(world)
		var path := args[0].path_join("day-%d.sav" % entry[0])
		var snap := sim.save_state() if entry[0] == 0 and not FileAccess.file_exists(path) else Save.read(path)
		var first_hash := ""
		for trial in repeats:
			if not sim.restore_state(snap.duplicate(true)) or sim.wildlife == null:
				printerr("Cannot restore day ", entry[0])
				quit(1)
				return
			sim.wildlife.threaded = not ("single" in args)
			var start := Time.get_ticks_usec()
			for i in entry[2]:
				sim.advance(entry[1])
			var duration := Time.get_ticks_usec() - start
			var hash_state := HashingContext.new()
			hash_state.start(HashingContext.HASH_SHA256)
			hash_state.update(var_to_bytes(sim.save_state()))
			var digest := hash_state.finish().hex_encode()
			print("%d,%s,%d,%d,%d,%d,%d,%d,%s" % [entry[0], entry[1], entry[2], trial + 1,
				duration, sim.residents.size(), sim.wildlife._beasts.size(), sim.wildlife.parallel_batches, digest])
			if trial > 0 and digest != first_hash:
				printerr("Non-repeatable state at ", entry)
				quit(1)
				return
			first_hash = digest
	quit()
