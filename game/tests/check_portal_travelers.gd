extends "res://tests/check_hundred_days.gd"

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	check_visit()
	check(sim.restore_state(initial), "Start budget checks")
	check_budget()
	check(sim.restore_state(initial), "Start freight checks")
	check_merchant()
	if not failed:
		print("PASS: residents pay at departure, carry news, preserve budgets and travel on foot")
	quit(1 if failed else 0)

func check_visit() -> void:
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[1] + Vector2(8, 2))
	p.home_city = 1
	p.task = &"visit_white"
	var fare := s.portals.fare(1,0)
	p.silver = 2 * fare + 100
	s.add_person(p)
	var start := s.treasuries[1]
	var a := s.portals.on_duty(1, 0).silver
	var b := s.portals.on_duty(1, 1).silver
	s.now = sim.elapsed
	sim.record_news("Гость из Чёрного Журавля", null, 1)
	s.route_between_cities(p, sim.town.portals[0], 0)
	s.move_person(p, 0.1)
	check(p.silver == 2 * fare + 100 and sim.news.latest(0, 1).is_empty(), "No remote payment or early news")
	check(sim.restore_state(sim.save_state()), "Save at approach")
	s = sim.society
	p = s.all_people.back()
	for i in 60:
		s.move_person(p, 0.25)
		if sim.town.city_at(p.point) == 0:
			break
	check(sim.town.city_at(p.point) == 0 and p.silver == fare + 100 and p.path.is_empty(), "Visitor jumps after reaching the local portal")
	check(s.treasuries[1] == start + fare * 0.9 and s.portals.on_duty(1, 0).silver == a + fare * 0.05 and s.portals.on_duty(1, 1).silver == b + fare * 0.05, "Split a real NPC fare")
	check(sim.tavern_news(0).contains("Гость из Чёрного Журавля"), "Traveler carries the news")
	s.decide(p, 0, 8)
	for i in 60:
		s.move_person(p, 0.25)
	s.decide(p, 0, 8)
	check(p.silver == 100 and sim.town.city_at(p.point) == 1 and p.task == &"idle", "Return home and pay once in each direction")

func check_budget() -> void:
	var s := sim.society
	var start := sim.town.portals[0]
	var counter := s.office_holder(1, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	for wallet in [1000, 1050 + s.portals.fare(0,1)]:
		var p := s.new_traveler(start)
		p.home_city = 0
		p.paid_guard = true
		p.task = &"guard_foundation_pill"
		p.silver = wallet
		s.add_person(p)
		s.route_between_cities(p, counter, 1)
		s.move_person(p, 0.3)
		if wallet == 1000:
			check(p.silver == 1000 and sim.town.city_at(p.point) == 0 and not p.path.is_empty(), "Keep the pill budget and walk")
		else:
			check(p.silver == 1050 and sim.town.city_at(p.point) == 1 and not p.path.is_empty() and p.path[-1] == counter, "Continue to the original counter after teleporting")
	var poor := s.new_traveler(start)
	poor.silver = 65
	poor.task = &"visit_home"
	poor.home_city = 2
	s.add_person(poor)
	s.route_between_cities(poor, sim.town.portals[2], 2)
	s.move_person(poor, 0.2)
	check(poor.silver == 65 and sim.town.city_at(poor.point) == 0, "Do not spend the last coins")
	s.damage_person(s.portals.on_duty(0, 0), 1000000.0, true)
	s.damage_person(s.portals.on_duty(0, 1), 1000000.0, true)
	poor.silver = 400 + s.portals.fare(0,2)
	s.move_person(poor, 0.2)
	check(poor.silver == 400 + s.portals.fare(0,2) and not poor.path.is_empty(), "Walk if both shifts are vacant")

func check_merchant() -> void:
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[2])
	p.silver = 1200 + s.portals.fare(2,0)
	p.task = &"merchant"
	p.market_city = 2
	s.add_person(p)
	var before := s.merchant_duty_total[0]
	s.start_merchant_trip(p, 2)
	s.move_person(p, 0.2)
	check(sim.town.city_at(p.point) == 0 and p.silver == 1200 - s.MERCHANT_ENTRY_DUTY, "Wealthy returning trader pays fare and entry duty")
	s.move_person(p, 0.2)
	check(s.merchant_duty_total[0] == before + s.MERCHANT_ENTRY_DUTY, "One entry duty")
