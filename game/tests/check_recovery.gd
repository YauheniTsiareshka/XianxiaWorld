extends "res://tests/check_hundred_days.gd"

const Town = preload("res://region17_town.gd")
const Cultivation = preload("res://cultivation_state.gd")
const DAY = Sim.SECONDS_PER_DAY
var world: Dictionary

func fresh() -> void:
	sim = Sim.new()
	sim.load_map(world)

func run() -> void:
	world = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	check_work()
	check_camp()
	check_overflow()
	check_gate_advice()
	check_crowding()
	check_raid_choice()
	for objective in ["tribute", "treasury", "shop"]:
		check_raid(objective)
	check_recovery()
	if not failed:
		print("PASS: work, migration, camps, raids and recovery")
	quit(1 if failed else 0)

func citizen(city: int, silver: int) -> Sim.TownResident:
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[city])
	p.home_city = city
	p.market_city = city
	p.task = &"idle"
	p.role = "Горожанин"
	p.silver = silver
	p.last_income_at = 0.0
	s.add_person(p)
	return p

func check_work() -> void:
	fresh()
	var s := sim.society
	s.now = 3.5 * DAY
	s.treasuries.fill(0)
	sim.market.funds.fill(0)
	for city in s.CAPACITIES.size():
		s.business_cash(city).fill(0)
	var rich := citizen(0, 80)
	s.decide(rich, 3, 12.0)
	check(rich.home_city == 0, "Savings should buy more time to find work")
	var poor := citizen(0, 0)
	s.decide(poor, 3, 12.0)
	check(poor.task == &"camp", "No income, savings or jobs must still lead to exile")
	s.business_cash(2)[0] = 80
	var worker := citizen(0, 0)
	s.decide(worker, 3, 12.0)
	check(worker.home_city == -1 and worker.task == &"arrival" and worker.market_city == 2 and not worker.path.is_empty(), "Take the road to a funded job")
	if worker.task == &"arrival":
		s.last_day = 3
		sim.elapsed = s.now
		var saved := s.save_state()
		var copy := Sim.new()
		copy.load_map(world)
		check(copy.society.restore_state(saved) and copy.society.all_people.back().migration_day == 3, "Preserve the migration cooldown on the road")
		worker.point = sim.town.portals[2]
		worker.path.clear()
		worker.path_index = 0
		s.settle_arrival(worker)
		check(worker.home_city == 2 and worker.task == &"tavern_work", "Take a shift on arrival")
		worker.task = &"idle"
		worker.path.clear()
		worker.path_index = 0
		s.business_cash(2).fill(0)
		s.business_cash(1)[0] = 100
		s.decide(worker, 3, 12.0)
		check(worker.task != &"arrival", "Do not move between towns again immediately")

func make_band(city: int, count: int) -> Dictionary:
	var s := sim.society
	var band := {"name": "Проверка", "camp": s.forest_camp(city), "members": [], "raid_city": -1, "last_raid": -6000.0, "split_rule": 0}
	s.bands.append(band)
	for i in count:
		var b := s.new_traveler(band.camp + Vector2.RIGHT * (i % 4))
		s.add_person(b)
		s.add_bandit(b, band)
	return band

func wallets(band: Dictionary) -> int:
	var total := 0
	for p in band.members:
		total += p.silver
	return total

func check_camp() -> void:
	fresh()
	var s := sim.society
	var band := make_band(1, 3)
	var recruit := citizen(1, 5)
	s.leave_city(recruit)
	recruit.point = band.camp
	recruit.path.clear()
	s.join_band(recruit)
	check(recruit.faction == band.name, "Admit a poor applicant")
	var hp := recruit.health()
	s.resolve_bandit_hit(band.members[0], recruit, band, 40.0, band.camp)
	check(recruit.health() == hp, "A pending attack must not hit a new ally")
	var visitor := citizen(1, 90)
	s.leave_city(visitor)
	visitor.point = band.camp
	visitor.path.clear()
	var before := wallets(band)
	s.join_band(visitor)
	check(visitor.alive and visitor.silver == 60 and wallets(band) == before + 30 and visitor.task == &"arrival", "Take one third and let the visitor go")
	band.raid_city = 1
	var rejected := citizen(1, 0)
	s.leave_city(rejected)
	rejected.point = band.camp
	rejected.path.clear()
	s.join_band(rejected)
	check(rejected.alive and rejected.task == &"arrival" and rejected.faction.is_empty(), "A raiding band turns applicants away")

