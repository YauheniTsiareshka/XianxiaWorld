extends "res://tests/check_hundred_days.gd"

const Town = Sim.Town
const Village = Sim.Society.Village
const Freight = Sim.Society.Freight
const Market = Sim.Market
const CITY := Town.VILLAGE_CITY

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	layout()
	shared_harvest()
	check(sim.restore_state(initial), "Restore fields before purchases")
	shop()
	check(sim.restore_state(initial), "Restore before watch patrol")
	watch_patrol()
	check(sim.restore_state(initial), "Restore before testing a visitor")
	guest()
	check(sim.restore_state(initial), "Restore before the carrier leaves")
	round_trip()
	if not failed:
		print("PASS: village, player, crops, treasury, visitor, delivery and save during a trip")
	quit(1 if failed else 0)

func layout() -> void:
	var s := sim.society
	check(s.living.filter(func(p): return p.office in Village.STAFF).size() == 15, "15 villagers")
	check(s.living.filter(func(p): return p.office == &"herb_grower").size() == 10, "10 growers")
	check(s.living.filter(func(p): return p.office == &"herb_watch").size() == 2, "2 guards")
	check(s.village.fields.size() == 20, "20 physical herb plants")
	for p in s.living:
		if p.office in Village.STAFF:
			check(p.home_city == -1 and sim.is_regional_land(p.point), "Independent, walkable village")
	var road := PackedVector2Array(Town.VILLAGE_ROAD)
	road.append(sim.town.road_gate(CITY))
	var length := 0.0
	for i in range(1, road.size()):
		var a := road[i - 1]
		var b := road[i]
		length += a.distance_to(b)
		check(not sim.town.water_crossed(a, b), "No river across the trail")
		for j in ceili(a.distance_to(b)):
			var point := a.move_toward(b, j)
			if not sim.is_regional_land(point) or not sim.town.has_landscape(point) or not sim.town.paved_at(point):
				check(false, "Trail gap at " + str(point))
				break
	check(length > 6000 and length < 7000 and absf(length - sim.town.village_km() * 1000) < 0.1, "Village distance")
	print("Road ", roundi(length), " m")

func shared_harvest() -> void:
	var s := sim.society
	var p := s.office_holder(-1, &"herb_grower")
	var field := p.route[1]
	var backup := p.route[2]
	var before := p.silver
	check(s.collect_herb(field, 1.0) == 1 and s.collect_herb(field, 1.0) == -1, "Hero takes one harvest")
	s.decide(p, 0, 9.0)
	check(p.path[-1] == backup, "Farmer switches rows")
	p.point = backup
	p.path.clear()
	s.decide(p, 0, 9.0)
	check(s.collect_herb(backup, 1.0) == -1 and p.herbs[1] == 1 and p.silver == before, "No double harvest or distant payment")
	p.point = p.route[0]
	p.path.clear()
	var cash := s.village.treasury
	s.decide(p, 0, 9.0)
	check(p.herbs[1] == 0 and s.village.stock[1] == 1 and p.silver == before + 5 and s.village.treasury == cash - 5, "Paid on physical delivery")
	check(s.village.fields[backup].ready_on == 4, "Four-day regrowth")
	s.village.treasury = 0
	p.herbs[1] = 1
	s.decide(p, 0, 9.0)
	check(p.herbs[1] == 1 and p.silver == before + 5 and s.village.stock[1] == 1, "Unpaid crop stays with worker")

func shop() -> void:
	var s := sim.society
	var v := s.village
	var seller := v.elder(s)
	v.stock[2] = 5
	var cash := v.treasury
	sim.silver = 40
	check(not sim.buy_village_herb(seller, 2, 1), "No remote sale")
	sim.hero_point = seller.point + Vector2.DOWN
	check(not sim.buy_village_herb(seller, 2, -1) and not sim.buy_village_herb(seller, 2, 6), "Invalid quantities")
	check(sim.buy_village_herb(seller, 2, 5), "Hero can buy from elder")
	check(sim.silver == 0 and v.treasury == cash + 40 and sim.herbs[2] == 5 and v.stock[2] == 0, "Conserved player purchase")
	var bad := sim.save_state()
	bad.region.society.village.stock[1] = -1
	check(not sim.restore_state(bad) and sim.society.village.treasury == cash + 40, "Invalid stock rejected")
	s.damage_person(seller, 9999999.0)
	v.new_day(s)
	check(v.elder(s) != null and v.elder(s) != seller, "Local succeeds elder")

