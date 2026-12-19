extends "res://tests/check_hundred_days.gd"

const X=preload("res://spirit_expeditions.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s:=sim.society
	var x:=s.expeditions
	var life:=x.lives
	var r:=life.ranges
	var war:=r.war
	var logbook:=[]
	war.action.connect(func(evt,row):logbook.append([evt,row]))
	x.grow_litters(4)
	life.day=4
	s.last_day=4
	var a:Dictionary=life.free[1]
	var g:Dictionary=r.grounds[0]
	a.beast.spirit=a.beast.FINAL
	a.beast.hunts=12
	r.sunrise(s,life.free,4)
	var helper:Dictionary=life.free[2]
	helper.point=g.point+Vector2.RIGHT
	helper.beast.hunts=1
	s.last_day=11
	life.day=11
	r.sunrise(s,life.free,11)
	check(g.lord and g.pack==[2],"lord recruits a hunter but not a cub")
	var patrols:=x.patrols
	var events:=[]
	patrols.event.connect(func(kind,row):events.append([kind,row]))
	var witness=s.living[0]
	witness.cultivation=Sim.Cultivation.new(1)
	witness.point=g.point+Vector2.DOWN
	witness.task=&"gather"
	s.now=6601.0
	patrols.sense(s,0,g,witness)
	patrols.sense(s,0,g,witness)
	check(patrols.fleeing.has(witness.social_id) and events.filter(func(e):return e[0]=="flee").size()==1,"weak NPC flees once")
	check(patrols.known(0,0,11)==0,"report stays with witness")
	patrols.arrive(s,witness,0)
	check(patrols.known(0,0,11)==12 and patrols.known(1,0,11)==0,"city learns locally")
	patrols.depart(witness,0)
	var snapshot:=patrols.save_state()
	var loaded:=X.new()
	check(loaded.patrols.restore(snapshot,s,x) and loaded.patrols.save_state()==snapshot,"warning survives save")
	patrols.arrive(s,witness,1)
	check(patrols.known(1,0,20)==12 and patrols.known(1,0,21)==0,"rumour transported and expires")
	sim.hero=Sim.Cultivation.new(1)
	sim.hero_point=g.point
	check(x.status(sim).contains("Лучше отступить"),"hero sees danger")
	var members:=s.living.filter(func(p):return p.office==&"disciple")
	var leader=members[0]
	var side:=patrols.side_of(leader)
	var ally=members.filter(func(p):return p!=leader and patrols.side_of(p)==side).front()
	var initial:int=leader.merits.balance if leader.merits!=null else 0
	var other:int=ally.merits.balance if ally.merits!=null else 0
	leader.point=a.point
	ally.point=a.point+Vector2.RIGHT
	patrols.create(s,leader,[ally],side,0,1)
	check(patrols.group(leader.social_id).ids.size()==2,"group created")
	snapshot=patrols.save_state()
	check(loaded.patrols.restore(snapshot,s,x) and loaded.patrols.group(ally.social_id).uid==1,"hunt saved")
	snapshot.teams[leader.social_id].ids.append(ally.social_id)
	check(not loaded.patrols.restore(snapshot,s,x),"duplicate hunter rejected")
	patrols.remember(leader,0,g,s.last_day)
	patrols.remember(ally,0,g,s.last_day)
	var fang:=patrols.Loot.Item.MOON_FANG
	var old:int=leader.beast_materials[fang]
	war.counter(100000.0,a.point,s,0,1,leader.social_id)
	patrols.arrive(s,leader,side)
	patrols.arrive(s,ally,side)
	check(patrols.known(side,0,11)==0 and patrols.known(1,0,11)==12,"pre-fight sightings cannot reopen success, distant town still unaware")
	patrols.depart(leader,side)
	patrols.arrive(s,leader,1)
	check(patrols.known(1,0,11)==0,"traveller brings the news of victory")
	check(leader.merits.balance==initial+25 and ally.merits.balance==other+25,"local participants rewarded")
	check(leader.beast_materials[fang]==old+1 and s.remains.back().beast_materials[fang]==0,"one trophy")
	check(events.filter(func(e):return e[0]=="hunt_win").size()==1,"one victory")
	check(patrols.Loot.restore_stack(PackedInt32Array([0,2,0,1,1,0,0])).size()==11,"old inventory")
	if not failed:print("PASS: delayed patrol news, danger, escape, team rewards and rare drops")
	quit(int(failed))
