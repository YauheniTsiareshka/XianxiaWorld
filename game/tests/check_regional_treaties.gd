extends SceneTree

const Generator=preload("res://world_generator.gd")
const Sim=preload("res://world_simulation.gd")
const F=preload("res://regional_factions.gd")
const Goods=preload("res://war_spoils.gd")
var w := Sim.new()
var failed := false

func check(ok: bool,reason: String) -> void:
	if not ok:
		failed=true
		printerr("FAIL: ",reason)

func _initialize() -> void:
	w.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := w.save_state()
	for scenario in [settle,agreements,prisoners,buy_back,automatic_ransom,amnesty,plot,autonomy]:
		check(w.restore_state(initial),"reset")
		scenario.call()
	if not failed:
		print("PASS: indemnity, restitution, trade, alliance, capture, exchange, ransom, escape, sabotage, AI, save/load")
	quit(int(failed))

func clock(at: float) -> void:
	w.elapsed=at*w.SECONDS_PER_DAY
	w.advance_regions()
	w.crossing.siege.clock=at

func ruler() -> void:
	w.hero=Sim.Cultivation.new(21,1.0,false)
	w.silver=3000
	w.hero_point=w.town.portals[0]
	w.society.factions.hero=0
	w.society.factions.rule.act(w,"lead/0")

func reload_world() -> bool:
	return w.restore_state(bytes_to_var(var_to_bytes(w.save_state())))

func settle() -> void:
	var link=w.crossing
	var north=w.provinces[1]
	var gate=north.accounts[link.GATES]
	var siege=link.siege
	var s=w.society
	var terms=siege.settlement.terms
	var lord=s.office_holder(0,&"lord")
	var before: int=lord.scrolls[3]
	var bank: int=gate.silver
	s.treasuries[0]=550
	var item: int=Goods.Forge.menu(0)[0]
	s.smithies.shelf[0][item]=0
	siege.depots[1][3]={}
	Goods.deposit(siege.depots[1][3],[[0,"scrolls",3,"Книга",300],[1,"artifacts",item,"Меч",200]])
	siege.depots[0][F.BRANCHES]={}
	Goods.deposit(siege.depots[0][F.BRANCHES],[[1,"artifacts",Goods.Gear.MIRROR,"Зеркало",900]])
	siege.alarms[0]=0.5
	siege.settlement.occupy(siege,0,3,"Школа")
	siege.settlement.conclude_peace(w)
	check(s.treasuries[0]==500 and gate.silver==bank+50 and terms.indemnity==[50,0],"indemnity capped at reserve")
	check(terms.returned==[2,1] and lord.scrolls[3]==before+1 and s.smithies.shelf[0][item]==1,"southern goods reclaimed")
	check(north.ecology.stores[link.GATES].mirror==1 and not Goods.usable(siege.depots[0][F.BRANCHES]),"northern goods reclaimed")
	siege.settlement.conclude_peace(w)
	terms.restitute(w)
	check(lord.scrolls[3]==before+1 and gate.silver==bank+50 and terms.returned==[2,1],"no duplication")
	check(reload_world(),"restored after payment")
	var bad=w.save_state()
	bad.provinces[1].crossing.siege.settlement.terms.indemnity[0]+=1
	check(not w.restore_state(bad),"reject unbalanced cash")

