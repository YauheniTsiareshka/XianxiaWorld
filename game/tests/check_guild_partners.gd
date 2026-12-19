extends "res://tests/check_guild_business.gd"

const Partners = preload("res://guild_partners.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	public_shares()
	check(sim.restore_state(initial),"Reset")
	drivers()
	check(sim.restore_state(initial),"Reset")
	founders()
	check(sim.restore_state(initial),"Reset")
	merchant_portfolio()
	if not failed:
		print("PASS: voluntary founding, reserve, schools, dividend recipients, carried yields and competing mandates")
	quit(1 if failed else 0)

func public_shares() -> void:
	var s := sim.society
	var g := s.guilds
	var first := citizen(1,600)
	var school := s.Roster.BRANCHES
	var enemy := s.Roster.CRIMSON
	var town := Partners.key(1)
	var sect := Partners.key(school)
	var a := g.accounts[1]
	var reserve := Partners.reserve(s,1)
	s.treasuries[1]=reserve+800
	var cash: int = s.economy.books[school].silver
	check(not g.change(s,1,town,1),"Treasury cannot be first")
	check(g.change(s,1,s.all_people.find(first),2),"Private promoter")
	s.treasuries[1]=reserve+99
	check(not g.change(s,1,town,1) and s.treasuries[1]==reserve+99,"Guard reserve protected")
	s.treasuries[1]=reserve+900
	check(not g.change(s,1,town,9),"City subscription limit")
	s.treasuries[1]=reserve+800
	s.economy.books[school].silver=Partners.SCHOOL_RESERVE+99
	check(not g.change(s,1,sect,1),"Sect reserve protected")
	s.economy.books[school].silver=cash
	s.factions.set_war(school,1,true)
	check(not g.change(s,1,sect,1),"War overrides prior relationship")
	s.factions.set_war(school,1,false)
	check(not g.change(s,1,Partners.key(enemy),1),"Enemy cannot buy")
	Partners.petition(s,1,1)
	check(g.active(1) and g.total(1)==15 and s.treasuries[1]==reserve and s.economy.books[school].silver==cash-500,"City 8, friendly school 5, private 2")
	check(a.opening_partner==sect and a.first_promoter==s.all_people.find(first),"Founders recorded")
	check(sim.restore_state(sim.save_state()),"Restore investors")
	s=sim.society
	g=s.guilds
	a=g.accounts[1]
	g.funds[1]+=300
	a.stats.freight+=300
	a.season+=300
	a.close_season(s,1,15)
	check(s.treasuries[1]==reserve+80 and s.economy.books[school].silver==cash-450 and a.investors[sect].dividends==50 and a.hero_due==0,"Public dividends return to real treasuries")
	check(sim.restore_state(sim.save_state()),"Save institutional dividends")

func drivers() -> void:
	var s := sim.society
	found(1)
	found(2)
	var p := citizen(1,0)
	var id := s.all_people.find(p)
	var courier := s.all_people.find(s.portals.on_duty(2,0))
	s.businesses[2][1]=8000
	var a := s.guilds.accounts[2]
	a.stats.freight=300
	a.season=300
	s.guilds.funds[2]+=300
	a.close_season(s,2,15)
	s.news.depart(courier,2,s.now,0,s.local_quote(2))
	check(Partners.reputation(s,1)==0,"No influence before the courier arrives")
	check(s.news.latest(1,2).is_empty() and not "выплата за пай 10" in sim.tavern_news(1),"No instantaneous yield")
	s.news.arrive(courier,1,0,s.now)
	check(Partners.reputation(s,1)==-10,"Investors compare established guilds with reported dividends")
	check("выплата за пай 10" in sim.tavern_news(1),"Delivered yield")
	s.guilds.Convoys.recruit(s,null)
	check(a.contests==1 and a.trip.get("id",-1)==id and s.guilds.accounts[1].trip.is_empty(),"One winning contract for the same driver")
	if a.trip.is_empty():
		return
	p.point=s.trading_post_keeper(1).point+s.SHOP_COUNTER_OFFSET
	s.trade_at_shop(p)
	check(a.trip.get("rate",0)==25 and a.away_wins==1 and s.guilds.funds[1]==1500,"Foreign offer, local capital untouched")
	check(sim.restore_state(sim.save_state()),"Reload remote mandate")
	s=sim.society
	a=s.guilds.accounts[2]
	p=s.all_people[id]
	for stop in [2,1]:
		p.point=s.trading_post_keeper(stop).point+s.SHOP_COUNTER_OFFSET
		s.collect_merchant_duty(p)
		s.trade_at_shop(p)
	check(a.trip.is_empty() and a.stats.completed==1 and a.stats.wages==29 and p.silver==29 and a.valid_balance(s.guilds.funds[2]),"Settle winning bid once")
	check(p.home_city==1 and p.task==&"idle" and s.guilds.funds[1]==1500,"No changes to citizenship or rival cash")

func founders() -> void:
	var s := sim.society
	var founder := citizen(2,1100)
	founder.personality=s.Finances.CALCULATING
	var g := s.guilds
	g.change(s,2,s.all_people.find(founder),5)
	for i in 12:
		var p := citizen(2,800)
		p.begin_cultivation(0)
		p.personality=s.Finances.CALCULATING
	for d in 6:
		Partners.invite(s,2,d)
	var a := g.accounts[2]
	print("Invited ",a.invites," convinced ",a.convinced)
	check(a.convinced>0 and a.invites<=12 and g.total(2)>5,"Local, voluntary co-founders")
	check(g.funds[2]==g.total(2)*100,"No fabricated subscriptions")
	check(sim.restore_state(sim.save_state()),"Save recruitment")

func merchant_portfolio() -> void:
	var s := sim.society
	var p := s.new_traveler(s.office_holder(0,&"alchemist").point)
	p.task=&"merchant"
	p.home_city=-1
	p.personality=s.Finances.CALCULATING
	p.silver=750
	s.add_person(p)
	var a := s.guilds.accounts[0]
	Partners.merchant(s,p,0)
	check(a.merchant_shares==0 and p.silver==750,"Retain working capital")
	p.silver=2400
	p.medicines[0]=1
	Partners.merchant(s,p,0)
	check(a.calls.is_empty() and p.silver==2400,"Unsold freight prevents subscription")
	p.medicines[0]=0
	for d in 6:
		s.last_day=d*15
		Partners.merchant(s,p,0)
		if a.merchant_shares>0:
			break
	check(a.merchant_shares>0 and p.silver>=750 and p.silver+s.guilds.funds[0]==2400,"Voluntary merchant purchase")
	var before := p.silver
	Partners.merchant(s,p,0)
	check(before==p.silver,"No repeated purchase while waiting")
