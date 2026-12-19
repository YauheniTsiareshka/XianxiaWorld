extends "res://tests/check_hundred_days.gd"

const C=Sim.Cultivation
const A=Sim.HeroAbilities
const L=Sim.Terrain.Lake
const Art=preload("res://raster_art.gd")
const Style=preload("res://wanderer_scroll_style.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var province:Sim.Province=sim.provinces[L.ID]
	check_books()
	check_sites(province)
	check_trips(province.land)
	check_combat()
	if not failed:
		print("PASS: 6 books, 29 moves, dual contracts, discoveries, competition, NPC spells, reload")
	quit(int(failed))

func master(book:int) -> C:
	var level:int=C.MANUALS[book].ceiling
	var c:=C.new(level,1,false)
	c.learn_manual(book)
	c.manual_levels[book]=level
	c.hp=c.max_hp()
	c.qi=c.max_qi()
	return c

func check_books() -> void:
	var icons:={}
	var moves:=0
	var old:=C.new(19).save_state()
	for key in ["manual_levels","manual_progress"]:
		old[key].resize(15)
	for key in ["ability_levels","ability_experience"]:
		old[key].resize(40)
	var migrated:=C.new()
	check(migrated.restore_state(old) and migrated.manual_levels[C.PERUN]==0 and migrated.ability_levels[68]==1,"legacy save")
	for book in C.LAKE_BOOKS:
		var c:=master(book)
		var data:Dictionary=C.MANUALS[book]
		var base:=C.new(c.rank,1,false)
		check(c.attack()==base.attack()+data.attack*c.rank and c.absorption()==base.absorption()+data.absorption*c.rank,data.name)
		if book==C.VELES:
			check(c.consciousness()==c.gear.LIMIT[c.realm()]+100,"consciousness")
		if book==C.PERUN:
			check(c.max_qi()==base.max_qi()+25000,"qi pool")
		check(C.new().restore_state(c.save_state()),"restore "+data.name)
		icons[Style.manual_icon(book).get_image().get_data()]=true
		for kind in data.abilities.size():
			var id:=C.ability_id(book,kind)
			var art:=A.new()
			moves+=1
			c.manual_levels[book]=C.unlock_at(id)-1
			check(not c.knows_ability(id),"locked "+str(id))
			c.manual_levels[book]=C.unlock_at(id)
			check(c.knows_ability(id) and Style.ability_tooltip(c,id,art).contains(data.abilities[kind].name),"unlock "+str(id))
			icons[Style.technique_ability_icon(id).get_image().get_data()]=true
			c.manual_levels[book]=data.ceiling
			c.qi=c.max_qi()
			var point:=A.TARGET_POINT+Vector2.RIGHT*3
			var landing:=func(a:Vector2,d:Vector2,r:float):return a+d*r
			if kind==C.AbilityType.ESCAPE:
				c.hp=c.max_hp()*0.22
				var moved:=art.try_escape(c,point,A.TARGET_POINT,c.max_hp(),landing)
				check(moved==(book!=C.OAK) and art.cooldown_remaining(id)>0,"escape "+str(id))
				if book==C.OAK:
					check(art.guard_hit(2800)==0 and art.guard_hit(300)==100,"shield pool")
				elif book==C.LESHY:
					var restored:=A.new()
					check(restored.restore_state(art.save_state()) and restored.guard_hit(10)==0 and restored.guard_hit(10)==10,"decoy")
				elif book==C.VELES:
					check(art.guard_hit(10)==0 and art.guard_hit(10)==0,"smoke")
				c.hp=c.max_hp()
			else:
				check(art.begin(c,id,point,true,Vector2.RIGHT).is_empty(),"begin "+str(id))
				art.advance(c.ability_prepare_time(id)+0.01,c,point,true,landing)
				check(art.casting<0 and c.qi<c.max_qi(),"released "+str(id))
				if kind==C.AbilityType.ATTACK:
					check(art.target_hp<A.TARGET_HP,"damage "+str(id))
				if kind==C.AbilityType.MOVEMENT and book==C.FALCON:
					check(art.lake.consume_dive()==350 and art.lake.consume_dive()==0,"single dive")
			var copy:=A.new()
			check(copy.restore_state(art.save_state()) and copy.save_state()==art.save_state(),"spell save "+str(id))
	check(moves==29 and icons.size()==35,"distinct icons and all moves")
	var tamer:=master(C.LESHY)
	var a:=C.Companion.new()
	a.species=0
	a.uid=101
	var b:=C.Companion.new()
	b.species=2
	b.uid=102
	tamer.manual_levels[C.LESHY]=29
	check(tamer.bond_with(a) and not tamer.bond_with(b),"one until 30")
	tamer.manual_levels[C.LESHY]=30
	check(tamer.bond_with(b) and not tamer.can_bond(),"two contracts")
	tamer.learn_manual(C.BOGATYR)
	tamer.select_manual(C.BOGATYR)
	var pair:=C.new()
	check(pair.restore_state(tamer.save_state()) and pair.second_companion.uid==102,"keeps both")
	check(pair.beast_assist(1,Vector2.RIGHT)==70+45+1500 and pair.beast_assist(2,Vector2.RIGHT)==0,"dual assist")

func check_sites(area:Sim.Province) -> void:
	var frames:=Art.grid_frames("res://art/belozerye/shrines.png",3,2)
	check(frames.size()==6,"art")
	sim.silver=30000
	for home in [0,3,4]:
		sim.hero_point=area.land.sites[home].point
		check(sim.legend_hint(sim.hero_point).contains("купить") and sim.interact_region(),"shop")
		check(sim.hero.manual_levels[L.Legends.SHOPS[home]]==1,"shop book")
		sim.interact_region()
	check(sim.silver==4000 and area.legends.sales==26000,"single debit")
	sim.hero_point=L.Legends.PLACES[0][1]
	check(sim.interact_region() and sim.hero.manual_levels[C.PERUN]==0,"no storm")
	for i in [1,2]:
		sim.hero_point=L.Legends.PLACES[i][1]
		check(sim.interact_region() and sim.hero.manual_levels[L.Legends.PLACES[i][3]]==1,"hero at site")
		check(not area.legends.discover(C.new(),i,area.day,"NPC"),"shared supply")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"world + silver + legends")
	area=sim.provinces[L.ID]
	area.day=3
	sim.hero_point=L.Legends.PLACES[0][1]
	check(sim.interact_region() and sim.hero.manual_levels[C.PERUN]==1,"hero in storm")
	check(not area.legends.discover(C.new(),0,10,"NPC") and area.legends.discover(C.new(),0,45,"NPC"),"storm renewal")