func agreements() -> void:
	var rule=w.society.factions.rule
	var link=w.crossing
	var north=w.provinces[1]
	var t=link.siege.settlement
	var terms=t.terms
	rule.act(w,"trade_pact/1")
	check(not terms.trade,"private citizens cannot sign")
	ruler()
	rule.act(w,"region_peace/1")
	rule.act(w,"trade_pact/1")
	var id: int=terms.rival(w)
	rule.act(w,"region_ally/%d"%id)
	check(terms.trade and terms.opponent==id and id>0,"player alliance with common enemy")
	var gate: Dictionary=north.accounts[link.GATES]
	gate.crafted[0]=3
	w.society.specialties.stock[0][0]=2
	var a: Dictionary=w.distant.areas[id]
	a.stock[a.product]=45
	terms.cooperation(w,north,5)
	terms.cooperation(w,north,5)
	check(a.stock[a.product]==33 and terms.strikes==1 and gate.crafted[0]==2 and w.society.specialties.stock[0][0]==1,"joint strike consumes supplies once")
	check(reload_world(),"alliance saved")
	t=w.crossing.siege.settlement
	terms=t.terms
	check(terms.opponent==id and terms.trade,"restored pact")
	w.relations.set_hostile(1,id,false)
	terms.cooperation(w,w.provinces[1],6)
	check(terms.opponent==-1 and terms.trade,"separate peace ends coalition only")
	rule=w.society.factions.rule
	rule.act(w,"region_ally/%d"%terms.rival(w))
	clock(8.0)
	t.disputes.incident(w,"raid",55,"Сорван рейс")
	rule.act(w,"region_war/1")
	check(not terms.trade and terms.opponent==-1 and w.relations.hostile(1,17),"war cancels agreements")
	rule.act(w,"trade_pact/1")
	check(not terms.trade,"stale button rejected")

func southern() -> int:
	var link=w.crossing
	link.repair("Герой",0)
	link.control.transfer(0,Sim.Town.SECT_NAME,0,0.0)
	for p in w.society.sect.members.values():
		var id: int=w.society.all_people.find(p)
		if link.invade(w,p,id,F.BRANCHES):
			link.border.retreat(0,id,w.elapsed)
			link.siege.settlement.terms.capture(w,0,id,p.point)
			return id
	return -1

func northern() -> int:
	clock(7.1)
	var link=w.crossing
	var north=w.provinces[1]
	var id: int=link.explorers.keys()[0]
	var p=north.people[id]
	var at: Vector2=north.position(p,7.1)
	var warrior=w.society.new_traveler(at+Vector2.RIGHT*4)
	warrior.home_city=0
	warrior.task=&"idle"
	warrior.personality="Жадный"
	w.society.add_person(warrior)
	warrior.cultivation=Sim.Cultivation.new(8)
	p.cultivation=Sim.Cultivation.new(4)
	p.cultivation.qi=1000
	link.border.meet(w,north,link,w.society.all_people.find(warrior),id,at,false,[{},{}])
	check(link.border.held(1,id),"defeated northern traveller captured in combat")
	return id

func prisoners() -> void:
	var nid := northern()
	var link=w.crossing
	var at: Vector2=link.guest_point(nid,7.1)
	clock(9.0)
	check(link.guest_point(nid,9.0)==at and not link.border.hostile(w,w.provinces[1].people[nid],at),"held in place without targeting")
	var copy=Sim.Province.new(w.provinces[1].land,9)
	check(copy.restore(bytes_to_var(var_to_bytes(w.provinces[1].save_state()))),"restore province with prisoner")
	check(copy.crossing.valid_visitors(w.society),"actor links")
	check(reload_world(),"load prisoner in transit")
	link=w.crossing
	var id := southern()
	check(id>=0 and link.border.held(0,id),"southern captive")
	var terms=link.siege.settlement.terms
	terms.free_prisoners(w,false)
	check(terms.exchanges==1 and terms.net_north()==0 and not link.border.held(0,id) and not link.border.held(1,nid),"one for one")
	clock(16.0)
	check(not link.explorers.has(nid),"northern prisoner arrived home")

