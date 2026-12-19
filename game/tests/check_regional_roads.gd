extends "res://tests/check_hundred_days.gd"

const Town = Sim.Town

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var town := sim.town
	var snapshot := sim.save_state()
	snapshot.region.erase("layout")
	check(not sim.restore_state(snapshot),"Old settlement locations need a new game")
	var destinations := town.portals.duplicate()
	for side in Town.Roster.sect_ids:
		destinations.append(Town.Roster.court(side))
	destinations.append(Town.VILLAGE)
	for point in destinations:
		check(sim.is_regional_land(point) and town.has_landscape(point),"Region boundary at " + str(point))
	for line in Town.network.lines:
		for i in range(1,line.size()):
			var a := line[i-1]
			var b := line[i]
			check(not town.route_crossed(a,b),"Blocked link %s to %s" % [a,b])
			for j in ceili(a.distance_to(b)):
				var p := a.move_toward(b,j)
				if not town.has_landscape(p) or not sim.is_regional_land(p) or not town.is_street(p) or town.wall_at(p,0.3) or town.blocks(p,0.3) or Town.SECT_HALL.has_point(p):
					check(false,"Road gap at " + str(p))
					break
	var walker := s.new_traveler(town.portals[0])
	walker.task = &"idle"
	walker.silver = 0
	s.add_person(walker)
	var journeys := 0
	for origin in destinations.size():
		for destination in destinations.size():
			if origin == destination:
				continue
			var start := destinations[origin]
			var finish := destinations[destination]
			walker.point = start
			# One traveller at a time, without interference from combat or crowds.
			s.body_cells.clear()
			s.index_body(walker)
			var city := town.city_at(finish)
			if city >= 0 and town.city_at(start) >= 0:
				s.route_between_cities(walker,finish,city)
			else:
				s.route_to(walker,finish,city)
			var route := walker.path.duplicate()
			check(route.size() >= 3 and route[-1] == finish,"Incomplete path %d -> %d" % [origin,destination])
			for step in 7000:
				if walker.path.is_empty():
					break
				s.now += STEP
				s.move_person(walker,STEP)
			if walker.point.distance_to(finish) > 0.1:
				check(false,"Stopped %d -> %d at %s step %d" % [origin,destination,walker.point,walker.path_index])
			else:
				journeys += 1
			if Town.Roster.city(origin) and Town.Roster.city(destination):
				var packet := s.news.latest(destination,origin)
				check(not packet.is_empty() and packet.delivered - packet.at > s.DAY * s.WorldNews.RUMOR_DAYS,"Physical long-distance delivery")
				check(s.WorldNews.fresh(packet,s.now-3*s.DAY) and not s.WorldNews.fresh(packet,s.now+s.DAY),"Expires after receipt")
	if not failed:
		print("PASS: ",journeys," journeys on foot between cities, sects and village, physical rumor delivery")
	quit(1 if failed else 0)
