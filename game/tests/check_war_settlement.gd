extends SceneTree

const Generator=preload("res://world_generator.gd")
const Sim=preload("res://world_simulation.gd")
const F=preload("res://regional_factions.gd")
const Goods=preload("res://war_spoils.gd")
var w := Sim.new()
var failed := false

func check(ok: bool, what: String) -> void:
	if not ok:
		failed=true
		printerr("FAIL: ",what)

func _initialize() -> void:
	w.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := w.save_state()
	seats()
	check(w.restore_state(initial),"reset for coalition")
	convoy()
	check(w.restore_state(initial),"reset for northern council")
	council()
	check(w.restore_state(initial),"reset for peace")
	diplomacy()
	if not failed:
		print("PASS: statue seats, mustering, shipment, rewards, equipment, occupation, tribute, peace and saves")
	quit(int(failed))

func seats() -> void:
	var s=w.society
	var at: Vector2=w.town.cultivation_seat(0,0)
	var a=s.new_traveler(at)
	var b=s.new_traveler(at+Vector2.RIGHT*4)
	s.index_body(a)
	s.index_body(b)
	s.begin_decisions()
	check(not s.free_statue_seat(b,at),"physical seat occupied")
	var before: Vector2=a.point
	a.point+=Vector2.LEFT*7
	s.update_body_cell(a,before)
	check(s.free_statue_seat(b,at),"moved occupant invalidates cache")
	s.cultivate_in_town(b,0)
	if not b.path.is_empty():
		var seat: Vector2=b.path[-1]
		check(not s.free_statue_seat(a,seat),"new claim immediately visible")
		b.path.clear()
		check(s.free_statue_seat(a,seat),"cancelled path releases claim")
	s.end_decisions()

func convoy() -> void:
	var link=w.crossing
	var north=w.provinces[1]
	var siege=link.siege
	var treaty=siege.settlement
	var s=w.society
	var side: int=F.BRANCHES
	var squad := []
	link.repair("Герой",0)
	link.control.transfer(0,Sim.Town.SECT_NAME,0,0.0)
	for p in s.sect.members.values():
		var id: int=s.all_people.find(p)
		if link.invade(w,p,id,side,"column"):
			squad.append(id)
		if squad.size()==3:
			break
	check(squad.size()==3,"three fighters")
	if squad.size()!=3:
		return
	siege.deploy(0,0.0,link.visitors,squad,{})
	var pair=squad.slice(0,2)
	var carrier: int=pair[0]
	var old: int=north.accounts[link.GATES].silver
	var bank: int=s.economy.books[side].silver
	var village: int=s.economy.books[side].tribute
	siege.take(w,north,1,pair,false)
	siege.clock=0.25
	siege.take(w,north,1,pair,false)
	check(treaty.occupied[1].school==side and north.accounts[link.GATES].silver==old*0.75,"occupation after breach")
	check(s.economy.books[side].silver==bank,"loot not credited at capture")
	siege.clock=1.25
	treaty.collect(w,north)
	treaty.collect(w,north)
	var first := floori(old*0.75/20.0)
	check(treaty.tribute[1]==first and s.economy.books[side].silver==bank+first,"one daily payment")
	var copy=Sim.Province.new(north.land,north.day)
	check(copy.restore(bytes_to_var(var_to_bytes(north.save_state()))),"balanced accounts in transit")
	check(copy.crossing.siege.settlement.tribute[1]==first,"tribute restored")
	var before := []
	for id in squad:
		var merits=s.all_people[id].merits
		before.append(merits.balance if merits!=null else 0)
	s.economy.earn(side,siege.unload(0,carrier,s))
	check(siege.unload(0,carrier,s)==0,"no double reward")
	for i in squad.size():
		check(s.all_people[squad[i]].merits.balance>before[i],"participant including reinforcement rewarded")
	siege.clock=10.25
	treaty.collect(w,north)
	check(treaty.occupied[1].is_empty() and treaty.tribute[1]+north.accounts[link.GATES].silver==old*0.75,"ten payments then release")
	check(s.economy.books[side].silver==bank+old*0.25+treaty.tribute[1],"shipment plus tribute")
	check(s.economy.books[side].tribute==village and s.economy.books[side].city_tribute==treaty.tribute[1],"separate village and city levies")
	var stock: Dictionary=siege.depots[0][side]
	stock.artifacts=Goods.Gear.empty()
	stock.artifacts[0]=1
	siege.issue_trophies(w,north)
	check(stock.artifacts[0]==0,"southern gear issued")

