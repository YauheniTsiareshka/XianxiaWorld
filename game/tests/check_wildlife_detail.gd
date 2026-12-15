extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Wildlife = preload("res://region_wildlife.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var w := sim.wildlife
	var den: Wildlife.Den = w._dens[2]
	var beast := den.beasts[0]
	var approach := den.point + Vector2(-60, 25)
	var goal := den.point + Vector2(60, 25)
	var via := w.scout_detour(approach, goal)
	check(via.is_finite() and via.distance_to(den.point) > den.territory(), "Guard spots a nearby den")
	check(not w.scout_detour(approach, via).is_finite() and not w.scout_detour(via, goal).is_finite(), "No repeated detour")
	check(not w.scout_detour(approach + Vector2.LEFT * 100, goal).is_finite(), "No knowledge across the map")
	var start := beast.point
	w.advance(0.875, 0, [])
	check(den.idle_ticks == 7 and beast.point == start, "Quiet distant pack")
	w.advance(0.125, 0, [], den.point + Vector2.RIGHT * 300)
	check(den.idle_ticks == 0 and beast.point != start, "Intermediate pack moves after one second")
	w.advance(3.75, 0, [])
	var before := beast.point
	w.advance(0.125, 0, [sim.society.new_traveler(den.point)])
	check(den.idle_ticks == 0 and beast.point.distance_to(before) <= beast.speed() * Wildlife.STEP + 0.01, "NPC wakes pack without teleporting")
	var none := PackedVector2Array()
	check(w._detail(den, none, den.point + Vector2.UP * 150) == 1, "Nearby player")
	beast.berserk = true
	check(w._detail(den, none, Vector2.INF) == 1, "Berserk animal")
	beast.berserk = false
	beast.target = &"hero"
	check(w._detail(den, none, Vector2.INF) == 1, "Active fight")
	beast.target = null
	den.claimed = true
	check(w._detail(den, none, Vector2.INF) == 1, "Cleanup mission")
	den.claimed = false
	w.advance(1.375, 90, [])
	var snap := w.save_state([])
	var invalid := snap.duplicate(true)
	invalid.dens[0].idle_ticks = Wildlife.DISTANT_TICKS
	check(not w.restore_state(invalid, []), "Reject invalid phase")
	w.threaded = false
	w.advance(36.0, 90, [])
	var expected := var_to_bytes(w.save_state([]))
	check(w.restore_state(snap, []), "Restore patrol phase")
	w.threaded = true
	w.advance(32.0, 90, [])
	for i in 32:
		w.advance(0.125, 90, [])
	check(expected == var_to_bytes(w.save_state([])), "Worker order, save and step grouping preserve the same state")
	check(OS.get_processor_count() <= 1 or w.parallel_batches > 0, "Workers ran")
	for animal in w._beasts.values():
		check(w._on_land(animal.point), "Patrol stayed on land")
	w.advance(0.0, 210, [])
	var raids := 0
	for pack in w._dens.values():
		if pack.raid_city >= 0:
			raids += 1
			check(w._detail(pack, none, Vector2.INF) == 1, "Raid stays active")
	check(raids > 0, "Population thresholds still trigger raids")
	if not failed:
		print("PASS: wildlife detail, wakeup, combat, raids and deterministic parallel patrols.")
	quit(1 if failed else 0)
