extends SceneTree

const Generator = preload("res://world_generator.gd")
const WorldData = preload("res://world_data.gd")
const Scene = preload("res://main.tscn")
const TileArt = preload("res://terrain_tiles.gd")
const Terrain = preload("res://terrain_generator.gd")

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
	if startup == null or startup.center != Vector2(24672, 85661) or startup.display_tile() != 16.0:
		fail("The game must open the selected shore at 24.672 / 85.661 km with room for both buildings.")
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
	var trees := 0
	for child in town_group.get_children():
		if child.is_in_group("town_buildings"):
			buildings += 1
		if child.is_in_group("town_trees"):
			trees += 1
	if buildings != 7 or trees < 12:
		fail("The port must retain both shore buildings and add five city buildings.")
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
			fail("Switching the sprite must keep the hero's feet anchored in the same place.")
			return
		facing_button.pressed.emit()
	if directions.size() != 4:
		fail("The orientation control must display four distinct sprites.")
		return
	var movement_failure := check_hero_movement(startup)
	if not movement_failure.is_empty():
		fail(movement_failure)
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
	var initial_cells: int = detail.loaded_cells
	var initial_scale: float = detail.ground.scale.x
	var cursor: Vector2 = detail.area.position + detail.area.size * Vector2(0.73, 0.31)
	var offset: Vector2 = cursor - detail.area.position - detail.area.size * 0.5
	var before: Vector2 = Vector2(detail.center) + offset / (TileArt.TILE_PIXELS * initial_scale)
	var trackpad_failure := check_trackpad_zoom(detail, cursor)
	if not trackpad_failure.is_empty():
		fail(trackpad_failure)
		return
	scroll(cursor, MOUSE_BUTTON_WHEEL_UP)
	var zoomed_scale: float = detail.ground.scale.x
	var after: Vector2 = Vector2(detail.center) + offset / (TileArt.TILE_PIXELS * zoomed_scale)
	if zoomed_scale <= initial_scale or detail.loaded_cells >= initial_cells:
		fail("Scrolling up over the terrain must zoom in and load fewer visible cells.")
		return
	if before.distance_to(after) > 0.02:
		fail("Zooming must keep the same world point under the cursor.")
		return
	scroll(Vector2(50, 45), MOUSE_BUTTON_WHEEL_DOWN)
	if detail.ground.scale.x != zoomed_scale:
		fail("Scrolling outside the terrain viewport must leave the zoom unchanged.")
		return
	scroll(cursor, MOUSE_BUTTON_WHEEL_DOWN)
	if detail.ground.scale.x != initial_scale or abs(detail.loaded_cells - initial_cells) > 210:
		fail("Scrolling down must reverse the change in scale and visible area.")
		return
	for i in 5:
		scroll(cursor, MOUSE_BUTTON_WHEEL_DOWN)
	if detail.ground.scale.x != initial_scale * 0.5 or detail.loaded_cells <= initial_cells:
		fail("The wheel must zoom out to 50% and load a larger area.")
		return
	for i in 7:
		scroll(cursor, MOUSE_BUTTON_WHEEL_UP)
	if detail.ground.scale.x != initial_scale * 5.0:
		fail("One more wheel step beyond 400% must reach 500%.")
		return
	var zoom_center: Vector2 = detail.center
	scroll(cursor, MOUSE_BUTTON_WHEEL_UP)
	if detail.ground.scale.x != initial_scale * 5.0 or detail.center != zoom_center:
		fail("The zoom must stop at 500% without shifting the camera.")
		return
	var closest: Vector2 = Vector2(detail.center) + offset / (TileArt.TILE_PIXELS * detail.ground.scale.x)
	if before.distance_to(closest) > 0.02:
		fail("The closest zoom level must keep the same world point under the cursor.")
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
	if detail.ground.scale.x != initial_scale * 5.0 or detail.center != center_before_reload:
		fail("An updated map must preserve the open view's zoom and camera position.")
		return
	detail.back.pressed.emit()
	if view.terrain_view != null or not view.coast_button.visible:
		fail("Returning to the continent must restore its controls.")
		return
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".ui.cfg")
	print("PASS: region 17 with %d enterable buildings and %d trees, ability bar, tooltips, casts and meditation, dialogue, window layout, mouse and trackpad zoom, terrain transitions and live reload" % [buildings, trees])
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
	dock.attributes.pressed.emit()
	var journal = panel.get_node_or_null("wanderer_scroll")
	if journal == null or not journal.visible:
		return "The attributes launcher must open the Wanderer's Scroll."
	var scroll = panel.scroll
	if scroll.page_buttons.size() != 4 or scroll.current_page != 0:
		return "The scroll must open at Attributes and expose all four pages."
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
	var motion := InputEventMouseMotion.new()
	motion.position = from + movement
	motion.global_position = motion.position
	motion.relative = movement
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	send_mouse_button(from + movement, false)
	if before.distance_to(journal.position) < 15.0:
		return "Dragging the scroll title must move the scroll."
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
		return "The scroll and its content viewport must fit the minimum game window."
	panel.close_all()
	root.size = previous_size
	await process_frame
	return ""

