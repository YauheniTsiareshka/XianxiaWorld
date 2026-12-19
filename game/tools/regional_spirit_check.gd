extends SceneTree
# Check full snapshots from npc_growth_run.gd on the same generated map.
const Sim=preload("res://world_simulation.gd")
const Generator=preload("res://world_generator.gd")

func _initialize() -> void:
	run.call_deferred()

func count(row:Dictionary,c) -> void:
	if c==null or c.companion.species<0:return
	row.owners+=1
	for b in [c.companion,c.second_companion]:
		if b.species<0:continue
		row.pets+=1
		row.top+=int(b.stage()==2)

func roster(row:Dictionary,list:Array) -> void:
	for p in list:
		if p.has("cultivation"):count(row,p.cultivation)
		elif p.has("training"):
			var c:=Sim.Cultivation.new()
			if c.restore_state(p.training):count(row,c)

func inspect(sim,id:int) -> Dictionary:
	var m=sim.migration
	var den=m.habitat(sim,id)
	var result:={"owners":0,"pets":0,"top":0,"best":"","hunts":-1,"trophies":[],"mature":[0,0,0]}
	if id==17:
		for p in sim.society.living:count(result,p.cultivation)
	elif sim.provinces.has(id):
		var area=sim.provinces[id]
		for p in area.people:
			if p.life.death_day<0 and not area.emigrants.has(p.id):count(result,p.cultivation)
	if den!=null:result.trophies=den.history.slice(-2)
	roster(result,m.housed.get(id,[]))
	for v in m.growth.areas[id].villages:roster(result,v.members)
	for g in m.bands[id]:roster(result,g.members)
	var wild:Dictionary=den.free if den!=null else sim.society.expeditions.lives.free
	for a in wild.values():
		if a.beast.stage()==2:result.mature[a.beast.species]+=1
		if a.beast.hunts>result.hunts:
			result.hunts=a.beast.hunts
			result.best=a.beast.title(0)
	return result

func trade(data:Dictionary) -> Dictionary:
	var totals:={"day":data.migration.day,"shipped":data.migration.growth.stats.shipped,"supply":{},"distant":{},"delivered":0,"trips":0,"lost":0,"sold":0}
	for id in data.provinces:
		totals.supply[id]=data.provinces[id].deliveries
		totals.delivered+=totals.supply[id]
	for id in data.distant:
		var a:Dictionary=data.distant[id]
		totals.distant[id]=[a.deliveries,a.lost,a.sold]
		totals.trips+=a.deliveries
		totals.lost+=a.lost
		totals.sold+=a.sold
	return totals

func run() -> void:
	var world=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var ok:=true
	var paths:=OS.get_cmdline_user_args()
	if paths.size()==1 and paths[0]=="--map":
		print(JSON.stringify(world.regions))
		quit(0)
		return
	var only_trade:=not paths.is_empty() and paths[0]=="--trade"
	if only_trade:paths=paths.slice(1)
	for path in paths:
		if not FileAccess.file_exists(path):
			print("FAIL file not found ",path)
			ok=false
			continue
		var data=bytes_to_var(FileAccess.get_file_as_bytes(path))
		if only_trade:
			print(JSON.stringify(trade(data)))
			continue
		var sim:=Sim.new()
		sim.load_map(world)
		if not sim.restore_state(data):
			print("FAIL restore ",path)
			ok=false
			continue
		var m=sim.migration
		var result:={"day":m.day,"owners":0,"pets":0,"top":0,"regions":{},
			"same":m.save_state()==data.migration,"provinces":{},"unique":m.unique_owners(sim.society,sim.provinces,sim.distant,sim.hero)}
		for id in sim.provinces:
			result.provinces[id]=sim.provinces[id].save_state()==data.provinces[id]
		ok=ok and result.same and result.unique and not result.provinces.values().has(false)
		for id in m.links:
			var row:=inspect(sim,id)
			result.regions[id]=row
			for key in ["owners","pets","top"]:result[key]+=row[key]
		result.trade=trade(data)
		result.road={"owners":0,"pets":0,"top":0}
		roster(result.road,m.road)
		print(JSON.stringify(result))
	quit(0 if ok else 1)
