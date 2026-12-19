extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const Cultivation = preload("res://cultivation_state.gd")
const BeastLoot = preload("res://beast_loot.gd")
const TownResident = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const Market = preload("res://region_market.gd")
const Inspection = preload("res://target_inspection.gd")
const DAY := Sim.SECONDS_PER_DAY

func _initialize() -> void:
	var world: Dictionary = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var fox_world := Sim.new()
	fox_world.load_map(world)
	var fox_failure := fox_packs(fox_world)
	if not fox_failure.is_empty():
		printerr("FAIL: ", fox_failure)
		quit(1)
		return
	var meditation_world := Sim.new()
	meditation_world.load_map(world)
	var meditation_failure := knowledge_rate(meditation_world)
	if meditation_failure.is_empty():
		meditation_failure = guard_cultivation_schedule(meditation_world)
	if meditation_failure.is_empty():
		meditation_failure = black_lord_schedule(meditation_world)
	if not meditation_failure.is_empty():
		printerr("FAIL: ", meditation_failure)
		quit(1)
		return
	var model := Sim.new()
	model.load_map(world)
	var commerce_world := Sim.new()
	commerce_world.load_map(world)
	var commerce_failure := black_crane_commerce(commerce_world)
	if not commerce_failure.is_empty():
		printerr("FAIL: ", commerce_failure)
		quit(1)
		return
	var recovery_world := Sim.new()
	recovery_world.load_map(world)
	var recovery_failure := white_crane_recovery(recovery_world)
	if not recovery_failure.is_empty():
		printerr("FAIL: ", recovery_failure)
		quit(1)
		return
	var tax_world := Sim.new()
	tax_world.load_map(world)
	var tax_failure := municipal_revenue(tax_world)
	if not tax_failure.is_empty():
		printerr("FAIL: ", tax_failure)
		quit(1)
		return
	var rota_world := Sim.new()
	rota_world.load_map(world)
	var plaza_world := Sim.new()
	plaza_world.load_map(world)
	var pill_world := Sim.new()
	pill_world.load_map(world)
	for failure in [guard_rotation_and_barracks(rota_world), black_crane_plaza(plaza_world), guard_foundation_pills(pill_world)]:
		if not failure.is_empty():
			printerr("FAIL: ", failure)
			quit(1)
			return
	var combat_world := Sim.new()
	combat_world.load_map(world)
	var band_world := Sim.new()
	band_world.load_map(world)
	var raid_world := Sim.new()
	raid_world.load_map(world)
	var breakthrough_world := Sim.new()
	breakthrough_world.load_map(world)
	var loot_world := Sim.new()
	loot_world.load_map(world)
	for failure in [outdoor_combat(combat_world), bandit_ambush_and_cultivation(band_world), bandit_raid_and_retreat(raid_world), cultivation_inspection(), breakthrough_effects(breakthrough_world), resident_ground_loot(loot_world)]:
		if not failure.is_empty():
			printerr("FAIL: ", failure)
			quit(1)
			return
	for check in [hunt_trade, markets, black_crane_layout, settlement, wildlife_and_loot, arena_and_events, readable_strikes]:
		var error: String = check.call(model)
		if not error.is_empty():
			printerr("FAIL: ", error)
			quit(1)
			return
	var traffic_world := Sim.new()
	traffic_world.load_map(world)
	var arrival_world := Sim.new()
	arrival_world.load_map(world)
	var crane_world := Sim.new()
	crane_world.load_map(world)
	var black_arrival_world := Sim.new()
	black_arrival_world.load_map(world)
	var defence_world := Sim.new()
	defence_world.load_map(world)
	var hunting_world := Sim.new()
	hunting_world.load_map(world)
	var detour_world := Sim.new()
	detour_world.load_map(world)
	for failure in [gate_traffic(traffic_world), white_crane_arrival_traffic(arrival_world), pedestrian_collision(model), black_crane_arrivals(black_arrival_world), black_crane_gate(crane_world), guard_defence(defence_world), resident_hunting(hunting_world), pedestrian_detour(detour_world)]:
		if not failure.is_empty():
			printerr("FAIL: ", failure)
			quit(1)
			return
	print("PASS: regional economy, combat qi, knowledge rewards, target inspection, remains, gate traffic and save compatibility")
	quit()

func fox_packs(model: Sim) -> String:
	var area := Rect2(0, 0, 100000, 100000)
	var snapshot := model.save_state()
	var fox_dens: Array = snapshot.region.wildlife.dens.filter(func(den: Dictionary) -> bool: return den.kind == "fox")
	if fox_dens.size() != 4 or snapshot.region.wildlife.dens.size() != 18:
		return "Region 17 must start with four fox dens and fourteen wolf and bear dens."
	for den: Dictionary in fox_dens:
		var pack: Array = snapshot.region.wildlife.beasts.filter(func(beast: Dictionary) -> bool: return beast.den_id == den.id)
		if pack.size() != 5 or pack.filter(func(beast: Dictionary) -> bool: return beast.rank == 11).size() != 1:
			return "Each new fox den needs four ordinary foxes and one Foundation Establishment fox."
		var leader: Dictionary = pack.front()
		if leader.id != den.leader_id or leader.rank != 11 or leader.qi <= 0.0:
			return "The founding fox must lead its pack and have qi from the start."
	var legacy := snapshot.duplicate(true)
	var old_animals: Dictionary = legacy.region.wildlife
	old_animals.version = 1
	old_animals.dens = old_animals.dens.slice(0, 10)
	old_animals.beasts = old_animals.beasts.slice(0, 50)
	old_animals.next_den = 10
	old_animals.next_beast = 50
	for den: Dictionary in old_animals.dens:
		den.erase("leader_id")
	for beast: Dictionary in old_animals.beasts:
		beast.erase("starting_rank")
	old_animals.beasts[0].hp = 23.0
	legacy.beast_materials = PackedInt32Array([0, 0, 0, 0, 2])
	legacy.region.society.people[0].beast_materials = PackedInt32Array([0, 1, 0, 0, 1])
	var wolf_corpse := model.society.add_remains(Vector2(24672, 85661), "Волк", 0, PackedInt32Array([0, 0, 0]),
		PackedInt32Array([0, 0]), PackedInt32Array([0, 0, 0, 0]), PackedInt32Array([0, 0, 0, 0]))
	wolf_corpse.species = "wolf"
	wolf_corpse.beast_materials = PackedInt32Array([1, 1, 0, 0, 0])
	legacy.region.society.remains = model.society.save_state().remains
	if not model.restore_state(legacy):
		return "Old saves must load with wildlife, backpack, resident, and ground loot intact."
	var upgraded := model.save_state()
	if upgraded.region.wildlife.dens.size() != 12 or upgraded.region.wildlife.beasts.size() != 60 or model.wildlife.visible_beast(0).hp != 23.0:
		return "Legacy loading must preserve existing packs without adding the new dens."
	if model.beast_materials[BeastLoot.Item.CORE] != 2 or model.society.all_people[0].beast_materials[BeastLoot.Item.WOLF_FANG] != 1 or model.society.remains[0].beast_materials[BeastLoot.Item.WOLF_HIDE] != 1:
		return "Expanding the material catalog must preserve the contents of all legacy inventories."
	if not model.restore_state(upgraded) or model.save_state().region.wildlife != upgraded.region.wildlife:
		return "Saving and reopening a migrated game must preserve wildlife without adding fox dens again."
	model.wildlife.advance(0.0, 30)
	var den: Dictionary = upgraded.region.wildlife.dens.filter(func(entry: Dictionary) -> bool: return entry.kind == "fox").front()
	var founder := model.wildlife.visible_beast(den.leader_id)
	if founder.rank != 12:
		return "A founding fox must retain its advantage when age-based cultivation advances."
	var older_packmate := model.wildlife.visible_beast(founder.id + 1)
	var stronger_packmate := model.wildlife.visible_beast(founder.id + 2)
	var tied_packmate := model.wildlife.visible_beast(founder.id + 3)
	stronger_packmate.rank = 4
	tied_packmate.rank = 4
	if not model.wildlife.strike_target("fox", founder.id, 100000.0, 30):
		return "Foxes must be valid combat targets."
	var leaders := model.wildlife.markers(area).filter(func(entry: Dictionary) -> bool: return entry.type == "fox" and entry.get("is_leader", false))
	if leaders.size() != 2 or not leaders.any(func(entry: Dictionary) -> bool: return entry.id == stronger_packmate.id and entry.label.contains("Вожак")):
		return "The strongest surviving fox must take over, with lower beast ID breaking equal-rank ties within the pack."
	if model.wildlife.visible_beast(founder.id) != null or not model.restore_state(model.save_state()):
		return "A defeated founder and its replacement must round-trip with the fox corpse."
	if not model.wildlife.markers(area).any(func(entry: Dictionary) -> bool: return entry.id == stronger_packmate.id and entry.get("is_leader", false)):
		return "The successor must still lead after restoring a save."
	var corpse: Dictionary = model.society.remains.back()
	if corpse.beast_materials[BeastLoot.Item.CORE] != 0 or BeastLoot.drops("fox", 21)[BeastLoot.Item.CORE] != 1:
		return "Foxes must follow the beast-core rule at Core Formation."
	model.hero_point = corpse.point
	if corpse.species != "fox" or not model.interact_region() or not model.hero_notice.contains("Шкура лисицы") or not model.hero_notice.contains("Клык лисицы"):
		return "Fox carcasses must keep their species and provide fox trophies."
	if not model.wildlife.strike_target("fox", stronger_packmate.id, 100000.0, 30) or not model.wildlife.strike_target("fox", tied_packmate.id, 100000.0, 30):
		return "Successors must be valid combat targets after reload."
	if not model.wildlife.markers(area).any(func(entry: Dictionary) -> bool: return entry.id == older_packmate.id and entry.get("is_leader", false)):
		return "Successive deaths must promote the strongest remaining pack member."
	return ""

func resident_ground_loot(model: Sim) -> String:
	var society := model.society
	var empty_techniques := PackedInt32Array([0, 0, 0])
	var empty_pills := PackedInt32Array([0, 0])
	var empty_supplies := PackedInt32Array([0, 0, 0, 0])
	var worker := society.new_traveler(Vector2(24692, 85576))
	worker.home_city = 0
	worker.task = &"gather"
	worker.silver = 0
	worker.path = PackedVector2Array([worker.point + Vector2.UP * 5.0])
	society.add_person(worker)
	var competing_worker := society.new_traveler(worker.point + Vector2.LEFT)
	competing_worker.silver = 0
	society.add_person(competing_worker)
	var corpse := society.add_remains(worker.point + Vector2.RIGHT, "Попутчик", 17,
		PackedInt32Array([1, 0, 0]), PackedInt32Array([1, 0]), PackedInt32Array([0, 1, 0, 0]), PackedInt32Array([0, 0, 1, 0]))
	corpse.beast_materials[BeastLoot.Item.WOLF_HIDE] = 2
	var guard := society.new_traveler(Vector2(24680, 85616))
	guard.home_city = 0
	guard.paid_guard = true
	guard.silver = 0
	guard.path = PackedVector2Array([guard.point + Vector2.UP])
	society.add_person(guard)
	var bag := society.add_remains(guard.point + Vector2.RIGHT, "Потерянный мешок", 30, empty_techniques, empty_pills, empty_supplies, empty_supplies)
	bag.bag = true
	var leader := society.new_traveler(Vector2(24792, 85352))
	var partner := society.new_traveler(leader.point + Vector2.LEFT * 4.5)
	for bandit in [leader, partner]:
		bandit.silver = 0
		society.add_person(bandit)
	var band := {"name": "Проверка раздела", "camp": leader.point, "members": [], "raid_city": -1, "last_raid": 0.0, "split_rule": 0}
	society.bands.append(band)
	society.add_bandit(leader, band)
	society.add_bandit(partner, band)
	bag = society.add_remains(leader.point + Vector2.RIGHT, "Добыча у дороги", 60, empty_techniques, empty_pills, empty_supplies, empty_supplies)
	bag.bag = true
	var by_wall := society.new_traveler(Town.GATE + Vector2(10.0, -1.2))
	by_wall.home_city = 0
	by_wall.silver = 0
	society.add_person(by_wall)
	bag = society.add_remains(Town.GATE + Vector2(10.0, 1.2), "Мешок за стеной", 99, empty_techniques, empty_pills, empty_supplies, empty_supplies)
	bag.bag = true
	var work_path := worker.path.duplicate()
	model.advance(0.0)
	if worker.silver != 17 or competing_worker.silver != 0 or worker.scrolls[0] != 1 or worker.breakthrough_pills[0] != 1 \
			or worker.medicines[1] != 1 or worker.herbs[2] != 1 or worker.beast_materials[BeastLoot.Item.WOLF_HIDE] != 2:
		return "An eligible worker must collect every item exactly once when several people pass a corpse."
	if society.has_loot(corpse) or worker.task != &"gather" or worker.path != work_path:
		return "Collecting the contents of a corpse must preserve the worker's route and leave an empty corpse."
	if guard.silver != 30 or not guard.paid_guard:
		return "An on-duty guard must be able to pick up a nearby bag and stay on staff."
	if leader.silver != 30 or partner.silver != 30:
		return "A bandit must share discovered silver using the gang's existing split rule."
	if society.remains.size() != 2 or by_wall.silver != 0 or not society.has_loot(bag):
		return "Collected bags must disappear and the bag across the wall must remain."
	return ""

