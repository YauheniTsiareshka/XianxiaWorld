extends "res://tests/check_hundred_days.gd"

const I = Sim.Society.Specialties
const R = Sim.TownResident
const Talk = preload("res://town_conversation.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	player()
	check(sim.restore_state(initial),"Reset player")
	production()
	check(sim.restore_state(initial),"Reset workers")
	journey(1,2)
	check(sim.restore_state(initial),"Reset after southbound")
	journey(2,1)
	if not failed:
		print("PASS: specialties, dialogue, manufacturing, price memory, deliveries in both directions, save and demand")
	quit(1 if failed else 0)

func player() -> void:
	var s := sim.society
	var post := s.trading_post_keeper(1)
	var buyer := s.trading_post_keeper(2)
	check(post != null and buyer != null,"Both yards staffed")
	sim.silver = 100
	check(not sim.trade_specialty(post,1),"Local purchase only")
	sim.hero_point = post.point
	var talk := Talk.new()
	root.add_child(talk)
	talk.simulation = sim
	talk.resident = post
	talk.show_specialties()
	check(talk.line.text.contains(I.NAMES[0]) and talk.choices.size() >= 3,"Trade dialogue")
	talk.free()
	check(sim.trade_specialty(post,8) and not sim.trade_specialty(post,1),"Buy batch within capacity")
	check(sim.silver == 20 and s.businesses[1][1] == 440 and s.specialties.stock[1][0] == 0,"Supplier paid")
	var data := sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(data))) and sim.wares[0] == 8,"Hero cargo saved")
	s = sim.society
	buyer = s.trading_post_keeper(2)
	sim.hero_point = buyer.point
	s.businesses[2][1] = I.RESERVE+88
	check(sim.trade_specialty(buyer,-1) and not sim.trade_specialty(buyer,-1),"Demand capped by buyer cash")
	check(sim.silver == 108 and sim.wares[0] == 6 and s.businesses[2][1] == I.RESERVE,"No lost stock, preserve wages")
	data.region.society.specialties[1][0] = 100
	check(not sim.restore_state(data) and sim.silver == 108,"Invalid stock rejected atomically")

func production() -> void:
	var s := sim.society
	var worker := s.new_traveler(s.town.buildings[s.SHIFT_BUILDINGS[1][1]].foot)
	s.add_person(worker)
	worker.home_city = 1
	worker.task = &"trade_work"
	worker.shift_ends_at = 1.0
	s.work_business_shift(worker,1)
	check(s.specialties.stock[1][0] == 8,"No ore, no ingots")
	s.mines.stock[1][0] = 1
	worker.task = &"trade_work"
	worker.shift_ends_at = 1.0
	s.work_business_shift(worker,1)
	check(s.specialties.stock[1][0] == 12 and s.mines.stock[1][0] == 0,"Paid shift consumes ore")
	s.specialties.stock[1][1] = 1
	worker.task = &"craft"
	worker.shift_ends_at = s.now
	var wallet := worker.silver
	s.finish_craft_order(worker)
	check(worker.silver == wallet+s.CRAFT_WAGE+I.BONUS and s.specialties.stock[1][1] == 0,"Imported stone consumed and artisan paid")

func journey(a: int,b: int) -> void:
	var s := sim.society
	var p := s.new_traveler(s.town.portals[a])
	p.home_city = a
	p.task = &"idle"
	p.silver = 1200
	p.horse = true
	s.add_person(p)
	var id := s.all_people.find(p)
	var messenger := s.all_people.find(s.portals.on_duty(b,0))
	s.news.depart(messenger,b,s.now,0,s.local_quote(b))
	check(s.specialties.plan(s,p,a).is_empty(),"No information in transit")
	s.news.arrive(messenger,a,0,s.now)
	var offer := s.specialties.plan(s,p,a)
	check(offer.get("count",0) == 7 and offer.city == b,"Actual demand and purchasing power")
	s.businesses[b][1] = 0
	check(s.specialties.plan(s,p,a) == offer,"No instant repricing")
	s.businesses[b][1] = 360
	s.Caravans.recruit(s)
	check(p.industry_trip and p.task == &"merchant","Local merchant dispatched")
	var snapshot := false
	var back := false
	for i in 1800:
		s.move_person(p,5.0)
		if p.path.is_empty() and p.task == &"merchant":
			s.trade_at_shop(p)
		if not snapshot and p.freight_stop and s.town.city_at(p.point) == -1:
			snapshot = true
			check(sim.restore_state(sim.save_state()),"Reload on the road")
			s = sim.society
			p = s.all_people[id]
		if p.freight_stop and p.merchant_destination == a:
			back = true
		if p.task == &"idle":
			break
	print(a," > ",b," driver ",p.person_name," ",p.point," ",p.activity," silver ",p.silver," posts ",s.specialties.stock)
	check(snapshot and back and p.task == &"idle" and p.silver > 1200 and s.town.city_at(p.point) == a,"Profitable round trip")
	check(s.specialties.stock[b][I.product(a)] > 0 and s.specialties.stock[a][I.product(b)] > 0,"Both sides receive goods")
