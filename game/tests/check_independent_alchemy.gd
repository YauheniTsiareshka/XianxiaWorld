extends "res://tests/check_hundred_days.gd"

const C = preload("res://cultivation_state.gd")
const A = preload("res://independent_alchemy.gd")
const Market = preload("res://region_market.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var sites := s.manual_sites
	var initial := sim.save_state()
	var legacy := initial.duplicate(true)
	legacy.fields.manual_sites.points.resize(10)
	legacy.fields.manual_sites.books.resize(10)
	check(sim.restore_state(legacy) and sim.society.manual_sites.books.size() == 10, "Keep old discoveries unchanged")
	check(sim.restore_state(initial), "New sites reload")
	s = sim.society
	sites = s.manual_sites
	var p := s.new_traveler(sites.points[10])
	p.home_city = 0
	p.task = &"idle"
	p.silver = 0
	s.add_person(p)
	var who := s.all_people.find(p)
	s.now = sim.elapsed
	s.index_gate_traffic()
	s.collect_nearby_loot(null)
	check(sites.books[10] == -1 and p.cultivation != null and p.cultivation.alchemy_level() == 1 and p.cultivation.alchemy.knows(0), "Finder studies book and matching recipe")
	if p.cultivation == null:
		quit(1)
		return
	var vendor := s.office_holder(0, &"alchemist")
	var counter := vendor.point + s.SHOP_COUNTER_OFFSET
	p.point = s.town.portals[0]
	p.herbs = PackedInt32Array([2,0,1,0])
	p.contract_city = 0
	check(not A.start(s,p,0,8.0) and not A.brew(s,p,0,0), "Do not touch contracted supplies")
	p.contract_city = -1
	check(A.start(s,p,0,8.0) and p.task == &"brew_shop", "Carry ingredients to the shop")
	check(sim.restore_state(sim.save_state()), "Load while traveling")
	s = sim.society
	p = s.all_people[who]
	check(p.cultivation.alchemy.knows(0) and p.task == &"brew_shop", "Retain formula and task")
	var shop := sim.market
	var c := p.cultivation
	c.alchemy.skill = 100
	p.path.clear()
	p.point = counter
	A.advance(s,p)
	check(p.medicines[0] == 1 and p.herbs.count(0) == 4, "Keep one personal remedy and spend ingredients")
	p.mortal_health = 1.0
	c.hp = c.max_hp() - 15
	s.use_remedy(p)
	check(p.medicines[0] == 0 and c.hp == c.max_hp(), "Use homemade remedy")
	p.medicines[0] = 1
	shop.stock[0][Market.Item.MEDICINE_FIRST] = 0
	shop.funds[0] = 1000
	p.herbs = PackedInt32Array([2,0,1,0])
	check(A.brew(s,p,0,0) and p.silver == 80 and shop.funds[0] == 920 and shop.stock[0][4] == 1, "Conserve money and transfer one surplus pill")
	check(shop.pill_bid(0,0) < 80 and shop.receive_pill(0,0,80) == 0, "Reprice on stock change")
	shop.funds[0] = 0
	check(shop.pill_bid(0,0) == 0 and shop.pill_bid(0,5) == 0 and shop.pill_bid(0,-1) == 0, "Reject unaffordable and unknown goods")
	p.herbs = PackedInt32Array([2,0,1,0])
	check(A.brew(s,p,0,0) and p.medicines[0] == 2 and p.silver == 80, "Unsold output stays in the bag")
	p.silver = 1000
	c.manual_levels[C.ALCHEMY] = 5
	check(A.buy_recipe(s,p,0) and c.alchemy.knows(4) and p.silver == 400, "Pay real recipe price")
	p.herbs = PackedInt32Array([0,2,1,0])
	check(A.brew(s,p,0,4) and p.medicines[4] == 1, "Keep an insight pill")
	s.use_insight(p,0)
	check(p.medicines[4] == 0 and c.insight_day == 0, "Gain insight")
	c.alchemy.learn(5)
	p.herbs = PackedInt32Array([1,1,1,0])
	check(A.brew(s,p,0,5) and p.breakthrough_pills[0] == 1, "Keep breakthrough pill")
	c.alchemy.skill = 1
	var probe := RandomNumberGenerator.new()
	probe.state = s.rng.state
	while probe.randi_range(0,99) < c.alchemy.chance(0,c.alchemy_level()):
		s.rng.state = probe.state
	p.herbs = PackedInt32Array([2,0,1,0])
	check(not A.brew(s,p,0,0) and p.herbs.count(0) == 4 and p.medicines[0] == 2, "Failed attempt consumes ingredients once")
	check(sim.restore_state(initial), "Reload for field trip")
	s = sim.society
	var pupil = s.sect.find_member(&"disciple", s.Sect.FIRE)
	pupil.merits.cancel()
	var branch: int = pupil.cultivation.active_manual
	s.receive_found_manual(pupil,C.ALCHEMY,"тест")
	pupil.cultivation.alchemy.learn(0)
	pupil.cultivation.alchemy.skill = 100
	pupil.last_trip_day = -1
	pupil.medicines[0] = 0
	check(pupil.cultivation.active_manual == branch and A.start(s,pupil,0,14.0) and pupil.task == &"brew_pick", "Off-duty disciple gathers without changing branch")
	for i in 5000:
		s.move_person(pupil,0.2)
		s.decide(pupil,0,14.0)
		if pupil.task == &"sect":
			break
	check(pupil.task == &"sect" and pupil.medicines[0] == 1, "Gather, brew and return to sect")
	if not failed:
		print("PASS: alchemy loot, recipes, gathering, failures, own use, sale, sect, save")
	quit(1 if failed else 0)
