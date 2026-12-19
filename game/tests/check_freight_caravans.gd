extends "res://tests/check_hundred_days.gd"

const Freight = Sim.Society.Freight
const Caravan = Sim.Society.Caravans
const Market = Sim.Market
const Resident = Sim.TownResident
const ITEM = Market.Item.MEDICINE_FIRST

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	load_limits()
	check(sim.restore_state(initial),"Reset after pack test")
	direct_trip()
	check(sim.restore_state(initial),"Reset after intercity trip")
	local_trip()
	check(sim.restore_state(initial),"Reset after direct trade")
	weak_demand()
	check(sim.restore_state(initial),"Reset prices")
	village_cart()
	check(sim.restore_state(initial),"Reset after village")
	hero_trade()
	if not failed:
		print("PASS: pack horse, freight wagon, remote quotes, circuit, rent, actual unloading, village and hero")
	quit(1 if failed else 0)

func agent(city: int) -> Resident:
	var s := sim.society
	var p := s.new_traveler(s.office_holder(city,&"alchemist").point + s.SHOP_COUNTER_OFFSET)
	p.task = &"merchant"
	p.market_city = maxi(1,city)
	p.merchant_destination = city
	p.silver = 2000
	s.add_person(p)
	return p

func deliver_quote(origin: int, buyer: int) -> void:
	var s := sim.society
	var id := s.all_people.find(s.portals.on_duty(buyer,0))
	s.news.depart(id,buyer,s.now,0,s.local_quote(buyer))
	s.news.arrive(id,origin,0,s.now)

func surplus(city: int, buyer: int) -> void:
	for i in Freight.KINDS:
		sim.market.herb_stock[city][i] = 50
		sim.market.herb_stock[buyer][i] = 0
	sim.market.funds[buyer] = 5000

func load_limits() -> void:
	var s := sim.society
	var p := agent(0)
	surplus(0,1)
	var quote := s.local_quote(1)
	for slots in [8,16,32]:
		p.horse = slots > 8
		p.freight_cart = slots == 32
		var plan := Freight.plan(sim.market,p,0,quote,2000,0)
		var total := 0
		for n in plan.amounts:
			total += n
		check(total == slots,"Herb limit %d" % slots)
		if slots == 32:
			p.freight_cart = false
			check(not Freight.load_goods(s,p,0,plan) and Freight.cargo(p) == 0,"No overloading after planning")
	p.horse = false
	sim.market.stock[0][ITEM] = 9
	sim.market.stock[1][ITEM] = 0
	deliver_quote(0,1)
	check(s.estimate_trip(p,1).buy == 4,"On foot pill slots")
	p.horse = true
	check(s.outbound_offer(p,1,false,quote,quote.bids,false,false).buy == 6,"Horse pill slots")
	check(s.outbound_offer(p,1,false,quote,quote.bids,false,true).buy == 8,"Cart pill slots")
	check(s.estimate_trip(p,1).daily > 0,"Sales yield a daily profit")
	var old := quote.duplicate(true)
	old.herb_bids = PackedInt32Array()
	for i in Freight.KINDS:
		old.herb_bids.append_array(quote.herb_bids.slice(i*32,i*32+8))
	check(Freight.valid(old) and Freight.plan(sim.market,p,0,old,2000,0).cost > 0,"Short quote remains bounded")

func direct_trip() -> void:
	var s := sim.society
	var p := agent(1)
	var id := s.all_people.find(p)
	surplus(1,2)
	check(Caravan.return_plan(s,p,1).is_empty(),"No remote price oracle")
	deliver_quote(1,2)
	var plan := Caravan.return_plan(s,p,1)
	check(plan.get("city",-1) == 2 and plan.get("hire",false),"Detour covers cart and duty")
	if plan.is_empty():
		return
	var before := p.silver
	var treasury := s.treasuries[1]
	var stock := sim.market.herb_stock[1].duplicate()
	s.trade_at_shop(p)
	check(p.freight_cart and p.freight_stop and p.merchant_destination == 2 and p.path[-1] == s.town.portals[2],"Direct road")
	check(p.silver == before - Freight.TEAM_RENT - plan.order.cost and s.treasuries[1] >= treasury + Freight.TEAM_RENT,"Paid at departure")
	check(Freight.cargo(p) == 32 and not s.can_pay_portal(p,1),"No teleport with freight")
	for i in Freight.KINDS:
		check(stock[i] - sim.market.herb_stock[1][i] == p.herbs[i],"Goods withdrawn locally")
	for i in 48:
		s.move_person(p,5.0)
	check(p.travel_mode == Sim.Transport.Mode.FREIGHT and s.town.city_at(p.point) == -1,"Physical wagon")
	var saved := sim.save_state()
	var cash := p.silver
	check(sim.restore_state(bytes_to_var(var_to_bytes(saved))),"Load freight mid-road")
	s = sim.society
	p = s.all_people[id]
	check(p.freight_stop and p.freight_cart and p.silver == cash and Freight.cargo(p) == 32,"No duplicate payment")
	sim.market.funds[2] = 0
	for i in 1000:
		s.move_person(p,5.0)
		if p.path.is_empty():
			s.trade_at_shop(p)
			if p.merchant_destination == 0:
				break
	check(s.town.city_at(p.point) == 2 and p.merchant_destination == 0,"Third stop ends circuit")
	check(Freight.cargo(p) == 32 and p.silver == cash - s.MERCHANT_ENTRY_DUTY,"Lost demand keeps cargo, pay toll once")
	surplus(2,1)
	deliver_quote(2,1)
	check(Caravan.return_plan(s,p,2).is_empty(),"No endless detour")
	p.point = s.office_holder(0,&"alchemist").point + s.SHOP_COUNTER_OFFSET
	p.path.clear()
	sim.market.funds[0] = 5000
	s.trade_at_shop(p)
	check(not p.freight_stop and not p.freight_cart and Freight.cargo(p) == 0,"Unload and return wagon at home")

