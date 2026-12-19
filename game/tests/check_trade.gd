extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Resident = Sim.TownResident
const Market = Sim.Market
const MEDICINE = Market.Item.MEDICINE_FIRST

var sim := Sim.new()
var failed := false
var carrier_id := -1

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func carrier() -> Resident:
	return sim.society.all_people[carrier_id]

func counter(city: int) -> Vector2:
	return sim.society.office_holder(city, &"alchemist").point + Sim.Society.SHOP_COUNTER_OFFSET

func local_cash(city: int) -> int:
	return sim.market.funds[city] + sim.society.treasuries[city] + carrier().silver

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	# The robbery below tests a mortal's surrender threshold and recovery.
	# A roadside manual can otherwise turn the carrier into a cultivator en route.
	sim.society.manual_sites.books.fill(-1)
	for person in sim.residents:
		if person.task == &"merchant":
			carrier_id = sim.society.all_people.find(person)
			break
	if carrier_id < 0:
		printerr("FAIL: missing carrier")
		quit(1)
		return
	var initial := sim.save_state()
	var stock := sim.market.stock[0][MEDICINE]
	check(carrier().medicines[0] == 0 and sim.market.stock[1][MEDICINE] == 0, "Start empty")
	for step in 90:
		if carrier().medicines[0] > 0:
			break
		sim.advance(0.5)
	var batch := carrier().medicines[0]
	check(batch == Market.FREIGHT_BATCH and sim.market.stock[0][MEDICINE] == stock - batch, "Physical purchase")
	check(sim.society.escorts.has(carrier()), "Unreported opening road needs protection")
	check(carrier().silver == 750 - 100 * batch - Sim.Society.ESCORT_FEE and sim.market.stock[1][MEDICINE] == 0, "No early delivery")
	var entered := false
	var road := {}

	# Exercise the caravan in isolation so the multi-week journey does not
	# change prices, wages or town stock during this accounting test.
	for step in ceili(sim.town.freight_distances[1] / (5 * Resident.SPEED)) + 250:
		var s := sim.society
		var guard := s.escorts[carrier()] as Resident
		s.follow_carrier(guard)
		s.move_person(guard,5.0)
		# Save after the guard catches up. One five-second walking step
		# exceeds the interception radius.
		if step >= 40 and road.is_empty() and guard.point.distance_to(carrier().point) <= 4.0 and sim.town.city_at(carrier().point) < 0:
			road = sim.save_state()
			check(sim.restore_state(road) and carrier().medicines[0] == batch, "Save with cargo")
			s = sim.society
		s.move_person(carrier(),5.0)
		if carrier().path.is_empty():
			s.trade_at_shop(carrier())
		if sim.market.stock[1][MEDICINE] > 0:
			break
		if carrier().merchant_duty_charged:
			entered = true
	check(not road.is_empty(),"Road checkpoint captured")
	check(entered, "Arrival at the gate precedes the sale")
	check(carrier().point.distance_to(counter(1)) <= Sim.Society.SHOP_COUNTER_REACH and sim.market.stock[1][MEDICINE] == batch, "Real trip to shop")
	check(carrier().medicines[0] == 0 and carrier().merchant_destination == 0, "Returned empty")
	check(carrier().silver == 750 + (Market.DELIVERY_PRICE - 100) * batch - Sim.Society.MERCHANT_ENTRY_DUTY - Sim.Society.ESCORT_FEE, "Merchant paid once")
	check(sim.restore_state(sim.save_state()) and sim.market.stock[1][MEDICINE] == batch, "Arrival survives save")
	sim.hero_point = counter(1)
	sim.silver = Market.IMPORT_PRICE - 1
	check(not sim.market_buy(1, &"medicine_0"), "Import uses destination price")
	sim.silver += 1
	check(sim.market_buy(1, &"medicine_0") and sim.silver == 0 and sim.medicines[0] == 1 and sim.market.stock[1][MEDICINE] == batch - 1, "Hero buys delivered medicine")
	check_purchase(initial)
	check_predator(road)
	check_robbery(road)
	check_loss(road)
	if not failed:
		print("PASS: physical deliveries, cash, tolls, injury, robbery, death, stock limits and saved freight.")
	quit(1 if failed else 0)

