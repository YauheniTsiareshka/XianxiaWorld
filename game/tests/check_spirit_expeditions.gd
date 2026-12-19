extends "res://tests/check_hundred_days.gd"

const C = Sim.Cultivation
const Gear = Sim.Equipment
const Style = preload("res://wanderer_scroll_style.gd")

func run() -> void:
	var world = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var x := sim.society.expeditions
	var i := 0
	sim.hero_point = x.cub(i)
	x.act(sim,"tame")
	check(sim.hero.companion.species == -1,"need a manual")
	sim.hero.learn_manual(0)
	var qi := sim.hero.qi
	x.act(sim,"tame")
	check(sim.hero.companion.species == 0 and sim.hero.qi == qi-100,"one contract")
	check(not x.tame(C.new(),i,0),"no shared cub")
	check(sim.hero.movement_speed_multiplier()>1.05,"travel")
	var b := sim.hero.companion
	var base := b.power(sim.hero)
	check(b.assist(sim.hero,sim.elapsed,Vector2(13,0)) == 0,"range")
	check(b.assist(sim.hero,sim.elapsed,Vector2.ONE) >= base and b.assist(sim.hero,sim.elapsed+2,Vector2.ONE)==0,"cooldown")
	sim.hero.practice(0.25,1.0)
	check(b.bond >= 0.5,"growth")
	b.grow(60)
	check(b.stage(21)==0,"owner rank alone cannot evolve a cub")
	b.spirit=40.0
	check(b.stage(1)==1,"first independent evolution")
	b.spirit=125.0
	check(b.stage(1)==2,"second independent evolution")
	sim.hero_point = x.door(i)
	while sim.elapsed < sim.SECONDS_PER_DAY + 30:
		sim.advance(5.0)
	check(x.open(i,1) and not x.open(i,4),"three day window")
	check(x.actions(sim).size()==1,"gate action")
	x.act(sim,"enter")
	x.act(sim,"rune"+str(x.rune(i)))
	check(x.trials.get(-1,{}).get("room",0) == 1,"cannot rush trial")
	sim.advance(6.1)
	sim.hero_point = x.seal(i,(x.rune(i)+1)%3)
	x.act(sim,"rune"+str((x.rune(i)+1)%3))
	check(not x.trials.has(-1),"wrong seal repels hero")
	sim.hero_point = x.door(i)
	x.act(sim,"enter")
	sim.advance(6.1)
	sim.hero_point = x.seal(i,x.rune(i))
	x.act(sim,"rune"+str(x.rune(i)))
	check(x.status(sim).contains("Сокровищница"),"vault room")
	var state = bytes_to_var(var_to_bytes(sim.save_state()))
	check(sim.restore_state(state),"save in vault")
	x = sim.society.expeditions
	check(x.trials.get(-1,{}).get("room",0)==2 and sim.hero.companion.bond==60,"restore trial and companion")
	sim.advance(5.1)
	x.act(sim,"claim")
	check(sim.scrolls[C.PACT] == 0,"must walk to chest")
	sim.hero_point = x.tomb(i)
	x.act(sim,"claim")
	x.act(sim,"claim")
	check(sim.scrolls[C.PACT]==1 and sim.study_scroll(C.PACT),"single manual")
	sim.hero.select_manual(C.PACT)
	check(sim.hero.combat_manual()==0 and Style.manual_icon(C.PACT)!=null,"manual has sigil, preserves combat")
	var power := sim.hero.companion.power(sim.hero)
	sim.hero.select_manual(0)
	check(sim.hero.companion.power(sim.hero)==power,"passive survives manual change")
	var s := sim.society
	i = 1
	x.sites[i].opened = 1
	sim.hero_point = x.door(i)
	x.act(sim,"enter")
	var rival
	for p in s.living:
		if p.cultivation != null and p.cultivation.qi >= x.COST:
			rival = p
			break
	var id:int = rival.social_id
	check(x.enter(s,i,id,rival.cultivation,1),"parallel competitor")
	sim.advance(6.1)
	sim.hero_point = x.seal(i,x.rune(i))
	x.act(sim,"rune"+str(x.rune(i)))
	check(x.solve(s,id,rival.cultivation,x.rune(i),1,x.seal(i,x.rune(i))),"rival solved")
	sim.advance(12.1)
	var before:int = rival.cultivation.gear.owned[Gear.FANG]
	var previous:Vector2 = rival.point
	rival.point = x.tomb(i)
	x.claim(s,id,rival.cultivation,1,rival)
	rival.point = previous
	sim.hero_point = x.tomb(i)
	x.act(sim,"claim")
	check(rival.cultivation.gear.owned[Gear.FANG]==before+1 and sim.hero.gear.owned[Gear.FANG]==0 and x.trials.is_empty(),"winner takes all")
	check(sim.restore_state(sim.save_state()),"load after competition")
	state = sim.save_state()
	state.hero.companion.species = 99
	check(not sim.restore_state(state),"invalid bond")
	check_hits()
	check_old_book()
	if not failed: print("PASS: contracts, evolution, secret rooms, races and saving")
	quit(int(failed))

func check_hits() -> void:
	var target = sim.wildlife._beasts.values().front()
	target.hp = 5000.0
	target.qi = 0.0
	sim.hero_point = target.point + Vector2.UP
	var hit := {"type":target.kind,"id":target.id}
	sim.region_damage(hit,10.0)
	check(target.hp == 4990.0 - sim.hero.companion.power(sim.hero),"hero assisted hit")
	var after:float = target.hp
	sim.region_damage(hit,10.0)
	check(target.hp == after-10.0,"hero attack cooldown")
	var p := sim.society.sect.find_member(&"disciple")
	p.point = target.point + Vector2.LEFT
	p.cultivation = C.new(11)
	var c := p.cultivation
	check(c.companion.bind(c,2),"NPC contract")
	var result := []
	var callback := func(amount:float,_origin:Vector2): result.append(amount)
	sim.apply_npc_hit(p,target,callback,true,20.0)
	sim.apply_npc_hit(p,target,callback,false,20.0)
	check(result == [20.0,20.0+c.companion.power(c)],"NPC duel and hunt")
	c.gear.owned[Gear.FANG] = 1
	var before := c.companion.power(c)
	c.gear.auto_equip(c)
	check(c.companion.power(c) == before+120,"relic")

func check_old_book() -> void:
	var old := C.new(35).save_state()
	old.ability_levels.resize(40)
	old.ability_experience.resize(40)
	old.manual_levels.resize(C.PACT)
	old.manual_progress.resize(C.PACT)
	old.equipment.worn.resize(Gear.FANG)
	old.equipment.owned.resize(Gear.FANG)
	var c := C.new()
	check(c.restore_state(old) and c.manual_levels[C.STAR] == 35 and c.manual_levels[C.PACT] == 0 and c.gear.owned[Gear.FANG]==0,"earlier equipment and manual ids")
	var loot := C.expand_loot({"scrolls":old.manual_levels,"artifacts":old.equipment.owned})
	check(loot.scrolls.size()==C.MANUALS.size() and loot.artifacts.size()==Gear.NAMES.size(),"inventory expansion")
