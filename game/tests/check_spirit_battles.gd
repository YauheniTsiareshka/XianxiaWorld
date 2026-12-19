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
	sim.hero_point=g.point+Vector2.DOWN
	s.sync_bodies()
	war.update(s,r,life.free,null,sim)
	check(g.fight.is_empty(),"a mortal can pass")
	sim.hero=Sim.Cultivation.new(24)
	var start:=sim.hero.qi
	s.now+=2.0
	war.update(s,r,life.free,null,sim)
	check(g.fight.get("target")==war.HERO and r.busy(2),"hero draws the pack")
	s.now+=1.0
	war.update(s,r,life.free,null,sim)
	check(logbook.filter(func(e):return e[0]=="maul").size()==2 and sim.hero.qi<start,"both bodies attack and drain qi")
	check(logbook.any(func(e):return e[0]=="skill" and e[1].skill==0),"lunar pounce")
	var mark:=sim.region_target(g.point,0.8)
	check(mark.get("type")=="spirit" and sim.artifact_target(mark)==mark,"can target with artifacts")
	check(not sim.region_strike(sim.hero_point,g.point,0.2,400.0).is_empty() and war.health(a)<war.maximum(a.beast),"projectile draws blood")
	var snapshot=bytes_to_var(var_to_bytes(x.save_state()))
	var loaded:=X.new()
	check(loaded.restore(snapshot,s) and loaded.save_state()==snapshot,"save wounds, skills and live attack")
	var broken=snapshot.duplicate(true)
	broken.lives.grounds[0].pack.append(2)
	check(not X.new().restore(broken,s),"no duplicate hunters")
	broken=snapshot.duplicate(true)
	broken.lives.grounds[0].fight.target=s.all_people.size()
	check(not X.new().restore(broken,s),"no missing victims")
	sim.hero_point=Sim.Town.SPAWN
	s.sync_bodies()
	s.now+=2.0
	war.update(s,r,life.free,null,sim)
	check(g.fight.is_empty(),"retreat breaks pursuit")
	var p=s.living[0]
	p.room=-1
	p.on_trip=false
	p.task=&""
	p.cultivation=Sim.Cultivation.new(12)
	p.point=g.point+Vector2.DOWN
	s.sync_bodies()
	s.now+=46.0
	sim.elapsed=s.now
	war.update(s,r,life.free,null,sim)
	check(g.fight.get("target")==p.social_id,"find a local cultivator")
	s.now+=1.0
	sim.elapsed=s.now
	war.update(s,r,life.free,null,sim)
	# A cultivator may cast a guard first.
	for step in 80:
		sim.elapsed+=0.1
		s.now=sim.elapsed
		sim.advance_resident_fights()
		if logbook.any(func(e):return e[0]=="counter" and e[1].other==p.social_id):
			break
		war.update(s,r,life.free,null,sim)
	check(logbook.any(func(e):return e[0]=="counter" and e[1].other==p.social_id and e[1].amount>0),"NPC counterattacks via ability system")
	sim.hero_point=g.point+Vector2.DOWN
	var bodies:=s.remains.size()
	check(sim.area_strike(helper.point,0.4,50000)>0 and not life.free.has(2) and g.pack.is_empty(),"pack member can die")
	sim.region_damage(mark,50000)
	check(not life.free.has(1) and not g.ruler and g.fight.is_empty(),"leader death ends the fight")
	check(s.remains.size()==bodies+2 and s.remains.back().species=="wolf","two real corpses")
	check(not sim.resident_target_point(mark).is_finite() and sim.region_damage(mark,50000).is_empty(),"late attack cannot kill twice")
	# Defensive cast absorbs a flat amount, expires and cannot be refreshed early.
	var bear:Dictionary=life.free[5]
	var fox:Dictionary=life.free[3]
	var hill:Dictionary=r.grounds[4]
	for b in [bear.beast,fox.beast]:
		b.spirit=b.FINAL
		b.hunts=12
	hill.ruler=bear.beast.uid
	hill.since=4
	hill.lord=true
	fox.point=hill.point+Vector2.RIGHT
	war.begin(s,4,hill,war.DUEL,fox.beast.uid)
	var now:=s.now
	check(war.swing(s,r,4,hill,bear,fox.point,now)>0 and bear.ward==900.0,"stone armor")
	check(war.wound(s,bear,590.0,now)==0 and bear.ward==600.0,"flat ward after absorption")
	war.swing(s,r,4,hill,bear,fox.point,now+2)
	check(bear.ward==600.0 and war.wound(s,bear,590.0,now+5)==300.0,"ward cooldown and expiration")
	var local:Vector2=hill.point
	var distant:=Vector2.INF
	for k in 16:
		var try_point:=local+Vector2.RIGHT.rotated(TAU*k/16)*8.0
		if s.loot_reachable(local,try_point):
			distant=try_point
			break
	check(distant.is_finite(),"clear ranged line")
	fox.point=distant
	check(war.swing(s,r,4,hill,fox,bear.point,now)>0 and fox.point==distant,"fox casts at range")
	check(war.swing(s,r,4,hill,fox,bear.point,now+2)==0 and fox.point!=distant,"must approach while recharging")
	var combat=x.save_state()
	var resumed:=X.new()
	check(resumed.restore(combat,s) and resumed.save_state()==combat,"save active duel")
	combat.lives.grounds[4].fight.rival=bear.beast.uid
	check(not X.new().restore(combat,s),"cannot duel oneself")
	s.now+=81
	war.update(s,r,life.free,null,sim)
	check(hill.fight.is_empty() and hill.ruler==bear.beast.uid,"timeout never transfers land")
	for uid in [3,4,6,7,8]:
		life.free[uid].point=local
		life.free[uid].beast.hunts=2
	life.free[8].guard=true
	war.muster(life.free,hill,4,s.last_day)
	check(hill.pack.size()==3 and 8 not in hill.pack and 3 in hill.pack,"pack cap and grave guard exclusion")
	r.surrender(bear.beast)
	check(hill.pack.is_empty() and not hill.lord,"disband on surrender")
	if not failed:
		print("PASS: pack, hero, NPC counterattack, combat save and casualties")
	quit(int(failed))
