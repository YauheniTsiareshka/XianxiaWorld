extends "res://tests/check_hundred_days.gd"

const C = Sim.Society.Cultivation
const Funds = Sim.Society.Finances
const Ice = Sim.Society.Market.Item.ICE_FOUNDATION

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[0])
	p.personality = "Предприимчивый и расчётливый."
	p.cultivation = C.new()
	check(Funds.goal(p) == Funds.NONE, "Learn the basics first")
	p.cultivation = C.new(2)
	p.cultivation.traits.root = C.Traits.Root.METAL
	check(Funds.goal(p) == Funds.NONE, "No affinity waits until three")
	p.cultivation.traits.root = C.Traits.Root.ICE
	check(Funds.reserve(p, sim.market) == 2000, "Ice affinity starts saving at two")
	p.cultivation = C.new(3)
	p.silver = 2000
	check(Funds.purchase(p, sim.market) == Ice, "Buy Ice early")
	p.scrolls[1] = 1
	check(Funds.goal(p) == Funds.NONE, "Never buy duplicates")
	s.use_owned_manual(p)
	check(p.cultivation.active_manual == 1 and p.cultivation.catching_up(1), "Use an owned scroll early")
	p.personality = "Разговорчивый и любопытный."
	p.scrolls[1] = 0
	p.cultivation = C.new(3)
	check(Funds.goal(p) == Funds.NONE, "Ordinary apprentices wait")
	p.cultivation = C.new(10)
	p.silver = 50
	p.home_city = 0
	p.task = &"idle"
	s.add_person(p)
	s.next_decisions = 100.0
	p.meditating = true
	s.advance(1.0, 1.0, null)
	check(p.cultivation.ability_progress(0) > 0.0, "Train attack at the cap")
	p.cultivation.train_ability(0, 12.0)
	s.advance(1.0, 2.0, null)
	check(p.cultivation.ability_progress(1) > 0.0 and p.cultivation.rank == 10, "Train the weaker defence")
	var prior := p.cultivation.ability_progress(1)
	p.cultivation.injured = true
	s.advance(1.0, 3.0, null)
	check(p.cultivation.ability_progress(1) == prior, "Pause training while injured")
	p.cultivation.injured = false
	p.cultivation.learn_manual(1)
	p.cultivation.select_manual(1)
	p.practice(0.01, 0.0)
	check(p.cultivation.manual_progress[1] > 0 and p.cultivation.ability_progress(1) == prior, "New technique resumes study")
	p.cultivation.manual_levels[1] = 10
	p.cultivation.breakthrough = C.BREAKTHROUGH_TARGET
	p.practice(0.01, 0.0)
	check(p.cultivation.ability_progress(2) > 0 and p.cultivation.ready_for_pill(), "Train while waiting for the pill")
	p.cultivation = C.new(20)
	check(p.training_ability() == 2, "Train at the next stage ceiling too")
	for i in [0, 1, 2]:
		var c := C.new()
		c.learn_manual(i)
		c.select_manual(i)
		c.qi = 0.0
		c.practice(0.1, 0.5, 0.25)
		var expected: float = c.max_qi() * 0.4 * 0.1 * 0.5 * 1.25 * [1.0, 1.12, 1.30][i]
		check(is_equal_approx(c.qi, expected), "Environment and technique determine refined qi")
		c.qi = 0.0
		c.practice_ability(C.ability_id(i, C.AbilityType.ATTACK), 0.1, 0.5, 0.25)
		check(is_equal_approx(c.qi, expected), "Skill meditation refines the same amount of qi")
		c.qi = c.max_qi()
		var progress := c.manual_progress[i]
		c.practice(0.1, 1.0)
		check(c.qi == c.max_qi() and c.manual_progress[i] > progress, "Knowledge grows at full qi")
	var fire := C.ability_id(C.FIRE, C.AbilityType.ATTACK)
	var a := C.new(1)
	var b := C.new(21)
	a.learn_manual(C.FIRE)
	b.learn_manual(C.FIRE)
	check(a.ability_power(fire) == b.ability_power(fire), "Flat fire bonus at any rank")
	if not failed:
		print("PASS: early saving, skill practice, purification and flat fire bonus")
	quit(1 if failed else 0)