func check_overflow() -> void:
	fresh()
	var s := sim.society
	var band := make_band(1, 12)
	var p := citizen(1, 90)
	s.leave_city(p)
	p.point = band.camp
	p.path.clear()
	s.join_band(p)
	for city in s.CAPACITIES.size():
		while s.population(city) < s.CAPACITIES[city]:
			citizen(city, 0)
	p.point = sim.town.portals[1]
	p.path.clear()
	p.path_index = 0
	s.settle_arrival(p)
	check(p.task != &"camp" and p.silver == 60, "Do not send a rejected visitor straight back for another robbery")
	var jade:=s.living.filter(func(q):return q.home_city==2 and q.task==&"idle")
	jade.back().home_city = -1
	s.advance_day(1)
	check(p.task == &"arrival" and p.market_city == 2, "A waiting settler should take a newly available place")
	var late := s.new_traveler(sim.town.portals[1])
	late.task = &"arrival"
	late.market_city = 1
	s.add_person(late)
	s.settle_arrival(late)
	check(late.task == &"settlement_wait", "An inbound settler has already taken the last spot in Jade")

func check_crowding() -> void:
	fresh()
	var s := sim.society
	var band := make_band(1, 12)
	var p := citizen(1, 0)
	s.leave_city(p)
	p.point = band.camp + Vector2.UP * 5.0
	p.path = PackedVector2Array([band.camp])
	p.path_index = 0
	s.move_person(p, 0.1)
	s.decide(p, 0, 10.0)
	check(p.task == &"arrival", "A full camp can turn away visitors even if the exact waypoint is occupied")
	p.market_city = 2
	p.task = &"arrival"
	p.point = sim.town.portals[2] + Vector2.RIGHT * 4.0
	p.path = PackedVector2Array([sim.town.portals[2], s.arrival_destination(p)])
	p.path_index = 0
	s.move_person(p, 0.1)
	s.decide(p, 0, 10.0)
	check(p.home_city == 2, "A settler inside Jade should not be blocked by a crowded portal")

func check_gate_advice() -> void:
	fresh()
	var s := sim.society
	for p in s.living:
		if p.task == &"arrival":
			p.home_city = p.market_city
			p.task = &"idle"
			p.point = sim.town.portals[p.home_city]
	for city in s.CAPACITIES.size():
		while s.population(city) < s.CAPACITIES[city] - int(city in [1,2]):
			citizen(city, 0)
	var guard := s.Watch.officer(s, 0)
	check(guard != null, "White Crane has a guard to answer the ferry")
	var id := s.all_people.find(guard)
	s.news.depart(id, 2, s.now, 0.0, {}, 1)
	var probe := s.new_traveler(Town.GATE + Vector2.DOWN * 5)
	check(s.Watch.vacancy(s, probe, s.settlement_slots(), guard) == 1, "Advice does not use undelivered news")
	s.news.arrive(id, 0, 0.0)
	check(s.Watch.vacancy(s, probe, s.settlement_slots(), guard) == 2, "Prefer a vacancy confirmed by a traveler")
	probe.oath.city = 2
	probe.oath.deserted = 0
	check(s.Watch.vacancy(s, probe, s.settlement_slots(), guard) == 1, "Do not send a fugitive to a hostile town")
	var first := s.all_people.size()
	s.ferry_arrives(10)
	var group := s.all_people.slice(first)
	check(group.all(func(p): return p.task == &"ask_guard"), "Approach the watch before deciding")
	var entered := false
	for tick in 600:
		s.index_gate_traffic()
		for p in group:
			s.move_person(p, 0.125)
			if p.task == &"ask_guard":
				s.decide(p, 0, 10.0)
			entered = entered or sim.town.city_at(p.point) == 0
		if group.all(func(p): return p.task != &"ask_guard"):
			break
	check(not entered, "The interview takes place outside the wall")
	var travelers := group.filter(func(p): return p.task == &"arrival")
	var exiles := group.filter(func(p): return p.task == &"forest_exile")
	check(travelers.size() == 2 and exiles.size() == 8 and Array(s.settlement_slots()).all(func(n):return n==0), "Reserve each actual vacancy once")
	for p: Sim.TownResident in travelers:
		var start: Vector2 = p.point
		for waypoint in p.path:
			var segment := roundi(start.distance_to(waypoint) * 2.0) + 1
			for i in segment:
				var sample := start.lerp(waypoint, float(i) / segment)
				if Town.CITY.has_point(sample) or sim.town.wall_at(sample, 0.15):
					check(false, "Bypass must avoid White Crane and use the destination gate")
					break
			start = waypoint
		check(sim.town.city_at(start) == p.market_city, "Bypass reaches the chosen town")
	# The furthest destination is now over 17 km away.
	for tick in 6000:
		if travelers.all(func(p): return p.home_city==p.market_city): break
		s.index_gate_traffic()
		for p in travelers:
			if p.task == &"arrival":
				s.move_person(p, 5.0)
				s.decide(p, 0, 10.0)
	check(travelers.all(func(p): return p.home_city == p.market_city), "Travelers actually settle after walking around White Crane")
	if exiles.size() < 3:
		return
	var saved := s.save_state()
	var copy := Sim.new()
	copy.load_map(world)
	check(copy.society.restore_state(saved) and copy.society.all_people.back().path == group.back().path, "Keep the guard's directions across a reload")
	var applicant := exiles[0] as Sim.TownResident
	applicant.personality = "Хочет научиться собирать ци."
	for tick in 400:
		s.move_person(applicant, 1.0)
		s.decide(applicant, 0, 10.0)
		if applicant.task != &"forest_exile":
			break
	check(applicant.task == &"sect_trial" and applicant.admission.pending() and not applicant.admission.joined, "Seekers must walk to the sect and still pass the trial")
	for p in exiles.slice(1, 3):
		p.personality = "Ищет товарищей."
		if posmod(p.person_name.hash(), 4) == 0:
			p.person_name += "б"
		p.point = Vector2(Town.FOREST_PATCHES[6].get_center())
		p.path.clear()
		p.path_index = 0
		s.index_gate_traffic()
		s.decide(p, 0, 10.0)
	check(exiles[1].task == &"outlaw" and exiles[2].faction == exiles[1].faction, "Volunteers can form a band in the forest")

