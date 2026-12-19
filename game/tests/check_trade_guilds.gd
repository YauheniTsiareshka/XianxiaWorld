extends "res://tests/check_hundred_days.gd"

const Talk = preload("res://town_conversation.gd")
const R = Sim.TownResident
const G = Sim.Society.Guilds

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	two_trips()
	check(sim.restore_state(initial),"Reset dispatch")
	foreign_team()
	check(sim.restore_state(initial),"Reset escort")
	subscriptions()
	if not failed:
		print("PASS: reservations, concurrent trips, local guard and rental, voluntary shares, elections, refunds and saves")
	quit(1 if failed else 0)

func citizen(city: int, money: int) -> R:
	var s := sim.society
	var p := s.new_traveler(s.town.portals[city])
	p.home_city = city
	p.task = &"idle"
	p.silver = money
	s.add_person(p)
	return p

func quote(origin: int, buyer: int) -> void:
	var s := sim.society
	s.businesses[buyer][1] = 8000
	var courier := s.all_people.find(s.portals.on_duty(buyer,0))
	s.news.depart(courier,buyer,s.now,0,s.local_quote(buyer))
	s.news.arrive(courier,origin,0,s.now)

func two_trips() -> void:
	var s := sim.society
	var a := citizen(1,500)
	var b := citizen(1,490)
	var c := citizen(1,480)
	var id := s.all_people.find(a)
	s.specialties.stock[1][0] = 64
	quote(1,2)
	for i in 3:
		s.Caravans.recruit(s)
	check(a.industry_trip and b.industry_trip and not c.industry_trip,"Two dispatches, third waits")
	check(s.specialties.available(1)==0 and s.specialties.stock[1][0]==64,"Reserved, still on shelf")
	var keeper := s.trading_post_keeper(1)
	sim.hero_point = keeper.point
	sim.silver = 100
	check(not sim.trade_specialty(keeper,1),"Hero cannot take a reserved lot")
	# Even if production catches up, the same received quote cannot pay twice.
	s.specialties.stock[1][0] = 96
	var packet := s.news.latest(1,2)
	var prices: PackedInt32Array = packet.quote.industry
	packet.quote.industry = prices.slice(0,64)
	check(s.specialties.plan(s,c,1).is_empty(),"No third sale against committed demand")
	packet.quote.industry = prices
	s.specialties.stock[1][0] = 64
	var data := sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(data))),"Save before purchase")
	s = sim.society
	a = s.all_people[id]
	b = s.all_people[id+1]
	check(s.specialties.available(1)==0,"Both bookings restored")
	s.damage_person(b,1000000.0)
	check(s.specialties.available(1)==32,"Death frees exactly one booking")
	s.now += s.DAY
	s.specialties.maintain(s)
	check(a.task == &"idle" and s.specialties.available(1)==64,"Timeout returns goods")
	check(sim.restore_state(data),"Resume both")
	s = sim.society
	for i in 2:
		var p := s.all_people[id+i]
		p.point = s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
		s.trade_at_shop(p)
		check(p.wares[0]==32,"Paid once for own cargo")
	check(s.specialties.stock[1][0]==0 and s.specialties.bookings.is_empty(),"Both loaded")
	var underway := sim.save_state()
	underway.region.society.erase("trade_orders")
	check(sim.restore_state(underway),"Index cargo already on the road")
	s = sim.society
	s.specialties.stock[1][0] = 96
	check(s.specialties.committed(1,2,s.now,null)==64,"In transit even with a new quote")
	s.specialties.release(s,s.all_people[id])
	check(s.specialties.committed(1,2,s.now,null)==64 and s.specialties.committed(1,2,s.now+1,null)==32,"Refresh after first arrival only")
	if data.region.society.trade_orders.size()==2:
		data.region.society.trade_orders[0].count = 65
		check(not sim.restore_state(data),"Reject overbooking")

