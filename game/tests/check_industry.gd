extends "res://tests/check_hundred_days.gd"

const M = Sim.Mines
const I = Sim.Society.Specialties
const R = Sim.TownResident
const F = Sim.Society.Freight
const T = Sim.Town

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	extraction()
	check(sim.restore_state(initial),"Reset extraction")
	forging()
	check(sim.restore_state(initial),"Reset forging")
	junction()
	check(sim.restore_state(initial),"Reset road")
	caravan()
	if not failed:
		print("PASS: mining rights, crystal supply, imported forge stock, crowded junction and guarded multi-wagon trade")
	quit(1 if failed else 0)

func extraction() -> void:
	var s := sim.society
	var m := s.mines
	var site := M.VEIN
	check(m.owners[site] == 2,"Local owner")
	# Only the first city has spare cash, including in an expanded roster.
	s.treasuries.fill(0)
	s.treasuries[0] = 5000
	s.treasuries[2] = s.GUARD_WAGE*s.guard_count(2)*s.FURNACE_RESERVE_DAYS
	var keep := s.treasuries[2]
	var before := s.treasuries[0]+m.funds[2]
	m.auction(s,M.TERM+site)
	check(m.owners[site] == 0 and s.treasuries[0]<5000 and s.treasuries[0]+m.funds[2]==before and s.treasuries[2]==keep,"Licence, wages and transfer")
	var cost := s.treasuries[0]
	m.auction(s,M.TERM+site)
	check(s.treasuries[0]==cost,"No duplicate auction")
	s.factions.set_war(0,2,true)
	check(not m.accessible(s,2,site) and m.accessible(s,-1,site),"War closes enemy mine")
	s.factions.set_war(0,2,false)
	var worker := s.new_traveler(M.POINTS[site])
	worker.home_city = 2
	worker.task = &"mine_trip"
	s.add_person(worker)
	m.shift_day[2] = 1
	m.sites[2] = site
	m.work(s,worker,1)
	s.now += M.SECONDS*M.JOB_SIZE
	m.work(s,worker,1)
	check(worker.ore[M.ROUGH]==3 and m.remaining[site]==M.RESERVE-3 and s.treasuries[0]==cost+M.ROYALTY*3,"Physical extraction and royalty")
	worker.point = s.trading_post_keeper(2).point+Vector2.DOWN*3
	worker.path.clear()
	var wallet := worker.silver
	m.work(s,worker,1)
	check(worker.silver>wallet and m.stock[2][M.ROUGH]==3 and worker.ore[M.ROUGH]==0,"Miner paid on delivery")
	var balance := m.funds[2]
	var cash: int = s.businesses[2][1]
	s.specialties.produce(s,2)
	check(m.stock[2][M.ROUGH]==2 and s.specialties.stock[2][1]==8+I.LOT and m.funds[2]-balance==cash-s.businesses[2][1],"Processing consumes crystals and pays depot")
	s.businesses[2][1] = I.OPERATING_RESERVE
	s.specialties.produce(s,2)
	check(m.stock[2][M.ROUGH]==2 and s.businesses[2][1]==I.OPERATING_RESERVE,"No raw material purchase from operating reserve")
	var copy := M.new()
	check(copy.restore(m.save_state(),M.TERM+site) and copy.owners[site]==0,"Mine rights saved")
	var bad := m.save_state()
	bad.owners[site] = 999
	check(not M.new().restore(bad,M.TERM+site),"Reject unknown owner")

func forging() -> void:
	var s := sim.society
	for city in [1,2]:
		var master := s.office_holder(city,&"smith")
		master.cultivation.forging.skill = 100
		var foreign := 1-I.product(city)
		s.smithies.shelf[city][0] = 0
		s.specialties.stock[city][foreign] = 1
		var funds := s.mines.funds[city]
		var cash: int = s.businesses[city][1]
		s.smithies.restock(s,city,master)
		check(s.mines.funds[city]==funds and s.specialties.stock[city][foreign]==1,"No import without other material")
		s.mines.stock[city][0] = 1
		s.smithies.restock(s,city,master)
		check(s.smithies.shelf[city][0]==1 and s.mines.stock[city][0]==0 and s.specialties.stock[city][foreign]==0,"Import replaces one ore")
		check(s.businesses[city][1]==cash+I.IMPORT_COST and s.mines.funds[city]==funds-I.IMPORT_COST-s.Smithies.fee(city,0),"Payment for import and labour")

