extends "res://tests/check_hundred_days.gd"

const C = Sim.Society.Cultivation
const Sites = preload("res://mountain_sites.gd")
const Scroll = preload("res://wanderer_scroll.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	check_catch_up()
	check_limits()
	var hero := C.new(10)
	hero.manual_levels[C.STEEL] = 10
	hero.select_manual(C.STEEL)
	hero.breakthrough = C.BREAKTHROUGH_TARGET
	sim.hero = hero
	if not hero.has_method("natural_chance"):
		check(false, "Missing independent breakthrough")
		quit(1)
		return
	check_pill_choice()
	check_risk()
	check_visits()
	if not failed:
		print("PASS: optional breakthroughs, saved choice, NPC decisions and lotus insights")
	quit(1 if failed else 0)

func check_pill_choice() -> void:
	var c = sim.hero
	check(c.natural_chance(false) == 0.20 and c.chance() == 0.50, "Affinity and original pill odds")
	c.traits.root = c.traits.Root.ICE
	check(c.natural_chance(false) == 0.10, "No affinity")
	c.traits.root = c.traits.Root.METAL
	sim.hero_point = Sites.CENTERS[0]
	c.pills[0] = 1
	var scroll = Scroll.new()
	scroll.simulation = sim
	root.add_child(scroll)
	scroll.show_page(Scroll.Page.ATTRIBUTES)
	check(scroll.natural_attempt.visible and scroll.natural_attempt.text.contains("30%"), "See the chance before taking the risk")
	scroll.natural_attempt.pressed.emit()
	check(c.breaking_through() and c.pills[0] == 1, "Independent attempt reserves no pill")
	scroll.free()
	check(sim.restore_state(sim.save_state()), "Save mid-charge")
	c = sim.hero
	check(c.natural_attempt and is_equal_approx(c.attempt_chance, 0.30), "Restore choice and odds")
	sim.break_through()
	sim.advance(1.2)
	check(not c.breaking_through() and c.pills[0] == 1 and c.breakthrough == 0, "No pill used after reload")

func check_catch_up() -> void:
	var c := C.new(10)
	c.learn_manual(1)
	c.select_manual(1)
	check(c.knowledge_bonus_percent() == 11, "Both techniques contribute passively")
	for level in range(1, 11):
		var rate: float = c.practice_rate(1.0, 0.0, 0.0, 1, false)
		var factor := 1.5 if level < 10 else 1.0
		check(is_equal_approx(c.manual_knowledge_rate(1.0), rate * factor), "Accelerate only previously reached levels")
		if level < 10:
			c.practice(c.knowledge_target() / (rate * factor), 1.0)
	check(c.rank == 10 and c.manual_levels[1] == 10 and c.knowledge_bonus_percent() == 20, "Catch up before the breakthrough, keep both bonuses")
	check(c.breakthrough < 0.001 and c.movement_bonus_percent() == 10.0, "No extra breakthrough progress, movement remains cumulative")

func check_limits() -> void:
	for rank in [10, 20]:
		var c := C.new(rank)
		var stage := c.realm()
		c.practice(50.0, 1.0)
		check(c.breakthrough == 0.0, "Limited technique does not advance the next stage")
		c.breakthrough = 100.0 # Readiness from an older campaign.
		c.pills[stage] = 1
		check(not c.begin_breakthrough(0.0, true) and not c.begin_breakthrough(0.0, false), "Neither route bypasses the technique limit")
		check(c.pills[stage] == 1 and c.breakthrough == 100.0, "No loss when blocked")
		c.learn_manual(C.VINE)
		c.select_manual(C.VINE)
		check(not c.can_break_through(), "A fresh scroll still needs practice")
		c.practice(100.0, 1.0)
		check(c.manual_levels[C.VINE] == rank and c.can_break_through() and c.can_break_through(false), "A higher-tier manual permits either breakthrough")
		c.select_manual(stage)
		check(not c.can_break_through() and c.breakthrough == 100.0, "A switch preserves readiness but checks the active manual")
	var last := C.new(30)
	check(not last.can_gain_knowledge() and not last.can_break_through(false), "Highest stage stays capped")

func check_risk() -> void:
	var c = C.new(10)
	c.manual_levels[C.STEEL] = 10
	c.select_manual(C.STEEL)
	c.breakthrough = 100.0
	check(c.attempt_breakthrough(0.20, 1.0, false) == C.Transition.FAILED, "Natural attempt can fail")
	check(c.breakthrough == 0 and c.failed_attempts == 0 and c.pills[0] == 0, "No paid pity bonus for a free attempt")
	check(not c.begin_breakthrough(0.0, false), "Readiness required again")
	c.breakthrough = 100.0
	check(c.attempt_breakthrough(0.19, 1.0, false) == C.Transition.SUCCEEDED and c.rank == 11, "Natural success")
	c = C.new(20)
	c.manual_levels[C.VINE] = 20
	c.select_manual(C.VINE)
	c.breakthrough = 100.0
	c.attempt_breakthrough(0.99, 0.05, false)
	check(c.injured and c.pills[1] == 0, "Core failure still has consequences")
	var s := sim.society
	var p := s.new_traveler(sim.town.statues[0])
	p.home_city = 0
	p.cultivation = C.new(10)
	p.cultivation.manual_levels[C.STEEL] = 10
	p.cultivation.select_manual(C.STEEL)
	p.cultivation.breakthrough = 100.0
	p.personality = "Прямолинейный и упорный."
	p.meditating = true
	p.silver = 900
	s.check_cultivation_progress(p, 10)
	check(not p.cultivation.breaking_through(), "Near the savings goal, wait for the pill")
	p.silver = 50
	s.check_cultivation_progress(p, 10)
	check(p.cultivation.breaking_through(), "Poor, determined practitioner may take the risk")

func check_visits() -> void:
	var c = C.new(1)
	check(c.lotus_insight(0) == 30.0 and c.rank == 2, "First discovery")
	var restored = C.new()
	check(restored.restore_state(c.save_state()), "Restore discovery")
	check(restored.lotus_insight(0) == 0.0 and restored.lotus_insight(1) == 30.0, "Cannot farm one insight")
