extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const C = Sim.Cultivation
const Border = preload("res://border_encounters.gd")
const Mini = preload("res://region_minimap.gd")
var sim := Sim.new()
var initial: Dictionary
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: ",message)

func _initialize() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial=sim.save_state()
	check(Border.willing("guard",-1,1,1000,false),"guard duty overrides fear")
	check(Border.willing("sect",0,100,100,false) and not Border.willing("sect",0,30,100,true),"sect assesses strength")
	check(Border.willing("civilian",1,100,100,false) and not Border.willing("civilian",-1,100,100,true),"different personalities")
	check(Border.willing("civilian",0,150,100,true) and not Border.willing("civilian",0,150,100,false),"loot changes decision")
	hero_and_guard()
	guest_and_hero()
	patrol()
	if failures==0:
		print("PASS: diplomacy, faction, guards, sect, civilians, retreat, concealment, losses, targeting and save")
	quit(1 if failures else 0)

func hero_and_guard() -> void:
	var north: Sim.Province=sim.provinces[1]
	var link:=sim.crossing
	var border:=link.border
	var guard: Dictionary=north.people.filter(func(p): return p.home==link.GATES and p.role=="Стражник")[0]
	var point:=north.position(guard,sim.elapsed/Sim.SECONDS_PER_DAY)
	sim.hero=C.new(20)
	sim.hero_point=point+(point-north.land.sites[link.GATES].point).normalized()*9.0
	var resources:=sim.hero.qi
	border.tick(sim,north,link)
	check(border.stats.clashes==0 and sim.hero.qi==resources and sim.northern_markers(point,1).is_empty(),"free hero is neutral")
	sim.society.factions.hero=0
	sim.hero.concealed=true
	sim.elapsed+=2
	border.tick(sim,north,link)
	check(border.stats.clashes==0 and sim.hero.qi==resources,"stronger veil hides citizenship")
	sim.hero.concealed=false
	sim.relations.set_hostile(1,17,false)
	sim.elapsed+=2
	border.tick(sim,north,link)
	check(border.stats.clashes==0 and sim.northern_markers(point,1).is_empty(),"peace prevents targeting")
	sim.relations.set_hostile(1,17,true)
	sim.elapsed+=2
	border.tick(sim,north,link)
	point=north.position(guard,sim.elapsed/Sim.SECONDS_PER_DAY)
	check(border.stats.guard==1 and border.stats.in_winter==1 and sim.hero.qi<resources,"guard actually attacks affiliated hero")
	var marker:=sim.region_target(point,0.5)
	check(marker.get("type")=="northerner" and marker.id==guard.id,"skill targeting")
	if marker.is_empty():
		return
	var corrupt:=sim.save_state().duplicate(true)
	corrupt.provinces[1].crossing.border.totals[0].home+=1
	check(not sim.restore_state(corrupt) and sim.crossing==link,"reject corrupt ledger atomically")
	corrupt=sim.save_state().duplicate(true)
	corrupt.provinces[1].crossing.border.contacts[Vector2i(99999,0)]={"seen":sim.elapsed,"fighting":true}
	check(not sim.restore_state(corrupt) and sim.crossing==link,"reject unknown actor atomically")
	var before: float=guard.cultivation.qi
	check(sim.strike_target(sim.hero_point,point,0.5).get("id")==guard.id,"projectile targeting")
	check(sim.area_strike(point,0.5,5000)>0 and guard.cultivation.qi<before,"area skill damage")
	sim.hero.gear.owned[0]=1
	check(sim.hero.gear.equip(sim.hero,0),"equip active artifact")
	sim.launch_artifacts(null,sim.artifact_target(marker))
	check(not sim.flights.is_empty(),"artifact targets a northerner")
	if not sim.flights.is_empty():
		before=guard.cultivation.qi
		sim.flights[0].advance(sim,Sim.Equipment.REACH/Sim.Equipment.SPEED+0.01)
		check(guard.cultivation.qi<before,"artifact reaches the correct person")
	check(border.stats.clashes==1,"repeated attacks count as one encounter")
	sim.region_damage(marker,10000000)
	check(guard.life.death_day==north.day and north.population==north.people.size()-1,"northern death and population")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"early death reloads")
	check(sim.provinces[1].people[guard.id].life.death_day>=0,"death persists")

func guest_and_hero() -> void:
	check(sim.restore_state(initial),"reset")
	sim.elapsed=7.1*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	var link:=sim.crossing
	var north: Sim.Province=sim.provinces[1]
	var id: int=link.explorers.keys()[0]
	var p:=north.people[id]
	var at:=north.position(p,7.1)
	sim.hero=C.new(1)
	sim.hero_point=at+Vector2.DOWN*2
	sim.society.factions.hero=0
	p.cultivation.concealed=true
	check(sim.northern_markers(at,0.3).is_empty(),"cannot select unreadable aura")
	sim.hero=C.new(20)
	check(link.border.hostile(sim,p,at),"higher consciousness identifies guest")
	sim.hero_meditating=true
	Sim.Sense.check_meditation(sim,1.0)
	check(not sim.hero_meditating,"identified foreign threat interrupts meditation")
	var map:=Mini.new()
	map.size=Vector2(220,220)
	map.chart=Rect2(0,0,180,180)
	map.sync(sim,sim.hero_point,0,-1)
	check(map.dots[Mini.Side.ENEMY].has(at),"identified enemy marker")
	sim.society.factions.hero=-1
	map.sync(sim,sim.hero_point,0,-1)
	check(map.dots[Mini.Side.NEUTRAL].has(at),"unaffiliated hero map")
	map.free()
	sim.society.factions.hero=0
	var marker:=sim.region_target(at,0.5)
	if marker.is_empty():
		check(false,"guest selectable")
		return
	sim.region_damage(marker,10000000)
	check(not link.explorers.has(id) and link.border.totals[1].combat_deaths==1 and link.border.stats.hero==1,"guest removed once")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"guest death reloads")

func patrol() -> void:
	check(sim.restore_state(initial),"reset")
	sim.elapsed=7.1*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	var north: Sim.Province=sim.provinces[1]
	var link:=sim.crossing
	var id: int=link.explorers.keys()[0]
	var p:=north.people[id]
	var point:=north.position(p,7.1)
	var disciple:=sim.society.new_traveler(point+Vector2.RIGHT*4)
	disciple.faction=Sim.Town.SECT_NAME
	disciple.cultivation=C.new(8)
	p.cultivation=C.new(4)
	sim.society.add_person(disciple)
	var actor:=sim.society.all_people.find(disciple)
	link.border.meet(sim,north,link,actor,id,point,false,[{},{}])
	check(link.border.stats.sect==1 and p.cultivation.qi<p.cultivation.max_qi(),"sect attack")
	check(link.border.retreating(Border.WINTER,id),"weaker guest flees")
	link.border.tick(sim,north,link)
	check(not north.land.contains(north.position(p,7.1)) and north.land.contains(north.position(p,9.1)),"walk to the other entrance before returning")
	check(link.border.totals[1].home==0,"crossing is not yet home")
	sim.elapsed=12.1*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	check(link.border.totals[1].home_after_fight>=1 and not link.explorers.has(id),"surviving guest reached home")
