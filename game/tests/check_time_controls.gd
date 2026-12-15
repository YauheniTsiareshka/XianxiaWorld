extends SceneTree

const Main = preload("res://main.tscn")
const Sim = preload("res://world_simulation.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var view = Main.instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	var controls := view.get_node_or_null("TimeControls")
	if controls == null or not controls.visible or view.terrain_view == null:
		fail("An active game must expose its pause, speed and skip controls.")
		return
	var sim: Sim = view.simulation
	controls.pause_button.pressed.emit()
	var before := sim.elapsed
	view._physics_process(1.0)
	if sim.elapsed != before or view.terrain_view.can_process():
		fail("Pause must freeze the world clock and movement.")
		return
	for speed in [1, 2, 3]:
		controls.speed_buttons[speed - 1].pressed.emit()
		view._physics_process(0.10)
		if not is_equal_approx(sim.elapsed - before, 0.10 * speed) or view.terrain_view.playback_speed != speed:
			fail("Each selected speed must advance the world and player at the displayed rate.")
			return
		before = sim.elapsed
	controls.pause_button.pressed.emit()
	var player_position := sim.hero_point
	sim.hero.learn_manual(0)
	sim.toggle_hero_meditation()
	controls.skip_button.pressed.emit()
	view._physics_process(1.0)
	if not view.time_skip_overlay.visible or sim.elapsed != before or view.terrain_view.can_process():
		fail("The skip screen must block normal stepping and player movement.")
		return
	var meter := view.time_skip_overlay.get_node_or_null("SkipProgress/Bar") as ProgressBar
	var caption := view.time_skip_overlay.get_node_or_null("SkipProgress/Caption") as Label
	if meter == null or caption == null or meter.value != 0.0 or meter.max_value != 1440.0 \
			or caption.text != "0 ч 00 мин / 1 д":
		fail("The skip screen must show zero of one planned day before advancing time.")
		return
	var start_day := sim.society.last_day
	for frame in 6000:
		view._process(1.0 / 60.0)
		if not view.time_skip_overlay.visible:
			break
	if view.time_skip_overlay.visible or absf(sim.elapsed - before - Sim.SECONDS_PER_DAY) > 0.00001 or sim.hero_point != player_position \
			or not view.playback_paused or sim.society.last_day != start_day + 1 or view.terrain_view.playback_speed != 3 \
			or not sim.hero_meditating or sim.hero.manual_progress[0] <= 0.0:
		fail("A completed skip must simulate one full day in place and restore the previous time controls.")
		return
	if meter.value != meter.max_value or caption.text != "1 д / 1 д":
		fail("A completed skip must fill the meter and display the full simulated duration.")
		return
	if not sim.news.unread or not sim.news.summary.contains("24 ч 00 мин") or not sim.news.summary.contains("Закалка ци") or sim.news.practice.is_empty():
		fail("A full skip should report its own elapsed time and training without ending the meditation.")
		return
	controls.speed_buttons[1].pressed.emit()
	view.start_day_skip(2)
	view._process(0.35)
	var stepped_minutes := (sim.elapsed - float(view.skip_started_at)) * 1440.0 / Sim.SECONDS_PER_DAY
	if not is_equal_approx(meter.value, stepped_minutes) or meter.value <= 0.0 or meter.max_value != 2880.0 \
			or not caption.text.ends_with(" / 2 д"):
		fail("A two-day skip must fill the meter using simulated minutes from the current skip.")
		return
	var hero := sim.hero_point
	sim.record_combat_visual(hero + Vector2(51, 2), hero + Vector2(51, 0), &"slash", 0.0)
	if view.skip_interrupted:
		fail("An attack outside the requested radius must not interrupt the skip.")
		return
	sim.record_combat_visual(hero + Vector2(52, 0), hero + Vector2(50, 0), &"windup", 0.0)
	before = sim.elapsed
	for frame in 50:
		view._process(1.0 / 60.0)
	var minutes := floori((before - float(view.skip_started_at)) * 1440.0 / Sim.SECONDS_PER_DAY + 0.000001)
	var summary := "Прошло %d ч %02d мин." % [floori(float(minutes) / 60.0), minutes % 60]
	if sim.elapsed != before or not view.playback_paused or view.time_skip_overlay.visible \
			or not view.time_skip_summary.visible or not view.time_skip_summary.dialog_text.contains(summary) \
			or not view.time_skip_summary.dialog_text.contains("Поблизости идёт нападение") \
			or not is_equal_approx(meter.value, stepped_minutes):
		fail("Combat at the edge of the radius must stop immediately, leave time paused and show the reason.")
		return
	view.time_skip_summary.hide()
	if not sim.news.summary.contains("Пропуск прерван") or sim.news.summary.contains("24 ч 00 мин"):
		fail("An interrupted skip must replace the prior report with the actual partial period.")
		return
	sim.clear_combat_visuals()
	controls.skip_button.pressed.emit()
	var beast = sim.wildlife.get("_beasts").values().front()
	beast.point = sim.hero_point + Vector2(1.5, 0)
	beast.attack_at = 0.0
	beast.windup_until = -INF
	var qi := sim.hero.qi
	if sim.wildlife.attack_ready(beast, sim.hero_point) or not view.skip_interrupted or sim.hero.qi != qi:
		fail("A wild animal's windup must stop the skip before its hit.")
		return
	print("PASS: pause, three time speeds, skip progress for one or more days, completion and combat interruption")
	quit()

func fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