func check_purchase(initial: Dictionary) -> void:
	check(sim.restore_state(initial), "Initial save")
	var merchant := carrier()
	var society := sim.society
	merchant.point = counter(0)
	merchant.path.clear()
	var stock := sim.market.stock[0][MEDICINE]
	var cash := local_cash(0)
	society.damage_person(merchant, 8)
	society.trade_at_shop(merchant)
	check(merchant.medicines[0] == 0 and sim.market.stock[0][MEDICINE] == stock, "Injury before buying")
	society.move_person(merchant, Sim.Society.MERCHANT_REST)
	society.trade_at_shop(merchant)
	check(merchant.medicines[0] == 4 and local_cash(0) + Sim.Society.ESCORT_FEE == cash and society.shop_tax_total[0] == 60, "Tax, escort and purchase conserve cash")
	check(sim.market.stock[0][MEDICINE] == Market.LOCAL_RESERVE, "Local supply reserved")
	check(sim.market.buy_freight(500, 4) == 0, "Empty supply cannot create cargo")

func check_predator(road: Dictionary) -> void:
	check(sim.restore_state(road), "Reload for ambush")
	var merchant := carrier()
	var guard := sim.society.escorts[merchant]
	var fox: Sim.Wildlife.Beast
	for animal in sim.wildlife._beasts.values():
		if animal.kind == "fox" and animal.rank == 0:
			fox = animal
			break
	if fox == null:
		check(false, "Missing fox")
		return
	sim.move_teleporting_resident(guard, merchant.point + Vector2.DOWN)
	fox.point = merchant.point + Vector2.UP
	check(sim.find_wildlife_target(fox.point, 12.0, false) == guard, "Escort intercepts a new attack")
	fox.target = merchant
	var hp := fox.hp
	sim.society.follow_carrier(guard)
	check(fox.target == guard and fox.hp < hp, "Escort fights a pursuer")
	sim.move_teleporting_resident(guard, merchant.point + Vector2.DOWN * 8)
	check(sim.find_wildlife_target(fox.point, 12.0, false) == merchant, "A distant escort cannot protect the client")

func check_robbery(road: Dictionary) -> void:
	check(sim.restore_state(road), "Road save")
	var merchant := carrier()
	var society := sim.society
	var thief := society.new_traveler(merchant.point + Vector2.UP)
	society.add_person(thief)
	var band := {"name": "Проверка", "camp": thief.point, "members": [], "raid_city": -1, "last_raid": -600.0, "split_rule": 1}
	society.bands.append(band)
	society.add_bandit(thief, band)
	merchant.medicines[0] = 10
	society.resolve_bandit_hit(thief, merchant, band, 35, thief.point)
	society.resolve_bandit_hit(thief, merchant, band, 35, thief.point)
	check(merchant.alive and merchant.medicines[0] == 4 and thief.medicines[0] == 6, "Only one robbery per trip")
	var point := merchant.point
	society.move_person(merchant, 2.0)
	check(merchant.point == point and merchant.pause > 0, "A wounded courier rests")
	check(sim.restore_state(sim.save_state()) and carrier().merchant_robbed and carrier().pause > 0, "Rest and losses survive reload")
	merchant = carrier()
	society = sim.society
	society.move_person(merchant, merchant.pause)
	check(merchant.pause == 0.0, "Rest ended before unloading")
	merchant.point = counter(1)
	merchant.path.clear()
	merchant.path_index = 0
	sim.market.funds[1] = Market.DELIVERY_PRICE
	var cash := local_cash(1)
	society.trade_at_shop(merchant)
	check(merchant.medicines[0] == 3 and sim.market.stock[1][MEDICINE] == 1 and local_cash(1) == cash, "Store can only afford one")
	society.trade_at_shop(merchant)
	check(merchant.medicines[0] == 3 and sim.market.funds[1] == 0, "No free deliveries")
	sim.market.funds[1] += 1000
	society.trade_at_shop(merchant)
	check(merchant.medicines[0] == 0 and sim.market.stock[1][MEDICINE] == 4, "Only the four survivors delivered")
	sim.market.stock[1][MEDICINE] = Market.IMPORT_LIMIT
	check(sim.market.receive_freight(1) == 0, "Full store refuses overstock")

func check_loss(road: Dictionary) -> void:
	check(sim.restore_state(road), "Reload before death")
	var goods := carrier().medicines[0]
	var body := sim.society.damage_person(carrier(), 1000)
	check(body.medicines[0] == goods and carrier().medicines[0] == 0, "Cargo left on body")
	check(sim.restore_state(sim.save_state()), "Death saved")
	var before := sim.society.all_people.size()
	for day in [1,2]:
		sim.society.advance_day(day)
		check(not sim.residents.any(func(p: Resident) -> bool: return p.task == &"merchant" and p.market_city == 1), "No instant replacement")
	sim.society.advance_day(3)
	var carriers := sim.residents.filter(func(p): return p.task == &"merchant" and p.market_city == 1)
	check(carriers.size() == 1 and sim.society.all_people.find(carriers[0]) >= before, "New merchant for the uncovered city on the third day")
	check(sim.market.stock[1][MEDICINE] == 0, "No delivery after death")
