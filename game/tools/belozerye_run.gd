extends SceneTree

# godot --headless --path game --script res://tools/belozerye_run.gd -- OUTPUT [days] [regions|local|full]
# "regions" runs the game's daily regional economy and migration, without the Crane combat loop.
const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const C = Sim.Cultivation
const Lake = Sim.Terrain.Lake
const BOOKS := [C.LESHY, C.PERUN, C.VELES]
var sim := Sim.new()
var area: Sim.Province
var folder: String
var mode: String
var visits := 0
var finds := {}
var initial := {}
var reached := {}
var first_pet := {}
var second_pet := {}
var first_ready := {}
var advanced := {}
var previous := {}
var returned := {}
var former_ids := {}
var started: int
var samples: FileAccess
var log_file: FileAccess
var valid := true

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	valid = false
	printerr("FAIL ", reason)
	quit(1)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		return fail("missing output folder")
	folder = args[0]
	mode = args[2] if args.size()>2 else "regions"
	var last := int(args[1]) if args.size()>1 else 1000
	if not mode in ["local","regions","full"] or last<1:
		return fail("bad mode or duration")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK or FileAccess.file_exists(folder.path_join("daily.jsonl")):
		return fail("choose a fresh output folder")
	samples = FileAccess.open(folder.path_join("daily.jsonl"),FileAccess.WRITE)
	log_file = FileAccess.open(folder.path_join("visits.jsonl"),FileAccess.WRITE)
	if not samples or not log_file:
		return fail("cannot open logs")
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	area = sim.provinces[Lake.ID]
	started = Time.get_ticks_msec()
	for day in range(last+1):
		if day>0:
			if mode=="local":
				area.advance(day)
			elif mode=="full":
				for step in int(Sim.SECONDS_PER_DAY/5):
					sim.advance(5.0)
			else:
				sim.elapsed = Sim.START_TIME + day*Sim.SECONDS_PER_DAY
				sim.advance_regions()
		if area.day!=day:
			return fail("day mismatch "+str(day))
		sample(day)
		if not valid: return
		if day==200 or day==last or (mode=="full" and day>0 and day%50==0):
			if not checkpoint(day):
				return fail("checkpoint "+str(day))
		if day%50==0 or day in [1,10,25,last]:
			write_records(day)
			print(mode," · ",day," days · ",seconds()," s · ",area.population," locals · ",finds.size()," finds · ",reached.size()," eligible · ",second_pet.size()," pairs")
	samples.close()
	log_file.close()
	print("PASS ",mode," ",last)
	quit()

func seconds() -> float:
	return snappedf((Time.get_ticks_msec()-started)*0.001,0.001)

func checkpoint(day:int) -> bool:
	var path:=folder.path_join("day%d.bin"%day)
	var save:=FileAccess.open(path,FileAccess.WRITE)
	if not save: return false
	var state:=area.save_state()
	save.store_buffer(var_to_bytes(sim.save_state() if mode=="full" else state))
	save.close()
	var raw:Variant=bytes_to_var(FileAccess.get_file_as_bytes(path))
	if mode=="full":
		var world:=Sim.new()
		world.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
		return world.restore_state(raw) and world.provinces[Lake.ID].save_state()==state
	var copy:=Sim.Province.new(area.land,day)
	if not copy.restore(raw) or copy.save_state()!=state: return false
	if mode=="regions":
		var travel:=Sim.Migration.new()
		travel.setup(sim.region_layout,sim.terrain.coast,sim.distant)
		var routes:=sim.migration.save_state()
		if not travel.restore(routes,day) or travel.save_state()!=routes: return false
	print("CHECKPOINT ",day," · round-trip OK")
	return true

