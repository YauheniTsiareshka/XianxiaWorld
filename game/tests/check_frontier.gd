extends "res://tests/check_hundred_days.gd"

const Atlas=preload("res://winter_view.gd")
const View=preload("res://world_view.gd")

func run() -> void:
	var world: Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var m:=sim.migration
	var growth:=m.growth
	var gangs:=m.gangs
	# The detailed region keeps its own NPCs. New housing must not alter
	# the shared city roster or create a copy of an existing outlaw.
	var s:=sim.society
	var initial_capacity:int=s.CAPACITIES[0]
	growth.areas[17].materials=growth.COST+growth.FOUND
	growth.expand(sim,17,0,5)
	check(s.capacity[0]==initial_capacity+5 and s.CAPACITIES[0]==initial_capacity,"instance-only capacity")
	growth.areas[17].refused=3
	check(growth.settle(sim,m,17,m.passenger(17,0)),"found near a Crane city")
	var hamlet:Dictionary=growth.areas[17].villages[0]
	check(sim.is_regional_land(hamlet.point) and sim.town.city_at(hamlet.point)<0,"build on dry ground")
	hamlet.stock=20
	hamlet.next=0
	var market:=sim.market
	var old:int=market.herb_stock[hamlet.home][hamlet.product]
	growth.work(sim,m,17,hamlet,0)
	var received:int=market.herb_stock[hamlet.home][hamlet.product]-old
	check(received>0 and received<=6 and received+hamlet.stock==21,"stock conservation in detailed region")
	var camp:=s.forest_camp(0)
	var outlaw:=s.new_traveler(camp)
	outlaw.silver=0
	s.add_person(outlaw)
	var band:={"name":"Тест","members":[],"raid_city":-1,"camp":camp,"last_raid":-10*s.DAY,"split_rule":0}
	s.bands.append(band)
	s.add_bandit(outlaw,band)
	var living:=s.living.size()
	for d in range(5,501,5):
		gangs.crane(s,d)
		if band.members.is_empty():break
	check(gangs.stats.crane_left==1 and outlaw.task==&"arrival" and s.living.size()==living and outlaw.faction==&"","route a former outlaw to the city")
	var area: Dictionary=growth.areas[1]
	var north: Sim.Province=sim.provinces[1]
	var initial:=north.free_beds()
	growth.expand(sim,1,0,4)
	check(area.extra.is_empty(),"no construction on credit")
	area.materials=growth.FOUND+growth.COST
	growth.expand(sim,1,0,4)
	check(growth.apply(sim.society,sim.provinces) and north.free_beds()==initial+4,"actual housing")
	for i in 3:
		check(not growth.settle(sim,m,1,m.passenger(1,0)),"wait for demand")
	for i in growth.STEP:
		check(growth.settle(sim,m,1,m.passenger(1,0)),"settle new village")
	var village: Dictionary=area.villages[0]
	check(area.materials==0 and growth.inside(1,village.point) and growth.population(1)==8,"paid for a site on land")
	check(not growth.settle(sim,m,1,m.passenger(1,0)),"no overbooking")
	village.stock=16
	village.works=80
	growth.work(sim,m,1,village,0)
	check(village.level==2 and village.guard>0 and village.stock==6,"labour and goods spent exactly once")
	# A strong ambush can take at most one actual delivery.
	for i in 6:
		var p:=m.passenger(1,0)
		p.rank=9
		gangs.join(m,1,p)
	var g: Dictionary=m.bands[1][0]
	g.phase="ambush"
	g.target=0
	g.due=0
	var stock=north.accounts[village.home].stock
	stock[village.product]=180
	village.stock=12
	village.next=0
	growth.work(sim,m,1,village,0)
	check(g.phase=="ambush" and g.spoils==0 and village.stock==14,"no phantom cargo when store full")
	stock[village.product]=0
	village.next=0
	growth.work(sim,m,1,village,0)
	check(g.phase=="return" and g.spoils==6 and village.stock==10 and stock[village.product]==0,"no duplicated stolen goods")
	gangs.elect(g)
	var state:=m.save_state()
	var loaded:=Sim.Migration.new()
	loaded.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	check(loaded.restore(state,0) and loaded.save_state()==state,"save and load on the return journey")
	var damaged:=state.duplicate(true)
	damaged.bands[1][0].members[0].key=village.members[0].key
	check(not loaded.restore(damaged,0),"cannot be a resident and outlaw simultaneously")
	damaged=state.duplicate(true)
	damaged.bands[1][0].leader=-1
	check(not loaded.restore(damaged,0),"invalid leader")
	var atlas:=Atlas.new()
	root.add_child(atlas)
	atlas.size=Vector2(1280,720)
	atlas.bind(north,area.villages,m.bands[1])
	atlas.sync(village.point,24,0)
	await process_frame
	atlas.toggle()
	await process_frame
	check(atlas.closest(atlas.project(village.point))==village and atlas.frontier_info(g).contains("главарь"),"interactive village and camp")
	atlas.queue_free()
	m.day=g.due
	gangs.daily(sim,m,1)
	check(g.phase=="camp" and g.spoils==0 and g.supplies==6,"bring loot back")
	var former: int=g.leader
	for p in g.members:
		if p.key==former:p.born=-600000
	gangs.daily(sim,m,1)
	check(gangs.stats.old_age==1 and g.leader!=former,"new leader")
	var member_count:int=g.members.size()
	for p in g.members:p.wound=0
	g.supplies=0
	m.day=9+g.id%3
	var before:=north.population
	gangs.daily(sim,m,1)
	check(north.population==before+1 and g.members.size()==member_count-1 and gangs.stats.left==1,"one former bandit fills one vacancy")
	check(gangs.stats.joined==m.outlaws(1)+gangs.stats.left+gangs.stats.old_age+gangs.stats.deaths,"population conserved")
	if not failed:print("PASS: village, housing, labour, ambush, leadership, resettlement, restore and atlas")
	quit(int(failed))