func local_trip() -> void:
	var s := sim.society
	var p := s.new_traveler(s.town.portals[2])
	p.home_city = 2
	p.task = &"idle"
	p.silver = 3000
	s.add_person(p)
	var id := s.all_people.find(p)
	surplus(2,1)
	Caravan.recruit(s)
	check(p.task == &"idle","No independent trip without news")
	deliver_quote(2,1)
	var before := p.silver
	Caravan.recruit(s)
	check(p.task == &"merchant" and p.silver == before and Freight.cargo(p) == 0,"Independent merchant pays at shop only")
	var sold := false
	var loaded := false
	var tariffs := s.merchant_duty_total.duplicate()
	for step in 2300:
		s.move_person(p,5)
		if p.path.is_empty() and p.task == &"merchant":
			s.trade_at_shop(p)
		if p.freight_stop and not loaded:
			loaded = true
			check(p.merchant_destination == 1 and p.freight_cart and Freight.cargo(p)>8,"Independent wagon heads for Black Crane")
			check(sim.restore_state(sim.save_state()),"Independent trip survives save")
			s = sim.society
			p = s.all_people[id]
		if loaded and p.merchant_destination == 2 and Freight.cargo(p) == 0:
			sold = true
		if p.task == &"idle":
			break
	check(sold and p.silver > before and p.home_city == 2 and s.town.city_at(p.point) == 2 and p.task == &"idle","Independent trader earns and comes home")
	check(s.merchant_duty_total[2]-tariffs[2] == s.MERCHANT_ENTRY_DUTY and s.merchant_duty_total[1]-tariffs[1] == s.MERCHANT_ENTRY_DUTY,"Pay at both gates")
	check(not p.freight_cart and not p.freight_stop and sim.restore_state(sim.save_state()),"Cart returned, job cleared")

func weak_demand() -> void:
	var s := sim.society
	var v := s.village
	var p := s.office_holder(-1,&"herb_carrier")
	p.silver = 500
	v.stock = PackedInt32Array([0,24,24])
	var city := Sim.Society.Village.CITY
	sim.market.herb_stock[city][1] = 50
	sim.market.herb_stock[city][2] = 50
	s.news.depart(s.all_people.find(p),city,s.now,0,s.local_quote(city))
	sim.market.herb_stock[city][1] = 0
	sim.market.herb_stock[city][2] = 0
	v.load_cart(s,p,0)
	check(not p.freight_cart and Freight.cargo(p) == 2 and p.silver == 482,"Price memory prevents renting for known weak demand")

func village_cart() -> void:
	var s := sim.society
	var v := s.village
	var p := s.office_holder(-1,&"herb_carrier")
	p.silver = 500
	p.horse = false
	v.stock = PackedInt32Array([0,24,24])
	var cash := v.treasury
	var city := Sim.Society.Village.CITY
	sim.market.funds[city] = 5000
	s.news.depart(s.all_people.find(p),city,s.now,0,s.local_quote(city))
	v.load_cart(s,p,0)
	print("Planned shipment ",p.herbs," remaining ",v.stock," rent and goods ",500-p.silver)
	check(p.freight_cart and Freight.cargo(p) == 32 and p.herbs[1]+v.stock[1] == 24 and p.herbs[2]+v.stock[2] == 24,"Village surplus")
	var paid: int = p.herbs[1]*v.ASK[1] + p.herbs[2]*v.ASK[2]
	check(p.silver == 500-paid-Freight.TEAM_RENT and p.silver + v.treasury == 500+cash,"Village conserves silver")
	check(sim.restore_state(sim.save_state()),"Village wagon save")

func hero_trade() -> void:
	var s := sim.society
	var elder := s.village.elder(s)
	s.village.stock[1] = 30
	sim.silver = 500
	sim.hero_point = elder.point
	check(sim.buy_village_herb(elder,1,8) and not sim.buy_village_herb(elder,1,1),"Foot pack")
	sim.hero_point = s.town.portals[0]
	check(sim.transport_purchase(s.portals.on_duty(0,0)),"Buy pack horse")
	sim.hero_point = elder.point
	check(sim.buy_village_herb(elder,1,8) and not sim.buy_village_herb(elder,1,1),"Larger saddle bags")
	check(sim.silver == 40 and sim.herbs[1] == 16 and s.village.stock[1] == 14,"No overcharge")
