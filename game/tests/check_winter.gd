extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Terrain = Sim.Terrain
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ",message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	check(sim.distant.areas.size()==16 and 7 not in sim.distant.areas and 15 not in sim.distant.areas and 1 not in sim.distant.areas and 17 not in sim.distant.areas,"no duplicates")
	check(sim.relations.wars.size()==190,"all regional pairs")
	for a in range(1,21):
		for b in range(1,21):
			check(sim.relations.hostile(a,b)==(a!=b),"reciprocal hostility")
	var north: Sim.Province = sim.provinces[1]
	var land: Terrain.Winter = north.land
	var count := {}
	for site in land.sites+land.places:
		check(land.contains(site.point) and sim.terrain.is_land_tile(Vector2i(site.point)),site.name)
		count[site.kind] = count.get(site.kind,0)+1
	for group in [["город",3],["секта",5],["деревня",8],["mine",16],["cave",31],["spring",15],["ruin",12]]:
		check(count.get(group[0])==group[1],str(group))
	for i in land.sites.size():
		for j in land.sites.size():
			var path := land.graph.get_point_path(i,j)
			check(not path.is_empty(),"connected")
			for k in range(1,path.size()):
				for step in 41:
					var v := path[k-1].lerp(path[k],step/40.0)
					check(land.contains(v) and sim.terrain.is_land_tile(Vector2i(v)),"inland road")
					check(land.surface(v,0.0)=="road","road under traveller")
	var material := {"lake":Terrain.Ground.ICE,"glacier":Terrain.Ground.GLACIER,"forest":Terrain.Ground.SNOW_PINES,
		"spring":Terrain.Ground.SPRING,"peak":Terrain.Ground.SNOW_RIDGE,"cave":Terrain.Ground.SNOW_RIDGE}
	for spot in land.places:
		if material.has(spot.kind):
			var tile := sim.terrain.generate_area(Vector2i(spot.point),Vector2i.ONE)[0]
			check(floori(float(tile)/Terrain.VARIANTS)==material[spot.kind],spot.name+" material")
	var initial := sim.save_state()
	var trained: float = north.people[0].cultivation.manual_progress[2]
	sim.elapsed = 5.5*Sim.SECONDS_PER_DAY
	sim.advance_regions()
	var moving := 0
	for p in north.people:
		if p.start>=0:
			moving+=1
			check(north.position(p,5.5)!=land.sites[p.home].point,"mounted supplier")
	check(moving==8 and north.ecology.totals.blocked>=8,"all eight suppliers wait out the storm, then depart")
	for region in sim.distant.areas.values():
		check(region.trip==0,"no hostile trade")
	sim.relations.set_hostile(3,17,false)
	var midway := sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(midway))),"restore trip")
	check(not sim.relations.hostile(17,3) and sim.relations.wars.size()==189,"peace retained")
	check(sim.save_state().provinces == midway.provinces,"no drift")
	var broken := midway.duplicate(true)
	broken.provinces[1].accounts[0].silver+=1
	check(not sim.restore_state(broken) and sim.save_state().provinces==midway.provinces,"atomic money check")
	broken = midway.duplicate(true)
	broken.region_wars[Vector2i(3,3)] = true
	check(not sim.restore_state(broken),"self war")
	north.advance(15)
	for step in range(6,16):
		sim.provinces[1].advance(step)
	check(north.save_state()==sim.provinces[1].save_state(),"same after skip, save and split")
	check(north.deliveries>=8 and north.accounts[7].silver>300,"paid on arrival")
	check(north.people[0].cultivation.manual_progress[2]>trained,"practice")
	check(sim.restore_state(initial),"reset")
	print("Winter ",count," · ",north.population," people, deliveries ",north.deliveries," by day 15")
	if not failed:
		print("PASS: winter geography, population, routes, embargo, diplomacy, save and reload")
	quit(1 if failed else 0)
