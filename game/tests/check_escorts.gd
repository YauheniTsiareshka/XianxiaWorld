extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Resident = Sim.TownResident
const ITEM := Sim.Market.Item.MEDICINE_FIRST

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
	var s := sim.society
	var clients: Array[Resident] = []
	var counter := s.office_holder(0, &"alchemist").point + Sim.Society.SHOP_COUNTER_OFFSET
	for p in sim.residents:
		if p.task == &"merchant":
			clients.append(p)
			p.point = counter
			p.path.clear()
			p.path_index = 0
			p.merchant_destination = 0

	var old_save := {}
	for i in 2:
		var worker := s.new_traveler(sim.town.portals[0] + Vector2.UP * i)
		worker.home_city = 0
		worker.task = &"idle"
		s.add_person(worker)
		var city := i + 1
		sim.market.shortages[city] = Sim.Market.MAX_EMPTY_DAYS
		sim.market.funds[city] = 20000
		var witness := s.new_traveler(sim.town.portals[city])
		s.add_person(witness)
		var id := s.all_people.find(witness)
		sim.news.depart(id, city, sim.elapsed, 0.0, s.local_quote(city))
		sim.news.arrive(id, 0, 0.0)
		var client := clients[i]
		# Each of the two contracts covers a fresh four-pill consignment.
		sim.market.stock[0][ITEM] = Sim.Market.LOCAL_RESERVE + 4
		client.horse = true
		var wallet := client.silver
		var plan := s.choose_trip(client)
		check(plan.get("city") == city and plan.get("fee") == Sim.Society.ESCORT_FEE, "Independent destination and projected wage")
		s.trade_at_shop(client)
		check(client.merchant_destination == city and client.medicines[0] == 4, "Leaves with cargo")
		check(s.escorts.has(client) and wallet - client.silver == 400 + Sim.Society.ESCORT_FEE, "Each carrier pays once")
		check(not s.hire_escort(client), "Cannot hire again")
		if i == 0:
			old_save = sim.save_state()
	if s.escorts.size() != 2:
		printerr("FAIL: expected two active contracts")
		quit(1)
		return
	var a := s.all_people.find(clients[0])
	var b := s.all_people.find(clients[1])
	var first := s.escorts[clients[0]]
	var second := s.escorts[clients[1]]
	check(first != second, "Separate workers")
	var saved := sim.save_state()
	var invalid := saved.duplicate(true)
	var pairs: Array = invalid.region.society.escort_pairs
	pairs[1] = Vector2i(pairs[1].x, pairs[0].y)
	check(not sim.restore_state(invalid), "Reject a double-booked guard")
	check(sim.restore_state(saved), "Load both contracts")
	s = sim.society
	var one := s.all_people[a]
	var two := s.all_people[b]
	check(s.escorts[one].silver == first.silver and s.escorts[two].silver == second.silver, "No repeated wage")
	# Exercise the successful delivery branch without rolling for random animal
	# encounters. Reloading the snapshot restores combat for the loss cases.
	sim.wildlife.set_combat(Callable(),sim.wildlife_target_position,sim.wildlife_hit_target,sim.wildlife_hit_city)
	var together := false
	var delivered := [false, false]
	for second_elapsed in 5000:
		sim.advance(1.0)
		if s.escorts.has(one) and s.escorts.has(two) and sim.town.city_at(one.point) == -1 and sim.town.city_at(two.point) == -1:
			if one.point.distance_to(two.point) > 40 and one.point.distance_to(s.escorts[one].point) < 6 and two.point.distance_to(s.escorts[two].point) < 6:
				together = true
		for i in 2:
			var client := one if i == 0 else two
			if not delivered[i] and client.medicines[0] == 0 and client.merchant_destination == 0 and sim.town.city_at(client.point) == i + 1:
				check(s.escorts.has(client), "Still accompanied at delivery")
				delivered[i] = true
				print(client.person_name, " unloaded at city ", i + 1, " in ", second_elapsed + 1, " s")
		if delivered.all(func(done): return done):
			break
	var unloaded := not delivered.has(false)
	check(together and unloaded, "Two pairs travel independently and deliver")
	if not unloaded:
		for client in [one, two]:
			print(client.person_name, " ", client.point, " ", client.activity, " guard ", s.escorts[client].point if s.escorts.has(client) else Vector2.INF)
	check(sim.restore_state(saved), "Reload for guard death")
	s = sim.society
	one = s.all_people[a]
	two = s.all_people[b]
	var defender := s.escorts[one]
	defender.point = one.point + Vector2.UP
	check(s.intercept_beast(one,one.point,8.0) == defender,"The correct escort intercepts a beast")
	sim.wildlife_hit_target(defender,1000000.0,one.point)
	check(not s.escorts.has(one) and s.escorts[two].person_name == second.person_name, "Guard loss is local")
	check(sim.restore_state(saved), "Reload for client death")
	s = sim.society
	one = s.all_people[a]
	two = s.all_people[b]
	var orphan := s.escorts[one]
	s.damage_person(one, 1000000.0)
	check(orphan.task != &"escort" and s.escorts.size() == 1 and s.escorts.has(two), "Death releases only own escort")
	two.merchant_destination = 0
	two.point = sim.town.portals[0]
	s.trade_at_shop(two)
	check(s.escorts.is_empty(), "Return releases the remaining guard")
	var data: Dictionary = old_save.region.society
	data.escort_client = data.escort_pairs[0].x
	data.escort = data.escort_pairs[0].y
	data.erase("escort_pairs")
	check(sim.restore_state(old_save) and sim.society.escorts.size() == 1 and sim.society.escorts[sim.society.all_people[a]].person_name == first.person_name, "Legacy one-guard save")
	if not failed:
		print("PASS: two protected trips, wages, losses, return and legacy migration.")
	quit(1 if failed else 0)
