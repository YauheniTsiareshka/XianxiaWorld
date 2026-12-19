extends SceneTree
const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const C = Sim.Cultivation
const Gear = C.Equipment
const Ecology = Sim.Province.Ecology
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed=true
		printerr("FAIL: ",message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	for book in C.NORTHERN:
		var c:=C.new(40)
		c.learn_manual(book)
		c.select_manual(book)
		c.breakthrough=100
		c.manual_levels[book]=39
		check(not c.can_break_through(false),"no shortcut")
		c.manual_levels[book]=40
		var area:=C.ability_id(book,C.AbilityType.AREA)
		check(not c.knows_ability(area),"locked through level 40")
		check(c.attempt_breakthrough(0.0,0.2,false)==C.Transition.SUCCEEDED and c.rank==41 and c.knows_ability(area),"new rank and special")
		c.practice(5000,1.0)
		check(c.rank==50 and not c.can_gain_knowledge(),"fifth cap")
		var copy:=C.new()
		check(copy.restore_state(c.save_state()) and copy.knows_ability(area),"reload at cap")
	var old:=C.new(31).save_state()
	for key in ["manual_levels","manual_progress"]:
		old[key].resize(12)
	for key in ["ability_levels","ability_experience"]:
		old[key].resize(30)
	for key in ["owned","worn"]:
		old.equipment[key].resize(15)
	check(C.new().restore_state(old),"12-book saves")
	var c:=C.new(31)
	var sites:=sim.society.manual_sites
	sites.star_seed=0
	sim.hero=C.new(31)
	sim.hero_point=Sim.Mountains.SPOTS[0]
	sim.mountain_days[0]=1
	while posmod(hash(Vector3i(sites.star_seed,0,0)),100)>=5:
		sites.star_seed+=1
	check(sim.interact_region(),"open northern case")
	var found:=C.FROST if sim.scrolls[C.FROST]>0 else C.ECLIPSE
	check(sim.hero.gear.owned[sites.heirloom(found)]==1 and sim.study_scroll(found),"hero learns and keeps item")
	var lord:=sim.society.office_holder(0,&"lord")
	lord.cultivation=C.new(31)
	while posmod(hash(Vector3i(sites.star_seed,0,1)),100)>=5:
		sites.star_seed+=1
	check(sim.society.try_star_find(lord,1,0) and lord.cultivation.active_manual in C.NORTHERN,"NPC learns northern path")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))) and sim.hero.manual_levels[found]>0,"case save")
	sites=sim.society.manual_sites
	var books:={}
	for day in 300:
		var book:=sites.find_book(0,day,31)
		if book>=0:
			books[book]=true
			check(sites.find_book(0,day,31)==-1,"one find per day")
	check(books.size()==2,"both new manuals can be found")
	c.gear.owned[Gear.MIRROR]=1
	c.gear.owned[Gear.WINTER_HEART]=1
	var absorption:=c.absorption()
	c.gear.auto_equip(c)
	check(c.gear.swords==0 and c.gear.used==55 and c.absorption()==absorption+220,"mirror and relic")
	check(Sim.Society.Workshops.permitted(1,Gear.MIRROR) and not Sim.Society.Workshops.permitted(17,Gear.MIRROR),"recipe origin")
	var north:Sim.Province=sim.provinces[1]
	var sky:=north.ecology
	var dragon:=0
	var species:={}
	for n in sky.nodes:
		dragon+=int(n.kind==5)
		species[n.kind]=true
	check(dragon==1 and species.size()==6,"six species, one guardian")
	var chill:=C.new(1)
	sky.update_weather(47)
	var before:=chill.qi
	check(sky.prepare(chill,0,3,true) and chill.qi<before and sky.stores[0].items[0]==2,"use warmth and qi")
	check(Ecology.resistance(c,false)==5,"winter heart")
	sky.update_weather(0)
	var report:={}
	for day in range(1,61):
		north.advance(day)
		report[sky.weather]=true
		if day in [5,23,60]:
			var clone:=Sim.Province.new(north.land,day)
			check(clone.restore(bytes_to_var(var_to_bytes(north.save_state()))) and clone.save_state()==north.save_state(),"climate reload day %d"%day)
	check(report.size()==3 and sky.totals.harvests>0 and sky.totals.hunts>0 and sky.totals.blocked>0,"weather, hunting, supplies")
	print("Winter year ",sky.totals," deliveries ",north.deliveries," stores ",sky.stores.slice(3,7))
	var alchemist:Dictionary=north.people.filter(func(p):return p.home==3 and p.role=="Алхимик").front()
	var leader:Dictionary=north.people.filter(func(p):return p.home==3 and p.role=="Глава").front()
	var held:Dictionary=sky.stores[3]
	held.stock[5]=1
	held.stock[0]=1
	held.items[1]=0
	alchemist.cultivation.alchemy.skill=100
	sky.workshop(alchemist)
	check(held.items[1]==1 and held.stock[5]==0,"fruit and lotus")
	leader.cultivation=C.new(40)
	var master:C=leader.cultivation
	master.manual_levels[C.FROST]=40
	master.select_manual(C.FROST)
	master.failed_attempts=5
	master.breakthrough=100
	sky.workshop(leader)
	sky.supply_pill(leader)
	check(master.rank==40 and master.pills[3]==1,"workshop supplies the pill")
	north.resolve_training(leader)
	check(master.rank==41 and master.pills[3]==0 and held.items[1]==0,"assisted transition")
	if not failed:
		print("PASS: cold, environment, crafting, techniques, old saves and breakthrough")
	quit(1 if failed else 0)
