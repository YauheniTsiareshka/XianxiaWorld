extends SceneTree
# Inspect binary snapshots, including contracts that belong to travelling NPCs.
const Sim=preload("res://world_simulation.gd")
const Generator=preload("res://world_generator.gd")
const C=Sim.Cultivation

func _initialize() -> void:
	run.call_deferred()

func inspect(out:Dictionary,uid:String,name:String,c,area:int,place:String) -> void:
	if c==null:return
	var row:={"name":name,"id":uid,"area":area,"place":place,"rank":c.rank,"manual":c.manual_levels[C.LESHY],
		"main":C.MANUALS[c.active_manual].name if c.active_manual>=0 else "","level":0,"pets":[]}
	if c.active_manual>=0:row.level=c.manual_levels[c.active_manual]
	for b in [c.companion,c.second_companion]:
		if b.species>=0:row.pets.append(b.title(0))
	if row.manual>0:
		# Cost of the remaining book levels, excluding breakthrough readiness.
		var cost:=0.0
		for n in range(row.manual,30):cost+=(24.0+6.0*n)*C.knowledge_multiplier(n+1)
		row.remaining=ceili(maxf(0,cost-c.manual_progress[C.LESHY]))
		out.students.append(row)
	if uid.begins_with("spirit/"):out.awakened.append(row)
	if row.pets.size()==2:out.pairs.append(row)

func list_people(out:Dictionary,people:Array,id:int,where:String) -> void:
	for p in people:
		if p.has("cultivation"):inspect(out,p.uid,p.name,p.cultivation,id,where)
		elif p.has("training"):
			var c:=C.new()
			if c.restore_state(p.training):inspect(out,p.uid,p.name,c,id,where)

func report(sim) -> Dictionary:
	var m=sim.migration
	var out:={"day":m.day,"students":[],"awakened":[],"pairs":[],"watch":{},"all":m.fauna.humans,
		"control":m.fauna.claims,"in_transit":m.fauna.journeys.size()}
	for p in sim.society.living:inspect(out,p.uid,p.person_name,p.cultivation,17,p.role)
	for id in sim.provinces:
		var area=sim.provinces[id]
		var w=area.watch
		out.watch[id]=[w.hired,w.defended,w.failed,area.deliveries]
		for p in area.people:
			if p.life.death_day<0 and not area.emigrants.has(p.id):
				inspect(out,p.uid,p.name,p.cultivation,id,area.land.sites[p.home].name+" · "+p.role)
	for id in m.links:
		list_people(out,m.housed.get(id,[]),id,"Региональный центр")
		for v in m.growth.areas[id].villages:list_people(out,v.members,id,v.name)
		for g in m.bands[id]:list_people(out,g.members,id,"Шайка №%d"%g.id)
	list_people(out,m.road,0,"В дороге")
	out.students.sort_custom(func(a,b):return a.manual>b.manual)
	return out

func run() -> void:
	var world=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var ok:=true
	for path in OS.get_cmdline_user_args():
		var data=bytes_to_var(FileAccess.get_file_as_bytes(path))
		var sim:=Sim.new()
		sim.load_map(world)
		if not sim.restore_state(data):
			print("FAIL restore ",path)
			ok=false
			continue
		var m=sim.migration
		var out:=report(sim)
		out.same=m.save_state()==data.migration
		out.owners=m.unique_owners(sim.society,sim.provinces,sim.distant,sim.hero)
		for id in sim.provinces:
			if sim.provinces[id].save_state()!=data.provinces[id]:out.same=false
		out.same=out.same and sim.society.expeditions.lives.save_state()==data.region.society.expeditions.lives
		print(JSON.stringify(out))
		ok=ok and out.same and out.owners
	quit(0 if ok else 1)
