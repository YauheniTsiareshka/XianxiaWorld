extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const STEP := 5.0
const DAYS := 200
var sim := Sim.new()
var rows := []
var folder := ""
var start := 0
var offset := 0.0
var ledger: FileAccess
var battles: FileAccess
var losses: FileAccess
var victories: FileAccess

func on_victory(id: int,nid: int,side: int) -> void:
	var p: Dictionary=sim.provinces[1].people[nid]
	var who := "Герой" if id<0 else sim.society.all_people[id].person_name
	victories.store_csv_line(PackedStringArray([sim.elapsed,id,nid,who,p.name,p.role,p.home,side,p.cultivation.rank]))

func name_for(side: int,id: int) -> String:
	return sim.society.all_people[id].person_name if side==0 else sim.provinces[1].people[id].name

func on_trip(side: int,id: int,outcome: String,fought: bool) -> void:
	ledger.store_csv_line(PackedStringArray([sim.elapsed,side,id,name_for(side,id),outcome,int(fought)]))

func on_casualty(side: int,id: int) -> void:
	var link:=sim.crossing
	var north: Sim.Province=sim.provinces[1]
	var at: Vector2=sim.society.all_people[id].point if side==0 else north.position(north.people[id],sim.elapsed/Sim.SECONDS_PER_DAY)
	losses.store_csv_line(PackedStringArray([sim.elapsed,side,id,name_for(side,id),int(link.border.abroad[side].has(id)),at.x,at.y]))

func on_clash(key: Vector2i,role: String,winter: bool) -> void:
	var a:=sim.society.all_people[key.x]
	var b: Dictionary=sim.provinces[1].people[key.y]
	var phases:=sim.crossing.border.abroad
	battles.store_csv_line(PackedStringArray([sim.elapsed,key.x,key.y,a.person_name,b.name,role,int(winter),a.cultivation.rank if a.cultivation!=null else 0,b.cultivation.rank,int(phases[0].has(key.x)),int(phases[1].has(key.y)),a.point.x,a.point.y]))

func open_log(filename: String,first: int,columns: String) -> FileAccess:
	var file:=FileAccess.open(folder+"/"+filename+str(first)+".csv",FileAccess.WRITE)
	file.store_line(columns)
	return file

func _initialize() -> void:
	run.call_deferred()

