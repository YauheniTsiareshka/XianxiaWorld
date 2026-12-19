extends "res://tests/check_hundred_days.gd"

const Gear = Sim.Equipment
const Craft = Sim.Society.Workshops
const A = Sim.HeroAbilities
var hits := []

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	check_regions()
	check_relics()
	check_player()
	check_npc()
	sim.hero.gear.ready_at = 0.0
	sim.launch_artifacts(null,&"training")
	check(sim.flights.size() == 2,"save during flight")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"world round trip")
	check(sim.hero.gear.swords == 2 and sim.hero.gear.used == 20 and sim.hero.gear.worn[Gear.JADE] == 1,"restored slots")
	check(sim.hero.gear.ready_at > sim.elapsed and sim.flights.is_empty(),"cooldown preserved")
	sim.distant.advance(60.0)
	var pairs := 0
	for region in sim.distant.areas.values():
		if region.crafted[2] > 0:
			pairs += 1
	print("Remote workshops with both specialties by day 60: ",pairs," / ",sim.distant.areas.size())
	check(pairs == sim.distant.areas.size() and pairs + sim.provinces.size() == 19 and sim.provinces.has(Sim.Terrain.Lake.ID) and sim.provinces.has(1) and sim.provinces.has(15),"regional production")
	if not failed:
		print("PASS: spiritual equipment, combat and workshops")
	quit(1 if failed else 0)

func check_regions() -> void:
	for rank in Gear.SWORDS:
		var c := Sim.Cultivation.new(1+rank*10)
		c.manual_levels[Sim.Cultivation.HEAVENLY_FORGE] = mini(c.rank,40)
		c.forging.skill = 100
		var bag := Craft.Loot.empty()
		bag[Craft.FANGS[0]] = 1
		bag[Craft.FANGS[2]] = Craft.TEETH[rank]-1
		bag[Craft.Loot.Item.CORE] = Craft.CORES[rank]
		var ore := Sim.Mines.empty()
		ore[(rank+1)%5] = 9
		check(not Craft.forge(17,c,bag,rank,sim.rng,ore) and Craft.fangs(bag) == Craft.TEETH[rank],"wrong metal cannot be used")
		ore[rank] = Craft.ORE[rank]
		check(Craft.forge(17,c,bag,rank,sim.rng,ore) and ore[rank] == 0 and c.gear.equip(c,rank),"rank-specific sword")
		check(Craft.fangs(bag) == 0 and bag[Craft.Loot.Item.CORE] == 0 and c.gear.used == Gear.COST[rank],"rank-specific cost")
	var products := {}
	for region in range(1,21):
		var menu := Craft.products(region)
		check(Craft.COMMON in menu and Craft.permitted(region,0),"common flying sword")
		check(menu.size() == 3,"two local products")
		for name in menu.slice(1):
			check(not products.has(name),"unique traditions")
			products[name] = true
		for id in [Gear.CRANE,Gear.FEATHER]:
			check(Craft.permitted(region,id) == (region == Sim.Town.REGION),"Crane specialties")
		var stock := {"pupils":1,"crafted":[0,0,0],"stock":[3,3]}
		for i in 4:
			Craft.work(region,stock)
		check(stock.crafted == [1,1,1],"production and resources")