func watch_patrol() -> void:
	var s := sim.society
	var guard := s.office_holder(-1, &"herb_watch")
	var invader := s.new_traveler(guard.point + Vector2.DOWN)
	invader.role = "Бандит"
	s.add_person(invader)
	s.npc_attack = Callable()
	var before := invader.health()
	s.decide(guard, 0, 8.0)
	check(invader.health() < before, "Watch protects the village")
	invader.point = Town.VILLAGE + Vector2.LEFT * 40
	s.index_gate_traffic()
	s.decide(guard, 0, 8.0)
	check(not guard.path.is_empty() and Town.VILLAGE_BOUNDS.has_point(guard.path[-1]), "Resume patrol after attacker leaves")

func guest() -> void:
	var s := sim.society
	var v := s.village
	var guest := s.new_traveler(s.town.portals[CITY])
	guest.home_city = CITY
	guest.market_city = CITY
	guest.silver = 800
	guest.task = &"idle"
	s.add_person(guest)
	s.market.funds[CITY] = 0
	v.invite_buyer(s)
	check(guest.task == &"idle", "No demand without cash")
	s.market.funds[CITY] = 1000
	v.invite_buyer(s)
	check(guest.task == &"village_buyer" and guest.path.has(Town.VILLAGE_ROAD[2]), "Price-driven trip to village")
	v.stock = PackedInt32Array([0, 4, 4])
	s.index_gate_traffic()
	for i in ceili(s.town.village_km() * 1000.0 / (5.0 * s.Resident.SPEED)) + 100:
		s.move_person(guest, 5.0)
		s.decide(guest, 0, 12.0)
		if guest.task == &"village_sale":
			break
	check(guest.silver == 728 and Freight.cargo(guest) == 8 and v.stock[1] + v.stock[2] == 0, "Actual pickup")
	s.market.funds[CITY] = 0
	for i in ceili(s.town.village_km() * 1000.0 / (5.0 * s.Resident.SPEED)) + 100:
		s.move_person(guest, 5.0)
		s.decide(guest, 0, 12.0)
		if guest.task == &"idle":
			break
	check(guest.task == &"idle" and s.town.city_at(guest.point) == CITY and guest.silver == 728 and Freight.cargo(guest) == 8, "Stale price leaves cargo unsold")

func round_trip() -> void:
	var s := sim.society
	var trader := s.office_holder(-1, &"herb_carrier")
	for i in 30:
		sim.advance(5.0)
	check(trader.task == &"village_market" and Freight.cargo(trader) == 8, "Stock came from working plots")
	var pos := trader.point
	var cash := s.village.treasury
	var snapshot: Dictionary = bytes_to_var(var_to_bytes(sim.save_state()))
	check(sim.restore_state(snapshot), "Reload during delivery")
	s = sim.society
	trader = s.office_holder(-1, &"herb_carrier")
	check(trader.point == pos and trader.silver == 248 and s.village.treasury == cash and Freight.cargo(trader) == 8, "No lost or duplicate load")
	var worker := s.office_holder(-1, &"herb_grower")
	worker.silver = 120
	# Only the carrier advances in this part of the test. Avoid a fixed crowd at the gate.
	s.body_cells.clear()
	s.index_body(trader)
	for i in ceili(s.town.village_km() * 1000.0 / (5.0 * s.Resident.SPEED)) + 100:
		s.move_person(trader, 5.0)
		s.decide(trader, 0, 12.0)
		if trader.task == &"village_home":
			break
	check(s.village.shipped == 8 and trader.scrolls[0] == 1 and Freight.cargo(trader) == 0, "Sale at alchemist, book bought on return")
	check(s.town.city_at(trader.point) == CITY, "Reached the city")
	for i in ceili(s.town.village_km() * 1000.0 / (5.0 * s.Resident.SPEED)) + 100:
		s.move_person(trader, 5.0)
		s.decide(trader, 0, 12.0)
		if trader.task == &"village":
			break
	check(trader.task == &"village" and worker.cultivation != null and worker.silver == 20 and trader.scrolls[0] == 0, "Returned with a real manual for a grower")
	s.advance_day(4)
	check(s.village.fields[worker.route[1]].ripe, "Harvest regrows after save")
	s.damage_person(trader, 9999999.0)
	s.village.new_day(s)
	var successor := s.office_holder(-1, &"herb_carrier")
	check(successor != null and successor != trader and Freight.cargo(successor) == 0, "Replacement doesn't inherit lost cargo")
	check(sim.restore_state(sim.save_state()), "Save after succession")