func pedestrian_collision(model: Sim) -> String:
	var society := model.society
	var point := Vector2(24692, 85576)
	var walker := society.new_traveler(point)
	var obstacle := society.new_traveler(point + Vector2.RIGHT)
	society.add_person(walker)
	society.add_person(obstacle)
	society.index_gate_traffic()
	var beyond := point + Vector2.RIGHT * 2.0
	if society.gate_step(walker, beyond, 2.0) == beyond:
		return "An NPC must not walk through a living pedestrian outside the gate zone."
	model.hero_point = point
	if not model.has_method("hero_can_walk_past_bodies") or bool(model.call("hero_can_walk_past_bodies", point, beyond)):
		return "The hero must not walk through a living pedestrian."
	society.damage_person(obstacle, 100000.0)
	if not bool(model.call("hero_can_walk_past_bodies", point, beyond)):
		return "A corpse must not block walking."
	society.damage_person(walker, 100000.0)
	return ""

func pedestrian_detour(model: Sim) -> String:
	var society := model.society
	var origin := Vector2(24692, 85576)
	var destination := origin + Vector2.RIGHT * 6.0
	var walker := society.new_traveler(origin)
	walker.task = &"gather"
	walker.path = PackedVector2Array([destination])
	society.add_person(walker)
	var walker_id := society.all_people.find(walker)
	for angle in [-PI * 0.5, -PI * 0.25, 0.0, PI * 0.25, PI * 0.5]:
		society.add_person(society.new_traveler(origin + Vector2.from_angle(angle) * 0.68))
	society.index_gate_traffic()
	var resumed := false
	for tick in 320:
		society.now += 0.1
		var before := walker.point
		society.move_person(walker, 0.1)
		if walker.point.distance_to(before) > 0.13:
			return "An NPC must walk around the jam without teleporting."
		if walker.task != &"gather" or (not walker.path.is_empty() and walker.path[-1] != destination):
			return "A local walk around a jam must preserve the task and its destination."
		if not resumed and walker.point.x < origin.x - 0.8:
			if not model.restore_state(model.save_state()):
				return "Saving while walking around a jam must produce a valid save."
			society = model.society
			walker = society.all_people[walker_id]
			society.index_gate_traffic()
			resumed = true
	if not resumed or walker.point.distance_to(destination) > 0.06 or not walker.path.is_empty():
		return "An NPC blocked ahead must walk around the stationary crowd and resume its route."
	var stationary := society.all_people[walker_id + 3]
	society.move_person(stationary, 20.0)
	if stationary.point != origin + Vector2.RIGHT * 0.68:
		return "A standing NPC without a route must not be sent on a recovery walk."
	return ""

func white_crane_arrival_traffic(model: Sim) -> String:
	var society := model.society
	var gate: Vector2 = model.town.gates[0][0]
	var passengers := society.living.filter(func(person): return person.task == &"arrival")
	var exits := {}
	for passenger in passengers:
		var destination: Vector2 = passenger.path[-1]
		if destination.distance_to(gate) <= 10.0 or destination.y >= gate.y:
			return "A new passenger route must reach a clear point on the town side after the gate."
		exits[signf(destination.x - gate.x) if absf(destination.x - gate.x) > 4.0 else 0.0] = true
	if exits.size() < 3:
		return "New passengers must fan out after the south gate, including passengers continuing to Black Crane."
	var ids: Array[int] = []
	for i in 12:
		var slot := Vector2(float(i % 3) * 0.78, -2.0 - floorf(i / 3.0) * 1.32)
		var person := society.new_traveler(gate + slot)
		person.task = &"arrival"
		person.market_city = i % 2
		person.path = PackedVector2Array([gate + Vector2(2.0, -4.5), society.arrival_destination(person)])
		society.add_person(person)
		ids.append(society.all_people.find(person))
	var snapshot := model.save_state()
	snapshot.region.society.erase("white_gate_arrival_routes")
	if not model.restore_state(snapshot):
		return "An existing save with passengers stuck at the south gate must load."
	society = model.society
	for _frame in 450:
		society.index_gate_traffic()
		for id in ids:
			society.move_person(society.all_people[id], 0.05)
	for id in ids:
		var passenger := society.all_people[id]
		if passenger.point.distance_to(gate) <= 10.0 or passenger.point.y >= gate.y:
			return "The saved queue must actually walk out of the south gate area when play resumes."
		if passenger.home_city >= 0 or passenger.task != &"arrival":
			return "Rerouting must keep each passenger's status and let normal settlement finish."
	var guard_positions := [gate + Vector2(-Town.GUARD_POST_X, -Town.GUARD_POST_INSET),
		gate + Vector2(-Town.GUARD_POST_X, -Town.GUARD_POST_INSET - 1.14)]
	for index in guard_positions.size():
		var guard_name: String = ["Чжао Мин", "Хань Ши"][index]
		var guard := society.living.filter(func(p): return p.person_name == guard_name).front() as TownResident
		guard.point = guard_positions[index]
	var blocked := society.new_traveler(gate + Vector2(-3.55, -2.61))
	blocked.person_name = "Бай Хуа"
	blocked.task = &"arrival"
	blocked.market_city = 1
	blocked.leaving_south_gate = true
	blocked.path = PackedVector2Array([gate + Vector2(-20.0, -8.32)])
	society.add_person(blocked)
	if not model.restore_state(model.save_state()):
		return "An existing save with a passenger pinned between two posts must load."
	society = model.society
	blocked = society.all_people.back()
	society.index_gate_traffic()
	for _frame in 160:
		society.move_person(blocked, 0.125)
	if blocked.leaving_south_gate or blocked.point.distance_to(gate) <= 10.0 or blocked.market_city != 1:
		return "A saved Black Crane passenger pinned between two guards must clear the south gate."
	return ""

func breakthrough_effects(model: Sim) -> String:
	model.hero = Cultivation.new(10)
	model.hero.manual_levels[1] = 10
	model.hero.select_manual(1)
	model.hero.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	model.hero.failed_attempts = 5
	model.hero.pills[0] = 1
	model.break_through()
	if model.hero.rank != 10 or model.hero.pills[0] != 1:
		return "A breakthrough must gather qi before changing the realm and spending the pill."
	model.advance(0.55)
	if model.hero.rank != 10 or not model.restore_state(model.save_state()):
		return "The gathering phase and its unfinished attempt must survive a save round-trip."
	model.break_through()
	model.advance(0.60)
	if model.hero.rank != 11 or model.hero.pills[0] != 0:
		return "At the end of the gathering phase the same attempt must finish once."
	if not model.combat_visuals.any(func(cue): return cue.kind == &"breakthrough_success" and int(cue.amount) == 1):
		return "A successful breakthrough must flash in the color of the realm reached."
	model.hero = Cultivation.new(20)
	model.hero.manual_levels[2] = 20
	model.hero.select_manual(2)
	model.hero.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	model.hero.pills[1] = 1
	var fixture := RandomNumberGenerator.new()
	for seed in 16:
		fixture.seed = seed
		if fixture.randf() >= 0.5:
			model.rng.seed = seed
			break
	model.break_through()
	model.advance(1.15)
	if model.hero.rank != 20 or not model.combat_visuals.any(func(cue): return cue.kind == &"breakthrough_failed"):
		return "A failed attempt must disperse qi without the new-realm flash."
	return ""

func guard_defence(model: Sim) -> String:
	var society := model.society
	# Both combatants must stay mortal for the immediate hit and 100 HP assertions.
	# A random roadside manual can otherwise be picked up before the first strike.
	society.manual_sites.books.fill(-1)
	var gate: Vector2 = model.town.gates[1][0]
	var lookout := society.new_traveler(gate + Vector2(1.0, 3.0))
	var reserve := society.new_traveler(model.town.portals[1])
	for guard in [lookout, reserve]:
		guard.home_city = 1
		guard.paid_guard = true
		guard.office = &"guard"
		guard.role = "Стражник"
		society.add_person(guard)
	if not model.market.accept_job(1):
		return "The fixture must reserve the contract interrupted by the alarm."
	var raider := society.new_traveler(gate + Vector2(1.0, 4.5))
	raider.role = "Бандит"
	raider.task = &"outlaw"
	raider.faction = &"Проверка тревоги"
	society.add_person(raider)
	var band := {"members": [raider], "camp": raider.point, "raid_city": -1,
		"last_raid": 20.0, "split_rule": 0, "name": String(raider.faction)}
	society.bands.append(band)
	society.advance(0.0, 20.0, null)
	if raider.health() >= 100.0:
		return "A local guard must strike a bandit near the gate without waiting to be hit."
	if model.world_events.any(func(event: String): return event.contains("Тревога")):
		return "A lone bandit must not call every guard away from duty."
	for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT]:
		var attacker := society.new_traveler(society.forest_camp(1) + offset)
		attacker.cultivation = Cultivation.new(21)
		society.add_person(attacker)
		society.add_bandit(attacker, band)
	band.raid_city = 1
	reserve.task = &"deliver"
	reserve.contract_city = 1
	reserve.herbs = PackedInt32Array([2, 2, 2, 0])
	var old_goal := model.town.portals[1] + Vector2.LEFT * 10
	reserve.path = PackedVector2Array([old_goal])
	reserve.meditating = true
	var reserve_id := society.all_people.find(reserve)
	var reinforcements: Array[TownResident] = []
	for index in range(2, society.GUARD_LIMIT):
		var guard := society.new_traveler(model.town.portals[1] + Vector2(index - 6, 8))
		guard.home_city = 1
		guard.paid_guard = true
		guard.office = &"guard"
		guard.role = "Стражник"
		society.add_person(guard)
		reinforcements.append(guard)
	society.advance(0.0, 21.0, null)
	if not model.world_events.any(func(event: String): return event.contains("Тревога") and event.contains("Чёрного Журавля")):
		return "Raiders at the gate must raise a city alarm in the journal."
	if reserve.path.is_empty() or reserve.path[-1].distance_to(gate) > 10.0 or reserve.meditating or reserve.contract_city != 1:
		return "An alarm must send the city reserve to the gate and interrupt work without losing its contract."
	for guard in reinforcements:
		if not guard.guard_defending or guard.path.is_empty() or guard.path[-1].distance_to(gate) > 12.0:
			return "A full garrison must have places to gather near the threatened gate."
	if society.living.any(func(person: TownResident): return person.home_city == 0 and bool(person.get("guard_defending"))):
		return "The alarm must not pull away the other town's guards."
	if not model.restore_state(model.save_state()):
		return "An active siege and response must survive a save round-trip."
	society = model.society
	reserve = society.all_people[reserve_id]
	society.advance(0.0, 22.0, null)
	if reserve.path.is_empty() or model.world_events.filter(func(event: String): return event.contains("Тревога")).size() != 1:
		return "Reloading an active alarm must keep the reinforcements en route without repeating the warning."
	society.bands[0].raid_city = -1
	society.advance(0.0, 23.0, null)
	if bool(reserve.get("guard_defending")) or reserve.contract_city != 1:
		return "The raid's end must leave the guard's contract available for the next break."
	if society.daily_watch_slot(reserve) >= 0:
		society.now += society.DAY
	reserve.point = society.office_holder(1, &"alchemist").point + Vector2.DOWN * 3.5
	reserve.path.clear()
	var wallet := reserve.silver
	society.guard_orders(reserve, 22.0)
	if reserve.contract_city >= 0 or reserve.silver <= wallet:
		return "Called guards must be able to finish their previous work during the next break."
	return ""

