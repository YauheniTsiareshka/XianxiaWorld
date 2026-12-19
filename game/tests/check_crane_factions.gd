extends SceneTree

const Scene = preload("res://main.tscn")
const Factions = preload("res://regional_factions.gd")
const Town = preload("res://region17_town.gd")
const Landscape = preload("res://crane_landscape.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Minimap = preload("res://region_minimap.gd")
const Terrain = preload("res://terrain_generator.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := Scene.instantiate()
	game.persistence_enabled = false
	game.show_title_menu = false
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var detail = game.terrain_view
	detail.set_physics_process(false)
	var failure := check_landscape(detail)
	if failure.is_empty():
		failure = check_factions(detail)
	if not failure.is_empty():
		printerr("FAIL: ", failure)
		quit(1)
		return
	print("PASS: regional scenery, exploration, minimap, faction membership, diplomacy, northern trade and combat")
	quit()

func check_landscape(view) -> String:
	var land: Landscape = view.landscape
	if land == null or view.tree_art.size() != 11:
		return "Missing landscape atlas"
	for batch in land.chunks.values():
		for prop in batch:
			if prop.art >= Landscape.Art.BAMBOO and (view.town.is_street(prop.foot, prop.width / 2) or view.town.blocks(prop.foot, prop.width / 2)):
				return "New prop on a road or building at %s" % prop.foot
	for site in Landscape.SITES:
		var cell := Terrain.chunk_coordinate(Vector2i(site.point))
		if land.wild_props(cell) != land.wild_props(cell) or not view.town.has_landscape(site.point):
			return "Terrain detail must be deterministic and local"
		var map = view.survey_map
		map.set_view(view.terrain, view.town, {}, site.point)
		if map.local_landmarks().has(site.name):
			return "Unexplored landmarks leaked through fog"
		map.cells[Vector2i((site.point / map.CELL_SIZE).floor())] = true
		if not map.local_landmarks().has(site.name):
			return "Missing discovery " + site.name
		view.hero_position = site.point + Vector2.UP * 0.4
		view.center = site.point
		view.rebuild()
		if view.faded_props.is_empty():
			return "Scenery obscures the hero at " + site.name
	if view.ability_bar.slots[0].custom_minimum_size.x < 50:
		return "Full-width action buttons are too small"
	return ""

func check_factions(view) -> String:
	var sim = view.simulation
	var society = sim.society
	var map: Minimap = view.minimap
	var factions: Factions = society.factions
	var north = society.living.filter(func(p): return Factions.of(p) == Factions.CRIMSON)
	if north.size() != 7 or factions.hero != Factions.NONE:
		return "New arrivals must be independent"
	for i in 4:
		if not factions.enemies(i, Factions.CRIMSON) or not factions.enemies(Factions.CRIMSON, i):
			return "War must apply both ways"
	var head = north[0]
	var brewer = north[1]
	var lord = society.office_holder(0, &"lord")
	sim.hero_point = Town.CRIMSON_COURT
	for resident in north:
		sim.explore(resident.point)
	sim.explore(sim.hero_point)
	map.sync(sim, sim.hero_point, 0, -1)
	if map.relation(head) != Minimap.Side.NEUTRAL or map.dots[Minimap.Side.NEUTRAL].size() < north.size():
		return "Neutral northern residents missing from minimap"
	var beast = sim.wildlife.visible_beast(0)
	var point: Vector2 = sim.wildlife.display_point(beast)
	sim.explore(point)
	map.sync(sim, point, 0, -1)
	if not map.dots[Minimap.Side.NEUTRAL].has(point):
		return "Calm beast missing from map"
	beast.target = &"hero"
	map.sync(sim, point, 0, -1)
	if not map.dots[Minimap.Side.ENEMY].has(point):
		return "Attacking beast not marked as hostile"
	beast.target = null
	var gate_guard = society.living.filter(func(p): return p.home_city == 0 and p.paid_guard and p.room < 0).front()
	var scout = north.back()
	var home: Vector2 = scout.point
	scout.point = gate_guard.point + Vector2(0, 0.6)
	society.index_gate_traffic()
	society.now = sim.elapsed
	if not factions.engage(society, scout) or not is_finite(scout.strike_at):
		return "Opposing factions must fight independently of the hero"
	scout.point = home
	society.index_gate_traffic()
	sim.hero_point = brewer.point
	sim.silver = 16000
	var bank: Dictionary = society.economy.books[Factions.CRIMSON]
	var before: int = bank.pills[4]
	if not sim.crimson_trade(brewer, 4) or bank.pills[4] != before - 1 or brewer.medicines[4] != 0 or sim.silver != 15840:
		return "Pills must change hands"
	var roots: int = bank.herbs[2]
	society.economy.brew(society,brewer,bank,2)
	if bank.herbs[2] != roots - 1:
		return "Brewing must consume ingredients"
	sim.hero_point = head.point
	if not sim.crimson_trade(head, -1) or sim.crimson_trade(head, -1) or sim.scrolls[Cultivation.CRIMSON] != 1:
		return "The head has one copy of the manual"
	for kind in 4:
		var level: int = Cultivation.ABILITY_UNLOCK_LEVELS[kind]
		var c := Cultivation.new(level, 1.0, false)
		c.manual_levels[Cultivation.CRIMSON] = level - 1
		if c.ability_unlocked(Cultivation.CRIMSON, kind):
			return "Premature Crimson ability"
		c.manual_levels[Cultivation.CRIMSON] = level
		if not c.ability_unlocked(Cultivation.CRIMSON, kind):
			return "Missing Crimson ability"
	sim.hero_point = lord.point
	if not view.conversation.start(lord):
		return "Cannot talk to the lord"
	var option: int = view.conversation.choices.find_custom(func(row): return row.size() > 2 and row[2] == &"pledge")
	if option < 0:
		return "No citizenship option"
	view.conversation.choose(option)
	view.conversation.choose(0)
	view.conversation.dismiss()
	if factions.hero != 0 or map.relation(lord) != Minimap.Side.FRIEND or map.relation(head) != Minimap.Side.ENEMY:
		return "Faction colors do not follow the pledge"
	factions.set_war(0, Factions.CRIMSON, false)
	if sim.hostile_to_hero(head):
		return "Peace failed"
	var saved = sim.save_state()
	if not sim.restore_state(saved) or sim.society.factions.hero != 0 or sim.society.factions.enemies(0, Factions.CRIMSON):
		return "Saved faction or diplomacy lost"
	sim.society.factions.set_war(0, Factions.CRIMSON, true)
	sim.admission.apply(Cultivation.FIRE)
	sim.hero_point = Town.SECT_COURT
	sim.hero_meditating = true
	for i in 70:
		sim.advance(0.1)
	if not sim.admission.joined or sim.society.factions.hero != Factions.BRANCHES or not sim.restore_state(sim.save_state()):
		return "Joining Three Branches must replace citizenship"
	sim.hero_point = Town.CRIMSON_COURT
	var hp: float = sim.hero.hp + sim.hero.qi
	for i in 32:
		sim.advance(0.1)
	if sim.hero.hp + sim.hero.qi >= hp:
		return "Enemy fighters did not respond"
	return ""
