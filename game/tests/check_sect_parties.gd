extends "res://tests/check_sect_orders.gd"

func run() -> void:
	root.add_child(dialog)
	dialog.simulation = sim
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	sim.hero_point = officer().point
	check(sim.request_admission(officer(), Sim.Cultivation.FIRE), "Apply")
	sim.hero_point = Town.SECT_COURT
	sim.toggle_hero_meditation()
	sim.advance(8)
	sim.stop_hero_meditation("")
	var band := gang(BAND, CAMP)
	sim.society.add_bandit(traveler(CAMP + Vector2.RIGHT * 3), band)
	for p in band.members:
		p.begin_cultivation(Sim.Cultivation.FIRE)
		p.cultivation = Sim.Cultivation.new(5)
		p.cultivation.traits = p.traits
	for city in [0, 1]:
		sim.society.petitions.inbox[city] = {"lord": "Лорд", "band": BAND, "day": 0, "raid": false}
	sim.advance(2)
	initial = sim.save_state()
	auto_party()
	check(sim.restore_state(initial), "Reload for a solo victory")
	solo_influence()
	check(sim.restore_state(initial), "Reload for ranged support")
	support_range()
	check(sim.restore_state(initial), "Reload before hero party")
	hero_party()
	check(sim.restore_state(initial), "Reload before third party")
	outside_victory()
	check(sim.society.economy.books[Sim.Factions.BRANCHES].fees == 0,"No payment without participation")
	check(influence() == [0, 0, 0], "No influence from another faction's victory")
	dialog.queue_free()
	if not failed:
		print("PASS: group selection, travel, shared victory, cancellation, local influence and saves")
	quit(1 if failed else 0)

func influence() -> Array:
	var result := []
	for city in 3:
		var words := reply(sim.society.office_holder(city, &"lord"))
		if words.contains("Влияние секты"):
			result.append(words.get_slice("Влияние секты", 1).get_slice("/", 0).to_int())
	return result

func solo_influence() -> void:
	var legacy := sim.save_state()
	legacy.region.society.erase("sect_influence")
	legacy.region.society.orders[BAND].erase("cities")
	check(sim.restore_state(legacy), "Rebuild merged cities from legacy letters")
	var invalid := sim.save_state()
	invalid.region.society.sect_influence[1] = 101
	check(not sim.restore_state(invalid), "Reject impossible influence")
	var capped := sim.save_state()
	capped.region.society.sect_influence[0] = 95
	check(sim.restore_state(capped), "Load accumulated city scores")
	choose_order()
	sim.hero_point = CAMP
	for member in sim.society.bands.back().members:
		sim.region_damage({"type": "person", "person": member}, 999999)
	sim.advance(2)
	check(sim.society.economy.books[Sim.Factions.BRANCHES].fees == 600,"Both petitioning lords pay once, even when influence is capped")
	check(influence() == [100, 10, 0], "Solo help respects the cap and both original petitions")
	dialog.start(officer())
	var overview := ""
	for i in dialog.choices.size():
		if dialog.choices[i][0].contains("влияние"):
			dialog.choose(i)
			overview = dialog.line.text
			break
	dialog.dismiss()
	check(overview.contains("100/100") and overview.contains("10/100") and overview.contains("Нефритовый Журавль"), "The head can compare all three cities")

func support_range() -> void:
	sim.advance(25)
	if not choose_party():
		check(false, "Start a group outside the camp")
		return
	var scout: Resident = assigned()[0]
	var enemy: Resident = sim.society.bands.back().members.front()
	sim.hero_point = enemy.point + Vector2.LEFT * 15.5
	scout.point = enemy.point + Vector2.LEFT * 8
	sim.society.index_gate_traffic()
	sim.society.act_for_order(scout, 0)
	check(scout.path.is_empty() and not scout.activity.contains("Следует"), "Engage within support range instead of running back to the hero")
	sim.hero_point = Town.SECT_COURT
	sim.society.index_gate_traffic()
	for member in sim.society.bands.back().members:
		sim.society.damage_person(member, 999999, false, false, "", scout.point, scout.merits)
	sim.advance(2)
	check(sim.merits.task < 0 and sim.merits.earned == 0, "No personal credit back at the sect")
	check(influence() == [10, 10, 0], "The disciple still helped both cities")