func check_relics() -> void:
	var c := Sim.Cultivation.new(21)
	var g := c.gear
	g.owned.fill(1)
	var attack := c.attack()
	var defence := c.absorption()
	check(g.equip(c,Gear.RING) and g.equip(c,Gear.SHELL) and not g.equip(c,Gear.HEART),"two relics")
	check(c.attack() == attack+500 and c.absorption() == defence+300,"flat stats")
	g.remove(c,Gear.RING)
	g.remove(c,Gear.SHELL)
	var hp := c.max_hp()
	var qi := c.max_qi()
	check(g.equip(c,Gear.PEARL) and g.equip(c,Gear.HEART),"capacity relics")
	c.hp = c.max_hp()
	c.qi = c.max_qi()
	check(c.hp == hp+300 and c.qi == qi+10000,"extra hp and qi")
	g.remove(c,Gear.HEART)
	g.remove(c,Gear.PEARL)
	check(c.hp == hp and c.qi == qi,"unequip clamps resources")
	check(not g.equip(c,3),"stage limit")
	var speed := c.movement_speed_multiplier()
	var flow := c.purified_qi_rate(1.0)
	check(g.equip(c,Gear.BOOTS) and g.equip(c,Gear.SPRING),"movement and recovery")
	check(is_equal_approx(c.movement_speed_multiplier(),speed+0.15) and is_equal_approx(c.purified_qi_rate(1.0),flow*1.2),"movement and recovery effects")
	var save := g.save_state()
	save.worn[0] = 2
	check(not Gear.new().restore(save,c),"reject missing copies")

func check_player() -> void:
	var c := sim.hero
	var g := c.gear
	check(c.consciousness() == 0 and not g.equip(c,0),"untrained")
	check(sim.study_scroll(0) and g.equip(c,0),"starter")
	sim.beast_materials = Craft.Loot.drops("fox",1)
	check(not sim.craft_equipment(0) and Craft.fangs(sim.beast_materials) == 1,"no forging book")
	var keeper := sim.society.trading_post_keeper()
	sim.hero_point = keeper.point
	sim.silver = 2500
	check(sim.buy_forge_book(keeper,Sim.Cultivation.FORGING) and sim.silver == 0,"buy first book")
	check(sim.study_scroll(Sim.Cultivation.FORGING) and Craft.chance(c,0) == 63,"novice forge chance")
	c.select_manual(0)
	check(Craft.chance(c,0) == 63 and c.combat_manual() == 0,"retains forge training")
	sim.ore[0] = 6
	var probe := RandomNumberGenerator.new()
	probe.seed = 123
	var start := probe.state
	while probe.randi_range(0,99) < 63:
		start = probe.state
	sim.rng.state = start
	check(not sim.craft_equipment(0) and g.owned[0] == 1 and Craft.fangs(sim.beast_materials) == 0 and sim.ore[0] == 4 and c.forging.experience == 0,"failed attempt consumes materials only")
	c.forging.skill = 100
	sim.beast_materials = Craft.Loot.empty()
	sim.beast_materials[Craft.HIDES[0]] = 1
	check(not sim.craft_equipment(Gear.CRANE) and Craft.hides(sim.beast_materials) == 1,"no partial cost")
	check(sim.craft_equipment(Gear.FEATHER) and g.equip(c,Gear.FEATHER),"craft feather")
	sim.beast_materials = Craft.Loot.drops("fox",1)
	check(not Craft.forge(1,c,sim.beast_materials,Gear.CRANE,sim.rng,sim.ore),"no foreign recipe")
	check(sim.craft_equipment(Gear.CRANE) and g.equip(c,Gear.CRANE),"craft crane")
	check(g.active_count == 2 and g.used == 20 and c.consciousness() == 21 and not g.remove(c,Gear.FEATHER),"mixed loadout")
	var loaded := Gear.new()
	check(loaded.restore(g.save_state(),c) and loaded.worn == g.worn and loaded.active_count == 2,"restore mixed loadout")
	var legacy := g.save_state()
	legacy.owned.resize(Gear.CRANE)
	legacy.worn.resize(Gear.CRANE)
	check(loaded.restore(legacy,c) and loaded.swords == 1 and loaded.owned[Gear.CRANE] == 0,"restore existing equipment without regional items")
	sim.hero_point = A.TARGET_POINT + Vector2.DOWN*4
	var hp := c.max_hp()-20
	c.hp = hp
	sim.launch_artifacts(null,&"training")
	for f in sim.flights:
		f.advance(sim,0.6)
	check(c.hp == hp and sim.abilities.target_hp == A.TARGET_HP-85,"the training dummy cannot heal")
	sim.flights.clear()
	sim.abilities.target_hp = A.TARGET_HP
	g.ready_at = 0.0
	c.hp = c.max_hp()
	check(g.remove(c,Gear.CRANE) and g.remove(c,Gear.FEATHER),"release capacity")
	var bonus := c.knowledge_bonus_percent()
	check(g.equip(c,Gear.JADE) and c.knowledge_bonus_percent() == bonus+10,"jade")
	sim.beast_materials[Craft.FANGS[0]] = 1
	check(not sim.craft_equipment(Gear.JADE) and not sim.craft_equipment(1),"invalid recipe and stage")
	check(sim.craft_equipment(0) and Craft.fangs(sim.beast_materials) == 0 and not sim.craft_equipment(0),"forge once")
	check(not g.equip(c,0),"consciousness limit")
	g.owned[Gear.CRYSTAL] = 1
	check(g.equip(c,Gear.CRYSTAL) and g.equip(c,0) and not g.remove(c,Gear.CRYSTAL),"crystal dependency")
	sim.hero_point = A.TARGET_POINT + Vector2.DOWN*4
	c.qi = 0
	sim.launch_artifacts(null,&"training")
	check(sim.flights.is_empty(),"no qi")
	c.qi = c.max_qi()
	var before := c.qi
	check(sim.fire_basic_attack(Vector2.UP),"basic attack")
	check(sim.flights.size() == 2 and c.qi == before-2*Gear.QI[0],"pay on launch")
	sim.advance(0.1)
	check(sim.flights.size() == 2 and sim.abilities.target_hp == A.TARGET_HP,"travel time")
	sim.advance(0.2)
	var expected := A.TARGET_HP-maxf(1.0,c.attack()-A.TARGET_ABSORPTION)-2*(Gear.POWER[0]-A.TARGET_ABSORPTION)
	check(is_equal_approx(sim.abilities.target_hp,expected),"two independent hits")
	sim.advance(0.3)
	sim.launch_artifacts(null,&"training")
	check(sim.flights.is_empty() and is_equal_approx(sim.abilities.target_hp,expected),"return and cooldown")

