extends SceneTree

const Generator = preload("res://world_generator.gd")
const WorldData = preload("res://world_data.gd")
const Scene = preload("res://main.tscn")
const TileArt = preload("res://terrain_tiles.gd")
const Terrain = preload("res://terrain_generator.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Market = preload("res://region_market.gd")
const Aura = preload("res://meditation_aura.gd")
const Cultivation = preload("res://cultivation_state.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1 or not arguments[0].begins_with("--world="):
		fail("Pass --world=<scratch path> to the view test.")
		return
	var path := WorldData.absolute_path(arguments[0].trim_prefix("--world="))
	if FileAccess.file_exists(path):
		fail("The scratch file must not already exist.")
		return
	var initial := JSON.stringify(Generator.generate(41723))
	if not write_fixture(path, initial):
		fail("Could not create the initial scratch map.")
		return
	var view = Scene.instantiate()
	view.persistence_enabled = false
	view.show_title_menu = false
	if view.get("window_layout") != null:
		view.window_layout = view.window_layout.get_script().new(path + ".ui.cfg")
	root.add_child(view)
	if not view.loaded or view.regions.size() != 20 or view.seed_text != "41723":
		fail("The main scene did not read the initial file.")
		return
	await process_frame
	var startup = view.terrain_view
	if startup.get_node_or_null("HudDock") == null:
		fail("The hero view must expose a compact bottom-right launcher.")
		return
	if view.get("simulation") == null or startup.get_node_or_null("CultivationPanel") == null:
		fail("The world must own the simulation and expose the hero's cultivation in the game.")
		return
	if startup.get_node_or_null("HeroStatus") == null:
		fail("The hero must have a movable portrait with live health and qi meters.")
		return
	if startup.town_walks.size() != 6 or startup.common_lotus_poses.size() != 4:
		fail("Every resident appearance must have directional movement and a seated cultivation pose.")
		return
	var recruit = startup.residents[0]
	var sprite: Sprite2D = startup.resident_sprites[recruit]
	startup.position_resident_pose(recruit, sprite)
	var civilian_texture := sprite.texture
	recruit.paid_guard = true
	startup.position_resident_pose(recruit, sprite)
	var uniform_visible: bool = startup.town_walks[2].has(sprite.texture)
	recruit.paid_guard = false
	startup.position_resident_pose(recruit, sprite)
	if not uniform_visible or sprite.texture != civilian_texture:
		fail("Joining the guard must immediately change the displayed costume and preserve the civilian appearance.")
		return
	if startup == null or startup.center != Vector2(24672, 85661):
		fail("The game must open the selected shore at 24.672 / 85.661 km.")
		return
	tap_key(KEY_P)
	var now:float=view.simulation.elapsed
	view._physics_process(1.0)
	if not startup.path_panel.visible or view.simulation.elapsed!=now:
		fail("Open path panel with P and pause while reading")
		return
	startup.path_panel.pages[1].pressed.emit()
	tap_key(KEY_ESCAPE)
	if startup.path_panel.visible or startup.path_panel.page!=1:
		fail("Switch to factions then close with Escape")
		return
	var daylight_failure := check_daylight(startup)
	if not daylight_failure.is_empty():
		fail(daylight_failure)
		return
	var world_lights_failure := check_world_lights(startup)
	if not world_lights_failure.is_empty():
		fail(world_lights_failure)
		return
	var camera_failure := check_fixed_scale(startup)
	if not camera_failure.is_empty():
		fail(camera_failure)
		return
	var intro_failure := await check_first_manual(view)
	if not intro_failure.is_empty():
		fail(intro_failure)
		return
	var fullscreen := view.get_node_or_null("Fullscreen") as Button
	if fullscreen == null or not fullscreen.visible or fullscreen.get_index() <= startup.get_index():
		fail("The starting shore must expose the fullscreen button.")
		return
	var town_group := startup.area.get_node_or_null("Scenery") as Node2D
	if town_group == null or not town_group.y_sort_enabled:
		fail("Region 17 must show the town, trees and hero in depth order.")
		return
	var buildings := 0
	var travel_gates := 0
	var trees: int = startup.town.trees.size()
	for child in town_group.get_children():
		if child.is_in_group("town_buildings"):
			buildings += 1
		if child.is_in_group("travel_gates") and child is Sprite2D and child.texture != null:
			travel_gates += 1
	if buildings != startup.town.buildings.size() or buildings < 24 or trees < 1900:
		fail("The scene must render every building in the regional roster and the expanded forest.")
		return
	if startup.town.trees.any(func(tree): return startup.terrain.river_at(tree.foot, 1.35)):
		fail("The expanded forest must leave both channels and their banks clear.")
		return
	if travel_gates != startup.town.portals.size() or startup.field_markers.body_art == null or startup.field_markers.den_art == null:
		fail("All portals, human remains and animal dens must load their new sprites.")
		return
	var herb_icons := {}
	for item: Dictionary in startup.character_panel.scroll.bag_items:
		if item.kind == "herb" and item.icon != null:
			herb_icons[item.icon] = true
	if herb_icons.size() != 4:
		fail("All four herbs must have distinct backpack icons.")
		return
	var scroll = startup.character_panel.scroll
	var ore_icons := {}
	var material_icons := {}
	for item: Dictionary in scroll.bag_items:
		if item.kind == "beast_material" and item.icon != null:
			material_icons[item.icon.get_image().get_data()] = true
		if item.kind == "ore" and item.icon != null:
			ore_icons[item.icon.get_image().get_data()] = true
	if ore_icons.size() != startup.simulation.Mines.NAMES.size():
		fail("Every ore grade must have a distinct backpack icon.")
		return
	if material_icons.size() != 7 or scroll.bag_slots.size() < scroll.bag_items.size():
		fail("The backpack must have room and distinct icons for all seven beast materials.")
		return
	for kind in ["wolf", "bear", "fox"]:
		var directions: Array = startup.wildlife_sprites.frames.get(kind, [])
		if directions.size() != 3 or directions.any(func(sheet: Array) -> bool: return sheet.size() != 12) or startup.field_markers.beast_remains.get(kind) == null:
			fail("All three animals must load twelve poses in each direction and have a fallen sprite.")
			return
	var animals = startup.simulation.wildlife
	var fox_leaders: Array = animals.markers(Rect2(0, 0, 100000, 100000)).filter(
		func(entry: Dictionary) -> bool: return entry.type == "fox" and entry.get("is_leader", false))
	if fox_leaders.size() != 4:
		fail("All four fox dens must have a living leader available for inspection.")
		return
	var inspection: Dictionary = startup.beast_inspection(animals.visible_beast(fox_leaders[0].id))
	if inspection.type != "fox" or inspection.label != "Лисица · Вожак" or inspection.rank != 11:
		fail("The inspection panel must identify the founding fox as the pack leader.")
		return
	var port_region := Terrain.points_in_meters(view.world_document.regions[16].polygon)
	for building in startup.town.buildings:
		var footprint: Rect2 = building.footprint
		for x: float in [footprint.position.x + 0.1, footprint.end.x - 0.1]:
			for y: float in [footprint.position.y + 0.1, footprint.end.y - 0.1]:
				var point := Vector2(x, y)
				if not Geometry2D.is_point_in_polygon(point, port_region) or startup.tile_value(Vector2i(point)) < Terrain.Ground.BEACH * Terrain.VARIANTS:
					fail("Building footprints must fit on land inside region 17.")
					return
		if startup.has_solid_ground(Vector2(footprint.position.x + 0.4, footprint.end.y + 0.1)):
			fail("The building wall beside the doorway must block the player.")
			return
	if not startup.has_solid_ground(Vector2(24660, 85658)):
		fail("The street outside the warehouse must be walkable.")
		return
	if startup.ground.get_used_cells_by_id(TileArt.COAST_SOURCE).is_empty():
		fail("The starting shore must use the generated coastal atlas.")
		return
	var transitions := startup.area.get_node_or_null("ShoreTransitions") as ColorRect
	if transitions == null or not transitions.visible or not transitions.material is ShaderMaterial:
		fail("The starting shore must show a transition layer between land and water.")
		return
	var shore_material := transitions.material as ShaderMaterial
	var samples := shore_material.get_shader_parameter("shore_samples") as Texture2D
	if samples == null or Vector2i(samples.get_size()) != startup.painted_tiles.size + Vector2i(2, 2):
		fail("Transition tiles need one row and column of neighbor samples outside the painted area.")
		return
	var land_samples := shore_material.get_shader_parameter("land_samples") as Texture2D
	if land_samples == null or land_samples.get_size() != samples.get_size():
		fail("Sand and grass transitions must have their own samples aligned with the coast.")
		return
	var hero := town_group.get_node_or_null("Hero") as Sprite2D
	var facing_button := startup.get_node_or_null("HeroFacing") as Button
	if hero == null or hero.texture == null or not hero.visible or facing_button == null:
		fail("The starting shore must show the hero and a control to inspect the four directions.")
		return
	var directions := {}
	for i in 4:
		directions[hero.texture] = true
		var feet := town_group.position + (hero.position + (hero.offset + hero.texture.get_size() * Vector2(0.5, 1.0)) * hero.scale) * town_group.scale
		if feet.distance_to(startup.area.size * 0.5) > 0.02:
			fail("Switching the sprite must keep the hero's feet centered (actual %s, expected %s)." % [feet, startup.area.size * 0.5])
			return
		facing_button.pressed.emit()
	if directions.size() != 4:
		fail("The orientation control must display four distinct sprites.")
		return
	var movement_failure := check_hero_movement(startup)
	if not movement_failure.is_empty():
		fail(movement_failure)
		return
	var journal_movement_failure := check_journal_movement(startup)
	if not journal_movement_failure.is_empty():
		fail(journal_movement_failure)
		return
	var doorway_failure := check_building_doors(startup)
	if not doorway_failure.is_empty():
		fail(doorway_failure)
		return
	var city_failure := check_city(startup)
	if not city_failure.is_empty():
		fail(city_failure)
		return
	var dialogue_failure := check_town_dialogue(startup)
	if not dialogue_failure.is_empty():
		fail(dialogue_failure)
		return
	var window_failure := await check_floating_windows(view, path + ".ui.cfg")
	if not window_failure.is_empty():
		fail(window_failure)
		return
	var inland_failure := check_inland_transitions(startup)
	if not inland_failure.is_empty():
		fail(inland_failure)
		return
	var shoal_failure := check_outer_shoal(startup)
	if not shoal_failure.is_empty():
		fail(shoal_failure)
		return
	var ability_failure := await check_ability_gameplay(view)
	if not ability_failure.is_empty():
		fail(ability_failure)
		return
	var simulation_failure := check_background_simulation(view)
	if not simulation_failure.is_empty():
		fail(simulation_failure)
		return
	var frame: Rect2 = view.map_rect()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = frame.position + view.regions[0].center * (frame.size.x / 100.0)
	view._gui_input(click)
	if view.selected != 0:
		fail("Clicking inside a region must select that region.")
		return
	view.region_button.pressed.emit()
	var detail = view.terrain_view
	if detail == null or detail.loaded_cells == 0 or detail.ground.get_used_cells().size() != detail.loaded_cells:
		fail("Opening a region must fill its local TileMapLayer from the saved continent.")
		return
	var atlas = detail.winter_view
	var winter = view.simulation.provinces[WorldData.WINTER_REGION]
	var winter_population := 0
	for account in winter.accounts:
		winter_population += account.living
	if not atlas.visible or not atlas.atlas or not detail.map_button.visible or atlas.province != winter \
			or winter_population <= 0 or atlas.province.population != winter_population:
		fail("Opening winter through the continent shows the populated atlas")
		return
	var before: Vector2 = view.simulation.hero_point
	await process_frame
	var point: Vector2 = atlas.province.land.sites[1].point
	click.position = atlas.project(point)
	atlas._gui_input(click)
	await process_frame
	if atlas.atlas or detail.center != point or view.simulation.hero_point != before or detail.hero.visible:
		fail("Inspecting Silver Peak moves only the camera")
		return
	var seen := {}
	for node in atlas.province.ecology.nodes:
		if seen.has(node.kind):
			continue
		seen[node.kind]=true
		atlas.focused.emit(node.point)
		await process_frame
	atlas.focused.emit(point)
	detail.toggle_survey_map()
	if not atlas.atlas:
		fail("Reopen the winter atlas from the terrain")
		return
	detail.toggle_survey_map()
	var initial_scale: float = detail.ground.scale.x
	camera_failure = check_fixed_scale(detail)
	if not camera_failure.is_empty():
		fail(camera_failure)
		return
	var start := Vector2(detail.center)
	var first_chunks: Array = detail.chunks.keys()
	detail.pan(Vector2i(128, 0))
	if Vector2(detail.center) != start + Vector2(128, 0) or detail.chunks.keys() == first_chunks:
		fail("Panning across chunk boundaries must load the destination chunks.")
		return
	var center_before_reload := Vector2(detail.center)
	if not write_fixture(path, "{}"):
		fail("Could not write the invalid map fixture.")
		return
	await create_timer(1.2).timeout
	if view.seed_text != "41723" or view.status.is_empty():
		fail("The view must retain its last map when the replacement is invalid.")
		return
	if not write_fixture(path, JSON.stringify(Generator.generate(18))):
		fail("Could not create the replacement map.")
		return
	await create_timer(1.2).timeout
	if view.seed_text != "18" or not view.status.is_empty() or view.selected != -1 or detail.terrain.key != 18:
		fail("The view must load the replacement and reset selection without restarting.")
		return
	if detail.ground.scale.x != initial_scale or detail.center != center_before_reload:
		fail("An updated map must preserve the open view's fixed scale and camera position.")
		return
	detail.back.pressed.emit()
	if view.terrain_view != null or not view.coast_button.visible:
		fail("Returning to the continent must restore its controls.")
		return
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".ui.cfg")
	print("PASS: region 17 with %d buildings and %d trees, store UI, backpack, cursor-aimed abilities, dialogue, camera and live reload" % [buildings, trees])
	quit()

func check_floating_windows(view: Control, layout_path: String) -> String:
	var detail = view.terrain_view
	var dock = detail.dock
	var panel = detail.character_panel
	var previous_size := root.size
	root.size = Vector2i(1040, 790)
	await process_frame
	await process_frame
	var bounds: Rect2 = detail.area.get_rect()
	if not bounds.encloses(dock.get_rect()) or dock.get_rect().end.distance_to(bounds.end) > 24.0:
		return "The launcher must sit inside the bottom-right of the gameplay area."
	var status = detail.hero_status
	var hero = detail.simulation.hero
	var hp_before: float = hero.hp
	var qi_before: float = hero.qi
	hero.hp *= 0.6
	hero.qi *= 0.7
	detail.refresh_character()
	if not status.visible or status.portrait.texture == null or status.health_bar.value != hero.hp or status.qi_bar.value != hero.qi:
		return "The portrait and both resource meters must update without opening the character sheet."
	hero.injury.suffer(Cultivation.Injury.Severity.LIGHT)
	detail.refresh_character()
	if not status.wound.visible or not status.wound.text.contains("Лёгкая травма") or not status.wound.text.contains("12 ч"):
		return "The portrait must show a light injury and time remaining."
	hero.injury.heal()
	hero.hp = hp_before
	hero.qi = qi_before
	detail.refresh_character()
	if status.wound.visible:
		return "The injury notice must disappear on recovery."
	var drag_from: Vector2 = status.header.get_global_rect().get_center()
	var drag_by := Vector2(57.0, 40.0)
	var status_before: Vector2 = status.position
	send_mouse_button(drag_from, true)
	var status_motion := InputEventMouseMotion.new()
	status_motion.position = drag_from + drag_by
	status_motion.global_position = status_motion.position
	status_motion.relative = drag_by
	status_motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(status_motion, true)
	send_mouse_button(drag_from + drag_by, false)
	var restored_status_layout = view.window_layout.get_script().new(layout_path)
	if status.position.distance_to(status_before + drag_by) > 1.0 or restored_status_layout.position_for(&"hero_status", Vector2.ZERO) != status.position:
		return "Dragging the status panel must move it and save its position."
	detail.simulation.record_world_event("Проверка журнала")
	dock.world_log.pressed.emit()
	if not panel.world_log.visible or not dock.world_log.button_pressed or not panel.event_text.text.contains("Проверка журнала"):
		return "The journal button must open a window with recent simulation events."
	send_key(KEY_J, true)
	send_key(KEY_J, false)
	if panel.world_log.visible:
		return "The J shortcut must close the open world journal."
	dock.attributes.pressed.emit()
	var journal = panel.get_node_or_null("wanderer_scroll")
	if journal == null or not journal.visible:
		return "The attributes launcher must open the Wanderer's Scroll."
	var scroll = panel.scroll
	if scroll.page_buttons.size() != 6 or scroll.current_page != 0:
		return "The scroll must open at Attributes and expose all six pages."
	dock.backpack.pressed.emit()
	await process_frame
	await process_frame
	if not journal.visible or scroll.current_page != 1 or dock.attributes.button_pressed or not dock.backpack.button_pressed:
		return "The backpack launcher must switch the same scroll to its backpack page."
	scroll.page_buttons[3].pressed.emit()
	if scroll.current_page != 3 or dock.backpack.button_pressed:
		return "The scroll must change tabs and synchronize the dock."
	var from: Vector2 = journal.header.get_global_rect().position + Vector2(30, 12)
	var movement := Vector2(-60, -80)
	var before: Vector2 = journal.position
	send_mouse_button(from, true)
	var started_drag: bool = journal.dragging
	var motion := InputEventMouseMotion.new()
	motion.position = from + movement
	motion.global_position = motion.position
	motion.relative = movement
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	send_mouse_button(from + movement, false)
	if before.distance_to(journal.position) < 15.0:
		return "Dragging the scroll title must move the scroll (drag started %s, from %s to %s, workspace %s, window %s)." % [started_drag, before, journal.position, journal.workspace, journal.size]
	var saved: Vector2 = journal.position
	var restored = view.window_layout.get_script().new(layout_path)
	if restored.position_for(&"wanderer_scroll", Vector2.ZERO) != saved:
		return "A new layout store must recover the position saved when dragging the scroll."
	dock.backpack.pressed.emit()
	dock.backpack.pressed.emit()
	if journal.visible:
		return "Pressing the open page's shortcut again must hide the scroll."
	dock.backpack.pressed.emit()
	detail.rebuild()
	if journal.position != saved or not journal.visible:
		return "Closing and reopening the scroll must preserve its position."
	root.size = Vector2i(640, 580)
	await process_frame
	await process_frame
	if not journal.workspace.encloses(journal.get_rect()) or not scroll.paper_scroll.get_global_rect().has_area():
		return "The scroll and its content viewport must fit the minimum game window. %s %s" % [journal.workspace, journal.get_rect()]
	panel.close_all()
	root.size = previous_size
	await process_frame
	return ""

func check_first_manual(view: Control) -> String:
	var sim = view.simulation
	var hero = sim.hero
	var detail = view.terrain_view
	var panel = detail.character_panel
	var scroll = panel.scroll
	if sim.get("silver") != 150:
		return "A new hero must start with 150 silver."
	if hero.active_manual != -1 or hero.manual_levels != Cultivation.empty_scrolls() or sim.scrolls[0] != 1:
		return "A new hero must know no technique and have exactly one Qi Tempering manual in the backpack."
	if detail.ability_bar.slotted_ability(0) >= 0:
		return "The untrained hero must start with no usable cultivation ability."
	tap_key(KEY_M)
	hero.practice(1.0, 1.0)
	if sim.hero_meditating or hero.manual_levels != Cultivation.empty_scrolls():
		return "Meditation must not advance any technique before the hero learns a manual."
	tap_key(KEY_C)
	if not scroll.meditation.disabled or scroll.practice_bar.visible:
		return "Attributes must show that cultivation awaits the first manual."
	if scroll.stat_values[4].text != "0":
		return "Current knowledge speed must display zero outside cultivation."
	tap_key(KEY_K)
	if scroll.ability_cast.visible or scroll.ability_source.visible:
		return "The empty Abilities page must hide actions for unlearned techniques."
	tap_key(KEY_B)
	await process_frame
	await process_frame
	if not scroll.bag_silver.is_visible_in_tree() or scroll.bag_silver.text != "Серебро · 150":
		return "The backpack must display the hero's silver balance."
	var book = scroll.bag_slots[0]
	if book.disabled or not book.tooltip_text.contains("Закалка ци"):
		return "The starter manual must be visible in the first backpack slot."
	click_control(book)
	if hero.active_manual != -1 or sim.scrolls[0] != 1:
		return "A single click must only select the starter manual."
	var point: Vector2 = book.get_global_rect().get_center()
	send_mouse_button(point, true, true)
	send_mouse_button(point, false)
	if sim.scrolls[0] != 0 or hero.active_manual != 0 or hero.manual_levels[0] != 1 or not hero.knows_ability(0):
		return "Double-clicking the book must consume it, activate Qi Tempering and unlock Qi Wave."
	if scroll.current_page != scroll.Page.TECHNIQUES or not scroll.technique_title.text.contains("Закалка ци"):
		return "Learning the first manual must open its Techniques entry."
	if not scroll.technique_detail.text.contains("+0,5% к скорости передвижения"):
		return "The first manual level must display the passive movement bonus."
	if not scroll.technique_detail.text.contains("Очистка 50%"):
		return "The first manual must state its purification efficiency."
	scroll.page_buttons[scroll.Page.EQUIPMENT].pressed.emit()
	if scroll.gear_add.disabled or not scroll.forge.visible or scroll.gear_selected != 0:
		return "Equipment must offer the first flying sword after learning."
	scroll.gear_add.pressed.emit()
	await process_frame
	if hero.gear.swords != 1 or not scroll.gear_remove.visible or not scroll.equipment_status.text.contains("10 / 10"):
		return "Equipping must refresh consciousness and controls."
	scroll.gear_remove.pressed.emit()
	scroll.gear_buttons[Cultivation.Equipment.JADE].pressed.emit()
	if hero.gear.swords != 0 or scroll.forge.visible or scroll.gear_add.disabled:
		return "Removing the sword and selecting a relic must hide forging."
	scroll.gear_buttons[0].pressed.emit()
	sim.beast_materials = BeastLoot.drops("wolf",1)
	sim.beast_materials[BeastLoot.Item.FOX_HIDE] += 1
	sim.ore[0] = 2
	scroll.refresh()
	if not scroll.forge.disabled or not scroll.gear_detail.text.contains("Успех · 0%"):
		return "Learning a forging technique is required."
	hero.learn_manual(Cultivation.FORGING)
	scroll.refresh()
	if not scroll.gear_detail.text.contains("Успех · 63%"):
		return "Beginner crafting odds must match the roll."
	hero.forging.skill = 100
	for id in [Cultivation.Equipment.FEATHER,Cultivation.Equipment.CRANE]:
		scroll.gear_buttons[id].pressed.emit()
		if not scroll.forge.visible or scroll.forge.disabled or not scroll.gear_buttons[id].visible:
			return "Both local recipes must be available on the equipment page."
		scroll.forge.pressed.emit()
		scroll.gear_add.pressed.emit()
		await process_frame
		if hero.gear.worn[id] != 1:
			return "Creating and equipping a Crane item failed."
	if not scroll.equipment_status.text.contains("10 / 21"):
		return "The feather must expand consciousness for active artifacts."
	scroll.gear_remove.pressed.emit()
	scroll.gear_buttons[Cultivation.Equipment.FEATHER].pressed.emit()
	scroll.gear_remove.pressed.emit()
	hero.manual_levels[Cultivation.FORGING] = 0
	hero.forging.skill = 1
	tap_key(KEY_B)
	sim.silver = 73
	detail.refresh_character()
	if not book.disabled or not scroll.bag_silver.is_visible_in_tree() or scroll.bag_silver.text != "Серебро · 73":
		return "A changed silver balance must refresh even with no occupied backpack slots."
	sim.silver = 150
	panel.close_all()
	return ""

func send_mouse_button(point: Vector2, down: bool, double_click := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = down
	event.double_click = double_click
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)

func check_ability_gameplay(view: Control) -> String:
	var detail = view.terrain_view
	var panel = detail.character_panel
	var sim = view.simulation
	var original_hero = sim.hero
	if sim.get("abilities") == null:
		return "Skills need a world simulation for casts and training."
	var original_combat = sim.abilities
	var original_point: Vector2 = detail.hero_position
	var original_center: Vector2 = detail.center
	sim.hero = original_hero.get_script().new()
	sim.abilities = original_combat.get_script().new()
	var hero = sim.hero
	detail.hero_position = Vector2(24672, 85661)
	detail.center = detail.hero_position
	sim.hero_point = detail.hero_position
	detail.rebuild()
	if not detail.has_solid_ground(sim.abilities.TARGET_POINT):
		return "The starting training target must stand on walkable ground."
	var basic_qi: float = hero.qi
	var basic_aim: Vector2 = sim.abilities.TARGET_POINT + sim.abilities.TARGET_OFFSET
	var basic_screen: Vector2 = detail.area.get_global_rect().get_center() + (basic_aim - Vector2(detail.center)) * detail.display_tile()
	send_mouse_button(basic_screen, true)
	send_mouse_button(basic_screen, false)
	send_mouse_button(basic_screen, true)
	send_mouse_button(basic_screen, false)
	sim.advance(0.35)
	var expected_basic: float = maxf(1.0, hero.attack() - sim.abilities.TARGET_ABSORPTION)
	if not is_equal_approx(sim.abilities.TARGET_HP - sim.abilities.target_hp, expected_basic) or hero.qi != basic_qi:
		return "A world left-click must shoot a basic projectile for the hero's attack without spending qi."
	if hero.ability_progress(0) != 0.0 or hero.manual_progress[0] != 0.0 or hero.rank != 1:
		return "Basic attacks must not award mastery, manual progress or personal cultivation."
	sim.abilities = original_combat.get_script().new()
	var bar = detail.get_node_or_null("AbilityBar")
	if bar == null or not bar.visible or bar.slots.size() != 6:
		return "The hero view must show a six-slot ability bar."
	if bar.get_global_rect().intersects(detail.dock.get_global_rect()):
		return "The ability slots and game launchers must not overlap."
	tap_key(KEY_K)
	await process_frame
	await process_frame
	var scroll = panel.scroll
	if scroll.current_page != 3 or not panel.journal.visible or scroll.ability_cast.disabled:
		return "K must open the Abilities page with a usable starter attack at the target."
	drag_control(scroll.ability_buttons[1], bar.slots[2])
	if sim.abilities.slotted[2] != -1:
		return "A locked ability cannot be dragged onto the bar."
	drag_control(scroll.ability_buttons[0], bar.slots[1])
	if sim.abilities.slotted[0] != -1 or sim.abilities.slotted[1] != 0 or sim.abilities.casting >= 0:
		return "Dragging an unlocked ability from the scroll must place its icon without casting or duplicating it."
	var attack_tooltip: String = bar.slots[1].tooltip_text
	if not attack_tooltip.begins_with(scroll.ability_buttons[0].tooltip_text) or not attack_tooltip.contains("Ци 22.0") or not attack_tooltip.contains("Дальность 8.0 м"):
		return "The scroll and the slotted attack must show the same ability statistics on hover."
	var point: Vector2 = sim.hero_point
	sim.hero_point += Vector2(30, 0)
	bar.refresh()
	if bar.slots[1].tooltip_text.contains("Подойди к учебной мишени"):
		return "Qi Wave must be available even without a nearby target."
	sim.hero_point = point
	var target_hp: float = sim.abilities.target_hp
	var initial_qi: float = hero.qi
	var miss_point: Vector2 = detail.area.get_global_rect().get_center() + Vector2(-110, 0)
	click_control(bar.slots[1])
	if detail.aiming_ability != 0 or sim.abilities.casting >= 0 or panel.journal.visible:
		return "Clicking Qi Wave on the bar must arm a ground click without firing toward the UI."
	send_mouse_button(miss_point, true)
	send_mouse_button(miss_point, false)
	if detail.aiming_ability >= 0 or sim.abilities.casting != 0:
		return "Clicking empty ground must start Qi Wave."
	sim.advance(0.75)
	if sim.abilities.projectiles.size() != 1 or sim.abilities.projectiles[0].direction.x >= 0.0:
		return "Qi Wave must travel toward the clicked ground."
	sim.advance(0.6)
	if not is_equal_approx(hero.qi, initial_qi - hero.ability_cost(0)) or sim.abilities.target_hp != target_hp or not sim.abilities.projectiles.is_empty():
		return "A miss must spend qi, expire at its maximum range and leave the target unharmed."
	var qi: float = hero.qi
	click_control(bar.slots[1])
	send_mouse_button(miss_point, true)
	send_mouse_button(miss_point, false)
	if sim.abilities.casting != 0 or panel.journal.visible or hero.qi != qi:
		return "Preparation after choosing a direction must begin without spending qi."
	detail.advance_hero(Vector2.RIGHT, 0.01)
	sim.advance(1.0)
	if hero.qi != qi or sim.abilities.target_hp != target_hp or hero.ability_progress(0) != 0.0:
		return "Movement must cancel preparation before any qi, damage, or mastery is applied."
	tap_key(KEY_1)
	if sim.abilities.casting >= 0:
		return "Pressing an empty slot's number must not cast or open a window."
	var target: Vector2 = sim.abilities.TARGET_POINT + sim.abilities.TARGET_OFFSET
	var target_screen: Vector2 = detail.area.get_global_rect().get_center() + (target - Vector2(detail.center)) * detail.display_tile()
	var motion := InputEventMouseMotion.new()
	motion.position = target_screen
	motion.global_position = target_screen
	root.push_input(motion, true)
	tap_key(KEY_2)
	if sim.abilities.casting != 0:
		return "The 2 key must cast the ability in the second slot toward the cursor."
	sim.advance(0.95)
	if hero.qi >= qi or sim.abilities.target_hp >= target_hp or hero.ability_progress(0) <= 0.0:
		return "Quick casting a starter attack must spend qi, hit the target, and train the ability."
	var unguarded: float = hero.absorption()
	hero.manual_levels[0] = 5
	tap_key(KEY_K)
	await process_frame
	await process_frame
	drag_control(scroll.ability_buttons[1], bar.slots[2])
	drag_control(bar.slots[2], bar.slots[1])
	if sim.abilities.slotted[1] != 1 or sim.abilities.slotted[2] != 0 or sim.abilities.casting >= 0:
		return "Dragging between occupied slots must swap abilities without starting a cast."
	var guard_tooltip: String = bar.slots[1].tooltip_text
	if not guard_tooltip.contains("Мастерство · уровень 1") or not guard_tooltip.contains("+55 к поглощению · 4.0 с"):
		return "Hovering over a slotted defense must show its mastery, mitigation and duration."
	click_control(bar.slots[1])
	sim.advance(0.4)
	if sim.abilities.guard_bonus <= 0 or sim.abilities.effective_absorption(hero) <= unguarded or hero.ability_progress(1) <= 0.0:
		return "Casting a defense must raise effective absorption and train that defense."
	var before_reply: float = hero.qi
	sim.advance(0.7)
	# The dummy calibrates its strike to leave 115 damage after passive absorption.
	var expected_loss := maxf(1.0, 115.0 + unguarded - sim.abilities.effective_absorption(hero))
	if not is_equal_approx(before_reply - hero.qi, expected_loss):
		return "The target's return strike must go through the active guard before draining qi."
	click_control(bar.slots[1], MOUSE_BUTTON_RIGHT)
	if sim.abilities.slotted[1] != -1 or sim.abilities.slotted[2] != 0:
		return "Right-clicking must clear only the clicked slot."
	tap_key(KEY_K)
	scroll.ability_buttons[1].pressed.emit()
	var before: float = hero.ability_progress(1)
	scroll.ability_meditate.pressed.emit()
	sim.advance(10.0)
	if not sim.hero_meditating or hero.ability_progress(1) <= before or hero.manual_progress[0] != 0.0:
		return "Ability meditation from the scroll must train only that skill."
	sim.stop_hero_meditation("")
	sim.hero_point = Vector2(24672, 85661)
	detail.replace_world(view.world_document)
	if sim.hero_point != detail.hero_position:
		return "Live terrain reload must preserve the visible hero's position as the origin of casts."
	var teleport_failure := check_teleports(view)
	if not teleport_failure.is_empty():
		return teleport_failure
	sim.hero = original_hero
	sim.abilities = original_combat
	detail.hero_position = original_point
	detail.center = original_center
	sim.hero_point = original_point
	panel.close_all()
	detail.rebuild()
	return ""

func check_teleports(view: Control) -> String:
	var detail = view.terrain_view
	var sim = view.simulation
	var model = sim.hero.get_script()
	detail.character_panel.close_all()
	var start := Vector2(24680, 85616)
	for id: int in [model.ICE_MOVEMENT, model.WATER_MOVEMENT]:
		var ice: bool = id == model.ICE_MOVEMENT
		var heading := Vector2.LEFT if ice else Vector2.RIGHT
		sim.hero = model.new(13 if ice else 21)
		sim.abilities = sim.abilities.get_script().new()
		detail.hero_position = start
		detail.center = start
		sim.hero_point = start
		detail.rebuild()
		sim.abilities.assign_slot(sim.hero, 3, id)
		detail.ability_bar.refresh()
		var screen_point: Vector2 = detail.area.get_global_rect().get_center() + Vector2(100, 0)
		click_control(detail.ability_bar.slots[3])
		if detail.aiming_ability != id or sim.abilities.casting >= 0:
			return "Clicking a movement ability must wait for an aim point in the world."
		send_mouse_button(screen_point, true)
		send_mouse_button(screen_point, false)
		if sim.abilities.casting != id or sim.abilities.cast_direction != heading:
			return "Ice Rebound must teleport away from the cursor and Reverse Current must teleport toward it."
		var cost: float = sim.hero.ability_cost(id)
		var qi: float = sim.hero.qi
		view._physics_process(sim.hero.ability_prepare_time(id))
		var destination := start + heading * 20.0
		if sim.hero_point != destination or detail.hero_position != destination or detail.center != destination:
			return "Each teleport must move the simulation, hero and following camera twenty meters in its aim direction."
		if sim.hero.qi != qi - cost or sim.abilities.cooldown_remaining(id) != sim.hero.ability_cooldown(id) or sim.hero.ability_progress(id) <= 0.0:
			return "A completed teleport must spend qi, start the cooldown and advance mastery."
	var shore := Vector2(24660, 85661)
	var outer_shoal := shore + Vector2.DOWN * 20.0
	if not detail.has_solid_ground(shore) or detail.has_solid_ground(outer_shoal):
		return "The shoreline fixture must span walkable ground and a point in the outer shoal."
	var short_landing: Vector2 = sim.teleport_landing(shore, Vector2.DOWN, 20.0)
	if not short_landing.is_finite() or not detail.has_solid_ground(short_landing) or short_landing.x != shore.x or short_landing.y <= shore.y or short_landing.y >= outer_shoal.y:
		return "A full-range landing in the sea must fall back to solid ground on the same ray."
	var background = sim.get_script().new()
	background.load_map(view.world_document)
	background.hero = model.new(25)
	background.hero_point = sim.abilities.TARGET_POINT
	background.hero.qi = 0.0
	background.hero.hp = background.hero.max_hp() * 0.26
	background.abilities.response_remaining = 0.1
	background.advance(0.1)
	if not background.abilities.teleport_destination.is_finite() or background.hero_point.y >= sim.abilities.TARGET_POINT.y:
		return "An escape must work without the renderer, including on the training target's exact position."
	background.hero = model.new(21)
	background.abilities = background.abilities.get_script().new()
	background.hero_point = Vector2(24693.5, 85648.5)
	var water_move: int = model.WATER_MOVEMENT
	if not background.begin_ability(water_move, Vector2.LEFT):
		return "The Quiet Water movement cast must start near the inn."
	var cast_time: float = background.hero.ability_prepare_time(water_move)
	background.abilities.response_remaining = cast_time
	background.advance(cast_time)
	if background.has_training_target() or background.abilities.hit_hero:
		return "A teleport into the inn must avoid a training pulse that resolves at the same time."
	return ""

func click_control(control: Control, button := MOUSE_BUTTON_LEFT) -> void:
	var point := control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.global_position = point
		event.pressed = down
		if down:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		root.push_input(event, true)

func drag_control(source: Control, target: Control) -> void:
	var start := source.get_global_rect().get_center()
	var finish := target.get_global_rect().get_center()
	send_mouse_button(start, true)
	var previous := start
	for point in [start + Vector2(16, 0), finish]:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.relative = point - previous
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		previous = point
	send_mouse_button(finish, false)

func check_background_simulation(view: Control) -> String:
	var sim = view.simulation
	var hero = sim.hero
	if hero.rank != 1 or hero.manual_levels[0] != 1:
		return "Learning Qi Tempering must prepare the hero to meditate at Qi Gathering level one."
	var standing: Texture2D = view.terrain_view.hero.texture
	var feet: Vector2 = view.terrain_view.hero.position
	tap_key(KEY_M)
	if not sim.hero_meditating:
		return "M must start continuous meditation."
	var aura = view.terrain_view.hero_meditation_mark
	var back = aura.get("back")
	if not aura.visible or back == null or not back.visible or not back.show_behind_parent:
		return "Meditation must show moving energy in front of and behind the seated hero."
	var white: Variant = aura.get("stream_colors")
	if not white is Array or white.size() != 2 or white[0].s > 0.1 or aura.style == Aura.Style.RISING_SPIRAL:
		return "Ordinary Qi Gathering meditation must show white orbits."
	var stage_colors := [white]
	hero.rank = 11
	view.terrain_view.position_hero()
	var green: Color = aura.stream_colors[0]
	if green.g <= green.r or green.g <= green.b or back.stream_colors != aura.stream_colors:
		return "Foundation Building must show green energy in both layers."
	stage_colors.append(aura.stream_colors)
	hero.rank = 21
	view.terrain_view.position_hero()
	var gold: Color = aura.stream_colors[0]
	if gold.r <= gold.g or gold.g <= gold.b:
		return "Core Formation must show golden energy."
	stage_colors.append(aura.stream_colors)
	hero.rank = 1
	sim.meditate_on_ability(0)
	view.terrain_view.position_hero()
	if aura.style != Aura.Style.RISING_SPIRAL or aura.stream_colors != white:
		return "Ability meditation must use the spiral while keeping the cultivation-stage colors."
	sim.stop_hero_meditation("")
	sim.toggle_hero_meditation()
	view.terrain_view.position_hero()
	var starting_phase: float = aura.phase
	tap_key(KEY_C)
	if view.terrain_view.character_panel.scroll.stat_values[4].text != sim.knowledge_rate_text():
		return "The attributes panel must show the current per-day knowledge speed."
	var qi_label: Label = view.terrain_view.character_panel.scroll.qi_text
	if qi_label.mouse_filter == Control.MOUSE_FILTER_IGNORE or not qi_label.tooltip_text.contains("очищенная ци"):
		return "Hovering over qi must explain local purification."
	tap_key(KEY_C)
	var sprite: Sprite2D = view.terrain_view.hero
	if sprite.texture == standing or sprite.texture.get_height() * sprite.scale.y >= 1.8 or sprite.position != feet:
		return "Meditation must use a shorter seated sprite anchored at the hero's feet."
	var before: float = hero.manual_progress[0]
	view._physics_process(3.0)
	view.terrain_view.position_hero()
	if aura.phase <= starting_phase or aura.phase != back.phase:
		return "Both meditation layers must advance with the simulation time."
	if hero.manual_progress[0] <= before:
		return "Hero meditation must accrue understanding on the world clock."
	send_key(KEY_W, true)
	view.terrain_view._physics_process(0.1)
	send_key(KEY_W, false)
	if sim.hero_meditating:
		return "Movement must stop hero meditation."
	if aura.visible or back.visible:
		return "Both meditation layers must disappear when the hero starts walking."
	if sprite.texture.get_height() * sprite.scale.y < 1.7:
		return "The hero must switch from the seated pose to walking when meditation ends."
	var resident = sim.residents[14]
	var resident_rank: int = resident.cultivation.rank
	var store = view.terrain_view
	for cultivator in sim.residents:
		if cultivator.cultivation == null or cultivator.practice_hours.x == cultivator.practice_hours.y:
			continue
		store.hero_position = cultivator.point
		store.center = cultivator.point
		var previous_state: bool = cultivator.meditating
		var previous_activity: String = cultivator.activity
		cultivator.advance(0.0, fposmod(cultivator.practice_hours.x - 1.0, 24.0), 0.0, 0)
		store.rebuild()
		var npc: Sprite2D = store.resident_sprites[cultivator]
		var idle: Texture2D = npc.texture
		var anchor: Vector2 = npc.position
		cultivator.advance(0.0, fposmod(cultivator.practice_hours.x + 1.0, 24.0), 0.0, 0)
		store.position_residents()
		if not npc.visible or npc.texture == idle or npc.texture.get_height() * npc.scale.y >= 1.8 or npc.position != anchor:
			return "Every resident cultivator must switch to an anchored seated pose during scheduled meditation."
		if not store.meditation_marks[cultivator].visible or not store.meditation_marks[cultivator].back.visible \
			or store.meditation_marks[cultivator].stream_colors != stage_colors[cultivator.cultivation.realm()]:
			return "Resident meditators must use the same stage colors as the hero."
		cultivator.advance(0.0, fposmod(cultivator.practice_hours.y + 1.0, 24.0), 0.0, 0)
		store.position_residents()
		if npc.texture != idle:
			return "Finishing meditation must restore the resident's standing sprite."
		cultivator.meditating = previous_state
		cultivator.activity = previous_activity
	var new_guard = sim.residents.filter(func(person): return person.paid_guard and person.cultivation == null).front()
	store.hero_position = new_guard.point
	store.center = new_guard.point
	store.rebuild()
	new_guard.begin_cultivation(0)
	new_guard.meditating = true
	store.position_residents()
	var new_aura = store.meditation_marks.get(new_guard)
	var aura_started: bool = new_aura != null and new_aura.visible and new_aura.back.visible
	new_guard.meditating = false
	new_guard.cultivation = null
	store.position_residents()
	if not aura_started:
		return "A guard who starts cultivating must show an aura immediately, before the next resident refresh."
	if new_aura.visible or new_aura.back.visible:
		return "A resident aura must disappear as soon as the resident stops meditating."
	var keeper = sim.residents.filter(func(person): return person.person_name == "Цинь Цзе").front()
	store.hero_position = keeper.point
	store.center = keeper.point
	store.rebuild()
	var white_paving := Vector2i(24695, 85595) - Vector2i(store.painted_tiles.position)
	if store.ground.get_cell_source_id(white_paving) != TileArt.COBBLESTONE_SOURCE:
		return "White Crane's courtyard must be covered by the new stone tile atlas."
	if store.ground.get_cell_atlas_coords(white_paving).y < TileArt.TEXTURE_PERIOD:
		return "The walkway to the White Crane trader must use the lighter stone."
	sim.beast_materials[BeastLoot.Item.WOLF_HIDE] = 1
	sim.beast_materials[BeastLoot.Item.FOX_HIDE] = 1
	var wallet: int = sim.silver
	tap_key(KEY_E)
	tap_key(KEY_1 + store.conversation.choices.size())
	var panel = store.character_panel
	if not panel.trading_post.visible or panel.trade_buttons.size() != Market.HUNT_PRICES.size():
		return "The trading post keeper must open the list of hunting materials from conversation."
	for item in [BeastLoot.Item.MOON_FANG,BeastLoot.Item.STONE_PLATE,BeastLoot.Item.FLAME_TAIL,BeastLoot.Item.ESSENCE]:
		if not panel.trade_buttons.has(item) or not panel.trade_buttons[item].text.contains(BeastLoot.NAMES[item]):
			return "Missing lord trophy at trading post."
	var hide_button: Button = panel.trade_buttons[BeastLoot.Item.WOLF_HIDE]
	if hide_button.disabled or not hide_button.text.contains("40"):
		return "A wolf hide must show the unit sale price and be sellable."
	hide_button.pressed.emit()
	if not hide_button.disabled or sim.silver != wallet + 40 or sim.beast_materials[BeastLoot.Item.WOLF_HIDE] != 0:
		return "A sale through the trading post must refresh both the wallet and the available count."
	var fox_hide_button: Button = panel.trade_buttons[BeastLoot.Item.FOX_HIDE]
	if fox_hide_button.disabled or not fox_hide_button.text.contains("Шкура лисицы"):
		return "A fox hide must have its own available offer at the trading post."
	fox_hide_button.pressed.emit()
	if not fox_hide_button.disabled or sim.silver != wallet + 90:
		return "The trading post must pay for a fox hide and refresh its inventory."
	sim.ore[0] = 1
	var bid: int = sim.society.mines.bid(0,0)
	panel.open_ore_market()
	if not panel.scroll.ore_panel.visible or panel.scroll.sell_ore.disabled:
		return "The trading post should show the iron offer."
	panel.scroll.sell_ore.pressed.emit()
	if sim.ore[0] != 0 or sim.silver != wallet+90+bid or not panel.scroll.sell_ore.disabled:
		return "Trading ore should update the wallet, stock and buttons."
	tap_key(KEY_ESCAPE)
	var blacksmith = sim.society.office_holder(0,&"smith")
	store.hero_position = blacksmith.point
	sim.hero_point = blacksmith.point
	store.center = blacksmith.point
	store.rebuild()
	tap_key(KEY_E)
	if not store.conversation.visible or store.conversation.resident != blacksmith:
		return "The smith must have a separate, reachable counter."
	tap_key(KEY_1)
	if not panel.journal.visible or not panel.scroll.smith_name.text.contains(blacksmith.person_name):
		return "Talking to the smith must open that artisan's shop."
	var before_smith: int = sim.silver
	sim.silver = 360
	panel.refresh()
	if panel.scroll.smith_buy.disabled or not panel.scroll.smith_order.disabled:
		return "A ready-made sword needs silver only. Custom work needs materials."
	panel.scroll.smith_buy.pressed.emit()
	if not panel.scroll.smith_buy.disabled or sim.silver != 180 or not panel.scroll.ore_info.text.contains("Железная руда ×1"):
		return "A purchase must empty the shelf and show the outstanding order."
	sim.silver = before_smith
	tap_key(KEY_ESCAPE)
	store.hero_position = sim.Mines.POINTS[0]
	sim.hero_point = store.hero_position
	store.center = store.hero_position
	store.rebuild()
	tap_key(KEY_E)
	if sim.mining_site != 0:
		return "Use the mine entrance with E."
	tap_key(KEY_E)
	if sim.mining_site != -1:
		return "Second E should cancel extraction."
	store.hero_position = sim.society.office_holder(1, &"alchemist").point
	sim.hero_point = store.hero_position
	store.center = store.hero_position
	store.rebuild()
	tap_key(KEY_E)
	tap_key(KEY_2)
	if not panel.supplies.visible:
		return "The alchemist must offer manuals and pills through conversation."
	var black_paving := Vector2i(sim.town.BLACK_PORTAL) + Vector2i(19,-6) - Vector2i(store.painted_tiles.position)
	if store.ground.get_cell_source_id(black_paving) != TileArt.COBBLESTONE_SOURCE:
		return "Black Crane's courtyard must be covered by the new stone tile atlas."
	var black_yard := black_paving + Vector2i(4,0)
	if store.ground.get_cell_atlas_coords(black_paving).y < TileArt.TEXTURE_PERIOD or store.ground.get_cell_atlas_coords(black_yard).y >= TileArt.TEXTURE_PERIOD:
		return "The Black Crane shop path must be distinct from the neighboring courtyard."
	if not panel.core_pill_button.visible or not panel.core_pill_button.disabled:
		return "The Black Crane shop must show the recipe and disable it until the ingredients are present."
	sim.beast_materials[BeastLoot.Item.CORE] = 1
	sim.herbs[Market.CORE_LOTUS] = 1
	panel.refresh()
	if panel.core_pill_button.disabled:
		return "Having a beast core and a rare lotus must unlock the commission button."
	var artisan = sim.market.artisans[1]
	var preview := Cultivation.Alchemy.new()
	if not preview.restore(artisan.alchemy.save_state()):
		return "Cannot preview the commission."
	var odds := preview.chance(6,artisan.alchemy_level())
	if not panel.core_recipe.text.contains("успех %d%%" % odds):
		return "The commission must display the actual artisan's chance."
	var success := preview.shop_batch(6,artisan.alchemy_level(),1)
	panel.core_pill_button.pressed.emit()
	if hero.pills[Market.CORE_PILL_INDEX] != int(success) or not panel.core_pill_button.disabled or sim.herbs[Market.CORE_LOTUS] != 0 or sim.beast_materials[BeastLoot.Item.CORE] != 0:
		return "The alchemist must roll the commission and consume both inputs."
	hero.pills[Market.CORE_PILL_INDEX] = 0
	if not panel.offer_labels[Market.INSIGHT_OFFER].text.contains("+30"):
		return "The shop must show the current knowledge per pill."
	var ice_manual: Button = panel.offer_buttons[&"manual_1"]
	if not ice_manual.text.contains("2000"):
		return "The Black Crane shop must display the price of Ice Foundation."
	sim.silver = 2200
	panel.refresh()
	ice_manual.pressed.emit()
	tap_key(KEY_B)
	var scroll = panel.scroll
	if scroll.current_page != 1 or not panel.supplies.visible or sim.scrolls[1] != 1 or sim.silver != 200:
		return "Buying a manual must deduct silver and put the manual in the backpack."
	for slot in scroll.occupied_slots.size():
		var item: Dictionary = scroll.bag_items[scroll.occupied_slots[slot]]
		if item.kind=="manual" and item.index==1:
			scroll.bag_slots[slot].pressed.emit()
			break
	scroll.bag_action.pressed.emit()
	if sim.scrolls[1] != 0 or hero.manual_levels[1] != 1:
		return "The backpack must consume the scroll and teach the manual."
	if scroll.current_page != 2 or not scroll.technique_title.text.contains("Ледяное основание"):
		return "Learning a manual must open its entry on the Techniques page."
	scroll.activate_technique.pressed.emit()
	if hero.active_manual != 1:
		return "Making a technique active must switch the manual used for meditation."
	scroll.page_buttons[3].pressed.emit()
	scroll.ability_buttons[3].pressed.emit()
	if not scroll.ability_detail.text.contains("5") or not scroll.ability_title.text.contains("Ледяная завеса"):
		return "A locked ability must show its name and the manual level that opens it."
	hero.practice(10.0, 1.0)
	scroll.refresh()
	if hero.manual_levels[1] < 5 or not scroll.ability_detail.text.contains("Мастерство · уровень 1"):
		return "Actual meditation must update which abilities are open."
	scroll.ability_source.pressed.emit()
	if scroll.current_page != 2 or not scroll.technique_title.text.contains("Ледяное основание"):
		return "An ability must link to its source technique."
	tap_key(KEY_C)
	if scroll.current_page != 0 or not scroll.rank_title.text.contains(hero.title()):
		return "The character screen must show current simulation stats."
	sim.medicines[Market.INSIGHT] = 2
	tap_key(KEY_B)
	for slot in scroll.occupied_slots.size():
		var entry: Dictionary = scroll.bag_items[scroll.occupied_slots[slot]]
		if entry.kind == "medicine" and entry.index == Market.INSIGHT:
			scroll.bag_slots[slot].pressed.emit()
			break
	if scroll.bag_action.disabled or not scroll.bag_action.text.contains("+30"):
		return "The first insight pill must grant 30 knowledge."
	scroll.bag_action.pressed.emit()
	if sim.medicines[Market.INSIGHT] != 1 or not scroll.bag_action.text.contains("+27"):
		return "The next dose must show the daily penalty in the backpack."
	tap_key(KEY_C)
	hero.injury.suffer(Cultivation.Injury.Severity.HEAVY)
	hero.hp = hero.max_hp()
	scroll.refresh()
	if not scroll.practice_text.text.contains("Тяжёлая травма"):
		return "The character sheet should explain the practice restriction."
	sim.medicines[0] += 1
	tap_key(KEY_B)
	for slot in scroll.occupied_slots.size():
		var entry: Dictionary = scroll.bag_items[scroll.occupied_slots[slot]]
		if entry.kind == "medicine" and entry.index == 0:
			scroll.bag_slots[slot].pressed.emit()
			break
	if scroll.bag_action.disabled:
		return "Treatment should be selectable at full HP."
	scroll.bag_action.pressed.emit()
	if hero.injured:
		return "The selected healing pill must cure the injury."
	tap_key(KEY_C)
	hero.rank = 10
	hero.manual_levels[0] = 10
	hero.select_manual(0)
	hero.breakthrough = 100.0
	hero.pills[0] = 2
	hero.pills[1] = 1
	tap_key(KEY_B)
	if not scroll.slot_counts[0].visible or scroll.slot_counts[0].text != "×2":
		return "An inventory stack must show its count directly on the slot."
	scroll.bag_slots[1].pressed.emit()
	if not scroll.bag_action.disabled:
		return "The backpack must disable a pill for the wrong cultivation stage."
	scroll.bag_slots[0].pressed.emit()
	if not scroll.bag_action.disabled or not scroll.bag_detail.text.contains("Заложение Основ"):
		return "The current pill must explain the manual requirement."
	hero.manual_levels[1] = 10
	hero.select_manual(1)
	scroll.refresh()
	if scroll.bag_action.disabled:
		return "The backpack must enable the correct pill when the hero is ready."
	scroll.bag_action.pressed.emit()
	if not hero.breaking_through() or hero.pills[0] != 2 or not scroll.bag_action.disabled:
		return "The backpack must start gathering qi and prevent a second attempt."
	view._physics_process(hero.BREAKTHROUGH_GATHER_TIME + 0.01)
	if hero.pills[0] != 1 or hero.pills[1] != 1:
		return "The backpack action must consume only the chosen breakthrough pill."
	tap_key(KEY_ESCAPE)
	if panel.journal.visible or not panel.supplies.visible:
		return "Escape must close only the topmost window."
	var walker = sim.residents[21]
	var before_position: Vector2 = walker.point
	var before_knowledge: float = resident.cultivation.manual_progress[0]
	var walked := false
	view.close_terrain()
	for tick in int(sim.SECONDS_PER_DAY / 0.5):
		view._physics_process(0.5)
		walked = walked or walker.point.distance_to(before_position) >= 0.1
	var gained_knowledge: bool = resident.cultivation.rank > resident_rank or resident.cultivation.manual_progress[0] > before_knowledge
	if not gained_knowledge or not walked:
		return "Residents must move and gain cultivation without an open terrain view."
	var progress: int = resident.cultivation.rank
	if sim.residents[17].cultivation != null or not sim.hero_greeted:
		return "World time must preserve mortal guards and the completed gate greeting."
	view.open_starting_shore()
	if view.terrain_view.residents[14] != resident or resident.cultivation.rank != progress:
		return "Reopening an area must render the existing residents and their current cultivation."
	view.close_terrain()
	return ""

func check_building_doors(view: Control) -> String:
	var cutaway := view.area.get_node_or_null("BuildingCutaway") as Sprite2D
	if cutaway == null:
		return "The building interior must be drawn on the existing terrain view."
	var interiors := {}
	var pagoda_textures := {}
	for index in view.town.buildings.size():
		var building: Dictionary = view.town.buildings[index]
		var interior = view.building_interiors[index]
		if building.interior < 0:
			var sprite := view.building_sprites[index] as Sprite2D
			if sprite == null or sprite.texture == null:
				return "Each pagoda must use its generated exterior sprite."
			pagoda_textures[sprite.texture] = true
			if view.has_solid_ground(building.foot - Vector2(0, 1.0)):
				return "Pagodas must block movement through their base."
			continue
		var porch: float = interior.doorway.end.y - building.foot.y
		var approach := maxf(1.3, porch + 0.25)
		var steps := ceili((approach + 1.0) / 0.23)
		var outside: Vector2 = building.foot + Vector2(0, approach)
		var old_camera := outside + Vector2(1, 0)
		var scale: float = view.display_tile()
		view.hero_position = outside
		view.center = old_camera
		view.rebuild()
		if cutaway.visible:
			return "The building facade must remain visible from the street."
		send_key(KEY_W, true)
		for step in steps:
			view._physics_process(0.1)
		send_key(KEY_W, false)
		var displacement: Vector2 = view.hero_position - outside
		if displacement.distance_to(Vector2(0, -0.23 * steps)) > 0.12:
			return "Walking north must cross the actual doorway without a jump or barrier in " + building.name
		if not cutaway.visible or not view.ground.visible or not view.features.visible or view.building_sprites[index].visible:
			return "The cutaway must replace only the building exterior on the terrain."
		if view.display_tile() != scale or (view.center - old_camera).distance_to(displacement) > 0.02:
			return "The exterior camera and zoom must keep tracking the hero through the doorway."
		interiors[cutaway.texture] = true
		for obstacle in view.building_interiors[index].obstacles:
			if view.has_solid_ground(obstacle.get_center()):
				return "Indoor furniture must block walking."
		send_key(KEY_S, true)
		for step in steps:
			view._physics_process(0.1)
		send_key(KEY_S, false)
		if cutaway.visible or not view.building_sprites[index].visible or view.hero_position.distance_to(outside) > 0.02:
			return "Walking back out through the door must reveal the same exterior."
	if pagoda_textures.size() != 2:
		return "The city must display a different sprite for each pagoda."
	return "" if interiors.size() == 5 else "The port needs five distinct room types."

func check_city(view: Control) -> String:
	var city = view.town
	var gate: Vector2 = city.GATE
	var outside := gate + Vector2(0, 2)
	view.hero_position = outside
	view.center = outside
	for step in 22:
		view.advance_hero(Vector2.UP, 0.1)
	if not city.CITY.has_point(view.hero_position):
		return "The player must be able to walk into the city through its gate."
	view.hero_position = gate + Vector2(5, 2)
	for step in 22:
		view.advance_hero(Vector2.UP, 0.1)
	if city.CITY.has_point(view.hero_position):
		return "The wall beside the gate must stop the player."
	var names := {}
	var tavern_count := 0
	var guards := 0
	var beginners := 0
	var lords := 0
	var walker = null
	var roaming := {}
	var walk_art := {}
	for resident in view.residents:
		if resident.person_name.is_empty() or resident.personality.is_empty() or names.has(resident.person_name):
			return "Every resident needs an individual name and personality."
		names[resident.person_name] = true
		if resident.home_city != 0:
			continue
		if not city.CITY.has_point(resident.point) or not view.has_solid_ground(resident.point):
			return "Established White Crane residents must start on walkable ground within the city: " + resident.person_name
		if resident.room == city.TAVERN:
			tavern_count += 1
		if resident.role == "Стражник" and not resident.managed:
			guards += 1
			if resident.stage != "Не культивирует" or resident.point.distance_to(gate) > 5.0:
				return "The guards must be mortals posted at the gate."
		if resident.cultivation != null and resident.cultivation.rank == 1 and resident.room == city.LORD_HOUSE:
			beginners += 1
		if resident.cultivation != null and resident.cultivation.rank == 21 and resident.role == "Лорд города":
			if resident.cultivation.active_manual != 2 or resident.cultivation.MANUALS[2].name != "Тихая вода":
				return "The lord must cultivate the coastal Quiet Water manual."
			lords += 1
		if not resident.route.is_empty():
			walker = resident
			roaming[resident] = []
			walk_art[resident] = {}
	if tavern_count != 11 or guards != 2 or beginners != 2 or lords != 1 or walker == null:
		return "The town must include eleven people in the tavern, two mortal guards, two beginners, the lord and roaming townsfolk."
	view.center = city.CITY.get_center()
	var camera_scale: float = view.tile_pixels
	view.tile_pixels = 8.0
	view.rebuild()
	var before: Vector2 = walker.point
	# Keep scripted routes under test. A merchant may otherwise hire the walker
	# as a caravan escort and take them outside the city mid-assertion.
	var society = view.simulation.society
	var original_factions := {}
	for resident in roaming:
		if resident.task in society.Mines.TASKS:
			society.Mines.release(resident,0)
		if resident.task == &"escort":
			society.release_escort(society.escorts.find_key(resident))
		original_factions[resident] = resident.faction
		resident.faction = StringName(city.CITY_NAMES[0])
	for step in 1200:
		var positions := {}
		for resident in roaming:
			positions[resident] = resident.point
		view.simulation.advance(0.1)
		view.position_residents()
		for resident in roaming:
			if not city.CITY.has_point(resident.point) or not view.has_solid_ground(resident.point):
				return "A roaming resident must stay on walkable streets inside the city: " + resident.person_name
			if not resident.next_stop in roaming[resident]:
				roaming[resident].append(resident.next_stop)
			var traveled: Vector2 = resident.point - positions[resident]
			var sprite: Sprite2D = view.resident_sprites[resident]
			if traveled != Vector2.ZERO and sprite.visible:
				var using_profile := absf(traveled.x) > absf(traveled.y)
				var expected_row := 1 if using_profile else (0 if traveled.y > 0 else 2)
				var clip: int = view.resident_poses[resident].find(sprite.texture)
				if clip <= expected_row * 4 or clip >= (expected_row + 1) * 4:
					return "A moving resident must use a step frame facing the direction of travel."
				if sprite.flip_h != (using_profile and traveled.x < 0):
					return "The profile must face left when a resident walks west."
				walk_art[resident][sprite.texture] = true
		if step == 59 and walker.point.distance_to(before) < 0.5:
			return "Townsfolk must walk while the hero is idle."
	for resident in roaming:
		resident.faction = original_factions[resident]
		if roaming[resident].size() != resident.route.size():
			return "A roaming resident must visit every stop on their route: %s (%s → %s)" % [resident.person_name, resident.point, resident.route[resident.next_stop]]
		if walk_art[resident].size() < 7:
			return "A roaming resident needs distinct walk frames for each direction: " + resident.person_name
	view.tile_pixels = camera_scale
	var street_point := Vector2.INF
	for resident in roaming:
		street_point = dialogue_approach(view, resident)
		if street_point.is_finite():
			walker = resident
			break
	if not street_point.is_finite():
		return "A roaming townsperson must be reachable from the street."
	view.hero_position = street_point
	view.center = street_point
	view.rebuild()
	tap_key(KEY_E)
	if view.get_node_or_null("TownConversation") == null:
		return "Pressing E beside a resident must open a conversation with their own lines."
	if not view.conversation.visible or not view.conversation.speaker.text.contains(walker.person_name):
		return "The player must be able to talk to a nearby roaming townsperson."
	var opening: String = view.conversation.line.text
	tap_key(KEY_1)
	if view.conversation.line.text == opening or not view.conversation.visible:
		return "An ordinary resident must answer the hero's follow-up."
	tap_key(KEY_ESCAPE)
	if view.conversation.visible:
		return "Escape must close the conversation without leaving the map."
	return ""

func dialogue_approach(view: Control, resident) -> Vector2:
	# Traffic near the gate can make a passer-by closer than the guard at 1.8 m.
	for radius in [1.8, 1.25]:
		var approach := dialogue_approach_at(view, resident, radius)
		if approach.is_finite():
			return approach
	return Vector2.INF

func dialogue_approach_at(view: Control, resident, radius: float) -> Vector2:
	for direction in [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		var point: Vector2 = resident.point + direction * radius
		# E also activates arenas and portals. Speak to the resident from outside their range.
		if view.town.arenas.any(func(arena: Rect2): return arena.grow(1.0).has_point(point)):
			continue
		var near_portal := false
		for portal in view.town.portals:
			near_portal = near_portal or point.distance_squared_to(portal) <= 3.2 * 3.2
		if not near_portal and view.has_solid_ground(point) \
			and view.simulation.society.closest_person(point, 2.4, func(_person): return true) == resident:
			return point
	return Vector2.INF

func check_town_dialogue(view: Control) -> String:
	var gate: Vector2 = view.town.GATE
	view.hero_position = gate + Vector2(0, 3.2)
	view.center = view.hero_position
	view.rebuild()
	send_key(KEY_W, true)
	for step in 10:
		view._physics_process(0.1)
	send_key(KEY_W, false)
	if not view.conversation.visible or not view.conversation.speaker.text.contains("Стражник"):
		return "A guard must address the hero on the first approach to the entrance."
	var position_during_question: Vector2 = view.hero_position
	send_key(KEY_W, true)
	view._physics_process(0.1)
	send_key(KEY_W, false)
	if view.hero_position != position_during_question:
		return "The hero must stay put while talking."
	tap_key(KEY_1)
	tap_key(KEY_E)
	send_key(KEY_W, true)
	for step in 22:
		view._physics_process(0.1)
	send_key(KEY_W, false)
	if view.conversation.visible or not view.town.CITY.has_point(view.hero_position):
		return "The hero must be able to enter after the reply without triggering another question."
	var openings := {}
	for resident in view.residents:
		var script: Array = view.conversation.lines_for(resident)
		if script.is_empty() or script[0].is_empty() or openings.has(script[0]) or script[1].is_empty():
			return "Every resident needs an original opening and a dialogue choice: " + resident.person_name
		openings[script[0]] = true
		if resident.role != "Стражник":
			continue
		var approach := dialogue_approach(view, resident)
		if not approach.is_finite():
			return "A guard must be reachable for dialogue: " + resident.person_name
		view.hero_position = approach
		view.center = approach
		view.rebuild()
		# Guards patrol among harvestable plants. E gathers each nearby herb before dialogue.
		for plant in view.simulation.society.plants.filter(func(p): return p.ripe and approach.distance_to(p.point) <= view.simulation.REACH):
			tap_key(KEY_E)
			if view.conversation.visible:
				break
		if not view.conversation.visible:
			tap_key(KEY_E)
		var question: String = view.conversation.line.text.to_lower()
		if not view.conversation.visible or not question.contains("кто") or not question.contains("зачем"):
			return "Each guard must ask who the player is and why they came. %s at %s, hero at %s, dialogue %s." % [resident.person_name, resident.point, view.hero_position, question]
		if view.conversation.answers.get_child_count() != 3:
			return "The hero needs three answers for each guard."
		tap_key(KEY_2)
		var reply: String = view.conversation.line.text
		if reply.to_lower() == question or not view.conversation.visible:
			return "Picking a numbered answer must show the guard's response."
		tap_key(KEY_E)
		if view.conversation.visible:
			return "The player must be able to leave after the reply."
		tap_key(KEY_E)
		view.conversation.answers.get_child(0).pressed.emit()
		if reply == view.conversation.line.text:
			return "A different answer must get a different response."
		tap_key(KEY_ESCAPE)
	return ""

func check_inland_transitions(view: Control) -> String:
	const Terrain = preload("res://terrain_generator.gd")
	const INLAND := Rect2i(24666, 85646, 21, 10)
	var padded := INLAND.grow(1)
	var cells: PackedByteArray = view.terrain.generate_area(padded.position, padded.size)
	var materials := {}
	for cell in cells:
		@warning_ignore("integer_division")
		var material := cell / Terrain.VARIANTS
		materials[material] = true
	if materials.size() != 2 or not materials.has(Terrain.Ground.PLAINS) or not materials.has(Terrain.Ground.TROPICS):
		return "The inland fixture must contain only plains and tropics, including the neighbor cells."
	view.paint_terrain(INLAND)
	if not view.shore_transitions.visible:
		return "Plains and tropics must blend away from the shore."
	return ""

func check_outer_shoal(view: Control) -> String:
	const Terrain = preload("res://terrain_generator.gd")
	const SHOAL := Rect2i(24642, 85680, 20, 10)
	var padded := SHOAL.grow(1)
	var cells: PackedByteArray = view.terrain.generate_area(padded.position, padded.size)
	var materials := {}
	for cell in cells:
		@warning_ignore("integer_division")
		var material := cell / Terrain.VARIANTS
		materials[material] = true
	if materials.size() != 2 or not materials.has(Terrain.Ground.DEEP_WATER) or not materials.has(Terrain.Ground.SHALLOW_WATER):
		return "The outer shoal fixture must contain only deep and shallow water."
	view.paint_terrain(SHOAL)
	if not view.shore_transitions.visible:
		return "The shallow-to-deep transition must work without any sand in view."
	return ""

func check_journal_movement(view: Control) -> String:
	var original_position: Vector2 = view.hero_position
	var original_center: Vector2 = view.center
	var original_world_position: Vector2 = view.simulation.hero_point
	view.hero_position = Vector2(24672, 85661)
	view.center = view.hero_position
	view.simulation.hero_point = view.hero_position
	view.rebuild()
	for check in [[KEY_C, KEY_D, 0], [KEY_K, KEY_RIGHT, 3]]:
		tap_key(check[0])
		var before: Vector2 = view.hero_position
		var camera: Vector2 = view.center
		send_key(check[1], true)
		view._physics_process(0.1)
		send_key(check[1], false)
		if not view.character_panel.is_page_open(check[2]):
			return "The current journal page must stay open while walking."
		var movement: Vector2 = view.hero_position - before
		if movement.distance_to(Vector2(0.23, 0)) > 0.02 or (Vector2(view.center) - camera).distance_to(movement) > 0.02:
			return "WASD and arrow keys must move the hero and camera with the journal open."
	view.character_panel.close_all()
	view.advance_hero(Vector2.ZERO, 0.1)
	view.hero_position = original_position
	view.center = original_center
	view.simulation.hero_point = original_world_position
	view.rebuild()
	return ""

func check_daylight(detail: Control) -> String:
	var sim = detail.simulation
	var previous: float = sim.elapsed
	var tints: Array[Color] = []
	for hour in [0.0, 5.0, 6.0, 7.0, 12.0, 18.0, 19.25, 21.0, 24.0]:
		sim.elapsed = float(hour) * sim.SECONDS_PER_DAY / 24.0
		detail._physics_process(0.0)
		tints.append(detail.area.modulate)
	sim.elapsed = previous
	detail.rebuild()
	if tints[4] != Color.WHITE or tints[0].r >= 0.7 or tints[0].b <= tints[0].r:
		return "Noon must preserve the daytime palette and midnight must add a cool night tint."
	if tints[0] != tints[1] or tints[0] != tints[7] or tints[0] != tints[8]:
		return "Night lighting must persist through midnight and repeat on the next day."
	if tints[3] != tints[4] or tints[5] != tints[4] or tints[2] == tints[0] or tints[2] == tints[4] \
			or tints[6] == tints[0] or tints[6] == tints[4]:
		return "Dawn and dusk must change the light between daytime and nighttime."
	return ""

func check_world_lights(detail: Control) -> String:
	var sim = detail.simulation
	var lanterns := get_nodes_in_group(&"street_lanterns")
	var count_by_city := PackedInt32Array()
	count_by_city.resize(detail.town.portals.size())
	for lantern in lanterns:
		var point: Vector2 = detail.scenery_origin + lantern.position
		var city: int = detail.town.city_at(point)
		if city < 0 or detail.town.wall_at(point, 0.25) or detail.town.blocks(point, 0.25):
			return "Street lanterns must stand in clear locations within city walls."
		count_by_city[city] += 1
		if lantern.light.enabled or lantern.light.texture == null:
			return "Street lanterns must have a light texture and be unlit on the starting morning."
		var light_mask: int = lantern.light.range_item_cull_mask
		if (light_mask & detail.ground.light_mask) == 0 or (light_mask & detail.hero_status.light_mask) != 0:
			return "Street lanterns must illuminate the terrain and leave the HUD readable."
	if Array(count_by_city).min() < 8:
		return "All three Crane cities must have street lanterns."
	var previous: float = sim.elapsed
	sim.elapsed = 22.0 * sim.SECONDS_PER_DAY / 24.0
	detail.rebuild()
	for lantern in lanterns:
		if not lantern.light.enabled or lantern.light.energy <= 0.0:
			return "Street lanterns must light up at night."
	var camp_point: Vector2 = detail.center + Vector2(3, -2)
	sim.society.bands.append({"camp": camp_point, "members": [sim.residents[0]], "name": "Проверка лагеря"})
	detail.rebuild()
	var fires := get_nodes_in_group(&"bandit_campfires")
	if fires.size() != 1 or fires[0].sprite.texture == null or not fires[0].light.enabled:
		return "A bandit camp in view must show a textured campfire that lights the ground."
	var flame := fires[0].sprite.material as ShaderMaterial
	if flame == null:
		return "The campfire must have a material that animates its flame."
	var phase: float = flame.get_shader_parameter("flame_phase")
	sim.elapsed += 0.13
	detail._physics_process(0.0)
	if flame.get_shader_parameter("flame_phase") == phase:
		return "The campfire flame must animate as the world clock advances."
	sim.society.bands.pop_back()
	sim.elapsed = previous
	detail.rebuild()
	if not get_nodes_in_group(&"bandit_campfires").is_empty():
		return "The campfire must disappear when the camp is removed."
	return ""

func check_hero_movement(view: Control) -> String:
	if not InputMap.has_action("walk_east"):
		return "The shore must bind keyboard walking actions."
	var starting_position: Vector2 = view.hero_position
	var starting_camera: Vector2 = view.center
	var starting_art: Texture2D = view.hero.texture
	var before: int = view.ground.get_used_cells().size()
	var shore := view.shore_transitions.material as ShaderMaterial
	var old_samples := shore.get_shader_parameter("shore_samples") as Texture2D
	var old_land_samples := shore.get_shader_parameter("land_samples") as Texture2D
	var old_offset: Vector2 = shore.get_shader_parameter("view_origin")
	send_key(KEY_D, true)
	view._physics_process(0.10)
	var first_step: Texture2D = view.hero.texture
	view._physics_process(0.10)
	var next_step: Texture2D = view.hero.texture
	send_key(KEY_D, false)
	var moved: Vector2 = view.hero_position - starting_position
	if absf(moved.x - 0.46) > 0.02 or absf(moved.y) > 0.01:
		return "Two 0.1-second steps east must cover 0.46 meters."
	if (view.center - starting_camera).distance_to(moved) > 0.02:
		return "The camera must follow the hero by the same world delta."
	if first_step == starting_art or first_step == next_step:
		return "Walking must play successive frames distinct from the idle sprite."
	if view.ground.get_used_cells().size() != before:
		return "Small camera moves should keep the same buffered tiles."
	var new_offset: Vector2 = shore.get_shader_parameter("view_origin")
	if old_samples != shore.get_shader_parameter("shore_samples") or old_land_samples != shore.get_shader_parameter("land_samples"):
		return "Small camera moves should keep the sampled material textures."
	if (new_offset - old_offset).distance_to(moved) > 0.02:
		return "The transitions must track the same world coordinates as the tiles while the camera moves."
	view._physics_process(0.10)
	if view.hero.texture != view.frames[1] or view.hero_position.distance_to(starting_position + moved) > 0.02:
		return "Releasing movement must show the east-facing idle frame and stop moving."
	var before_arrow: Vector2 = view.hero_position
	send_key(KEY_RIGHT, true)
	view._physics_process(0.10)
	send_key(KEY_RIGHT, false)
	if view.hero_position.x <= before_arrow.x:
		return "Arrow keys must move the same hero as WASD."
	var hero = view.simulation.hero
	var original_levels: PackedInt32Array = hero.manual_levels.duplicate()
	hero.manual_levels = PackedInt32Array([10, 20, 30])
	hero.manual_levels.resize(Cultivation.MANUALS.size())
	var before_bonus: Vector2 = view.hero_position
	view.advance_hero(Vector2.RIGHT, 0.10)
	var bonus_distance: float = view.hero_position.x - before_bonus.x
	hero.manual_levels = original_levels
	if absf(bonus_distance - 0.299) > 0.003:
		return "All three mastered manuals must provide a total of 30 percent extra walking speed."
	return check_sea_collision(view)

func send_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap_key(key: Key) -> void:
	send_key(key, true)
	send_key(key, false)

func check_sea_collision(view: Control) -> String:
	const Terrain = preload("res://terrain_generator.gd")
	const SIZE := Vector2i(38, 38)
	var origin: Vector2i = Vector2i(view.hero_position) - SIZE / 2
	var cells: PackedByteArray = view.terrain.generate_area(origin, SIZE)
	for y in range(1, SIZE.y - 1):
		for x in range(1, SIZE.x - 1):
			if cells[y * SIZE.x + x] < Terrain.Ground.BEACH * Terrain.VARIANTS:
				continue
			for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbor := Vector2i(x, y) + Vector2i(direction)
				if cells[neighbor.y * SIZE.x + neighbor.x] >= Terrain.Ground.BEACH * Terrain.VARIANTS:
					continue
				var start := Vector2(origin + Vector2i(x, y)) + Vector2(0.5, 0.5) + Vector2(direction) * 0.26
				view.hero_position = start
				view.advance_hero(Vector2(direction), 0.10)
				if view.hero_position.distance_to(start) > 0.02:
					return "The hero must stop before his feet enter the sea."
				return ""
	return "The fixture must include a walkable tile bordering water."

func check_fixed_scale(detail: Control) -> String:
	var center: Vector2 = detail.center
	var initial_cells: int = detail.loaded_cells
	var cursor: Vector2 = detail.area.get_global_rect().position + detail.area.size * Vector2(0.73, 0.31)
	if detail.display_tile() != 40.0:
		return "Every local map must open at the former maximum of 40 pixels per meter."
	for button in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		scroll(cursor, button)
		if detail.display_tile() != 40.0 or detail.center != center or detail.loaded_cells != initial_cells:
			return "The mouse wheel must leave the map scale, camera center and loaded cells fixed."
	for delta in [Vector2(0, 2), Vector2(0, -2), Vector2(2, 0)]:
		trackpad_scroll(cursor, delta)
		if detail.display_tile() != 40.0 or detail.center != center or detail.loaded_cells != initial_cells:
			return "Trackpad scroll must leave the map scale, camera center and loaded cells fixed."
	return ""

func trackpad_scroll(position: Vector2, delta: Vector2) -> void:
	var gesture := InputEventPanGesture.new()
	gesture.position = position
	gesture.delta = delta
	root.push_input(gesture, true)

func scroll(position: Vector2, button: MouseButton) -> void:
	for pressed in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = button
		wheel.pressed = pressed
		wheel.position = position
		wheel.global_position = position
		root.push_input(wheel, true)

func write_fixture(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_string(contents)
	file.close()
	return ok

func fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
