extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Routes = preload("res://ancient_routes.gd")
const Siege = preload("res://city_siege.gd")
var failures := 0

func check(ok: bool,reason: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: ",reason)

func _initialize() -> void:
	routing()
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	ledger(sim)
	rally(sim)
	treasury(sim)
	column(sim)
	if failures==0:
		print("PASS: daily exits, permanent roster, shelter, camp, defence, treasury, loss, delivery and save in transit")
	quit(1 if failures else 0)

func routing() -> void:
	check(Routes.select_exit(17,0).point==Routes.WINTER_EXIT and Routes.select_exit(1,1).point==Routes.CRANE_EXIT,"one foreign destination")
	var exits := [{"region":17}]
	check(Routes.select_exit(17,0,exits).is_empty(),"no self loop")
	for i in 4:
		exits.append({"region":i})
		var previous := -1
		var seen := {}
		for day in 300:
			var dest: int=Routes.select_exit(17,day,exits).region
			check(dest!=17 and (i==0 or previous!=dest) and dest==Routes.select_exit(17,day,exits).region,"stable daily route")
			previous=dest
			seen[dest]=true
		check(seen.size()==i+1,"all exits reachable")

func ledger(sim) -> void:
	var province=Sim.Province.new(sim.provinces[1].land,0)
	var siege=province.crossing.siege
	var school: int=province.people[85].home
	siege.take(sim,province,0,[85,86],false)
	siege.clock=0.25
	siege.take(sim,province,0,[85,86],false)
	var recovered: int=siege.unload(1,85)
	check(recovered>0,"northern raiders have silver to deliver")
	province.accounts[school].silver+=recovered
	sim.society.treasuries[0]+=recovered
	var id: int=sim.society.all_people.find(sim.society.sect.members["Су Жун"])
	siege.take(sim,province,1,[id,id+1],false)
	siege.clock=0.50
	siege.take(sim,province,1,[id,id+1],false)
	check(siege.unload(0,id)>0,"northern treasury paid the attackers")
	var saved=bytes_to_var(var_to_bytes(province.save_state()))
	check(Sim.Province.new(province.land,0).restore(saved),"both directions of treasury flow survive reload")
	saved.accounts[school].silver+=1
	check(not Sim.Province.new(province.land,0).restore(saved),"reject an unaccounted silver coin")

func rally(sim) -> void:
	var s=sim.society
	var north=sim.provinces[1]
	var response=sim.crossing.border.response
	var siege=Siege.new()
	siege.roster(0,6,[2,3,4,5,6])
	siege.roster(0,6,[6,2,3,4,5])
	check(siege.squads[0][6]==[2,3,4,5],"stable roster")
	siege.roster(0,6,[6,2,3,4])
	check(siege.squads[0][6]==[2,3,4,6] and siege.stats.replacements[0]==1,"fill vacancy")
	var citizen=s.new_traveler(Sim.Town.NORTH_GATE+Vector2.DOWN*5)
	citizen.home_city=0
	citizen.task=&"idle"
	s.add_person(citizen)
	var id: int=s.all_people.find(citizen)
	siege.clock=sim.elapsed/sim.SECONDS_PER_DAY
	siege.warn(sim,north,0)
	siege.warn(sim,north,0)
	response.city_alert=siege.alarms[0]*s.DAY
	s.update_raid_alarms()
	check(s.raid_alarm_gates[0]>=0 and siege.stats.warnings[0]==1,"one alert and guards mobilised")
	check(response.duty.has(id) and citizen.task==response.EVAC,"civilian goes to shelter")
	response.patrol(sim,false)
	response.city_alert=0
	s.update_raid_alarms()
	check(citizen.task==&"idle" and not response.duty.has(id) and s.raid_alarm_gates[0]<0,"peace ends evacuation")
	var gate: int=sim.crossing.GATES
	var resident=north.people.filter(func(p):return Siege.shelter(p,gate))[0]
	sim.crossing.siege.clock=siege.clock
	sim.crossing.siege.warn(sim,north,1)
	var at: Vector2=north.land.sites[gate].point
	check(north.position(resident,siege.clock+0.2).distance_to(at)>45 and north.position(resident,siege.clock+0.6).distance_to(at)<10,"shelter and return")

func treasury(sim) -> void:
	var siege=Siege.new()
	var s=sim.society
	var north=sim.provinces[1]
	siege.vault=s.raid_objective(0,"treasury")
	var guard=s.new_traveler(siege.vault+Vector2.DOWN*2)
	guard.paid_guard=true
	guard.room=-1
	check(siege.can_defend(s,guard),"active guard blocks looting")
	guard.room=s.LORD_HOUSES[0]
	check(not siege.can_defend(s,guard),"no invulnerable indoor defender")
	var before: int=s.treasuries[0]
	s.treasuries[0]=1003
	siege.take(sim,north,0,[85],false)
	check(siege.breach[0]<0,"no solo robbery")
	siege.take(sim,north,0,[85,86],false)
	siege.clock=0.24
	siege.take(sim,north,0,[85,86],true)
	siege.clock=0.25
	siege.take(sim,north,0,[85,86],false)
	check(s.treasuries[0]==1003,"defender resets hold time")
	siege.clock=0.50
	siege.take(sim,north,0,[85,86],false)
	siege.clock=2
	siege.take(sim,north,0,[86,85],false)
	check(s.treasuries[0]==753 and siege.cargo[1].get(85)==250 and siege.breach[0]<0,"quarter taken once")
	var body := {"silver":21}
	siege.drop(1,85,body)
	siege.drop(1,85,body)
	check(body.silver==271 and siege.unload(1,85)==0 and siege.stats.lost[0]==250,"no duplication on death")
	s.treasuries[0]=before

func column(sim) -> void:
	var link=sim.crossing
	var north=sim.provinces[1]
	var siege=link.siege
	var s=sim.society
	var gate: int=link.GATES
	var side: int=Sim.Town.Roster.BRANCHES
	var squad := []
	link.repair("Герой",0)
	link.control.transfer(0,Sim.Town.SECT_NAME,0,0.0)
	for p in s.sect.members.values():
		if not link.border.response.ready(p):
			continue
		var id: int=s.all_people.find(p)
		if link.invade(sim,p,id,side,"column"):
			squad.append(id)
		if squad.size()==2:
			break
	check(squad.size()==2,"attackers available")
	if squad.size()<2:
		return
	siege.update(sim,north,true)
	siege.update(sim,north,true)
	check(siege.stats.camp_visits[1]==2 and siege.camps[1]>7,"one camp stop per soldier")
	for day in [2,3]:
		sim.elapsed+=sim.SECONDS_PER_DAY*(2 if day==2 else 1)
		for id in squad:
			link.step_visitor(sim,id,day,null)
	var guards := []
	for p in north.people:
		if p.home==gate and p.role in ["Лорд","Стражник"]:
			guards.append([p,p.role])
			p.role="Житель"
	north.accounts[gate].silver=4000
	siege.update(sim,north,true)
	sim.elapsed+=0.26*sim.SECONDS_PER_DAY
	siege.update(sim,north,true)
	for g in guards:
		g[0].role=g[1]
	check(north.accounts[gate].silver==3000 and siege.stats.stolen[1]==1000,"two healthy visitors seized city treasury")
	var snapshot: Dictionary=bytes_to_var(var_to_bytes(link.save_state()))
	var copy=Sim.Province.new(north.land,3)
	check(copy.crossing.restore(snapshot,copy) and copy.crossing.siege.cargo==siege.cargo,"save carried treasure")
	snapshot.siege.stats.stolen[1]+=1
	check(not Siege.new().restore(snapshot.siege,north),"reject invented loot")
	var before: int=s.economy.books[side].silver
	sim.elapsed+=2*sim.SECONDS_PER_DAY
	for id in squad:
		link.step_visitor(sim,id,5,null)
		link.set_location(s,s.all_people[id],Sim.Town.Roster.court(side))
		link.step_visitor(sim,id,5,null)
	check(s.economy.books[side].silver==before+1000 and siege.stats.banked[1]==1000 and siege.cargo[0].is_empty(),"delivery to home sect")
