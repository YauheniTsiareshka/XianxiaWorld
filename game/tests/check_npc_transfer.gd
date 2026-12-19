extends "res://tests/check_hundred_days.gd"

const C=Sim.Cultivation
const Traveller=Sim.Migration.Traveller
const W=Sim.Society.Workshops
const Gear=W.Gear
class Plain:
	extends "res://province_land.gd"
	const ID=5
	const LAYOUT="test-plain"

func check_context() -> void:
	var land:=Plain.new()
	land.sites.append({"point":Vector2.ZERO,"kind":"город","population":10})
	var area:=Sim.Province.new(land,0)
	check(area.crossing==null and area.ecology==null and area.sand==null and not area.lake,"no implicit winter")
	check(Sim.Province.new(land,0).restore(area.save_state()),"plain province round trip")
	check(sim.context.profiles.size()==20,"all geographic profiles")
	var book:=C.HEAVENLY_FORGE
	var c:=C.new(31)
	c.learn_manual(book)
	c.manual_levels[book]=31
	c.select_manual(book)
	c.forging.skill=100
	var original=sim.hero
	var start:=sim.hero_point
	var ore:=sim.ore.duplicate()
	var bag:=sim.beast_materials.duplicate()
	sim.hero=c
	sim.ore.fill(100)
	sim.beast_materials.fill(100)
	for id in sim.provinces:
		sim.hero_point=sim.provinces[id].land.sites[0].point
		check(sim.region_at(sim.hero_point)==id and sim.society.region_at(sim.hero_point)==id,"same geography at "+str(id))
		check(W.can_forge(id,c,sim.beast_materials,0,sim.ore),"common sword")
	check(W.can_forge(17,c,sim.beast_materials,0,sim.ore),"common sword in Crane")
	sim.hero_point=sim.provinces[1].land.sites[0].point
	var before:=sim.ore.duplicate()
	check(not sim.craft_equipment(Gear.CRANE) and before==sim.ore,"rejected foreign recipe consumes nothing")
	check(not W.can_forge(1,C.new(),sim.beast_materials,Gear.MIRROR,sim.ore),"insufficient skill and rank")
	check(not W.can_forge(1,c,sim.beast_materials,Gear.MIRROR,W.Mines.empty()),"no ore")
	check(W.can_forge(1,c,sim.beast_materials,Gear.MIRROR,sim.ore),"northern smith recipe")
	var made:=sim.craft_equipment(Gear.MIRROR)
	check(sim.ore[Gear.STAGE[Gear.MIRROR]]==100-W.ORE[Gear.MIRROR] and c.gear.owned[Gear.MIRROR]==int(made),"mirror attempt and result")
	sim.hero=original
	sim.hero_point=start
	sim.ore=ore
	sim.beast_materials=bag

func reload_world(stop:String) -> bool:
	var state=bytes_to_var(var_to_bytes(sim.save_state()))
	var copy:=Sim.new()
	copy.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var ok:=copy.restore_state(state)
	check(ok,"reload at "+stop)
	if ok:
		check(copy.migration.save_state()==state.migration,"stable migration snapshot at "+stop)
		sim=copy
	return ok