func buy_back() -> void:
	ruler()
	var id := southern()
	check(id>=0,"captive available")
	if id<0:
		return
	var link=w.crossing
	var terms=link.siege.settlement.terms
	var amount: int=link.border.abroad[0][id].price
	var rule=w.society.factions.rule
	w.society.treasuries[0]=500
	rule.act(w,"ransom/%d"%id)
	check(link.border.held(0,id),"reserve protected")
	w.society.treasuries[0]+=amount
	rule.act(w,"ransom/%d"%id)
	rule.act(w,"ransom/%d"%id)
	check(not link.border.held(0,id) and terms.ransom[0]==amount and w.society.treasuries[0]==500,"player buys back once")
	var next := southern()
	clock(10.0)
	terms.free_prisoners(w,false)
	check(next>=0 and not link.border.held(0,next) and terms.ransom[0]==amount,"escape")
	check(reload_world(),"save after ransom and escape")

func automatic_ransom() -> void:
	var id := northern()
	var link=w.crossing
	var terms=link.siege.settlement.terms
	var north=w.provinces[1]
	var before: int=w.society.treasuries[0]
	var cost: int=link.border.abroad[1][id].price
	clock(9.0)
	link.siege.settlement.update(w,north)
	check(link.border.held(1,id) and terms.net_north()==0,"no early ransom")
	clock(10.0)
	link.siege.settlement.update(w,north)
	check(not link.border.held(1,id) and w.society.treasuries[0]==before+cost and terms.net_north()==-cost,"AI pays northern ransom")
	check(reload_world(),"negative northern transfer saved")

func amnesty() -> void:
	var id := northern()
	var link=w.crossing
	var t=link.siege.settlement
	t.conclude_peace(w)
	check(not link.border.held(1,id) and t.terms.net_north()==0 and link.passages[id].has("withdraw"),"peace releases without payment")
	check(reload_world(),"amnesty persists")

func plot() -> void:
	var link=w.crossing
	var s=w.society
	var north=w.provinces[1]
	var t=link.siege.settlement
	link.repair("Герой",0)
	s.economy.books[F.CRIMSON].silver=1000
	t.conclude_peace(w)
	t.terms.plot(w,5)
	check(s.campaigns.has_order("sabotage",0),"rogue sect pays for expedition")
	if not s.campaigns.has_order("sabotage",0):
		return
	check(reload_world(),"save a sabotage mission in progress")
	s=w.society
	link=w.crossing
	north=w.provinces[1]
	t=link.siege.settlement
	var group: Dictionary=s.campaigns.groups.filter(func(g):return g.kind=="sabotage")[0]
	var actor=s.all_people[group.ids[0]]
	var p: Dictionary=north.people.filter(func(r):return r.home==link.GATES and r.role=="Житель")[0]
	p.cultivation.qi=0
	p.cultivation.hp=1
	var route={"delegation":"envoy"}
	link.explorers[p.id]=0
	link.border.enter(1,p.id)
	link.set_location(s,actor,link.RUIN+Vector2.RIGHT)
	t.disputes.ambush(w,north,p.id,route,link.RUIN)
	check(group.back and group.success and t.disputes.pressure()==80 and p.life.death_day>=0,"real assassination")
	check(not w.relations.hostile(1,17),"grace remains")
	clock(8.0)
	check(t.update(w,north) and w.relations.hostile(1,17),"violation can restart war")

func autonomy() -> void:
	var link=w.crossing
	var north=w.provinces[1]
	var t=link.siege.settlement
	var d=t.disputes
	t.conclude_peace(w)
	var p: Dictionary=north.people.filter(func(r):return r.home==link.GATES and r.role=="Житель")[0]
	north.accounts[p.home].crafted[0]=3
	w.society.specialties.stock[0][link.STONE]=4
	var route := {}
	clock(2.0)
	d.next_envoy=10
	d.assign(north,p.id,2,route)
	d.audience(w,north,p,route)
	check(t.terms.trade and d.next_trade==4 and route.stones==2,"AI trade after actual barter")
	d.assign(north,p.id,4,{})
	check(d.next_trade==6,"trade cadence")
	t.terms.cooperation(w,north,15)
	check(t.terms.opponent>0,"AI coalition")
