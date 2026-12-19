extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Resident = Sim.TownResident
const Market = Sim.Market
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
	var initial := sim.save_state()
	check_prices()
	check(sim.restore_state(initial), "Fresh economy")
	check_shoppers()
	check(sim.restore_state(initial), "Fresh escort test")
	check_security()
	check(sim.restore_state(initial), "Restore before testing the route")
	check_recovery()
	if not failed:
		print("PASS: supply pricing, resale, local demand, tavern recruitment, escort and restored trade.")
	quit(1 if failed else 0)

func check_prices() -> void:
	var market := sim.market
	var initial := sim.save_state()
	initial.market.erase("shortages")
	for key in ["attack_sites", "next_market_check", "escort", "escort_client", "escort_pairs"]:
		initial.region.society.erase(key)
	check(sim.restore_state(initial), "Legacy trade save")
	market = sim.market
	market.advance_supply(1.9)
	check(market.import_price() == 200 and sim.society.trade_rumor(0).is_empty(), "Ordinary freight grace period")
	market.advance_supply(0.1)
	check(market.import_price() == 250 and sim.tavern_news(1).contains("250") and not sim.tavern_news(0).contains("250"), "Only the local tavern quotes the new price")
	market.advance_supply(1.5)
	check(market.import_price() == 350, "Price cap")
	sim.hero_point = sim.society.office_holder(0, &"alchemist").point
	sim.silver = 100
	check(sim.market_buy(0, &"medicine_0") and not sim.sell_import(), "Buy locally, no remote sale")
	sim.hero_point = sim.society.office_holder(1, &"alchemist").point
	var quote := market.freight_bid()
	var cash := market.funds[1]
	market.funds[1] = quote - 1
	check(not sim.sell_import() and sim.medicines[0] == 1 and market.import_price() == 350, "No loss on refusal")
	market.funds[1] = cash
	check(sim.sell_import() and sim.silver == quote and market.funds[1] == cash - quote, "Balanced hero payment")
	check(not sim.sell_import() and market.stock[1][ITEM] == 1 and market.import_price() == 300, "Sale reduces shortage")
	check(sim.restore_state(sim.save_state()) and sim.market.import_price() == 300, "Shortage saved")
	market = sim.market
	check(market.receive_freight(7) == 7 and market.import_price() < 200 and not market.accepts_freight(), "Surplus is cheaper")
	sim.silver = 500
	check(sim.market_buy(1, &"medicine_0") and sim.sell_import() and sim.silver < 500, "No local resale profit")
	var corrupt := sim.save_state()
	corrupt.market.shortages[1] = NAN
	check(not sim.restore_state(corrupt), "Reject invalid scarcity")

func check_shoppers() -> void:
	var city := 1
	var society := sim.society
	var patient := society.new_traveler(society.office_holder(city, &"alchemist").point + Sim.Society.SHOP_COUNTER_OFFSET)
	patient.home_city = city
	patient.task = &"idle"
	patient.silver = 200
	patient.mortal_health = 20.0
	society.add_person(patient)
	sim.market.stock[city][ITEM] = 1
	society.seek_remedies(null)
	check(patient.task == &"buy_remedy", "Wounded resident seeks supply")
	society.buy_remedy(patient)
	check(patient.health() == 70 and patient.silver == 0 and patient.medicines[0] == 0 and sim.market.stock[city][ITEM] == 0, "Paid treatment consumes one pill")

