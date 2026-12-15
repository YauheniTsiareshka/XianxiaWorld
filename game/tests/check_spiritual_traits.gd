extends SceneTree

const Main = preload("res://main.tscn")
const Cultivation = preload("res://cultivation_state.gd")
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
	root.add_child(view)
	await process_frame
	var menu = view.title_menu
	if menu.get("root_buttons") == null or menu.get("gift_buttons") == null:
		printerr("FAIL: A new game must offer a root and a training talent.")
		quit(1)
		return
	root.size = Vector2i(640, 580)
	await process_frame
	menu.root_buttons[1].button_pressed = true
	menu.gift_buttons[1].button_pressed = true
	await process_frame
	check(menu.layout.get_rect().end.y < 580 and menu.layout.get_rect().end.x < 640, "Fit character creation on a small screen.")
	menu.new_game_button.pressed.emit()
	await process_frame
	view.set_physics_process(false)
	var sim = view.simulation
	var hero = sim.hero
	check(hero.traits.root == 1 and hero.traits.gift == 1, "Use both title menu choices.")
	check(hero.hp == 108.0 and hero.qi == 560.0 and sim.silver == 150, "Do not change starting resources.")
	var detail = view.terrain_view
	detail.set_physics_process(false)
	var scroll = detail.character_panel.scroll
	detail.character_panel.open_page(scroll.Page.ATTRIBUTES)
	await process_frame
	await process_frame
	check(not detail.character_panel.journal.header.get_global_rect().intersects(view.time_controls.get_global_rect()), "Small scroll header must clear time controls.")
	check(detail.character_panel.journal.workspace.encloses(detail.character_panel.journal.get_rect()), "Keep the whole scroll in its workspace.")
	scroll.show_page(scroll.Page.BACKPACK)
	check(scroll.bag_detail.text.contains("Лёд") and scroll.bag_detail.text.contains("+0%"), "Show compatibility before studying a manual.")
	sim.study_scroll(0)
	root.size = Vector2i(1040, 790)
	scroll.show_page(scroll.Page.ABILITIES)
	await process_frame
	await process_frame
	check(scroll.ability_detail.text.contains("Сноровка") and scroll.paper_scroll.get_global_rect().encloses(scroll.ability_source.get_global_rect()), "Keep the first skill and source action in view.")
	var other = Cultivation.new()
	var day_rate := 24.0 * 0.70 * 1.01
	other.traits.gift = 1
	for student in [hero, other]:
		student.practice(0.5, 1.0, 0.70)
	check(is_equal_approx(hero.manual_progress[0], day_rate * 0.5 * 1.70), "Mismatched root and skill talent keep ordinary practice unchanged.")
	check(is_equal_approx(other.manual_progress[0], hero.manual_progress[0] * 1.20), "Same manual, time, place and talent, different roots.")
	other.traits.gift = 0
	check(is_equal_approx(other.manual_knowledge_rate(1.0), day_rate * 1.30), "Root and manual talent add, independently of terrain.")
	other.traits.root = 2
	check(other.traits.root_bonus(0) == 10 and other.traits.root_bonus(1) == 10 and other.traits.root_bonus(2) == 20, "Water should favor its own manual and give partial affinity to the others.")
	hero.learn_manual(1)
	hero.select_manual(1)
	check(is_equal_approx(hero.manual_knowledge_rate(1.0), 24.0 * 0.70 * 1.02 * 1.12 * 1.20), "Switching manuals uses the correct absorption and root.")
	hero.practice_ability(0, 0.1, 1.0)
	hero.practice_ability(2, 0.1, 1.0)
	check(is_equal_approx(hero.ability_progress(0), 0.1 * 24.0 * 0.70 * 1.02 * 1.05 * 1.10), "Skill affinity must follow the source book, not the active book.")
	check(is_equal_approx(hero.ability_progress(2), 0.1 * 24.0 * 0.70 * 1.02 * 1.05 * 1.30), "Skill talent adds to the ice root for Ice Needle.")
	var previous: float = hero.manual_progress[1]
	hero.gain_knowledge(5.0)
	check(hero.manual_progress[1] == previous + 5.0, "Fixed rewards are not meditation.")
	sim.hero_point = sim.town.statues[0] + Vector2(0, 4)
	sim.toggle_hero_meditation()
	scroll.show_page(scroll.Page.ATTRIBUTES)
	check(scroll.affinity_text.text.contains("Лёд") and scroll.affinity_text.text.contains("+20%") and scroll.affinity_text.text.contains("+70%"), "Explain root and terrain separately.")
	sim.advance(5.0)
	sim.stop_hero_meditation("")
	check(sim.news.summary.contains("Лёд") and sim.news.summary.contains("+70%"), "Summary must explain the difference.")
	scroll.selected_technique = 1
	scroll.show_page(scroll.Page.TECHNIQUES)
	check(scroll.technique_detail.text.contains("+20%"), "Show the selected technique's bonus.")
	sim.toggle_hero_meditation()
	sim.advance(5.0)
	scroll.selected_technique = 0
	scroll.apply_selected_technique()
	check(sim.hero_meditating and sim.news.practice.modifiers.contains("Лёд +0%"), "Switching books during meditation starts a fresh comparison.")
	sim.stop_hero_meditation("")
	var roots := {}
	var gifts := {}
	for resident in sim.residents:
		roots[resident.traits.root] = true
		gifts[resident.traits.gift] = true
	check(roots.size() == 3 and gifts.size() == 2, "Generate diverse NPC traits.")
	var npc = sim.residents.filter(func(person): return person.cultivation == null).front()
	var id: int = sim.society.all_people.find(npc)
	var innate: Dictionary = npc.traits.save_state()
	var snapshot: Dictionary = sim.save_state()
	var loaded = Sim.new()
	loaded.load_map(view.world_document)
	check(loaded.restore_state(snapshot) and loaded.hero.traits.save_state() == hero.traits.save_state(), "Retain the chosen hero traits.")
	npc = loaded.society.all_people[id]
	npc.begin_cultivation(0)
	check(npc.cultivation.traits.save_state() == innate, "Mortal traits survive loading and taking up cultivation.")
	var peer = Cultivation.new()
	peer.traits = npc.traits
	peer.practice(0.25, 1.0)
	npc.cultivation.practice(0.25, 1.0)
	check(is_equal_approx(peer.manual_progress[0], npc.cultivation.manual_progress[0]), "NPC and hero practice by the same rules.")
	check(loaded.restore_state(loaded.save_state()) and loaded.society.all_people[id].traits.save_state() == innate, "Cultivating NPC traits survive reload.")
	snapshot.hero.traits.root = 22
	check(not loaded.restore_state(snapshot), "Reject an invalid root.")
	snapshot.hero.traits = {"root": 0, "gift": -1}
	check(not loaded.restore_state(snapshot), "Reject an invalid talent.")
	snapshot.hero.erase("traits")
	for saved in snapshot.region.society.people:
		saved.erase("traits")
		if saved.cultivation != null:
			saved.cultivation.erase("traits")
	check(loaded.restore_state(snapshot) and loaded.society.all_people[id].traits.save_state() == innate and loaded.hero.traits.root == 0 and loaded.hero.traits.gift == 0, "Legacy NPC migration is reproducible and the hero receives the default traits.")
	if failures == 0:
		print("PASS: spiritual roots, talents, practice parity, title menu, scroll and compatible saves.")
	quit(1 if failures else 0)
