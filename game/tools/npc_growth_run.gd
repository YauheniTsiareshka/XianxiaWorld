extends SceneTree
# godot --headless --path game --script res://tools/npc_growth_run.gd -- OUTPUT DAYS full|regions
const Sim=preload("res://world_simulation.gd")
const Generator=preload("res://world_generator.gd")
const STEP:=5.0
var sim:=Sim.new()
var clock:Array[int]=[]
var out:FileAccess
var crane_sales:=0
var crane_units:=0
var mode:String
const Archive=preload("res://game_save.gd")
var folder:String

func _initialize():
	run.call_deferred()

var crane:={}
func add_event(key:String) -> void:
	crane[key]=crane.get(key,0)+1

var double_owners:={}
var double_events:=0

func collect_pair(c) -> void:
	if c.second_companion.species<0:return
	var m=sim.migration
	for id in m.links:
		if id==m.CRANE:
			for p in sim.society.living:
				if p.cultivation==c:
					record_pair(p.uid,p.person_name,id,c)
					return
		elif sim.provinces.has(id):
			for p in sim.provinces[id].people:
				if p.cultivation==c:
					record_pair(p.uid,p.name,id,c)
					return
		var groups:=[m.housed.get(id,[])]
		for v in m.growth.areas[id].villages:groups.append(v.members)
		for g in m.bands[id]:groups.append(g.members)
		for list in groups:
			for p in list:
				if p.get("cultivation")==c:
					record_pair(p.uid,p.name,id,c)
					return

func record_pair(uid:String,title:String,id:int,c) -> void:
	double_events+=1
	if not double_owners.has(uid):
		double_owners[uid]=[floori(sim.elapsed/Sim.SECONDS_PER_DAY),title,id,c.companion.species,c.second_companion.species]

func student(row:Dictionary,c,name:String) -> void:
	if c==null:return
	var n:int=c.manual_levels[Sim.Cultivation.LESHY]
	row.owners+=int(c.companion.species>=0)
	if not n:return
	row.students+=1
	row.bonded+=int(c.companion.species>=0)
	row.qualified+=int(n>=30)
	row.pairs+=int(c.second_companion.species>=0)
	if n>row.peak:
		row.peak=n
		row.leader=name

func school() -> Dictionary:
	var m=sim.migration
	var row:={"owners":0,"students":0,"bonded":0,"qualified":0,"pairs":0,"peak":0,"leader":"","hired":0,"defended":0,"failed":0}
	for p in sim.society.living:student(row,p.cultivation,p.person_name)
	for area in sim.provinces.values():
		for k in ["hired","defended","failed"]:row[k]+=area.watch.get(k)
		for p in area.people:
			if p.life.death_day<0 and not area.emigrants.has(p.id):student(row,p.cultivation,p.name)
	var lists:=[m.road]
	lists.append_array(m.housed.values())
	for id in m.links:
		for v in m.growth.areas[id].villages:lists.append(v.members)
		for g in m.bands[id]:lists.append(g.members)
	for group in lists:
		for p in group:
			if p.has("cultivation"):student(row,p.cultivation,p.name)
			elif p.has("training"):
				var c:=Sim.Cultivation.new()
				if c.restore_state(p.training):student(row,c,p.name)
	return row

func watch_spirits() -> void:
	var x=sim.society.expeditions
	crane.born=x.nursery.size()
	x.second_bond.connect(collect_pair)
	for id in sim.migration.links:
		var area=sim.migration.habitat(sim,id)
		if area!=null:area.second_bond.connect(collect_pair)
	x.lives.ranges.event.connect(func(kind,_detail):
		var key:String={"birth":"born","hunt":"hunts","roam":"roamed","crown":"crowns","conquer":"changes","tame":"tamed"}.get(kind,"")
		if key!="":add_event(key))
	x.lives.change.connect(func(kind,d):
		if kind=="evolve" and d.mode!="bound":add_event("first" if d.stage==1 else "final")
		if kind in ["tame_wild","rebind"]:add_event("adopted"))
	x.lives.ranges.war.action.connect(func(kind,d):
		if kind=="challenge":add_event("duels")
		if kind=="attack":
			add_event("attacks")
			if d.target>=0 and sim.society.all_people[d.target].task in [&"merchant",&"freight"]:add_event("caravans"))
	x.missions.event.connect(func(kind,_id,_i,_side,_goods):
		if kind=="win":add_event("loot"))

func profile_area(id:int) -> Dictionary:
	var den=sim.migration.habitat(sim,id)
	if den!=null:return den.census()
	var x=sim.society.expeditions
	var data:=crane.duplicate()
	data.merge({"free":x.lives.free.size(),"cubs":x.nursery.size(),"dens":x.sites.size(),"lords":0,"packs":0,"mature":0,"adult":0,"rulers":0})
	for g in x.lives.ranges.grounds:
		data.lords+=int(g.lord)
		data.packs+=int(not g.pack.is_empty())
		data.rulers+=int(g.ruler!=0)
	for a in x.lives.free.values():
		data.mature+=int(a.beast.stage()==2)
		data.adult+=int(a.beast.stage()==1)
	return data

func group():
	return {"n":0,"sum":0,"peak":0,"at10":0,"above10":0,"ready":0,"years_lost":0,"pets":0,"best":""}

