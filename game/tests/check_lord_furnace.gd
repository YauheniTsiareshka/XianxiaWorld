extends "res://tests/check_hundred_days.gd"

const C = preload("res://cultivation_state.gd")
const Combat = preload("res://hero_abilities.gd")
const PRICE := 12000

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	# A parallel search by another lord must use the same calendar as the save.
	sim.elapsed = sim.SECONDS_PER_DAY + sim.START_TIME
	sim.society.last_day = 1
	var initial := sim.save_state()
	for city in 3:
		check(sim.restore_state(initial), "Initial state")
		run_trip(city)
	check(sim.restore_state(initial), "Re-open for cancellation")
	test_cancellation()
	if not failed:
		print("PASS: lord purchase, protected payroll, travel, shop tax, old abilities and Soul breakthrough")
	quit(1 if failed else 0)

func run_trip(city: int) -> void:
	var s := sim.society
	var lord := s.office_holder(city, &"lord")
	var reserve := s.guard_count(city) * s.GUARD_WAGE * 7
	var wallet := 2000 if city == 1 else 0
	lord.silver = wallet
	lord.cultivation = C.new(30)
	s.treasuries[city] = PRICE + reserve
	var shop_before := s.market.funds[2]
	var tax_before := s.shop_tax_total[2]
	s.seek_star_manuals(1, 10.0, null)
	check(lord.task == &"furnace_exit" and s.treasuries[city] == PRICE + reserve, "Leave the residence before paying")
	if lord.task != &"furnace_exit":
		return
	var saved := false
	var paid := false
	for i in 20000:
		if i % 20 == 0:
			s.index_gate_traffic()
		s.move_person(lord, 0.1)
		lord.room = sim.town.building_at(lord.point, 0.0)
		s.decide(lord, 1, 10.0)
		if not saved and lord.task == &"furnace_shop":
			check(sim.restore_state(sim.save_state()), "Load on the way")
			s = sim.society
			lord = s.office_holder(city, &"lord")
			saved = true
		if not paid and lord.cultivation.active_manual == C.SOUL_ALCHEMY:
			paid = true
			var seller := s.office_holder(2, &"alchemist")
			check(lord.point.distance_to(seller.point + s.SHOP_COUNTER_OFFSET) <= s.SHOP_COUNTER_REACH, "Purchase at the real shop")
			check(sim.restore_state(sim.save_state()), "Load on the way home")
			s = sim.society
			lord = s.office_holder(city, &"lord")
		if lord.task in [&"", &"idle"]:
			break
	print(lord.person_name, " task=", lord.task, " location=", lord.point, " balance=", s.treasuries[city], " reserve=", reserve, " private=", lord.silver, " goal=", lord.path[lord.path_index] if not lord.path.is_empty() else "-")
	check(saved and paid and lord.room == lord.home_room and lord.task in [&"", &"idle"], "Buy and come home")
	var tax := PRICE * s.SHOP_TAX_PERCENT / 100
	check(s.shop_tax_total[2] == tax_before + tax and s.market.funds[2] == shop_before + PRICE - tax, "Exactly one sale")
	var local_tax := tax if city == 2 else 0
	var portal_income := s.portals.fare(city, 2) * 90 / 100 if city == 1 else 0
	check(s.treasuries[city] == reserve + local_tax + portal_income, "Treasury and payroll")
	check(lord.silver == 0 if wallet == 0 else lord.silver < wallet, "Only private fares")
	var c := lord.cultivation
	check(c.active_manual == C.SOUL_ALCHEMY and c.manual_levels[2] == 30, "Keep Quiet Water and select the new manual")
	check(sim.resident_combat_choice(lord, Combat.new(), 7.0) == C.WATER_ATTACK, "Combat while practicing alchemy")
	s.treasuries[city] += PRICE
	s.seek_star_manuals(2, 10.0, null)
	check(lord.task in [&"", &"idle"], "Never pay twice or seek a second Soul book")
	lord.advance(1.0, 22.0, 0.1, 2)
	check(c.manual_progress[C.SOUL_ALCHEMY] > 0, "Resume normal practice")
	c.practice(500, 1.0)
	s.check_cultivation_progress(lord, 30)
	check(c.breaking_through() and c.natural_attempt, "May attempt without a pill")
	var probe := RandomNumberGenerator.new()
	probe.state = s.rng.state
	while probe.randf() >= c.attempt_chance:
		s.rng.randf()
		probe.state = s.rng.state
	s.now += 2.0
	s.finish_resident_breakthrough(lord)
	check(c.rank == 31, "Progress to Soul")

func test_cancellation() -> void:
	var s := sim.society
	var lord := s.office_holder(0, &"lord")
	lord.cultivation = C.new(30)
	lord.silver = PRICE * 2
	var reserve := s.guard_count(0) * s.GUARD_WAGE * 7
	s.treasuries[0] = PRICE + reserve - 1
	s.seek_star_manuals(1, 7.0, lord)
	check(not s.can_buy_furnace(lord), "Protect the full payroll")
	s.treasuries[0] += 1
	lord.scrolls[C.STAR] = 1
	check(not s.can_buy_furnace(lord), "Use owned Soul book first")
	lord.scrolls[C.STAR] = 0
	s.seek_star_manuals(1, 10.0, null)
	check(lord.task == &"furnace_exit", "Start trip")
	s.treasuries[0] -= 1
	var before := s.market.funds[2]
	for i in 2000:
		s.move_person(lord, 0.1)
		lord.room = sim.town.building_at(lord.point, 0.0)
		s.decide(lord, 1, 10.0)
		if lord.task in [&"", &"idle"]:
			break
	check(lord.cultivation.manual_levels[C.SOUL_ALCHEMY] == 0 and lord.room == lord.home_room and s.market.funds[2] == before and s.treasuries[0] == PRICE + reserve - 1, "Cancel safely when treasury falls")
