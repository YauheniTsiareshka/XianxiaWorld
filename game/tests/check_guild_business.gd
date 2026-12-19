extends "res://tests/check_trade_guilds.gd"

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	for city in [1,0]:
		check(sim.restore_state(initial),"Reset")
		round_trip(city)
	check(sim.restore_state(initial),"Reset")
	credit()
	check(sim.restore_state(initial),"Reset")
	unsold()
	check(sim.restore_state(initial),"Reset")
	shared_loss()
	check(sim.restore_state(initial),"Reset")
	loss()
	if not failed:
		print("PASS: financed deliveries, protected savings, payouts, credit, losses and insolvency")
	quit(1 if failed else 0)

func found(city: int) -> void:
	for local in sim.society.living:
		if sim.society.free_for_trade(local,city):
			local.herbs[0] = 1
	var keeper := sim.society.trading_post_keeper(city)
	sim.silver = 1500
	sim.hero_point = keeper.point
	check(sim.trade_guild_shares(keeper,15),"Paid registration")

func round_trip(city: int) -> void:
	found(city)
	var s := sim.society
	var p := citizen(city,2000)
	p.cultivation = Sim.Society.Cultivation.new(10)
	var id := s.all_people.find(p)
	var to := city+1
	s.market.funds[to] = 4000
	s.market.advance_supply(4)
	quote(city,to)
	s.guilds.Convoys.recruit(s,null)
	var a := s.guilds.accounts[city]
	check(a.trip.get("id",-1)==id,"Hire saver from city %d" % city)
	if a.trip.is_empty():
		return
	check(sim.restore_state(sim.save_state()),"Pending appointment")
	s = sim.society
	p = s.all_people[id]
	a = s.guilds.accounts[city]
	p.point = s.guilds.Convoys.shop(s,city,city>0).point+s.SHOP_COUNTER_OFFSET
	s.trade_at_shop(p)
	print("depart ",city," ",a.trip)
	check(p.silver==2000 and a.trip.get("own",-1)==0 and a.trip.get("loaded",false),"No personal spending")
	if not a.trip.get("loaded",false):
		return
	check(not sim.trade_guild_shares(s.trading_post_keeper(city),-15),"Capital locked")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"Loaded save")
	s = sim.society
	p = s.all_people[id]
	a = s.guilds.accounts[city]
	for stop in [to,city]:
		p.point = s.guilds.Convoys.shop(s,stop,city>0).point+s.SHOP_COUNTER_OFFSET
		s.collect_merchant_duty(p)
		s.trade_at_shop(p)
	check(p.silver==2000+a.stats.wages and a.stats.wages>0 and a.stats.freight>0 and a.valid_balance(s.guilds.funds[city]),"Split after paid delivery")
	check(p.task==&"idle" and a.trip.is_empty(),"Driver returns to normal life")
	a.close_season(s,city,15)
	s.guilds.pay_hero(sim)
	var paid := sim.silver
	a.close_season(s,city,15)
	s.guilds.pay_hero(sim)
	print("settlement ",city," ",a.stats)
	check(paid>0 and sim.silver==paid and paid==a.stats.dividends and a.valid_balance(s.guilds.funds[city]),"Dividend once")
	check(sim.restore_state(sim.save_state()),"Settled save")

func credit() -> void:
	found(1)
	var s := sim.society
	var a := s.guilds.accounts[1]
	s.market.funds[1] = 42
	s.market.advance_supply(4)
	s.guilds.finance_pills(s,1,1)
	var principal := a.credit()
	check(principal==255 and s.market.receive_freight(1,1)==1,"Exact shortfall only")
	s.guilds.finance_pills(s,1,1)
	check(a.credit()==principal and s.guilds.active(1),"One loan, guild remains active")
	s.market.funds[1]=500
	a.collect(s,1,1)
	check(a.stats.interest==13 and a.credit()==0 and a.valid_balance(s.guilds.funds[1]),"Loan interest")
	s.businesses[1][1]=80
	s.guilds.finance_goods(s,1,4)
	var debt := a.credit()
	check(debt>0 and sim.restore_state(sim.save_state()),"Save with yard loan")
	s=sim.society
	a=s.guilds.accounts[1]
	s.businesses[1][1]=80
	a.collect(s,1,30)
	a.close_season(s,1,30)
	check(a.stats.defaults==debt and a.stats.dividends==0 and a.valid_balance(s.guilds.funds[1]),"Write off unpaid debt before dividends")