func count(a:Dictionary,p:Dictionary):
	var r:int=p.rank
	a.n+=1
	a.sum+=r
	a.at10+=int(r==10)
	a.above10+=int(r>10)
	if r>a.peak:
		a.peak=r
		a.best=p.name
	var state=p.cultivation.save_state() if p.has("cultivation") else p.get("training",{})
	a.years_lost+=state.get("years_lost",0)
	a.ready+=int(state.get("breakthrough",0)>=Sim.Cultivation.BREAKTHROUGH_TARGET)
	a.pets+=int(state.has("companion"))

func report(day:int):
	var m=sim.migration
	var village=group()
	var band=group()
	var live=group()
	var homes=0
	var cities=0
	var squads=0
	var forts=0
	var pupils=0
	var roster={}
	var duplicates=0
	for id in m.links:
		for v in m.growth.areas[id].villages:
			homes+=1
			cities+=int(v.city>0)
			for p in v.members:
				count(village,p)
				pupils+=int(p.student)
				duplicates+=int(roster.has(p.key))
				roster[p.key]=true
		for g in m.bands[id]:
			squads+=1
			forts+=int(g.fort>0)
			for p in g.members:
				count(band,p)
				duplicates+=int(roster.has(p.key))
				roster[p.key]=true
	for g in sim.society.bands:
		for p in g.members:
			if p.alive:
				count(live,{"rank":p.cultivation.rank if p.cultivation!=null else 0,"name":p.person_name})
	var sorted=clock.duplicate()
	sorted.sort()
	var result={"day":day,"mode":mode,"crane_day":sim.society.last_day,"us":clock.reduce(func(a,b):return a+b,0),
		"p95":sorted[ceili(day*0.95)-1],"last10":clock.slice(-10),"village":village,"band":band,"crane_band":live,"sites":homes,
		"cities":cities,"squads":squads,"forts":forts,"pupils":pupils,"duplicates":duplicates,"gang_stats":m.gangs.stats}
	result.freight={"crane_sales":crane_sales,"crane_units":crane_units}
	result.regions={}
	result.spirits={}
	for territory in sim.provinces.values():
		if territory.yin!=null:result.yin=territory.yin.report()
	result.school=school()
	result.dual=double_owners
	result.double_events=double_events
	result.humans=m.fauna.humans
	result.fauna=m.fauna.stats
	result.territories=m.fauna.claims.size()
	result.in_transit=m.fauna.journeys.size()
	result.totals={}
	for id in m.links:
		var info:={}
		for v in m.growth.areas[id].villages:
			if not v.has("freight"):continue
			for k in m.growth.Trade.STATS:
				info[k]=info.get(k,0)+v.freight[k]
				result.freight[k]=result.freight.get(k,0)+v.freight[k]
		result.regions[id]=info
		var census:=profile_area(id)
		result.spirits[id]=census
		for k in census:result.totals[k]=result.totals.get(k,0)+census[k]
		if sim.provinces.has(id):info.supply=sim.provinces[id].deliveries
		for v in m.growth.areas[id].villages:
			if v.has("freight"):info.beast_loss=info.get("beast_loss",0)+v.freight.get("beast_loss",0)
	out.store_line(JSON.stringify(result))
	out.flush()
	print(mode," ",day," days ",result.us/1000000.0,"s ",homes," sites ",village.n," people ",band.n," outlaws ",live.n," in Crane ",duplicates," duplicate keys")

func run():
	var args=OS.get_cmdline_user_args()
	if args.size() not in [3,4] or args[2] not in ["regions","full"] or int(args[1])<1:
		quit(1)
		return
	folder=args[0]
	mode=args[2]
	var archive:=args.size()==4 and args[3]=="archive"
	if args.size()==4 and (not archive or mode!="full"):
		quit(1)
		return
	var days:=int(args[1])
	var path=folder.path_join("results.jsonl")
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		quit(1)
		return
	out=FileAccess.open(path,FileAccess.WRITE)
	if not out:
		quit(1)
		return
	var world:Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	watch_spirits()
	sim.society.freight_delivered.connect(func(_city,count):
		crane_sales+=1
		crane_units+=count)
	for day in range(1,days+1):
		var begin=Time.get_ticks_usec()
		if mode=="full":
			for i in roundi(Sim.SECONDS_PER_DAY/STEP):
				sim.advance(STEP)
		else:
			sim.elapsed=Sim.START_TIME+day*Sim.SECONDS_PER_DAY
			sim.advance_regions()
		clock.append(Time.get_ticks_usec()-begin)
		if sim.migration.day!=day or (mode=="full" and sim.society.last_day!=day):
			printerr("ERROR: clock mismatch")
			quit(1)
			return
		if day%10==0 or day==days:
			if not sim.migration.unique_owners(sim.society,sim.provinces,sim.distant,sim.hero):
				printerr("ERROR: inconsistent roster on day ",day)
				quit(1)
				return
			report(day)
		if archive and (day%20==0 or day==days):
			var slot:=folder.path_join("day-%04d.sav"%day)
			var snap:Dictionary=sim.save_state()
			if FileAccess.file_exists(slot) or Archive.write(slot,snap,false)!=OK or Archive.read(slot).get("migration",{}).get("day")!=day:
				printerr("ERROR: archive ",day)
				quit(1)
				return
			print("archive ",day)
		elif not archive and day in [30,100,days]:
			var data=sim.save_state() if mode=="full" else sim.migration.save_state()
			var bytes=var_to_bytes(data)
			var f=FileAccess.open(folder.path_join("day%d.bin"%day),FileAccess.WRITE)
			f.store_buffer(bytes)
			f.close()
			print("checkpoint ",day," ",bytes.size()," bytes")
	out.close()
	print("PASS ",mode," ",days)
	quit()
