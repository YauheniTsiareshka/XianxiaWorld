extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Resident = preload("res://town_resident.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var origin := Vector2(-3200, -3200)
	var first := s.new_traveler(origin + Vector2.RIGHT * 3)
	var second := s.new_traveler(origin + Vector2.LEFT * 3)
	s.add_person(first)
	s.add_person(second)
	sim.hero_point = origin + Vector2.UP * 3
	check(sim.find_wildlife_target(origin, 3.0, false) == null, "Radius is exclusive")
	check(sim.find_wildlife_target(origin, 12.0, false) == first, "Living order breaks ties across cells and with the hero")
	sim.hero_point = origin + Vector2.UP
	check(sim.find_wildlife_target(origin, 12.0, false) == &"hero", "Closer hero")
	sim.hero_point = origin + Vector2.UP * 500
	second.begin_cultivation(0)
	check(sim.find_wildlife_target(origin, 15.0, true) == second, "Cultivators only")
	first.task = &"cave_lotus"
	check(sim.find_wildlife_target(origin, 15.0, false) == second, "Ignore indoor targets")
	sim.move_teleporting_resident(second, origin + Vector2.RIGHT * 65)
	check(sim.find_wildlife_target(origin, 12.0, false) == null, "Escape removed old position")
	check(sim.find_wildlife_target(second.point, 12.0, false) == second, "Escape indexed new position")
	check(sim.find_wildlife_target(origin, INF, true) == second, "Berserk pursuit has no range limit")
	var extra := s.new_traveler(origin)
	s.add_person(extra)
	check(sim.find_wildlife_target(origin, 12.0, false) == extra, "New arrival")
	extra.alive = false
	check(sim.find_wildlife_target(origin, 12.0, false) == null, "Dead targets are skipped immediately")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in 200:
		var p := s.new_traveler(origin + Vector2(rng.randf_range(-100, 100), rng.randf_range(-100, 100)))
		p.home_city = i % 3
		s.add_person(p)
	var eligible := func(p: Resident) -> bool: return p.home_city == 1
	for i in 200:
		var point := origin + Vector2(rng.randf_range(-150, 150), rng.randf_range(-150, 150))
		for radius: float in [10.0, 12.0, 15.0, 35.0, INF]:
			var expected := s.closest_person(point, radius, eligible)
			check(s.closest_wildlife_person(point, radius, eligible) == expected, "Search parity at %s within %s" % [point, radius])
	if not failed:
		print("PASS: wildlife target search matches exhaustive search, including ties, escape and death")
	quit(1 if failed else 0)