func black_crane_arrivals(model: Sim) -> String:
	var society := model.society
	var gate: Vector2 = model.town.gates[1][0]
	var arrivals: Array[TownResident] = []
	for index in 24:
		var point := gate + Vector2(0.65 * (index % 6 - 2), 14.8 + floorf(index / 6.0) * 1.15)
		var person := society.new_traveler(point)
		person.market_city = 1
		person.task = &"arrival"
		society.add_person(person)
		person.path = PackedVector2Array([gate + Vector2(0, 14.45), gate + Vector2(1.32, 3.2),
			gate + Vector2(1.32, 0), gate + Vector2(1.32, -3.2), model.town.portals[1], society.arrival_destination(person)])
		arrivals.append(person)
	var snapshot := model.save_state()
	snapshot.region.society.erase("black_crane_arrival_routes")
	if not model.restore_state(snapshot):
		return "An existing save with travelers outside Black Crane must load."
	society = model.society
	arrivals.assign(society.all_people.slice(-arrivals.size()))
	var districts := {}
	var settled := {}
	# Incoming travelers can share the gate with outgoing herb workers until the next work cycle.
	for _frame in ceili(DAY / 0.05):
		model.advance(0.05)
		for person in arrivals:
			if person.home_city != 1 or settled.has(person):
				continue
			settled[person] = true
			districts[signf(person.point.x - gate.x) if absf(person.point.x - gate.x) > 10.0 else 0.0] = true
		if settled.size() == arrivals.size():
			break
	for person in arrivals:
		if not settled.has(person):
			return "Travelers in the saved Black Crane queue must walk through the gate and reach a district. %s at %s, remaining %s." % [person.person_name, person.point - gate, person.path.slice(person.path_index)]
	if districts.size() < 3:
		return "Black Crane arrivals must disperse west, east and through the center."
	return ""

func black_crane_gate(model: Sim) -> String:
	var society := model.society
	var gate: Vector2 = model.town.gates[1][0]
	# Snapshot of a packed approach, with travelers assigned to lanes across one another.
	var approach := [
		Vector3(0.29, 2.97, 1.32), Vector3(-0.08, 4.08, 2.16),
		Vector3(1.60, 2.98, 0.48), Vector3(1.84, 5.59, 2.16),
		Vector3(1.69, 4.30, 0.48), Vector3(2.28, 3.36, 1.32),
		Vector3(0.35, 5.14, 0.48), Vector3(1.03, 4.77, 1.32),
		Vector3(0.95, 3.44, 2.16), Vector3(2.36, 4.69, 0.48),
	]
	var travelers: Array[TownResident] = []
	for sample in approach:
		var person := society.new_traveler(gate + Vector2(sample.x, sample.y))
		society.add_person(person)
		travelers.append(person)
		var lane := gate + Vector2(sample.z, 0.0)
		person.path = PackedVector2Array([lane + Vector2(0, 3.2), lane, lane - Vector2(0, 3.2), gate + Vector2(sample.z, -9.0)])
	for _frame in 480:
		society.index_gate_traffic()
		for person in travelers:
			society.move_person(person, 0.05)
	if travelers.any(func(person: TownResident) -> bool: return person.point.y >= gate.y - 0.5):
		return "A jammed approach with conflicting lane assignments must clear the Black Crane gate."
	var raider := society.new_traveler(gate + Vector2(1.0, 4.0))
	raider.role = "Бандит"
	society.add_person(raider)
	var raid := {"members": [raider], "camp": raider.point, "raid_city": 1,
		"last_raid": society.now, "split_rule": 0, "name": "Проверка штурма"}
	model.hero_point = gate + Vector2(1.0, 5.0)
	society.act_for_raider(raider, raid, model.combat_status())
	if not model.pending_strikes.has(raider):
		return "Raiders must be able to start an attack on the hero outside the gate."
	var resources := model.hero.hp + model.hero.qi
	model.elapsed += Sim.STRIKE_WINDUP + 0.01
	model.resolve_resident_strikes()
	if model.hero.hp + model.hero.qi >= resources:
		return "The outdoor attack during a raid must resolve normally."
	raider.point = gate + Vector2(4.5, 1.0)
	model.hero_point = gate + Vector2(4.5, -1.0)
	society.act_for_raider(raider, raid, model.combat_status())
	if model.pending_strikes.has(raider):
		return "A raider must not start a melee attack through the closed part of the wall."
	var recruit := society.new_traveler(model.town.portals[1] + Vector2(9.0, 5.0))
	recruit.home_city = 1
	recruit.market_city = 1
	recruit.silver = 0
	society.add_person(recruit)
	var white_funds := society.treasuries[0]
	var black_funds := society.treasuries[1]
	var after_wage := society.treasuries.duplicate()
	after_wage[1] -= society.GUARD_WAGE
	society.decide(recruit, 0, 12.0)
	if not recruit.paid_guard or recruit.faction != &"Город Чёрного Журавля":
		return "Black Crane must be able to recruit a mortal for gate duty."
	if society.treasuries != after_wage or recruit.silver != society.GUARD_WAGE:
		return "A Black Crane recruit's first wage must come from the Black Crane treasury."
	society.pay_guards(1)
	if recruit.silver != society.GUARD_WAGE * 2 or society.treasuries[1] != black_funds - society.GUARD_WAGE * 2:
		return "After enrollment the Black Crane treasury must continue paying its own guard's wages."
	society.treasuries[1] = 0
	society.pay_guards(1)
	if recruit.paid_guard or society.treasuries[0] != white_funds:
		return "An exhausted Black Crane treasury must release its own unpaid guards."
	return ""

