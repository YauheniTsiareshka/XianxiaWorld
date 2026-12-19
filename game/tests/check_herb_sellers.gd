extends "res://tests/check_hundred_days.gd"

func run() -> void:
	var map: Dictionary = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(map)
	check_sales()
	sim = Sim.new()
	sim.load_map(map)
	check_disciple()
	sim = Sim.new()
	sim.load_map(map)
	check_waiters()
	if not failed:
		print("PASS: cultivator sales, cash limits, sect return and busy shop entrances")
	quit(1 if failed else 0)

func cultivator(point: Vector2):
	var person := sim.society.new_traveler(point)
	person.home_city = 1
	person.task = &"idle"
	person.begin_cultivation(0)
	sim.society.add_person(person)
	return person

func check_sales() -> void:
	var soc := sim.society
	var shop := sim.market
	var counter := soc.office_holder(1, &"alchemist").point + soc.SHOP_COUNTER_OFFSET
	var person = cultivator(counter + Vector2(9, 3))
	var other = cultivator(counter + Vector2(12, 4))
	var reserved = cultivator(counter + Vector2(-4, 1))
	reserved.contract_city = 1
	reserved.herbs[3] = 1
	other.herbs[3] = 1
	person.herbs[3] = 2
	person.spirit_herbs[1] = 3
	var initial: int = person.silver
	shop.funds[1] = 3000
	soc.seek_herb_sellers(null)
	check(person.task == &"sell_herbs" and not person.path.is_empty(), "Walk to the local alchemist without a job")
	check(other.task != &"sell_herbs" and reserved.task != &"sell_herbs", "One seller per shop and no contract diversion")
	check(person.silver == initial and person.herbs[3] == 2, "No remote sale")
	if person.task != &"sell_herbs":
		return
	var name: String = person.person_name
	check(sim.restore_state(sim.save_state()), "Load a sale in progress")
	soc = sim.society
	shop = sim.market
	for p in soc.living:
		if p.person_name == name:
			person = p
	# Other jobs can reserve the shop's initial cash during the first tick.
	shop.funds[1] = 3000
	shop.herb_stock[1][3] = 4
	var price: int = shop.herb_quote(1, 3, 2).total + shop.herb_quote(1, 5, 1).total
	check(price > 0, "Make an affordable offer")
	shop.funds[1] = price
	var before: int = shop.spirit_stock[1][1]
	for i in 100:
		soc.move_person(person, 0.2)
		soc.decide(person, 0, 8.0)
		if person.task != &"sell_herbs":
			break
	check(person.point.distance_to(counter) <= soc.SHOP_COUNTER_REACH, "Trade at the counter")
	check(person.silver == initial + price and shop.funds[1] == 0, "Pay current bids up to the shop budget")
	check(person.herbs[3] == 0 and person.spirit_herbs[1] == 2 and shop.herb_stock[1][3] == 6 and shop.spirit_stock[1][1] == before + 1, "Transfer only paid goods")

func check_disciple() -> void:
	var soc := sim.society
	var pupil = soc.sect.find_member(&"disciple", soc.Sect.FIRE)
	pupil.merits.cancel()
	pupil.meditating = false
	pupil.spirit_herbs[0] = 1
	sim.market.funds[0] = 1000
	var initial: int = pupil.silver
	var bid: int = sim.market.herb_quote(0, 4, 1).total
	soc.seek_herb_sellers(null)
	check(pupil.task == &"sell_herbs", "Free disciple brings mountain herbs to White Crane")
	if pupil.task != &"sell_herbs":
		return
	walk_round_trip(pupil, 0)
	check(pupil.spirit_herbs[0] == 0 and pupil.silver == initial + bid, "Disciple received silver")
	check(pupil.task == &"sect" and pupil.point.distance_to(sim.town.SECT_COURT) < 8, "Return to sect")
	pupil.spirit_herbs[1] = 1
	soc.seek_herb_sellers(null)
	check(pupil.task == &"sect", "Avoid repeated trips from the sect on the same day")
	soc.now += soc.DAY
	soc.seek_herb_sellers(null)
	check(pupil.task == &"sell_herbs", "Try again tomorrow")
	sim.market.funds[0] = 0
	walk_round_trip(pupil, 1)
	check(pupil.task == &"sect" and pupil.spirit_herbs[1] == 1 and pupil.silver == initial + bid, "Come home with unsold harvest when funds run out")

func walk_round_trip(pupil, day: int) -> void:
	var soc := sim.society
	# Keep short steps at the gates and counter. The road to the relocated
	# sect now spans kilometres, so allow longer steps in the countryside.
	for i in 16000:
		soc.index_gate_traffic()
		var local: bool = pupil.point.distance_to(sim.town.portals[0]) < 520 or pupil.point.distance_to(sim.town.SECT_COURT) < 40
		soc.move_person(pupil, 0.25 if local else 20.0)
		soc.decide(pupil, day, 8.0)
		if pupil.task == &"sect":
			return

func check_waiters() -> void:
	var soc := sim.society
	for i in sim.town.CULTIVATION_SEATS:
		cultivator(sim.town.cultivation_seat(1, i))
	var counter := soc.office_holder(1, &"alchemist").point + soc.SHOP_COUNTER_OFFSET
	var person = cultivator(counter + Vector2(1.0, 0.4))
	var second = cultivator(counter + Vector2(-1.0, 0.4))
	soc.index_gate_traffic()
	for p in [person, second]:
		soc.cultivate_in_town(p, 1)
		check(not p.path.is_empty(), "Full statue should not strand a waiter in the shop entrance")
	for i in 60:
		for p in [person, second]:
			soc.move_person(p, 0.2)
	for p in [person, second]:
		check(p.point.distance_to(counter) > 4.0, "Counter stays clear")
