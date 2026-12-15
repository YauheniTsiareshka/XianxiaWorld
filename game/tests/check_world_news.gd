extends SceneTree

const Main = preload("res://main.tscn")
const Sim = preload("res://world_simulation.gd")

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func run() -> void:
	var view = Main.instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	view.set_physics_process(false)
	var detail = view.terrain_view
	detail.set_physics_process(false)
	var sim = view.simulation
	var dialog = detail.conversation
	var keeper = sim.society.office_holder(0, &"tavern")
	dialog.start(keeper)
	if dialog.choices.size() < 2 or not dialog.choices[-1][0].contains("новости"):
		printerr("FAIL: The innkeeper must offer current news alongside ordinary dialogue.")
		quit(1)
		return
	dialog.choose(dialog.choices.size() - 1)
	check(dialog.line.text.contains("пока нет"), "No invented rumors in a new world.")
	dialog.dismiss()
	var person = sim.society.living.filter(func(p): return p.memory.ferry != 0).front()
	var id: int = sim.society.all_people.find(person)
	sim.remember_meeting(person)
	sim.study_scroll(0)
	sim.toggle_hero_meditation()
	for i in 960:
		sim.advance(0.125)
		if person.task == &"gather":
			break
	check(person.task == &"gather", "An actual herb contract must start.")
	var herb_story: String = sim.news.by_person[id].text
	check(herb_story.contains(person.person_name) and herb_story.contains("трав") and sim.world_events.has(herb_story), "News and event log must describe the same contract.")
	sim.society.ferry_arrives(1)
	var local_story: String = sim.world_events.back()
	check(local_story.contains("лодка") and not sim.tavern_news(1).contains(local_story), "The new ferry docks only at White Crane.")
	dialog.start(keeper)
	dialog.handle_key(KEY_2)
	check(dialog.line.text.contains(herb_story) and dialog.line.text.contains(local_story), "Report both the acquaintance's errand and the local arrival.")
	dialog.dismiss()
	for i in Sim.WORLD_EVENT_LIMIT + 1:
		sim.record_world_event("Обычная запись")
	var halfway: Dictionary = sim.save_state()
	var model = Sim.new()
	model.load_map(view.world_document)
	check(model.restore_state(halfway), "Load an unfinished meditation.")
	model.toggle_hero_meditation()
	check(model.news.summary.contains(herb_story) and model.news.summary.contains("Закалка ци"), "Retain news beyond log rotation and across a save.")
	sim.stop_hero_meditation("Медитация прервана движением.")
	detail.refresh_character()
	check(detail.hero_activity.text.contains("J") and detail.hero_activity.text.contains("движением"), "Announce the summary without hiding the interruption reason.")
	var panel = detail.character_panel
	root.size = Vector2i(640, 580)
	panel.toggle_world_log()
	await process_frame
	await process_frame
	check(not panel.world_log.get_global_rect().intersects(view.time_controls.get_global_rect()), "The journal must clear the time controls at 640x580.")
	check(panel.event_text.text.contains(herb_story) and not panel.event_text.text.contains("Обычная запись"), "J should open the new summary first.")
	panel.contacts.button_pressed = true
	check(panel.event_text.text.contains(herb_story), "Contacts show their latest news.")
	panel.toggle_world_log()
	sim.toggle_hero_meditation()
	sim.advance(1.0)
	sim.toggle_hero_meditation()
	check(not sim.news.summary.contains(herb_story), "Later summaries exclude older events.")
	sim.meditate_on_ability(0)
	sim.advance(5.0)
	sim.stop_hero_meditation("")
	check(sim.news.summary.contains("Опыт") and sim.news.summary.contains("Волна ци"), "Skill practice must report skill progress.")
	dialog.start(keeper)
	sim.society.damage_person(person, 10000000.0, true)
	check(not person.alive and not sim.residents.has(person), "Remove the deceased from the living population.")
	dialog.handle_key(KEY_2)
	check(dialog.line.text.contains("гибель") and not dialog.line.text.contains(herb_story), "A new death must supersede a prior rumor even during conversation.")
	dialog.dismiss()
	check(not dialog.start(person), "An obsolete reference cannot reopen dialogue with a deceased acquaintance.")
	check(model.restore_state(sim.save_state()), "Load news of a death.")
	var dead = model.society.all_people[id]
	check(not dead.alive and not model.residents.has(dead) and model.tavern_news(0).contains("гибель"), "Death persists without a new meeting.")
	model.elapsed += Sim.SECONDS_PER_DAY * 4
	check(model.tavern_news(0).contains("пока нет"), "Rumors expire.")
	var bad: Dictionary = sim.save_state()
	bad.news.by_person[999999] = bad.news.by_person[id]
	check(not model.restore_state(bad), "Reject a nonexistent news subject.")
	halfway.erase("news")
	check(model.restore_state(halfway) and model.news.summary.is_empty(), "Older saves start without invented history.")
	if failures == 0:
		print("PASS: Real tavern news, meditation summaries, contacts, death and persistence.")
	quit(1 if failures else 0)
