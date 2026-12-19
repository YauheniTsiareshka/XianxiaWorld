extends SceneTree
# Inspect binary snapshots produced by npc_growth_run.gd, not the live campaign.
const Sim=preload("res://world_simulation.gd")
const Generator=preload("res://world_generator.gd")

func _initialize() -> void:
	run.call_deferred()

func group() -> Dictionary:
	return {"ranks":{},"learned":0,"higher":0,"missing":0,"native":0,
		"strongest":0,"title":"","site":0,"skills":0,"max_skill":0,"studying":0,"foreign":0}

func inspect(g:Dictionary,p:Dictionary,id:int) -> void:
	g.ranks[p.rank]=g.ranks.get(p.rank,0)+1
	g.native+=int(p.get("native",false))
	g.foreign+=int(p.origin!=id)
	if p.rank>g.strongest:
		g.strongest=p.rank
		g.title=p.name
		g.site=id
	if not p.has("training"):return
	g.learned+=1
	var t:Dictionary=p.training
	var advanced:=false
	for i in t.manual_levels.size():
		if t.manual_levels[i]>0 and Sim.Cultivation.MANUALS[i].ceiling>10:advanced=true
	g.higher+=int(advanced)
	if p.rank==10 and not advanced:g.missing+=1
	var level:int=0
	for k in t.ability_levels:level=maxi(level,k)
	g.skills+=int(level>1)
	g.max_skill=maxi(g.max_skill,level)
	for x in t.ability_experience:
		if x>0:
			g.studying+=1
			break

func run() -> void:
	var args=OS.get_cmdline_user_args()
	var profile:=not args.is_empty() and args[0]=="--profile"
	if profile:args=args.slice(1)
	var world:Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var ok:=true
	for path in args:
		var data=bytes_to_var(FileAccess.get_file_as_bytes(path))
		var full:bool=data.has("migration")
		var m:Dictionary=data.migration if full else data
		var sim:=Sim.new()
		sim.load_map(world)
		var start:=Time.get_ticks_usec()
		var loaded:=sim.restore_state(data) if full else sim.migration.restore(m,m.day)
		var took:=Time.get_ticks_usec()-start
		var same:bool=loaded and sim.migration.save_state()==m
		var result:={"day":m.day,"full":full,"loaded":loaded,"same":same,"load_us":took,
			"road":m.road.size(),"sites":group(),"bands":group(),"pupils":group(),"remote":group(),"regions":{},"founders":m.realms.founders,"settled_outlaws":m.realms.stats.settled,
			"schools":0,"fort_towns":0,"leaders":[],"origins":{},"former":group()}
		if full:
			result.detailed=data.region.society.living.size()
			result.initial_provinces=0
			for area in data.provinces.values():
				for a in area.accounts:result.initial_provinces+=a.living
		for id in m.growth.areas:
			var row:={"residents":0,"village_sum":0,"outlaws":0,"band_sum":0,"immigrant":0,"pupils":0,"sites":0,"cities":0}
			for v in m.growth.areas[id].villages:
				row.sites+=1
				result.schools+=int(v.master!=0)
				result.fort_towns+=int(v.source=="fort")
				row.cities+=int(v.city>0)
				for p in v.members:
					row.residents+=1
					if not result.origins.has(p.origin):result.origins[p.origin]=[0,0]
					result.origins[p.origin][0]+=1
					if p.get("outlaw",false):inspect(result.former,p,id)
					row.village_sum+=p.rank
					row.immigrant+=int(id!=p.origin)
					inspect(result.sites,p,id)
					if p.student:
						row.pupils+=1
						inspect(result.pupils,p,id)
			for g in m.bands[id]:
				for p in g.members:
					row.outlaws+=1
					if not result.origins.has(p.origin):result.origins[p.origin]=[0,0]
					result.origins[p.origin][1]+=1
					if p.rank>=7:result.leaders.append([p.name,p.origin,id,p.rank,p.joined,p.practice,p.key==g.leader])
					row.band_sum+=p.rank
					inspect(result.bands,p,id)
			for p in m.get("housed",{}).get(id,[]):inspect(result.remote,p,id)
			result.regions[id]=row
		if profile and full and loaded:result.playback=playback(sim)
		print("SNAPSHOT ",JSON.stringify(result))
		ok=ok and loaded and same
	quit(0 if ok else 1)

# Same simulated delta as x3 at 60 Hz. CPU time only, no rendering or UI.
func playback(sim:Sim) -> Dictionary:
	for i in 60:sim.advance(3.0/60.0)
	var steps:Array[int]=[]
	var total:=0
	var slow:=0
	sim.society.profile_ticks=true
	sim.society.timings.clear()
	for i in 600:
		var start:=Time.get_ticks_usec()
		sim.advance(3.0/60.0)
		var elapsed:=Time.get_ticks_usec()-start
		total+=elapsed
		slow+=int(elapsed>16667)
		steps.append(elapsed)
	steps.sort()
	return {"mean_us":total/600.0,"p95_us":steps[569],"slow":slow,
		"parts_us":sim.society.timings,"threaded":sim.society.threaded_npcs,
		"cpu":OS.get_processor_name(),"threads":OS.get_processor_count()}