func council() -> void:
	var north=w.provinces[1]
	var link=w.crossing
	var siege=link.siege
	var treaty=siege.settlement
	var campaign=link.campaign
	var intel={"guards":3,"stores":[2000,0,0],"silver":0,"value":2000}
	campaign.reports[3]=[24,22,intel]
	var members=north.people.filter(func(p):return p.home==3 and p.role in ["Старейшина","Ученик"])
	for i in range(3,members.size()):
		campaign.rest[members[i].id]=3
	check(not campaign.send(north,3,"column") and not campaign.send(north,3,"raid"),"wait and reserve")
	campaign.rest.clear()
	check(campaign.send(north,3,"column") and campaign.jobs.size()==6,"reinforcements join")
	var ids=campaign.jobs.keys()
	var leader=north.people[ids[0]]
	var balance: int=north.accounts[3].silver
	w.society.treasuries[0]=1000
	siege.take(w,north,0,ids,false)
	siege.clock=0.25
	siege.take(w,north,0,ids,false)
	siege.clock=1.25
	treaty.collect(w,north)
	check(w.society.treasuries[0]==713 and north.accounts[3].silver==balance+37,"north receives 5 percent rounded down")
	north.accounts[3].silver+=siege.unload(1,leader.id,north)
	check(leader.merits>0 and north.accounts[3].silver==balance+287,"northern reward")
	var stock: Dictionary=siege.depots[1][3]
	var c=members[2].cultivation
	var manual: int=Sim.Cultivation.STAR
	c.manual_levels.fill(0)
	c.manual_levels[0]=1
	c.select_manual(0)
	stock.scrolls=Sim.Cultivation.empty_scrolls()
	stock.scrolls[manual]=1
	stock.artifacts=Goods.Gear.empty()
	stock.artifacts[0]=1
	Goods.teach_and_equip(stock,c)
	check(c.active_manual==manual and c.manual_levels[manual]==1 and stock.scrolls[manual]==0,"learn captured manual exactly once")
	check(stock.artifacts[0]==0 and c.gear.worn[0]>0,"real equipment")
	var qi: float=c.qi
	check(link.border.volley(c,0,20).is_empty() and c.qi==qi,"out of range")
	check(link.border.volley(c,0,8).has(85) and c.qi==qi-35,"trophy sword attacks and spends qi")
	check(link.border.volley(c,1,8).is_empty(),"no double volley")
	stock.scrolls[manual]=1
	Goods.teach_and_equip(stock,c)
	check(stock.scrolls[manual]==1,"known book retained")
	link.border.losses=[51,49]
	siege.clock=61
	treaty.update(w,north)
	check(treaty.council<0,"one side below threshold")
	link.border.losses[1]=50
	siege.clock=62
	check(treaty.update(w,north) and treaty.council==62,"both sides negotiate")
	w.elapsed=65*w.SECONDS_PER_DAY
	siege.clock=65
	check(not treaty.update(w,north) and not w.relations.hostile(17,1),"AI signs after negotiations")

func diplomacy() -> void:
	var s=w.society
	var link=w.crossing
	var north=w.provinces[1]
	var treaty=link.siege.settlement
	var rule=s.factions.rule
	w.hero=Sim.Cultivation.new(21,1.0,false)
	w.silver=3000
	w.hero_point=w.town.portals[0]
	s.factions.hero=0
	rule.act(w,"region_peace/1")
	check(w.relations.hostile(17,1),"non-ruler cannot end regional war")
	rule.act(w,"lead/0")
	link.repair("Герой",0)
	link.control.transfer(0,Sim.Town.SECT_NAME,0,0.0)
	link.siege.breach[0]=0.1
	link.siege.alarms[0]=3.0
	treaty.occupy(link.siege,1,F.BRANCHES,Sim.Town.SECT_NAME)
	check(link.campaign.send(north,3,"probe"),"launch enemy scout")
	var scout: int=link.campaign.jobs.keys()[0]
	link.front.intel_until=20
	rule.act(w,"region_peace/1")
	check(not w.relations.hostile(17,1) and w.relations.hostile(17,2),"only this regional pair makes peace")
	check(treaty.occupied[1].is_empty() and link.siege.breach[0]<0 and link.siege.alarms[0]<0,"occupation and siege cancelled")
	check(link.control.ends[0].region<0 and link.front.intel_until<0,"withdraw forces")
	check(rule.status(w).contains("Вечная Зима · мир"),"status visible")
	check(w.restore_state(bytes_to_var(var_to_bytes(w.save_state()))),"peace persisted with returning army")
	check(not w.relations.hostile(17,1),"peace survives load")
	north=w.provinces[1]
	var hostile_arrivals := []
	for day in range(1,29):
		north.advance(day,false)
		if north.crossing.passages.has(scout):
			hostile_arrivals.append(day)
	check(north.crossing.campaign.jobs.values().all(func(job):return job.kind=="civil") and hostile_arrivals.is_empty() and north.crossing.south_visits>0,"no hostile arrivals after peace")
