extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Seals = preload("res://formation_control.gd")
var failures := 0

func check(ok: bool,why: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: ",why)

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	control()
	northern(sim)
	crossing(sim)
	if failures==0:
		print("PASS: recruitment, physical patrols, reports, missing disciples, elder relief, both seals, peace and return")
	quit(1 if failures else 0)

func control() -> void:
	var seals := Seals.new()
	var a := [{"Журавль":23},{}]
	var b := [{},{"Зима":25}]
	seals.contest(0,a,1.0)
	seals.contest(0,a,1.24)
	check(seals.ends[0].region==-1,"no instant capture")
	seals.contest(0,[a[0],b[1]],1.25)
	seals.contest(0,a,1.5)
	check(seals.ends[0].region==-1,"contested time does not count")
	seals.contest(0,a,1.75)
	seals.contest(1,b,1.75)
	seals.contest(1,b,2.0)
	check(seals.ends[0].region==0 and seals.ends[1].region==1,"independent ownership")
	seals.contest(0,b,2.0)
	var copy := Seals.new()
	check(copy.restore(bytes_to_var(var_to_bytes(seals.save_state()))),"save a contested handover")
	copy.contest(0,b,2.25)
	check(copy.ends[0].region==1 and copy.changes.size()==3,"recapture")
	copy.contest(0,[{},{}],7.24)
	check(copy.ends[0].region==1,"relief window")
	copy.contest(0,[{},{}],7.25)
	check(copy.ends[0].region==-1,"abandoned ring neutral")
	var corrupt := copy.save_state()
	corrupt.changes[0][2]="Подмена"
	check(not Seals.new().restore(corrupt),"reject false ownership chain")

func northern(sim) -> void:
	var north:=Sim.Province.new(sim.provinces[1].land,0)
	var link:=north.crossing
	var army:=link.campaign
	var p: Dictionary=north.people.filter(func(r): return r.home==link.GATES and r.role=="Житель")[0]
	p.cultivation.hp=0
	north.kill(p)
	north.advance(3)
	check(army.recruits.size()==1 and north.population==north.people.size()-1,"volunteer replaces traveller without spawning anyone")
	var id: int=army.recruits.keys()[0]
	check(north.people[id].home!=link.GATES,"volunteer retains home")
	north.advance(10)
	check(not army.jobs.is_empty(),"active patrols")
	var scout := -1
	for actor in army.jobs:
		if army.jobs[actor].kind=="scout":
			scout=actor
	if scout<0:
		check(false,"scout available")
		return
	var job: Dictionary=army.jobs[scout]
	var arrival: int=job.depart+job.walk
	var deadline: int=arrival+job.stay+job.walk+1+link.Routes.MARCH+2
	check(north.position(north.people[scout],job.depart).distance_to(job.origin)<4,"departs own school")
	north.advance(arrival)
	check(link.border.abroad[1].has(scout) and not north.ecology.trips.has(scout),"no second job")
	check(link.guest_point(scout,arrival).distance_to(link.RUIN)>18,"reconnaissance outside ring")
	link.border.death(1,scout)
	link.explorers.erase(scout)
	link.passages.erase(scout)
	north.people[scout].cultivation.hp=0
	north.kill(north.people[scout])
	north.advance(deadline-1)
	check(army.counts.missing==0,"no instantaneous death report")
	north.advance(deadline+6)
	check(army.counts.missing==1 and army.counts.raids>0,"overdue scout prompts expedition")
	var copy := Sim.Province.new(north.land,north.day)
	check(copy.restore(bytes_to_var(var_to_bytes(north.save_state()))) and copy.save_state()==north.save_state(),"preserve assignments and cooldowns")
	var other := Sim.Province.new(north.land,0)
	other.advance(30,false)
	check(other.crossing.campaign.counts.scouts==0 and other.crossing.campaign.counts.wards==0,"no armed missions at peace")
	var wing:=other.crossing.campaign
	var school:=3
	check(wing.send(other,school,"scout"),"second patrol")
	var actor: int=wing.jobs.keys()[0]
	wing.jobs[actor].threat=22
	check(wing.alarms.is_empty(),"report carried home")
	wing.returned(other,actor)
	check(wing.alarms.get(school)==22 and wing.counts.reports==1,"survivor reports actual level")

func crossing(sim) -> void:
	var link=sim.crossing
	var s=sim.society
	var p=s.sect.members["Су Жун"]
	var id: int=s.all_people.find(p)
	var side: int=Sim.Town.Roster.BRANCHES
	link.repair("Герой",0)
	link.set_location(s,p,link.RUIN)
	link.control.transfer(0,p.faction,0,0.0)
	check(link.invade(sim,p,id,side),"expedition through controlled ring")
	check(p.point.distance_to(link.Routes.WINTER_EXIT)<5 and link.border.abroad[0].has(id),"arrive in winter")
	sim.elapsed+=link.Routes.MARCH*sim.SECONDS_PER_DAY
	link.step_visitor(sim,id,2,null)
	link.control.tick(sim,sim.provinces[1],link,true)
	sim.elapsed+=160
	link.control.tick(sim,sim.provinces[1],link,true)
	check(link.control.ends[1].region==0,"take the other ring")
	link.step_visitor(sim,id,5,null)
	check(p.task==link.HOME and p.point.distance_to(link.Routes.CRANE_EXIT)<5,"return to the temple")
	link.set_location(s,p,Sim.Town.SECT_COURT)
	link.step_visitor(sim,id,6,null)
	check(p.task==&"sect" and link.border.totals[0].home==1,"return to sect, not city")
	sim.elapsed+=10
	link.control.tick(sim,sim.provinces[1],link,false)
	check(link.control.ends[0].region==-1 and link.control.ends[1].region==-1,"peace ends occupation")
