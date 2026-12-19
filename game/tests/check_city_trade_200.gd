extends "res://tests/check_hundred_days.gd"

const Resident = Sim.TownResident
const Freight = Sim.Society.Freight
const T = Sim.Society.Specialties

var routes := {}
var trips: Array[Dictionary] = []
var running := {}
var start := 0.0
var clock := 0
var snapshots := []
var destination := ""

func time_days() -> float:
	return snappedf((sim.elapsed-start)/Sim.SECONDS_PER_DAY,0.001)

func depart(p: Resident, a: int, b: int) -> void:
	var route := "%d>%d" % [a,b]
	if not routes.has(route):
		routes[route] = {"starts":0,"loaded":0,"arrivals":0,"sales":0,"silver":0,"wares":[0,0],"herbs":0,"pills":0}
	var pair: Dictionary = routes[route]
	pair.starts += 1
	var id := sim.society.all_people.find(p)
	var loaded := Freight.cargo(p)+p.medicines[0]+p.wares[0]+p.wares[1]
	if loaded > 0:
		pair.loaded += 1
	var record := {"id":id,"person":p.person_name,"from":a,"to":b,"route":route,"depart":time_days(),
		"cart":p.freight_cart,"horse":p.horse,"wares":[p.wares[0],p.wares[1]],"herbs":Freight.cargo(p),
		"pills":p.medicines[0],"silver":0,"payments":[]}
	trips.append(record)
	running[id] = record
	if a*b == 2:
		print("DEPART ",record)

func arrive(p: Resident, city: int) -> void:
	var id := sim.society.all_people.find(p)
	if not running.has(id):
		return
	var trip: Dictionary = running[id]
	check(city == trip.to and not trip.has("arrive"),"One arrival per route")
	trip.arrive = time_days()
	routes[trip.route].arrivals += 1
	if trip.from*city == 2:
		print("ARRIVE ",time_days()," ",trip.route," ",p.person_name)

func on_sale(message: String,p,city: int) -> void:
	if not " доставил в " in message or not " за " in message or p == null:
		return
	var id := sim.society.all_people.find(p)
	if not running.has(id):
		return
	var trip: Dictionary = running[id]
	if trip.to != city or not trip.has("arrive"):
		return
	var amount := int(message.split(" за ")[-1].get_slice(" ",0))
	if amount <= 0:
		return
	var pair: Dictionary = routes[trip.route]
	if trip.silver == 0:
		pair.sales += 1
	pair.silver += amount
	trip.silver += amount
	trip.payments.append([time_days(),message])
	if "×" in message:
		var n := int(message.split("×")[-1].get_slice(" ",0))
		if T.NAMES[0] in message:
			pair.wares[0] += n
		elif T.NAMES[1] in message:
			pair.wares[1] += n
		else:
			pair.herbs += n
	elif "лечебные пилюли" in message:
		pair.pills += int(message.split(" · ")[-1].get_slice(" ",0))
	if trip.from*city == 2:
		print("SALE ",time_days()," ",trip.route," ",message)

func connect_stats() -> void:
	sim.society.caravan_departed.connect(depart)
	sim.society.caravan_arrived.connect(arrive)
	sim.society.news_recorded.connect(on_sale)

func inspect_day(day: int) -> void:
	var s := sim.society
	var active := []
	for p in sim.residents:
		check(p.silver>=0 and p.point.is_finite() and p.wares[0]>=0 and p.wares[1]>=0,"Inventory and position")
		if p.task == &"merchant":
			active.append([p.person_name,p.home_city,p.merchant_destination,p.point,p.activity,p.silver])
	var data := {"day":day,"seconds":(Time.get_ticks_msec()-clock)/1000.0,"alive":s.living.size(),
		"routes":routes.duplicate(true),"stock":s.specialties.stock.duplicate(true),"money":[s.businesses[1][1],s.businesses[2][1]],
		"active":active,"village":s.village.shipped}
	snapshots.append(data)
	print("DAY ",day," seconds ",data.seconds," people ",data.alive," posts ",data.stock," funds ",data.money," direct ",routes.get("1>2",{})," | ",routes.get("2>1",{}))
	if not destination.is_empty():
		var file := FileAccess.open(destination+"/summary.json",FileAccess.WRITE)
		file.store_string(JSON.stringify({"days":snapshots,"trips":trips},"  "))
		file.close()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		destination = args[0]
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	start = sim.elapsed
	clock = Time.get_ticks_msec()
	connect_stats()
	inspect_day(0)
	for day in range(1,201):
		for tick in int(Sim.SECONDS_PER_DAY / STEP):
			sim.advance(STEP)
		if day % 10 == 0:
			inspect_day(day)
		if day % 50 == 0:
			var bytes := var_to_bytes(sim.save_state())
			if not destination.is_empty():
				var file := FileAccess.open(destination+"/world%d.bin" % day,FileAccess.WRITE)
				file.store_buffer(bytes)
				file.close()
			check(sim.restore_state(bytes_to_var(bytes)),"Save and reload on day %d" % day)
			if not failed:
				connect_stats()
	check(sim.elapsed == start + 200*Sim.SECONDS_PER_DAY,"200 full days")
	print("ROUTES ",routes)
	quit(1 if failed else 0)