func sample(day:int) -> void:
	var n:=0
	var max_rank:=0
	var stages:=[0,0,0,0,0]
	var owned:=[0,0,0]
	var peak:=[0,0,0]
	var waiting:=0
	var blocked:=0
	var blocked_ready_books:=0
	var eligible:=0
	var active:=0
	var growth:=sim.migration.growth
	var deaths:=0
	for p in area.people:
		var id:int=p.id
		var c:C=p.cultivation
		if not initial.has(id):
			initial[id]=[day,c.rank,p.role]
			# A native returning overland occupies a fresh slot. Link confirmed returns only.
			var key_id:=[p.name,p.life.birth_day]
			if p.get("origin",Lake.ID)==Lake.ID and former_ids.has(key_id):
				var old_id:int=former_ids[key_id]
				if area.emigrants.has(old_id):
					returned[old_id]=id
			former_ids[key_id]=id
		if p.life.death_day>=0:
			deaths+=1
			continue
		if area.emigrants.has(id):continue
		n+=1
		max_rank=maxi(max_rank,c.rank)
		stages[c.realm()]+=1
		if c.rank>initial[id][1]: advanced[id]=true
		if c.ready_for_pill():
			waiting+=1
			if not first_ready.has(id):first_ready[id]=day
		if c.needs_higher_manual():blocked+=1
		if area.legends.trips.has(id):
			var t:Dictionary=area.legends.trips[id]
			if t.visit==day:
				visits+=1
				var row:Array=Lake.Legends.PLACES[t.site]
				var key:=Vector2i(id,row[3])
				var won:bool=area.legends.last.get(t.site)==p.name and area.legends.ready[t.site]==day+row[4] and not finds.has(key)
				var item:={"day":day,"id":id,"name":p.name,"role":p.role,"home":area.land.sites[p.home].name,"site":row[0],"book":row[3],"start":t.start,"rank":c.rank,"won":won}
				if won:
					if c.manual_levels[row[3]]!=1 or area.position(p,day).distance_to(row[1])>0.5 or (row[3]==C.PERUN and Lake.Legends.storm_in(day)!=0):
						return fail("unverified find "+str(item))
					finds[key]=item
				log_file.store_line(JSON.stringify(item))
		if c.companion.species>=0 and not first_pet.has(id):first_pet[id]=day
		if c.second_companion.species>=0 and not second_pet.has(id):second_pet[id]=day
		if c.manual_levels[C.LESHY]>=30:
			eligible+=1
			if not reached.has(id):reached[id]=day
		var old:Vector3i=previous.get(id,Vector3i.ZERO)
		var levels:=Vector3i.ZERO
		for i in BOOKS.size():
			var book:int=BOOKS[i]
			var level:int=c.manual_levels[book]
			if level<old[i] or level>C.MANUALS[book].ceiling:
				return fail("invalid progress "+p.name)
			levels[i]=level
			if level<=0:continue
			owned[i]+=1
			peak[i]=maxi(peak[i],level)
			if c.active_manual==book:active+=1
			if c.ready_for_pill() and c.active_manual==book:blocked_ready_books+=1
			var key:=Vector2i(id,book)
			if finds.has(key) and level>old[i]:finds[key].last_gain=day
		previous[id]=levels
	if n!=area.population: return fail("population mismatch")
	var bandits:=0
	for band in sim.migration.bands[Lake.ID]:bandits+=band.members.size()
	var summary:={"day":day,"residents":n,"deaths":deaths,"arrivals":area.people.size()-area.founders,"left":area.emigrants.size(),"free":area.free_beds(),"hamlets":growth.areas[Lake.ID].villages.size(),"settlers":growth.population(Lake.ID),"bandits":bandits,"deliveries":area.deliveries,"peak_rank":max_rank,"stages":stages,"advanced":advanced.size(),"ready_active":blocked_ready_books,"ready":waiting,"needs_book":blocked,"travellers":area.legends.trips.size(),"visits":visits,"finds":finds.size(),"holders":owned,"max_levels":peak,"active":active,"eligible":eligible,"eligible_ever":reached.size(),"one_ever":first_pet.size(),"two_ever":second_pet.size(),"seconds":seconds()}
	samples.store_line(JSON.stringify(summary))
	if day%10==0:
		samples.flush()
		log_file.flush()

func write_records(day:int) -> void:
	var records:=[]
	for key in finds:
		var p:Dictionary=area.people[returned.get(key.x,key.x)]
		var c:C=p.cultivation
		var item:Dictionary=finds[key].duplicate()
		item.merge({"current_id":p.id,"level":c.manual_levels[key.y],"progress":c.manual_progress[key.y],"rank_now":c.rank,"active":c.active_manual,"status":"dead" if p.life.death_day>=0 else "left" if area.emigrants.has(p.id) else "here","eligible":reached.get(p.id,-1),"pet1":first_pet.get(p.id,-1),"pet2":second_pet.get(p.id,-1),"ready":c.ready_for_pill(),"ready_since":first_ready.get(p.id,-1),"start_rank":initial[key.x][1],"arrival":initial[key.x][0],"current_book":c.technique_name()})
		records.append(item)
	if day in [200,1000]:
		var people:=[]
		for p in area.people:
			var c:C=p.cultivation
			var levels:=[]
			for book in BOOKS:
				levels.append(c.manual_levels[book])
			people.append({"id":p.id,"name":p.name,"role":p.role,"origin":p.get("origin",Lake.ID),
				"born":p.life.birth_day,"here":p.life.death_day<0 and not area.emigrants.has(p.id),
				"levels":levels,"active":c.active_manual,"rank":c.rank,"ready":c.ready_for_pill(),
				"needs":c.needs_higher_manual(),"pill":c.pills})
		var roster:=FileAccess.open(folder.path_join("residents%d.json"%day),FileAccess.WRITE)
		roster.store_string(JSON.stringify(people))
		roster.close()
		print("Treasuries ",area.accounts.map(func(a):return a.silver))
	var file:=FileAccess.open(folder.path_join("finds%d.json"%day),FileAccess.WRITE)
	file.store_string(JSON.stringify(records))
	file.close()
