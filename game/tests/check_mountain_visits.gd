extends "res://tests/check_hundred_days.gd"

const Sites = preload("res://mountain_sites.gd")

func run() -> void:
	var map: Dictionary = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(map)
	check_gate_departure()
	sim = Sim.new()
	sim.load_map(map)
	sim.society.manual_sites.star_seed = 41723
	sim.hero_point = Sites.CENTERS[0]
	var seen := {}
	var returned := {}
	var outside := {}
	var restored := false
	# Both coastal caves now lie closest to White Crane. Walk two volunteers
	# independently so distant NPC travel and market shifts cannot change the test.
	for id in 2:
		var visitor := sim.society.new_traveler(Sim.Town.NORTH_GATE + Vector2(0,4))
		visitor.home_city = 0
		visitor.begin_cultivation(0)
		sim.society.add_person(visitor)
		sim.society.start_mountain_visit(visitor,id,0)
		check(visitor.mountain_id == id,"Coastal departure")
	const STEP := 2.0
	for step in 1300:
		var save_now := false
		for p in sim.residents:
			if p.mountain_id < 0:
				continue
			sim.society.body_cells.clear()
			sim.society.index_body(p)
			sim.society.advance_mountain(p,STEP,0)
			var id := Sites.cave_at(p.point)
			if id == -1:
				if p.person_name in seen and (sim.town.city_at(p.point) >= 0 or p.point.distance_to(sim.town.SECT_COURT) < 10):
					returned[seen[p.person_name]] = true
				outside[p.person_name] = p.point
				continue
			if not p.meditating or p.person_name in seen:
				continue
			var previous: Vector2 = outside.get(p.person_name, Vector2.INF)
			# The last outdoor sample precedes the 2 m entrance trigger by up to one walking step.
			check(previous.distance_to(Sites.DOORS[id]) <= 2.0 + STEP * p.walking_speed(), "Must walk to entrance")
			check(p.point.distance_to(Sites.CENTERS[id]) <= 2.0, "Meditates on lotus")
			check(p.point.distance_to(sim.hero_point) > 0.9, "Leaves the player room on the lotus")
			check(p.known_caves & (1 << id) != 0, "Discovery recorded only after reaching the entrance")
			if not seen.values().has(id):
				check(p.spirit_herbs == PackedInt32Array([1, 1]), "First visitor harvests the waterfall and cave")
			else:
				check(p.spirit_herbs == PackedInt32Array([0, 0]), "Second visitor cannot harvest before regrowth")
			check(sim.mountain_days[id] > 0 and sim.mountain_days[id + Sites.SPRING_COUNT] > 0, "Shared harvest deadlines")
			check(not sim.wildlife_target_position(p).is_finite(), "Hidden from wildlife inside")
			seen[p.person_name] = id
			print("Visit ", p.person_name, " ", id, " at ", sim.elapsed)
			if not restored:
				save_now = true
		if save_now:
			restored = true
			var state := sim.save_state()
			for record in state.region.society.people:
				if record.get("mountain_id") == 0:
					record.mountain_id = 1
			check(not sim.restore_state(state), "Reject a visit inside the wrong mountain")
			check(sim.restore_state(sim.save_state()), "Load during a visit")
			sim.hero_point = Sites.SPOTS[Sites.SPRING_COUNT]
			check(sim.nearby_spirit() == -1, "Hero cannot collect the same plant after loading")
		if returned.size() == 2:
			break
	check(seen.values().has(0) and seen.values().has(1), "Independent visits to both caves")
	check(returned.size() == 2, "Visitors leave and return home")
	quit(1 if failed else 0)

func check_gate_departure() -> void:
	var society := sim.society
	var gate := Sim.Town.NORTH_GATE
	var visitor := society.new_traveler(gate + Vector2(1.6,4))
	visitor.home_city = 0
	visitor.begin_cultivation(0)
	society.add_person(visitor)
	for x in [-1, -2]:
		society.add_person(society.new_traveler(gate + Vector2(x,2)))
	society.index_gate_traffic()
	society.seek_mountain(2, null)
	check(visitor.mountain_id == 1, "Free citizen sets off to northern cave")
	for step in 12:
		society.advance_mountain(visitor, 5.0, 2)
	check(visitor.point.y < gate.y - 5, "Pass occupied paving stones at the north gate of White Crane")
	check(visitor.known_caves == 0, "Setting out does not reveal the cave")
	sim.hero_point = Sites.SPOTS[1]
	check(sim.interact_region(), "Player picks the flower first")
	sim.hero_point = Sites.SPOTS[Sites.SPRING_COUNT+1]
	check(sim.interact_region(), "Player picks the berry first")
	for step in 500:
		society.advance_mountain(visitor, 2.0, 2)
		if visitor.meditating:
			break
	check(visitor.meditating and visitor.spirit_herbs == PackedInt32Array([0, 0]), "Empty spots leave meditation available")
	var before := visitor.cultivation.manual_progress[0]
	var rate := visitor.cultivation.manual_knowledge_rate(1.0, 0.0)
	society.advance_mountain(visitor, 5.0, 2)
	check(is_equal_approx(visitor.cultivation.manual_progress[0] - before, rate * 1.7 * 5 / 600), "Lotus bonus applies to NPC progress")