func unsold() -> void:
	found(1)
	var s := sim.society
	var p := citizen(1,10)
	quote(1,2)
	s.guilds.Convoys.recruit(s,null)
	var a := s.guilds.accounts[1]
	var id := s.all_people.find(p)
	p.point = s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
	s.trade_at_shop(p)
	if a.trip.is_empty():
		check(false,"No contract")
		return
	var bad := sim.save_state()
	bad.region.society.guilds.accounts[1].trip.cash += 99999
	check(not sim.restore_state(bad),"Invalid advance")
	s.businesses[2][1]=0
	for stop in [2,1]:
		p.point=s.trading_post_keeper(stop).point+s.SHOP_COUNTER_OFFSET
		s.collect_merchant_duty(p)
		s.trade_at_shop(p)
	check(a.inventory==8 and a.cost==80 and p.wares[0]==0 and a.stats.freight==-114,"Unsold stock booked at cost")
	check(sim.restore_state(sim.save_state()),"Stored goods save")
	s=sim.society
	a=s.guilds.accounts[1]
	p=s.all_people[id]
	s.businesses[2][1]=1000
	p.point=s.town.portals[1]
	s.guilds.Convoys.recruit(s,null)
	p.point=s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
	s.trade_at_shop(p)
	check(a.inventory==0 and p.wares[0]==8 and s.specialties.stock[1][0]==0,"Reuse stock without buying twice")
	for stop in [2,1]:
		p.point=s.trading_post_keeper(stop).point+s.SHOP_COUNTER_OFFSET
		s.collect_merchant_duty(p)
		s.trade_at_shop(p)
	a.close_season(s,1,15)
	check(a.stats.dividends==0 and a.stats.completed==2 and a.valid_balance(s.guilds.funds[1]),"No dividends before losses covered")

func shared_loss() -> void:
	found(1)
	var s := sim.society
	var p := citizen(1,180)
	quote(1,2)
	s.specialties.stock[1][0]=32
	s.guilds.Convoys.recruit(s,null)
	var a := s.guilds.accounts[1]
	if a.trip.is_empty():
		check(false,"Joint funding")
		return
	p.point=s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
	s.trade_at_shop(p)
	check(a.trip.own==130 and a.trip.guild==304 and p.silver==50,"Co-investment and personal reserve")
	s.businesses[2][1]=0
	for stop in [2,1]:
		p.point=s.trading_post_keeper(stop).point+s.SHOP_COUNTER_OFFSET
		s.collect_merchant_duty(p)
		s.trade_at_shop(p)
	check(s.guilds.funds[1]>=0 and a.inventory==32 and a.cost==320,"Unpaid goods returned to guild")
	check(p.silver==145 and a.stats.freight==-79 and a.valid_balance(s.guilds.funds[1]),"Driver loses 35 and guild loses 79, no paper gain")
	check(a.stats.wages==0 and a.stats.dividends==0,"No compensation for fictitious profits")

func loss() -> void:
	found(1)
	var s := sim.society
	var p := citizen(1,12)
	citizen(1,0)
	s.specialties.stock[1][0]=96
	quote(1,2)
	s.guilds.Convoys.recruit(s,null)
	p.point=s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
	s.trade_at_shop(p)
	var a := s.guilds.accounts[1]
	s.damage_person(p,1000000.0)
	check(a.stats.lost==1 and s.remains[-1].wares[0]==96 and s.remains[-1].silver==76,"Cash and cargo on body only")
	check(a.insolvent(s,1,1) and not s.guilds.active(1),"Insolvency")
	s.guilds.pay_hero(sim)
	check(sim.silver==266 and a.valid_balance(s.guilds.funds[1]),"Liquidation")
	check(sim.restore_state(sim.save_state()),"Bankrupt save")
