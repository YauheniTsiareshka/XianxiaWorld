extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Response = preload("res://border_response.gd")
const C = Sim.Cultivation
var sim := Sim.new()
var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		printerr("FAIL: ",why)
		failures+=1

func _initialize() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	evidence()
	check(sim.restore_state(initial),"reset for defence")
	relief()
	check(sim.restore_state(initial),"reset for spoils")
	spoils()
	check(sim.restore_state(initial),"reset for patrol")
	independent_patrol()
	if failures==0:
		print("PASS: witnesses, hearsay, warnings, detours, patrols, sect relief, treaties, bounties, cargo and treasury")
	quit(1 if failures else 0)

func evidence() -> void:
	var link := sim.crossing
	var s := sim.society
	var north: Sim.Province=sim.provinces[1]
	var response := link.border.response
	var point := link.RUIN
	var a := s.new_traveler(point+Vector2.RIGHT)
	var b := s.new_traveler(point+Vector2.RIGHT*6)
	s.add_person(a)
	s.add_person(b)
	s.treasuries[0]=4000
	response.incident(s,0,point,point,99)
	response.tick(sim,north,true)
	check(response.wanted.is_empty() and response.counts.reported==0,"no instant report")
	link.set_location(s,a,s.town.portals[0])
	s.now+=6
	response.tick(sim,north,true)
	check(response.counts.anonymous==1 and response.wanted.is_empty(),"body is not evidence of identity")
	response.incident(s,1,point,point,0)
	check(b.ring_warning>s.now,"eyewitness remembers")
	var c := s.new_traveler(point+Vector2.RIGHT*7)
	s.add_person(c)
	s.now+=6
	response.tick(sim,north,true)
	check(response.counts.rumours>0 and c.ring_warning>s.now,"nearby listener learns")
	link.set_location(s,c,s.town.portals[0])
	s.now+=6
	response.tick(sim,north,true)
	check(response.wanted.has(1) and s.treasuries[0]==4000-Response.REWARD,"one funded bounty")
	check(response.alert>s.now,"two distinct incidents raise alarm")
	var before := b.silver
	response.reward(sim,1,s.all_people.find(b))
	response.reward(sim,1,s.all_people.find(b))
	check(b.silver==before+Response.REWARD,"cannot claim twice")
	response.confirm(sim,north,2,c)
	response.tick(sim,north,false)
	check(response.alert==0 and response.wanted.is_empty() and s.treasuries[0]==4000-Response.REWARD,"peace releases only unpaid bounties")
	var path := PackedVector2Array([point,point+Vector2.DOWN*40])
	b.point=point+Vector2.UP*40
	var route := response.avoid(b,path,s.now)
	var prev := b.point
	for pt in route:
		check(Geometry2D.get_closest_point_to_segment(point,prev,pt).distance_to(point)>=Response.AVOID-0.1,"route outside danger")
		prev=pt
	check(route[-1]==path[-1] and response.avoid(b,path,b.ring_warning)==path,"preserve goal and forget warning")

func relief() -> void:
	var s := sim.society
	var link := sim.crossing
	var response := link.border.response
	for p in s.living:
		if p.paid_guard and p.home_city==0:
			p.managed=true
			p.task=&"idle"
	var courier := s.new_traveler(s.town.portals[0]+Vector2.DOWN*3)
	courier.home_city=0
	courier.managed=true
	courier.task=&"idle"
	s.add_person(courier)
	check(Response.team_size(50)==10 and Response.team_size(6)==2,"relief scales with actual available fighters")
	response.dispatch(sim)
	check(response.counts.requests==1 and response.counts.guards>0,"lord dispatches patrol and envoy")
	for id in response.duty:
		var job: Dictionary=response.duty[id]
		link.set_location(s,s.all_people[id],job.post)
		if job.role==Response.WATCH:
			check(job.post.distance_to(Sim.Town.NORTH_GATE)<10,"city guards stay at the gate")
		elif job.role==Response.ENVOY:
			check(not s.all_people[id].paid_guard,"courier does not drain guard roster")
	response.patrol(sim,true)
	check(response.counts.accepted==1 and response.counts.disciples>0,"envoy reaches friendly sect")
	for id in response.duty:
		if response.duty[id].role==Response.SWEEP:
			link.set_location(s,s.all_people[id],response.duty[id].post)
	response.patrol(sim,true)
	check(response.counts.sweeps==response.counts.disciples,"deployment counted at ruins")
	response.patrol(sim,false)
	for id in response.duty:
		check(s.all_people[id].task==Response.BACK,"recall on peace")

func spoils() -> void:
	sim.elapsed=7.1*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	var link := sim.crossing
	var north: Sim.Province=sim.provinces[1]
	var id: int=link.explorers.keys()[0]
	var p:=north.people[id]
	var response := link.border.response
	var s := sim.society
	var point:=north.position(p,7.1)
	var body := s.add_remains(point,"Тест",321,C.empty_scrolls(),C.empty_scrolls(),PackedInt32Array([1]),PackedInt32Array([2,0,0,0]))
	var before: int=north.accounts[p.home].silver
	response.loot.seize(s,id,body)
	response.loot.seize(s,id,body)
	check(response.loot.taken==1 and not s.has_loot(body) and before==north.accounts[p.home].silver,"loot in transit, corpse emptied once")
	var snapshot := var_to_bytes(sim.save_state())
	response.loot.home(north,p)
	response.loot.home(north,p)
	check(north.accounts[p.home].silver==before+321 and response.loot.depot.herbs[0]==2,"deposit once")
	check(sim.restore_state(bytes_to_var(snapshot)),"pack reloads")
	s=sim.society
	link=sim.crossing
	north=sim.provinces[1]
	response=link.border.response
	sim.hero=C.new(20)
	sim.hero_point=point+Vector2.DOWN*2
	s.factions.hero=0
	var money := sim.silver
	var herbs := sim.herbs[0]
	s.treasuries[0]=4000
	response.confirm(sim,north,id,s.living[0])
	link.border.hero_damage(sim,north,id,10000000)
	check(response.loot.recovered==1 and response.loot.packs.is_empty(),"intercept before delivery")
	check(sim.silver==money+321+Response.REWARD and sim.herbs[0]==herbs+2,"hero recovers cargo and earns bounty")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"claimed bounty and northern death reload")

func independent_patrol() -> void:
	var link := sim.crossing
	var s := sim.society
	var response := link.border.response
	response.scout(sim)
	check(response.counts.patrols==1 and response.counts.requests==0,"sect sends own scout")
	for id in response.duty.keys():
		var p := s.all_people[id]
		var d: Dictionary=response.duty[id]
		check(d.role==Response.SWEEP and not p.paid_guard,"actual sect member")
		link.set_location(s,p,d.post)
		p.ring_warning=s.now+s.DAY
		response.patrol(sim,true)
		check(d.danger and response.counts.reinforced==0,"no instant reinforcements")
		response.recall(s,p,d)
		link.set_location(s,p,d.post)
		response.patrol(sim,true)
		check(response.counts.scout_reports==1 and response.counts.reinforced==1,"report reaches the council")
