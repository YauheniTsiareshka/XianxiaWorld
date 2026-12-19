extends SceneTree
# --script res://tools/sands_run.gd -- <existing output dir> [resume day] [last day]
const Generator=preload("res://world_generator.gd")
const Sim=preload("res://world_simulation.gd")
var sim:=Sim.new()
var directory: String

func _initialize():
	run.call_deferred()

func fail(reason: String):
	printerr("FAIL ",reason)
	quit(1)

func checkpoint(day: int) -> bool:
	var path:=directory.path_join("day%d.bin"%day)
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null: return false
	file.store_buffer(var_to_bytes(sim.save_state()))
	file.close()
	var copy:=Sim.new()
	copy.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if not copy.restore_state(bytes_to_var(FileAccess.get_file_as_bytes(path))): return false
	return copy.migration.save_state()==sim.migration.save_state() and copy.society.ties.goals.save_state()==sim.society.ties.goals.save_state() and copy.provinces[15].save_state()==sim.provinces[15].save_state()

func run():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty(): return fail("missing directory")
	directory=args[0]
	var start:=int(args[1]) if args.size()>1 else 0
	var end:=int(args[2]) if args.size()>2 else 200
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if start>0 and not sim.restore_state(bytes_to_var(FileAccess.get_file_as_bytes(directory.path_join("day%d.bin"%start)))):
		return fail("resume")
	var clock:=Time.get_ticks_msec()
	for day in range(start+1,end+1):
		if FileAccess.file_exists(directory.path_join("stop.flag")):
			checkpoint(day-1)
			print("STOP ",day-1)
			quit()
			return
		for step in int(Sim.SECONDS_PER_DAY/5):
			sim.advance(5.0)
		if int(sim.elapsed/Sim.SECONDS_PER_DAY)!=day: return fail("clock %d"%day)
		if day%10!=0 and day not in [1,2,5,25,end]: continue
		sim.advance_regions()
		var s=sim.society
		var north=sim.provinces[1]
		var desert=sim.provinces[15]
		var goals=s.ties.goals
		var aims:={}
		var jealous:=0
		for g in goals.profiles.values():
			aims[g.aim]=aims.get(g.aim,0)+1
			if g.envy>0: jealous+=1
		var migration=sim.migration
		var brigands:=0
		var villagers:=0
		var groups:=0
		var crane_outlaws:=0
		for band in s.bands:
			for p in band.members:
				if p.alive:crane_outlaws+=1
		for region in migration.bands:
			brigands+=migration.outlaws(region)
			groups+=migration.bands[region].size()
			villagers+=migration.growth.population(region)
		var data={"ports":migration.ports.size(),"crane_boat":migration.ships.get(17,0),"winter_boat":migration.ships.get(1,0),"sands_boat":migration.ships.get(15,0),
			"winter_to_sands":migration.visits,"native_to_sands":migration.natives,"north_settled":migration.north_settled,
			"villagers":villagers,"rural":[migration.growth.population(17),migration.growth.population(1),migration.growth.population(15)],
			"crowns":migration.crowns.tally(migration),"realms":migration.realms.tally(migration),"domains":migration.domains.tally(migration),"growth":migration.growth.stats,"gangs":migration.gangs.stats,"crane_outlaws":crane_outlaws,"groups":groups,
			"on_road":migration.road.size(),"outlaws":brigands,"desert_new":migration.settled[15],"winter_new":migration.settled[1],
			"day":day,"seconds":(Time.get_ticks_msec()-clock)/1000.0,"crane":s.living.size(),"winter":north.population,"sands":desert.population,"goals":aims,"jealous":jealous,"stats":goals.stats,"clans":s.families.clans.size(),"unions":s.families.unions.size(),"ore":desert.sand.mined,"tools":desert.sand.sold,"deliveries":desert.deliveries,"crossings":[sim.crossing.south_visits,sim.crossing.north_visits]}
		print(JSON.stringify(data))
		if north.day!=day or desert.day!=day or mini(north.population,mini(desert.population,s.living.size()))<=0 or sim.distant.areas.size()!=17:
			return fail("regions %d"%day)
		if brigands!=migration.gangs.stats.joined-migration.gangs.stats.deaths-migration.gangs.stats.old_age-migration.gangs.stats.left-migration.realms.stats.settled:return fail("gang balance")
		var forts:=0
		var posted:=0
		for region in migration.bands:
			var camps:Array=s.bands if region==17 else migration.bands[region]
			for g in camps:
				if g.get("fort",0):
					forts+=1
					posted+=g.garrison
		if forts!=data.domains.fortresses or posted!=3*data.domains.held:return fail("fortress balance")
		var c:Dictionary=data.crowns
		if c.attacks!=c.annexations+c.repulses+c.aborted+c.pending or c.active!=c.empires-c.collapses or c.outlaw_emperors>c.active:return fail("political balance")
		var r:Dictionary=data.realms
		if r.expeditions!=r.victories+r.repelled+r.cancelled+r.sieges or r.battles!=r.victories+r.repelled:return fail("siege balance")
		if r.scouting!=r.reports+r.stood_down+r.scouts or r.reports!=r.bribes+r.ransoms+r.deferred+r.expeditions:return fail("scouting balance")
		if day==200 and (migration.ships[1]!=330 or migration.ships[17]!=330 or migration.ships[15]!=0): return fail("migration")
		if day==200 and (desert.deliveries==0 or desert.sand.mined==0 or desert.sand.sold==0 or goals.stats.fulfilled==0):
			return fail("economy or goals")
		if day in [1,10,25,end] or day%50==0:
			if not checkpoint(day): return fail("snapshot %d"%day)
			print("validated ",day)
	print("PASS ",end)
	quit()
