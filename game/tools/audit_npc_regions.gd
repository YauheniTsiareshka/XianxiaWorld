extends SceneTree

# Diagnostic scenarios only. No user save, player preferences or clock files.
# godot --headless --path game --script res://tools/audit_npc_regions.gd
const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const C = Sim.Cultivation
const Data = preload("res://world_data.gd")
const Craft = preload("res://region_workshops.gd")
const Routes = preload("res://ancient_routes.gd")

func world(seed_value:int):
	var sim = Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(seed_value))))
	print("world ",seed_value," detailed=",sim.town!=null," provinces=",sim.provinces.keys(),
		" aggregate=",sim.distant.areas.size()," wars=",sim.relations.wars.size())
	return sim

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim=world(41723)
	for id in sim.provinces:
		var area=sim.provinces[id]
		print("area ",id," inhabitants=",area.population," sites=",area.accounts.size(),
			" dens=",area.spirits.sites.size()," border=",area.crossing!=null,
			" invasion=",area.crossing!=null and area.crossing.campaign!=null)
	print("roster=",sim.society.living.size()," cities=",sim.town.portals.size()," schools=",Sim.Society.Roster.SECT_COUNT,
		" exits=",Routes.EXITS.map(func(e):return e.region))
	# Hold the starting population fixed. No migration or detailed combat here.
	for id in sim.provinces:
		var area=Sim.Province.new(sim.provinces[id].land,0)
		area.advance(200)
		var stores:=0
		var inventories:=0
		var skills:=[0,0]
		for a in area.accounts:
			stores+=a.pills
		for p in area.people:
			for count in p.cultivation.pills:
				inventories+=count
			skills[0]=maxi(skills[0],p.cultivation.alchemy.skill)
			skills[1]=maxi(skills[1],p.cultivation.forging.skill)
		print("day 200 area ",id," generic_pills=",stores," personal_stage_pills=",inventories,
			" max_alchemy_forging=",skills," deliveries=",area.deliveries)
	if not probe_move(sim):
		quit(1)
		return
	probe_craft(sim)
	probe_trade(sim)
	world(41724)
	var regional=world(41723)
	var old_day=regional.society.last_day
	regional.elapsed=Sim.START_TIME+3*Sim.SECONDS_PER_DAY
	regional.advance_regions()
	print("regions-only day=",regional.migration.day," crane_day_before=",old_day," crane_day_after=",regional.society.last_day,
		" crane_port=",Data.CRANE_REGION in regional.migration.ports," crane_passengers=",regional.migration.ships[Data.CRANE_REGION])
	print("AUDIT END")
	quit()

func probe_move(sim) -> bool:
	# Use the actual passenger packet and arrival handlers, with a known payload.
	var m=sim.migration
	var c:=C.new(8)
	c.learn_manual(C.LESHY)
	c.manual_levels[C.LESHY]=7
	c.manual_progress[C.LESHY]=5.0
	c.pills[0]=1
	var fox:=C.Companion.new()
	fox.species=2
	if not c.bond_with(fox):
		printerr("invalid fixture")
		return false
	var packet:Dictionary=m.passenger(Data.LAKE_REGION,0)
	packet.native=true
	packet.rank=c.rank
	packet.training=c.save_state()
	for id in [Data.SAND_REGION,Data.CRANE_REGION]:
		if not m.accept(sim,id,packet.duplicate(true)):
			print("area ",id," no vacancy")
			continue
		var resident=sim.provinces[id].people.back() if sim.provinces.has(id) else sim.society.all_people.back()
		print("arrival ",id," cultivation preserved=",resident.cultivation.save_state()==packet.training)
	var v:={"members":[],"cash":0,"level":1,"stock":0,"unsafe":0,"since":0,"guard":0}
	m.growth.Domains.initialize(v)
	m.growth.admit(v,packet.duplicate(true))
	for day in range(1,201):
		m.domains.civic(sim,Data.LAKE_REGION,v,m.growth.areas[Data.LAKE_REGION],day)
	print("new village member after 200 civic days rank=",v.members[0].rank," leshy=",v.members[0].cultivation.manual_levels[C.LESHY]," pet=",v.members[0].cultivation.companion.species)
	var remote:int=sim.distant.areas.keys()[0]
	var a:Dictionary=sim.distant.areas[remote]
	var count:int=a.lifetimes.size()
	var accepted:bool=m.accept(sim,remote,packet.duplicate(true))
	print("aggregate ",remote," accepted=",accepted," lifetimes_delta=",a.lifetimes.size()-count,
		" row_type=",type_string(typeof(a.lifetimes.front())))
	for native in [true,false]:
		var member:=packet.duplicate(true)
		member.native=native
		member.practice=0
		if not native: member.erase("training")
		for i in 16: m.gangs.rise(member,i+1)
		print("gang 16 training events native=",native," rank=",member.rank)

	return true

func probe_craft(sim) -> void:
	sim.hero=C.new(31)
	sim.hero.learn_manual(C.HEAVENLY_FORGE)
	sim.hero.manual_levels[C.HEAVENLY_FORGE]=31
	sim.hero.forging.skill=100
	sim.hero_point=sim.provinces[Data.WINTER_REGION].land.sites[0].point
	for item in [C.Equipment.MIRROR,C.Equipment.CRANE]:
		sim.ore.fill(100)
		sim.beast_materials.fill(100)
		var before=sim.ore.duplicate()
		var allowed:=Craft.can_forge(Data.WINTER_REGION,sim.hero,sim.beast_materials,item,sim.ore)
		sim.craft_equipment(item)
		print("winter item=",C.Equipment.NAMES[item]," local_rule=",allowed," player_spent_ore=",before!=sim.ore)

# Same initial resources and distances, change only aggregate trade eligibility.
func probe_trade(sim) -> void:
	for peaceful in [false,true]:
		var remote=Sim.Distant.new()
		remote.setup(sim.region_layout,41723,Sim.START_TIME/Sim.SECONDS_PER_DAY,
			Sim.SECONDS_PER_DAY,Data.CRANE_REGION,sim.provinces.keys())
		if peaceful:
			for a in remote.areas:
				for b in remote.areas:
					if a<b: remote.relations.set_hostile(a,b,false)
		remote.advance(200.0)
		var deliveries:=0
		var sold:=0
		for a in remote.areas.values():
			deliveries+=a.deliveries
			sold+=a.sold
		print("day 200 aggregate peace=",peaceful," deliveries=",deliveries," sold=",sold)
