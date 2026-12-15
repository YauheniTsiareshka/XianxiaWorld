extends "res://tests/check_hundred_days.gd"

const Resident = Sim.Society.Resident
const Contract = Resident.Contract
const Cultivation = Sim.Cultivation

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	for city in 3:
		var initial := Contract.offer(s.office_holder(city, &"lord"))
		check(initial.get("book") == 2 and initial.get("price") == 5000, "Founder terms")
	var lord := s.office_holder(0, &"lord")
	var quote := Contract.offer(lord)
	sim.hero = Cultivation.new(20)
	sim.hero_point = lord.point
	sim.silver = 5000
	var before := sim.save_state()
	var cash := s.treasuries[0]
	check(sim.obtain_lord_manual(lord, false, quote) and sim.silver == 0 and s.treasuries[0] == cash + 5000, "Cash goes to city")
	check(not sim.obtain_lord_manual(lord, true, quote), "No duplicate")
	check(sim.restore_state(before), "Restore prior to sale")
	s = sim.society
	lord = s.office_holder(0, &"lord")
	check(sim.obtain_lord_manual(lord, true, quote) and sim.silver == 5000 and sim.hero.active_manual == 2, "Credit teaches immediately")
	s.hero_oath.on_watch(sim.town.gates[0][0], sim.town.gates, 4)
	check(sim.restore_state(sim.save_state()), "Reload watch")
	s = sim.society
	s.hero_oath.on_watch(sim.town.gates[0][0], sim.town.gates, 4)
	s.hero_oath.close_day(1)
	check(s.hero_oath.debt == 4984, "One shift across reload")
	s.hero_oath.close_day(2)
	s.hero_oath.close_day(3)
	s.hero_oath.close_day(4)
	check(s.hero_oath.enemy_of(0) and not s.hero_oath.enemy_of(1), "Hero desertion")
	var full := Contract.new()
	full.sign(0, quote, 0)
	for day in range(1, 313):
		full.serve(day)
		full.serve(day)
	check(full.debt == 8, "No double counting")
	full.serve(313)
	check(not full.serving() and full.debt == 0 and full.city == -1, "Last partial payment")
	check(sim.restore_state(before), "Restore before succession")
	s = sim.society
	lord = s.office_holder(0, &"lord")
	lord.person_name = "Новый лорд"
	lord.personality = s.Finances.CALCULATING
	lord.cultivation = Cultivation.new(20)
	check(Contract.offer(lord).is_empty(), "No unknown manual")
	lord.cultivation.learn_manual(Cultivation.FIRE)
	lord.cultivation.manual_levels[Cultivation.FIRE] = 20
	var offer := Contract.offer(lord)
	check(offer.book == Cultivation.FIRE and offer.price >= 5500 and offer == Contract.offer(lord), "Stable personal price")
	check(not sim.obtain_lord_manual(lord, true, quote), "Reject stale offer")
	var guard := s.new_traveler(sim.town.portals[0])
	guard.cultivation = Cultivation.new(20)
	guard.home_city = 0
	guard.managed = true
	guard.paid_guard = true
	guard.office = &"guard"
	guard.task = &"idle"
	guard.personality = s.Finances.CALCULATING + " Любит риск."
	s.add_person(guard)
	check(s.seek_core_manual(guard) and guard.task == &"lord_copy" and not guard.path.is_empty(), "Walk to lord")
	guard.point = sim.town.buildings[s.LORD_HOUSES[0]].foot + Vector2.DOWN * 1.5
	s.decide(guard, 0, 10.0)
	check(guard.oath.debt == offer.price and guard.cultivation.active_manual == offer.book, "Borrow successor's manual")
	check(sim.restore_state(sim.save_state()), "Reload NPC debt")
	s = sim.society
	guard = s.all_people.back()
	var wage := guard.silver
	guard.oath.on_watch(sim.town.gates[0][0], sim.town.gates, 8)
	s.last_day = 1
	s.pay_guards(0)
	check(guard.silver == wage and guard.oath.debt == offer.price - 16, "Unpaid shift")
	s.last_day = 2
	s.pay_guards(0)
	check(guard.silver == wage and guard.oath.debt == offer.price - 16, "No free credit on days off")
	s.last_day = 3
	s.pay_guards(0)
	check(guard.oath.enemy_of(0) and not guard.paid_guard and sim.hostile_to_hero(guard), "Fugitive is immediately hostile")
	s.consider_bounty(guard.oath, guard.person_name, 3)
	check(guard.oath.bounty == 0, "No instant bounty")
	var other := s.new_traveler(sim.town.portals[0])
	s.add_person(other)
	other.oath.sign(0, offer, 1)
	other.oath.desert(2)
	var purse := sim.silver
	sim.region_damage({"type":"person","person":other}, 100000)
	check(not other.alive and sim.silver == purse, "Kill before posting gives no reward")
	s.treasuries[0] = 0
	s.consider_bounty(guard.oath, guard.person_name, 4)
	check(guard.oath.bounty == 0, "City cannot pay")
	s.treasuries[0] = 5000
	s.consider_bounty(guard.oath, guard.person_name, 5)
	s.consider_bounty(guard.oath, guard.person_name, 6)
	check(s.treasuries[0] == 4500 and guard.person_name in s.bounty_board(0), "Reserve exactly once")
	sim.region_damage({"type":"person","person":guard}, 100000)
	check(not guard.alive and sim.silver == purse + 500 and guard.oath.claim() == 0, "Kill after posting pays once")
	if not failed:
		print("PASS: lord succession, credit, unpaid watch, desertion and posted rewards")
	quit(1 if failed else 0)
