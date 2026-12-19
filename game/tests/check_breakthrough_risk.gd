extends "res://tests/check_hundred_days.gd"

const C = Sim.Cultivation
const Scroll = preload("res://wanderer_scroll.gd")
const YEAR = Sim.Life.YEAR

func ready(rank: int) -> C:
	var c := C.new(rank)
	c.manual_levels[C.STAR] = rank
	c.select_manual(C.STAR)
	c.breakthrough = C.BREAKTHROUGH_TARGET
	return c

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	test_costs()
	test_decisions()
	test_hero()
	test_residents()
	if not failed:
		print("PASS: aging pressure, pill protection, permanent losses, injuries, last chance and deaths")
	quit(1 if failed else 0)

func test_costs() -> void:
	for i in 3:
		var rank := (i + 1) * 10
		var c := ready(rank)
		var before := sim.hero_life.last_day(c)
		check(c.attempt_breakthrough(0.99, 0.01, false) == C.Transition.FAILED, "Failed attempt")
		check(c.injury.severity == Injury.Severity.HEAVY and c.qi <= c.max_qi(), "Severe injury limits qi")
		check(c.years_lost == [1, 3, 5][i] and sim.hero_life.last_day(c) == before - c.years_lost * YEAR, "Permanent cost by stage")
		var copy := C.new()
		check(copy.restore_state(c.save_state()) and copy.years_lost == c.years_lost, "Year loss persisted")
		copy.injury.heal()
		copy.breakthrough = C.BREAKTHROUGH_TARGET
		copy.pills[i] = 1
		copy.attempt_breakthrough(0.99, 0.95)
		check(copy.years_lost == c.years_lost and copy.failed_attempts == 1 and copy.pills[i] == 0, "Protected failed attempt")
		copy.breakthrough = C.BREAKTHROUGH_TARGET
		copy.attempt_breakthrough(0.0, 0.05, false)
		check(copy.rank == rank + 1 and sim.hero_life.years(copy) == Sim.Life.LIMITS[i+1] - c.years_lost, "Successful attempt preserves loss")
		var legacy := c.save_state()
		legacy.erase("years_lost")
		check(copy.restore_state(legacy) and copy.years_lost == 0, "Legacy save")
		legacy.years_lost = -3
		check(not copy.restore_state(legacy), "No negative loss")
		c = ready(rank)
		c.begin_breakthrough(0, false)
		c.cancel_breakthrough()
		check(c.years_lost == 0 and not c.injured and c.ready_for_pill(), "Interrupted attempt is free")

func test_decisions() -> void:
	var s := sim.society
	var p := s.new_traveler(sim.town.statues[0])
	p.cultivation = ready(10)
	p.silver = 900
	p.personality = "Осторожный."
	p.meditating = true
	var previous := -1
	for left in [12, 9, 6, 3, 1]:
		var count := 0
		p.life.birth_day = (left - 120) * YEAR
		for i in 100:
			p.person_name = "Ученик %d" % i
			var risk := s.willing_to_risk(p, false)
			check(risk == s.willing_to_risk(p, false), "No re-roll each frame")
			count += int(risk)
		print("Years left ", left, " ready to risk ", count, "/100")
		check(count >= previous and (left != 12 or count == 0) and (left != 1 or count == 100), "Rising risk")
		previous = count
	p.silver = 5000
	p.guard_defending = true
	check(not s.willing_to_risk(p, false), "Do not interrupt combat")
	p.guard_defending = false
	p.breakthrough_pills[0] = 1
	s.check_cultivation_progress(p, 10)
	check(p.cultivation.breaking_through() and not p.cultivation.natural_attempt, "Always prefer an owned pill")
	p.cultivation = ready(30)
	p.cultivation.years_lost = 5
	p.meditating = true
	for left in [60, 25, 1]:
		p.life.birth_day = (left - 495) * YEAR
		var days := 0
		for day in 4:
			s.last_day = day
			days += int(s.willing_to_risk(p, false))
		check(days == {60: 1, 25: 3, 1: 4}[left], "Core cultivators reconsider more often near death")
	s.last_day = 0

func test_hero() -> void:
	var initial := sim.save_state()
	sim.hero = ready(10)
	sim.hero_life.birth_day = -119 * YEAR
	var ui := Scroll.new()
	ui.simulation = sim
	root.add_child(ui)
	ui.show_page(Scroll.Page.ATTRIBUTES)
	check(ui.failure_warning.text.contains("смерть"), "Warn before risking the last year")
	ui.natural_attempt.pressed.emit()
	check(ui.fatal_attempt.visible and not sim.hero.breaking_through(), "Explicit confirmation")
	ui.fatal_attempt.confirmed.emit()
	ui.free()
	var finish := sim.hero.breakthrough_finish_at
	check(sim.restore_state(sim.save_state()), "Reload last chance")
	for n in 100:
		var probe := RandomNumberGenerator.new()
		probe.seed = n
		if probe.randf() > 0.4:
			sim.rng.seed = n
			break
	sim.advance(5.0)
	check(sim.ended_by_breakthrough and sim.life_ended() and sim.elapsed == finish and sim.hero.hp == 0, "Death at the exact end of the charge")
	check(sim.restore_state(initial) and not sim.ended_by_breakthrough, "Resume before attempt")

func test_residents() -> void:
	var s := sim.society
	var victims: Array[Sim.TownResident] = []
	for i in 2:
		var p := s.new_traveler(sim.town.statues[0] + Vector2(i, 0))
		p.cultivation = ready(10)
		p.meditating = true
		p.silver = 900
		s.add_person(p)
		p.life.birth_day = -119 * YEAR
		s.check_cultivation_progress(p, 10)
		check(p.cultivation.natural_attempt, "Last chance despite savings")
		p.cultivation.attempt_chance = 0.000001
		victims.append(p)
	var bodies := s.remains.size()
	s.rng.seed = 13
	sim.advance(2.0)
	for p in victims:
		check(not p.alive and p.life.death_day == 0 and not s.living.has(p), "No skipped neighbouring resident")
	check(s.remains.size() == bodies + victims.size(), "Exactly one body per death")
	check(sim.restore_state(sim.save_state()), "Reload after fatal breakthroughs")
