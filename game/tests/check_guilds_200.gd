extends "res://tests/check_hundred_days.gd"

var folder := ""
var wall := 0
var series := []
var begin := 0.0
var events := []

func notice(message: String, _p, city: int) -> void:
	if "гильди" in message or "кредит" in message or "пайщик" in message:
		events.append([snappedf((sim.elapsed-begin)/Sim.SECONDS_PER_DAY,0.001),city,message])
		print("EVENT ",events[-1])

func inspect(day: int) -> void:
	var s := sim.society
	var g := s.guilds
	var summary := {"day":day,"seconds":(Time.get_ticks_msec()-wall)/1000.0,"alive":s.living.size(),"cities":[]}
	var line := ""
	for city in g.accounts.size():
		var a := g.accounts[city]
		var row := a.save_state()
		row.cash = g.funds[city]
		row.shares = g.total(city)
		row.leader = g.leader_name(s,city)
		row.assets = a.assets(row.cash)
		row.profit = a.profit()
		row.active = g.active(city)
		row.founder = g.name_for(s,a.first_promoter if a.stats.opened>0 else a.promoter)
		row.final_subscriber = g.name_for(s,a.opening_partner)
		row.holders = []
		for id in a.investors:
			var p: Sim.TownResident = s.all_people[id] if id>=0 else null
			var count: int = g.members[city].get(id,0)
			var record: Dictionary = a.investors[id].duplicate()
			record.id = id
			record.name = g.name_for(s,id) if id!=g.HERO else "Основатель"
			record.group = "герой" if id==g.HERO else ("город" if g.Partners.First-id==city else ("секта" if id<0 else "житель"))
			record.alive = p.alive if p!=null else true
			record.shares = count
			record.book = row.assets*count/float(row.shares) if row.shares else 0
			record.result = record.book+record.dividends+record.out-record["in"]
			row.holders.append(record)
		row.erase("investors")
		summary.cities.append(row)
		line+=" | %d: %d shares %d trips %d profit %d div" % [city,row.shares,row.stats.started,row.profit,row.stats.dividends]
	series.append(summary)
	print("DAY ",day," seconds ",summary.seconds," people ",summary.alive,line)
	var file := FileAccess.open(folder+"/guilds.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"days":series,"events":events},"  "))
	file.close()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Supply a report directory after --")
		quit(1)
		return
	folder=args[0]
	wall=Time.get_ticks_msec()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	begin=sim.elapsed
	var first := 0
	var last := 200
	# Optional isolated comparison: supply the day-50 snapshot from the
	# unassisted world and a different output directory for the paid founder.
	if args.size()==3 and args[1]=="--funded":
		first=50
		last=150
		var file := FileAccess.open(args[2],FileAccess.READ)
		if file==null or not sim.restore_state(bytes_to_var(file.get_buffer(file.get_length()))) or sim.elapsed!=begin+50*Sim.SECONDS_PER_DAY:
			printerr("Expected a complete day-50 snapshot")
			quit(1)
			return
		var g := sim.society.guilds
		for city in g.accounts.size():
			sim.silver+=g.FOUNDING*g.PRICE
			check(g.change(sim.society,city,g.HERO,g.FOUNDING,sim),"Paid founding")
	elif args.size()>1:
		first=int(args[1])
		var resume := FileAccess.open(folder+"/world%d.bin" % first,FileAccess.READ)
		check(sim.restore_state(bytes_to_var(resume.get_buffer(resume.get_length()))),"Resume")
		if failed:
			quit(1)
			return
		var history: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder+"/guilds.json"))
		series=history.days.filter(func(r): return r.day<first)
		events=history.events.filter(func(r): return r[0]<=first)
		for r in history.days:
			if r.day==first:
				wall-=roundi(1000*r.seconds)
	sim.society.news_recorded.connect(notice)
	inspect(first)
	for day in range(first+1,last+1):
		for tick in int(Sim.SECONDS_PER_DAY / STEP):
			sim.advance(STEP)
		var g := sim.society.guilds
		for city in g.accounts.size():
			var a := g.accounts[city]
			check(a.valid_balance(g.funds[city]),"Unbalanced city %d day %d" % [city,day])
			check(a.stats.started==a.stats.completed+a.stats.lost+int(a.trip.get("loaded",false)),"Trip conservation")
		if day%10==0 or failed:
			inspect(day)
			var snapshot := var_to_bytes(sim.save_state())
			var file := FileAccess.open(folder+"/world%d.bin" % day,FileAccess.WRITE)
			file.store_buffer(snapshot)
			file.close()
			check(sim.restore_state(bytes_to_var(snapshot)),"Reload day %d" % day)
			if not failed:
				sim.society.news_recorded.connect(notice)
		if failed:
			break
	check(sim.elapsed==begin+last*Sim.SECONDS_PER_DAY,"Exact elapsed time")
	if not failed:
		print("PASS: day ",last,", balance and save/reload every ten days")
	quit(1 if failed else 0)
