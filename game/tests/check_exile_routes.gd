extends SceneTree

const Generator=preload("res://world_generator.gd")
const Sim=preload("res://world_simulation.gd")
const Watch=preload("res://settlement_watch.gd")

func _initialize() -> void:
	var w=Sim.new()
	w.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s=w.society
	var checked := 0
	for city in w.town.city_areas.size():
		var officer=s.new_traveler(w.town.portals[city])
		officer.home_city=city
		officer.paid_guard=true
		s.add_person(officer)
		var guard=Watch.officer(s,city)
		var p=s.new_traveler(w.town.gates[city][0]+Vector2.DOWN*2)
		s.add_person(p)
		if guard==null:
			printerr("FAIL: missing town watch ",city)
			quit(1)
			return
		Watch.disperse(s,p,city,guard)
		if p.task!=&"forest_exile" or p.path.is_empty() or not Watch.forest_area(city).has_point(p.path[-1]) or Watch.reached_forest(p,p.path[-1]):
			printerr("FAIL: invalid destination ",city)
			quit(1)
			return
		p.walk_detour_attempts=1
		p.point=Watch.forest_area(city).get_center()+Vector2(7,7)
		if not Watch.reached_forest(p,Watch.forest_area(city).get_center()):
			printerr("FAIL: cannot enter camp ",city)
			quit(1)
			return
		checked+=1
	print("PASS: departure, destination and blocked paths in ",checked," cities")
	quit()
