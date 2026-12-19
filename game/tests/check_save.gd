extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Main = preload("res://main.tscn")
const Cultivation = preload("res://cultivation_state.gd")
const GameSave = preload("res://game_save.gd")
const Generator = preload("res://world_generator.gd")
const WORLD_RECT := Rect2(0, 0, 100000, 100000)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var clock := Sim.new()
	if clock.clock_text() != "День 1 · 08:00":
		fail("A new game must start at 08:00.")
		return
	clock.advance(30.0)
	if clock.clock_text() != "День 1 · 09:12":
		fail("Thirty real seconds must advance the world clock by one hour and twelve minutes.")
		return
	var migration_error := check_legacy_clock()
	if not migration_error.is_empty():
		fail(migration_error)
		return
	var directory := OS.get_temp_dir().path_join("xianxia-save-test-" + str(OS.get_process_id()))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scratch="):
			directory = argument.trim_prefix("--scratch=")
	if DirAccess.make_dir_recursive_absolute(directory) != OK or not write_map(directory, 41723):
		fail("The test must be able to create a private map fixture.")
		return
	var view := await open_world(directory, false)
	var title := view.get_node_or_null("TitleMenu")
	if title == null or not title.visible or view.terrain_view != null:
		fail("Launching the game must show the title menu before opening the player view.")
		return
	var waiting_time: float = view.simulation.elapsed
	view._physics_process(3.0)
	view._process(300.0)
	if view.simulation.elapsed != waiting_time or FileAccess.file_exists(GameSave.path_for(directory, map_path(directory), "41723")):
		fail("Waiting at the title menu must leave the simulation and save files untouched.")
		return
	if not title.continue_button.disabled:
		fail("Continue must be disabled until this map has a save.")
		return
	title.new_game_button.pressed.emit()
	await process_frame
	if view.terrain_view == null or view.simulation.town == null or title.visible:
		fail("The active region is required for the save and ridge integration check.")
		return
	var model: Sim = view.simulation
	var ridge_error := check_ridges(model)
	if not ridge_error.is_empty():
		fail(ridge_error)
		return
	model.elapsed = 270.0 * Sim.SECONDS_PER_DAY + 18.5
	model.society.now = model.elapsed
	model.society.last_day = 270
	model.society.next_ferry = 273
	# Catch up the other regions before recording the population at day 270.
	model.advance_regions()
	model.hero = Cultivation.new(21)
	model.hero.hp = 311.0
	model.hero.qi = 441.0
	model.hero.pills[0] = 3
	model.hero.train_ability(0, 85.0)
	model.hero_point = model.town.portals[1] + Vector2(0, 2.0)
	model.explore(model.hero_point)
	model.medicines[1] = 6
	model.scrolls[1] = 1
	model.herbs[3] = 2
	model.beast_materials = PackedInt32Array([2, 0, 0, 1, 1, 1, 2, 1, 0, 1, 2])
	model.silver = 671
	model.society.treasuries[0] = 250
	model.society.treasuries[1] = 762
	model.society.treasuries[2] = 491
	model.market.funds[2] = 376
	model.market.funds[0] = 55
	model.market.funds[1] = 925
	model.abilities.clear_slot(0)
	model.abilities.assign_slot(model.hero, 3, 0)
	if not model.fire_basic_attack(Vector2.RIGHT):
		fail("The fixture must include an in-flight basic attack.")
		return
	var resident = model.society.all_people[14]
	var rival = model.society.all_people[15]
	resident.point += Vector2(0.25, 0.5)
	resident.silver = 314
	resident.rival = rival
	model.wildlife.advance(0.0, 270)
	var dens := get_dens(model)
	if dens.size() != 18 or not dens[0].raiding:
		fail("The fixture must include a raid.")
		return
	var destroyed: int = dens[0].id
	if not model.wildlife.strike_target("den", destroyed, 100000.0, 270):
		fail("The fixture must remember one destroyed den.")
		return
	model.society.add_remains(resident.point + Vector2.UP, "Попутчик", 10, PackedInt32Array([0, 0, 0]),
		PackedInt32Array([0, 0]), PackedInt32Array([0, 1, 0, 0]), PackedInt32Array([0, 0, 0, 0]), true)
	var dawn: float = model.elapsed
	var position: Vector2 = model.hero_point
	var world_seed: String = model.seed
	var save_path := GameSave.path_for(directory, view.source_path, world_seed)
	var expected_society := model.society.save_state()
	var expected_migration := model.migration.save_state()
	var expected_capacity := model.society.capacity.duplicate()
	var expected_funds := model.market.funds.duplicate()
	var expected_treasuries := model.society.treasuries.duplicate()
	var expected_animals := model.wildlife.save_state(model.society.all_people)
	var expected_fog := model.fog_cells.duplicate()
	view._process(299.0)
	if FileAccess.file_exists(save_path):
		fail("Auto-save must wait five full minutes of active play.")
		return
	view._process(1.0)
	if GameSave.read(save_path).is_empty():
		fail("The regular update must create a readable autosave.")
		return
	model.silver = 772
	view.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	if not view.saved_on_close or GameSave.read(save_path + ".bak").is_empty():
		fail("Window close must save the latest state and retain the prior valid snapshot.")
		return
	view.queue_free()
	await process_frame
	var reopened := await open_world(directory, false)
	if reopened == null or reopened.title_menu.continue_button.disabled:
		fail("Continue must be available when the map has a saved campaign.")
		return
	reopened.title_menu.continue_button.pressed.emit()
	await process_frame
	if reopened.terrain_view == null or not reopened.campaign_paused or not reopened.title_menu.visible:
		fail("The saved game must reopen its player view.")
		return
	var restored: Sim = reopened.simulation
	reopened._physics_process(3.0)
	reopened._process(300.0)
	if restored.migration.save_state()!=expected_migration or restored.society.capacity!=expected_capacity:
		fail("New villages, camps, travel and housing must survive a restart.")
		return
	if restored.elapsed != dawn or reopened.terrain_view.can_process():
		fail("Loading a save must freeze both the world clock and player input until resuming.")
		return
	if reopened.terrain_view.area.modulate.r >= 0.7:
		fail("Opening a nighttime save must show night lighting before the game resumes.")
		return
	if restored.elapsed != dawn or restored.hero_point != position or reopened.terrain_view.hero_position != position or restored.silver != 772:
		fail("Opening the game must load the last exit's position, silver and exact game time.")
		return
	if restored.fog_cells != expected_fog or restored.hero.pills[0] != 3 or restored.medicines[1] != 6 or restored.herbs[3] != 2 or restored.scrolls[1] != 1 or restored.hero.hp != 311.0 or restored.hero.qi != 441.0:
		fail("The backpack, stats and fog must survive a restart.")
		return
	if restored.beast_materials != PackedInt32Array([2, 0, 0, 1, 1, 1, 2, 1, 0, 1, 2]):
		fail("Hides, fangs and cores must survive a restart in the backpack.")
		return
	if restored.society.treasuries != expected_treasuries or restored.market.funds != expected_funds or restored.residents[14].rival != restored.residents[15] or restored.residents[14].silver != 314:
		fail("Town treasuries, market accounts and resident relationships must survive a restart.")
		return
	var changed := difference(restored.society.save_state(), expected_society, "society")
	if changed.is_empty():
		changed = difference(restored.wildlife.save_state(restored.society.all_people), expected_animals, "wildlife")
	if not changed.is_empty():
		fail("Residents, loot, dens and active pack raids must round-trip without losing their state. " + changed)
		return
	if restored.abilities.slotted[3] != 0 or restored.abilities.projectiles.size() != 1 or restored.wildlife.den_point(destroyed).is_finite():
		fail("The same quick slots, projectiles and destroyed den must be restored.")
		return
	reopened.title_menu.continue_button.pressed.emit()
	if reopened.campaign_paused or reopened.title_menu.visible or not reopened.terrain_view.can_process():
		fail("The pause control must restore game input and close the pause overlay.")
		return
	reopened._physics_process(0.25)
	var resumed_time := dawn + 0.25
	if restored.elapsed != resumed_time:
		fail("The simulation clock must advance after resuming from the pause overlay.")
		return
	var invalid := restored.save_state()
	invalid.fields.elapsed = "invalid"
	if restored.restore_state(invalid) or restored.elapsed != resumed_time:
		fail("A malformed snapshot must leave the active world untouched.")
		return
	reopened.persistence_enabled = false
	reopened.queue_free()
	await process_frame
	var corrupt := FileAccess.open(save_path, FileAccess.READ_WRITE)
	if corrupt == null:
		fail("The test must be able to simulate a damaged primary save.")
		return
	corrupt.seek(4)
	corrupt.store_32(GameSave.VERSION + 1)
	corrupt.close()
	var fallback := await open_world(directory)
	if fallback == null or fallback.simulation.silver != 671 or fallback.simulation.elapsed != dawn:
		fail("A damaged version field must fall back to the last intact autosave.")
		return
	if not fallback.save_game() or GameSave.write(save_path, invalid, false) != OK:
		fail("A corrupt version field must allow repair, and semantic corruption must be testable.")
		return
	fallback.persistence_enabled = false
	fallback.queue_free()
	await process_frame
	var waiting := await open_world(directory, false)
	waiting.title_menu.new_game_button.pressed.emit()
	var dialog: ConfirmationDialog = waiting.title_menu.new_game_dialog
	if not dialog.visible or waiting.session_started:
		fail("Starting over with an existing campaign must wait for confirmation.")
		return
	dialog.get_cancel_button().pressed.emit()
	await process_frame
	if dialog.visible or waiting.session_started or waiting.title_menu.continue_button.disabled:
		fail("Cancelling a new game must return to the title menu (dialog visible %s, started %s, Continue disabled %s)." % [
			dialog.visible, waiting.session_started, waiting.title_menu.continue_button.disabled,
		])
		return
	var checkpoint_before := FileAccess.get_file_as_bytes(save_path)
	waiting.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	if FileAccess.get_file_as_bytes(save_path) != checkpoint_before:
		fail("Closing from the title menu must preserve the previous campaign.")
		return
	waiting.queue_free()
	await process_frame
	var fresh := await open_world(directory, false)
	fresh.title_menu.new_game_button.pressed.emit()
	fresh.title_menu.new_game_dialog.get_ok_button().pressed.emit()
	await process_frame
	if fresh.campaign_paused or fresh.terrain_view == null or fresh.simulation.clock_text() != "День 1 · 08:00" or fresh.simulation.silver != Sim.STARTING_SILVER or fresh.simulation.hero.active_manual != -1:
		fail("Confirming a new game must open a fresh, unpaused campaign with its starting equipment.")
		return
	fresh.persistence_enabled = false
	fresh.queue_free()
	await process_frame
	fallback = await open_world(directory)
	if fallback.simulation.silver != 671 or not fallback.save_game() or GameSave.read(save_path + ".bak").fields.elapsed != dawn:
		fail("Recovery from a rejected snapshot must preserve the intact backup.")
		return
	if not write_map(directory, 18):
		fail("The test must be able to replace its private map fixture.")
		return
	fallback.read_world()
	if fallback.simulation.seed != "18" or fallback.simulation.silver != Sim.STARTING_SILVER or fallback.terrain_view.hero_position != Vector2(Sim.Town.SPAWN):
		fail("Switching to a new seed must start an independent campaign.")
		return
	if not write_map(directory, 41723):
		fail("The test must be able to restore its private map fixture.")
		return
	fallback.read_world()
	if fallback.simulation.silver != 671 or fallback.terrain_view.hero_position != position or fallback.simulation.elapsed != dawn:
		fail("Switching back to the same seed must resume its own save.")
		return
	fallback.persistence_enabled = false
	fallback.queue_free()
	await process_frame
	DirAccess.remove_absolute(save_path)
	DirAccess.remove_absolute(save_path + ".bak")
	DirAccess.remove_absolute(GameSave.path_for(directory, map_path(directory), "18"))
	DirAccess.remove_absolute(map_path(directory))
	print("PASS: title menu, new game confirmation, paused Continue, save and recovery, original world clock and impassable ridges")
	quit()