func check_transfer() -> void:
	var s:=sim.society
	var p=s.new_traveler(s.town.portals[0])
	p.home_city=0
	p.task=&"idle"
	p.begin_cultivation(0)
	s.add_person(p)
	p.silver=457
	p.travel_credit=12
	p.horse=true
	p.ore[1]=7
	p.cultivation.gear.owned[0]=1
	p.cultivation.gear.auto_equip(p.cultivation)
	p.cultivation.learn_manual(1)
	p.cultivation.companion.species=2
	s.expeditions.lives.register(p.cultivation.companion)
	p.life.goods[0]=1
	p.life.consume(0,p.cultivation)
	p.injury().suffer(Injury.Severity.HEAVY)
	var uid:String=p.uid
	var slot:int=p.social_id
	var life:Dictionary=p.life.save_state()
	var training:Dictionary=p.cultivation.save_state()
	if not reload_world("town"):return
	s=sim.society
	p=s.all_people[slot]
	var m:=sim.migration
	var dest:int=m.links[17].keys()[0]
	check(not m.leave_town(s,p,17) and s.living.has(p),"invalid route leaves owner untouched")
	check(m.leave_town(s,p,dest) and p.away and p.silver==0 and p.ore[1]==0,"depart once")
	if m.road.is_empty() or not reload_world("road"):return
	m=sim.migration
	var packet:Dictionary=m.road.pop_back()
	check(packet.uid==uid and packet.training==training and packet.vitals==life,"all road assets")
	var aged:=packet.duplicate(true)
	check(Traveller.age(aged,1) and aged.cultivation.injured and aged.cultivation.companion.spirit>0,"heavy injury persists, spirit grows")
	aged.bag.medicines[0]=1
	check(Traveller.age(aged,2) and not aged.cultivation.injured and aged.bag.medicines[0]==0,"one medicine consumed")
	aged.cultivation.injury.suffer(Injury.Severity.LIGHT)
	check(Traveller.age(aged,3) and not aged.cultivation.injured,"light injury heals on road")
	# Controlled transfers at the same instant isolate ownership from travel time.
	m.gangs.join(m,dest,packet)
	if not reload_world("camp"):return
	m=sim.migration
	var g:Dictionary=m.bands[dest].pop_back()
	m.gangs.stats.left+=1
	var point:Vector2=m.growth.plot(sim,m,17,0).point
	var site:=m.growth.create_site(sim,m,17,point,"Тест","settler")
	m.growth.admit(site,g.members.pop_back())
	check(sim.context.settlements(17).size()==1,"founded settlement visible")
	if not reload_world("village"):return
	m=sim.migration
	site=m.growth.areas[17].villages[0]
	s=sim.society
	var capacity=s.capacity.duplicate()
	s.capacity.fill(0)
	check(not m.move_to_town(sim,17,site,0) and site.members.size()==1,"refused, stays in village")
	s.capacity=capacity
	s.capacity[0]+=2
	check(m.move_to_town(sim,17,site,0) and site.members.is_empty(),"return to town")
	s.capacity=capacity
	if not reload_world("return"):return
	p=sim.society.all_people[slot]
	check(p.uid==uid and p.alive and p.silver==457 and p.travel_credit==12 and p.horse and p.ore[1]==7,"same resident, purse, horse and ore")
	if p.cultivation!=null:
		check(p.cultivation.save_state()==training and p.life.save_state()==life,"books, injury, fox, gear, doses and years")
	var clone:=sim.migration.passenger(17,0)
	Traveller.pack_town(p,clone,17)
	sim.migration.growth.admit(sim.migration.growth.areas[17].villages[0],clone)
	var snap:=sim.save_state()
	check(not sim.restore_state(snap),"duplicate owner denied")
	snap.migration.growth.areas[17].villages[0].members[0].uid="another"
	check(not sim.restore_state(snap),"duplicate fox denied")

func check_training() -> void:
	for native in [true,false]:
		for advanced in [true,false]:
			for gang in [true,false]:
				var c:=C.new(10)
				if advanced:
					c.learn_manual(1)
					c.manual_levels[1]=10
					c.select_manual(1)
					c.breakthrough=C.BREAKTHROUGH_TARGET
					c.failed_attempts=5
				var p=sim.migration.passenger(1,0)
				p.native=native
				p.rank=10
				p.training=c.save_state()
				p.practice=0
				p.bag={"breakthrough_pills":PackedInt32Array([1,0,0,0])}
				if gang:sim.migration.gangs.rise(p,1)
				else:Traveller.practice(p,1,0.18)
				check(p.rank==(11 if advanced else 10) and p.bag.breakthrough_pills[0]==int(not advanced),"manual determines breakthrough "+str([native,advanced,gang]))
				var after:=Traveller.freeze(p)
				Traveller.practice(p,1,0.45)
				check(Traveller.freeze(p)==after,"one study day per owner")

func check_continuation() -> void:
	var world:Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var original:=Sim.new()
	original.load_map(world)
	var m:=original.migration
	var spot:Dictionary=m.growth.plot(original,m,1,0)
	var v:=m.growth.create_site(original,m,1,spot.point,"Берег","settler")
	var c:=C.new(10)
	var book:=1
	var scrolls:=C.empty_scrolls()
	scrolls[book]=1
	var packet:=m.passenger(1,0)
	packet.rank=c.rank
	packet.training=c.save_state()
	packet.bag={"scrolls":scrolls}
	m.growth.admit(v,packet)
	m.gangs.join(m,1,m.passenger(1,0))
	var other:=Sim.new()
	other.load_map(world)
	# Exercise the real world clock. Reload a populated village and camp
	# while their books and meditation progress are already in use.
	for i in 120:original.advance(5.0)
	check(v.members[0].bag.scrolls[book]==0 and v.members[0].cultivation.active_manual==book,"switch to carried higher book once")
	var snap=bytes_to_var(var_to_bytes(original.save_state()))
	if not other.restore_state(snap):
		check(false,"restore occupied sites")
		return
	for i in 120:
		original.advance(5.0)
		other.advance(5.0)
	check(original.migration.save_state()==other.migration.save_state(),"uninterrupted and resumed migrations match")
	for id in original.provinces:
		check(original.provinces[id].save_state()==other.provinces[id].save_state(),"uninterrupted and resumed province "+str(id))

func run() -> void:
	check_continuation()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	check_context()
	check_training()
	check_transfer()
	if not failed:print("PASS: places, crafting, portable owners, practice and breakthroughs")
	quit(int(failed))