func auto_party() -> void:
	sim.advance(310)
	var party := assigned()
	check(party.size() == 2, "Two pupils can handle a gang too strong for one")
	if party.size() != 2:
		return
	var before := {}
	for p in party:
		before[p.person_name] = p.merits.earned
		check(inbox().contains(p.person_name), "Elder identifies every participant")
	check(jobs().is_empty() and influence() == [0, 0, 0], "Dispatch gives no influence")
	var saved := sim.save_state()
	check(sim.restore_state(saved), "Joint reservation loads")
	sim.society.damage_person(assigned()[0], 9999999)
	sim.advance(1)
	check(assigned().is_empty() and jobs().size() == 1, "An outmatched survivor withdraws")
	check(sim.restore_state(saved), "Retry the same battle")
	party = assigned()
	var together := false
	var returned := false
	for i in 200:
		sim.advance(1)
		if party.all(func(p): return p.point.distance_to(CAMP) <= 16):
			together = true
		if not returned and party.all(func(p): return p.task == &"sect_return"):
			returned = true
			check(sim.restore_state(sim.save_state()), "Save a joint return before either report")
			party = assigned()
		if assigned().is_empty():
			break
	check(together and returned and party.size() == 2, "Both disciples reach the camp and set off home")
	for p in party:
		check(p.alive and p.merits.earned >= before[p.person_name] + 80 and p.point.distance_to(Town.SECT_COURT) <= 10, "Shared merits after real return")
	check(influence() == [10, 10, 0], "One increase per requesting city")
	check(sim.restore_state(sim.save_state()), "Save influence")
	sim.advance(10)
	check(influence() == [10, 10, 0], "Reports cannot double the influence")

func choose_party() -> bool:
	menu(&"jobs")
	for i in dialog.choices.size():
		if dialog.choices[i][0].contains(BAND):
			dialog.choose(i)
			break
	for i in dialog.choices.size():
		if dialog.choices[i][0].contains("отряд"):
			dialog.choose(i)
			return true
	return false

func hero_party() -> void:
	check(not choose_party(), "Pupils already maintaining the formation cannot leave")
	dialog.dismiss()
	sim.advance(25)
	check(choose_party() and not assigned().is_empty(), "A hero can lead a party")
	if assigned().is_empty():
		return
	check(sim.restore_state(sim.save_state()), "Reload player party")
	menu(&"cancel_task")
	dialog.dismiss()
	sim.advance(2)
	check(sim.merits.task < 0 and assigned().is_empty() and jobs().size() == 1, "Cancellation releases the party")
	check(sim.restore_state(initial), "Restore before joint victory")
	sim.advance(25)
	check(choose_party(), "Take the party mission")
	sim.advance(5)
	check(assigned()[0].point.distance_to(Town.SECT_COURT) < 10, "Followers wait for the hero")
	sim.hero_point = CAMP
	for i in 80:
		sim.advance(1)
		if assigned().all(func(p): return p.point.distance_to(CAMP) <= 12):
			break
	check(not assigned().is_empty() and assigned().all(func(p): return p.point.distance_to(CAMP) <= 12), "Followers join the player in the field")
	for member in sim.society.bands.back().members:
		sim.region_damage({"type": "person", "person": member}, 999999)
	sim.advance(2)
	sim.hero_point = officer().point
	check(sim.turn_in_sect_task(officer()) and sim.merits.earned == 80, "Hero reports the shared victory")
	check(influence() == [10, 10, 0], "Player party earns the same local influence")
