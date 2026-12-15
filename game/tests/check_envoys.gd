extends "res://tests/check_hundred_days.gd"

const Conversation = preload("res://town_conversation.gd")
const Town = Sim.Town
const Resident = Sim.TownResident
const ROAD := Vector2(24698, 85310)
var dialog := Conversation.new()
var initial: Dictionary

func traveler(point: Vector2, city := -1) -> Resident:
	var person := sim.society.new_traveler(point)
	person.home_city = city
	person.task = &"idle"
	sim.society.add_person(person)
	return person

func gang(name: String, point: Vector2) -> Dictionary:
	var band := {"name": name, "camp": point, "members": [], "raid_city": -1, "last_raid": -600.0, "split_rule": 0}
	sim.society.bands.append(band)
	sim.society.add_bandit(traveler(point), band)
	return band

func envoys() -> Array:
	return sim.residents.filter(func(p): return p.task in [&"sect_envoy", &"envoy_return"])

func reply(p: Resident) -> String:
	check(dialog.start(p), "Talk to a living character")
	dialog.choose(dialog.choices.size() - 1)
	var result := dialog.line.text
	dialog.dismiss()
	return result

func inbox() -> String:
	return reply(sim.society.sect.find_member(&"elder"))

func run() -> void:
	root.add_child(dialog)
	dialog.simulation = sim
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	initial.region.society.erase("petitions")
	check(sim.restore_state(initial), "Old saves without requests")
	dispatch_limits()
	check(sim.restore_state(initial), "Reset after dispatch checks")
	road_report()
	check(sim.restore_state(initial), "Fresh towns")
	all_routes()
	dialog.queue_free()
	if not failed:
		print("PASS: physical reports, lord dispatch, delivery, return, death, retry, saves and three towns")
	quit(1 if failed else 0)

func dispatch_limits() -> void:
	var s := sim.society
	var lord := s.office_holder(0, &"lord")
	traveler(sim.town.portals[0], 0)
	s.petitions.report(0, "Давняя угроза", 0, true)
	lord.office = &""
	s.dispatch_envoys(0, null)
	check(envoys().is_empty(), "A city without a lord waits")
	lord.office = &"lord"
	s.petitions.expire(4)
	s.dispatch_envoys(4, null)
	check(envoys().is_empty(), "Outdated incidents do not cause dispatch")

func road_report() -> void:
	var s := sim.society
	var band := gang("Тени переправы", ROAD)
	var victim := traveler(ROAD + Vector2.UP)
	s.resolve_bandit_hit(band.members[0], victim, band, 2000, ROAD)
	var witness := traveler(ROAD + Vector2.LEFT * 40)
	s.carry_news(witness, ROAD + Vector2.LEFT * 41)
	witness.point = ROAD
	s.carry_news(witness, ROAD + Vector2.LEFT * 40)
	var index := s.all_people.find(witness)
	traveler(sim.town.portals[0], 0)
	check(envoys().is_empty() and not inbox().contains(band.name), "A road kill must not alert a remote sect")
	check(sim.restore_state(sim.save_state()), "Save a witness on the road")
	s = sim.society
	witness = s.all_people[index]
	witness.point = sim.town.portals[0]
	s.carry_news(witness, ROAD)
	sim.advance(1.0)
	check(envoys().size() == 1, "Only the informed city sends a resident")
	if envoys().size() != 1:
		return
	var envoy: Resident = envoys()[0]
	check(envoy.home_city == 0 and not envoy.path.is_empty() and not envoy.paid_guard, "Real local resident with a route")
	check(reply(s.office_holder(0, &"lord")).contains(band.name) and reply(envoy).contains(band.name), "Lord and messenger identify the gang")
	check(not inbox().contains(band.name), "No disclosure while walking")
	s.damage_person(envoy, 9999999.0)
	check(sim.restore_state(sim.save_state()), "Load after courier death")
	sim.advance(7)
	check(envoys().is_empty() and not inbox().contains(band.name), "No delivery or immediate respawn on death")
	traveler(sim.town.portals[0], 0)
	sim.advance(600.0)
	check(envoys().size() == 1 and not inbox().contains(band.name), "A new messenger may retry a recent failed request")

func all_routes() -> void:
	var s := sim.society
	# Keep random roadside loot out of this three-route timing fixture.
	s.manual_sites.books.fill(-1)
	s.manual_sites.star_seed = 41723
	for city in 3:
		traveler(sim.town.portals[city], city)
		var band := gang("Проверка %d" % city, sim.town.gates[city][0] + Vector2.DOWN * 3)
		band.raid_city = city
	s.update_raid_alarms()
	for band in s.bands:
		band.raid_city = -1
	sim.advance(1)
	check(envoys().size() == 3, "All three lords can dispatch independently after an alarm")
	if envoys().size() != 3:
		return
	var ids := envoys().map(func(p): return s.all_people.find(p))
	var invalid := sim.save_state()
	invalid.region.society.petitions.letters[0].envoy = s.all_people.size()
	check(not sim.restore_state(invalid), "Reject a nonexistent messenger")
	check(sim.restore_state(sim.save_state()), "In-flight requests survive a reload")
	var saved_return := false
	var seen := {}
	var returned := {}
	# Allow the slowest walker time for both legs of the Black Crane route.
	for tick in 2100:
		sim.advance(1.0)
		var active := envoys()
		check(active.size() <= 3, "Only one dispatch per city")
		for p in active:
			if p.task == &"envoy_return" and not seen.has(p.home_city):
				seen[p.home_city] = true
				check(p.point.distance_to(Town.SECT_COURT) <= 10.0, "Hand over the letter at the sect")
				check(inbox().contains("Проверка %d" % p.home_city), "Elder can read the delivered request")
		if not saved_return and not seen.is_empty():
			saved_return = true
			var returning := sim.save_state()
			var city: int = seen.keys()[0]
			var letter: Dictionary = returning.region.society.petitions.letters[city]
			sim.society.damage_person(sim.society.all_people[letter.envoy], 9999999.0)
			check(sim.restore_state(sim.save_state()), "Save after a loss on the way home")
			check(inbox().contains(letter.band), "The delivered letter stays with the sect")
			check(not reply(sim.society.office_holder(city, &"lord")).contains("принята"), "No confirmation without a return")
			check(sim.restore_state(returning), "Save the return journey")
		# A courier can leave on another errand before the slowest one returns.
		for id in ids:
			var courier := sim.society.all_people[id]
			if returned.has(id) or courier.task == &"envoy_return" or not seen.has(courier.home_city):
				continue
			if sim.society.petitions.letters[courier.home_city].phase == &"home":
				check(courier.alive and sim.town.city_at(courier.point) == courier.home_city and courier.faction != Town.SECT_NAME, "Back home without joining")
				returned[id] = true
		if active.is_empty():
			break
	check(seen.size() == 3 and envoys().is_empty(), "Each envoy reaches the court and returns")
	var report := inbox()
	for id in ids:
		var p := sim.society.all_people[id]
		check(returned.has(id), "Each courier returned home in person")
		check(report.count("Проверка %d" % p.home_city) == 1, "One letter per lord")
		check(reply(sim.society.office_holder(p.home_city, &"lord")).contains("принята"), "Confirmation reaches the lord")
		check(not sim.society.petitions.needed(p.home_city, 3), "Do not repeat the same report")
