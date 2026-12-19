extends "res://tests/check_envoys.gd"

const BAND := "Тени переправы"
# A local patrol must fit the journey and the fight into the test window
# even when the regional map moves the sect.
const CAMP := Town.SECT_COURT + Vector2(80,40)

func run() -> void:
	root.add_child(dialog)
	dialog.simulation = sim
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var head := officer()
	sim.hero_point = head.point
	check(sim.request_admission(head, Sim.Cultivation.FIRE), "Apply")
	sim.hero_point = Town.SECT_COURT
	sim.toggle_hero_meditation()
	sim.advance(8)
	sim.stop_hero_meditation("")
	check(sim.admission.joined, "Join before taking orders")
	var band := gang(BAND, CAMP)
	sim.society.add_bandit(traveler(CAMP + Vector2.RIGHT * 3), band)
	for city in [0, 1]:
		sim.society.petitions.inbox[city] = {"lord": "Лорд", "band": BAND, "day": 0, "raid": false}
	sim.society.petitions.inbox[2] = {"lord": "Лорд", "band": "Исчезнувшие", "day": 0, "raid": true}
	initial = sim.save_state()
	head.alive = false
	sim.advance(2)
	check(jobs().is_empty(), "An absent head cannot approve a request")
	check(sim.restore_state(initial), "Reload pending petitions")
	sim.advance(2)
	check(jobs().size() == 1 and jobs()[0].contains(BAND), "Head combines petitions and excludes defunct gangs")
	check(inbox().contains("Отклонено"), "Explain the declined request")
	if not failed:
		initial = sim.save_state()
		player_order()
		check(sim.restore_state(initial), "Restore open assignment")
		outside_victory()
		check(sim.restore_state(initial), "Restore before loss")
		lost_disciple()
		check(sim.restore_state(initial), "Restore before expedition")
		dangerous_order()
		check(sim.restore_state(initial), "Restore before normal expedition")
		npc_order()
	dialog.queue_free()
	if not failed:
		print("PASS: decisions, shared board, hero and autonomous disciples, rewards and persistence")
	quit(1 if failed else 0)

func officer() -> Resident:
	return sim.society.sect.find_member(&"sect_head")

func menu(action: StringName) -> void:
	var mentor := sim.society.sect.find_member(&"mentor")
	sim.hero_point = mentor.point
	dialog.start(mentor)
	dialog.merit_menu(action, -1)

func jobs() -> Array:
	menu(&"jobs")
	var result := []
	for option in dialog.choices:
		if option[0].contains(BAND) or option[0].contains("Исчезнувшие"):
			result.append(option[0])
	dialog.dismiss()
	return result

func choose_order() -> void:
	menu(&"jobs")
	for i in dialog.choices.size():
		if dialog.choices[i][0].contains(BAND):
			dialog.choose(i)
			check(dialog.line.text.contains(BAND) and dialog.line.text.contains("Журавль"), "Named target and requesting city")
			dialog.choose(0)
			return
	check(false, "Request can be selected in the merit menu")

func assigned() -> Array:
	return sim.residents.filter(func(p): return p.merits != null and p.merits.get("band") == BAND)

func player_order() -> void:
	choose_order()
	check(sim.merits.get("band") == BAND, "Player reserves the gang")
	menu(&"cancel_task")
	dialog.dismiss()
	check(jobs().size() == 1, "Cancellation releases the assignment")
	choose_order()
	check(sim.restore_state(sim.save_state()), "Keep the hero's reservation")
	check(sim.sect_objective().contains(BAND) and sim.sect_objective().contains("Лагерь"), "Track the assigned camp in the character scroll")
	sim.advance(310)
	check(assigned().is_empty() and not sim.take_sect_task(officer(), 0), "No duplicate assignee or second task")
	var group: Array = sim.society.bands.back().members.duplicate()
	sim.region_damage({"type": "person", "person": group[0]}, 99999)
	sim.advance(1)
	check(not sim.merits.ready(sim.herbs), "Defeating one member does not disband a gang")
	check(sim.restore_state(sim.save_state()), "Keep partial credit")
	sim.region_damage({"type": "person", "person": sim.society.bands.back().members.back()}, 99999)
	sim.advance(2)
	sim.hero_point = officer().point
	check(sim.turn_in_sect_task(officer()) and sim.merits.balance == 80, "Report the defeated gang")
	check(not sim.turn_in_sect_task(officer()) and jobs().is_empty(), "No double payout or relisting")

func outside_victory() -> void:
	choose_order()
	for member in sim.society.bands.back().members:
		sim.society.damage_person(member, 99999)
	sim.advance(2)
	check(sim.merits.task < 0 and sim.merits.earned == 0 and jobs().is_empty(), "No pay for a gang eliminated by others")

func lost_disciple() -> void:
	menu(&"jobs")
	for i in dialog.choices.size():
		if dialog.choices[i][0].contains(BAND):
			dialog.choose(i)
			break
	sim.advance(310)
	if assigned().is_empty():
		check(false, "An NPC can claim while the details page is open")
		return
	sim.hero_point = dialog.resident.point
	dialog.choose(0)
	check(sim.merits.task == -1 and assigned().size() == 1, "Stale offers cannot steal a job")
	dialog.dismiss()
	var pupil: Resident = assigned()[0]
	var invalid := sim.save_state()
	invalid.merits = pupil.merits.save_state()
	check(not sim.restore_state(invalid), "Reject a double booking")
	sim.society.damage_person(pupil, 9999999)
	check(sim.restore_state(sim.save_state()), "Load after the assignee dies")
	sim.advance(2)
	check(assigned().is_empty() and jobs().size() == 1, "Give the player another chance after a lost disciple")

func dangerous_order() -> void:
	for member in sim.society.bands.back().members:
		member.cultivation = Sim.Cultivation.new(23)
	sim.advance(310)
	check(assigned().is_empty() and jobs().size() == 1, "Outmatched disciples leave the job open for the player")
	check(sim.sect_objective().contains(BAND), "Free members see the local posting in the scroll")
	choose_order()
	check(sim.merits.get("band") == BAND, "Player can accept a difficult assignment")

func npc_order() -> void:
	sim.advance(310)
	check(assigned().size() == 1, "A free disciple takes an unclaimed order")
	if assigned().is_empty():
		return
	check(jobs().is_empty(), "Player cannot take an occupied assignment")
	check(sim.restore_state(sim.save_state()), "Save the expedition")
	var pupil: Resident = assigned()[0]
	var before := pupil.merits.earned
	var left := false
	for i in 300:
		sim.advance(1)
		check(not sim.society.expeditions.missions.orders.has(pupil.social_id), "Band patrol cannot double as a vault expedition")
		left = left or pupil.point.distance_to(Town.SECT_COURT) > 16.0
		if assigned().is_empty():
			break
	check(left and pupil.alive and pupil.point.distance_to(Town.SECT_COURT) <= 10, "Disciple walks to camp and returns")
	check(sim.society.bands.back().members.is_empty() and pupil.merits.earned >= before + 80, "Disciple resolves the threat and earns merits")
	check(sim.restore_state(sim.save_state()), "Save after hand-in")
