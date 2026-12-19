extends "res://tests/check_hundred_days.gd"

const Resident = Sim.Society.Resident
const Market = Sim.Society.Market
const Cultivation = Sim.Society.Cultivation

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[0])
	p.home_city = 0
	p.task = &"idle"
	p.cultivation = Cultivation.new(8)
	p.silver = 2000
	s.add_person(p)
	sim.market.stock[0][Market.Item.MEDICINE_FIRST + Market.INSIGHT] = 2
	check(s.Finances.reserve(p, sim.market) == 2000 and not s.wants_insight(p), "Prioritize a missing Foundation manual from level eight")
	p.silver = 2160
	check(s.wants_insight(p), "Surplus is available for insight")
	p.silver = 2000
	p.daily_needs = Resident.MEAL
	s.collect_business_revenue(0)
	check(p.silver == 2000, "Optional purchases cannot consume savings")
	p.cultivation = Cultivation.new(10)
	p.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	sim.market.stock[1][Market.Item.FOUNDATION_PILL] = 1
	# Run the full decision cycle even when the roster exceeds MIN_SPREAD.
	s.advance(0.2, 0.2, null)
	check(p.task == &"goal_shop" and p.silver == 2000 and not p.path.is_empty(), "Civilian leaves for Black Crane without remote payment")
	check(not s.can_pay_portal(p, 100), "Preserve the manual price")
	check(sim.restore_state(sim.save_state()), "Trip survives reload")
	s = sim.society
	p = s.all_people.back()
	p.point = s.office_holder(1, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	p.path.clear()
	s.decide(p, 0, 9.0)
	check(p.silver == 0 and p.cultivation.active_manual == 1 and p.task == &"goal_return", "Buy manual first and return")
	check(p.cultivation.manual_levels[0] == 10 and s.shop_tax_total[1] == 300, "Previous mastery retained and tax collected")
	p.point = sim.town.portals[0]
	p.path.clear()
	s.decide(p, 0, 10.0)
	p.silver = 1000
	check(not s.start_goal_trip(p), "No pill trip until the new technique is mastered")
	p.cultivation.practice(100.0, 1.0)
	s.advance(0.2, 12.0, null)
	check(p.task == &"goal_shop" and not s.can_pay_portal(p, 100), "Protect the pill budget")
	p.point = s.office_holder(1, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	p.path.clear()
	s.decide(p, 0, 11.0)
	check(p.silver == 0 and p.breakthrough_pills[0] == 1 and s.shop_tax_total[1] == 450, "Pill bought and taxed")
	p.point = sim.town.portals[0]
	p.path.clear()
	s.decide(p, 0, 12.0)
	check(p.cultivation.breaking_through() and p.breakthrough_pills[0] == 0, "Use pill after returning")
	p.cultivation.cancel_breakthrough()
	p.cultivation.attempt_breakthrough(0.0, 0.0)
	check(p.cultivation.can_gain_knowledge() and p.cultivation.rank == 11, "Continue with the new manual")
	check(sim.restore_state(sim.save_state()), "Purchased technique survives save and load")
	check_alternatives()
	check_sect()
	check_shortage_and_healing()
	check_round_trip()
	if not failed:
		print("PASS: savings, travel, breakthrough, manual, sect, scarcity and emergency treatment")
	quit(1 if failed else 0)

func check_alternatives() -> void:
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[1])
	p.home_city = 1
	p.cultivation = Cultivation.new(10)
	p.cultivation.rank = 11
	p.silver = 2000
	p.scrolls[Cultivation.VINE] = 1
	s.use_owned_manual(p)
	check(p.cultivation.active_manual == Cultivation.VINE and p.scrolls[Cultivation.VINE] == 0 and p.silver == 2000, "Study an owned scroll before buying")
	p.cultivation.select_manual(0)
	p.scrolls[1] = 1
	s.use_owned_manual(p)
	check(p.cultivation.active_manual == Cultivation.VINE and p.scrolls[1] == 1, "Prefer a known technique")
	p.cultivation = Cultivation.new(10)
	p.cultivation.manual_levels[1] = 10
	p.cultivation.select_manual(1)
	p.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	p.cultivation.pills[0] = 1
	check(not s.start_goal_trip(p), "No duplicate pill")
	p.cultivation.attempt_breakthrough(0.99, 0.99)
	check(s.Finances.reserve(p, sim.market) == 1000 and not s.start_goal_trip(p), "Failed attempt needs fresh readiness but keeps savings goal")
	var panel := preload("res://town_conversation.gd").new()
	root.add_child(panel)
	panel.simulation = sim
	panel.resident = p
	p.silver = 780
	panel.refresh_profile()
	check(panel.profile.text.contains("Пилюля основания") and panel.profile.text.contains("220"), "Show savings gap in conversation")
	panel.free()

func check_sect() -> void:
	var s := sim.society
	var pupil := s.living.filter(func(p): return p.office == &"disciple")[0] as Resident
	var c := pupil.cultivation
	c.rank = 20
	c.manual_levels[c.active_manual] = 20
	c.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	pupil.silver = 3000
	sim.market.stock[1][Market.Item.CORE_PILL] = 1
	pupil.merits.accept(Resident.Merits.Task.COURT, 0)
	s.seek_cultivation_purchases(null)
	check(pupil.task == &"sect", "Do not interrupt sect errands")
	pupil.merits.cancel()
	s.seek_cultivation_purchases(null)
	check(pupil.task == &"goal_shop" and not pupil.path.is_empty(), "Disciple can leave for a core pill")
	pupil.point = s.office_holder(1, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	s.decide(pupil, 0, 9.0)
	check(pupil.task == &"goal_return" and pupil.silver == 0 and pupil.breakthrough_pills[1] == 1, "Buy the right pill for the second realm")
	pupil.point = sim.town.SECT_COURT
	pupil.path.clear()
	s.decide(pupil, 0, 10.0)
	check(c.breaking_through() and pupil.task == &"sect", "Return to the sect before starting the breakthrough")
	check(sim.restore_state(sim.save_state()), "Branch and breakthrough remain loadable")

func check_shortage_and_healing() -> void:
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[0])
	p.home_city = 0
	p.cultivation = Cultivation.new(10)
	p.cultivation.manual_levels[1] = 10
	p.cultivation.select_manual(1)
	p.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	p.silver = 1000
	s.add_person(p)
	sim.market.stock[1][Market.Item.FOUNDATION_PILL] = 0
	check(not s.start_goal_trip(p) and s.Finances.reserve(p, sim.market) == 1000, "Keep savings during shortage")
	sim.market.stock[1][Market.Item.FOUNDATION_PILL] = 1
	check(s.start_goal_trip(p), "Restock reopens the trip")
	sim.market.stock[1][Market.Item.FOUNDATION_PILL] = 0
	s.decide(p, 0, 10.0)
	check(p.task == &"goal_return" and p.silver == 1000 and p.breakthrough_pills[0] == 0, "No missing stock or imaginary payment")
	p.point = s.office_holder(0, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	s.buy_remedy(p)
	check(p.silver == 1000, "No preventive stockpiling from savings")
	p.cultivation.injured = true
	s.buy_remedy(p)
	check(p.silver == 900 and not p.cultivation.injured, "Emergency treatment takes priority")

func check_round_trip() -> void:
	sim = Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[0])
	p.home_city = 0
	p.task = &"idle"
	var fare := s.portals.fare(0,1)
	p.silver = 3000 + 3*fare
	p.cultivation = Cultivation.new(10)
	p.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	p.cultivation.failed_attempts = 5 # Guaranteed success for the route test.
	s.add_person(p)
	s.index_gate_traffic()
	for trip in 2:
		s.seek_cultivation_purchases(null)
		check(p.task == &"goal_shop", "Depart for the current goal")
		var step := 5.0
		for i in ceili(2*s.portals.distance(0,1)/(Resident.SPEED*step))+600:
			s.now += step
			s.move_person(p, step)
			s.decide(p, int(s.now / s.DAY), 12.0)
			if p.task == &"idle":
				break
		check(p.task == &"idle" and sim.town.city_at(p.point) == 0, "Return to White Crane by portal or road")
		if trip == 0:
			check(p.silver == 1000+fare and p.cultivation.active_manual == 1, "Two fares and one manual")
			p.cultivation.practice(100.0, 1.0)
	check(p.silver == 0 and p.cultivation.breaking_through(), "Pill plus outbound fare, walk back for free")
	s.now += Cultivation.BREAKTHROUGH_GATHER_TIME + 1
	s.finish_resident_breakthrough(p)
	check(p.cultivation.rank == 11, "Successful breakthrough after mastering the technique")
	p.cultivation.practice(100.0, 1.0)
	check(p.cultivation.rank > 11, "Technique permits progression past Foundation level one")
