extends "res://tests/check_hundred_days.gd"

const T = Sim.Transport
const Main = preload("res://main.tscn")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	var s := sim.society
	var keeper := s.portals.on_duty(0,0)
	var a := sim.town.portals[0]
	var b := sim.town.portals[2]
	var cost := T.ticket_price(s.portals,0,2)
	var cash := s.treasuries[0]
	sim.hero_point = a
	sim.silver = 1000
	check(not sim.toggle_travel(T.Mode.FLIGHT) and not sim.toggle_travel(T.Mode.HORSE),"No free ride")
	check(sim.transport_purchase(keeper) and not sim.transport_purchase(keeper),"One horse")
	check(sim.toggle_travel(T.Mode.HORSE) and sim.silver == 700 and s.treasuries[0] == cash + 300,"Ride and revenue")
	check(sim.restore_state(sim.save_state()) and sim.society.transport.mode == T.Mode.HORSE,"Save in saddle")
	s = sim.society
	keeper = s.portals.on_duty(0,0)
	check(sim.transport_purchase(keeper,2) and not sim.transport_purchase(keeper,2),"Book once")
	var reserved := sim.save_state()
	check(sim.restore_state(reserved),"Load while waiting")
	s = sim.society
	var p := s.new_traveler(a)
	p.home_city = 2
	p.task = &"visit_home"
	p.silver = cost + 60
	s.add_person(p)
	s.route_between_cities(p,b,2)
	s.move_person(p,0.2)
	check(p.silver == 60 and s.transport.tickets.size() == 2 and s.transport.groups.size() == 1,"Shared paid caravan")
	check(s.treasuries[0] == cash + 300 + 2*cost,"Exact receipt")
	var start := T.departure(sim.elapsed)
	sim.advance(start - sim.elapsed - 1.0)
	check(p.point == a and sim.hero_point == a,"No early departure")
	for i in 12:
		sim.advance(5.0)
	check(sim.hero_point == p.point and sim.hero_point.distance_to(a) > 200.0 and sim.news.latest(2,0).is_empty(),"Physical convoy, no early news")
	var midway: Dictionary = bytes_to_var(var_to_bytes(sim.save_state()))
	check(sim.restore_state(midway),"Midway reload")
	s = sim.society
	p = s.all_people.back()
	check(p.travel_mode == T.Mode.WAGON and s.transport.receipts == 2*cost,"Manifest restored")
	for i in 600:
		sim.advance(5.0)
		if s.transport.mode != T.Mode.WAGON:
			break
	check(sim.hero_point == b and s.town.city_at(p.point) == 2 and not s.transport.tickets.has(p) and not s.transport.tickets.has(T.HERO),"Shared arrival")
	check(sim.silver == 700-cost and not sim.news.latest(2,0).is_empty(),"No duplicate fares and real news")
	check(sim.restore_state(midway),"Restore before cancellation")
	sim.dismount()
	var stop := sim.hero_point
	sim.advance(2.0)
	check(sim.hero_point == stop and sim.society.transport.tickets.size() == 1,"Passenger leaves separately")
	check(sim.restore_state(initial),"Reset")
	s = sim.society
	var traveler := s.new_traveler(a)
	traveler.task = &"visit_home"
	traveler.home_city = 2
	traveler.silver = 500
	s.add_person(traveler)
	s.route_between_cities(traveler,b,2)
	s.move_person(traveler,0.2)
	check(traveler.horse and traveler.silver == 200,"NPC bought a horse")
	traveler.point = Sim.Town.Network.SOUTH
	s.set_route(traveler,PackedVector2Array([Sim.Town.Network.WEST]))
	var before := traveler.point
	s.move_person(traveler,1.0)
	check(absf(traveler.point.distance_to(before)-T.HORSE_SPEED) < 0.1,"NPC rides")
	traveler.begin_cultivation(0)
	var c := traveler.cultivation
	c.gear.owned[0] = 1
	check(c.gear.equip(c,0),"Equip flight artifact")
	c.qi = c.max_qi()
	var qi := c.qi
	before = traveler.point
	s.move_person(traveler,1.0)
	check(traveler.travel_mode == T.Mode.FLIGHT and absf(qi-c.qi-before.distance_to(traveler.point)*T.QI_PER_METRE) < 0.01,"NPC spends qi on distance")
	check(sim.restore_state(initial),"Reset for boarding")
	check_mounted_escort()
	capacity_and_interruptions()
	await hero_controls()
	if not failed:
		print("PASS: mounts, flight, passenger fares, NPC seats, movement, news, cancellation, save and load")
	quit(1 if failed else 0)