func open_world(directory: String, enter_game := true) -> Control:
	var game := Main.instantiate()
	game.source_path = map_path(directory)
	game.save_directory = directory
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	await process_frame
	if enter_game:
		var title := game.get_node_or_null("TitleMenu")
		if title != null:
			title.continue_button.pressed.emit()
			await process_frame
			if game.campaign_paused:
				title.continue_button.pressed.emit()
	return game

func map_path(directory: String) -> String:
	return directory.path_join("test-continent.json")

func write_map(directory: String, seed: int) -> bool:
	var file := FileAccess.open(map_path(directory), FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(Generator.generate(seed)))

func get_dens(model: Sim) -> Array:
	return model.wildlife.markers(WORLD_RECT).filter(func(marker: Dictionary) -> bool: return marker.type == "den")

func difference(a: Variant, b: Variant, path: String) -> String:
	if typeof(a) != typeof(b):
		return "%s changed from %s to %s." % [path, type_string(typeof(b)), type_string(typeof(a))]
	if a is Dictionary:
		if a.size() != b.size():
			return "%s changed dictionary size." % path
		for key in b:
			if not a.has(key):
				return "%s lost key %s." % [path, key]
			var changed := difference(a[key], b[key], "%s.%s" % [path, key])
			if not changed.is_empty():
				return changed
	elif a is Array:
		if a.size() != b.size():
			return "%s changed array size." % path
		for index in a.size():
			var changed := difference(a[index], b[index], "%s[%s]" % [path, index])
			if not changed.is_empty():
				return changed
	elif a != b:
		return "%s changed from %s to %s." % [path, str(b).left(200), str(a).left(200)]
	return ""

