extends "res://tests/check_hundred_days.gd"

const Market = Sim.Market
const Freight = Sim.Society.Freight
const Gather = Sim.Society.Gathering
const MINT = Market.Job.MOON_MINT
const ROOT = Market.Job.ROOT

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	orders()
	check(sim.restore_state(initial), "Restore before foraging")
	foraging()
	check(sim.restore_state(initial), "Restore before freight")
	freight()
	if not failed:
		print("PASS: single herb contracts, capacity, voluntary trips, roadside gathering and reported herb prices")
	quit(1 if failed else 0)

func orders() -> void:
	var m := sim.market
	sim.hero_point = sim.society.office_holder(1, &"alchemist").point
	m.herb_stock[1] = PackedInt32Array([50,0,0,4])
	m.stock[1][Market.Item.FOUNDATION_PILL] = 0
	check(m.job(1, Market.Job.LEAF).is_empty() and not m.job(1, MINT).is_empty(), "Full leaves do not block mint")
	check(m.job(1, Market.Job.COMMON).is_empty(), "No new mixed orders")
	for city in 3:
		for kind in m.job_kinds(city):
			check(m.job_details(kind).requirements.count(0) == 3, "One ingredient per order")
	var cash := m.funds[1]
	check(m.accept_job(1, MINT) and sim.market_job(1, MINT) and m.accept_job(1, ROOT), "Concurrent requests")
	check(m.funds[1] == cash - 77 * 2 - 56, "Reserve real funds")
	check(sim.restore_state(sim.save_state()), "Load accepted single herb orders")
	m = sim.market
	check(m.cancel_job(1, MINT) and m.job_count(1, MINT) == 1, "Release only one payment")
	sim.herbs = PackedInt32Array([1,1,1,0])
	var start := sim.silver
	check(sim.market_deliver(1) and sim.herbs == PackedInt32Array([1,0,1,0]) and sim.silver == start + 77, "Only mint taken")
	check(m.deliver(1, sim.herbs, ROOT) == 56 and m.stock[1][Market.Item.FOUNDATION_PILL] == 1, "Brew with deliveries")
	check(m.funds[1] == cash - 133 and not m.cancel_job(1, MINT), "No double spending")
	m.herb_stock[1][1] = 49
	check(m.accept_job(1, MINT) and m.herb_quote(1,1,5).count == 0 and not m.accept_job(1,MINT), "Reserve last space")
	check(m.cancel_job(1,MINT) and m.herb_quote(1,1,5).count == 1, "Last free slot")
	m.funds[1] = 0
	check(not m.accept_job(1,ROOT) and m.herb_quote(1,2,1).count == 0, "No funds")
	var legacy := sim.save_state()
	legacy.market.reserved_jobs[1] = 1
	legacy.fields.herb_contract = 1
	legacy.fields.herb_contract_kind = Market.Job.COMMON
	legacy.fields.herbs = PackedInt32Array([2,2,2,0])
	check(sim.restore_state(legacy) and sim.market_deliver(1) and sim.silver == start + 77 + 350, "Honor earlier mixed order")

func foraging() -> void:
	var s := sim.society
	var counter := s.office_holder(1, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	var person := s.new_traveler(counter)
	person.task = &"settlement_wait"
	person.market_city = 1
	person.silver = 0
	person.last_income_at = -s.DAY
	person.begin_cultivation(0)
	s.add_person(person)
	s.now = sim.elapsed
	# Isolate this city without deleting the village's persistent garden plots.
	s.plants = s.plants.filter(func(plant): return plant.city != 1)
	s.plants.push_front({"kind":1,"point":Sim.Town.BLACK_SOUTH_GATE + Vector2.DOWN * 26,"city":1,"ripe":true,"ready_on":0})
	Gather.recruit(s, null)
	check(person.task == &"forage_quote", "Waiting cultivator seeks prices")
	person.path.clear()
	s.decide(person,0,8.0)
	check(person.task == &"forage_pick" and person.herbs[1] == 0 and person.silver == 0, "Travel before harvesting")
	check(sim.restore_state(sim.save_state()), "Save gathering trip")
	s = sim.society
	person = s.all_people.back()
	person.point = s.plants[0].point
	person.path.clear()
	s.decide(person,0,10.0)
	check(not s.plants[0].ripe and person.herbs[1] == 1 and person.silver == 0, "No remote sale")
	person.point = counter
	person.path.clear()
	s.decide(person,0,11.0)
	check(person.silver == 44 and person.herbs[1] == 0 and person.task == &"settlement_wait", "Return to housing queue after sale")
	var plant: Dictionary = s.plants[0]
	plant.ripe = true
	person.task = &"visit_home"
	person.home_city = 1
	person.point = plant.point + Vector2.UP * 3
	person.last_forage_day = -1
	var goal := person.point + Vector2.UP * 5
	person.path = PackedVector2Array([goal])
	s.gathering.detour(s, person)
	check(person.path.size() == 3 and person.path[0] == plant.point and person.path[-1] == goal, "Detour retains route")
	for i in 24:
		s.move_person(person,0.5)
	check(not plant.ripe and person.herbs[1] == 1 and person.point.distance_to(goal) <= 1.6, "Collect once and resume travel")

func freight() -> void:
	var m := sim.market
	var s := sim.society
	s.now = sim.elapsed
	m.stock[0][Market.Item.MEDICINE_FIRST] = 1
	m.herb_stock[0][1] = 40
	var person := s.new_traveler(s.office_holder(0, &"alchemist").point + s.SHOP_COUNTER_OFFSET)
	person.task = &"merchant"
	person.market_city = 1
	person.silver = 600
	s.add_person(person)
	var id := s.all_people.find(person)
	check(s.estimate_trip(person,1).is_empty(), "No live reading of remote demand")
	s.news.depart(id, 1, s.now, 0.0, s.local_quote(1))
	check(s.estimate_trip(person,1).is_empty(), "Prices in transit")
	s.news.arrive(id,0,0.0)
	var plan := s.estimate_trip(person,1)
	check(plan.get("margin",0)>0 and plan.buy == 0, "Herbs can pay for a trip alone")
	s.trade_at_shop(person)
	check(person.herbs[1] == 8 and m.herb_stock[0][1] == 32 and person.silver == 600 - plan.herbs.cost, "Physical wholesale purchase")
	check(sim.restore_state(sim.save_state()), "Reload price report and cargo")
	s = sim.society
	m = sim.market
	person = s.all_people[id]
	person.point = s.office_holder(1, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	person.path.clear()
	m.funds[1] = 44
	var cash := person.silver
	s.trade_at_shop(person)
	check(person.silver == cash + 44 and person.herbs[1] == 7 and m.herb_stock[1][1] == 1, "Stale price report, partial sale")
	check(m.funds[1] == 0 and person.merchant_destination == 0, "Return with remainder")
	s.now += 4 * s.DAY
	check(s.estimate_trip(person,1).is_empty(), "Expired information")
