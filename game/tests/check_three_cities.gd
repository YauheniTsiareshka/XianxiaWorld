extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Market = Sim.Market
const Town = Sim.Town
const ITEM := Market.Item.MEDICINE_FIRST

var sim := Sim.new()
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if "--disrupt" in OS.get_cmdline_user_args():
		check_disruption()
		if not failed:
			print("PASS: both trade routes recovered after losing both merchants.")
		quit(1 if failed else 0)
		return
	var initial := sim.save_state()
	check_layout()
	check_market()
	check_legacy(initial.duplicate(true))
	check(sim.restore_state(initial), "Restore the regional simulation")
	if "--layout-only" in OS.get_cmdline_user_args():
		if not failed:
			print("PASS: city roads, portal trips, accounts and save layout")
		quit(1 if failed else 0)
		return
	check_journeys()
	if not failed:
		print("PASS: three towns, six physical news routes, two freight lines, independent prices, portal and migration.")
	quit(1 if failed else 0)

func check_layout() -> void:
	var count := Town.Roster.CITY_COUNT
	check(sim.town.roads.size() == count*(count-1)/2, "All pairs have a road")
	for origin in count:
		sim.hero_point = sim.town.portals[origin]
		var next := (origin+1)%count
		sim.silver = sim.society.portals.fare(origin,next)
		check(sim.use_portal(sim.society.portals.on_duty(origin, 0), next) and sim.town.city_at(sim.hero_point) == next, "Paid portal trip")
		for office in [&"lord", &"tavern", &"alchemist", &"trader"]:
			var keeper := sim.society.trading_post_keeper(origin) if office == &"trader" else sim.society.office_holder(origin, office)
			check(keeper != null and sim.town.city_at(keeper.point) == origin, "Local office %d %s" % [origin, office])
		for destination in count:
			if origin == destination:
				continue
			var path := sim.town.road(origin, destination)
			check(path[0] == sim.town.portals[origin] and path[-1] == sim.town.portals[destination], "Road endpoints")
			for i in range(1, path.size()):
				check(not sim.town.route_crossed(path[i - 1], path[i]), "Dry path through the mountain passes")

func check_market() -> void:
	sim.market.advance_supply(3.0)
	var other := sim.market.funds[1]
	sim.hero_point = sim.society.office_holder(2, &"alchemist").point
	sim.medicines[0] = 1
	var silver := sim.silver
	check(sim.sell_import() and sim.silver == silver + 297, "Jade Crane pays for the actual sale")
	check(sim.market.funds[1] == other and sim.market.stock[1][ITEM] == 0 and sim.market.stock[2][ITEM] == 1, "Separate cash and stock")
	check(sim.market.import_price(0, 1) == 350 and sim.market.import_price(0, 2) == 300, "Independent shortages")
	check(sim.tavern_news(0).contains("пока нет"), "No immediate price leak")
	for source in [1, 2]:
		var courier := sim.society.office_holder(source, &"tavern")
		var id := sim.society.all_people.find(courier)
		sim.news.depart(id, source, sim.elapsed, 0.0, sim.society.local_quote(source))
		sim.news.arrive(id, 0, 0.0)
	var heard := sim.tavern_news(0)
	check(heard.contains("350") and heard.contains("300") and heard.contains("Нефритового") and heard.contains("Чёрного"), "Concurrent price reports")
	sim.market.receive_freight(7, 2)
	check(sim.tavern_news(0) == heard, "Remote restocking must wait for another journey")

func check_legacy(state: Dictionary) -> void:
	var society: Dictionary = state.region.society
	while society.people.back().office == &"portal" or society.people.back().home_city == 2 or society.people.back().market_city == 2:
		society.people.pop_back()
		society.living.resize(society.living.size() - 1)
	society.plants = society.plants.filter(func(p): return p.city != 2)
	society.erase("jade_business_cash")
	society.erase("last_visit_days")
	for field in Sim.Society.CITY_ACCOUNTS + ["treasuries", "raid_alarm_gates"]:
		society[field].resize(2)
	for field in ["funds", "reserved_jobs", "stock", "herb_stock"]:
		state.market[field].resize(2)
	state.market.erase("shortages")
	state.market.empty_days = 2.5
	state.news.warnings.resize(2)
	state.news.local_people.resize(2)
	var carrier: int = society.people.find_custom(func(p): return p.task == &"merchant")
	society.people[carrier].market_city = 0
	state.news.received[0] = {"origin": 1, "at": sim.elapsed, "carrier": carrier, "personal": {}, "public": {}, "quote": {"price": 300, "bids": PackedInt32Array([255])}, "warning": 0.0}
	if Town.Roster.CITY_COUNT != 3:
		check(not sim.restore_state(state), "Reject a two-town save on the expanded map")
		return
	check(sim.restore_state(state), "Migrate a two-town campaign")
	check(sim.society.all_people[carrier].market_city == 1 and sim.market.import_price() == 300 and sim.market.import_price(0, 2) == 200, "Preserve the old carrier and market")
	check(sim.tavern_news(0).contains("300") and sim.news.latest(0, 2).is_empty(), "Map legacy news to one source")
	var count := sim.residents.size()
	check(sim.restore_state(sim.save_state()) and sim.residents.size() == count and sim.society.office_holder(2, &"tavern") != null, "Migrate only once")