func send_mouse_button(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = down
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
	if not bar.slots[1].tooltip_text.contains("Подойди к учебной мишени"):
		return "An unavailable slotted attack must explain why it cannot be cast."
	click_control(bar.slots[1])
	if sim.abilities.casting >= 0 or not sim.hero_notice.contains("Подойди к учебной мишени"):
		return "Clicking an out-of-range ability must show the reason without casting."
	sim.hero_point = point
	var qi: float = hero.qi
	var target_hp: float = sim.abilities.target_hp
	click_control(bar.slots[1])
	if sim.abilities.casting != 0 or panel.journal.visible or hero.qi != qi:
		return "Clicking a slotted attack must close the scroll and begin preparation without spending qi."
	detail.advance_hero(Vector2.RIGHT, 0.01)
	sim.advance(1.0)
	if hero.qi != qi or sim.abilities.target_hp != target_hp or hero.ability_progress(0) != 0.0:
		return "Movement must cancel preparation before any qi, damage, or mastery is applied."
	tap_key(KEY_1)
	if sim.abilities.casting >= 0:
		return "Pressing an empty slot's number must not cast or open a window."
	tap_key(KEY_2)
	if sim.abilities.casting != 0:
		return "The 2 key must cast the ability in the second slot."
	sim.advance(0.8)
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
	var expected_loss := maxf(1.0, 180.0 - sim.abilities.effective_absorption(hero))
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
	sim.hero = original_hero
	sim.abilities = original_combat
	detail.hero_position = original_point
	detail.center = original_center
	sim.hero_point = original_point
	panel.close_all()
	detail.rebuild()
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
		return "The hero must start at Qi Gathering 1 with Qi Tempering 1."
	tap_key(KEY_M)
	if not sim.hero_meditating:
		return "M must start continuous meditation."
	var before: float = hero.manual_progress[0]
	view._physics_process(3.0)
	if hero.manual_progress[0] <= before:
		return "Hero meditation must accrue understanding on the world clock."
	send_key(KEY_W, true)
	view.terrain_view._physics_process(0.1)
	send_key(KEY_W, false)
	if sim.hero_meditating:
		return "Movement must stop hero meditation."
	var resident = sim.residents[14]
	var resident_rank: int = resident.cultivation.rank
	var store = view.terrain_view
	store.hero_position = sim.residents[11].point
	store.center = store.hero_position
	store.rebuild()
	tap_key(KEY_E)
	tap_key(KEY_2)
	var panel = store.character_panel
	if not panel.supplies.visible:
		return "The alchemist must offer manuals and pills through conversation."
	panel.offer_manuals[0].pressed.emit()
	tap_key(KEY_B)
	var scroll = panel.scroll
	if scroll.current_page != 1 or not panel.supplies.visible or sim.scrolls[1] != 1:
		return "Taking a manual from the alchemist must put it in the backpack."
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
	hero.practice(6.0, 1.0)
	scroll.refresh()
	if hero.manual_levels[1] < 5 or not scroll.ability_detail.text.contains("Мастерство · уровень 1"):
		return "Actual meditation must update which abilities are open."
	scroll.ability_source.pressed.emit()
	if scroll.current_page != 2 or not scroll.technique_title.text.contains("Ледяное основание"):
		return "An ability must link to its source technique."
	tap_key(KEY_C)
	if scroll.current_page != 0 or not scroll.rank_title.text.contains(hero.title()):
		return "The character screen must show current simulation stats."
	hero.rank = 10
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
	if scroll.bag_action.disabled:
		return "The backpack must enable the correct pill when the hero is ready."
	scroll.bag_action.pressed.emit()
	if hero.pills[0] != 1 or hero.pills[1] != 1:
		return "The backpack action must consume only the chosen breakthrough pill."
	tap_key(KEY_ESCAPE)
	if panel.journal.visible or not panel.supplies.visible:
		return "Escape must close only the topmost window."
	var walker = sim.residents.back()
	var before_position: Vector2 = walker.point
	view.close_terrain()
	for tick in 950:
		view._physics_process(0.5)
	if resident.cultivation.rank <= resident_rank or walker.point.distance_to(before_position) < 0.1:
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
	for index in view.town.buildings.size():
		var building: Dictionary = view.town.buildings[index]
		var interior = view.building_interiors[index]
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
		if not city.CITY.has_point(resident.point) or not view.has_solid_ground(resident.point):
			return "Residents must spawn on walkable ground within the city: " + resident.person_name
		if resident.room == city.TAVERN:
			tavern_count += 1
		if resident.role == "Стражник":
			guards += 1
			if resident.stage != "Не культивирует" or resident.point.distance_to(gate) > 5.0:
				return "The guards must be mortals posted at the gate."
		if resident.cultivation != null and resident.cultivation.rank == 1 and resident.room == city.LORD_HOUSE:
			beginners += 1
		if resident.cultivation != null and resident.cultivation.rank == 21 and resident.role == "Лорд города":
			lords += 1
		if not resident.route.is_empty():
			walker = resident
			roaming[resident] = []
			walk_art[resident] = {}
	if tavern_count != 11 or guards != 2 or beginners != 2 or lords != 1 or walker == null:
		return "The town must include eleven people in the tavern, two mortal guards, two beginners, the lord and roaming townsfolk."
	view.center = city.CITY.get_center()
	view.zoom_level = 2
	view.rebuild()
	var before: Vector2 = walker.point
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
		if roaming[resident].size() != resident.route.size():
			return "A roaming resident must visit every stop on their route."
		if walk_art[resident].size() < 7:
			return "A roaming resident needs distinct walk frames for each direction: " + resident.person_name
	view.hero_position = walker.point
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
		view.hero_position = resident.point
		view.center = resident.point
		view.rebuild()
		tap_key(KEY_E)
		var question: String = view.conversation.line.text.to_lower()
		if not view.conversation.visible or not question.contains("кто") or not question.contains("зачем"):
			return "Each guard must ask who the player is and why they came."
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

func check_trackpad_zoom(detail, cursor: Vector2) -> String:
	var original_level: int = detail.zoom_level
	var offset: Vector2 = cursor - detail.area.get_rect().get_center()
	var world_anchor: Vector2 = detail.center + offset / detail.display_tile()
	trackpad_scroll(cursor, Vector2(0.0, -0.6))
	trackpad_scroll(cursor, Vector2(2.0, -0.6))
	if detail.zoom_level != original_level:
		return "Small vertical deltas and horizontal trackpad scroll must not trigger a zoom step."
	trackpad_scroll(cursor, Vector2(0.0, -0.6))
	if detail.zoom_level != original_level + 1:
		return "Vertical trackpad deltas must accumulate and zoom in."
	var zoomed_anchor: Vector2 = detail.center + offset / detail.display_tile()
	if world_anchor.distance_to(zoomed_anchor) > 0.02:
		return "Trackpad zoom must keep the same world point under the cursor."
	trackpad_scroll(cursor, Vector2(0.0, 1.1))
	if detail.zoom_level != original_level:
		return "Reversing the trackpad gesture must zoom out without the previous direction's remainder."
	trackpad_scroll(Vector2(50, 45), Vector2(0.0, -2.0))
	if detail.zoom_level != original_level:
		return "Trackpad scroll outside the terrain viewport must not change its zoom."
	return ""

func trackpad_scroll(position: Vector2, delta: Vector2) -> void:
	var gesture := InputEventPanGesture.new()
	gesture.position = position
	gesture.delta = delta
	root.push_input(gesture, true)

func scroll(position: Vector2, button: MouseButton) -> void:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = button
	wheel.pressed = true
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
