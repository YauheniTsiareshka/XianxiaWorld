extends "res://tests/check_hundred_days.gd"

# New towns can house all the native volunteers before they reach the desert.
# Exercise the whole route separately with both intermediate regions full.
func check_native_route(world:Dictionary) -> void:
	var local:=Sim.new()
	local.load_map(world)
	var m:=local.migration
	for id in [7,9]:
		if local.provinces.has(id):
			var region: Sim.Province=local.provinces[id]
			for i in region.accounts.size():
				region.accounts[i].living+=region.room(i)
		else:
			m.limits[id]=local.distant.areas[id].people
		m.growth.areas[id].materials=0
	var worker:Dictionary=local.provinces[1].volunteer()
	check(not worker.is_empty(),"volunteer departs")
	if worker.is_empty():return
	# Passenger 76 on this map chooses 1 -> 7 -> 9 -> 15 under normal routing.
	m.serial=75
	var p:=m.passenger(1,0)
	p.name=worker.name
	p.born=worker.life.birth_day
	p.rank=worker.cultivation.rank
	p.native=true
	p.training=worker.cultivation.save_state()
	m.depart(p,0)
	for dest in [7,9,15]:
		check(m.road.size()==1 and p.path.back()==dest and m.valid_route(p,m.day),"native leg to %d"%dest)
		if m.road.size()!=1:return
		m.day=p.due
		m.arrive(local,m.road.pop_back())
	check(m.natives==1 and m.visits==1 and m.north_settled==1,"native settles in the desert")
	var arrived:Dictionary=local.provinces[15].people.back()
	check(arrived.name==worker.name and arrived.origin==1 and arrived.migrant==p.key and arrived.cultivation.rank==p.rank,"native identity and training")

func run() -> void:
	var world: Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var m:=sim.migration
	check(m.ports==[1,2,3,5,8,11,12,16,17,18,19,20],"only coasts")
	check(not m.links[1].has(15) and m.links[1].has(7) and m.links[7].has(9) and m.links[9].has(15),"adjacent only")
	for a in m.links:
		for b in m.links[a]:
			check(a!=b and m.links[b].get(a,0)==m.links[a][b] and m.links[a][b]>=1,"overlap and positive duration")
	var line:=PackedVector2Array([Vector2(0,0),Vector2(0,5),Vector2(4,5)])
	var touch:=PackedVector2Array([Vector2.ZERO,Vector2(-1,0),Vector2(-1,1)])
	check(not m.border(line,touch).is_finite(),"point contact is not a border")
	var count:=sim.society.arrival_number
	for step in 360: sim.advance(5.0)
	for id in m.links:
		check(m.ships[id]==(5 if id in m.ports else 0),"one landing per coast")
	check(sim.society.arrival_number==count+5 and sim.provinces[1].population==215 and sim.provinces[15].population==154,"first passengers")
	# Isolate cross-border travel from the detailed combat loop.
	for d in [30,110,300]:
		sim.elapsed=(d+0.25)*sim.SECONDS_PER_DAY
		sim.advance_regions()
		check(m.road.size()>0 and m.settled[15]>0,"travellers and desert settlement")
		var snapshot:=m.save_state()
		var restored:=Sim.Migration.new()
		restored.setup(sim.region_layout,sim.terrain.coast,sim.distant)
		check(restored.restore(snapshot,d) and restored.save_state()==snapshot,"travel restored")
		var damaged:=snapshot.duplicate(true)
		damaged.road[0].due+=1
		check(not restored.restore(damaged,d),"reject instant or delayed crossing")
		for id in sim.provinces:
			var area: Sim.Province=sim.provinces[id]
			var copy:=Sim.Province.new(area.land,d)
			check(copy.restore(area.save_state()) and copy.save_state()==area.save_state(),"settlers restored in %s"%id)
			var population:=0
			for a in area.accounts:population+=a.living
			check(area.population==population,"no double counting")
	check(m.visits>0 and m.north_settled<=m.visits,"north to desert via several provinces")
	check(not sim.provinces[1].emigrants.is_empty(),"natives actually leave the north")
	check_native_route(world)
	for route in m.trails:
		check(route.due>route.start and route.path.size()>=4 and route.path[0]==1 and route.path.back()==15,"valid itinerary")
	var grouped:=0
	for id in m.bands:grouped+=m.outlaws(id)
	check(grouped>0 and m.outlaws(17)==0,"gangs and detailed Crane recruitment")
	if not failed:print("PASS: coastal migration, borders, vacancies, gangs, native travellers, persistence")
	quit(int(failed))
