extends SceneTree

const Main = preload("res://main.tscn")
const Simulation = preload("res://world_simulation.gd")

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
	var detail = view.terrain_view
	var sim = view.simulation
	var dialog = detail.conversation
	view.set_physics_process(false)
	detail.set_physics_process(false)
	for step in 24:
		sim.advance(0.125)
	var untouched: Dictionary = sim.save_state()
	detail.position_residents()
	detail.interact_world()
	if not dialog.visible or dialog.choices.size() != 3 or not dialog.line.text.contains("50"):
		printerr("FAIL: A passenger should wait by the pier and ask for 50 silver on E.")
		quit(1)
		return
	var person = dialog.resident
	var id: int = sim.society.all_people.find(person)
	var initial: Dictionary = sim.save_state()
	dialog.handle_key(KEY_ESCAPE)
	detail.interact_world()
	sim.silver = 49
	dialog.handle_key(KEY_1)
	check(sim.silver == 49 and person.silver == 150 and dialog.choices.size() == 3, "Insufficient funds must allow retry.")
	sim.silver = 150
	dialog.handle_key(KEY_1)
	check(sim.silver == 100 and person.silver == 200 and dialog.choices.is_empty(), "Transfer the gift exactly once.")
	dialog.handle_key(KEY_E)
	detail.interact_world()
	check(dialog.line.text.contains("Спасибо") and person.memory.visits == 1, "Remember help and count only one visit per day.")
	dialog.handle_key(KEY_1)
	check(sim.silver == 100 and person.silver == 200, "No repeated payment.")
	dialog.dismiss()
	var panel = detail.character_panel
	panel.toggle_world_log()
	panel.contacts.button_pressed = true
	check(panel.event_text.text.contains(person.person_name) and panel.event_text.text.contains("50"), "Show a lasting record in the journal.")
	panel.toggle_world_log()
	var pier: Vector2 = detail.hero_position
	var waiting_point: Vector2 = person.point
	person.point = detail.town.portals[0] + Vector2.RIGHT
	detail.apply_teleport(detail.town.portals[0])
	check(detail.nearby_resident == person and not detail.companion_label.text.ends_with("· E"), "The portal takes priority over speaking.")
	person.point = waiting_point
	detail.apply_teleport(pier)
	var model := Simulation.new()
	model.load_map(view.world_document)
	check(model.restore_state(sim.save_state()), "Load the gift.")
	var friend = model.society.all_people[id]
	check(friend.memory.attitude() == "Благодарность" and friend.silver == 200, "Identify the same passenger after load.")
	dialog.simulation = model
	for step in 960:
		model.advance(0.125)
		if friend.cultivation != null:
			break
	check(friend.cultivation != null and friend.medicines[0] == 1, "The passenger buys the manual and medicine at an actual shop.")
	model.hero_point = friend.point + Vector2.RIGHT
	dialog.start(friend)
	dialog.choose(0)
	check(not dialog.choices.is_empty() and dialog.line.text.contains("мануал") and dialog.line.text.contains("Esc"), "Explain how to leave the conversation and keep the lesson.")
	dialog.handle_key(KEY_ESCAPE)
	model.study_scroll(0)
	dialog.start(friend)
	var before: float = model.hero.manual_progress[0]
	dialog.choose(0)
	check(model.hero.manual_progress[0] == before + 10 and friend.memory.attitude() == "Дружба", "Give a single lesson.")
	dialog.dismiss()
	check(model.restore_state(model.save_state()), "Load a completed lesson.")
	friend = model.society.all_people[id]
	dialog.start(friend)
	dialog.choose(0)
	check(model.hero.manual_progress[0] == before + 10, "Do not grant the lesson twice after load.")
	dialog.dismiss()
	check(model.restore_state(untouched), "Load the pier before meeting.")
	var stranger = model.society.all_people[id]
	for step in 960:
		model.advance(0.125)
		if stranger.cultivation != null:
			break
	check(stranger.cultivation != null and stranger.medicines[0] == 0 and stranger.memory.visits == 0, "Walking past allows normal settlement without creating a relationship.")
	check(model.restore_state(model.save_state()), "Load a world where the player walked past.")
	stranger = model.society.all_people[id]
	dialog.start(stranger)
	check(stranger.memory.attitude() == "Знакомство" and not dialog.line.text.contains("серебра"), "The request expires on settlement.")
	dialog.dismiss()
	model.duel_city = 0
	model.duel_opponent = stranger
	model.next_duel_hit = model.elapsed
	model.advance_duel()
	check(model.restore_state(model.save_state()), "Load the result of leaving the arena.")
	stranger = model.society.all_people[id]
	dialog.start(stranger)
	check(dialog.line.text.contains("покинул арену"), "A later conversation recalls the duel.")
	dialog.dismiss()
	for choice in [1, 2]:
		check(model.restore_state(initial), "Reload the pier.")
		var other = model.society.all_people[id]
		dialog.start(other)
		dialog.choose(choice)
		dialog.dismiss()
		check(model.silver == 150 and other.silver == 150, "Refusal costs nothing.")
		check(model.restore_state(model.save_state()), "Load the refusal.")
		other = model.society.all_people[id]
		dialog.start(other)
		if choice == 1:
			check(other.memory.attitude() == "Знакомство" and not dialog.line.text.contains("Спасибо"), "Neutral refusal stays neutral.")
		else:
			check(other.memory.attitude() == "Обида", "Remember the insult.")
			dialog.choose(0)
			check(other.memory.attitude() == "Примирение", "Allow an apology.")
		dialog.dismiss()
	initial.region.society.people[id].memory.ferry = 999
	check(not model.restore_state(initial), "Reject unknown relationship values.")
	for saved in initial.region.society.people:
		saved.erase("memory")
	check(model.restore_state(initial) and model.society.all_people[id].memory.visits == 0, "Load older saves without invented encounters.")
	if failures == 0:
		print("PASS: Passenger choices, journal and saved relationships.")
	quit(1 if failures else 0)
