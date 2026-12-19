extends SceneTree

const Sim = preload("res://world_simulation.gd")
const C = Sim.Cultivation
const Scroll = preload("res://wanderer_scroll.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := Sim.new()
	check(sim.clock_text(true) == "Год 1 · Весна 1/15 · 08:00", "New game")
	for day in [0, 15, 30, 45, 60, 120]:
		sim.elapsed = day * Sim.SECONDS_PER_DAY
		var year := floori(day / 60.0) + 1
		var season: String = ["Весна", "Лето", "Осень", "Зима"][floori(day / 15.0) % 4]
		check(sim.clock_text(true) == "Год %d · %s 1/15 · 00:00" % [year, season], "Start of season")
	sim.elapsed = 60 * Sim.SECONDS_PER_DAY - 1
	check(sim.clock_text(true) == "Год 1 · Зима 15/15 · 23:57", "Last winter evening")
	sim.advance(1.0)
	check(sim.clock_text() == "День 61 · 00:00" and sim.clock_text(true) == "Год 2 · Весна 1/15 · 00:00", "No reset of campaign day")
	var scroll := Scroll.new()
	scroll.simulation = sim
	root.add_child(scroll)
	for rank in [10, 20, 30]:
		var p := C.new(rank)
		p.manual_levels[C.STAR] = rank
		p.select_manual(C.STAR)
		var cost := 100.0 if rank == 10 else 1000.0
		check(C.breakthrough_cost(p.realm()) == cost, "Correct price of the next realm")
		var rate := p.manual_knowledge_rate(1.0)
		p.practice((cost - 40.0) / rate, 1.0)
		check(not p.can_break_through(false), "Meditation alone is still short by 40")
		check(p.take_insight(59) == 30.0 and not p.ready_for_pill(), "Dose is 30 knowledge, not 30 percent")
		scroll.show_practice(p, C.STAR, scroll.practice_text, scroll.practice_bar)
		check(scroll.practice_bar.max_value == cost and is_equal_approx(scroll.practice_bar.value, cost - 10.0), "Scroll shows the knowledge still needed")
		var restored := C.new()
		check(restored.restore_state(p.save_state()), "Keep partial readiness")
		check(is_equal_approx(restored.take_insight(60), 10.0) and restored.ready_for_pill(), "Last dose is capped")
		check(restored.attempt_breakthrough(0.0, 1.0, false) == C.Transition.SUCCEEDED, "Independent breakthrough is still available")
	scroll.free()
	var hero := C.new(21)
	hero.manual_levels[C.STAR] = 19
	hero.select_manual(C.STAR)
	check(hero.knowledge_target() == 138.0 and hero.catching_up(C.STAR), "Cheap early levels of a new book")
	hero.manual_levels[C.STAR] = 20
	check(hero.knowledge_target() == 1440.0, "Level 21 costs ten times the old amount")
	hero.manual_levels[C.STAR] = 21
	check(hero.knowledge_target() == 1500.0, "Core level two costs 1500")
	hero.gain_knowledge(1490.0)
	check(hero.take_insight(0) == 30.0 and hero.rank == 22 and hero.manual_progress[C.STAR] == 20.0, "Excess knowledge carries forward")
	if not failed:
		print("PASS: seasons, rollover, late-stage knowledge, meditation, insight and readiness")
	quit(1 if failed else 0)
