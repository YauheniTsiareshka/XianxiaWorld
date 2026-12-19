extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Siege = preload("res://city_siege.gd")
const Goods = Siege.Goods
var failed := false

func check(ok: bool,reason: String) -> void:
	if not ok:
		failed=true
		printerr("FAIL: ",reason)

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	spatial(sim)
	check(sim.restore_state(initial),"reset for defence")
	lord(sim)
	check(sim.restore_state(initial),"reset for raid")
	loot(sim)
	check(sim.restore_state(initial),"reset for reinforcements")
	waves(sim)
	if not failed:
		print("PASS: visitor limits, local search, lord sortie and recall, scout reports, reserves, city stores and recovery")
	quit(int(failed))

func spatial(sim) -> void:
	var s=sim.society
	var center := Vector2(25328,85584)
	for offset in [Vector2(-8,-8),Vector2(-7.9,0),Vector2(7.99,0),Vector2(8,0),Vector2(16.1,0)]:
		var p=s.new_traveler(center+offset)
		s.add_person(p)
	s.index_gate_traffic()
	for at in [center,center-Vector2(0.5,0.5),Sim.Town.NORTH_GATE]:
		for reach in [1.0,8.0,8.01,17.0,85.0]:
			var seen=s.nearby_bodies(at,Vector2.ONE*reach)
			var exact=s.living.filter(func(p):return absf(p.point.x-at.x)<reach and absf(p.point.y-at.y)<reach)
			check(seen.size()==exact.size() and exact.all(func(p):return p in seen),"grid matches full scan")
	var city := 1
	var people=s.living.filter(func(p):return p.home_city==city)
	var limit: int=ceili(people.size()*0.1)
	check(limit>0 and s.guest_slot(city),"initial slot")
	for i in limit:
		people[i].task=&"visit_home" if i%2 else &"visit_white"
	check(not s.guest_slot(city),"count outbound and returning guests")
	people[0].task=&"merchant"
	check(s.guest_slot(city),"commercial journey not capped")

func lord(sim) -> void:
	var s=sim.society
	var lord=s.office_holder(0,&"lord")
	var link=sim.crossing
	var north=sim.provinces[1]
	var response=link.border.response
	var siege=link.siege
	var original=lord.task
	var managed=lord.managed
	siege.clock=sim.elapsed/sim.SECONDS_PER_DAY
	siege.warn(sim,north,0)
	response.city_alert=siege.alarms[0]*s.DAY
	check(lord.task==response.DEFEND and lord.managed and not lord.meditating,"lord answered the alarm")
	for i in 45:
		s.move_person(lord,0.25)
	lord.room=s.town.building_at(lord.point,0.0)
	check(siege.can_defend(s,lord),"lord reached the treasury outside")
	var copy=Sim.new()
	copy.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	check(copy.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"save while lord is on duty")
	for i in 50:
		response.patrol(sim,false)
		s.move_person(lord,0.25)
	check(lord.task==original and lord.managed==managed and lord.point.distance_to(s.office_position(lord.home_room))<1,"lord returned to office")

func loot(sim) -> void:
	var s=sim.society
	var north=sim.provinces[1]
	var siege=sim.crossing.siege
	var stock=s.market.stock[0]
	stock.fill(0)
	stock[0]=-1
	stock[4]=1
	s.smithies.shelf[0].fill(0)
	s.smithies.shelf[0][0]=1
	s.specialties.stock[0].fill(0)
	s.specialties.stock[0][0]=1
	s.mines.stock[0].fill(0)
	s.treasuries[0]=0
	var quote=Goods.survey(s,north,0)
	check(quote.stores==[100,180,10] and quote.value==290 and stock[4]==1,"survey is read only")
	siege.take(sim,north,0,[85,86],false)
	siege.clock=0.25
	siege.take(sim,north,0,[85,86],false)
	check(stock[0]==-1 and stock[4]==0 and s.smithies.shelf[0][0]==0 and s.specialties.stock[0][0]==0,"real finite stock from all stores")
	check(siege.stats.goods[0]==290 and siege.stats.stolen[0]==0 and siege.cargo[1].has(85),"item-only raid")
	var body={"silver":0}
	siege.drop(1,85,body)
	siege.drop(1,85,body)
	check(body.get("medicines",[0])[0]==1 and body.get("artifacts",[0])[0]==1 and body.get("wares",[0])[0]==1 and siege.stats.abandoned[0]==290,"all goods on body once")
	var gate: int=sim.crossing.GATES
	north.accounts[gate].pills=1
	north.accounts[gate].crafted[0]=1
	var id: int=s.all_people.find(s.sect.members["Су Жун"])
	var book=s.economy.books[Sim.Town.Roster.BRANCHES]
	var old: int=book.pills[0]
	siege.take(sim,north,1,[id,id+1],false)
	siege.clock=0.5
	siege.take(sim,north,1,[id,id+1],false)
	check(north.accounts[gate].pills==0 and north.accounts[gate].crafted[0]==0 and book.pills[0]==old,"northern goods in transit")
	check(siege.unload(0,id,s)>0 and siege.unload(0,id,s)==0 and book.pills[0]==old+1 and siege.stats.received[1]==siege.stats.goods[1],"shipment delivered exactly once")

func waves(sim) -> void:
	var link=sim.crossing
	var army=link.campaign
	var north=sim.provinces[1]
	var intel={"guards":3,"stores":[0,0,0],"silver":0,"value":0}
	army.reports[3]=[24,22,intel]
	check(not army.send(north,3,"column") and army.jobs.is_empty(),"no assault on empty stores")
	intel.value=1500
	check(army.send(north,3,"column") and army.jobs.size()==6,"rich target draws three groups")
	var units=link.siege.events.back()[3]
	check(units[0].size()==2 and units[1].size()==2 and units[2].size()==2,"distinct vanguard, second unit, reserve")
	var first: int=units[0][0]
	var last: int=units[2][0]
	var arrival: int=army.jobs[first].walk
	for id in army.jobs:
		link.arrive(north,id,arrival)
	var t: int=arrival+link.Routes.MARCH
	check(link.guest_point(first,t+1.01).distance_to(link.siege.vault)<6 and link.guest_point(last,t+1.01).distance_to(link.siege.vault)>100,"reserve still on approach")
	check(link.guest_point(last,t+1.72).distance_to(link.siege.vault)<6,"reserve joins in time")