func check_trips(land:L) -> void:
	var area:=Sim.Province.new(land,0)
	var total:=0
	var observed:={}
	var seen:={}
	for day in range(1,61):
		area.advance(day)
		for id in area.legends.trips:
			var trip:Dictionary=area.legends.trips[id]
			var p:Dictionary=area.people[id]
			for step in 13:
				var pos:=area.position(p,day+step/13.0)
				check(land.contains(pos) and sim.terrain.is_land_tile(Vector2i(pos)),"dry path "+str([day,id,pos]))
			if day==trip.visit:
				check(area.position(p,day).distance_to(L.Legends.PLACES[trip.site][1])<0.5,"actual visit")
				if area.legends.last.get(trip.site)==p.name:
					check(p.cultivation.manual_levels[L.Legends.PLACES[trip.site][3]]>0,"learnt on site")
					seen[trip.site]=true
					observed[id]=true
		for event in area.legends.events:
			print("Day ",day+1," · ",event)
			total+=1
		area.legends.events.clear()
		if day==12:
			var copy:=Sim.Province.new(land,day)
			check(copy.restore(area.save_state()) and copy.save_state()==area.save_state(),"mid search")
			area=copy
	check(seen.size()==6 and total>=6,"all shrines found")
	print("60 days · ",total," finds, ",observed.size()," seekers")