func check_mounted_escort() -> void:
	var s := sim.society
	var client := s.new_traveler(Sim.Town.Network.SOUTH)
	var guard := s.new_traveler(client.point + Vector2.DOWN*2)
	client.task = &"merchant"
	client.horse = true
	guard.task = &"escort"
	s.add_person(client)
	s.add_person(guard)
	s.escorts[client] = guard
	s.set_route(client,PackedVector2Array([Sim.Town.Network.WEST]))
	var start := client.point
	for i in 5:
		s.follow_carrier(guard)
		s.move_person(guard,5.0)
		s.move_person(client,5.0)
		check(guard.point.distance_to(client.point) <= 4.0,"Mounted escort stays within interception range")
	check(client.point.distance_to(start) > 148.0 and guard.travel_mode == T.Mode.HORSE,"Both travel at riding speed")

func capacity_and_interruptions() -> void:
	var s := sim.society
	var t := s.transport
	var cost := T.ticket_price(s.portals,0,2)
	var population := []
	for i in T.SEATS + 1:
		var visitor := s.new_traveler(sim.town.portals[0])
		visitor.home_city = 2
		visitor.task = &"visit_home"
		visitor.silver = cost+50
		s.add_person(visitor)
		s.route_between_cities(visitor,sim.town.portals[2],2)
		population.append(visitor)
		s.move_person(visitor,0.2)
	check(t.tickets.size() == T.SEATS and t.available(0,2,s.now) == 0,"Seat limit")
	check(population.back().silver == cost+50 and t.receipts == T.SEATS * cost,"No charge on full wagon")
	sim.hero_point = sim.town.portals[0]
	sim.silver = 1000
	check(not sim.transport_purchase(s.portals.on_duty(0,0),2) and sim.silver == 1000,"Hero waits for space")
	var invalid := sim.save_state()
	invalid.region.society.transport.manifest[T.HERO] = Vector3i(0,2,T.departure(s.now))
	invalid.region.society.transport.mode = T.Mode.WAGON
	invalid.region.society.transport.sold += 1
	check(not sim.restore_state(invalid),"Reject overbooked save")
	sim.advance(T.departure(s.now) - s.now + 15.0)
	var passenger: Sim.TownResident = population[0]
	var point := passenger.point
	s.damage_person(passenger,1)
	check(passenger.point == point and not t.tickets.has(passenger) and t.tickets.size() == T.SEATS-1,"Only injured passenger steps off")
	check(not passenger.path.is_empty() and passenger.path[-1] == sim.town.portals[2],"Continue to original destination")

func hero_controls() -> void:
	var view = Main.instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	view.set_physics_process(false)
	var detail = view.terrain_view
	detail.set_physics_process(false)
	var model: Sim = view.simulation
	detail.apply_teleport(model.town.portals[0])
	model.silver = 300
	detail.interact_world()
	detail.conversation.handle_key(KEY_1+model.town.portals.size()-1)
	detail.conversation.handle_key(KEY_1)
	check(model.society.transport.horse and model.silver == 0,"Stable dialogue")
	model.silver = 200
	detail.interact_world()
	detail.conversation.handle_key(KEY_1+model.town.portals.size()-1)
	detail.conversation.handle_key(KEY_2)
	check(model.society.transport.mode == T.Mode.WAGON and model.silver == 106,"Buy one ticket through the dialogue")
	detail.position_hero()
	await process_frame
	detail.advance_hero(Vector2.RIGHT,0.1)
	check(model.society.transport.mode == T.Mode.FOOT and model.silver == 106,"Walk away without refund")
	detail.apply_teleport(Sim.Town.Network.SOUTH)
	check(model.toggle_travel(T.Mode.HORSE),"Mount")
	detail.position_hero()
	await process_frame
	check(detail.hero.has_node("TravelMount"),"Visible mount")
	detail.advance_hero(Vector2.RIGHT,1.0)
	check(absf(model.hero_point.distance_to(Sim.Town.Network.SOUTH)-6.0)<0.2,"Hero rides")
	model.hero = Sim.Cultivation.new(1)
	model.hero.gear.owned[0] = 1
	model.hero.gear.equip(model.hero,0)
	model.hero.qi = 100
	check(model.toggle_travel(T.Mode.FLIGHT),"Take off")
	detail.position_hero()
	await process_frame
	var from := model.hero_point
	detail.advance_hero(Vector2.RIGHT,1.0)
	check(absf(model.hero_point.distance_to(from)-12.0)<0.2 and absf(model.hero.qi-98.8)<0.05,"Hero flight cost")
	model.hero.qi = 1.0
	detail.advance_hero(Vector2.RIGHT,1.0)
	check(model.society.transport.mode == T.Mode.FOOT and model.hero.qi >= 0,"Land with empty qi")
	view.queue_free()
	await process_frame