func check_security() -> void:
	var society := sim.society
	var courier := society.new_traveler(sim.town.portals[0])
	society.add_person(courier)
	courier.home_city = 0
	courier.task = &"idle"
	courier.silver = 99
	courier.personality = "Осторожный"
	sim.market.advance_supply(3)
	var id := society.all_people.find(courier)
	sim.news.depart(id, 1, society.now, 0.0, society.local_quote())
	sim.news.arrive(id, 0, 0.0)
	check(society.wants_escort(courier), "A long interruption reported by a traveler warrants protection")
	check(not society.accepts_trade_risk(courier, society.trade_margin(courier)), "No trade with insufficient capital")
	courier.silver = 700
	check(society.accepts_trade_risk(courier, society.trade_margin(courier)), "Profitable after tolls and wages")
	courier.task = &"merchant"
	var worker := society.new_traveler(courier.point + Vector2.UP)
	worker.home_city = 0
	worker.task = &"idle"
	worker.silver = 30
	worker.begin_cultivation(0)
	society.add_person(worker)
	check(society.hire_escort(courier), "Recruit free resident")
	var guard := society.escorts.get(courier) as Resident
	if guard == null:
		return
	check(courier.silver == 640 and guard.last_income_at == society.now and not society.hire_escort(courier), "Single private hire")
	if guard == worker:
		check(guard.silver == 90, "Wage credited to guard")
	courier.point = Sim.Town.SECT_PATH[0]
	guard.point = courier.point + Vector2.UP
	var party := []
	for i in 3:
		var bandit := society.new_traveler(courier.point + Vector2(1.0, i - 1))
		party.append(bandit)
	check(society.ambush_against(party, courier).is_empty(), "Escort deters small gang")
	society.damage_person(guard, 1000000)
	check(not society.escorts.has(courier), "Dead guard released")
	check(society.ambush_against(party, courier).size() == 3, "Unguarded carrier at risk again")