func check_raid_choice() -> void:
	fresh()
	var s := sim.society
	var band := make_band(1, 8)
	var restored := s.restore_band(s.save_state().bands[0], s.all_people)
	check(s.choose_raid_goal(band, 1) == s.choose_raid_goal(restored, 1), "Reloading must not change a band's first objective")
	s.treasuries[1] = 0
	check(s.choose_raid_goal(band, 1) == "shop", "An empty treasury cannot pay tribute")
	s.black_business_cash[1] = 0
	check(s.choose_raid_goal(band, 1).is_empty(), "Do not raid an empty town")

func check_raid(goal: String) -> void:
	fresh()
	var s := sim.society
	var band := make_band(1, 8)
	s.now = sim.elapsed
	band.raid_city = 1
	band.last_raid = s.now
	band.raid_goal = goal
	var record: Dictionary = s.save_state().bands[0]
	var restored := s.restore_band(record, s.all_people)
	check(restored.get("raid_goal") == goal, "Remember the goal of an active raid")
	var guard := s.office_holder(1, &"lord")
	guard.office = &""
	for b in band.members:
		b.cultivation = Cultivation.new(10)
		b.point = sim.town.gates[1][0] if goal == "tribute" else sim.town.buildings[Town.BLACK_TRADE if goal == "shop" else Town.BLACK_LORD_HOUSE].foot
	var victim := citizen(1, 45)
	victim.point = band.members[0].point
	var before := wallets(band)
	var balance := s.black_business_cash[1] if goal == "shop" else s.treasuries[1]
	s.act_for_bands()
	var cost := balance - (s.black_business_cash[1] if goal == "shop" else s.treasuries[1])
	check(cost > 0 and wallets(band) == before + cost, "Transfer real silver for " + goal)
	check(band.raid_city == -1 and band.members[0].task == &"raid_retreat", "Retreat after " + goal)
	check(victim.alive and victim.health() == Sim.TownResident.MORTAL_MAX_HP, "Spare civilians")
	s.act_for_bands()
	check(wallets(band) == before + cost, "Do not collect twice")

func check_recovery() -> void:
	fresh()
	var s := sim.society
	var band := make_band(2, 8)
	band.raid_city = 2
	band.last_raid = s.now
	s.end_raid(band)
	check(s.restore_band(s.save_state().bands[0], s.all_people).get("last_target") == 2, "Remember which city needs to recover")
	for p in s.living.duplicate():
		if p.home_city == 2 and p.office != &"lord":
			s.damage_person(p, 9999999.0)
	var first := s.all_people.size()
	s.ferry_arrives(10)
	var settlers := 0
	for p in s.all_people.slice(first):
		if p.market_city == 2:
			settlers += 1
	check(settlers >= 3, "Reserve ferry places for a devastated city")
	for i in 8:
		citizen(2, 12)
	s.advance_day(1)
	check(s.office_holder(2, &"alchemist") != null and s.office_holder(2, &"trader") != null and s.office_holder(2, &"tavern") != null, "Reopen businesses")
	check(s.guard_count(2) >= 1, "Rebuild watch from idle residents")
