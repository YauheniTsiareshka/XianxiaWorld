extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Arts = preload("res://hero_abilities.gd")
const Town = preload("res://region17_town.gd")
const Style = preload("res://wanderer_scroll_style.gd")

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var before := sim.save_state()
	var sites := sim.society.manual_sites
	check(sites.points.size() == 17 and sites.books.size() == 17, "Seventeen disciple sites")
	check(sites.books.count(Cultivation.FORGING) == 2 and sites.books.count(Cultivation.HEAVENLY_FORGE) == 1, "Three forge books")
	check(sites.books.count(Cultivation.ALCHEMY) == 3 and sites.books.count(Cultivation.SOUL_ALCHEMY) == 1, "Four alchemy manuals")
	for i in sites.points.size():
		check(sites.books[i] in (Cultivation.BRANCHES if i < 10 else Cultivation.CRAFT_BOOKS) and sim.town.city_at(sites.points[i]) < 0 and sim.is_regional_land(sites.points[i]), "One wilderness manual")
	var visitor := sim.society.new_traveler(sites.points[0])
	visitor.task = &"merchant"
	sim.society.add_person(visitor)
	sim.society.now = 200
	sim.society.index_gate_traffic()
	var found := sim.ruin_manual
	sim.society.collect_nearby_loot(null)
	check(sim.ruin_manual == -1 and visitor.cultivation != null and visitor.cultivation.active_manual == found, "NPC can find and learn a book")
	sim.hero_point = sites.points[0]
	check(not sim.interact_region(), "No second copy for hero")
	visitor.cultivation = Cultivation.new(20)
	visitor.task = &"cave_lotus"
	visitor.pause = 1.0
	visitor.point = sim.society.Mountains.CENTERS[0]
	var cave_book := sites.caves[0]
	sim.society.advance_in_cave(visitor, 0, 0.1, 0)
	check(visitor.cultivation.active_manual == cave_book and sites.take_cave(0, Cultivation.new(20)) == -1, "Single-use cave cache")
	check(sim.restore_state(before) and sim.society.manual_sites.points == sites.points, "Keep the original coordinates")
	var legacy := before.duplicate(true)
	legacy.fields.erase("manual_sites")
	legacy.fields.ruin_manual = Cultivation.STEEL
	check(sim.restore_state(legacy) and sim.society.manual_sites.points == PackedVector2Array([Town.RUINS]) and sim.ruin_manual == Cultivation.STEEL, "Preserve the old ruin and book")
	check(sim.restore_state(before), "Reload the new map")
	var book := sim.ruin_manual
	check(book in Cultivation.BRANCHES, "A new game must roll one branch manual.")
	check(sim.restore_state(before) and sim.ruin_manual == book, "Reloading before the search must preserve the roll.")
	check(not sim.interact_region() and sim.ruin_manual == book, "The ruins cannot be searched from the pier.")
	var sample := func(tile: Vector2i) -> int:
		return sim.terrain.Ground.BEACH * sim.terrain.VARIANTS if sim.terrain.is_land_tile(tile) else 0
	var path := PackedVector2Array([Town.RUINS])
	path.append_array(Town.network.path(Town.Network.PORT_APPROACH,Town.SECT_COURT))
	for i in range(1, path.size()):
		var steps := ceili(path[i - 1].distance_to(path[i]) * 4)
		for step in steps + 1:
			var p := path[i - 1].lerp(path[i], float(step) / steps)
			if not sim.has_solid_ground(p, sample):
				check(false, "Blocked path at %s" % p)
				break
	check(not sim.has_solid_ground(Town.SECT_HALL.get_center(), sample), "The hall must be solid.")
	sim.hero_point = Town.SECT_GATE
	check(sim.interact_region() and Town.SECT_NAME in sim.hero_notice and sim.hero_terrain_bonus() > 0, "Sect gate and practice courtyard.")
	for manual: int in Cultivation.BRANCHES:
		check(sim.restore_state(before), "Restore unsearched ruins.")
		sim.ruin_manual = manual
		sim.hero_point = sim.society.manual_sites.points[0]
		check(sim.interact_region() and sim.scrolls[manual] == 1, "The manuscript goes to the backpack.")
		var after := sim.save_state()
		check(sim.restore_state(after) and sim.ruin_manual == -1, "A searched body stays searched.")
		check(not sim.interact_region() and sim.scrolls[manual] == 1, "No repeat loot.")
		check(sim.study_scroll(manual) and sim.hero.active_manual == manual and sim.scrolls[manual] == 0, "Read in backpack.")
		check(sim.abilities.slotted[0] == Cultivation.ability_id(manual, 0), "First known attack must be on the hotbar.")
		check_school(manual)
	check_legacy(sim, before)
	if not failed:
		print("PASS: Road to the sect, persistent loot, three core manuals, twelve skills and legacy saves.")
	quit(1 if failed else 0)