func check_combat() -> void:
	sim.hero=master(C.VELES)
	sim.hero_point=A.TARGET_POINT+Vector2.LEFT*3
	var opponent=sim.society.new_traveler(sim.hero_point+Vector2.RIGHT*2)
	opponent.cultivation=master(C.PERUN)
	opponent.home_city=0
	sim.society.add_person(opponent)
	sim.duel_opponent=opponent
	sim.duel_city=0
	var fight=sim.resident_fight(opponent)
	fight.duel=true
	fight.target=&"hero"
	fight.hit=sim.receive_region_hit.bind(false,true,opponent.person_name)
	var ritual:=C.ability_id(C.PERUN,C.AbilityType.RITUAL)
	check(sim.resident_combat_choice(opponent,fight.abilities,2)==ritual,"NPC chooses ritual")
	var before:=sim.hero.qi
	check(sim.queue_npc_attack(opponent,&"hero",1,15,fight.hit,true),"NPC cast")
	sim.elapsed+=2
	sim.advance_resident_fights()
	check(sim.hero.qi<before and fight.abilities.cooldown_remaining(ritual)>0,"NPC ritual damage")
	var lake=sim.abilities.lake
	var qi:float=opponent.cultivation.qi
	lake.mark(sim.hero,{"person":opponent})
	check(opponent.cultivation.qi==qi-80,"brand")
	lake.start_field(C.ability_id(C.VELES,C.AbilityType.RITUAL),sim.hero_point)
	lake.advance(2,sim.hero,sim.hero_point)
	check(opponent.cultivation.qi==qi-500,"two pulses")
	lake.start_field(C.ability_id(C.VELES,C.AbilityType.AREA),sim.hero_point)
	lake.advance(1,sim.hero,sim.hero_point)
	check(opponent.cultivation.qi<qi-5000,"spirits strike")
	sim.hero=master(C.OAK)
	lake.start_field(C.ability_id(C.OAK,C.AbilityType.AREA),sim.hero_point)
	check(sim.wall_protection(null)==500 and sim.wall_protection(opponent)==0,"no shielding enemies")
	lake.displace(sim.hero_point,10,true)
	check(fight.abilities.lake.stun==2,"stun")
	lake.advance(6,sim.hero,sim.hero_point)
	check(sim.wall_protection(null)==0,"wall expired")
	sim.duel_opponent=null
	fight.duel=false
	sim.society.factions.hero=0
	sim.hero=master(C.PERUN)
	var targets:=[]
	for i in 6:
		var enemy=sim.society.new_traveler(sim.hero_point+Vector2.RIGHT*(3+i))
		enemy.cultivation=master(C.VELES)
		enemy.role="Бандит"
		enemy.home_city=-1
		sim.society.add_person(enemy)
		targets.append(enemy)
	var hits:=lake.chain(sim.hero_point,12,50000)
	check(hits==5 and targets.filter(func(p):return p.cultivation.qi<p.cultivation.max_qi()).size()==5,"five distinct targets")
	check(opponent.cultivation.hp==opponent.cultivation.max_hp(),"ally safe")
	var oak:=master(C.OAK)
	opponent.cultivation=oak
	opponent.home_city=0
	fight.abilities.lake.start_field(C.ability_id(C.OAK,C.AbilityType.AREA),opponent.point)
	lake.start_field(C.ability_id(C.OAK,C.AbilityType.AREA),sim.hero_point)
	check(sim.wall_protection(null)==500 and sim.wall_protection(opponent)==500,"walls do not stack")
	var guard:=C.ability_id(C.PERUN,C.AbilityType.DEFENCE)
	sim.abilities.guard_remaining=3
	sim.abilities.guard_bonus=120
	sim.abilities.guard_ability=guard
	var reserve:=0.0
	for p in targets:
		reserve+=p.cultivation.qi
	sim.abilities.guard_hit(210)
	lake.advance(0.25,sim.hero,sim.hero_point)
	for p in targets:
		reserve-=p.cultivation.qi
	check(reserve>0,"lightning response")
	for book in [C.PERUN,C.VELES]:
		var crossing:=C.new(40,1,false)
		crossing.learn_manual(book)
		crossing.manual_levels[book]=40
		crossing.breakthrough=C.BREAKTHROUGH_TARGET
		crossing.resolve_breakthrough(0,0,false,1)
		check(crossing.rank==41 and crossing.ability_unlocked(book,C.AbilityType.RITUAL),"realm 5 ritual")
