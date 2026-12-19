extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const C = preload("res://cultivation_state.gd")
const Alchemy = preload("res://alchemy.gd")
const Sites = preload("res://manual_sites.gd")
const Mountains = preload("res://mountain_sites.gd")
const Combat = preload("res://hero_abilities.gd")
const Sect = preload("res://three_branches.gd")
const Scroll = preload("res://wanderer_scroll.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	test_growth()
	test_alchemy(sim)
	test_search(sim)
	test_passerby(sim)
	test_area(sim)
	if not failed:
		print("PASS: stages IV and V, recipes, alchemy mastery, area damage and shared searches")
	quit(1 if failed else 0)

func test_growth() -> void:
	var c := C.new(30)
	check(c.needs_higher_manual(), "Quiet Water ceiling")
	for book in [C.SOUL_ALCHEMY, C.STAR]:
		c = C.new(30)
		c.learn_manual(book)
		c.select_manual(book)
		c.manual_levels[book] = 30
		c.breakthrough = 100
		c.pills[2] = 1
		check(c.attempt_breakthrough(0.1, 0.9) == C.Transition.SUCCEEDED and c.rank == 31 and c.max_qi() == 160000, "Soul breakthrough")
		c.practice(1000, 1)
		check(c.rank == 40 and c.needs_higher_manual() and not c.can_break_through(false), "Transformation needs another book")
	check(C.new(50).max_qi() == 430400 and C.new(50).attack() == 55400 and C.new(50).absorption() == 33680, "Fifth stage")
	c = C.new(40)
	for kind in 5:
		var id := C.ability_id(C.STAR, kind)
		c.manual_levels[C.STAR] = C.ABILITY_UNLOCK_LEVELS[kind] - 1
		check(not c.knows_ability(id), "Before unlock")
		c.manual_levels[C.STAR] += 1
		check(c.knows_ability(id), "At unlock")
		check(C.is_active_ability(id) == (kind != C.AbilityType.ESCAPE), "Hotbar role")
		check(Scroll.Style.technique_ability_icon(id) != null, "Icon")

func test_alchemy(sim: Sim) -> void:
	var c := C.new(1, 1.0, false)
	sim.hero = c
	sim.silver = 50000
	sim.hero_point = sim.society.office_holder(0, &"alchemist").point
	check(sim.buy_alchemy(0, -1) and sim.study_scroll(C.ALCHEMY), "Buy and study alchemy first")
	check(sim.buy_alchemy(0, 0) and not sim.buy_alchemy(0, 0), "Purchase one recipe")
	check(c.attack() == 150 and c.absorption() == 46 and c.knowledge_bonus_percent() == 1 and c.movement_bonus_percent() == 0.5, "Base passives")
	check(C.ability_id(C.ALCHEMY, 0) < 0 and C.ability_id(C.SOUL_ALCHEMY, 1) < 0, "No combat spells")
	check(c.alchemy.skill == 0 and c.alchemy.chance(0, 1) == 62 and c.alchemy.chance(0, 2) == 64, "Manual influences chance")
	check(not c.alchemy.attempt(0, 1, 62) and c.alchemy.experience == 0, "Failure gives no experience")
	var ui := Scroll.new()
	ui.simulation = sim
	root.add_child(ui)
	ui.show_page(Scroll.Page.TECHNIQUES)
	ui.show_page(Scroll.Page.ABILITIES)
	ui.show_page(Scroll.Page.ALCHEMY)
	check(ui.brew_button.disabled and not sim.brew_pill(0), "Require ingredients")
	sim.herbs = PackedInt32Array([10, 0, 5, 0])
	for roll in [false, true, true, true]:
		var probe := RandomNumberGenerator.new()
		probe.state = sim.rng.state
		while (probe.randi_range(0, 99) < 62) != roll:
			sim.rng.randi()
			probe.state = sim.rng.state
		check(sim.brew_pill(0) == roll, "Attempt uses correct roll")
	check(sim.herbs[0] == 2 and sim.herbs[2] == 1 and c.alchemy.skill == 1 and c.alchemy.chance(0, 1) == 63, "Costs and successful experience")
	c.learn_manual(C.SOUL_ALCHEMY)
	c.select_manual(C.SOUL_ALCHEMY)
	check(c.attack() == 210 and c.absorption() == 58 and is_equal_approx(c.knowledge_bonus_percent(), 2.2) and is_equal_approx(c.movement_bonus_percent(), 1.1), "Stacked advanced alchemy")
	c.rank = 30
	c.manual_levels[C.SOUL_ALCHEMY] = 30
	c.alchemy.skill = 100
	c.alchemy.learn(7)
	sim.herbs = PackedInt32Array([0, 0, 2, 2])
	sim.beast_materials[Sim.BeastLoot.Item.CORE] = 2
	sim.spirit_herbs = PackedInt32Array([1, 1])
	ui.select_recipe(7)
	ui.brew_button.pressed.emit()
	check(c.pills[2] == 1 and sim.ingredients().count(0) == C.Alchemy.MATERIALS.size(), "Grade IV recipe")
	ui.free()
	var restored := C.new()
	check(restored.restore_state(c.save_state()) and restored.alchemy.knows(7) and restored.alchemy.skill == 100, "Alchemy save")
	var shop := sim.market
	var artisan := shop.artisans[0].alchemy
	var batches := artisan.batches
	shop.herb_stock[0] = PackedInt32Array([2,0,0,0])
	shop.herb_quote(0, 2, 1)
	check(artisan.batches == batches, "Quotes cannot train artisan")
	shop.receive_herbs(0, 2, 1)
	check(artisan.batches == batches + 1, "Real trade trains artisan")

func test_search(sim: Sim) -> void:
	check(Sites.search_chance(20) == 0 and Sites.search_chance(21) == 5 and Sites.search_chance(30) == 50, "Search rate")
	var society := sim.society
	var sites := society.manual_sites
	var day := int(sim.elapsed / Sim.SECONDS_PER_DAY)
	sim.hero_point = Mountains.SPOTS[0]
	sim.hero = C.new(1, 1.0, false)
	sim.silver = 0
	sim.mountain_days[0] = day + 1
	sites.star_seed = 0
	while posmod(hash(Vector3i(sites.star_seed, day, 0)), 100) >= 5:
		sites.star_seed += 1
	check(sim.interact_region() and sim.scrolls[C.STAR] == 1 and not sites.search(0,day), "Shared find")
	check(sim.study_scroll(C.STAR) and sim.hero.rank == 1 and sim.hero.knows_ability(C.ability_id(C.STAR, 0)), "A novice can study Star as the first manual")
	sim.hero_point = Sim.Town.SPAWN
	for city in 3:
		var lord := society.office_holder(city, &"lord")
		lord.cultivation = C.new(30)
		# Each town now has a local spring. The old northern waterfall is
		# more than a day's walk from the relocated Black Crane.
		var site := 0
		for i in Mountains.SPRING_COUNT:
			if lord.point.distance_squared_to(Mountains.SPOTS[i]) < lord.point.distance_squared_to(Mountains.SPOTS[site]):
				site = i
		sites.searched[site] = -1
		while posmod(hash(Vector3i(sites.star_seed, day, site)), 100) >= 5:
			sites.star_seed += 1
		society.start_star_search(lord, site, day)
		var left := false
		for i in 20000:
			if lord.mountain_id < 0:
				break
			if i % 20 == 0:
				society.index_gate_traffic()
			society.advance_mountain(lord, 0.1, day)
			lord.room = sim.town.building_at(lord.point, 0.0)
			if sim.town.city_at(lord.point) == -1:
				left = true
		print(lord.person_name, " ", lord.point, " ", lord.task, " ", lord.path_index, " / ", lord.path.size(), " ", lord.path[lord.path_index] if not lord.path.is_empty() else "-")
		check(left and lord.mountain_id == -1 and lord.room == lord.home_room and lord.cultivation.active_manual == C.STAR, "Lord round trip " + lord.person_name)
	var head := society.sect.find_member(&"sect_head")
	check(head != null, "Sect head")
	if head != null:
		var school := Sect.school_of(head)
		head.cultivation.learn_manual(C.STAR)
		head.cultivation.select_manual(C.STAR)
		check(Sect.school_of(head) == school, "Keep sect identity")
	check(sim.restore_state(sim.save_state()), "World with new manuals and search state")

func test_passerby(sim: Sim) -> void:
	var society := sim.society
	var sites := society.manual_sites
	var day := int(sim.elapsed / Sim.SECONDS_PER_DAY)
	society.now = sim.elapsed
	var spot: Vector2 = Mountains.SPOTS[1]
	var traveler := society.new_traveler(spot + Vector2.RIGHT)
	traveler.home_city = 1
	traveler.silver = 0
	traveler.task = &"idle"
	society.add_person(traveler)
	var index := society.all_people.find(traveler)
	sites.searched[1] = -1
	while posmod(hash(Vector3i(sites.star_seed, day, 1)), 100) >= 5:
		sites.star_seed += 1
	society.collect_nearby_loot(traveler)
	check(sites.searched[1] == -1 and traveler.cultivation == null, "Do not search during dialogue")
	society.collect_nearby_loot(null)
	check(traveler.cultivation != null and traveler.cultivation.rank == 1 and traveler.cultivation.active_manual == C.STAR, "A mortal passing the waterfall discovers Star")
	check(traveler.silver == 0 and traveler.scrolls[C.STAR] == 0 and sites.searched[1] == day, "A single free discovery")
	check(sim.restore_state(sim.save_state()), "Save and restore a newly initiated traveler")
	var restored := sim.society.all_people[index].cultivation
	check(restored != null and restored.knows_ability(C.ability_id(C.STAR, C.AbilityType.ATTACK)), "Traveler keeps the first Star attack")
	sim.hero_point = spot
	sim.mountain_days[1] = day + 1
	var before := sim.scrolls[C.STAR]
	sim.interact_region()
	check(sim.scrolls[C.STAR] == before and not sim.society.manual_sites.search(1, day), "Shared daily chance persists after reload")

func test_area(sim: Sim) -> void:
	sim.hero = C.new(31)
	var area := C.ability_id(C.STAR, C.AbilityType.AREA)
	var center := Vector2(24752, 85304)
	sim.hero_point = center
	var people := []
	for distance in [2, 4, 10, 3]:
		var person := sim.society.new_traveler(center + Vector2.RIGHT * distance)
		if distance != 3:
			person.role = "Бандит"
		sim.society.add_person(person)
		people.append(person)
	var pool := sim.hero.qi
	check(sim.abilities.begin(sim.hero, area, center, false).is_empty(), "Area cast")
	sim.abilities.advance(1.16, sim.hero, center, false)
	check(not people[0].alive and not people[1].alive and people[2].alive and people[3].alive, "Hit two enemies, spare civilian and distant enemy")
	check(sim.hero.qi == pool - 1200 and sim.abilities.cooldown_remaining(area) > 0 and sim.hero.ability_progress(area) == 6, "One cost and one training event")