func check_recovery() -> void:
	# Isolate recruitment from the variable proceeds of gathering. Without a
	# solvent volunteer the surviving merchant can switch routes on their own.
	# Keep the fixture independent of roadside techniques and of the time
	# needed to restock the first batch after the original carrier dies.
	sim.society.manual_sites.books.fill(-1)
	sim.market.stock[0][ITEM] = 8
	var investor := sim.society.new_traveler(sim.town.buildings[Sim.Town.TAVERN].foot + Vector2.DOWN * 3)
	investor.home_city = 0
	investor.managed = false
	investor.task = &"idle"
	investor.silver = 750
	sim.society.add_person(investor)
	var first: Resident
	for person in sim.residents:
		if person.task == &"merchant" and person.market_city == 1:
			first = person
			break
	for i in 200:
		sim.advance(1.0)
	check(first.medicines[0] > 0 and sim.town.city_at(first.point) == -1, "First shipment underway")
	sim.society.damage_person(first, 1000)
	# Supply a real delivered quote before the periodic fallback merchant arrives.
	# Without this the third-day replacement can fill the job before the volunteer.
	sim.market.advance_supply(3.0)
	var witness := sim.society.new_traveler(sim.town.portals[1] + Vector2(8,2))
	witness.home_city = 1
	witness.task = &"visit_white"
	witness.silver = 2 * sim.society.portals.fare(1,0) + 100
	sim.society.add_person(witness)
	sim.society.route_between_cities(witness,sim.town.portals[0],0)
	for step in 60:
		sim.society.move_person(witness,0.25)
		if sim.town.city_at(witness.point) == 0:
			break
	check(sim.town.city_at(witness.point) == 0 and not sim.news.latest(0,1).is_empty(),"Visitor carries prices to White Crane")
	var original_names := {}
	for p in sim.residents:
		original_names[p.person_name] = true
	var heard := false
	var departed := false
	var replacement: Resident
	var delivered := false
	var name := ""
	for i in ceili(sim.town.freight_distances[1] / (5 * Resident.SPEED)) + 600:
		sim.advance(5.0 if departed else 1.0)
		if not heard:
			for p in sim.residents:
				if p.task == &"trade_tip" and p.market_city == 1:
					heard = true
					name = p.person_name
					check(not sim.society.trade_rumor(0).is_empty() and original_names.has(name), "Existing resident acts on a delivered quote")
					var packet := sim.news.latest(0, 1)
					check(not packet.is_empty(), "A traveler must bring the quote before recruitment")
					if not packet.is_empty():
						var carrier := sim.society.all_people[packet.carrier]
						var ticket := "%s · портал · %s → %s" % [carrier.person_name, Sim.Town.DESTINATIONS[1], Sim.Town.DESTINATIONS[0]]
						var walked: bool = packet.at < sim.elapsed - Sim.SECONDS_PER_DAY
						check(walked or sim.world_events.any(func(event): return event.contains(ticket)), "Fresh quotes must arrive by paid portal")
					break
		for client in sim.society.escorts:
			if departed:
				break
			if client.market_city == 1 and sim.town.city_at(client.point) == -1 and client.medicines[0] > 0:
				departed = true
				var guard := sim.society.escorts[client]
				var id := sim.society.all_people.find(client)
				var client_name := client.person_name
				check(original_names.has(client_name) and guard != client and not guard.paid_guard, "Hired a private escort")
				print("Volunteer ", name, " / escorted carrier ", client_name, " to ", Sim.Town.DESTINATIONS[client.market_city])
				check(client.point.distance_to(guard.point) < 6.0, "Escort walks with merchant")
				var wallet := guard.silver
				check(sim.restore_state(sim.save_state()), "Save escorted freight")
				var restored := sim.society.all_people[id]
				replacement = restored
				var hired: Resident = sim.society.escorts.get(restored)
				check(hired != null and hired.silver == wallet and restored.person_name == client_name and hired.person_name == guard.person_name, "No duplicate wages")
				break
		# The distant shop can legitimately go broke during the thirty-day trip.
		# Check the unpaid cargo first, then simulate new cash at this shop only.
		if replacement != null and replacement.alive and replacement.activity == "Ждёт оплаты за груз" and sim.market.stock[1][ITEM] == 0:
			check(replacement.medicines[0] > 0 and not sim.market.accepts_freight(1),"No unpaid transfer")
			print("Replacement waiting with ",replacement.medicines[0]," pills, shop has ",sim.market.funds[1]," needs ",sim.market.freight_bid(0,1))
			var payment := 0
			for unit in replacement.medicines[0]:
				payment += sim.market.freight_bid(unit,1)
			sim.market.funds[1] = payment
			var before := replacement.silver
			# Inspect payment at handoff, before the merchant buys return cargo.
			var receipts := []
			var record := func(city: int, count: int) -> void:
				receipts.append([city,count,replacement.silver-before,sim.market.funds[1]])
			var expected := [1,replacement.medicines[0],payment,0]
			sim.society.freight_delivered.connect(record)
			sim.society.trade_at_shop(replacement)
			sim.society.freight_delivered.disconnect(record)
			print("Handoff ",receipts," expected ",expected," after return purchases ",replacement.silver-before)
			check(receipts == [expected],"Restocked cash pays for the waiting shipment once")
		if sim.market.stock[1][ITEM] > 0:
			delivered = true
			break
	check(heard and departed and delivered, "Replacement completed a real delivery")
	# The two carriers compete for stock. A partial batch may only lower the price.
	var units: int = sim.market.stock[1][ITEM]
	var expected := 200 + maxi(0, 3 - units) * Market.PRICE_STEP
	print("Replacement delivered ", units, " units at Black Crane. New price ", sim.market.import_price())
	check(sim.market.import_price() == expected and sim.society.trade_rumor(1).is_empty() == (expected == 200), "Local shortage reflects the actual shipment")
	var report := sim.news.latest(0,1)
	check(not report.is_empty() and report.at < sim.elapsed and report.quote.price > expected, "The delivery does not update a remote quote instantly")
	var fresh := sim.news.fresh(report,sim.elapsed - sim.news.RUMOR_DAYS * sim.society.DAY)
	check(sim.society.trade_rumor(0).is_empty() == (not fresh or report.quote.bids.is_empty()), "An old quote expires even when the shipment is still on the road")
	# Count the same independent positions as replace_merchants. A guild's
	# hired caravan occupies a separate post.
	var traders := sim.society.living.filter(func(p: Resident):
		return p.task in [&"merchant",&"trade_tip"] and p.home_city <= 0 and sim.society.guilds.trip_for(sim.society,p).is_empty())
	var expected_carriers := sim.town.city_areas.size()-1
	print("Active carriers ",traders.size()," / ",expected_carriers)
	check(traders.size() == expected_carriers and traders.any(func(p: Resident): return p.person_name == name), "Volunteer restores the carrier roster for all inland routes")
