extends "res://tests/check_hundred_days.gd"

const Main = preload("res://main.tscn")

func run() -> void:
	var map: Dictionary = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(map)
	var s = sim.society
	check(s.living.filter(func(p): return p.office == &"portal").size() == 6, "Two portal keepers in each city")
	if failed:
		quit(1)
		return
	var initial := sim.save_state()
	var fares := [[0, 100, 60], [100, 0, 80], [60, 80, 0]]
	for city in 3:
		var keeper = s.portals.on_duty(city, 0)
		var partner = s.portals.on_duty(city, 1)
		check(keeper != partner and keeper.home_city == city and partner.home_city == city, "Alternating staff")
		sim.hero_point = sim.town.portals[city]
		sim.silver = 100
		check(not sim.use_portal(partner, (city + 1) % 3) and not sim.use_portal(keeper, city) and not sim.use_portal(keeper, 3), "Only the current keeper and a valid destination")
		for dest in 3:
			if city == dest:
				continue
			var fare: int = fares[city][dest]
			var cash: int = s.treasuries[city]
			var a: int = keeper.silver
			var b: int = partner.silver
			sim.hero_point = sim.town.portals[city]
			sim.silver = fare - 1
			check(not sim.use_portal(keeper, dest) and sim.silver == fare - 1 and sim.hero_point == sim.town.portals[city], "Insufficient silver")
			sim.silver = fare
			check(sim.use_portal(keeper, dest) and sim.silver == 0 and sim.town.city_at(sim.hero_point) == dest, "Travel to requested city")
			check(s.treasuries[city] - cash == fare * 0.9 and keeper.silver - a == fare * 0.05 and partner.silver - b == fare * 0.05, "Exact 90/5/5 split")
			sim.silver = fare
			check(not sim.use_portal(keeper, dest) and sim.silver == fare, "Stale action after leaving the city")
	var first = s.portals.on_duty(0, 0)
	var second = s.portals.on_duty(0, 1)
	var before: float = second.cultivation.manual_progress[0]
	sim.advance(2.0)
	check(not first.meditating and second.meditating and second.cultivation.manual_progress[0] > before, "Off-duty keeper cultivates")
	sim.elapsed = s.DAY - 0.1
	sim.advance(0.2)
	check(first.meditating and not second.meditating, "Midnight changeover")
	var earnings: int = second.silver
	check(sim.restore_state(sim.save_state()), "Save paid trips")
	s = sim.society
	check(s.portals.on_duty(0, 1).silver == earnings, "Earnings survive load")
	var count: int = s.all_people.size()
	for i in 6:
		initial.region.society.people.pop_back()
		initial.region.society.living.resize(initial.region.society.living.size() - 1)
	check(sim.restore_state(initial) and sim.society.all_people.size() == count, "Append keepers to an old campaign")
	check(sim.restore_state(sim.save_state()) and sim.society.all_people.size() == count, "Do not duplicate staff")
	check_replacement()
	await check_dialogue()
	if not failed:
		print("PASS: fares, revenue, portal shifts, old saves and dialogue")
	quit(1 if failed else 0)

func check_replacement() -> void:
	var s := sim.society
	var keeper := s.portals.on_duty(0, 0)
	var partner := s.portals.on_duty(0, 1)
	s.damage_person(keeper, 1000000.0, true)
	sim.hero_point = sim.town.portals[0]
	sim.silver = 100
	var wallet := partner.silver
	check(not sim.use_portal(keeper, 1) and sim.use_portal(partner, 1) and partner.silver == wallet + 10, "A lone keeper covers both shifts")
	check(sim.restore_state(sim.save_state()), "Load a vacancy without reviving the keeper")
	s = sim.society
	check(s.portals.on_duty(0, 0) == s.portals.on_duty(0, 1), "Lone keeper is still on duty")
	var applicant := s.new_traveler(sim.town.portals[0] + Vector2(6, 0))
	applicant.home_city = 0
	applicant.begin_cultivation(0)
	s.add_person(applicant)
	s.fill_portal_vacancies(0, 0)
	var replacement := s.portals.on_duty(0, 0)
	check(replacement != s.portals.on_duty(0, 1), "Lord fills vacant shift")
	replacement.memory.meet(1)
	replacement.memory.ferry = replacement.Memory.Ferry.HELPED
	var dialog := preload("res://town_conversation.gd").new()
	root.add_child(dialog)
	dialog.simulation = sim
	check(is_same(dialog.lines_for(replacement)[1][0][2], &"portal"), "New keeper can offer travel even after a ferry encounter")
	dialog.free()
	check(sim.restore_state(sim.save_state()), "Load the replacement keeper")

func check_dialogue() -> void:
	var view = Main.instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	var detail = view.terrain_view
	var model = view.simulation
	var dialog = detail.conversation
	view.set_physics_process(false)
	detail.set_physics_process(false)
	model.silver = 59
	detail.apply_teleport(model.town.portals[0])
	detail.interact_world()
	check(dialog.visible and dialog.resident == model.society.portals.on_duty(0, 0) and model.hero_point == model.town.portals[0], "E opens a conversation without charging")
	check(dialog.choices[0][0].contains("100") and dialog.choices[1][0].contains("60"), "Preview both fares")
	dialog.handle_key(KEY_2)
	check(dialog.visible and model.silver == 59 and dialog.line.text.contains("серебра"), "Retry without paying")
	model.silver = 60
	dialog.handle_key(KEY_2)
	check(not dialog.visible and model.silver == 0 and model.hero_point == detail.hero_position and model.town.city_at(model.hero_point) == 2, "Move simulation and camera together")
	view.queue_free()
	await process_frame
