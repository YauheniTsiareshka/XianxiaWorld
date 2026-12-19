extends "res://tests/check_hundred_days.gd"

const C=Sim.Cultivation
const Training=Sim.Province.Training

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var veteran:=C.new(31,1.0,false)
	veteran.learn_manual(C.PERUN)
	veteran.manual_levels[C.PERUN]=31
	veteran.learn_manual(C.LESHY)
	veteran.manual_levels[C.LESHY]=29
	veteran.manual_progress[C.LESHY]=veteran.knowledge_target(C.LESHY)-0.01
	var attack:=veteran.craft_bonus("attack")
	Training.practice(veteran,0.18,1)
	check(veteran.manual_levels[C.LESHY]==30 and veteran.craft_bonus("attack")>attack,"passive bonus from a completed secondary manual")
	check(veteran.active_manual==C.PERUN and veteran.manual_progress[C.PERUN]>0 and veteran.rank==31,"main school and rank preserved")
	var x=sim.society.expeditions
	for area in sim.provinces.values():
		var den=area.spirits
		check(not den.nursery.is_empty(),"habitat "+area.land.NAME)
		var home=area.people[0]
		var c:=C.new(30,1.0,false)
		c.learn_manual(C.PERUN)
		c.manual_levels[C.PERUN]=30
		c.breakthrough=C.BREAKTHROUGH_TARGET
		c.failed_attempts=5
		c.pills[c.realm()]=1
		home.cultivation=c
		var unaided:=C.new(30,1.0,false)
		unaided.learn_manual(C.PERUN)
		unaided.manual_levels[C.PERUN]=30
		unaided.breakthrough=C.BREAKTHROUGH_TARGET
		area.people[1].cultivation=unaided
		var point:Vector2=den.sites[0].point
		sim.hero_point=point
		sim.hero=C.new(1)
		sim.hero.qi=99
		x.act(sim,"tame")
		check(sim.hero.companion.species<0 and den.nursery.has(0),"no free tame")
		sim.hero.qi=100
		check(x.actions(sim)[0][0]=="tame" and x.hint(sim).contains("детёныш"),"visible cub")
		x.act(sim,"tame")
		check(sim.hero.qi==0 and sim.hero.companion.uid>0 and sim.hero.companion.uid<=x.lives.serial,"contract registered")
		check(not den.tame(c,0,0),"one owner per cub")
		var copy:=Sim.Province.new(area.land,0)
		check(copy.restore(area.save_state()) and not copy.spirits.nursery.has(0),"no duplicate after reload")
		area.advance(1)
		check(c.rank==31 and c.pills[2]==0,"assisted breakthrough "+area.land.NAME)
		check(unaided.rank==31 or unaided.years_lost>0,"natural attempt at the core boundary")
		area.advance(60)
		var owners:=0
		for p in area.people:
			if p.cultivation.companion.species>=0:
				owners+=1
		print(area.land.NAME," · owners at day 60 = ",owners)
		check(owners>0,"daily residents seek nearby cubs")
		copy=Sim.Province.new(area.land,60)
		check(copy.restore(area.save_state()),"restore residents with pets")
		area.advance(90)
		copy.advance(90)
		check(area.save_state()==copy.save_state(),"repeatable litters and contracts")
	var woods=Sim.Province.Spirits.new(sim.provinces[Sim.Terrain.Lake.ID].land,1)
	var before:=veteran.qi
	check(woods.tame(veteran,0,1) and woods.tame(veteran,1,1),"two contracts with an inactive Leshy")
	check(veteran.qi==before-2*C.Companion.COST and not veteran.can_bond(),"two costs, no third slot")
	var restored:=C.new()
	check(restored.restore_state(veteran.save_state()) and restored.second_companion.species>=0,"persist both pets")
	if not failed:
		print("PASS: common practice, advancement and contracts across populated provinces")
	quit(1 if failed else 0)