func junction() -> void:
	var s := sim.society
	var center := T.Network.CENTRE
	var watch := s.new_traveler(center)
	s.add_person(watch)
	var crowd: Array[R] = []
	for i in 12:
		var p := s.new_traveler(center+Vector2.from_angle(i*TAU/12)*5.0)
		p.task = &"visit_home"
		s.add_person(p)
		s.set_route(p,PackedVector2Array([center,Vector2(28650,73850) if i%2 else Vector2(26000,74900)]))
		crowd.append(p)
	for i in 15:
		for p in crowd:
			s.move_person(p,5.0)
	for p in crowd:
		check(p.point.distance_to(center)>24,"Traveller cleared junction")
	check(watch.point==center,"No displacement of patrol")
	var last := crowd[0]
	last.point = center+Vector2.RIGHT
	s.set_route(last,PackedVector2Array([center]))
	check(not s.can_pass_occupied_waypoint(last,center),"Never skip destination")

func caravan() -> void:
	var s := sim.society
	var counter := s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
	var p := s.new_traveler(counter)
	p.home_city = 1
	p.task = &"merchant"
	p.industry_trip = true
	p.merchant_destination = 1
	p.merchant_duty_charged = true
	p.silver = 2000
	s.add_person(p)
	var id := s.all_people.find(p)
	var guard := s.new_traveler(counter+Vector2.LEFT)
	guard.home_city = 1
	guard.task = &"idle"
	s.add_person(guard)
	s.businesses[2][1] = 8000
	var courier := s.all_people.find(s.portals.on_duty(2,0))
	s.news.depart(courier,2,s.now,0,s.local_quote(2))
	s.news.arrive(courier,1,0,s.now)
	s.specialties.stock[1][0] = 64
	check(s.specialties.plan(s,p,1).get("carts",0)==2,"Two carts")
	s.specialties.stock[1][0] = I.LIMIT
	p.silver = 500
	var smaller := s.specialties.plan(s,p,1)
	check(smaller.get("carts",0)==1 and smaller.count==32,"Budget covers one wagon, not a second team and escort")
	p.silver = 2000
	s.trade_at_shop(p)
	check(p.freight_carts==3 and s.escorts.has(p) and p.wares[0]==96 and F.capacity(p)==96,"Full guarded caravan")
	check(p.silver==2000-96*I.ASK-3*F.TEAM_RENT-s.ESCORT_FEE,"Pay rent, stock and guard once")
	if not s.escorts.has(p): return
	var saved := sim.save_state()
	var invalid := saved.duplicate(true)
	invalid.region.society.people[id].freight_carts = 4
	check(not sim.restore_state(invalid),"Reject a fourth wagon")
	s.damage_person(p,1000000.0)
	check(not s.escorts.has(p) and s.remains[-1].wares[0] == 96,"On death cargo remains on the road and escort is released")
	check(sim.restore_state(bytes_to_var(var_to_bytes(saved))),"Convoy save")
	s = sim.society
	p = s.all_people[id]
	check(s.escorts.has(p) and p.freight_carts==3 and p.wares[0]==96,"Contract and carts restored")
	guard = s.escorts[p]
	for step in 2300:
		s.now += STEP
		s.move_person(p,STEP)
		s.follow_carrier(guard)
		s.move_person(guard,STEP)
		if p.path.is_empty():
			s.trade_at_shop(p)
		if p.task!=&"merchant":
			break
	print("Convoy ",p.point," ",p.activity," escort ",guard.point," ",guard.task," inventory ",s.specialties.stock)
	check(s.specialties.stock[2][0]==96 and s.specialties.stock[1][1]==8,"Physical delivery and return")
	check(not s.escorts.has(p) and guard.task!=&"escort" and p.freight_carts==0 and p.silver>2000,"Guard and team released at home")
