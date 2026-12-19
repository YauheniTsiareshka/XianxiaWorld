extends "res://tests/check_hundred_days.gd"

const Sites = preload("res://mountain_sites.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var legacy := sim.save_state()
	legacy.erase("mountain_days")
	legacy.erase("spirit_herbs")
	check(Sites.DOORS.size() == sim.town.ridges.size(), "Every ridge has a cave")
	for i in Sites.DOORS.size():
		var door: Vector2 = Sites.DOORS[i]
		sim.hero_point = door
		check(sim.is_regional_land(door), "Entrance must be on land")
		check(not sim.town.ridge_at(door, sim.FOOT_RADIUS), "Entrance must be accessible")
		check(sim.interact_region() and sim.hero_point != door, "Enter mountain grotto")
		check(sim.current_cave() == i and not sim.mountain_hint().is_empty(), "Arrival and prompt")
		check(sim.interact_region() and sim.hero_point == door, "Leave through the stairs")
		if i < Sites.SPRING_COUNT:
			check(sim.is_regional_land(Sites.SPOTS[i]), "Plant beside waterfall is accessible")
		for x in range(-10, 11):
			for y in range(-4, 8):
				var tile: Vector2 = Sites.CENTERS[i] + Vector2(x, y)
				if Sites.cave_at(tile) == i:
					check(sim.town.ridge_at(tile), "Interior must be sealed off from outdoor actors")
		sim.hero_point = Sites.CENTERS[i]
		check(sim.hero_terrain_bonus() == 0.7, "Stone lotus")
		check(not sim.fire_basic_attack(Vector2.DOWN) and not sim.combat_status().alive, "Cave is safe")
		check(sim.teleport_landing(sim.hero_point, Vector2.RIGHT, 100.0) == Vector2.INF, "No teleport through cliff")
		var qi := sim.hero.qi
		sim.receive_region_hit(50, door)
		check(sim.hero.qi == qi and not sim.interact_region(), "No hits or exit from center")
	for i in Sites.SPOTS.size():
		sim.hero_point = Sites.SPOTS[i]
		var kind: int = Sites.KINDS[i]
		var before := sim.spirit_herbs[kind]
		check(sim.nearby_spirit() == i and sim.interact_region(), "Pick plant %d" % i)
		check(sim.nearby_spirit() == -1 and sim.spirit_herbs[kind] == before + 1, "No duplicate")
	var last := Sites.CENTERS.size()-1
	var harvest := sim.spirit_herbs.duplicate()
	check(sim.current_cave() == last and sim.hero_terrain_bonus() == 0.0, "Outside lotus")
	var saved := sim.save_state()
	check(not sim.consume_spirit(0) and not sim.consume_spirit(1), "No waste when full or without manual")
	sim.hero.hp = 0.2 * sim.hero.max_hp()
	sim.hero.qi = 0.0
	check(sim.consume_spirit(1) and is_equal_approx(sim.hero.hp, 0.7 * sim.hero.max_hp()) and sim.hero.qi == 0.5 * sim.hero.max_qi(), "Berry recovery")
	sim.hero.learn_manual(0)
	check(sim.consume_spirit(0) and sim.hero.manual_levels[0] == 2 and sim.hero.manual_progress[0] == 15.0, "Lily grants raw knowledge")
	check(sim.spirit_herbs == PackedInt32Array([harvest[0]-1,harvest[1]-1]), "One dose each")
	check(sim.restore_state(saved) and sim.current_cave() == last and sim.spirit_herbs == harvest, "Load inside cave")
	sim.elapsed += 6 * sim.SECONDS_PER_DAY
	check(sim.nearby_spirit() == -1, "Harvest cooldown survives loading")
	sim.elapsed += sim.SECONDS_PER_DAY
	check(sim.nearby_spirit() == Sites.SPOTS.size()-1, "New crop")
	saved.mountain_days[0] = 99999
	check(not sim.restore_state(saved) and sim.nearby_spirit() == Sites.SPOTS.size()-1, "Reject impossible day atomically")
	check(sim.restore_state(legacy) and sim.spirit_herbs == Sites.empty_stock() and sim.mountain_days == Sites.new_harvest(), "Legacy save")
	sim.spirit_herbs[1] = 2
	sim.receive_region_hit(100000.0, sim.hero_point)
	check(sim.spirit_herbs[1] == 0 and sim.society.remains.back().spirit_herbs[1] == 2, "Death drops harvest")
	check(sim.restore_state(sim.save_state()) and sim.society.remains.back().spirit_herbs[1] == 2, "Drops saved")
	await check_view()
	if not failed:
		print("Mountain caves, meditation, harvest, inventory and saves OK")
	quit(1 if failed else 0)

func check_view() -> void:
	var view = preload("res://main.tscn").instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	root.add_child(view)
	await process_frame
	view.set_physics_process(false)
	var detail = view.terrain_view
	detail.set_physics_process(false)
	var world = view.simulation
	var pupil = world.society.sect.find_member(&"disciple")
	pupil.point = Sites.CENTERS[0] + Vector2(1.35, 0)
	pupil.meditating = true
	pupil.task = &"cave_lotus"
	pupil.mountain_id = 0
	for i in Sites.DOORS.size():
		var door: Vector2 = Sites.DOORS[i]
		world.hero_point = door
		world.explore(door)
		var spring := i < Sites.SPRING_COUNT
		if spring:
			world.explore(Sites.FALLS[i])
		detail.apply_teleport(door)
		check(detail.has_solid_ground(door) and (not spring or detail.has_solid_ground(Sites.SPOTS[i])), "Dry feet at entry and waterfall")
		check(not detail.has_solid_ground(Sites.CENTERS[i]), "No entry through rock")
		detail.interact_world()
		check(detail.mountain_view.room.visible and detail.mountain_view.room.texture != null and detail.hero_position == world.hero_point, "Cave layer")
		check(not detail.has_solid_ground(Sites.CENTERS[i] + Vector2.UP * 5), "Cave wall blocks walking")
		check(detail.resident_sprites[pupil].is_visible_in_tree() == (i == 0), "Visitor visible in the same cave only")
		if i == 0:
			check(detail.meditation_marks.has(pupil), "Cave practice aura")
		detail.toggle_survey_map()
		var places: Dictionary = detail.survey_map.local_landmarks()
		check(detail.survey_map.hero == door and places.get(Sites.NAMES[i]) == door and places.get("Водопад") == (Sites.FALLS[i] if spring else null), "Survey map shows surface landmarks")
		detail.toggle_survey_map()
		for step in 12:
			detail.advance_hero(Vector2.UP, 0.1)
		check(detail.hero_position.y < Sites.CENTERS[i].y + 3.5 and world.current_cave() == i, "Can walk up from stairs")
		world.hero_point = Sites.SPOTS[i + Sites.SPRING_COUNT]
		detail.apply_teleport(world.hero_point)
		detail.interact_world()
		check(not detail.mountain_view.plants[i + Sites.SPRING_COUNT].visible and not detail.mountain_view.plants[i].visible, "Picked and exterior plants hidden")
		world.hero_point = Sites.CENTERS[i] + Sites.STAIRS
		detail.apply_teleport(world.hero_point)
		detail.interact_world()
		check(detail.center == door and detail.hero_position == door and (not spring or detail.mountain_view.plants[i].visible), "Exit restores world and camera")
	world.hero_point = Sites.CENTERS[0] + Vector2(10, 0)
	detail.apply_teleport(world.hero_point)
	check(not detail.resident_sprites[pupil].is_visible_in_tree(), "Visitor hidden through rock")
	var bag = detail.character_panel.scroll
	world.hero.learn_manual(0)
	bag.show_page(bag.Page.BACKPACK)
	for id in bag.bag_items.size():
		var item: Dictionary = bag.bag_items[id]
		if item.kind == "spirit_herb" and item.index == 0:
			bag.selected_item = id
			bag.refresh()
			check(item.icon != null and bag.bag_action.visible and not bag.bag_action.disabled, "Lily action")
			bag.use_selected_item()
	check(world.spirit_herbs == PackedInt32Array([Sites.CENTERS.size()/2-1,Sites.CENTERS.size()/2]), "Bag uses selected herb")
	view.queue_free()
	await process_frame
