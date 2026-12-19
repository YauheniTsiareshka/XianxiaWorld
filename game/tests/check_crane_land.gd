extends "res://tests/check_hundred_days.gd"

const Town = Sim.Town
const Roster = Town.Roster
const Freight = Sim.Society.Freight

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	check(Roster.CITY_COUNT == 6 and Roster.SECT_COUNT == 5,"Six cities and five sect sites")
	check(Town.HAMLETS.size() == 14 and s.village.farms.plots.size() == 84,"14 satellite villages")
	check(Town.RUIN_SITES.size() == 5 and s.mines.POINTS.size() == 10,"Ruins and mines")
	check(Sim.Mountains.DOORS.size() == 20 and Sim.Mountains.FALLS.size() == 10,"Caves and springs")
	for place in Town.RUIN_SITES:
		check(s.manual_sites.points.has(place) and sim.is_regional_land(place),"Book at "+Town.RUIN_SITES[place])
	for side in Roster.sect_ids:
		var active: bool = not Roster.SECTS[side-Roster.CITY_COUNT].get("vacant",false)
		check(s.economy.books[side].closed != active,"Council status "+Roster.keys[side])
	var growers := s.living.filter(func(p): return p.office == &"farmer")
	check(growers.size() == 28,"Two farmers per village")
	for p in growers:
		check(sim.is_regional_land(p.point),"Dry home")
		for point in p.route.slice(2):
			check(sim.is_regional_land(point) and s.village.farms.plots.has(point),"Farm plot")
		# Follow the grower through harvesting, the gates and counter, then home.
		s.body_cells.clear()
		s.index_body(p)
		var wallet: int = p.silver
		var sold := false
		var delivered := false
		for tick in 650:
			s.decide(p,0,9.0)
			if not sold and p.task == &"farm_return":
				sold = s.town.city_at(p.point) == p.market_city and p.silver > wallet and Freight.cargo(p) == 0
			if sold and p.task == &"farm" and p.point.distance_to(p.route[1]) < 1.1:
				delivered = true
				break
			s.move_person(p,STEP)
		check(delivered,"Delivery by %s %s at %s" % [p.person_name,p.task,p.point])
	check(sim.restore_state(sim.save_state()),"Regional save after deliveries")
	print("Population ",s.living.size())
	if not failed:
		print("PASS: settlements, farm plots, 28 deliveries, books and save")
	quit(1 if failed else 0)
