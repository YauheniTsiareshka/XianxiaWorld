extends "res://tests/check_hundred_days.gd"

const C=Sim.Cultivation
const Missions=preload("res://vault_missions.gd")
const Lives=preload("res://spirit_lives.gd")
const Bond=preload("res://spirit_companion.gd")
const X=preload("res://spirit_expeditions.gd")

func run() -> void:
	var map=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(map)
	test_life()
	test_chambers()
	test_rewards()
	sim=Sim.new()
	sim.load_map(map)
	test_order()
	if not failed:
		print("PASS: feral training, graves, contracts, challenges, rewards, delivery, death and saves")
	quit(int(failed))

func test_life() -> void:
	var s:=sim.society
	var x:=s.expeditions
	var life:=x.lives
	var point:=x.cub(0)
	var c:=C.new()
	var logbook:=[]
	life.change.connect(func(kind,data): logbook.append([kind,data]))
	check(x.tame(c,0,0),"first bond")
	var b:=c.companion
	b.bond=30
	var uid:=b.uid
	life.release(s,c,5,"Мо",point)
	check(c.companion.species<0 and life.free[uid].guard,"grave guard and no duplicate")
	var body:=s.add_remains(point,"Мо",50,C.empty_scrolls(),c.pills,sim.medicines,sim.herbs)
	check(not s.has_loot(body) and s.take_loot(point,2.0).is_empty(),"guard blocks looting")
	check(not life.adopt(s,uid,c,3,"Гу",point),"new contract cannot break mourning")
	for d in range(1,151):
		life.tick(s,d,null)
	check(b.stage()==2 and b.spirit==125.0 and b.stage(1)==2,"both stages without owner")
	check(logbook.size()==3 and logbook[1][1].mode=="guard","one event per evolution")
	var other:=Lives.new()
	check(other.restore(bytes_to_var(var_to_bytes(life.save_state())),s),"restore free beast")
	check(other.free[uid].beast.spirit==125.0 and other.guarded(body),"still protects grave")
	c.companion=b
	check(not other.valid_contracts(s,c),"the same beast cannot be both bound and guarding")
	c.companion=Bond.new()
	s.last_day=150
	sim.hero=C.new(11)
	sim.hero_point=point
	check(not life.adopt(s,uid,c,3,"Гу",point),"low sense")
	check(not life.adopt(s,uid,sim.hero,-1,"Странник",point+Vector2(12,0)),"too far")
	x.act(sim,"adopt")
	check(sim.hero.companion.uid==uid and sim.hero.companion.bond==0 and sim.hero.companion.stage()==2,"adoption preserves power only")
	check(s.has_loot(body) and life.free.is_empty(),"grave released")
	check(not life.adopt(s,uid,C.new(20),0,"Ко",point),"unique ownership")
	var broken:=other.save_state()
	broken.records[uid].beast.uid=9
	check(not Lives.new().restore(broken,s),"bad spirit identity")
	s.last_day=0

func test_chambers() -> void:
	var x:=sim.society.expeditions
	var s:=sim.society
	for i in 4:
		x.sites[i].opened=0
		sim.hero=C.new(3)
		sim.hero_point=x.door(i)
		check(x.challenge(i)==i,"four types")
		x.act(sim,"enter")
		s.now+=7.0
		sim.elapsed=s.now
		var n:=x.rune(i)
		sim.hero_point=x.seal(i,n)
		match i:
			0:
				x.act(sim,"rune"+str(n))
			1:
				var before:=sim.hero.qi
				var wrong:=(n+1)%3
				sim.hero_point=x.seal(i,wrong)
				x.act(sim,"rune"+str(wrong))
				check(sim.hero.qi==before-160 and not x.trials.has(-1),"trap failure costs qi and resets trial")
				continue
			2:
				sim.hero_point=x.seal(i,1)
				check(x.actions(sim).size()==2,"hero has two strikes")
				var qi:=sim.hero.qi
				x.act(sim,"rune1")
				check(x.trials[-1].guard==540 and x.trials[-1].room==1 and sim.hero.qi<qi,"guardian survived and struck back")
				x.act(sim,"force")
				check(x.trials[-1].guard==540,"guardian cooldown")
				s.now+=4.0
				sim.elapsed=s.now
				x.act(sim,"force")
			3:
				sim.hero.qi=150
				x.act(sim,"rune"+str(n))
				check(x.trials[-1].room==1 and sim.hero.qi==150,"not enough focus")
				sim.hero.qi=160
				x.act(sim,"rune"+str(n))
				check(sim.hero.qi==0,"focus spent")
		check(x.trials[-1].room==2,"chamber passed %d"%i)
		x.trials.clear()
		check(x.challenge(i)==i,"same opening")
		x.sites[i].opened=12
		check(x.challenge(i)!=i,"rotation")

func test_rewards() -> void:
	var types:={}
	var books:={}
	for world_seed in 64:
		var book:=Missions.treasure(0,24,false,world_seed)
		check(book==Missions.treasure(0,24,false,world_seed),"repeatable draw per opening")
		books[book.id]=true
	check(books.size()==5,"five manuals across world seeds")
	var silver:=sim.silver
	for cycle in 5:
		var goods:=Missions.treasure(0,cycle*12,false)
		types[goods.kind]=true
		Missions.give(goods,sim,true)
	check(types.size()==4 and sim.silver==silver+200 and sim.medicines[4]>0 and sim.beast_materials[4]>0,"repeat rewards")
	check(Missions.treasure(0,0,true).id==C.PACT and Missions.treasure(1,0,true).id==C.Equipment.FANG,"first heritage")

func test_order() -> void:
	var s:=sim.society
	var m:=s.expeditions.missions
	var found:=false
	for step in 480:
		sim.advance(5.0)
		for id in m.orders:
			var o:Dictionary=m.orders[id]
			if o.cargo.is_empty():continue
			found=true
			var winner=s.all_people[id]
			var bank=s.economy.books[o.side]
			var before:int=bank.manuals[C.PACT]
			var state=bytes_to_var(var_to_bytes(sim.save_state()))
			check(o.cargo.kind=="book" and o.cargo.id==C.PACT and winner.task==&"vault_home","courier carries legacy")
			check(winner.cultivation.manual_levels[C.PACT]==0,"no private copy")
			var test_mission=m.save_state()
			var vault=s.expeditions
			var start:int=vault.sites[o.site].opened
			var sample:Dictionary=test_mission.orders[id]
			sample.cargo=Missions.treasure(o.site,start,false,s.rng.seed)
			vault.sites[o.site].opened=start+12
			check(Missions.new().restore(test_mission,s,vault),"return after a new opening preserves previous cargo")
			sample.cargo.amount+=1
			check(not Missions.new().restore(test_mission,s,vault),"forged cargo rejected")
			vault.sites[o.site].opened=start
			var loot=s.finish_death(winner,false,"тест",null,null,false)
			check(loot.scrolls[C.PACT]==1 and bank.manuals[C.PACT]==before and not m.orders.has(id),"death drops the actual cargo")
			check(sim.restore_state(state),"save on return route")
			s=sim.society
			m=s.expeditions.missions
			for turn in 100:
				sim.advance(5.0)
				if not m.orders.has(id):break
			check(s.economy.books[o.side].manuals[C.PACT]==before+1 and m.delivered[o.side].size()==1,"one delivery at court")
			check(sim.restore_state(sim.save_state()),"save after delivery")
			return
	check(found,"no order collected")
