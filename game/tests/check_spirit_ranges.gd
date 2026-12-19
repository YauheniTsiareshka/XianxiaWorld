extends "res://tests/check_hundred_days.gd"

const Bond = preload("res://spirit_companion.gd")
const X = preload("res://spirit_expeditions.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s:=sim.society
	var x:=s.expeditions
	var life:=x.lives
	var ranges:=life.ranges
	var logbook:=[]
	ranges.event.connect(func(event,row): logbook.append([event,row]))
	var newborn:Bond=x.nursery[0]
	var future_pet:Bond=x.nursery[1]
	check(life.serial==9 and x.nursery.size()==9,"one newborn at each spring")
	x.grow_litters(1)
	life.tick(s,1,null)
	check(newborn.spirit>0 and newborn.born==0,"training before any contract")
	var progress:=future_pet.spirit
	sim.hero.learn_manual(0)
	check(x.tame(sim.hero,1,1) and sim.hero.companion==future_pet and future_pet.spirit==progress,"first contract keeps cultivation")
	check(not x.tame(Sim.Cultivation.new(),1,1),"no clone")
	for day in range(2,5):
		x.grow_litters(day)
		life.tick(s,day,null)
	check(life.free.has(newborn.uid) and life.free[newborn.uid].former==-2 and not x.nursery.has(0),"unclaimed cub leaves the spring")
	check(not x.tame(Sim.Cultivation.new(),0,4),"expired nest cannot bind")
	var a:Dictionary=life.free[newborn.uid]
	var g:Dictionary=ranges.grounds[0]
	var t:=5
	# Place the hunter in reach of one hare and try once per day.
	var start:=newborn.spirit
	while newborn.hunts==0 and t<32:
		a.point=g.point
		g.hares=PackedVector2Array([g.point])
		ranges.roam(s,life,a,t)
		var count:=newborn.hunts
		ranges.roam(s,life,a,t)
		check(newborn.hunts==count,"one attempt per day")
		t+=1
	check(newborn.hunts==1 and g.hares.is_empty() and is_equal_approx(newborn.spirit,start+1.5),"a kill consumes one hare and feeds the hunter")
	x.grow_litters(18)
	check(x.nursery.size()==9 and x.nursery[0]!=newborn and life.serial==18,"birth cycle independent of contracts")
	newborn.spirit=Bond.FINAL
	newborn.hunts=8
	ranges.sunrise(s,life.free,30)
	check(g.ruler==newborn.uid and not g.lord,"claim before coronation")
	ranges.sunrise(s,life.free,36)
	check(not g.lord,"six days do not suffice")
	ranges.sunrise(s,life.free,37)
	check(g.lord and life.required_sense(newborn)==16,"crown after a week")
	var contender:Dictionary=life.free.values()[1]
	contender.point=g.point
	contender.beast.spirit=Bond.FINAL
	contender.beast.hunts=30
	a.wounds=ranges.war.maximum(newborn)*0.82
	s.last_day=38
	ranges.sunrise(s,life.free,38)
	check(g.ruler==newborn.uid and g.fight.get("rival")==contender.beast.uid,"challenge cannot transfer land")
	check(not life.adopt(s,newborn.uid,Sim.Cultivation.new(21),2,"Гу",a.point),"cannot tame during a duel")
	for turn in 10:
		s.now+=2.0
		ranges.war.update(s,ranges,life.free,null,sim)
		if g.fight.is_empty():
			break
	check(g.ruler==contender.beast.uid and not g.lord and a.wounds>ranges.war.maximum(newborn)*0.82,"wounded ruler loses to real hits")
	for day in range(39,46):
		ranges.sunrise(s,life.free,day)
	check(g.ruler==contender.beast.uid and g.lord,"conquest and a new reign")
	check(logbook.any(func(e): return e[0]=="conquer" and e[1].other==newborn.uid),"succession recorded")
	life.day=45
	s.last_day=45
	x.grow_litters(45)
	var restored:=X.new()
	var snapshot=bytes_to_var(var_to_bytes(x.save_state()))
	check(restored.restore(snapshot,s) and restored.save_state()==snapshot,"wild population and reign round trip")
	var invalid=snapshot.duplicate(true)
	invalid.lives.grounds[0].ruler=-10
	check(not X.new().restore(invalid,s),"dangling ruler rejected")
	var weak:=Sim.Cultivation.new(11)
	var strong:=Sim.Cultivation.new(21)
	var uid:int=contender.beast.uid
	check(not life.adopt(s,uid,weak,2,"Гу",contender.point),"insufficient sense for a lord")
	check(life.adopt(s,uid,strong,2,"Гу",contender.point),"tame a lord")
	check(g.ruler==0 and not g.lord and strong.companion.uid==uid and strong.companion.hunts==30,"surrender land while preserving history")
	if not failed:
		print("PASS: birth, first contract, hunt, stock, territory, succession, save and lord contract")
	quit(int(failed))