func foreign_team() -> void:
	var s := sim.society
	var p := citizen(1,2000)
	p.task = &"merchant"
	p.industry_trip = true
	p.freight_stop = true
	p.freight_carts = 1
	p.market_city = 2
	p.merchant_destination = 2
	p.point = s.trading_post_keeper(2).point+s.SHOP_COUNTER_OFFSET
	citizen(2,100)
	quote(2,1)
	s.specialties.stock[2][1] = 96
	var before := s.treasuries[2]
	s.trade_at_shop(p)
	check(p.freight_carts==3 and p.wares[1]==96 and s.escorts.has(p),"Foreign team and guard")
	check(s.treasuries[2]==before+100 and p.silver==2000-960-100-s.ESCORT_FEE,"Pay only for two more carts")
	if not s.escorts.has(p):
		return
	var id := s.all_people.find(p)
	check(sim.restore_state(sim.save_state()),"Save with foreign hire")
	s = sim.society
	p = s.all_people[id]
	var guard: R = s.escorts[p]
	p.point = s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
	guard.point = p.point
	s.trade_at_shop(p)
	check(guard.home_city==2 and guard.task==&"escort_return" and p.freight_carts==0,"Foreign guard returns home")

func subscriptions() -> void:
	var s := sim.society
	var keeper := s.trading_post_keeper(0)
	var treasury := s.treasuries.duplicate()
	var yard: int = s.businesses[0][1]
	sim.silver = 1500
	sim.hero_point = s.town.portals[2]
	check(not sim.trade_guild_shares(keeper,1),"No remote investments")
	sim.hero_point = keeper.point
	var talk := Talk.new()
	root.add_child(talk)
	talk.simulation = sim
	check(talk.start(keeper),"Talk to trading post")
	var entry := talk.choices.find_custom(func(row: Array): return row.size()>2 and row[2]==&"guild")
	check(entry>=0,"Guild accessible through normal conversation")
	talk.choose(entry)
	check(talk.line.text.contains("0 из 15") and talk.choices.size()>=4,"Founding available")
	talk.choose(2)
	check(s.guilds.active(0) and s.guilds.leaders[0]==G.HERO and sim.silver==0,"Hero founder")
	talk.show_guild_report(0)
	check("Вы · паёв 15" in talk.line.text and "Активы 1500" in talk.line.text,"Live guild report")
	talk.free()
	check(not sim.trade_guild_shares(keeper,1) and not sim.trade_guild_shares(keeper,-16),"No overdraft")
	check(sim.trade_guild_shares(keeper,-14) and not s.guilds.active(0) and sim.silver==1400,"Refund to subscription")
	var willing := 0
	var declined := 0
	var capital := 0
	var poor := citizen(0,600)
	poor.begin_cultivation(0)
	for i in 24:
		var p := citizen(0,3500)
		p.begin_cultivation(0)
		p.personality = s.Finances.CALCULATING if i%2 else "Осторожный."
	s.guilds.daily(s,1)
	for p in s.all_people.slice(-24):
		if p.silver == 3500:
			declined += 1
		else:
			willing += 1
		capital += 3500-p.silver
		check(p.silver>=G.BUFFER+s.LIVING_RESERVE+s.Finances.reserve(p,s.market),"Savings protected")
	print("Investors ",willing," declined ",declined," silver ",capital)
	check(willing>0 and declined>0 and poor.silver==600,"Voluntary NPC participation")
	check(s.guilds.active(0) and s.guilds.funds[0]==100+capital and s.guilds.leaders[0]>=0,"Shares fully paid and NPC elected")
	check(s.treasuries==treasury and s.businesses[0][1]==yard,"Independent funds")
	var leader := s.guilds.leaders[0]
	if leader<0:
		return
	var data := sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(data))),"Restore registry")
	s = sim.society
	s.guilds.daily(s,1)
	check(s.guilds.funds[0]==100+capital and s.guilds.leaders[0]==leader,"No repeat investment or tie change")
	# A new savings goal can make a subscriber sell part of their holding.
	var saver := s.all_people[leader]
	saver.cultivation = Sim.Society.Cultivation.new(10)
	saver.silver = 1950
	s.guilds.daily(s,2)
	check(saver.silver==2050 and s.guilds.funds[0]==capital,"Redeem one share for manual and living expenses")
	check(sim.restore_state(data),"Restore before death")
	s = sim.society
	var stake: int = s.guilds.members[0][leader]*G.PRICE
	s.damage_person(s.all_people[leader],1000000.0)
	check(s.guilds.funds[0]==100+capital-stake and s.guilds.leaders[0]>=0 and s.guilds.leaders[0]!=leader,"Paid estate and new leader elected")
	check(s.remains[-1].silver==3500,"Estate recovers exactly the stake")
	data.region.society.guilds.funds[0] += 1
	check(not sim.restore_state(data),"Reject unfunded shares")
