extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Council = preload("res://sect_council.gd")
const F = preload("res://regional_factions.gd")
const Seals = preload("res://formation_control.gd")
var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: ",why)

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	posts()
	column(sim)
	check(sim.restore_state(initial),"clean start")
	vacancy(sim)
	check(sim.restore_state(initial),"clean start for the north")
	northern(sim)
	if failures==0:
		print("PASS: coalition, garrison, readiness, outposts, reports, succession, deep expeditions")
	quit(int(failures!=0))

func posts() -> void:
	var c := Seals.new()
	c.transfer(0,"Союз",0,1.0)
	check(c.unsafe(1) and not c.unsafe(0),"civilian checks both seals")
	c.contest(0,[{"Союз":15},{}],1.0)
	c.contest(0,[{"Союз":15},{}],2.0)
	check(c.cover(0,0,9)==500 and c.cover(0,1,1)==0 and c.cover(0,0,10)==0,"outpost benefits local side in range")
	var copy := Seals.new()
	check(copy.restore(bytes_to_var(var_to_bytes(c.save_state()))),"outpost save")
	copy.contest(0,[{},{}],9.5)
	check(copy.posts[0],"eight days of relief")
	copy.contest(0,[{},{}],10.0)
	check(copy.ends[0].region==-1 and not copy.posts[0],"post expires")
	c.contest(0,[{"Союз":15},{"Север":17}],2.1)
	check(c.unsafe(0) and c.unsafe(1),"contested seal")
	c.contest(0,[{},{"Север":17}],3.0)
	c.contest(0,[{},{"Север":17}],3.25)
	check(c.ends[0].region==1 and not c.posts[0],"enemy cannot inherit outpost")

func column(sim) -> void:
	var s=sim.society
	var link=sim.crossing
	var patrol=link.border.response
	var su=s.sect.members["Су Жун"]
	su.cultivation.qi=su.cultivation.max_qi()*0.79
	check(not patrol.ready(su),"below threshold")
	su.cultivation.qi=su.cultivation.max_qi()*0.8
	check(patrol.ready(su),"ready at threshold")
	link.repair("Герой",0)
	link.control.transfer(0,F.NAMES[F.BRANCHES],0,0.0)
	link.control.transfer(1,F.NAMES[F.BRANCHES],0,0.0)
	patrol.coalition(sim)
	check(patrol.counts.joint==1 and patrol.duty.size()>=3,"several schools contribute")
	var n:int=patrol.duty.size()
	for id in patrol.duty:
		var p=s.all_people[id]
		link.set_location(s,p,patrol.duty[id].post)
		patrol.duty[id].arrived=true
		p.hurt_at=-200
		p.strike_at=-200
	link.front.plan(sim,true)
	check(link.visitors.size()==1 and patrol.duty.size()>=n-1,"one scout, reserve at home")
	if link.visitors.is_empty():
		return
	var scout:int=link.visitors.keys()[0]
	var r=s.all_people[scout]
	var job: Dictionary=link.visitors[scout]
	sim.elapsed+=2*sim.SECONDS_PER_DAY
	link.step_visitor(sim,scout,2,null)
	sim.elapsed+=sim.SECONDS_PER_DAY
	link.step_visitor(sim,scout,3,null)
	check(job.has("observed") and link.front.stats.reports==0 and r.point.distance_to(link.north_gate)<70,"observed, report not yet delivered")
	var copy=link.front.get_script().new()
	check(copy.restore(link.front.save_state()),"front save")
	sim.elapsed+=2*sim.SECONDS_PER_DAY+1
	link.step_visitor(sim,scout,5,null)
	check(r.task==link.HOME and link.front.stats.reports==0,"must reach court")
	link.set_location(s,r,Sim.Town.Roster.court(job.school))
	link.step_visitor(sim,scout,5,null)
	check(link.front.stats.reports==1,"report reaches alliance")
	link.front.plan(sim,true)
	if link.front.stats.columns==0:
		check(link.front.gathering(5),"rally when the full force is not present")
		sim.elapsed+=link.front.ASSEMBLY_DAYS*sim.SECONDS_PER_DAY
		link.front.plan(sim,true)
	check(link.front.stats.columns==1 and link.visitors.size()>=2 and not patrol.duty.is_empty(),"armed group leaves guard")

func vacancy(sim) -> void:
	var s=sim.society
	var pupil
	for p in s.living.duplicate():
		if F.of(p)!=F.BRANCHES:
			continue
		if p.office==&"elder":
			s.damage_person(p,1.0e8)
		elif p.office==&"disciple":
			pupil=p
	if pupil==null:
		check(false,"pupil exists")
		return
	pupil.cultivation=Sim.Cultivation.new(11,1.0,false)
	pupil.merits.earned=29
	pupil.task=&"sect"
	sim.crossing.set_location(s,pupil,Sim.Town.SECT_COURT)
	Council.meet(s,F.BRANCHES,7,null)
	check(pupil.office==&"disciple","seniority required")
	pupil.merits.earned=30
	Council.meet(s,F.BRANCHES,8,null)
	check(pupil.office==&"elder","emergency succession")

func northern(sim) -> void:
	var north=sim.provinces[1]
	var link=sim.crossing
	var wing=link.campaign
	link.repair("Герой",0)
	link.control.transfer(0,north.land.sites[3].name,1,0.0)
	check(wing.send(north,3,"probe"),"northern scout")
	var id:int=wing.jobs.keys()[0]
	var job: Dictionary=wing.jobs[id]
	link.arrive(north,id,job.walk)
	check(link.guest_point(id,job.walk+link.Routes.MARCH+1).distance_to(Sim.Town.NORTH_GATE)<70,"reconnoitres the city")
	job.observed=21
	wing.returned(north,id)
	link.explorers.erase(id)
	link.passages.erase(id)
	check(wing.reports.has(3) and wing.send(north,3,"column") and not wing.reports.has(3),"one report one column")
	check(wing.jobs.size()==3,"danger determines escort")