func report(day: int) -> bool:
	ledger.flush()
	battles.flush()
	losses.flush()
	victories.flush()
	var state := sim.save_state()
	var b := sim.crossing.border
	var row := {"day":day,"seconds":offset+(Time.get_ticks_msec()-start)/1000.0,"stats":b.stats.duplicate(),"trips":b.totals.duplicate(true),
		"open":[b.abroad[0].size(),b.abroad[1].size()],"alive":[sim.society.living.size(),sim.provinces[1].population]}
	for side in 2:
		var t: Dictionary=row.trips[side]
		t.open_fought=0
		for trip in b.abroad[side].values():
			t.open_fought+=int(trip.fought)
		if t.arrived!=t.home+t.lost+t.dead+row.open[side] or t.arrived!=(sim.crossing.north_visits if side==0 else sim.crossing.south_visits):
			printerr("FAIL: missing journey ",row)
			return false
	row.response=b.response.snapshot()
	var link := sim.crossing
	row.campaign=link.campaign.counts.duplicate()
	row.front=link.front.save_state()
	row.posts=link.control.posts.duplicate()
	row.built=link.control.built.duplicate()
	row.siege=link.siege.stats.duplicate(true)
	row.settlement=link.siege.settlement.save_state()
	row.at_war=sim.relations.hostile(Sim.Town.REGION,Sim.Terrain.Winter.ID)
	row.casualties=b.losses.duplicate()
	row.coffers=[]
	for i in sim.provinces[1].accounts.size():
		row.coffers.append(sim.provinces[1].accounts[i].silver)
	row.local_raids={}
	for side in sim.society.economy.books:
		var book: Dictionary=sim.society.economy.books[side]
		row.local_raids[str(side)]=[book.plunder,book.raid_cost,book.deliveries,book.city_tribute]
	row.squads=link.siege.squads.duplicate(true)
	row.cargo=link.siege.cargo.duplicate(true)
	row.goods_in_transit=link.siege.manifests.duplicate(true)
	row.siege_events=link.siege.events.size()
	row.treasuries=[sim.society.treasuries[0],sim.provinces[1].accounts[link.GATES].silver]
	row.visits=0
	row.moving=0
	for person in sim.society.living:
		if person.task in [&"visit_white",&"visit_black",&"visit_home"]:
			row.visits+=1
		if not person.path.is_empty():
			row.moving+=1
	row.beasts=0
	for den in sim.wildlife._dens.values():
		row.beasts+=den.beasts.size()
	row.profile=sim.timings.duplicate()
	row.work=sim.society.timings.duplicate()
	row.control=link.control.ends.duplicate(true)
	row.changes=link.control.changes.size()
	var su := sim.society.sect.members.get("Су Жун") as Sim.TownResident
	if su!=null:
		row.su={"alive":su.alive,"rank":su.cultivation.rank,"activity":su.activity,"id":sim.society.all_people.find(su)}
	var audit := FileAccess.open(folder+"/campaign.json",FileAccess.WRITE)
	audit.store_string(JSON.stringify({"control":link.control.changes,"siege":link.siege.events,"events":link.campaign.events,"names":sim.provinces[1].people.map(func(p):return p.name)}))
	audit.close()
	rows.append(row)
	var file := FileAccess.open(folder+"/border.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(rows,"  "))
	file.close()
	var snapshot := var_to_bytes(state)
	file=FileAccess.open(folder+"/world%d.bin"%day,FileAccess.WRITE)
	file.store_buffer(snapshot)
	file.close()
	print("DAY ",day," secs ",row.seconds," clashes ",b.stats.clashes," trips ",row.trips[0].arrived,"/",row.trips[1].arrived," home ",row.trips[0].home,"/",row.trips[1].home," open ",row.open)
	# Check the save separately so the live simulation never has to be reset.
	var check := Sim.new()
	check.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if not check.restore_state(bytes_to_var(snapshot)) or check.crossing.save_state()!=sim.crossing.save_state():
		printerr("FAIL: save day ",day)
		return false
	return true

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Pass an output folder after --")
		quit(1)
		return
	folder=args[0]
	start=Time.get_ticks_msec()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var begin := sim.elapsed
	sim.profile_ticks=true
	sim.society.profile_ticks=true
	var first := 0
	if args.size()>1:
		first=args[1].to_int()
		var old := FileAccess.get_file_as_bytes(folder+"/world%d.bin"%first)
		if not sim.restore_state(bytes_to_var(old)) or sim.elapsed!=begin+first*Sim.SECONDS_PER_DAY:
			printerr("FAIL: resume")
			quit(1)
			return
		rows=JSON.parse_string(FileAccess.get_file_as_string(folder+"/border.json")).filter(func(r): return r.day<=first)
		offset=rows[-1].seconds
		sim.society.profile_ticks=true
		sim.timings=rows[-1].profile.duplicate()
		sim.society.timings=rows[-1].work.duplicate()
	ledger=open_log("trips",first,"seconds,side,id,name,outcome,fought")
	battles=open_log("clashes",first,"seconds,crane_id,winter_id,crane,winter,initiator,in_winter,crane_rank,winter_rank,crane_trip,winter_trip,x,y")
	losses=open_log("losses",first,"seconds,side,id,name,travelling,x,y")
	victories=open_log("victories",first,"seconds,crane_id,winter_id,crane,winter,role,home,winner,winter_rank")
	sim.crossing.border.victory.connect(on_victory)
	sim.crossing.border.journey.connect(on_trip)
	sim.crossing.border.casualty.connect(on_casualty)
	sim.crossing.border.clash.connect(on_clash)
	for day in range(first+1,DAYS+1):
		for tick in int(Sim.SECONDS_PER_DAY/STEP):
			sim.advance(STEP)
		if sim.elapsed!=begin+day*Sim.SECONDS_PER_DAY:
			printerr("FAIL: clock day ",day)
			quit(1)
			return
		if day%10==0 and not report(day):
			quit(1)
			return
		if day%10!=0:
			print("Day ",day," seconds ",offset+(Time.get_ticks_msec()-start)/1000.0)
	print("PASS: 200 days, journeys reconciled, snapshots validated")
	quit()
