extends "res://tests/check_domains.gd"
const T=preload("res://regional_trade.gd")

func at_stop(v:Dictionary) -> void:
	sim.migration.day=v.freight.trip.due
	T.tick(sim,1,v)

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var m:=sim.migration
	m.day=1
	var a:=seed_site(1)
	var b:=seed_site(1)
	for v in [a,b]:
		for member in v.members:
			m.Traveller.age(member,1)
			member.wallet=0
		v.city=1
		v.treasury=150
	T.open(a)
	var f:Dictionary=a.freight
	var q:={"region":1,"site":1,"bid":0,"units":0}
	T.dispatch(sim,1,a,q)
	check(f.trip.cargo==0,"first trip is reconnaissance")
	at_stop(a)
	check(f.news.is_empty(),"no instant quotes")
	at_stop(a)
	var cached:=T.destination(sim,1,a)
	check(cached.bid==5,"carrier returned with an offer")
	b.market=15
	check(T.destination(sim,1,a).bid==5,"demand changes require new report")
	var silver:int=a.cash+b.treasury
	T.dispatch(sim,1,a,cached)
	var carrier:=T.person(a,f.trip.carrier)
	var escort:=T.person(a,f.trip.guard)
	check(escort.get("wallet",0)==T.WAGE,"guard receives the wage on departure")
	var loaded:=Sim.Migration.new()
	loaded.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	var snapshot:=m.save_state()
	check(loaded.restore(snapshot,m.day) and loaded.save_state()==snapshot,"manifest and hauling persist")
	at_stop(a)
	check(b.market==18 and f.trip.cargo==3 and f.trip.cash==6,"actual demand, partial sale")
	at_stop(a)
	check(a.stock==93 and a.cash+carrier.wallet+escort.get("wallet",0)+b.treasury==silver and f.sales==1,"single settlement on return")
	var neighbour:int=m.links[1].keys()[0]
	sim.relations.set_hostile(1,neighbour,false)
	var abroad:={"region":neighbour,"site":-1,"bid":12,"units":6}
	T.dispatch(sim,1,a,abroad)
	sim.relations.set_hostile(1,neighbour,true)
	at_stop(a)
	check(f.trip.cargo==6 and f.trip.cash==0 and f.blocked==1,"embargo during transit")
	at_stop(a)
	check(a.stock==93,"return rejected cargo")
	sim.relations.set_hostile(1,neighbour,false)
	var desk=m.market(sim,neighbour)
	var old:int=desk.state.silver
	T.dispatch(sim,1,a,abroad)
	at_stop(a)
	var cash:int=f.trip.cash
	check(cash>0 and desk.state.silver+cash==old and f.crossings==1,"interregional settlement")
	var fallen:=T.person(a,f.trip.carrier)
	a.members.erase(fallen)
	T.tick(sim,1,a)
	T.tick(sim,1,a)
	check(f.lost_cash==cash and f.trip.is_empty() and a.stock==87,"merchant death after sale never duplicates money")
	for p in a.members:p.wallet=160
	T.finance(a,m.day)
	check(f.horse and f.partners.size()==6 and f.fund==60,"joint horse purchase")
	var rider:Dictionary=a.members[0]
	check(T.transport(a,rider,800.0,90,false,false)==1,"horse")
	var before:int=a.treasury
	var purses:int=a.members[1].wallet+a.members[2].wallet
	check(T.transport(a,rider,400.0,80,true,true)==3 and f.fund==20 and a.treasury==before+36 and a.members[1].wallet+a.members[2].wallet==purses+4,"portal 90/5/5")
	rider.cultivation.gear.owned[0]=1
	rider.cultivation.gear.auto_equip(rider.cultivation)
	rider.cultivation.qi=rider.cultivation.max_qi()
	var start:float=rider.cultivation.qi
	check(T.transport(a,rider,5.0,0,false,false)==2 and is_equal_approx(rider.cultivation.qi,start-1),"round trip flight uses qi")
	if not failed:print("PASS: delayed quotes, actual sale, return, embargo, casualties, ledger, guild, horse, portal, flight")
	quit(int(failed))
