extends "res://tests/check_hundred_days.gd"

const Effects = preload("res://ability_effects.gd")
const Overlay = preload("res://region17_overlay.gd")

class DrawLog extends Logger:
	var errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		errors += 1

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	sim.hero = Sim.Cultivation.new(11)
	sim.hero.gear.owned[0] = 1
	check(sim.hero.gear.equip(sim.hero, 0), "Equip orbiting sword")
	var logger := DrawLog.new()
	OS.add_logger(logger)
	var effects := Effects.new()
	effects.simulation = sim
	effects.origin = Vector2(Sim.Town.SPAWN)
	sim.hero_point = Vector2(23801.87, 81793.31)
	effects.position = Vector2(200, 200) - (sim.hero_point - effects.origin)
	root.add_child(effects)
	for i in 32:
		sim.elapsed = TAU * i / (32 * 1.65)
		effects.queue_redraw()
		await process_frame
	check(logger.errors == 0, "Orbiting sword far from spawn (%d errors)" % logger.errors)
	logger.errors = 0
	var chart := Overlay.SurveyMap.new()
	var cells := {}
	for ridge in sim.town.ridges:
		var bounds: Rect2 = ridge.bounds
		for x in range(floori(bounds.position.x / chart.CELL_SIZE), ceili(bounds.end.x / chart.CELL_SIZE)):
			for y in range(floori(bounds.position.y / chart.CELL_SIZE), ceili(bounds.end.y / chart.CELL_SIZE)):
				cells[Vector2i(x, y)] = true
	root.add_child(chart)
	chart.set_view(sim.terrain, sim.town, cells, sim.hero_point)
	for dimensions in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(960, 540)]:
		chart.size = dimensions
		await process_frame
	check(logger.errors == 0, "Clipped ridges on regional map (%d errors)" % logger.errors)
	OS.remove_logger(logger)
	if not failed:
		print("PASS: distant sword and regional ridge rendering")
	quit(1 if failed else 0)