func resident_hunting(model: Sim) -> String:
	var society := model.society
	var wolf := model.wildlife.markers(Rect2(0, 0, 100000, 100000)).filter(
		func(entry: Dictionary) -> bool: return entry.type == "wolf" and model.town.city_at(entry.point) < 0
	).front() as Dictionary
	var beast := model.wildlife.visible_beast(wolf.id)
	beast.rank = 21
	var hunter := society.new_traveler(beast.point + Vector2.UP * 1.9)
	hunter.home_city = 1
	hunter.cultivation = Cultivation.new(23)
	society.add_person(hunter)
	var hunter_index := society.all_people.find(hunter)
	var wallet := hunter.silver
	model.market.funds[1] = 0
	society.treasuries[1] = 0
	society.decide(hunter, 0, 12.0)
	if hunter.task != &"hunt":
		return "An eligible resident without herb work must be able to pick a beast and go hunting."
	if not model.restore_state(model.save_state()):
		return "A game saved during a hunt must load."
	society = model.society
	hunter = society.all_people[hunter_index]
	society.decide(hunter, 0, 12.0)
	model.elapsed += 0.9
	model.resolve_resident_strikes()
	model.elapsed += 0.6
	model.resolve_resident_strikes()
	society.now = model.elapsed
	society.decide(hunter, 0, 12.0)
	var hunted := PackedInt32Array([1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	if model.wildlife.visible_beast(wolf.id) != null or hunter.get("beast_materials") != hunted:
		return "A hunter must kill the animal and take its hide, fang and core from the corpse."
	if hunter.cultivation.ability_progress(Cultivation.WATER_ATTACK) <= 0.0:
		return "A hunter must gain attack mastery by landing a spell on a wild animal."
	if society.has_loot(society.remains.back()):
		return "The same animal loot cannot also be collected by the hero."
	var keeper := society.trading_post_keeper(1)
	hunter.path.clear()
	hunter.point = keeper.point + Vector2.DOWN * 3.0
	society.decide(hunter, 0, 12.0)
	if hunter.silver != wallet + 65 or hunter.get("beast_materials") != PackedInt32Array([0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]):
		return "The trading post must buy the hide and fang at the usual prices and leave the core for the alchemist."
	# Check delivery along the road when the hunter has traveled back to White Crane.
	hunter.point = society.trading_post_keeper(0).point + Vector2.DOWN * 3.0
	society.decide(hunter, 0, 12.0)
	if hunter.path.size() < model.town.intercity_road.size():
		return "An NPC carrying a core from town must follow the intercity road to the alchemist."
	var alchemist := society.office_holder(1, &"alchemist")
	for _step in ceili(model.town.freight_distances[1] / (5 * hunter.walking_speed())) + 120:
		society.move_person(hunter, 5.0)
		if hunter.path.is_empty():
			break
	if hunter.point.distance_to(alchemist.point + Vector2.DOWN * 3.0) > 2.5:
		return "A hunter must be able to walk all the way along the intercity route to the alchemist."
	society.decide(hunter, 0, 12.0)
	if hunter.get("beast_materials") != BeastLoot.empty() or model.market.get("beast_core_stock") != 1:
		return "Core deliveries must transfer the actual item into the alchemist's stock."
	if model.market.find_offer(1, &"pill_1").stock != 0:
		return "An alchemist with a core must wait for a rare lotus."
	if not model.restore_state(model.save_state()) or model.market.get("beast_core_stock") != 1:
		return "Stored beast cores must survive a save round-trip."
	model.market.funds[1] = 2000
	# Guarantee the successful retail branch after the hunter's delivery.
	model.market.artisans[1].alchemy.skill = 100
	if not model.market.accept_job(1, Market.Job.LOTUS) or model.market.deliver(1, PackedInt32Array([0, 0, 0, 1]), Market.Job.LOTUS) == 0:
		return "Herb deliveries must supply the lotus after a core delivery."
	if model.market.find_offer(1, &"pill_1").stock != 1 or model.market.get("beast_core_stock") != 0 or model.market.herb_stock[1][Market.CORE_LOTUS] != 0:
		return "The retail pill must use one delivered core and one lotus."
	return ""

func black_crane_layout(model: Sim) -> String:
	var town := model.town
	var arena := town.arenas[1].grow(1.0)
	var statue := town.statues[1]
	var portal := town.portals[1]
	var radius: float = town.STATUE_RADIUS
	var arena_nearest := statue.clamp(arena.position, arena.end)
	if statue.distance_to(arena_nearest) <= radius or statue.distance_to(portal) <= radius + Sim.REACH:
		return "The Black Crane meditation radius must stay clear of both the arena and the portal."
	if portal.distance_to(portal.clamp(arena.position, arena.end)) <= Sim.REACH:
		return "The Black Crane portal must stay clear of the duel area."
	for index in range(town.BLACK_TAVERN, town.buildings.size()):
		var footprint: Rect2 = town.buildings[index].footprint
		if arena.intersects(footprint) or statue.distance_to(statue.clamp(footprint.position, footprint.end)) <= radius:
			return "Buildings must stay clear of the Black Crane arena and meditation area."
		for other in range(index + 1, town.buildings.size()):
			if footprint.grow(0.5).intersects(town.buildings[other].footprint):
				return "The Black Crane buildings must have separate footprints."
	var lord := model.society.office_holder(1, &"lord")
	lord.point = town.portals[1] + Vector2(-15, 27.3)
	var old := model.save_state()
	old.erase("black_crane_layout")
	if not model.restore_state(old) or model.town.building_at(model.society.office_holder(1, &"lord").point, 0.0) != town.BLACK_LORD_HOUSE:
		return "An existing save must relocate the Black Crane lord to his new building."
	return ""

func bandit_ambush_and_cultivation(model: Sim) -> String:
	var society := model.society
	society.now = Sim.SECONDS_PER_DAY * 0.5
	var camp := Vector2(24702, 85475)
	var merchant := society.new_traveler(camp + Vector2.UP * 1.5)
	merchant.task = &"merchant"
	society.add_person(merchant)
	var band := {"name": "Тестовая засада", "camp": camp, "members": [], "raid_city": -1, "last_raid": -Sim.SECONDS_PER_DAY, "split_rule": 0}
	society.bands.append(band)
	for offset: Vector2 in [Vector2.ZERO, Vector2.LEFT]:
		var bandit := society.new_traveler(camp + offset)
		society.add_person(bandit)
		society.add_bandit(bandit, band)
	var health := merchant.health()
	society.act_for_bands()
	if merchant.health() != health:
		return "Two bandits must wait for a third before ambushing a merchant."
	var third := society.new_traveler(camp + Vector2.RIGHT)
	society.add_person(third)
	society.add_bandit(third, band)
	third.mortal_health = 1.0
	society.act_for_bands()
	if merchant.health() != health:
		return "A critically wounded bandit must not count as a third attacker."
	third.mortal_health = TownResident.MORTAL_MAX_HP
	merchant.cultivation = Cultivation.new(25)
	var qi := merchant.cultivation.qi
	society.act_for_bands()
	if merchant.cultivation.qi != qi:
		return "Three ordinary bandits must still avoid a vastly stronger cultivator."
	merchant.cultivation = null
	society.act_for_bands()
	if merchant.health() >= health - 10.0:
		return "Three ready bandits must ambush the same merchant together."
	merchant.task = &"idle"
	third.scrolls[0] = 1
	model.elapsed = Sim.SECONDS_PER_DAY * 0.96
	society.now = model.elapsed
	society.act_for_bands()
	if third.scrolls[0] != 0 or third.cultivation == null or not third.meditating:
		return "A bandit at camp must study a looted manual and meditate at night."
	third.cultivation.qi = 1.0
	var progress := third.cultivation.manual_progress[0]
	model.advance(1.0)
	if third.cultivation.qi <= 1.0 or third.cultivation.manual_progress[0] <= progress:
		return "Meditation at the camp must restore qi and advance the bandit's manual."
	return ""

func bandit_raid_and_retreat(model: Sim) -> String:
	var society := model.society
	model.elapsed = 12.5 * Sim.SECONDS_PER_DAY
	society.now = model.elapsed
	var camp := society.forest_camp(1)
	var gate: Vector2 = model.town.gates[1][0]
	var band := {"name": "Тестовый штурм", "camp": camp, "members": [], "raid_city": -1, "last_raid": 0.0, "split_rule": 0}
	society.bands.append(band)
	for index in 8:
		var bandit := society.new_traveler(gate + Vector2(index % 4 - 1.5, 6.0 + index * 0.6))
		bandit.cultivation = Cultivation.new(1)
		society.add_person(bandit)
		society.add_bandit(bandit, band)
	var lord := society.office_holder(1, &"lord")
	society.act_for_bands()
	if band.raid_city != -1:
		return "The Black Crane lord must deter an attack that could overcome the guards alone."
	lord.office = &""
	society.act_for_bands()
	if band.raid_city != 1:
		return "A band with a clear advantage must still be able to launch a raid."
	var started: float = band.last_raid
	for bandit: TownResident in band.members:
		bandit.cultivation.qi = 0.0
	society.act_for_bands()
	if band.raid_city != -1 or band.last_raid != started:
		return "Losing qi during a raid must trigger retreat without resetting its start timestamp."
	for bandit: TownResident in band.members:
		if bandit.task != &"raid_retreat" or bandit.path.is_empty() or bandit.path[-1].distance_to(camp) > 2.0:
			return "The entire band must receive a route back to its camp."
		bandit.cultivation.qi = bandit.cultivation.max_qi()
	society.act_for_bands()
	if band.members.any(func(bandit: TownResident) -> bool: return bandit.task != &"raid_retreat"):
		return "A retreat must remain in effect until the band has regrouped at camp."
	if not model.restore_state(model.save_state()) or model.society.bands[0].members[0].task != &"raid_retreat":
		return "Reloading must preserve an interrupted raid's retreat."
	return ""

func outdoor_combat(model: Sim) -> String:
	model.hero = Cultivation.new()
	var opponent := model.society.new_traveler(model.hero_point + Vector2.UP)
	opponent.role = "Бандит"
	opponent.begin_cultivation(0)
	model.society.add_person(opponent)
	var hp := model.hero.hp
	var qi := model.hero.qi
	model.queue_resident_strike(opponent, 35.0, 2.7)
	model.elapsed += 0.70
	model.resolve_resident_strikes()
	model.elapsed += 0.6
	model.resolve_resident_strikes()
	if model.hero.hp != hp or model.hero.qi >= qi:
		return "A bandit attack on a cultivator must go through qi first."
	if opponent.cultivation.ability_progress(0) <= 0.0:
		return "A bandit must gain attack mastery by landing a spell outside the arena."
	model.hero.qi = 1.0
	model.wildlife_hit_target(&"hero", 35.0, model.hero_point + Vector2.LEFT)
	if model.hero.qi != 0.0 or model.hero.hp >= hp or model.hero.hp <= 0.0:
		return "A wild animal's damage must spend the remaining qi and spill into health."
	var target := {"type": "person", "person": opponent}
	var opponent_hp := opponent.health()
	var opponent_qi := opponent.cultivation.qi
	model.region_damage(target, 35.0)
	if opponent.health() != opponent_hp or opponent.cultivation.qi >= opponent_qi:
		return "A cultivating bandit must have the same qi protection as the hero."
	model.region_damage(target, 100000.0)
	var after_bandit := model.hero.manual_progress[0]
	if opponent.alive or after_bandit <= 0.0 or not model.world_events.back().contains("познания"):
		return "A bandit defeated by the hero must award knowledge."
	model.region_damage(target, 100000.0)
	if model.hero.manual_progress[0] != after_bandit:
		return "A defeated target cannot award knowledge twice."
	var area := Rect2(0, 0, 100000, 100000)
	model.wildlife.advance(0.0, 30)
	var entry := model.wildlife.markers(area).filter(func(item): return item.type == "wolf").front() as Dictionary
	var beast := model.wildlife.visible_beast(entry.id)
	var beast_hp := beast.hp
	model.region_damage(entry, 20.0)
	if beast.hp != beast_hp:
		return "A cultivated wolf must spend qi before losing health."
	model.region_damage(entry, 100000.0)
	if model.wildlife.visible_beast(entry.id) != null or model.hero.manual_progress[0] <= after_bandit:
		return "A cultivated beast defeated by the hero must award knowledge."
	if not model.society.markers(area).any(func(item): return item.type == "corpse" and item.get("rank") == 1 and item.label == "Волк"):
		return "A fallen wolf must retain its visible identity and cultivation."
	var snapshot := model.save_state()
	if not model.restore_state(snapshot) or model.society.remains.size() != 2 or model.society.remains[1].species != "wolf":
		return "The defeated animals and their known cultivation must survive a save round-trip."
	var legacy := snapshot.duplicate(true)
	legacy.erase("beast_materials")
	legacy.region.society.remains[1].erase("beast_materials")
	if not model.restore_state(legacy):
		return "An older save with an animal corpse must still load."
	model.hero_point = model.society.remains[1].point
	if not model.interact_region() or not model.hero_notice.contains("Шкура волка") or not model.hero_notice.contains("Клык волка"):
		return "Searching a wolf carcass must transfer its hide and fang."
	if not model.restore_state(model.save_state()) or model.society.has_loot(model.society.remains[1]):
		return "Animal loot may only be collected once."
	if BeastLoot.drops("bear", 20)[BeastLoot.Item.CORE] != 0:
		return "A beast below Core Formation must not drop a core."
	var bear_entry := model.wildlife.markers(area).filter(func(item): return item.type == "bear").front() as Dictionary
	var bear := model.wildlife.visible_beast(bear_entry.id)
	bear.rank = 21
	model.hero_point = bear.point
	model.region_damage(bear_entry, 100000.0)
	model.society.now = model.society.remains.back().decays_at
	model.society.decay_remains()
	if not model.society.remains.back().bag:
		return "Uncollected animal loot must stay in a bag after the carcass decays."
	if not model.interact_region() or not model.hero_notice.contains("Шкура медведя") or not model.hero_notice.contains("Клык медведя") or not model.hero_notice.contains("Ядро зверя"):
		return "A Core Formation bear must drop a beast core in addition to its hide and fang."
	var collected := PackedInt32Array([1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0])
	if model.beast_materials != collected:
		return "The backpack must receive one of each beast material."
	model.receive_region_hit(100000.0, model.hero_point + Vector2.UP)
	if model.beast_materials != BeastLoot.empty() or model.society.remains.back().beast_materials != collected:
		return "Beast materials must remain recoverable from the hero's body."
	return ""

func cultivation_inspection() -> String:
	var target := {"label": "Линь Юэ", "type": "person", "rank": 3, "technique": "Закалка ци",
		"hp": 45.0, "max_hp": 100.0, "qi": 300.0, "max_qi": 1000.0}
	if not Inspection.lines_for(target, 3).has("Здоровье  45 / 100") or not Inspection.lines_for(target, 3).has("Ци  300 / 1000"):
		return "A peer must expose exact health and qi."
	target.rank = 8
	var partial := Inspection.lines_for(target, 3)
	if not partial.has("Здоровье  45%") or not partial.has("Ци  30%") or not partial.has(Cultivation.rank_title(8)):
		return "An opponent five levels higher must expose percentages and the exact level."
	target.rank = 9
	if Inspection.lines_for(target, 3) != PackedStringArray(["Линь Юэ", "Закалка ци"]):
		return "An opponent six levels higher in the same realm must show only their school."
	target.rank = 11
	if Inspection.lines_for(target, 10) != PackedStringArray(["Линь Юэ", Cultivation.STAGES[1]]):
		return "A whole realm higher must hide the inner level even at the boundary."
	target.rank = 21
	if Inspection.lines_for(target, 3) != PackedStringArray(["Линь Юэ"]):
		return "Two realms higher must hide cultivation details."
	target.type = "corpse"
	target.rank = 7
	if Inspection.lines_for(target, 3) != PackedStringArray(["Линь Юэ", "Погиб", Cultivation.rank_title(7)]):
		return "Corpses must expose the same eligible cultivation information without live resource values."
	return ""

func gate_traffic(model: Sim) -> String:
	for gates in model.town.gates:
		for center: Vector2 in gates:
			for y in range(-18, 19):
				for x in range(-12, 13):
					var offset := Vector2(x, y)
					var near := offset.length_squared() < Sim.Society.GATE_TRAFFIC_RADIUS ** 2
					if center == Town.GATE:
						near = near or (y >= 0 and y <= Sim.Society.SOUTH_GATE_APPROACH_DEPTH and absi(x) <= Sim.Society.SOUTH_GATE_APPROACH_HALF_WIDTH)
					if center == Town.NORTH_GATE:
						near = near or (y >= 0 and y <= 16 and absi(x) <= 8)
					if model.society.nearby_gate(center + offset) != (center if near else Vector2.INF):
						return "Gate index mismatch at %s" % (center + offset)
	var gate: Vector2 = model.town.gates[0][0]
	var passengers := model.society.living.filter(func(person): return person.task == &"arrival")
	var crossing := {}
	for person in passengers:
		for point: Vector2 in person.path:
			if absf(point.y - gate.y) < 0.02 and absf(point.x - gate.x) < 3.0:
				crossing[point] = true
	if crossing.size() < 2:
		return "A boat party must share the width of the gate instead of following the same line."
	var passed := {}
	for frame in 1050:
		model.society.advance(0.05, 20.0 + frame * 0.05, null)
		var in_opening := []
		for person in passengers:
			if person.point.y < gate.y - 0.40 and absf(person.point.x - gate.x) < 3.0:
				passed[person] = true
			if absf(person.point.y - gate.y) < 1.2 and absf(person.point.x - gate.x) < 3.0:
				for other in in_opening:
					if person.point.distance_to(other.point) < 0.60:
						return "People passing the gate must keep their spacing."
				in_opening.append(person)
	if passed.size() != passengers.size():
		return "Every ferry passenger must be able to get through the gate."
	var inbound := model.society.new_traveler(gate + Vector2(1.0, 4.0))
	var outbound := model.society.new_traveler(gate + Vector2(-1.0, -4.0))
	model.society.add_person(inbound)
	model.society.add_person(outbound)
	model.society.route_to(inbound, gate + Vector2(1.0, -4.0), 0)
	model.society.route_to(outbound, gate + Vector2(-1.0, 4.0), -1)
	for frame in 320:
		model.society.index_gate_traffic()
		model.society.move_person(inbound, 0.05)
		model.society.move_person(outbound, 0.05)
		if inbound.point.distance_to(outbound.point) < 0.6:
			return "People moving in opposite directions through a gate must pass without walking through each other."
	if inbound.point.y >= gate.y or outbound.point.y <= gate.y:
		return "The opposing lanes must let people pass through the same gate in both directions."
	var north: Vector2 = model.town.gates[0][1]
	var raider := model.society.new_traveler(north + Vector2(0, -6.0))
	raider.role = "Бандит"
	model.society.add_person(raider)
	var raid := {"members": [raider], "camp": raider.point, "raid_city": 0,
		"last_raid": model.society.now, "split_rule": 0, "name": "Тестовая шайка"}
	model.society.act_for_raider(raider, raid, model.combat_status())
	if raider.path.is_empty():
		return "A raider must plan an approach through the gate."
	var committed := raider.path.duplicate()
	model.society.move_person(raider, 0.75)
	model.society.act_for_raider(raider, raid, model.combat_status())
	if raider.path != committed:
		return "A raid approach must hold its route across subsequent decisions."
	var guard := model.society.living.filter(func(person): return person.paid_guard and person.role == "Стражник").front() as RefCounted
	if guard == null:
		return "The city must still have a guard."
	guard.path.clear()
	var post := model.society.guard_post(guard, 0)
	guard.point = post
	var shift := float(model.society.all_people.find(guard) % 3) * 8.0 + 1.0
	model.society.guard_orders(guard, shift)
	if not guard.path.is_empty() or absf(post.x - model.society.nearby_gate(post).x) <= 3.0:
		return "A guard at a side post must stay at the post without an extra route."
	inbound.point = gate + Vector2(0, 1.8)
	outbound.point = inbound.point
	var old := model.save_state()
	old.region.society.erase("gate_lanes")
	if not model.restore_state(old):
		return "A save from before gate lanes must still load."
	var restored_inbound := model.society.closest_person(gate, 4.0, func(person): return person.person_name == inbound.person_name)
	var restored_outbound := model.society.closest_person(gate, 4.0, func(person): return person.person_name == outbound.person_name)
	if restored_inbound == null or restored_outbound == null or restored_inbound.point.distance_to(restored_outbound.point) < 0.60:
		return "Overlapping NPCs at a gate must be separated in a migrated save."
	return ""

func readable_strikes(model: Sim) -> String:
	if not model.has_method("queue_resident_strike"):
		return "Resident attacks on the hero need a visible warning before damage."
	var attacker := model.society.new_traveler(model.hero_point + Vector2(1.0, 0))
	attacker.role = "Бандит"
	model.society.add_person(attacker)
	model.hero.hp = model.hero.max_hp()
	var before := model.hero.hp
	model.call("queue_resident_strike", attacker, 100000.0, 2.7)
	if model.hero.hp != before:
		return "A bandit attack must telegraph before damage."
	model.elapsed += 0.32
	model.call("resolve_resident_strikes")
	if model.hero.hp != 0.0 or not model.world_events.back().contains(attacker.person_name):
		return "The strike must resolve after the warning and identify the killer."
	return ""

func arena_and_events(model: Sim) -> String:
	var arena := model.town.arenas[0]
	var challenger := model.society.new_traveler(arena.get_center())
	challenger.home_city = 0
	challenger.begin_cultivation(0)
	model.society.add_person(challenger)
	model.hero_point = arena.get_center()
	if not model.try_duel() or model.duel_opponent != challenger or challenger.path.is_empty():
		return "A duel must send a free cultivator to a designated starting point."
	var start := challenger.path[-1]
	if not arena.has_point(start) or not arena.has_point(model.hero_point) or start.distance_to(model.hero_point) < 8.0:
		return "The two arena starting points must be at least eight metres apart."
	if model.hostile_to_hero(challenger):
		return "The arena opponent must be safe while walking to the starting mark."
	challenger.point = start
	challenger.path.clear()
	model.advance_duel()
	if not model.hostile_to_hero(challenger):
		return "The duel must start once both participants reach their marks."
	model.hero_point = start + Vector2(0, 3.0)
	model.advance_duel()
	if challenger.path.is_empty() or challenger.path[-1].distance_to(model.hero_point) <= 4.0:
		return "When crowded, an arena opponent must retreat to a valid point in the ring."
	model.hero = Cultivation.new()
	var previous_qi := model.hero.qi
	var previous_hp := model.hero.hp
	model.clear_combat_visuals()
	var caster_qi := challenger.cultivation.qi
	model.queue_resident_strike(challenger, 30.0, 9.5, true)
	var cast: Dictionary = model.combat_visuals.back()
	if cast.kind != &"npc_cast" or int(cast.amount) != 0 or challenger.cultivation.qi != caster_qi:
		return "A duelist must prepare the learned Qi Wave before paying for it."
	model.elapsed += 0.70
	model.resolve_resident_strikes()
	if not is_equal_approx(challenger.cultivation.qi, caster_qi - 22.0) or model.hero.qi != previous_qi \
			or not model.combat_visuals.any(func(cue): return cue.kind == &"npc_projectile" and int(cue.amount) == 0):
		return "Releasing Qi Wave must pay its qi cost and launch a projectile before impact."
	model.elapsed += 0.7
	model.resolve_resident_strikes()
	if not model.combat_visuals.any(func(cue): return cue.kind == &"npc_impact" and int(cue.amount) == 0) \
			or model.combat_visuals.any(func(cue): return cue.kind == &"pulse"):
		return "Qi Wave must resolve with its own impact instead of the legacy arena beam."
	if model.hero.qi >= previous_qi or model.hero.hp != previous_hp or challenger.cultivation.ability_progress(0) <= 0.0:
		return "A landed skill must train mastery and drain the opponent's qi before health."
	model.hero.qi = 1.0
	challenger.cultivation.qi = 1.0
	model.elapsed += 0.3
	model.resolve_resident_strikes()
	model.queue_resident_strike(challenger, 30.0, 9.5, true)
	if model.combat_visuals.back().kind != &"npc_projectile" or int(model.combat_visuals.back().amount) != -1:
		return "Without enough qi for a skill, a duelist must launch the shared basic attack."
	model.elapsed += 0.60
	model.resolve_resident_strikes()
	if model.hero.qi != 0.0 or model.hero.hp >= previous_hp or model.hero.hp <= 1.0 or challenger.cultivation.qi != 1.0:
		return "The basic attack must leave the caster's qi untouched and drain only excess damage from health."
	challenger.cultivation.qi = challenger.cultivation.max_qi()
	for technique: Vector2i in [Vector2i(1, Cultivation.ICE_NEEDLE), Vector2i(2, Cultivation.WATER_ATTACK)]:
		model.hero.hp = model.hero.max_hp()
		model.hero.qi = model.hero.max_qi()
		challenger.cultivation.learn_manual(technique.x)
		challenger.cultivation.select_manual(technique.x)
		model.queue_resident_strike(challenger, 0.0, 9.5, true)
		cast = model.combat_visuals.back()
		if cast.kind != &"npc_cast" or int(cast.amount) != technique.y:
			return "A spell telegraph must name the actual skill the NPC chose to cast."
		model.elapsed += 1.0
		model.resolve_resident_strikes()
		model.elapsed += 0.7
		model.resolve_resident_strikes()
	challenger.cultivation.select_manual(0)
	var qi_of_opponent := challenger.cultivation.qi
	var hp_of_opponent := challenger.health()
	model.region_damage({"type": "person", "person": challenger}, 30.0)
	if challenger.cultivation.qi >= qi_of_opponent or challenger.health() != hp_of_opponent:
		return "The opponent must benefit from the same qi protection as the hero."
	model.region_damage({"type": "person", "person": challenger}, 1000000.0)
	if not challenger.alive or challenger.health() != 1.0:
		return "A duel attack must stop at a single point of health."
	var experience := model.hero.manual_progress[0]
	model.advance_duel()
	if model.duel_opponent != null or model.hero.manual_progress[0] <= experience or not model.world_events.back().contains("познания"):
		return "A completed duel victory must award visible knowledge to the hero's active cultivation technique."
	var rewarded := model.hero.manual_progress[0]
	model.advance_duel()
	if model.hero.manual_progress[0] != rewarded:
		return "The same duel must not reward the hero twice."
	var alchemist := model.society.office_holder(0, &"alchemist")
	var buyer := model.society.new_traveler(alchemist.point + Vector2(0, 3.8))
	buyer.home_city = 0
	buyer.silver = 100
	buyer.task = &"idle"
	model.society.add_person(buyer)
	var previous_events := model.world_events_revision
	model.society.decide(buyer, 0, 8.0)
	# The new cultivator may also be hired by the watch in the same decision.
	var purchases := model.world_events.slice(maxi(0, model.world_events.size() - (model.world_events_revision - previous_events)))
	if buyer.cultivation == null or not purchases.any(func(event): return event.contains(buyer.person_name) and event.contains("Начало культивации")):
		return "A resident's purchase must start cultivation and be recorded."
	buyer.cultivation.rank = 10
	buyer.cultivation.manual_levels[1] = 10
	buyer.cultivation.select_manual(1)
	buyer.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	buyer.cultivation.failed_attempts = 5
	buyer.breakthrough_pills[0] = 1
	model.society.check_cultivation_progress(buyer, 10)
	if buyer.cultivation.rank != 10 or not buyer.cultivation.breaking_through():
		return "An NPC must visibly gather qi before breaking through."
	model.society.now += Cultivation.BREAKTHROUGH_GATHER_TIME
	model.society.finish_resident_breakthrough(buyer)
	if buyer.cultivation.rank != 11 or not model.world_events.back().contains("прорыв"):
		return "A resident who breaks through with a pill must appear in the journal."
	model.society.damage_person(challenger, 1000000.0, true)
	var events := model.world_events.duplicate()
	if not events is Array or events.is_empty() or not String(events.back()).contains(challenger.person_name):
		return "An actual resident death must appear in the world journal."
	var snapshot := model.save_state()
	if not model.restore_state(snapshot) or model.world_events != events:
		return "The world journal must persist through a save round-trip."
	snapshot.erase("world_events")
	if not model.restore_state(snapshot) or not model.world_events.is_empty():
		return "An older save must load with an empty journal."
	snapshot.world_events = ["День 2 · 11:28 — Линь Юэ · Ты победил в поединке."]
	if not model.restore_state(snapshot) or not model.world_events[0].contains("Начислено +10 познания"):
		return "A recorded victory without a reward must credit the sole known technique."
	var recovered := model.hero.manual_progress[0]
	if not model.restore_state(model.save_state()) or model.hero.manual_progress[0] != recovered:
		return "The legacy duel compensation must survive an exit without being credited again."
	return ""

func guard_rotation_and_barracks(model: Sim) -> String:
	var society := model.society
	var officer := society.living.filter(func(p): return p.person_name == "Хань Ши").front() as TownResident
	society.route_to(officer, Vector2(24692, 85616), 0)
	for _step in 145:
		society.index_gate_traffic()
		society.move_person(officer, 0.05)
	if officer.point.distance_to(Vector2(24692, 85616)) > 1.0:
		return "Han Shi must leave the barracks through its doorway before walking to his post."
	var nearest_post := society.guard_post(officer, 0)
	if society.gate_toward(0, nearest_post) != model.town.gates[0][0]:
		return "An open post in the next row at the south gate must take priority over a long walk to the north gate."
	var saved_plants := society.plants.duplicate()
	society.plants.assign([{"city": 0, "kind": 0, "ripe": true, "point": officer.point + Vector2(90, 0), "ready_on": 0}])
	society.guard_orders(officer, fposmod((society.all_people.find(officer) % 3) * 8.0 + 20.0, 24.0))
	society.plants.assign(saved_plants)
	if officer.contract_city >= 0:
		return "An off-duty guard must decline a herb trip too far to return before the next watch."
	for city in 2:
		var roster := society.living.filter(func(p): return p.paid_guard and p.home_city == city)
		while roster.size() < 8:
			var guard := society.new_traveler(model.town.portals[city])
			guard.home_city = city
			guard.market_city = city
			guard.paid_guard = true
			society.add_person(guard)
			roster.append(guard)
		var first_team := {}
		for offset in 2:
			society.now = DAY * (10 + offset)
			var posts := {}
			for guard in roster:
				guard.path.clear()
				society.guard_orders(guard, 6.0)
				var on_watch: bool = guard.activity == "На страже у ворот"
				if offset == 0:
					first_team[guard] = on_watch
				elif first_team[guard] == on_watch:
					return "A new game day must swap the watch and relief teams."
				if not on_watch:
					continue
				var post: Vector2 = guard.path[-1] if not guard.path.is_empty() else guard.point
				var gate: Vector2 = society.gate_toward(city, post)
				posts[Vector2(gate.y, signf(post.x - gate.x))] = true
				society.guard_orders(guard, 23.0)
				if guard.activity != "На страже у ворот":
					return "In a full garrison the same guards must cover the whole game day."
			if posts.size() != 4:
				return "A daily watch must assign guards to both sides of both gates."
	return ""

func black_crane_plaza(model: Sim) -> String:
	var society := model.society
	model.market.funds[1] = 0
	society.treasuries[1] = 0
	var waiting: Array[TownResident] = []
	for index in 9:
		var person := society.new_traveler(society.town.portals[1] + Vector2(13.0 + index % 3, 30.5 + floorf(index / 3.0)))
		person.home_city = 1
		person.market_city = 1
		person.task = &"idle"
		person.silver = 0
		society.add_person(person)
		waiting.append(person)
	society.index_gate_traffic()
	for person in waiting:
		society.decide(person, 0, 12.0)
	if waiting.filter(func(p): return not p.path.is_empty()).size() < 5:
		return "Unemployed townspeople who collect by the plaza must walk to separate open spots."
	var vendor := society.office_holder(1, &"alchemist")
	var counter := vendor.point + Vector2(0, 3.8)
	var buyer := society.new_traveler(counter + Vector2.DOWN * 2.0)
	buyer.home_city = 1
	buyer.market_city = 1
	buyer.task = &"idle"
	buyer.silver = 100
	buyer.activity = "Идёт за мануалом к алхимику"
	buyer.path = PackedVector2Array([counter + Vector2(0, 2.3), counter])
	society.add_person(buyer)
	society.index_gate_traffic()
	society.move_person(buyer, 0.05)
	society.decide(buyer, 0, 12.0)
	if buyer.cultivation == null:
		return "A buyer already within counter range must buy the manual even if an intermediate waypoint is obstructed."
	return ""

func guard_cultivation_schedule(model: Sim) -> String:
	var society := model.society
	var gate: Vector2 = model.town.gates[1][1]
	var guard := society.new_traveler(gate + Vector2(4.12, 2.04))
	guard.home_city = 1
	guard.market_city = 1
	guard.paid_guard = true
	guard.begin_cultivation(0)
	society.add_person(guard)
	var start := float(society.all_people.find(guard) % 3) * 8.0
	var practice_hour := fposmod(start + 16.0 - 16.25 * 24.0 / DAY, 24.0)
	model.market.funds[1] = 0
	society.index_gate_traffic()
	society.guard_orders(guard, practice_hour)
	for _step in 140:
		society.index_gate_traffic()
		society.move_person(guard, 0.05)
		society.decide(guard, 0, practice_hour)
	if not guard.meditating or guard.point.distance_to(gate) > 12.0 or model.town.terrain_bonus(guard.point) != 0.0:
		return "A guard at the north gate must be able to meditate locally when the walk to the statue exceeds the practice window."
	var seat := model.town.cultivation_seat(1, society.all_people.find(guard))
	guard.activity = "Идёт к статуе журавля"
	society.route_to(guard, seat, 1)
	var rest_hour := fposmod(start + 17.0, 24.0)
	society.decide(guard, 0, rest_hour)
	if not guard.path.is_empty() or guard.meditating or guard.activity != "Отдыхает":
		return "A saved walk to the statue must stop when the scheduled practice window ends."
	guard.point = seat
	society.index_gate_traffic()
	society.guard_orders(guard, practice_hour)
	if not guard.meditating or model.town.terrain_bonus(guard.point) <= 0.0:
		return "A guard already near the statue must still be able to practice with the statue bonus."
	return ""

func black_lord_schedule(model: Sim) -> String:
	var lord := model.society.office_holder(1, &"lord")
	if lord.practice_hours != Vector2(21, 4):
		return "Mo Yun must meditate from 21:00 through 04:00 in a new world."
	var legacy := model.save_state()
	for person in legacy.region.society.people:
		if person.person_name == lord.person_name:
			person.practice_hours = Vector2.ZERO
	if not model.restore_state(legacy):
		return "A legacy save with no schedule for Mo Yun must still load."
	lord = model.society.office_holder(1, &"lord")
	model.elapsed = DAY * 22.0 / 24.0
	var index := lord.cultivation.active_manual
	var before := lord.cultivation.manual_progress[index]
	model.advance(1.0)
	if not lord.meditating or lord.cultivation.manual_progress[index] <= before:
		return "Mo Yun must gain knowledge during the new schedule after loading a legacy save."
	return ""

func guard_foundation_pills(model: Sim) -> String:
	var society := model.society
	var counter := society.office_holder(1, &"alchemist").point + Vector2.DOWN * 3.8
	var guard := society.new_traveler(counter + Vector2.DOWN * 6.0)
	guard.home_city = 1
	guard.paid_guard = true
	guard.managed = true
	guard.cultivation = Cultivation.new(10)
	guard.cultivation.manual_levels[1] = 10
	guard.cultivation.select_manual(1)
	guard.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	guard.silver = 1000
	society.add_person(guard)
	var shift_start := float(society.all_people.find(guard) % 3) * 8.0
	var stock := model.market.stock[1][Market.Item.FOUNDATION_PILL]
	society.guard_orders(guard, fposmod(shift_start + 2.0, 24.0))
	if guard.activity != "На страже у ворот" or guard.silver != 1000:
		return "A ready guard must not leave an assigned watch to buy a pill."
	var off_duty := fposmod(shift_start + 12.0, 24.0)
	society.guard_orders(guard, off_duty)
	if guard.path.is_empty() or guard.path[-1].distance_to(counter) > 0.01 or guard.silver != 1000:
		return "A ready off-duty guard must walk to the alchemist before spending silver."
	if not model.restore_state(model.save_state()):
		return "A guard's trip to buy a breakthrough pill must survive a restart."
	society = model.society
	guard = society.all_people.back()
	guard.point = counter + Vector2.DOWN
	society.decide(guard, 0, off_duty)
	if guard.silver != 0 or guard.breakthrough_pills[0] != 1 or model.market.stock[1][Market.Item.FOUNDATION_PILL] != stock - 1:
		return "The purchase must transfer one pill, debit the guard and consume market stock."
	if society.shop_tax_total[1] != 150:
		return "A guard's purchase must pay the normal alchemist sales tax."
	society.check_cultivation_progress(guard, 10)
	if not guard.cultivation.breaking_through() or guard.breakthrough_pills[0] != 0:
		return "The guard's existing breakthrough routine must use the purchased pill."
	var white := society.living.filter(func(p): return p.person_name == "Хань Ши").front() as TownResident
	white.managed = true
	white.cultivation = Cultivation.new(10)
	white.cultivation.manual_levels[1] = 10
	white.cultivation.select_manual(1)
	white.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	white.silver = 999
	shift_start = float(society.all_people.find(white) % 3) * 8.0
	off_duty = fposmod(shift_start + 12.0, 24.0)
	model.market.stock[1][Market.Item.FOUNDATION_PILL] = 1
	society.guard_orders(white, off_duty)
	if not white.path.is_empty() and white.path[-1].distance_to(counter) < 0.01:
		return "A guard with insufficient personal silver must not travel to buy a pill."
	white.silver = 1000
	society.guard_orders(white, off_duty)
	if white.path.is_empty() or white.path[-1].distance_to(counter) > 0.01 or white.path.size() <= model.town.intercity_road.size():
		return "A ready guard of White Crane must take the intercity road to the stocked alchemist."
	society.index_gate_traffic()
	for _step in 80:
		society.move_person(white, 0.125)
	if model.town.building_at(white.point, 0.0) == Town.BARRACKS:
		return "The cross-city shop trip must take a guard through the barracks doorway."
	white.point = counter + Vector2.DOWN
	society.decide(white, 0, off_duty)
	if white.breakthrough_pills[0] != 1 or white.home_city != 0 or white.path.is_empty() or model.town.city_at(white.path[-1]) != 0:
		return "A visiting guard must return to the home city after buying the pill."
	return ""

func knowledge_rate(model: Sim) -> String:
	model.hero = Cultivation.new()
	if model.hero_knowledge_rate() != 0.0:
		return "The displayed rate must be zero outside cultivation."
	model.toggle_hero_meditation()
	var baseline := model.hero_knowledge_rate()
	model.hero_point = model.town.statues[0] + Vector2(0, 5)
	var at_crane := model.hero_knowledge_rate()
	if baseline <= 0.0 or not is_equal_approx(at_crane, baseline * (1.0 + model.town.STATUE_BONUS)):
		return "The displayed rate must reflect the statue's terrain bonus."
	var before := model.hero.manual_progress[0]
	model.advance(1.0)
	if not is_equal_approx(model.hero.manual_progress[0] - before, at_crane / DAY):
		return "The displayed per-day rate must match actual manual progress."
	model.stop_hero_meditation("")
	if model.hero_knowledge_rate() != 0.0:
		return "Stopping cultivation must clear the rate."
	var guard := model.society.new_traveler(model.town.statues[0])
	guard.home_city = 0
	guard.paid_guard = true
	guard.begin_cultivation(0)
	model.society.add_person(guard)
	var seat := model.town.cultivation_seat(0, model.society.all_people.find(guard))
	model.hero_point = seat
	model.society.index_gate_traffic()
	model.society.cultivate_in_town(guard, 0)
	if guard.path.is_empty() or guard.path[-1] == seat:
		return "A meditating guard must get a free seat when the hero occupies the preferred one."
	guard.point = guard.path[-1]
	guard.path.clear()
	model.society.index_gate_traffic()
	model.society.cultivate_in_town(guard, 0)
	if not guard.meditating:
		return "The guard must start cultivating when he reaches a free seat."
	return ""

func municipal_revenue(model: Sim) -> String:
	var society := model.society
	var cash := society.treasuries.duplicate()
	var shops := model.market.funds.duplicate()
	if not model.market.buy(0, &"manual_0", 99).is_empty() or society.treasuries != cash:
		return "An unsuccessful purchase must leave both city treasuries unchanged."
	model.market.buy(0, &"manual_0", 100)
	model.market.buy(1, &"manual_0", 100)
	var after_tax := cash.duplicate()
	for city in [0,1]:
		after_tax[city] += 15
		shops[city] += 85
	if society.treasuries != after_tax or model.market.funds != shops:
		return "Both cities must receive 15 percent of sales from the seller, at unchanged customer prices."
	var trader := society.living.filter(func(p): return p.task == &"merchant").front() as TownResident
	var wealth := trader.silver
	var gate: Vector2 = model.town.gates[1][0]
	trader.point = gate + Vector2(1.25, 2.0)
	trader.path = PackedVector2Array([gate + Vector2(1.25, -2.0)])
	trader.path_index = 0
	var trader_id := society.all_people.find(trader)
	society.index_gate_traffic()
	society.move_person(trader, 0.1)
	if society.treasuries[1] != cash[1] + 15 or trader.silver != wealth:
		return "A merchant must pay only after coming through the destination gate."
	for _i in 60:
		society.index_gate_traffic()
		society.move_person(trader, 0.1)
	if society.treasuries[1] != cash[1] + 47 or trader.silver != wealth - 32:
		return "The merchant entrance duty must transfer exactly 32 silver into the destination treasury."
	if not model.restore_state(model.save_state()):
		return "A paid toll and treasury accounts must survive save and reload."
	society = model.society
	trader = society.all_people[trader_id]
	trader.point = gate + Vector2(1.25, 2.0)
	trader.path = PackedVector2Array([gate + Vector2(1.25, -2.0)])
	trader.path_index = 0
	for _i in 60:
		society.index_gate_traffic()
		society.move_person(trader, 0.1)
	if society.treasuries[1] != cash[1] + 47 or trader.silver != wealth - 32:
		return "The same merchant visit must not get charged again after re-entry or reloading."
	society.start_merchant_trip(trader, 1)
	var north_gate: Vector2 = model.town.gates[0][1]
	trader.point = north_gate + Vector2(1.25, -2.0)
	trader.path = PackedVector2Array([north_gate + Vector2(1.25, 2.0)])
	trader.path_index = 0
	for _i in 60:
		society.index_gate_traffic()
		society.move_person(trader, 0.1)
	if society.treasuries[0] != cash[0] + 47 or trader.silver != wealth - 64:
		return "A new trip into White Crane must pay that city's duty instead."
	var veteran := society.new_traveler(model.town.portals[0] + Vector2(9, 3))
	veteran.home_city = 0
	veteran.role = "Бывший стражник"
	veteran.task = &"idle"
	veteran.activity = "Ищет работу после роспуска караула"
	veteran.path = PackedVector2Array([veteran.point + Vector2(0, 7)])
	society.add_person(veteran)
	society.treasuries[0] = 0
	for guard in society.living:
		if guard.paid_guard and guard.home_city == 0:
			guard.paid_guard = false
	model.market.buy(0, &"manual_0", 100)
	model.market.buy(0, &"manual_0", 100)
	model.market.buy(0, &"manual_0", 100)
	society.advance_day(1)
	if not veteran.paid_guard:
		return "A solvent city must be able to recall a dismissed veteran even while the former guard is walking."
	if society.treasuries[0] < 16:
		return "Recruitment must pay the initial wage and reserve at least one day's payroll."
	return ""

func white_crane_recovery(model: Sim) -> String:
	var society := model.society
	var passengers := society.living.filter(func(person): return person.task == &"arrival")
	if model.silver != 150 or passengers.is_empty() or passengers.any(func(person): return person.silver != 150):
		return "The player and every boat passenger must start with 150 silver."
	var alchemist := society.office_holder(0, &"alchemist")
	var counter := alchemist.point + Vector2(0, 3.8)
	var resident := society.new_traveler(model.town.portals[0])
	resident.home_city = 0
	resident.silver = 103
	society.add_person(resident)
	for other in society.living:
		if other != resident:
			other.silver = 0
	var paying_cultivator := society.living.filter(func(person): return person.person_name == "Линь Юэ").front() as TownResident
	paying_cultivator.silver = 100
	var exempt_guard := society.living.filter(func(person): return person.paid_guard and person.home_city == 0).front() as TownResident
	exempt_guard.begin_cultivation(0)
	exempt_guard.silver = 100
	var revenue_before := society.white_business_cash[0] + society.white_business_cash[1]
	var taxes_before := society.shop_tax_total[0]
	society.collect_business_revenue(0)
	society.collect_business_revenue(0)
	if resident.silver != 103 or exempt_guard.silver != 100 or paying_cultivator.silver != 100:
		return "An idle day must not generate a meal or supply bill."
	if society.white_business_cash[0] + society.white_business_cash[1] != revenue_before \
		or society.shop_tax_total[0] != taxes_before:
		return "No purchases means no revenue or tax."
	resident.silver = 17
	resident.activity = "Идёт за мануалом к алхимику"
	resident.path = PackedVector2Array([counter])
	var resident_id := society.all_people.find(resident)
	if not model.restore_state(model.save_state()):
		return "A legacy walk to the alchemist must remain loadable."
	society = model.society
	resident = society.all_people[resident_id]
	model.advance(0.25)
	if resident.activity == "Идёт за мануалом к алхимику":
		return "An unaffordable manual route must be dropped after loading White Crane."
	if society.guard_count(0) < 4:
		return "White Crane must be able to staff a minimum watch from local non-cultivators."
	resident = society.new_traveler(model.town.portals[0])
	resident.home_city = 0
	resident.silver = 17
	society.add_person(resident)
	var market := model.market
	market.stock[0][Market.Item.MEDICINE_FIRST] = 8
	market.stock[0][Market.Item.MEDICINE_FIRST + 1] = 8
	if market.job(0).is_empty():
		return "A full medicine shelf must still allow White Crane to replenish low herb stocks."
	market.herb_stock[0] = PackedInt32Array([50, 50, 50, 0])
	if not market.job(0).is_empty():
		return "White Crane must stop issuing common orders when herb and medicine stocks are full."
	society.now = 2.0 * DAY
	resident.last_income_at = DAY
	society.white_business_cash[0] = 16
	society.decide(resident, 2, 0.0)
	if resident.task != &"tavern_work" or resident.path.is_empty():
		return "White Crane residents must be able to take a paid tavern shift."
	resident.point = resident.path[-1]
	resident.path.clear()
	resident.path_index = 0
	society.decide(resident, 2, 0.0)
	if resident.silver != 17 or resident.shift_ends_at <= society.now:
		return "A tavern shift must start at the workplace and pay after the work."
	society.now = resident.shift_ends_at
	society.decide(resident, 2, 12.0)
	if resident.silver != 25 or society.white_business_cash[0] != 8:
		return "The White Crane tavern must pay its staff from its own cash."
	society.white_business_cash[0] = 0
	society.white_business_cash[1] = 20
	society.now += DAY
	society.decide(resident, 3, 12.0)
	if resident.task != &"trade_work":
		return "The White Crane trading post must offer shifts from its own cash."
	var waiting := society.new_traveler(model.town.portals[0])
	waiting.home_city = 0
	waiting.silver = 17
	waiting.last_income_at = 0.0
	waiting.activity = "Идёт за мануалом к алхимику"
	waiting.path = PackedVector2Array([counter])
	society.add_person(waiting)
	society.now = 4.0 * DAY
	society.treasuries[0] = 0
	society.white_business_cash = PackedInt32Array([0, 0])
	society.decide(waiting, 4, 0.0)
	if waiting.home_city != 0 or waiting.activity != "Ищет работу" or not waiting.path.is_empty():
		return "An old unaffordable route must give the restored resident time to find work before leaving."
	return ""

func black_crane_commerce(model: Sim) -> String:
	var market := model.market
	var goods := market.find_offer(1, &"manual_0")
	if goods.is_empty() or goods.price != 100:
		return "The Black Crane alchemist must sell Qi Tempering for 100 silver."
	market.herb_stock[1][3] = Market.HERB_LIMIT
	var ordinary := market.job(1)
	if ordinary.is_empty() or ordinary.requirements[3] != 0:
		return "A full lotus shelf must allow a common herb order without lotus."
	if market.job_kinds(1).size() != 4 or not market.job(1, Market.Job.LOTUS).is_empty():
		return "Black Crane needs four separately selectable herb contracts."
	var legacy := model.save_state()
	legacy.market.erase("black_special_jobs")
	legacy.market.reserved_jobs[1] = 1
	legacy.market.herb_stock[1][3] = 0
	legacy.fields.herb_contract = 1
	legacy.fields.erase("herb_contract_kind")
	legacy.fields.herbs = PackedInt32Array([3, 3, 3, 1])
	legacy.fields.hero_point = model.society.office_holder(1, &"alchemist").point
	if not model.restore_state(legacy) or not model.market_deliver(1) or model.silver != legacy.fields.silver + 1200:
		return "An existing Black Crane herb order must retain its old reward and requirements."
	market = model.market
	market.herb_stock[1][3] = 0
	if not market.accept_job(1) or not market.accept_job(1, Market.Job.LOTUS):
		return "One common herb order and one lotus order must reserve their own materials and payments."
	if market.deliver(1, PackedInt32Array([0, 0, 0, 1]), Market.Job.LOTUS) != 850 or market.active_job(1).is_empty():
		return "Delivering a lotus must leave the separate common herb order open."
	var keeper := model.society.living.filter(func(p): return p.home_city == 1 and p.is_trading_post_keeper()).front() as TownResident
	if keeper == null:
		return "The Black Crane trading yard needs a trophy buyer."
	model.hero_point = keeper.point
	model.beast_materials[BeastLoot.Item.WOLF_HIDE] = 1
	if not model.sell_hunt_material(keeper, BeastLoot.Item.WOLF_HIDE):
		return "The player must be able to sell trophies in Black Crane."
	var society := model.society
	society.now = DAY
	var worker := society.new_traveler(model.town.portals[1])
	worker.last_income_at = 0.0
	worker.home_city = 1
	society.add_person(worker)
	var cash := society.black_business_cash.duplicate()
	var wallet := worker.silver
	if not society.start_business_shift(worker, 1) or worker.task != &"tavern_work" or worker.path.is_empty():
		return "A citizen must be able to take a tavern shift and walk to the tavern before being paid."
	worker.point = worker.path[-1]
	worker.path.clear()
	society.decide(worker, 1, 0.0)
	if worker.silver != wallet or worker.shift_ends_at <= society.now:
		return "Arriving at a business must begin a paid shift."
	if not model.restore_state(model.save_state()):
		return "An active shift and business accounts must survive save and load."
	society = model.society
	worker = society.all_people.back()
	society.now = worker.shift_ends_at
	society.decide(worker, 1, 12.0)
	if worker.silver != wallet + 8 or society.black_business_cash[0] != cash[0] - 8:
		return "A completed tavern shift must transfer its wage once from the business cash."
	society.black_business_cash[0] = 0
	society.now += DAY
	if not society.start_business_shift(worker, 1) or worker.task != &"trade_work":
		return "Citizens must be able to earn a shift at the trading yard when the tavern is full or out of cash."
	return ""

func hunt_trade(model: Sim) -> String:
	var keeper := model.society.living.filter(func(person): return person.person_name == "Цинь Цзе").front() as TownResident
	var wallet := model.silver
	var materials := PackedInt32Array([2, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0])
	model.beast_materials = materials.duplicate()
	if not model.has_method("sell_hunt_material"):
		return "The trading post has no way to buy hunting materials."
	model.hero_point = keeper.point + Vector2.UP * 30.0
	if model.call("sell_hunt_material", keeper, BeastLoot.Item.WOLF_HIDE):
		return "The trading post must reject sales from a distance."
	model.hero_point = keeper.point
	if model.call("sell_hunt_material", keeper, BeastLoot.Item.CORE) or model.silver != wallet or model.beast_materials != materials:
		return "The trading post cannot buy a beast core."
	for item in [BeastLoot.Item.WOLF_HIDE, BeastLoot.Item.WOLF_FANG, BeastLoot.Item.BEAR_HIDE, BeastLoot.Item.BEAR_FANG,
			BeastLoot.Item.FOX_HIDE, BeastLoot.Item.FOX_FANG]:
		if not model.call("sell_hunt_material", keeper, item):
			return "Hides and fangs from all three species must be sellable."
	if model.silver != wallet + 260 or model.beast_materials != PackedInt32Array([1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]):
		return "Selling must pay the listed unit prices and take one piece per transaction."
	if model.call("sell_hunt_material", keeper, BeastLoot.Item.BEAR_FANG) or model.silver != wallet + 260:
		return "Selling from an empty stack must leave the wallet unchanged."
	for item in [BeastLoot.Item.MOON_FANG,BeastLoot.Item.STONE_PLATE,BeastLoot.Item.FLAME_TAIL,BeastLoot.Item.ESSENCE]:
		model.beast_materials[item]=1
		var before:=model.silver
		if not model.sell_hunt_material(keeper,item) or model.silver!=before+Market.HUNT_PRICES[item] or model.beast_materials[item]!=0:
			return "Trade a lord trophy for its listed price exactly once."
	return ""

func markets(model: Sim) -> String:
	var white := model.society.office_holder(0, &"alchemist")
	var black := model.society.office_holder(1, &"alchemist")
	if white == null or black == null:
		return "Both towns need an alchemist."
	model.hero_point = white.point
	model.scrolls[0] = 0
	model.silver = 99
	var funds := model.market.funds[0]
	if model.market_buy(0, &"manual_0") or model.silver != 99 or model.market.funds[0] != funds:
		return "An unaffordable purchase must preserve both wallets."
	model.silver = 100
	if not model.market_buy(0, &"manual_0") or model.silver != 0 or model.scrolls[0] != 1 or model.market.funds[0] != funds + 85:
		return "The White Crane manual must transfer 100 silver and enter the backpack."
	if not model.market_job(0) or model.market_deliver(0):
		return "A job must reserve funds and reject an incomplete delivery."
	model.herbs = PackedInt32Array([2, 2, 2, 0])
	if not model.market_deliver(0) or model.silver != 42 or model.herbs != PackedInt32Array([1, 2, 2, 0]):
		return "Delivering supplies must pay exactly once and use the accepted herbs."
	var real_funds := model.market.funds[0]
	model.market.funds[0] = 0
	if not model.market.job(0).is_empty():
		return "A broke alchemist cannot post a new gathering job."
	model.market.funds[0] = real_funds
	model.hero_point = black.point
	model.silver = 3000
	if not model.market_buy(1, &"manual_1") or not model.market_buy(1, &"pill_0") or model.silver != 0 or model.hero.pills[0] != 1:
		return "Black Crane must sell the Ice manual for 2000 and the breakthrough pill for 1000."
	if model.market.find_offer(1, &"pill_1").stock > 0 or not model.market.accept_job(1, Market.Job.LOTUS):
		return "The Black Crane shop must post a job for rare herbs."
	if model.market.deliver(1, PackedInt32Array([3,3,3,0]), Market.Job.LOTUS) != 0:
		return "The Black Crane job must require a rare lotus."
	model.market.deliver(1, PackedInt32Array([0,0,0,1]), Market.Job.LOTUS)
	if model.market.find_offer(1, &"pill_1").stock != 0:
		return "Herbs alone must not produce a Core Formation pill."
	if not model.has_method("commission_core_pill"):
		return "The alchemist has no way to make a Core Formation pill using a beast core."
	model.hero_point = white.point
	if model.call("commission_core_pill", 0) or model.call("commission_core_pill", 1):
		return "Only Black Crane's alchemist can craft a Core Formation pill and must be nearby."
	model.hero_point = black.point
	model.beast_materials[BeastLoot.Item.CORE] = 0
	if model.call("commission_core_pill", 1) or model.market.herb_stock[1][3] != 1:
		return "A missing beast core must not consume the alchemist's lotus."
	# Check the actual risk first, then isolate the two ingredient sources at maximum skill.
	var brewer := black.cultivation.alchemy
	var initial_skill := brewer.skill
	var odds := brewer.chance(6,black.cultivation.alchemy_level())
	if odds <= 0 or odds >= 100:
		return "A new Black Crane alchemist must face real risk for a core pill."
	while posmod(hash(Vector3i(1,brewer.batches+1,6)),100) < odds:
		brewer.batches += 1
	model.beast_materials[BeastLoot.Item.CORE] = 1
	if model.commission_core_pill(1) or model.hero.pills[1] != 0 or model.market.herb_stock[1][3] != 0 or model.beast_materials[BeastLoot.Item.CORE] != 0:
		return "Failed commission must consume exactly the supplied ingredients and award no pill."
	brewer.skill = 100
	model.market.herb_stock[1][3] = 1
	model.beast_materials[BeastLoot.Item.CORE] = 3
	if not model.call("commission_core_pill", 1) or model.hero.pills[1] != 1 or model.market.herb_stock[1][3] != 0:
		return "A beast core and a lotus supplied by the alchemist must produce one pill."
	if model.call("commission_core_pill", 1) or model.beast_materials[BeastLoot.Item.CORE] != 2:
		return "A missing lotus must not consume a beast core."
	model.herbs[3] = 1
	if not model.call("commission_core_pill", 1) or model.hero.pills[1] != 2 or model.herbs[3] != 0 or model.beast_materials[BeastLoot.Item.CORE] != 1:
		return "A lotus from the player's backpack must also work."
	brewer.skill = initial_skill
	model.hero = Cultivation.new(11)
	model.hero.qi = 0.0
	model.medicines[1] = 4
	for restored in [3000.0, 2700.0, 2400.0]:
		var before := model.hero.qi
		if not model.consume_medicine(1) or not is_equal_approx(model.hero.qi - before, restored):
			return "Consecutive qi pills must lose ten percentage points each."
	model.elapsed += DAY * 5.0 / 24.0
	model.hero.qi = model.hero.max_qi() - 2800.0
	if not model.consume_medicine(1) or model.hero.qi != model.hero.max_qi():
		return "After five hours a qi pill must recover its full strength but cap at maximum qi."
	return ""

func settlement(model: Sim) -> String:
	var society := model.society
	var white_bounds := model.town.city_areas[0]
	if white_bounds.size.x < 90.0 or white_bounds.size.y < 70.0 or white_bounds.get_area() >= model.town.city_areas[1].get_area():
		return "White Crane must have substantially more space while Black Crane remains larger."
	for city in model.town.city_areas.size():
		var bounds := model.town.city_areas[city]
		if model.town.city_at(bounds.position + Vector2(1.0, 1.0)) >= 0 or model.town.city_at(bounds.end - Vector2(1.0, 1.0)) >= 0:
			return "Cut-away corner ground must lie outside each rounded city wall."
		for gate in model.town.gates[city]:
			if model.town.wall_at(gate, 0.4) or not model.town.wall_at(gate + Vector2(4, 0), 0.4):
				return "The rounded wall must retain each six-meter gate opening."
		var seats := {}
		for ordinal in model.Town.CULTIVATION_SEATS:
			var seat := model.town.cultivation_seat(city, ordinal)
			if seats.has(seat) or model.town.city_at(seat) != city or model.town.terrain_bonus(seat) <= 0.0 or not model.is_regional_land(seat):
				return "Every meditation seat must be unique, walkable and within the statue's bonus radius."
			seats[seat] = true
		if not model.town.statue_base_at(model.town.statues[city]) or model.is_regional_land(model.town.statues[city]):
			return "The statue's pedestal must be solid."
	var arrivals := society.living.filter(func(person) -> bool: return person.task == &"arrival")
	if arrivals.size() != 9 or arrivals.any(func(person) -> bool: return person.cultivation != null):
		return "The player must land with nine mortals in the first boat group."
	var black_arrivals := arrivals.filter(func(person): return person.market_city == 1)
	if black_arrivals.size() != 3:
		return "Three passengers from the first ferry must be assigned to Black Crane."
	var migrant := black_arrivals[0] as TownResident
	for _step in ceili(model.town.freight_distances[1] / (5 * migrant.walking_speed())) + 400:
		society.index_gate_traffic()
		for passenger in arrivals:
			society.move_person(passenger, 5.0)
		if migrant.path.is_empty():
			if model.town.city_at(migrant.point) == 1:
				break
			society.decide(migrant, 0, 12.0)
	if model.town.city_at(migrant.point) != 1 or migrant.home_city >= 0:
		return "A Black Crane passenger must physically walk there via the road before taking residence. Stopped at %s." % migrant.point
	society.decide(migrant, 0, 12.0)
	if migrant.home_city != 1:
		return "Arriving physically must settle a passenger in the assigned city."
	var count := society.all_people.size()
	society.ferry_arrives(10)
	if society.all_people.size() != count + 10:
		return "Later ferries must disembark ten individual people."
	if society.all_people.slice(count).filter(func(person): return person.market_city == 1).size() != 3:
		return "A later ferry must also send three of its ten passengers to Black Crane while there is room."
	for person in arrivals:
		if person.task != &"arrival":
			continue
		person.path.clear()
		person.point = society.arrival_destination(person)
		if society.population(0) < Sim.CITY_CAPACITIES[0]:
			society.decide(person, 0, 12.0)
	for person in society.living:
		if society.population(0) >= Sim.CITY_CAPACITIES[0]:
			break
		if person.task == &"arrival":
			person.home_city = 0
	while society.population(0) < Sim.CITY_CAPACITIES[0]:
		var person := society.new_traveler(model.town.portals[0])
		person.home_city = 0
		society.add_person(person)
	var extra := society.new_traveler(model.town.portals[0])
	extra.task = &"arrival"
	society.add_person(extra)
	society.decide(extra, 0, 12.0)
	if model.city_population(0) != 50 or extra.home_city >= 0 or extra.market_city != 1 or extra.path.is_empty():
		return "A full White Crane must divert the passenger to Black Crane before exceeding its cap."
	var guard := society.living[17]
	var balance: int = guard.silver
	society.treasuries[0] = 1000
	society.pay_guards(0)
	if guard.silver <= balance or society.treasuries[0] >= 1000 or not guard.managed:
		return "Guard wages must come from the lord's treasury and activate the duty schedule."
	society.treasuries[0] = 0
	society.pay_guards(0)
	if guard.paid_guard or guard.faction == society.CIVIC_FACTION:
		return "An empty treasury must release unpaid guards from service."
	var original := society.office_holder(0, &"tavern")
	society.damage_person(original, 100000.0, true)
	society.advance_day(1)
	if society.office_holder(0, &"tavern") == null or society.office_holder(0, &"tavern") == original:
		return "The lord must approve a new tavern keeper after a death."
	model.hero_point = model.town.portals[0]
	var hidden := Vector2i((model.town.portals[1] / Sim.FOG_CELL_SIZE).floor())
	model.silver = model.society.portals.fare(0,1)
	if model.fog_cells.has(hidden) or not model.use_portal(model.portal_keeper_at(model.hero_point), 1) or not model.fog_cells.has(hidden):
		return "The portal must move the hero and reveal its previously hidden destination."
	if model.town.terrain_bonus(model.town.statues[0]) <= 0.0 or model.town.terrain_bonus(model.town.statues[0] + Vector2.UP * 16.0) != 0.0:
		return "The statue speed bonus must stop beyond fifteen meters."
	return ""

func wildlife_and_loot(model: Sim) -> String:
	var society := model.society
	var bounds := Rect2(0, 0, 100000, 100000)
	var markers := model.wildlife.markers(bounds)
	var dens := markers.filter(func(entry: Dictionary) -> bool: return entry.type == "den")
	var founders := {}
	for den in dens:
		founders[den.id] = den.count
	if dens.size() != 18 or founders.values().count(5) != 12 or founders.values().count(6) != 6:
		return "Region 17 needs 18 dens, six with an additional ancient founder."
	model.wildlife.advance(0.0, 30)
	markers = model.wildlife.markers(bounds)
	if markers.filter(func(entry: Dictionary) -> bool: return entry.type != "den").size() != 222 \
			or markers.any(func(entry: Dictionary) -> bool: return entry.type == "den" and entry.count != founders[entry.id] + 7):
		return "Each den must gain seven more individuals every thirty days."
	if not markers.any(func(entry: Dictionary) -> bool: return entry.get("cultivation", "") == "Сердце зверя"):
		return "Thirty-day-old beasts must begin cultivating without a manual."
	var guard := society.new_traveler(dens[0].point)
	guard.paid_guard = true
	var beast := markers.filter(func(entry: Dictionary) -> bool: return entry.type == "wolf" or entry.type == "bear").front() as Dictionary
	if not model.wildlife.has_method("visible_beast"):
		return "The renderer needs the actual movement and strike state of visible beasts."
	var animated = model.wildlife.call("visible_beast", beast.id)
	if animated == null:
		return "The visible beast must resolve to its simulation state."
	var target: Vector2 = animated.point + Vector2.UP
	var hits := [0]
	model.wildlife.set_combat(Callable(), func(_target: Variant) -> Vector2: return target,
		func(_target: Variant, _damage: float, _from: Vector2) -> void: hits[0] += 1, Callable())
	animated.target = &"hero"
	animated.attack_at = 0.0
	model.wildlife.advance(0.125, 30)
	if hits[0] != 0 or animated.facing != Vector2.UP or animated.attack_started_at < 0.0:
		return "A beast must start its visible windup before dealing damage."
	model.wildlife.advance(0.25, 30)
	if hits[0] != 1:
		return "A real beast attack must set its facing and trigger the attack animation once."
	model.wildlife.set_combat(model.find_wildlife_target, model.wildlife_target_position, model.wildlife_hit_target, model.wildlife_hit_city)
	beast.point = animated.point
	model.wildlife_hit_target(guard, 20.0, beast.point)
	if guard.health() >= 100.0 or model.guard_counterattacks.is_empty():
		return "A paid guard must retaliate against a beast that directly engages them."
	model.guard_counterattacks.clear()
	var victim := society.new_traveler(Vector2(24717, 85527))
	victim.silver = 29
	victim.medicines[0] = 2
	victim.begin_cultivation(0)
	society.add_person(victim)
	society.now = 31.0 * DAY + 10.0
	model.wildlife_hit_target(victim, 100000.0, victim.point + Vector2.UP)
	model.hero_point = victim.point
	var local := Rect2(victim.point - Vector2.ONE, Vector2.ONE * 2.0)
	if victim.alive or not society.markers(local).any(func(entry: Dictionary) -> bool: return entry.type == "corpse"):
		return "A beast kill must leave the victim's corpse at the death position."
	society.now += 10.0 * DAY - 1.0
	society.decay_remains()
	if not society.markers(local).any(func(entry: Dictionary) -> bool: return entry.type == "corpse"):
		return "A corpse must remain until ten in-game days have elapsed."
	society.now += 1.0
	society.decay_remains()
	if not society.markers(local).any(func(entry: Dictionary) -> bool: return entry.type == "loot"):
		return "A corpse with goods must turn into a loot bag at ten days."
	var silver := model.silver
	if not model.interact_region() or model.silver != silver + 29 or model.medicines[0] != 2 or model.interact_region():
		return "The loot bag must transfer all items and silver once."
	model.wildlife.advance(0.0, 270)
	markers = model.wildlife.markers(bounds)
	if not markers.any(func(entry: Dictionary) -> bool: return entry.type == "den" and entry.count >= 50 and entry.raiding):
		return "A den reaching fifty animals must be able to launch a pack raid."
	var den: Dictionary = dens[0]
	if not model.wildlife.strike_target("den", den.id, 100000.0, 270):
		return "Dens must accept damage from the combat system."
	if not model.wildlife.markers(bounds).any(func(entry: Dictionary) -> bool: return entry.get("berserk", false)):
		return "Destroying a den must make surviving beasts berserk."
	model.wildlife.advance(0.0, 299)
	if model.wildlife.markers(bounds).filter(func(entry: Dictionary) -> bool: return entry.type == "den").size() != 17:
		return "A destroyed den must remain absent for the whole month."
	model.wildlife.advance(0.0, 300)
	if model.wildlife.markers(bounds).filter(func(entry: Dictionary) -> bool: return entry.type == "den").size() != 18:
		return "A replacement den must appear after thirty days."
	return ""