func check_journeys() -> void:
	var seen := {}
	var delivered := {}
	# Several independent carriers can choose the same destination. An empty
	# bag on a different carrier is not a delivery. Check the actual transaction.
	var arrival := func(city: int, count: int):
		check(count>0 and sim.market.stock[city][ITEM]>=count,"Cargo credited to the receiving shop")
		if not delivered.has(city):
			print("Delivery to ",Town.DESTINATIONS[city]," units ",count," at ",sim.elapsed)
		delivered[city]=true
	sim.society.freight_delivered.connect(arrival)
	for city in 3:
		sim.record_news("Проверка ворот %d" % city, null, city)
	var horizon := ceili(2.5 * sim.town.freight_distances[1] / Sim.TownResident.SPEED)
	for step in range(0,horizon,5):
		sim.advance(5.0)
		if step == 800:
			check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))), "Reload both shipments on the road")
			sim.society.freight_delivered.connect(arrival)
		for key in sim.news.received:
			if key.x >= 3 or key.y >= 3 or seen.has(key):
				continue
			var packet: Dictionary = sim.news.received[key]
			var person := sim.society.all_people[packet.carrier]
			var transit: float = sim.elapsed - packet.at
			var ticket := "%s · портал · %s → %s · −%d серебра" % [person.person_name, Town.DESTINATIONS[key.y], Town.DESTINATIONS[key.x], sim.society.portals.fare(key.y, key.x)]
			var by_portal := transit == 0.0 and person.point.distance_to(sim.town.portals[key.x]) <= 6.0 \
				and sim.world_events.any(func(event): return event.contains(ticket))
			check(person.alive and sim.town.city_at(person.point) == key.x and (transit > 400 or by_portal), "News requires a living arrival by road or a paid portal trip")
			check(packet.origin == key.y and key.x != key.y, "No cross-contamination of inboxes")
			print("News ", key.y, " -> ", key.x, " by ", person.person_name, " at ", step + 5, " transit ", sim.elapsed - packet.at)
			seen[key] = step + 5
		if delivered.has(1) and delivered.has(2) and seen.size() == 6:
			break
	check(delivered.has(1) and delivered.has(2) and seen.size() == 6, "All original trade and travel routes used")
	check(sim.society.merchant_duty_total[1] > 0 and sim.society.merchant_duty_total[2] > 0, "Each importer collects its own duties")

func check_disruption() -> void:
	var lost := {}
	var hired := {}
	var restored := {}
	for step in range(0,48000,5):
		if step == 200:
			for person in sim.residents.duplicate():
				if person.task == &"merchant" and person.market_city in [1,2]:
					check(sim.town.city_at(person.point) == -1, "Both merchants are outside the walls")
					lost[person.market_city] = person.person_name
					sim.society.damage_person(person, 100000.0)
			check(lost.size() == 2, "Both initial carriers were removed")
			check(sim.society.attack_sites.size() == 2, "Both attack sites remain visible to travelers")
		if step == 2650:
			check(sim.restore_state(sim.save_state()), "Reload during recovery")
		sim.advance(5.0)
		if step < 200:
			continue
		var active := 0
		for person in sim.residents:
			if person.task != &"merchant" or person.market_city not in [1,2]:
				continue
			var city: int = person.market_city
			active += 1
			check(active <= 2, "Changing destination cannot create extra traders")
			if not hired.has(person.person_name):
				hired[person.person_name] = city
				check(not lost.values().has(person.person_name) and (sim.society.last_day >= 3 or not sim.society.trade_rumor(0, city).is_empty()), "Replacement by a volunteer or scheduled recruitment")
				print("New carrier ", person.person_name, " recruited for ", Town.DESTINATIONS[city], " at ", step + 5)
			elif hired[person.person_name] != city:
				print("Changed route ", person.person_name, " to ", Town.DESTINATIONS[city], " at ", step + 5)
				hired[person.person_name] = city
		for city in [1, 2]:
			if sim.market.stock[city][ITEM] > 0 and not restored.has(city):
				check(sim.residents.any(func(p): return hired.has(p.person_name) and p.task == &"merchant" and p.market_city == city and sim.town.city_at(p.point) == city and p.merchant_destination == 0), "A replacement delivered to this shop")
				restored[city] = step + 5
				print("Restocked ", Town.DESTINATIONS[city], " at ", step + 5, " units ", sim.market.stock[city][ITEM])
		if restored.size() == 2:
			break
	check(restored.size() == 2, "Both towns received supplies after the disruption")