func check_legacy_clock() -> String:
	var model := Sim.new()
	model.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var legacy := model.save_state()
	legacy.erase("seconds_per_day")
	legacy.fields.elapsed = 2600.0
	legacy.fields.last_qi_pill_at = 2590.0
	legacy.fields.recover_hero_at = 2602.0
	legacy.hero.breakthrough_finish_at = 2600.5
	legacy.region.society.now = 2600.0
	legacy.region.society.last_day = 43
	legacy.region.society.next_ferry = 45
	legacy.region.society.next_decisions = 2600.25
	legacy.region.society.people[0].shift_ends_at = 2630.0
	if not model.restore_state(legacy) or model.clock_text() != "День 44 · 08:00":
		return "An old save must retain its calendar date and time."
	if model.society.now != model.elapsed or model.society.last_day != 43 or model.society.next_ferry != 45 \
			or model.society.all_people[0].shift_ends_at - model.elapsed != 300.0 or model.elapsed - model.last_qi_pill_at != 100.0:
		return "Old shifts, ferries and pill tolerance must retain their dates on the slower clock."
	if model.recover_hero_at - model.elapsed != 2.0 or model.hero.breakthrough_finish_at - model.elapsed != 0.5 \
			or model.society.next_decisions - model.elapsed != 0.25:
		return "Short action timers must retain their real duration across clock migration."
	var saved := model.save_state()
	if not model.restore_state(saved) or model.elapsed != saved.fields.elapsed:
		return "A migrated save must keep its timestamp when loaded again."
	return ""

func check_ridges(model: Sim) -> String:
	if model.town.ridges.size() != Sim.Mountains.DOORS.size():
		return "Each cave needs a mountain ridge."
	for ridge in model.town.ridges:
		var bounds: Rect2 = ridge.bounds
		var left := Vector2(bounds.position.x - 3.0, bounds.get_center().y)
		var right := Vector2(bounds.end.x + 3.0, left.y)
		if not model.town.ridge_crossed(left, right) or model.is_regional_land(bounds.get_center()):
			return "Each mountain ridge must block terrain traversal."
		var blink := model.teleport_landing(left, Vector2.RIGHT, left.distance_to(right))
		if not blink.is_finite() or model.town.ridge_crossed(left, blink, Sim.FOOT_RADIUS):
			return "A teleport must stop on the near side of a ridge."
		var route := model.town.ridge_detour(left, right)
		if route.size() <= 1 or route[-1] != right:
			return "A route should work around each mountain ridge."
	return ""

func fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
