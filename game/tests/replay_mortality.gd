extends "res://tests/audit_mortality.gd"

# Compare equal intervals from the same world snapshots. The save format
# omits attacks in flight, so both sides of each comparison start by loading.
func run() -> void:
	var options := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=", true, 1)
		if pair.size() == 2:
			options[pair[0]] = pair[1]
	var folder: String = options.get("--checkpoints", "")
	var days: String = options.get("--days", "30")
	var span := int(options.get("--span", "1"))
	var step := float(options.get("--step", "5"))
	if folder.is_empty() or span <= 0 or step not in [0.125, 1.0, 5.0]:
		printerr("FAIL: Supply a checkpoint folder, positive span and step of 0.125, 1 or 5 seconds.")
		quit(1)
		return
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	for label in days.split(","):
		var day := int(label)
		var file := FileAccess.open(folder.path_join("day-%03d.bin" % day), FileAccess.READ)
		if file == null or not sim.restore_state(file.get_var()):
			printerr("FAIL: Cannot load day ", day)
			quit(1)
			return
		file.close()
		var start := sim.elapsed
		var initial_dead := sim.society.all_people.size() - sim.residents.size()
		last_at.clear()
		last_tick.clear()
		fatalities = 0
		watch()
		print("START ", day, " step=", step, " days=", span)
		for tick in int(Sim.SECONDS_PER_DAY * span / step):
			sim.advance(step)
		check(sim.elapsed == start + span * Sim.SECONDS_PER_DAY, "Replay duration")
		check(sim.society.all_people.size() - sim.residents.size() == initial_dead + fatalities, "Missing death event")
		var outlaws := 0
		for p in sim.residents:
			if p.role == "Бандит":
				outlaws += 1
		print("END ", day, " step=", step, " days=", span, " deaths=", fatalities, " outlaws=", outlaws)
	if not failed:
		print("PASS: mortality replay")
	quit(1 if failed else 0)