func check_legacy(sim: Sim, state: Dictionary) -> void:
	state.fields.erase("manual_sites")
	state.fields.erase("ruin_manual")
	state.fields.scrolls.resize(3)
	state.abilities.ability_cooldowns.resize(9)
	var cultivators := [state.hero]
	# All sects and the family index appeared after the three-book save format.
	var population: Dictionary = state.region.society
	population.erase("families")
	for index in range(population.people.size() - 1, -1, -1):
		if Town.Roster.sect_id(population.people[index].faction) >= 0:
			population.people.remove_at(index)
	population.living.resize(population.people.size())
	for i in population.people.size():
		population.living[i] = i
	for person in state.region.society.people:
		person.scrolls.resize(3)
		if person.get("cultivation") is Dictionary:
			cultivators.append(person.cultivation)
	for hero in cultivators:
		# The original shopkeepers did not yet have crafting manuals.
		if hero.active_manual in [Cultivation.ALCHEMY,Cultivation.FORGING]:
			hero.active_manual = 0
			hero.manual_levels[0] = 1
			hero.erase("alchemy")
		hero.manual_levels.resize(3)
		hero.manual_progress.resize(3)
		hero.ability_levels.resize(9)
		hero.ability_experience.resize(9)
	check(sim.restore_state(state), "Restore a pre-branch world.")
	check(sim.ruin_manual in Cultivation.BRANCHES and sim.hero.ability_levels[9] == 1, "New skills must start with normal mastery.")
	state.fields.ruin_manual = 2
	check(not sim.restore_state(state), "Reject a non-branch reward.")

func check_school(manual: int) -> void:
	var hero := Cultivation.new(30)
	check(Cultivation.MANUALS[manual].ceiling == 30 and Style.manual_icon(manual) != null, "Core ceiling and emblem.")
	for kind in 4:
		var id := Cultivation.ability_id(manual, kind)
		var level: int = Cultivation.ABILITY_UNLOCK_LEVELS[kind]
		hero.manual_levels[manual] = level - 1
		check(not hero.knows_ability(id), "Personal rank must not open a skill early.")
		hero.manual_levels[manual] = level
		check(hero.knows_ability(id) and Style.technique_ability_icon(id) != null, "Unlock and icon for %d" % id)
	hero.select_manual(manual)
	var combat := Arts.new()
	var point := Arts.TARGET_POINT + Vector2.UP * 4
	var dummy := Arts.new()
	var attack := Cultivation.ability_id(manual, 0)
	check(dummy.begin(hero, attack, point, true).is_empty(), "Training attack must be available.")
	dummy.advance(hero.ability_prepare_time(attack), hero, point, true)
	check(dummy.target_hp < Arts.TARGET_HP, "A new attack must damage the training target.")
	hero.ability_experience[attack] = 0.0
	var landing := func(p: Vector2, axis: Vector2, reach: float) -> Vector2: return p + axis * reach
	var hits := []
	combat.region_targets = func(p: Vector2, _reach: float) -> Dictionary: return {"point": p + Vector2.RIGHT}
	combat.region_damage = func(_target: Dictionary, damage: float) -> String:
		hits.append(damage)
		return ""
	for kind in 3:
		var id := Cultivation.ability_id(manual, kind)
		var qi := hero.qi
		check(combat.begin(hero, id, point, true, Vector2.RIGHT).is_empty(), "Begin %d" % id)
		combat.advance(hero.ability_prepare_time(id), hero, point, true, landing)
		check(qi > hero.qi and hero.ability_progress(id) > 0, "Cost and mastery for %d" % id)
		match kind:
			0: check(hits.size() == 1 and combat.target_hp == Arts.TARGET_HP, "Hit the real opponent, not the dummy.")
			1:
				var power := hero.ability_power(id)
				check(combat.guard_hit(200) == 200 - power and combat.guard_hit(1200) == 1200 - power, "Absorb a fixed amount per hit.")
				check(combat.guard_hit(5) == 1 and combat.guard_remaining > 0, "Keep minimum damage and duration.")
			2: check(combat.teleport_destination == point + Vector2.RIGHT * hero.ability_range(id), "Move to cursor.")
	var escape := Cultivation.ability_id(manual, Cultivation.AbilityType.ESCAPE)
	combat.assign_slot(hero, 2, escape)
	check(combat.slotted[2] == -1 and not combat.begin(hero, escape, point, true).is_empty(), "No active escape.")
	hero.hp = hero.max_hp() * 0.25
	check(combat.try_escape(hero, point, Arts.TARGET_POINT, hero.hp + 1, landing) and combat.teleport_ability == escape, "Active branch takes priority over water.")
	check(not combat.try_escape(hero, point, Arts.TARGET_POINT, hero.hp + 1, landing), "Escape cooldown.")
