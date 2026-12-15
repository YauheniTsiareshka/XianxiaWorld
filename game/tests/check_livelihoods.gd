extends "res://tests/check_hundred_days.gd"

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var legacy := sim.save_state()
	legacy.region.society.erase("last_craft_day")
	for row in legacy.region.society.people:
		row.erase("daily_needs")
	check(sim.restore_state(legacy), "Old saves have no outstanding expenses")
	s = sim.society
	s.now = s.DAY * 1.25
	s.last_day = 1
	var start := s.all_people.size()
	for i in 35:
		var worker := s.new_traveler(sim.town.portals[1])
		worker.home_city = 1
		worker.silver = 100 - i
		worker.begin_cultivation(0)
		worker.meditating = true
		s.add_person(worker)
	var poor := s.all_people.back() as Sim.Society.Resident
	var guest := s.all_people[start]
	guest.silver = 0
	var cash := s.black_business_cash[1]
	var tax := s.treasuries[1]
	s.issue_craft_orders(1, guest)
	check(guest.task != &"craft" and poor.task == &"craft" and not poor.meditating, "Prioritize low balances, respect conversations and pause meditation")
	check(s.living.filter(func(p): return p.home_city == 1 and p.task == &"craft").size() == 30, "Daily export quota")
	var conversation := preload("res://town_conversation.gd").new()
	root.add_child(conversation)
	var lines := conversation.ordinary_lines(poor)
	check(lines[0].contains("сумки") and lines[1][0][1].contains("14"), "Worker explains local orders and real pay")
	conversation.free()
	s.decide(poor, 1, 7.0)
	check(poor.silver == 66 and poor.shift_ends_at > s.now, "No advances")
	check(sim.restore_state(sim.save_state()), "Save during work")
	s = sim.society
	poor = s.all_people.back()
	s.issue_craft_orders(1, null)
	check(s.all_people[start].task != &"craft", "Reload cannot renew orders")
	s.now = poor.shift_ends_at
	s.decide(poor, 1, 12.0)
	check(poor.silver == 80 and poor.task == &"idle" and poor.shift_ends_at == 0.0, "One external payment on completion")
	check(s.black_business_cash[1] - cash + s.treasuries[1] - tax == 4, "Commission including tax")
	check(sim.restore_state(sim.save_state()), "Save before meals")
	s = sim.society
	poor = s.all_people.back()
	guest = s.all_people[start]
	guest.silver = 52
	guest.daily_needs = guest.MEAL | guest.SUPPLIES
	var hunter := s.all_people[start + 1]
	hunter.silver = 100
	hunter.daily_needs = hunter.MEAL | hunter.SUPPLIES
	var receipts := s.black_business_cash[0] + s.black_business_cash[1] + s.treasuries[1]
	s.collect_business_revenue(1)
	s.collect_business_revenue(1)
	check(poor.silver == 77 and guest.silver == 52 and hunter.silver == 94, "Meals and supplies once, no debt below reserve")
	check(s.black_business_cash[0] + s.black_business_cash[1] + s.treasuries[1] == receipts + 9, "Actual sales including tax")
	check(s.treasuries[1] - tax == 1, "Tax accumulates on commission and actual purchases")
	var other := s.all_people[s.all_people.size() - 2]
	var wallet := other.silver
	check(other.task == &"craft", "Pending work still active")
	other.point = sim.town.portals[0]
	s.decide(other, 1, 12.0)
	check(other.silver == wallet and other.task == &"idle" and other.daily_needs == 0, "No payment or bill for a missing worker")
	var guard := s.living.filter(func(p): return p.paid_guard and p.home_city == 0)[0] as Sim.Society.Resident
	guard.silver = 100
	guard.daily_needs = guard.MEAL | guard.SUPPLIES
	s.collect_business_revenue(0)
	check(guard.silver == 100, "On-duty supplies are provided")
	s.advance_day(2)
	check(guest.daily_needs == 0 and guard.daily_needs == 0, "Unmet needs expire without debt")
	if not failed:
		print("PASS: external orders, eligibility, needs, reserve, tax and save compatibility")
	quit(1 if failed else 0)