func check_npc() -> void:
	var s := sim.society
	var p := s.new_traveler(sim.hero_point+Vector2.RIGHT*3)
	p.receive_artifact(Gear.JADE)
	p.begin_cultivation(0)
	p.begin_cultivation(Sim.Cultivation.FORGING)
	p.cultivation.forging.skill = 100
	p.ore[0] = 4
	check(p.cultivation.gear.worn[Gear.JADE] == 1,"mortal keeps find")
	p.beast_materials[Craft.FANGS[1]] = 1
	check(s.craft_equipment(p) and p.cultivation.gear.swords == 1,"NPC creates and equips")
	sim.queue_npc_attack(p,&"hero",1,5,func(amount,_point): hits.append(amount))
	for f in sim.flights:
		if f.actor == p:
			f.advance(sim,0.2)
			f.advance(sim,0.3)
	check(hits == [85.0],"NPC sword hits once")
	sim.clear_combat_visuals()
	p.beast_materials[Craft.HIDES[2]] = 1
	check(s.craft_equipment(p) and p.artifacts[Gear.FEATHER] == 1,"NPC creates feather")
	p.beast_materials = Craft.Loot.drops("wolf",1)
	check(s.craft_equipment(p) and p.cultivation.gear.worn[Gear.CRANE] == 1,"NPC creates and equips crane")
	p.cultivation.hp -= 30
	var before := p.cultivation.hp
	p.cultivation.gear.ready_at = 0.0
	sim.queue_npc_attack(p,&"hero",1,5,func(amount,_point): hits.append(amount))
	for f in sim.flights:
		f.advance(sim,0.2)
		check(p.cultivation.hp == before,"no early healing")
		f.advance(sim,0.3)
	check(hits == [85.0,85.0,60.0] and p.cultivation.hp == before+Gear.HEAL,"crane heals on return")
	sim.clear_combat_visuals()
	var body := s.damage_person(p,10000000,true)
	check(not p.alive and body.get("artifacts",Gear.empty())[0] == 1 and p.artifacts[0] == 0,"loot transferred")
