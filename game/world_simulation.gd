extends RefCounted

signal combat_detected(from: Vector2, to: Vector2)

const Terrain = preload("res://terrain_generator.gd")
const Town = preload("res://region17_town.gd")
const Admission = preload("res://sect_admission.gd")
const Merits = preload("res://sect_merits.gd")
const TownResident = preload("res://town_resident.gd")
const BuildingInterior = preload("res://building_interior.gd")
const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const Market = preload("res://region_market.gd")
const Society = preload("res://region_society.gd")
const Factions = preload("res://regional_factions.gd")
const Memory = preload("res://hero_memory.gd")
const WorldNews = preload("res://world_news.gd")
const TALK_RANGE := 2.4
const Wildlife = preload("res://region_wildlife.gd")
const Mountains = preload("res://mountain_sites.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const SECONDS_PER_DAY := Society.DAY
const LEGACY_SECONDS_PER_DAY := 60.0
const START_TIME := SECONDS_PER_DAY / 3.0
const FOOT_RADIUS := 0.20
const STARTING_SILVER := Society.ARRIVAL_SILVER
const CITY_CAPACITIES := Society.CAPACITIES
const FOG_CELL_SIZE := 32.0
const REACH := 3.2
const PORTAL_ARRIVAL_OFFSET := Vector2(0, 4.0)
const DUEL_ATTACK_RANGE := 9.5
const DUEL_MIN_SPACING := 4.0
const DUEL_KNOWLEDGE := 10.0
const WORLD_EVENT_LIMIT := 150
const STRIKE_WINDUP := 0.28
const COMBAT_VISUAL_LIFETIME := 0.74
const COMBAT_CUES := [&"windup", &"npc_cast", &"npc_projectile", &"npc_impact", &"npc_guard", &"npc_teleport", &"beast_windup", &"slash", &"pulse",
	&"impact", &"qi_impact", &"hero_impact", &"hero_qi_impact", &"training_hit"]
const SAVE_FIELDS := [
	"elapsed", "hero_point", "hero_meditating", "meditation_ability", "hero_greeted", "hero_notice",
	"silver", "scrolls", "medicines", "herbs", "herb_contract", "qi_pill_chain", "last_qi_pill_at",
	"fog_cells", "last_explored_cell", "duel_city", "next_duel_hit", "recover_hero_at", "guard_counterattacks",
]

var seed := ""
var terrain: Terrain
var town: Town
var region_outline := PackedVector2Array()
var building_interiors: Array[BuildingInterior] = []
var residents: Array[TownResident] = []
var market := Market.new()
var society := Society.new()
var wildlife := Wildlife.new()
var elapsed := START_TIME
var hero := Cultivation.new(1, 1.0, false)
var abilities := HeroAbilities.new()
var hero_point := Vector2(Town.SPAWN)
var hero_meditating := false
var admission := Admission.new()
var merits := Merits.new()
var meditation_ability := -1
var hero_greeted := false
var hero_notice := ""
var silver := STARTING_SILVER
var scrolls := Cultivation.empty_scrolls()
# Compatibility with the original single roadside find.
var ruin_manual: int:
	get: return society.manual_sites.books[0] if not society.manual_sites.books.is_empty() else -1
	set(value):
		if not society.manual_sites.books.is_empty():
			society.manual_sites.books[0] = value
var medicines := PackedInt32Array([0, 0, 0, 0, 0])
var herbs := PackedInt32Array([0, 0, 0, 0])
var spirit_herbs := Mountains.empty_stock()
var mountain_days := Mountains.new_harvest()
var beast_materials := BeastLoot.empty()
var herb_contract := -1
var herb_contract_kind := Market.Job.COMMON
var qi_pill_chain := 0
var last_qi_pill_at := -INF
var fog_cells := {}
var last_explored_cell := Vector2i(-1, -1)
var duel_opponent: TownResident
var duel_city := -1
var next_duel_hit := 0.0
var recover_hero_at := -1.0
var guard_counterattacks: Array[Dictionary] = []
var world_events: Array[String] = []
var news: WorldNews:
	get: return society.news
var world_events_revision := 0
var pending_strikes: Dictionary[TownResident, Dictionary] = {}
var resident_fights: Dictionary[TownResident, ResidentFight] = {}

class ResidentFight:
	var abilities := HeroAbilities.new()
	var target: Variant
	var hit := Callable()
	var duel := false
	var last_at := 0.0
	var cast_cue := {}
	var projectile_cues := {}
var combat_visuals: Array[Dictionary] = []
var hero_hurt_at := -INF
var hero_hurt_direction := Vector2.ZERO
var hero_strike_at := -INF
var hero_strike_direction := Vector2.ZERO
var rng := RandomNumberGenerator.new()

func load_map(world: Dictionary) -> void:
	terrain = Terrain.new(world)
	town = Town.from_world(world, terrain) as Town
	region_outline.clear()
	building_interiors.clear()
	if town != null:
		for region in world.regions:
			if int(region.id) == Town.REGION:
				region_outline = Terrain.points_in_meters(region.polygon)
				break
		for building in town.buildings:
			building_interiors.append(BuildingInterior.place(building.interior, building.width, building.foot) as BuildingInterior)
	if seed == world.seed:
		return
	seed = world.seed
	rng.seed = int(seed)
	elapsed = START_TIME
	hero = Cultivation.new(1, 1.0, false)
	abilities = HeroAbilities.new()
	market = Market.new()
	society = Society.new()
	wildlife = Wildlife.new()
	hero_point = Vector2(Town.SPAWN)
	admission = Admission.new()
	merits = Merits.new()
	hero_meditating = false
	meditation_ability = -1
	hero_greeted = false
	hero_notice = ""
	silver = STARTING_SILVER
	scrolls = Cultivation.empty_scrolls()
	scrolls[0] = 1
	medicines = PackedInt32Array([0, 0, 0, 0, 0])
	herbs = PackedInt32Array([0, 0, 0, 0])
	spirit_herbs = Mountains.empty_stock()
	mountain_days = Mountains.new_harvest()
	beast_materials = BeastLoot.empty()
	herb_contract = -1
	herb_contract_kind = Market.Job.COMMON
	qi_pill_chain = 0
	last_qi_pill_at = -INF
	fog_cells.clear()
	last_explored_cell = Vector2i(-1, -1)
	duel_opponent = null
	duel_city = -1
	next_duel_hit = 0.0
	recover_hero_at = -1.0
	guard_counterattacks.clear()
	world_events.clear()
	world_events_revision += 1
	clear_combat_visuals()
	residents = []
	if town != null:
		initialize_region(society, market, wildlife)
		society.manual_sites.generate(town, region_outline, is_regional_land)
		residents = society.living
		bind_combat()
	explore(hero_point)

func initialize_region(population: Society, shops: Market, animals: Wildlife) -> void:
	var raid_targets := PackedVector2Array()
	for gates in town.gates:
		raid_targets.append(gates[0])
	animals.setup(region_outline, is_regional_land, raid_targets, int(seed))
	animals.open_area = town.open_roaming_area
	animals.set_combat(find_wildlife_target, wildlife_target_position, wildlife_hit_target, wildlife_hit_city)
	animals.beast_damage.connect(show_beast_damage)
	animals.beast_defeated.connect(add_beast_remains)
	animals.attack_started.connect(record_beast_windup)
	population.setup(town, shops, animals, is_regional_land, queue_resident_strike, combat_status, int(seed), building_interiors)
	population.npc_attack = queue_npc_attack
	population.npc_guard_hit = resident_guard_hit
	population.npc_escape = try_resident_escape
	population.mountain_days = mountain_days
	population.orders.hero = merits
	population.order_notice.connect(show_order_notice)
	population.event_recorded.connect(record_world_event)
	population.news_recorded.connect(record_news)
	population.combat_visual.connect(record_combat_visual)

func bind_combat() -> void:
	abilities.region_targets = region_target
	abilities.region_strike = region_strike
	abilities.region_damage = region_damage
	abilities.area_damage = area_strike

func save_state() -> Dictionary:
	var region := {}
	if town != null:
		region = {"society": society.save_state(), "wildlife": wildlife.save_state(society.all_people)}
		if duel_opponent != null and duel_opponent.alive and resident_fights.has(duel_opponent):
			var fight := resident_fights[duel_opponent]
			if fight.duel:
				region.duel_combat = fight.abilities.save_state()
	var fields := Snapshot.capture(self, SAVE_FIELDS)
	fields.herb_contract_kind = herb_contract_kind
	fields.ruin_manual = ruin_manual
	if town != null:
		fields.manual_sites = society.manual_sites.save_state()
	return {
		"seed": seed,
		"seconds_per_day": SECONDS_PER_DAY,
		"fields": fields,
		"rng_state": rng.state,
		"hero": hero.save_state(),
		"admission": admission.save_state(),
		"merits": merits.save_state(),
		"abilities": abilities.save_state(),
		"market": market.save_state(),
		"beast_materials": beast_materials.duplicate(),
		"spirit_herbs": spirit_herbs.duplicate(), "mountain_days": mountain_days.duplicate(),
		"world_events": world_events.duplicate(),
		"news": news.save_state(),
		"region": region,
		"black_crane_layout": true,
		"duel_opponent": society.all_people.find(duel_opponent) if duel_opponent != null else -1,
	}

func restore_state(state: Variant) -> bool:
	if not state is Dictionary or state.get("seed") != seed or not state.get("rng_state") is int:
		return false
	var saved_day_length := save_seconds_per_day(state)
	if saved_day_length == 0.0:
		return false
	var fields: Variant = Market.expand_medicines(Cultivation.expand_scrolls(state.get("fields")))
	if not Snapshot.valid(self, fields, SAVE_FIELDS) or not valid_snapshot_fields(fields):
		return false
	var saved_manual: Variant = fields.get("ruin_manual", Cultivation.BRANCHES[posmod(state.rng_state, Cultivation.BRANCHES.size())])
	if not saved_manual is int or (saved_manual != -1 and saved_manual not in Cultivation.BRANCHES):
		return false
	var saved_job: Variant = fields.get("herb_contract_kind", Market.default_saved_job(fields.herb_contract))
	if not Market.valid_saved_job(fields.herb_contract, saved_job):
		return false
	var plants: Variant = state.get("spirit_herbs", Mountains.empty_stock())
	var harvest: Variant = state.get("mountain_days", Mountains.new_harvest())
	if not TownResident.valid_stack(plants, Mountains.HERBS.size()) or not TownResident.valid_stack(harvest, Mountains.SPOTS.size()):
		return false
	for day in harvest:
		if day > int(fields.elapsed / saved_day_length) + Mountains.REGROW_DAYS:
			return false
	var saved_materials: Variant = BeastLoot.restore_stack(state.get("beast_materials", BeastLoot.empty()))
	if saved_materials == null:
		return false
	var opponent_index: Variant = state.get("duel_opponent")
	if not opponent_index is int or opponent_index < -1:
		return false
	var restored_hero := Cultivation.new()
	var restored_admission := Admission.new()
	if state.has("admission") and not restored_admission.restore_state(state.admission):
		return false
	var restored_merits := Merits.new()
	if state.has("merits"):
		if not restored_merits.restore_state(state.merits, int(fields.elapsed / saved_day_length)):
			return false
		# Earned Three Branches merits stay with that school when a pupil leaves.
		if not restored_admission.three_branches_member() and restored_merits.task >= 0:
			return false
	var restored_abilities := HeroAbilities.new()
	var restored_market := Market.new()
	if not restored_hero.restore_state(state.get("hero")) or not restored_abilities.restore_state(state.get("abilities")) or not restored_market.restore_state(state.get("market")):
		return false
	if restored_hero.insight_day > int(fields.elapsed / saved_day_length):
		return false
	if restored_admission.joined and restored_hero.manual_levels[restored_admission.branch] == 0:
		return false
	if restored_admission.progress > 0.0 and (not fields.hero_meditating or fields.meditation_ability >= 0 or not restored_admission.at_trial(fields.hero_point)):
		return false
	var region: Variant = state.get("region")
	if not region is Dictionary:
		return false
	var restored_society := Society.new()
	var restored_wildlife := Wildlife.new()
	if town != null:
		initialize_region(restored_society, restored_market, restored_wildlife)
		restored_society.orders.hero = restored_merits
		if not restored_society.restore_state(region.get("society")) or not restored_wildlife.restore_state(region.get("wildlife"), restored_society.all_people):
			return false
		if not restored_society.manual_sites.restore(fields.get("manual_sites"), saved_manual):
			return false
	elif not region.is_empty() or not restored_merits.band.is_empty():
		return false
	if opponent_index >= restored_society.all_people.size() or (opponent_index == -1) != (fields.duel_city == -1):
		return false
	var restored_combat: HeroAbilities
	if region.has("duel_combat"):
		if opponent_index < 0 or fields.next_duel_hit < 0.0:
			return false
		var opponent := restored_society.all_people[opponent_index]
		if not opponent.alive or opponent.cultivation == null:
			return false
		restored_combat = HeroAbilities.new()
		if not restored_combat.restore_state(region.duel_combat):
			return false
		if restored_combat.casting >= 0 and not opponent.cultivation.knows_ability(restored_combat.casting):
			return false
	var saved_events: Variant = state.get("world_events", [])
	if not saved_events is Array or saved_events.size() > WORLD_EVENT_LIMIT:
		return false
	for event in saved_events:
		if not event is String or event.is_empty():
			return false
	if state.has("news") and not restored_society.news.restore_state(state.news, restored_society.all_people, fields.elapsed, fields.hero_meditating, fields.meditation_ability):
		return false
	if restored_society.hero_oath.city >= 0 and restored_hero.manual_levels[restored_society.hero_oath.book] == 0:
		return false
	if restored_admission.joined:
		restored_society.factions.hero = Factions.CRIMSON if restored_admission.crimson() else Factions.BRANCHES
	elif restored_society.factions.hero in [Factions.BRANCHES, Factions.CRIMSON]:
		return false
	Snapshot.apply(self, fields, SAVE_FIELDS)
	admission = restored_admission
	merits = restored_merits
	herb_contract_kind = saved_job
	spirit_herbs = plants.duplicate()
	mountain_days = harvest.duplicate()
	beast_materials = saved_materials
	clear_combat_visuals()
	world_events.assign(saved_events)
	world_events_revision += 1
	rng.state = state.rng_state
	hero = restored_hero
	abilities = restored_abilities
	market = restored_market
	society = restored_society
	society.mountain_days = mountain_days
	wildlife = restored_wildlife
	if saved_day_length != SECONDS_PER_DAY:
		rescale_saved_clock(SECONDS_PER_DAY / saved_day_length)
	residents = society.living
	if hero_meditating and news.practice.is_empty():
		news.practice = news_checkpoint()
	duel_opponent = society.all_people[opponent_index] if opponent_index >= 0 else null
	credit_recorded_duel_wins()
	if town != null:
		if not state.get("black_crane_layout", false):
			migrate_black_crane_layout()
		hero_point = clear_map_obstacle(hero_point)
		for person in residents:
			person.point = clear_map_obstacle(person.point)
			var from := person.point
			for index in range(person.path_index, person.path.size()):
				var waypoint := person.path[index]
				if terrain.river_crossed(from, waypoint):
					society.set_route(person, person.path.slice(person.path_index))
					break
				from = waypoint
		society.index_gate_traffic()
		society.plants = society.plants.filter(func(plant: Dictionary) -> bool: return town.city_at(plant.point) < 0)
		bind_combat()
		if restored_combat != null:
			resume_duel_combat(restored_combat)
	return true

static func save_seconds_per_day(state: Dictionary) -> float:
	var value: Variant = state.get("seconds_per_day", LEGACY_SECONDS_PER_DAY)
	if value is float or value is int:
		if value == LEGACY_SECONDS_PER_DAY or value == SECONDS_PER_DAY:
			return float(value)
	return 0.0

func rescale_saved_clock(calendar_scale: float) -> void:
	# Calendar deadlines retain their game dates. Short combat timers retain their real duration.
	var runtime_offset := elapsed * (calendar_scale - 1.0)
	elapsed *= calendar_scale
	last_qi_pill_at *= calendar_scale
	if next_duel_hit > 0.0:
		next_duel_hit += runtime_offset
	if recover_hero_at >= 0.0:
		recover_hero_at += runtime_offset
	if hero.breakthrough_finish_at >= 0.0:
		hero.breakthrough_finish_at += runtime_offset
	society.rescale_saved_clock(calendar_scale, runtime_offset)

func migrate_black_crane_layout() -> void:
	hero_point = outside_relocated_building(hero_point)
	for person in residents:
		var point := outside_relocated_building(person.point)
		if point != person.point:
			person.point = point
			person.room = -1
			person.path.clear()
			person.path_index = 0
	var lord := society.office_holder(1, &"lord")
	if lord != null:
		lord.point = society.office_position(Town.BLACK_LORD_HOUSE)
		lord.room = Town.BLACK_LORD_HOUSE
		lord.home_room = Town.BLACK_LORD_HOUSE

func outside_relocated_building(point: Vector2) -> Vector2:
	var building := town.building_at(point, FOOT_RADIUS)
	if building in [Town.BLACK_LORD_HOUSE, Town.BLACK_BARRACKS]:
		return Vector2(town.buildings[building].foot) + Vector2.DOWN * 1.0
	return point

func credit_recorded_duel_wins() -> void:
	if not hero.can_gain_knowledge():
		return
	var known := 0
	for level in hero.manual_levels:
		known += int(level > 0)
	if known != 1:
		return
	# Old journals carried the result but had no reward or historic difficulty.
	var legacy_win := " · Ты победил в поединке."
	for index in world_events.size():
		if not world_events[index].ends_with(legacy_win):
			continue
		var gained := hero.gain_knowledge(DUEL_KNOWLEDGE)
		if gained > 0.0:
			world_events[index] += " Начислено +%s познания (%s)." % [knowledge_amount_text(gained), Cultivation.MANUALS[hero.active_manual].name]

func clear_map_obstacle(point: Vector2) -> Vector2:
	var in_river := terrain.river_crossed(point, point)
	if not in_river and not town.wall_at(point, FOOT_RADIUS) and not town.statue_base_at(point, FOOT_RADIUS):
		return point
	var sample_tile := func(tile: Vector2i) -> int: return terrain.generate_area(tile, Vector2i.ONE)[0]
	var steps := 24 if in_river else 8
	for step in range(1, steps + 1):
		for angle in 16:
			var nearby := point + Vector2.from_angle(angle * TAU / 16.0) * (step * 0.35)
			if has_solid_ground(nearby, sample_tile):
				return nearby
	return point

func valid_snapshot_fields(fields: Dictionary) -> bool:
	if fields.elapsed < 0.0 or fields.silver < 0 or fields.qi_pill_chain < 0:
		return false
	if fields.herb_contract < -1 or fields.herb_contract >= CITY_CAPACITIES.size():
		return false
	if fields.duel_city < -1 or fields.duel_city >= CITY_CAPACITIES.size():
		return false
	if fields.meditation_ability != -1 and not Cultivation.is_active_ability(fields.meditation_ability):
		return false
	if not Rect2(0, 0, 100000, 100000).has_point(fields.hero_point):
		return false
	for cell in fields.fog_cells:
		if not cell is Vector2i or fields.fog_cells[cell] != true:
			return false
	for inventory in [fields.scrolls, fields.medicines, fields.herbs]:
		for count in inventory:
			if count < 0:
				return false
	for counter in fields.guard_counterattacks:
		if not counter is Dictionary or not counter.get("type") is String or not counter.get("id") is int or not counter.get("damage") is float:
			return false
	return true

func advance(delta: float, talking_to: TownResident = null) -> void:
	elapsed += delta
	var days := delta / SECONDS_PER_DAY
	var practice_days := days
	if hero.injury.days_left > 0.0 and hero_meditating:
		# Only the part of this tick after recovery may earn knowledge.
		var resting := minf(days, hero.injury.days_left)
		hero.recover_qi(resting, 1.0, hero_terrain_bonus())
		practice_days -= resting
	if hero.injury.advance(days):
		hero_notice = "Лёгкая травма зажила."
	var day := int(elapsed / SECONDS_PER_DAY)
	var ability_notice := abilities.advance(delta, hero, hero_point, has_training_target(), teleport_landing, has_training_target_at)
	if abilities.teleport_destination.is_finite():
		hero_point = abilities.teleport_destination
	if abilities.hit_hero:
		stop_hero_meditation("")
		show_hero_impact(HeroAbilities.TARGET_POINT)
		record_combat_visual(HeroAbilities.TARGET_POINT, hero_point, &"training_hit", 0.0)
	if not ability_notice.is_empty():
		hero_notice = ability_notice
	if hero.breaking_through():
		finish_hero_breakthrough()
	if admission.advance(delta, hero.traits, hero_point, hero_meditating and meditation_ability < 0 and hero.hp > 0):
		complete_admission()
	if merits.task >= 0 and hero.hp > 0 and merits.advance(delta, hero_point, hero_meditating):
		hero_notice = "Поручение выполнено · %s\nВернись к наставнику, старейшине или главе." % Merits.TASKS[merits.task].name
	if hero_meditating:
		var bonus := hero_terrain_bonus()
		if meditation_ability >= 0:
			hero.practice_ability(meditation_ability, practice_days, 1.0, bonus)
		else:
			var previous_rank := hero.rank
			var lotus := hero_lotus() if practice_days > 0 else -1
			var book := society.manual_sites.take_cave(lotus, hero)
			if book >= 0:
				scrolls[book] += 1
				hero_notice = "Под лотосом найден мануал «%s» · B" % Cultivation.MANUALS[book].name
				record_world_event(hero_notice)
			var insight := hero.lotus_insight(lotus)
			if insight > 0.0:
				hero_notice = (hero_notice + "\n" if book >= 0 else "") + "Озарение · +%s познания. %s" % [knowledge_amount_text(insight), Mountains.LOTUS_INSIGHTS[lotus]]
				record_world_event(hero_notice)
			hero.practice(practice_days, 1.0, bonus)
			if hero.rank > previous_rank:
				record_world_event("Малый прорыв · %s." % hero.title())
	if town != null:
		advance_resident_fights()
		if society.hero_oath.serving() and hero.hp > 0.0:
			society.hero_oath.on_watch(hero_point, town.gates, days * 24.0)
		society.advance(delta, elapsed, talking_to)
		wildlife.advance(delta, day, residents, hero_point)
		for counter in guard_counterattacks:
			wildlife.strike_target(counter.type, counter.id, counter.damage, day)
		guard_counterattacks.clear()
		advance_duel()
		resolve_resident_strikes()
	while not combat_visuals.is_empty():
		var first := combat_visuals.front() as Dictionary
		if elapsed - float(first.at) <= maxf(COMBAT_VISUAL_LIFETIME, first.get("duration", 0.0)):
			break
		combat_visuals.pop_front()
	if recover_hero_at >= 0.0 and elapsed >= recover_hero_at:
		recover_hero_at = -1.0
		hero_point = Vector2(Town.SPAWN)
		hero.hp = hero.max_hp()
		hero.qi = hero.max_qi()
		hero_notice = "Ты вернулся к пристани."
	explore(hero_point)

func clock_text() -> String:
	var day := int(elapsed / SECONDS_PER_DAY) + 1
	var minutes := int(fposmod(elapsed, SECONDS_PER_DAY) * 1440.0 / SECONDS_PER_DAY)
	@warning_ignore("integer_division")
	return "День %d · %02d:%02d" % [day, minutes / 60, minutes % 60]

func show_order_notice(message: String) -> void:
	hero_notice = message
	record_world_event(message)

func record_world_event(message: String) -> void:
	if world_events.size() >= WORLD_EVENT_LIMIT:
		world_events.pop_front()
	world_events.append("%s — %s" % [clock_text(), message])
	world_events_revision += 1

func remember_meeting(person: TownResident) -> void:
	person.memory.meet(int(elapsed / SECONDS_PER_DAY) + 1)

func record_news(message: String, person: TownResident, city: int) -> void:
	record_world_event(message)
	var id := society.all_people.find(person) if person != null else -1
	if person == null or id >= 0:
		news.report(world_events.back(), elapsed, city, id)

func tavern_news(city: int) -> String:
	var warning := ""
	var roads := PackedStringArray()
	for route in range(1, town.city_areas.size()):
		if news.dangerous(city, route, elapsed):
			roads.append(Town.DESTINATIONS[route])
	if not roads.is_empty():
		warning = "Следы нападения на пути из Белого Журавля в %s. Охрана — %d серебра за рейс." % [" и в ".join(roads), Society.ESCORT_FEE]
	var since := elapsed - WorldNews.RUMOR_DAYS * SECONDS_PER_DAY
	var prices := {}
	for source in town.city_areas.size():
		var report := society.trade_rumor(city, source) if source > 0 else ""
		var packet := news.latest(city, source)
		if not packet.is_empty() and packet.at >= since:
			var bids := Society.Freight.price_text(packet.quote)
			if not bids.is_empty():
				if not report.is_empty():
					report += "\n"
				report += "Скупка трав · день %d · %s" % [1 + int(packet.at / SECONDS_PER_DAY), bids]
		if not report.is_empty():
			prices[source] = report
	return news.tavern(city, society.all_people, since, prices, warning)

func news_checkpoint() -> Dictionary:
	var start := news.checkpoint(elapsed, hero, meditation_ability, hero_meditating)
	if hero_meditating:
		start.modifiers = hero.practice_modifiers(meditation_ability, hero_terrain_bonus())
	return start

func finish_summary(start: Dictionary, title: String) -> void:
	news.finish(start, elapsed, SECONDS_PER_DAY, hero, society.all_people, title)
	world_events_revision += 1

func answer_companion(person: TownResident, answer: Memory.Ferry) -> Dictionary:
	var unavailable := {"error": "Сейчас это невозможно. Попробуй поговорить ещё раз."}
	if not person.alive or not residents.has(person) or hero.hp <= 0.0 or hero_point.distance_to(person.point) > TALK_RANGE:
		return unavailable
	var memory := person.memory
	var event := ""
	var bonus := ""
	match answer:
		Memory.Ferry.HELPED, Memory.Ferry.DECLINED, Memory.Ferry.OFFENDED:
			if memory.ferry != Memory.Ferry.WAITING or person.task != &"arrival":
				return unavailable
			if answer == Memory.Ferry.HELPED:
				if silver < Memory.GIFT:
					return {"error": "Нужно %d серебра. У тебя сейчас %d." % [Memory.GIFT, silver]}
				silver -= Memory.GIFT
				person.silver += Memory.GIFT
			if person.pause > 0.0:
				person.pause = 0.0
				society.route_arrival(person)
		Memory.Ferry.APOLOGIZED:
			if memory.ferry != Memory.Ferry.OFFENDED:
				return unavailable
		Memory.Ferry.LESSON:
			if memory.ferry != Memory.Ferry.HELPED or person.cultivation == null:
				return unavailable
			var gained := hero.gain_knowledge(Memory.LESSON_GAIN)
			if gained <= 0.0:
				return {"error": "Заверши разговор (Esc), изучи мануал в рюкзаке (B) и вернись за уроком." if hero.active_manual < 0 else "Ты пока не можешь получать познание. Вернись за уроком позже."}
			bonus = "+%s познания" % knowledge_amount_text(gained)
			event = "Совместный урок. " + bonus
		_:
			return unavailable
	remember_meeting(person)
	memory.ferry = answer
	record_world_event("%s · %s" % [person.person_name, event if not event.is_empty() else memory.history()])
	return {"bonus": bonus}

func clear_combat_visuals() -> void:
	pending_strikes.clear()
	for actor: TownResident in resident_fights.keys():
		clear_resident_fight(actor, resident_fights[actor])
	combat_visuals.clear()
	hero_hurt_at = -INF
	hero_hurt_direction = Vector2.ZERO
	hero_strike_at = -INF
	hero_strike_direction = Vector2.ZERO

func record_combat_visual(from: Vector2, to: Vector2, kind: StringName, amount: float, duration := 0.0, actor: TownResident = null) -> Dictionary:
	if combat_visuals.size() >= 256:
		combat_visuals.pop_front()
	var cue := {"from": from, "to": to, "kind": kind, "amount": amount, "at": elapsed, "duration": duration}
	if actor != null:
		cue.actor = actor
	combat_visuals.append(cue)
	if kind in COMBAT_CUES:
		combat_detected.emit(from, to)
	return cue

func record_beast_windup(from: Vector2, to: Vector2) -> void:
	record_combat_visual(from, to, &"beast_windup", 0.0)

func queue_resident_strike(attacker: TownResident, damage: float, reach: float, duel := false) -> void:
	if hero.hp <= 0.0 or not attacker.alive or pending_strikes.has(attacker):
		return
	if attacker.cultivation != null:
		var name := attacker.person_name if duel else attacker.role + " " + attacker.person_name
		var hit := receive_region_hit.bind(false, duel, name, attacker)
		queue_npc_attack(attacker, &"hero", damage, reach, hit, duel)
		return
	var release := elapsed + STRIKE_WINDUP
	attacker.show_strike(hero_point, release)
	attacker.moving = false
	pending_strikes[attacker] = {"at": release, "damage": damage, "reach": reach, "duel": duel}
	record_combat_visual(attacker.point, hero_point, &"windup", 0.0)

func resolve_resident_strikes() -> void:
	for attacker: TownResident in pending_strikes.keys():
		if not pending_strikes.has(attacker):
			continue
		var strike := pending_strikes[attacker]
		if not attacker.alive or hero.hp <= 0.0 or (strike.duel and attacker != duel_opponent):
			pending_strikes.erase(attacker)
			continue
		if elapsed < strike.at:
			continue
		pending_strikes.erase(attacker)
		if attacker.point.distance_to(hero_point) > strike.reach:
			continue
		if not strike.duel and not society.bandit_strike_clear(attacker.point, hero_point):
			continue
		record_combat_visual(attacker.point, hero_point, &"slash", 0.0)
		var attacker_name := attacker.person_name if strike.duel else attacker.role + " " + attacker.person_name
		receive_region_hit(strike.damage, attacker.point, false, strike.duel, attacker_name, attacker)
	advance_resident_fights()

func queue_npc_attack(actor: TownResident, target: Variant, _damage: float, _reach: float, hit: Callable, duel := false) -> bool:
	var cultivation := actor.cultivation
	var point := resident_target_point(target)
	if not actor.alive or cultivation == null or not point.is_finite() or not hit.is_valid():
		return false
	var fight := resident_fight(actor)
	var combat := fight.abilities
	if combat.casting >= 0 or not combat.projectiles.is_empty():
		return false
	var distance := actor.point.distance_to(point)
	var direction := actor.point.direction_to(point)
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	fight.target = target
	fight.hit = hit
	fight.duel = duel
	var ability := resident_combat_choice(actor, combat, distance)
	if ability >= 0 and combat.begin(cultivation, ability, actor.point, false,
			-direction if Cultivation.ability_kind(ability) == Cultivation.AbilityType.MOVEMENT else direction).is_empty():
		actor.show_strike(point, elapsed + combat.cast_remaining)
		actor.moving = false
		fight.cast_cue = record_combat_visual(actor.point, point, &"npc_cast", float(ability), combat.cast_remaining, actor)
		return true
	if distance > HeroAbilities.BASIC_ATTACK_RANGE or not combat.fire_basic_attack(cultivation, actor.point, direction, false):
		return false
	actor.show_strike(point, elapsed)
	return true

func resident_combat_choice(actor: TownResident, combat: HeroAbilities, distance: float) -> int:
	var cultivation := actor.cultivation
	var manual := cultivation.combat_manual()
	if manual < 0:
		return -1
	var threatened := elapsed - actor.hurt_at <= 1.8
	var attack := Cultivation.ability_id(manual, Cultivation.AbilityType.ATTACK)
	var in_range := cultivation.knows_ability(attack) and distance <= cultivation.ability_range(attack)
	if attack == Cultivation.ICE_NEEDLE and in_range and combat.empowered(attack) and cultivation.qi >= combat.cast_cost(cultivation, attack):
		return attack
	if threatened and distance < 6.0 and cultivation.qi < cultivation.max_qi() * 0.35:
		var move := Cultivation.ability_id(manual, Cultivation.AbilityType.MOVEMENT)
		if combat.cast_requirement(cultivation, move, actor.point, false).is_empty():
			return move
	if distance <= HeroAbilities.BASIC_ATTACK_RANGE and combat.guard_remaining <= 0.0:
		var guard := Cultivation.ability_id(manual, Cultivation.AbilityType.DEFENCE)
		var protect := threatened
		if guard == Cultivation.QI_GUARD:
			protect = threatened or (in_range and cultivation.qi >= cultivation.ability_cost(guard) + cultivation.ability_cost(attack))
		elif guard == Cultivation.ICE_GUARD and actor == duel_opponent:
			var casting_attack := abilities.casting >= 0 and Cultivation.ability_kind(abilities.casting) == Cultivation.AbilityType.ATTACK
			protect = threatened or not abilities.projectiles.is_empty() or casting_attack
		if protect and combat.cast_requirement(cultivation, guard, actor.point, false).is_empty():
			return guard
	var area := Cultivation.ability_id(manual, Cultivation.AbilityType.AREA)
	if cultivation.knows_ability(area) and distance <= cultivation.ability_range(area) and combat.cast_requirement(cultivation, area, actor.point, false).is_empty():
		return area
	if in_range:
		return attack
	return -1

func resume_duel_combat(combat: HeroAbilities) -> void:
	var fight := resident_fight(duel_opponent, combat)
	fight.target = &"hero"
	fight.duel = true
	fight.hit = receive_region_hit.bind(false, true, duel_opponent.person_name)
	if combat.casting >= 0:
		var duration := duel_opponent.cultivation.ability_prepare_time(combat.casting)
		fight.cast_cue = record_combat_visual(duel_opponent.point, hero_point, &"npc_cast", float(combat.casting), duration, duel_opponent)
		fight.cast_cue.at = elapsed - (duration - combat.cast_remaining)
	for shot in combat.projectiles:
		show_resident_projectile(shot, duel_opponent)
		fight.projectile_cues[shot].at = elapsed - (shot.duration - shot.remaining)

func resident_fight(actor: TownResident, restored: HeroAbilities = null) -> ResidentFight:
	if resident_fights.has(actor):
		return resident_fights[actor]
	var fight := ResidentFight.new()
	if restored != null:
		fight.abilities = restored
	fight.last_at = elapsed
	var combat := fight.abilities
	combat.region_targets = resident_ability_target.bind(actor)
	combat.region_damage = resident_ability_damage.bind(actor)
	combat.area_damage = area_strike.bind(actor)
	combat.region_strike = resident_projectile_hit.bind(actor)
	combat.projectile_launched.connect(show_resident_projectile.bind(actor))
	combat.projectile_ended.connect(hide_resident_projectile.bind(actor))
	combat.skill_impact.connect(show_resident_skill_impact)
	combat.guard_applied.connect(show_resident_guard.bind(actor))
	combat.teleported.connect(show_resident_teleport)
	resident_fights[actor] = fight
	return fight

func resident_target_point(target: Variant) -> Vector2:
	if target is Wildlife.Beast:
		return target.point if wildlife.visible_beast(target.id) == target else Vector2.INF
	if target is Dictionary:
		return wildlife.den_point(target.id)
	return wildlife_target_position(target)

func resident_ability_target(point: Vector2, reach: float, actor: TownResident) -> Dictionary:
	var target := resident_target_point(resident_fights[actor].target)
	return {"point": target} if target.is_finite() and point.distance_to(target) <= reach else {}

func resident_ability_damage(_target: Dictionary, damage: float, actor: TownResident) -> String:
	hit_resident_target(actor, resident_fights[actor], damage)
	return "Попадание"

func resident_projectile_hit(from: Vector2, to: Vector2, radius: float, damage: float, actor: TownResident) -> Dictionary:
	var fight := resident_fights[actor]
	var point := resident_target_point(fight.target)
	if not point.is_finite():
		return {}
	var contact := Geometry2D.get_closest_point_to_segment(point, from, to)
	var hit_radius := radius
	if fight.target is Wildlife.Beast:
		hit_radius += fight.target.hit_radius()
	elif fight.target is Dictionary:
		hit_radius += Wildlife.DEN_HIT_RADIUS
	if contact.distance_squared_to(point) > hit_radius * hit_radius:
		return {}
	hit_resident_target(actor, fight, damage)
	return {"point": contact, "notice": "Попадание"}

func hit_resident_target(actor: TownResident, fight: ResidentFight, damage: float) -> void:
	var target: Variant = fight.target
	fight.hit.call(damage, actor.point)
	if target is TownResident and not target.alive:
		grant_victory_knowledge(actor.cultivation, target.cultivation.rank if target.cultivation != null else 0, DUEL_KNOWLEDGE)
	elif target is Wildlife.Beast and target.hp <= 0.0:
		grant_victory_knowledge(actor.cultivation, target.rank, 10.0 if target.kind == "bear" else 8.0)
	elif target is StringName and target == &"hero" and not fight.duel and hero.hp <= 0.0:
		grant_victory_knowledge(actor.cultivation, hero.rank if hero.active_manual >= 0 else 0, DUEL_KNOWLEDGE)

func advance_resident_fights() -> void:
	for actor: TownResident in resident_fights.keys():
		var fight: ResidentFight = resident_fights.get(actor)
		if fight == null:
			continue
		if not actor.alive:
			clear_resident_fight(actor, fight)
			continue
		if fight.duel and actor != duel_opponent:
			cancel_resident_target(fight)
		if elapsed <= fight.last_at:
			continue
		var combat := fight.abilities
		var delta := elapsed - fight.last_at
		fight.last_at = elapsed
		if combat.casting >= 0 and not resident_target_point(fight.target).is_finite():
			combat.cancel()
		combat.advance(delta, actor.cultivation, actor.point, false, resident_teleport_landing.bind(actor))
		for shot: HeroAbilities.Projectile in fight.projectile_cues:
			fight.projectile_cues[shot].at = elapsed - (shot.duration - shot.remaining)
		if combat.casting < 0 and not fight.cast_cue.is_empty():
			combat_visuals.erase(fight.cast_cue)
			fight.cast_cue = {}
		move_teleporting_resident(actor, combat.teleport_destination)
		if not combat.ability_in_progress() and combat.projectiles.is_empty() and combat.guard_remaining <= 0.0 and combat.counter_remaining <= 0.0 \
				and combat.basic_cooldown <= 0.0 and combat.ability_cooldowns.count(0.0) == combat.ability_cooldowns.size():
			clear_resident_fight(actor, fight)

func clear_resident_fight(actor: TownResident, fight: ResidentFight) -> void:
	cancel_resident_target(fight)
	resident_fights.erase(actor)

func cancel_resident_target(fight: ResidentFight) -> void:
	combat_visuals.erase(fight.cast_cue)
	for cue: Dictionary in fight.projectile_cues.values():
		combat_visuals.erase(cue)
	fight.cast_cue = {}
	fight.projectile_cues.clear()
	fight.abilities.cancel()
	fight.abilities.projectiles.clear()
	fight.target = null
	fight.hit = Callable()
	fight.duel = false

func resident_guard_hit(actor: TownResident, damage: float) -> float:
	var fight: ResidentFight = resident_fights.get(actor)
	return damage if fight == null else fight.abilities.guard_hit(damage)

func try_resident_escape(actor: TownResident, previous_hp: float, threat: Vector2) -> void:
	if actor.cultivation == null or actor.cultivation.escape_id() < 0 or not threat.is_finite():
		return
	var fight := resident_fight(actor)
	if fight.abilities.try_escape(actor.cultivation, actor.point, threat, previous_hp, resident_teleport_landing.bind(actor)):
		move_teleporting_resident(actor, fight.abilities.teleport_destination)

func resident_teleport_landing(from: Vector2, direction: Vector2, distance: float, actor: TownResident) -> Vector2:
	var arena := town.arenas[duel_city].grow(-0.3) if actor == duel_opponent else Rect2()
	while distance >= 0.5:
		var proposed := from + direction * distance
		if arena.has_area() and not arena.has_point(proposed):
			distance -= 0.5
			continue
		var point := teleport_landing(from, direction, distance)
		if not point.is_finite():
			return Vector2.INF
		if society.cultivation_seat_is_open(actor, point) and (not arena.has_area() or arena.has_point(point)):
			return point
		distance = from.distance_to(point) - 0.5
	return Vector2.INF

func move_teleporting_resident(actor: TownResident, destination: Vector2) -> void:
	if not destination.is_finite() or not actor.alive:
		return
	var previous := actor.point
	actor.point = destination
	actor.path.clear()
	actor.path_index = 0
	actor.strike_at = elapsed
	actor.reset_walk_recovery()
	society.update_body_cell(actor, previous)

func show_resident_projectile(shot: HeroAbilities.Projectile, actor: TownResident) -> void:
	var from := shot.origin - HeroAbilities.PROJECTILE_OFFSET
	var to := from + shot.direction * shot.speed * shot.duration
	var ability := -1
	if shot.kind == HeroAbilities.ProjectileKind.WAVE:
		ability = HeroAbilities.QI_WAVE
	elif shot.kind == HeroAbilities.ProjectileKind.WATER_WAVE:
		ability = Cultivation.WATER_ATTACK
	resident_fights[actor].projectile_cues[shot] = record_combat_visual(from, to, &"npc_projectile", float(ability), shot.duration)

func hide_resident_projectile(shot: HeroAbilities.Projectile, actor: TownResident) -> void:
	var fight := resident_fights[actor]
	combat_visuals.erase(fight.projectile_cues.get(shot, {}))
	fight.projectile_cues.erase(shot)

func show_resident_skill_impact(ability: int, point: Vector2) -> void:
	record_combat_visual(Vector2.INF, point, &"npc_impact", float(ability))

func show_resident_guard(ability: int, duration: float, actor: TownResident) -> void:
	record_combat_visual(actor.point, actor.point, &"npc_guard", float(ability), duration, actor)

func show_resident_teleport(from: Vector2, to: Vector2, ability: int) -> void:
	record_combat_visual(from, to, &"npc_teleport", float(ability), HeroAbilities.TELEPORT_DURATION)

func show_hero_impact(source: Vector2, damage := 0.0, kind := &"hero_impact") -> void:
	hero_hurt_at = elapsed
	hero_hurt_direction = source.direction_to(hero_point)
	if damage > 0.0:
		for index in range(combat_visuals.size() - 1, -1, -1):
			var cue := combat_visuals[index]
			if elapsed - float(cue.at) > 0.10:
				break
			if cue.kind == kind and hero_point.distance_squared_to(cue.to) < 0.09:
				cue.amount += damage
				return
		record_combat_visual(source, hero_point, kind, damage)

func obtain_lord_manual(lord: TownResident, credit: bool, quote: Dictionary) -> bool:
	hero_notice = "Это предложение больше недоступно."
	if lord == null or not residents.has(lord) or not lord.alive or hero.hp <= 0 or hero_point.distance_to(lord.point) > TALK_RANGE:
		return false
	var city := lord.home_city
	var terms := Society.Contract.offer(lord)
	if terms.is_empty() or terms != quote or society.office_holder(city, &"lord") != lord or society.hero_oath.enemy_of(city):
		return false
	if hero.rank != 20 or hero.breaking_through() or hero.manual_levels[terms.book] > 0 or scrolls[terms.book] > 0:
		hero_notice = "Нужно Заложение Основ 10 и ещё не изученный мануал."
		return false
	if credit and society.hero_oath.city >= 0:
		hero_notice = "У тебя уже есть долг за мануал."
		return false
	if not credit and silver < int(terms.price):
		hero_notice = "Не хватает серебра."
		return false
	if credit:
		society.hero_oath.sign(city, terms, society.last_day)
	else:
		silver -= terms.price
		society.treasuries[city] += terms.price
	hero.learn_manual(terms.book)
	select_hero_manual(terms.book)
	hero_notice = "Изучена техника «%s». " % terms.name + (society.hero_oath.status() if credit else "Уплачено %d серебра." % terms.price)
	record_world_event(hero_notice)
	return true

func citizenship(lord: TownResident, join: bool) -> bool:
	var city := lord.home_city
	if city < 0 or lord.office != &"lord" or not residents.has(lord) or not lord.alive or hero.hp <= 0 \
			or hero_point.distance_to(lord.point) > TALK_RANGE or society.office_holder(city, &"lord") != lord:
		return false
	if admission.joined or society.hero_oath.enemy_of(city) or society.factions.enemies(society.factions.hero, city):
		hero_notice = "Присяга недоступна."
		return false
	if join and society.factions.hero != Factions.NONE:
		hero_notice = "Сначала выйди из прежней фракции у своего лорда."
		return false
	if not join and society.factions.hero != city:
		return false
	society.factions.hero = city if join else Factions.NONE
	if join and admission.pending() and admission.crimson() and society.factions.enemies(city, Factions.CRIMSON):
		admission = Admission.new()
	hero_notice = ("Ты вступил во фракцию «%s»." if join else "Ты покинул фракцию «%s».") % Town.CITY_NAMES[city]
	record_world_event(hero_notice)
	return true

func buy_village_herb(person: TownResident, kind: int, amount: int) -> bool:
	if person == null or person != society.village.elder(society) or hero.hp <= 0 or hostile_to_hero(person) \
			or hero_point.distance_to(person.point) > TALK_RANGE or person.point.distance_to(Society.Village.COUNTER) > 3.0:
		return false
	var cost := society.village.sell(kind, amount, silver, herbs)
	if cost == 0:
		hero_notice = "Не хватает серебра или трав на складе."
		return false
	silver -= cost
	hero_notice = "%s ×%d · уплачено %d серебра." % [Market.HERB_NAMES[kind], amount, cost]
	return true

func crimson_trade(person: TownResident, item: int) -> bool:
	if not residents.has(person) or not person.alive or person.faction != Town.CRIMSON_NAME or hero.hp <= 0 \
			or hero_point.distance_to(person.point) > TALK_RANGE or hostile_to_hero(person):
		return false
	var price := Factions.PRICE
	if item == -1 and person.office == &"crimson_head":
		if person.scrolls[Cultivation.CRIMSON] < 1 or hero.manual_levels[Cultivation.CRIMSON] > 0 or scrolls[Cultivation.CRIMSON] > 0:
			hero_notice = "Копия недоступна."
			return false
	elif person.office == &"crimson_brewer" and item in [0, Market.INSIGHT]:
		price = 160 if item == Market.INSIGHT else 45
		if person.medicines[item] <= 0:
			hero_notice = "Запас закончился."
			return false
	elif person.office == &"crimson_brewer" and item == -2:
		if herbs[0] < 2 or herbs[1] < 2 or herbs[2] < 2 or person.silver < 36:
			hero_notice = "Нужны по две травы каждого вида и 36 серебра у алхимика."
			return false
		for i in 3:
			herbs[i] -= 2
			person.herbs[i] += 2
		person.silver -= 36
		silver += 36
		hero_notice = "Алхимик купил шесть трав за 36 серебра."
		return true
	else:
		return false
	if silver < price:
		hero_notice = "Не хватает серебра."
		return false
	silver -= price
	person.silver += price
	if item == -1:
		person.scrolls[Cultivation.CRIMSON] -= 1
		scrolls[Cultivation.CRIMSON] += 1
		hero_notice = "В рюкзаке мануал «Сердце Багровой Звезды»."
	else:
		person.medicines[item] -= 1
		medicines[item] += 1
		hero_notice = "В рюкзаке · " + Market.MEDICINE_NAMES[item]
	return true

func request_admission(person: TownResident, branch: int) -> bool:
	if not residents.has(person) or not person.alive or hero.hp <= 0 or hero_point.distance_to(person.point) > TALK_RANGE:
		return false
	if branch == Cultivation.CRIMSON:
		if person.faction != Town.CRIMSON_NAME or person.office not in [&"crimson_head", &"crimson_elder"]:
			return false
	elif person.faction != Town.SECT_NAME or person.office not in [&"sect_head", &"elder", &"mentor"]:
		return false
	if hostile_to_hero(person) or not admission.apply(branch):
		return false
	stop_hero_meditation("")
	var place := "багровую звезду" if admission.crimson() else "мозаику"
	hero_notice = "Испытание · %s\nВстань на %s и нажми M." % [Cultivation.MANUALS[branch].name, place]
	return true

func leave_sect(person: TownResident) -> bool:
	if not admission.joined or not residents.has(person) or not person.alive or hero.hp <= 0 or hero_point.distance_to(person.point) > TALK_RANGE:
		return false
	if person.faction != admission.sect_name() or person.office not in [&"sect_head", &"elder", &"crimson_head", &"crimson_elder"]:
		return false
	if merits.task >= 0 or not merits.band.is_empty():
		hero_notice = "Сначала заверши поручение секты."
		return false
	hero_notice = "Ты покинул фракцию «%s»." % admission.sect_name()
	admission = Admission.new()
	society.factions.hero = Factions.NONE
	record_world_event(hero_notice)
	return true

func can_manage_merits(person: TownResident) -> bool:
	return admission.three_branches_member() and hero.hp > 0 and residents.has(person) and person.alive \
		and person.faction == Town.SECT_NAME and person.office in [&"mentor", &"elder", &"sect_head"] \
		and hero_point.distance_to(person.point) <= TALK_RANGE

func take_sect_order(person: TownResident, target: String, with_party := false) -> bool:
	if not can_manage_merits(person) or not society.orders.available(society.sect, society.bands, target):
		return false
	var group := Society.Orders.find_band(society.bands, target)
	var party: Array[TownResident] = []
	if with_party:
		party = society.expedition_party(group, person, true)
		if party.is_empty():
			return false
	if not merits.accept_order(target, with_party):
		return false
	if with_party:
		society.start_expedition(group, party, true)
	hero_notice = "Разгромить шайку «%s» · +%d заслуг · C" % [target, Merits.TASKS[Merits.Task.BAND].reward]
	record_world_event(hero_notice)
	return true

func sect_objective() -> String:
	if not admission.three_branches_member():
		return ""
	if merits.task == -1 and hero_point.distance_to(Town.SECT_COURT) <= 15.0:
		for target in society.orders.postings:
			if society.orders.available(society.sect, society.bands, target):
				return "Глава объявил поручение против шайки «%s». Спроси у наставника." % target
	var objective := merits.objective(herbs)
	if merits.band.is_empty() or merits.ready(herbs):
		return objective
	var group := Society.Orders.find_band(society.bands, merits.band)
	if merits.joint:
		objective += "\nОтряд · " + society.orders.assignees(society.sect)[merits.band]
	var offset: Vector2 = group.camp - hero_point
	return "%s\nЛагерь · %d м %s, %d м %s" % [objective, roundi(absf(offset.x)), "к востоку" if offset.x >= 0 else "к западу", roundi(absf(offset.y)), "к югу" if offset.y >= 0 else "к северу"]

func take_sect_task(person: TownResident, index: int) -> bool:
	if not can_manage_merits(person) or not merits.accept(index, int(elapsed / SECONDS_PER_DAY)):
		return false
	hero_notice = "%s · +%d заслуг · C\n%s" % [Merits.TASKS[index].name, Merits.TASKS[index].reward, merits.objective(herbs)]
	record_world_event("Поручение секты · " + Merits.TASKS[index].name)
	return true

func turn_in_sect_task(person: TownResident) -> bool:
	if not can_manage_merits(person) or merits.task < 0:
		return false
	var task := merits.task
	var was_inner := merits.inner()
	var reward := merits.submit(herbs, int(elapsed / SECONDS_PER_DAY))
	if reward == 0:
		return false
	hero_notice = "%s · +%d заслуг" % [Merits.TASKS[task].name, reward]
	if merits.inner() and not was_inner:
		hero_notice += "\nТы стал внутренним учеником. Библиотека секты открыта."
	record_world_event(hero_notice.replace("\n", " · "))
	return true

func redeem_medicine(person: TownResident, index: int) -> bool:
	if not can_manage_merits(person) or index < 0 or index >= Merits.MEDICINE_COSTS.size():
		return false
	var cost: int = Merits.MEDICINE_COSTS[index]
	if merits.balance < cost:
		return false
	merits.balance -= cost
	medicines[index] += 1
	hero_notice = "%s · −%d заслуг" % [Market.MEDICINE_NAMES[index], cost]
	record_world_event(hero_notice)
	return true

func study_library_manual(person: TownResident, branch: int) -> bool:
	if not can_manage_merits(person) or not merits.inner() or branch not in Cultivation.BRANCHES:
		return false
	if merits.balance < Merits.BOOK_COST or scrolls[branch] > 0 or not hero.learn_manual(branch):
		return false
	merits.balance -= Merits.BOOK_COST
	hero_notice = "Изучена техника «%s» · −%d заслуг" % [Cultivation.MANUALS[branch].name, Merits.BOOK_COST]
	record_world_event(hero_notice)
	return true

func mentor_text() -> String:
	var mentor := society.sect.find_member(&"mentor", admission.branch)
	return "Наставник · " + mentor.person_name if mentor != null else "У ветви пока нет наставника"

func lesson_available(teacher: TownResident) -> bool:
	if not admission.three_branches_member() or teacher != society.sect.find_member(&"mentor", admission.branch):
		return false
	var hour := fposmod(elapsed, SECONDS_PER_DAY) * 24.0 / SECONDS_PER_DAY
	return society.sect.period(hour) == Society.Sect.Period.LESSON and society.sect.ready(teacher, hero_point)

func attend_lesson(teacher: TownResident) -> bool:
	if not lesson_available(teacher) or hero_point.distance_to(teacher.point) > TALK_RANGE or hero.hp <= 0.0:
		return false
	var skill := Cultivation.ability_id(admission.branch, Cultivation.AbilityType.ATTACK)
	meditate_on_ability(skill)
	return hero_meditating and meditation_ability == skill

func complete_admission() -> void:
	society.factions.hero = Factions.CRIMSON if admission.crimson() else Factions.BRANCHES
	stop_hero_meditation("")
	var branch := admission.branch
	var first := hero.active_manual < 0
	if hero.learn_manual(branch):
		if scrolls[branch] > 0:
			scrolls[branch] -= 1
		var slot := 0 if first else abilities.slotted.find(-1)
		if slot >= 0:
			abilities.assign_slot(hero, slot, Cultivation.ability_id(branch, Cultivation.AbilityType.ATTACK))
	if admission.crimson():
		hero_notice = "Ты принят в секту Багровой Звезды.\nТехника · " + Cultivation.MANUALS[branch].name
	else:
		hero_notice = "Ты принят во внешние ученики · %s\n%s" % [Cultivation.MANUALS[branch].name, mentor_text()]
	record_world_event(hero_notice.replace("\n", " · "))

func toggle_hero_meditation() -> void:
	if hero.active_manual < 0 and not (admission.pending() and admission.at_trial(hero_point)):
		hero_notice = "Сначала изучи мануал в рюкзаке · B"
		return
	cancel_cast("")
	if hero_meditating:
		stop_hero_meditation("")
	else:
		start_practice(-1)

func meditate_on_ability(id: int) -> void:
	if not hero.knows_ability(id) or not Cultivation.is_active_ability(id) or hero.hp <= 0.0:
		return
	cancel_cast("")
	var same_practice := hero_meditating and meditation_ability == id
	stop_hero_meditation("")
	if not same_practice:
		start_practice(id)

func select_hero_manual(index: int) -> void:
	if index == hero.active_manual or index < 0 or index >= hero.manual_levels.size() or hero.manual_levels[index] == 0:
		return
	var practicing_manual := hero_meditating and meditation_ability < 0
	if practicing_manual:
		finish_summary(news.practice, meditation_label())
	hero.select_manual(index)
	if practicing_manual:
		news.practice = news_checkpoint()

func start_practice(id: int) -> void:
	hero_meditating = true
	meditation_ability = id
	news.practice = news_checkpoint()
	hero_notice = ""

func stop_hero_meditation(reason: String) -> void:
	admission.progress = 0.0
	if hero_meditating:
		finish_summary(news.practice, meditation_label())
		news.practice = {}
		hero_meditating = false
		meditation_ability = -1
		hero_notice = reason

func meditation_label() -> String:
	if hero_meditating and meditation_ability >= 0:
		return "Практика: " + Cultivation.ability_definition(meditation_ability).name
	return "Медитация"

func current_cave() -> int:
	return Mountains.cave_at(hero_point) if town != null else -1

func hero_lotus() -> int:
	return Mountains.lotus_at(hero_point) if town != null else -1

func hero_terrain_bonus() -> float:
	return town.terrain_bonus(hero_point) if town != null else 0.0

func hero_knowledge_rate() -> float:
	if not hero_meditating or meditation_ability >= 0:
		return 0.0
	return hero.manual_knowledge_rate(1.0, hero_terrain_bonus())

func knowledge_rate_text() -> String:
	var rate := hero_knowledge_rate()
	return "%.1f / день" % rate if rate > 0.0 else "0"

func has_training_target() -> bool:
	return has_training_target_at(hero_point)

func has_training_target_at(point: Vector2) -> bool:
	return town != null and town.building_at(point, 0.0) == -1 and Mountains.cave_at(point) < 0

func hero_can_walk_past_bodies(from: Vector2, to: Vector2) -> bool:
	return town == null or (society.hero_step_is_clear(from, to) and wildlife.hero_step_is_clear(from, to, FOOT_RADIUS))

func has_solid_ground(point: Vector2, sample_tile: Callable) -> bool:
	if town != null:
		if Town.SECT_HALL.grow(FOOT_RADIUS).has_point(point) or town.wall_at(point, FOOT_RADIUS) or town.ridge_at(point, FOOT_RADIUS) or town.statue_base_at(point, FOOT_RADIUS):
			return false
		var index := town.building_at(point, FOOT_RADIUS)
		if index >= 0:
			var interior := building_interiors[index]
			return interior != null and interior.can_walk(point, FOOT_RADIUS)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tile := Vector2i((point + corner * FOOT_RADIUS).floor())
		if sample_tile.call(tile) < Terrain.Ground.BEACH * Terrain.VARIANTS:
			return false
	return true

func teleport_landing(from: Vector2, direction: Vector2, distance: float) -> Vector2:
	if terrain == null or Mountains.cave_at(from) >= 0:
		return Vector2.INF
	var end := from + direction * distance
	var margin := Vector2.ONE * FOOT_RADIUS
	var first := Vector2i((from.min(end) - margin).floor())
	var last := Vector2i((from.max(end) + margin).floor())
	var size := last - first + Vector2i.ONE
	var ground := terrain.generate_area(first, size)
	var sample_tile := func(tile: Vector2i) -> int:
		var offset := tile - first
		return ground[offset.y * size.x + offset.x]
	while distance >= 0.5:
		var candidate := from + direction * distance
		if (town == null or not town.ridge_crossed(from, candidate, FOOT_RADIUS)) and has_solid_ground(candidate, sample_tile):
			return candidate
		distance -= 0.5
	return Vector2.INF

func cast_requirement(id: int) -> String:
	if current_cave() >= 0:
		return "В гроте боевые умения недоступны."
	if abilities.casting >= 0:
		return "Умение уже готовится."
	return abilities.cast_requirement(hero, id, hero_point, has_training_target())

func begin_ability(id: int, direction := Vector2.ZERO) -> bool:
	if current_cave() >= 0:
		hero_notice = cast_requirement(id)
		return false
	var reason := abilities.begin(hero, id, hero_point, has_training_target(), direction)
	if not reason.is_empty():
		hero_notice = reason
		return false
	stop_hero_meditation("")
	hero_notice = ""
	return true

func fire_basic_attack(direction: Vector2) -> bool:
	if current_cave() >= 0 or not abilities.fire_basic_attack(hero, hero_point, direction, has_training_target()):
		return false
	hero_strike_at = elapsed
	hero_strike_direction = direction.normalized()
	stop_hero_meditation("")
	hero_notice = ""
	return true

func cancel_cast(reason: String) -> void:
	if abilities.cancel():
		hero_notice = reason

func study_scroll(index: int) -> bool:
	var first_manual := hero.active_manual < 0
	if index >= 0 and index < scrolls.size() and scrolls[index] > 0 and hero.learn_manual(index):
		scrolls[index] -= 1
		if first_manual and Cultivation.ability_id(index, Cultivation.AbilityType.ATTACK) >= 0:
			abilities.assign_slot(hero, 0, Cultivation.ability_id(index, Cultivation.AbilityType.ATTACK))
		record_world_event("Ты изучил мануал «%s»." % Cultivation.MANUALS[index].name)
		hero_notice = "Мануал изучен. Нажми M, чтобы медитировать." if first_manual else "Мануал изучен. Выбери его для медитации."
		return true
	return false

func has_alchemist(city: int) -> bool:
	return town != null and society.office_holder(city, &"alchemist") != null

func at_market(city: int) -> bool:
	if not has_alchemist(city) or hero.hp <= 0.0:
		return false
	var vendor := society.office_holder(city, &"alchemist")
	return hero_point.distance_to(vendor.point) <= 5.0

func at_trading_post(keeper: TownResident) -> bool:
	return town != null and hero.hp > 0.0 and keeper != null and keeper.is_trading_post_keeper() \
		and society.living.has(keeper) and hero_point.distance_to(keeper.point) <= 5.0

func sell_hunt_material(keeper: TownResident, item: int) -> bool:
	if not at_trading_post(keeper):
		return false
	var price := Market.sell_hunt_material(beast_materials, item, 1)
	if price == 0:
		return false
	silver += price
	hero_notice = "Продано · %s ×1 · +%d серебра" % [BeastLoot.NAMES[item], price]
	return true

func commission_core_pill(city: int) -> bool:
	if city != Market.CORE_PILL_CITY or not at_market(city) or not market.can_brew(city, 6):
		return false
	if beast_materials[BeastLoot.Item.CORE] == 0:
		hero_notice = "Для рецепта нужно ядро зверя."
		return false
	var lotus := Market.CORE_LOTUS
	if herbs[lotus] > 0:
		herbs[lotus] -= 1
	elif market.herb_stock[city][lotus] > 0:
		market.herb_stock[city][lotus] -= 1
	else:
		hero_notice = "Для рецепта нужен Звёздный лотос."
		return false
	beast_materials[BeastLoot.Item.CORE] -= 1
	if not market.batch(city, 6, market.brewer(city)):
		hero_notice = "Варка не удалась · ингредиенты сгорели."
		return false
	hero.pills[Market.CORE_PILL_INDEX] += 1
	hero_notice = "%s готова и лежит в рюкзаке." % Cultivation.PILLS[Market.CORE_PILL_INDEX]
	return true

func heal_hero() -> void:
	if hero.injured and at_market(0):
		hero.injury.heal()
		hero_notice = "Алхимик вылечил травму."

func sell_import() -> bool:
	var city := town.city_at(hero_point) if town != null else -1
	if city <= 0 or not at_market(city) or medicines[0] <= 0:
		hero_notice = "Принеси лечебную пилюлю алхимику Чёрного или Нефритового Журавля."
		return false
	var price := market.freight_bid(0, city)
	if market.receive_freight(1, city) == 0:
		hero_notice = "В лавке нет места или серебра для закупки."
		return false
	medicines[0] -= 1
	silver += price
	hero_notice = "Продана лечебная пилюля · +%d серебра" % price
	record_world_event(hero_notice)
	return true

const Alchemy = preload("res://alchemy.gd")

func alchemy_price(id: int) -> int:
	return Alchemy.price(id)

func owns_alchemy_item(id: int) -> bool:
	if id >= 0:
		return hero.alchemy.knows(id)
	var book: int = Cultivation.ALCHEMY_BOOKS[-id - 1]
	return hero.manual_levels[book] > 0 or scrolls[book] > 0

func buy_alchemy(city: int, id: int) -> bool:
	if not Market.valid_city(city) or not at_market(city) or id not in Alchemy.stock(city) or owns_alchemy_item(id):
		return false
	var price := market.sell_alchemy(city, id, silver)
	if price == 0:
		return false
	silver -= price
	if id < 0:
		scrolls[Cultivation.ALCHEMY_BOOKS[-id - 1]] += 1
		hero_notice = "Мануал в рюкзаке · B"
	else:
		hero.alchemy.learn(id)
		hero_notice = "Изучен рецепт · " + Alchemy.title(id)
	return true

func ingredients() -> PackedInt32Array:
	var stock := herbs.duplicate()
	stock.append(beast_materials[BeastLoot.Item.CORE])
	stock.append_array(spirit_herbs)
	return stock

func brewing_blocked(id: int) -> String:
	if hero.hp <= 0 or hero.injured or hero.breaking_through() or abilities.casting >= 0 or duel_opponent != null:
		return "Нужны здоровье и покой"
	return hero.alchemy.blocked(id, hero.alchemy_level(), ingredients())

func pill_owned(id: int) -> int:
	if Market.pill_item(id) < 0:
		return 0
	return medicines[id] if id < Alchemy.MEDICINES else hero.pills[id - Alchemy.MEDICINES]

func sell_pill(city: int, id: int, expected: int) -> bool:
	if not Market.valid_city(city) or not at_market(city) or pill_owned(id) <= 0 or hero.breaking_through():
		return false
	var paid := market.receive_pill(city, id, expected)
	if paid == 0:
		hero_notice = "Цена изменилась или лавка больше не покупает эту пилюлю."
		return false
	if id < Alchemy.MEDICINES:
		medicines[id] -= 1
	else:
		hero.pills[id - Alchemy.MEDICINES] -= 1
	silver += paid
	hero_notice = "%s · продано за %d серебра." % [Alchemy.TITLES[id], paid]
	return true

func brew_pill(id: int) -> bool:
	if not brewing_blocked(id).is_empty():
		return false
	stop_hero_meditation("")
	var costs: Array = Alchemy.RECIPES[id]
	for i in herbs.size():
		herbs[i] -= costs[i]
	beast_materials[BeastLoot.Item.CORE] -= costs[4]
	for i in spirit_herbs.size():
		spirit_herbs[i] -= costs[5 + i]
	if not hero.alchemy.attempt(id, hero.alchemy_level(), rng.randi_range(0, 99)):
		hero_notice = "Варка не удалась · ингредиенты сгорели."
		return false
	if id < Alchemy.MEDICINES:
		medicines[id] += 1
	else:
		hero.pills[id - Alchemy.MEDICINES] += 1
	hero_notice = "Готово · %s · +%d опыта" % [Alchemy.title(id), Alchemy.GRADES[id]]
	return true

func market_buy(city: int, id: StringName) -> bool:
	if not at_market(city):
		hero_notice = "Подойди к алхимику."
		return false
	var offer := market.find_offer(city, id)
	if offer.is_empty():
		return false
	var index: int = offer.index
	if offer.kind == &"manual" and (scrolls[index] > 0 or hero.manual_levels[index] > 0):
		hero_notice = "Этот мануал у тебя уже есть."
		return false
	if market.buy(city, id, silver).is_empty():
		hero_notice = "Недостаточно серебра или товар закончился."
		return false
	silver -= offer.price
	match offer.kind:
		&"manual":
			scrolls[index] += 1
			record_world_event("Ты купил мануал «%s» за %d серебра." % [offer.name, offer.price])
		&"pill": hero.pills[index] += 1
		&"medicine": medicines[index] += 1
	hero_notice = "Куплено: %s · −%d серебра" % [offer.name, offer.price]
	return true

func herb_amount(kind: int) -> int:
	if kind < 0 or kind >= Market.TRADE_HERBS.size():
		return 0
	return herbs[kind] if kind < herbs.size() else spirit_herbs[kind - herbs.size()]

func sell_herbs(city: int, kind: int, quantity: int, expected := -1) -> bool:
	if not Market.valid_city(city) or not at_market(city) or quantity <= 0 or quantity > herb_amount(kind):
		return false
	var paid := market.receive_herbs(city, kind, quantity, expected)
	if paid == 0:
		hero_notice = "Проверь цену, запас серебра и свободное место в лавке."
		return false
	if kind < herbs.size():
		herbs[kind] -= quantity
	else:
		spirit_herbs[kind - herbs.size()] -= quantity
	silver += paid
	hero_notice = "Продано · %s ×%d · +%d серебра" % [Market.TRADE_HERBS[kind], quantity, paid]
	record_world_event(hero_notice)
	return true

func market_job(city: int, kind := Market.Job.LEAF) -> bool:
	if herb_contract >= 0 or not at_market(city) or not market.accept_job(city, kind):
		hero_notice = "Сейчас нет свободного заказа."
		return false
	herb_contract = city
	herb_contract_kind = kind
	hero_notice = "Заказ принят · %s. Собери траву за стенами города · E" % Market.JOBS[kind].name
	return true

func market_deliver(city: int) -> bool:
	if herb_contract != city or not at_market(city):
		return false
	var requirements: PackedInt32Array = market.active_job(city, herb_contract_kind).get("requirements", PackedInt32Array())
	var reward := market.deliver(city, herbs, herb_contract_kind)
	if reward <= 0:
		hero_notice = "Для заказа нужно больше трав."
		return false
	for index in requirements.size():
		herbs[index] -= requirements[index]
	silver += reward
	herb_contract = -1
	herb_contract_kind = Market.Job.COMMON
	hero_notice = "Травы приняты · +%d серебра" % reward
	return true

func consume_medicine(index: int) -> bool:
	if index < 0 or index >= medicines.size() or medicines[index] <= 0 or hero.hp <= 0.0:
		return false
	if index == Market.INSIGHT:
		var day := int(elapsed / SECONDS_PER_DAY)
		var previous_rank := hero.rank
		var gained := hero.take_insight(day)
		if gained <= 0.0:
			hero_notice = "До полуночи пилюли понимания не действуют." if hero.insight_value(day) == 0 else "Сейчас ты не можешь получать познание."
			return false
		medicines[index] -= 1
		hero_notice = "Пилюля понимания · +%s познания" % knowledge_amount_text(gained)
		if hero.rank > previous_rank:
			hero_notice += "\nНовая ступень · " + hero.title()
		record_world_event(hero_notice)
		return true
	var qi_medicine := Market.is_qi_medicine(index)
	if elapsed - last_qi_pill_at >= SECONDS_PER_DAY * Market.QI_TOLERANCE_HOURS / 24.0:
		qi_pill_chain = 0
	var amount := Market.medicine_amount(index, qi_pill_chain)
	var room := hero.max_qi() - hero.qi if qi_medicine else hero.max_hp() - hero.hp
	var restored := clampf(room, 0.0, amount)
	var treat := hero.injured and not qi_medicine
	if restored <= 0.0 and not treat:
		hero_notice = "Пилюля сейчас ничего не восстановит."
		return false
	medicines[index] -= 1
	if qi_medicine:
		hero.qi += restored
		qi_pill_chain += 1
		last_qi_pill_at = elapsed
	else:
		hero.hp += restored
		if treat:
			hero.injury.heal()
	hero_notice = "%s · +%.0f %s" % [Market.MEDICINE_NAMES[index], restored, "ци" if qi_medicine else "здоровья"]
	if treat:
		hero_notice = Market.MEDICINE_NAMES[index] + " · травма вылечена" + (" · +%.0f здоровья" % restored if restored > 0 else "")
	return true

func city_population(city: int) -> int:
	return society.population(city) if town != null else 0

func is_regional_land(point: Vector2) -> bool:
	if Town.SECT_HALL.has_point(point):
		return false
	return terrain.is_land_tile(Vector2i(point.floor())) and not town.wall_at(point) and not town.blocks(point) and not town.ridge_at(point) and not town.statue_base_at(point)

func explore(point: Vector2) -> void:
	var center := Vector2i((Mountains.surface(point) / FOG_CELL_SIZE).floor())
	if center == last_explored_cell:
		return
	last_explored_cell = center
	fog_cells[center] = true
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		fog_cells[center + direction] = true

func portal_keeper_at(point: Vector2) -> TownResident:
	if town == null:
		return null
	for city in town.portals.size():
		if point.distance_to(town.portals[city]) > REACH + TALK_RANGE:
			continue
		var keeper := society.portals.on_duty(city, int(elapsed / SECONDS_PER_DAY))
		if keeper != null and keeper.point.distance_to(town.portals[city]) <= REACH and keeper.point.distance_to(point) <= TALK_RANGE:
			return keeper
	return null

func use_portal(keeper: TownResident, destination: int) -> bool:
	if keeper == null or keeper != portal_keeper_at(hero_point) or keeper.office != &"portal" or not residents.has(keeper):
		hero_notice = "Подойди к дежурному управляющему порталом."
		return false
	if hero.hp <= 0.0 or hero.breaking_through() or duel_opponent != null:
		hero_notice = "Сейчас нельзя пройти через портал."
		return false
	var origin := keeper.home_city
	var fee := society.portals.fare(origin, destination)
	if fee <= 0:
		hero_notice = "Выбери другой город."
		return false
	if silver < fee:
		hero_notice = "Не хватает %d серебра. При тебе %d." % [fee - silver, silver]
		return false
	silver -= fee
	society.portals.distribute(keeper, fee, society.treasuries)
	stop_hero_meditation("")
	cancel_cast("")
	hero_point = town.portals[destination] + PORTAL_ARRIVAL_OFFSET
	explore(hero_point)
	hero_notice = "Портал · %s → %s · −%d серебра" % [Town.DESTINATIONS[origin], Town.DESTINATIONS[destination], fee]
	record_world_event(hero_notice)
	return true

func can_consume_spirit(index: int) -> bool:
	if index < 0 or index >= spirit_herbs.size() or spirit_herbs[index] <= 0 or hero.hp <= 0.0 or hero.breaking_through():
		return false
	if index == 0:
		return hero.can_gain_knowledge()
	return hero.hp < hero.max_hp() or hero.qi < hero.max_qi()

func consume_spirit(index: int) -> bool:
	if not can_consume_spirit(index):
		return false
	if index == 0:
		var previous_rank := hero.rank
		var gained := hero.gain_knowledge(45.0)
		if gained <= 0.0:
			return false
		hero_notice = "Лилия ясности · +%s познания" % knowledge_amount_text(gained)
		if hero.rank > previous_rank:
			hero_notice += "\nНовая ступень · " + hero.title()
		record_world_event(hero_notice)
	else:
		hero.hp = minf(hero.max_hp(), hero.hp + hero.max_hp() * 0.5)
		hero.qi = minf(hero.max_qi(), hero.qi + hero.max_qi() * 0.5)
		hero_notice = "Киноварная ягода · восстановление здоровья и ци"
	spirit_herbs[index] -= 1
	return true

func nearby_spirit() -> int:
	return Mountains.nearby_plant(hero_point, mountain_days, int(elapsed / SECONDS_PER_DAY), REACH)

func mountain_hint() -> String:
	var door := Mountains.nearby_door(hero_point, REACH)
	if door >= 0:
		return "выйти на склон" if current_cave() >= 0 else "войти · " + Mountains.NAMES[door]
	var spot := nearby_spirit()
	if spot >= 0:
		return "собрать · " + Mountains.HERBS[Mountains.KINDS[spot]]
	return "искать свиток в заводи" if society.manual_sites.nearby_search(hero_point, int(elapsed / SECONDS_PER_DAY), REACH) >= 0 else ""

func interact_region() -> bool:
	if town == null or hero.hp <= 0.0:
		return false
	var door := Mountains.nearby_door(hero_point, REACH)
	if door >= 0 and duel_opponent == null:
		stop_hero_meditation("")
		cancel_cast("")
		if current_cave() >= 0:
			hero_point = Mountains.DOORS[door]
			hero_notice = Town.RIDGE_NAMES[door]
		else:
			hero_point = Mountains.CENTERS[door] + Mountains.ARRIVAL
			hero_notice = Mountains.NAMES[door] + "\nМедитируй на лотосе в центре. Выход по ступеням внизу."
		return true
	var spot := nearby_spirit()
	if spot >= 0:
		var plant: int = Mountains.KINDS[spot]
		Mountains.harvest(spot, spirit_herbs, mountain_days, int(elapsed / SECONDS_PER_DAY))
		hero_notice = "%s · в рюкзаке (B)\nНовый урожай через %d дней" % [Mountains.HERBS[plant], Mountains.REGROW_DAYS]
		return true
	if current_cave() >= 0:
		return false
	var sites := society.manual_sites
	var day := int(elapsed / SECONDS_PER_DAY)
	var site := sites.nearby_search(hero_point, day, REACH)
	if site >= 0:
		if sites.search(site, day):
			scrolls[Cultivation.STAR] += 1
			hero_notice = "Под водопадом найден мануал «Звёздная Душа» · B"
			record_world_event(hero_notice)
		else:
			hero_notice = "В заводи пусто. Вернись завтра."
		return true
	for i in sites.points.size():
		if sites.books[i] < 0 or hero_point.distance_to(sites.points[i]) > REACH or not society.loot_reachable(hero_point, sites.points[i]):
			continue
		var book := sites.take(i)
		scrolls[book] += 1
		hero_notice = "У погибшего ученика найден мануал «%s» · B" % Cultivation.MANUALS[book].name
		var recipe := sites.recipe_for(i, book)
		if hero.alchemy.learn(recipe):
			hero_notice += "\nНайден рецепт · " + Alchemy.title(recipe)
		record_world_event(hero_notice)
		return true
	if hero_point.distance_to(Town.SECT_GATE) <= REACH:
		hero_notice = Town.SECT_NAME + "\nТри пути к ядру — огонь, сталь и лоза."
		if not admission.joined:
			hero_notice += "\nНабор открыт. Обратись к наставнику, старейшине или главе."
		hero_notice += "\nУ пропавших учеников в Области Журавля были мануалы трёх ветвей."
		return true
	var loot := society.take_loot(hero_point, REACH)
	if not loot.is_empty():
		silver += loot.silver
		for index in scrolls.size():
			scrolls[index] += loot.scrolls[index]
		for index in hero.pills.size():
			hero.pills[index] += loot.pills[index]
		for index in medicines.size():
			medicines[index] += loot.medicines[index]
		for index in herbs.size():
			herbs[index] += loot.herbs[index]
		var found := PackedStringArray()
		if loot.silver > 0:
			found.append("+%d серебра" % loot.silver)
		for index in Mountains.HERBS.size():
			var amount: int = loot.spirit_herbs[index]
			spirit_herbs[index] += amount
			if amount > 0:
				found.append("%s ×%d" % [Mountains.HERBS[index], amount])
		for index in BeastLoot.NAMES.size():
			var count: int = loot.beast_materials[index]
			beast_materials[index] += count
			if count > 0:
				found.append("%s ×%d" % [BeastLoot.NAMES[index], count])
		hero_notice = "Добыча: %s" % loot.name
		if not found.is_empty():
			hero_notice += " · " + ", ".join(found)
		return true
	var kind := society.collect_herb(hero_point, REACH)
	if kind < 0:
		return false
	herbs[kind] += 1
	hero_notice = "Собрано: %s" % Market.HERB_NAMES[kind]
	return true

func region_markers(bounds: Rect2) -> Array[Dictionary]:
	if town == null or current_cave() >= 0:
		return []
	var result: Array[Dictionary] = []
	if bounds.grow(5).has_point(Town.RUINS):
		result.append({"point": Town.RUINS, "type": "ruins", "label": "Руины", "ruins": true,
			"color": Color("e6c77e"), "lootable": false})
	var sites := society.manual_sites
	for i in sites.points.size():
		if sites.books[i] >= 0 and bounds.grow(5).has_point(sites.points[i]):
			result.append({"point": sites.points[i], "type": "corpse", "label": "Ученик Трёх Ветвей", "disciple": true,
				"color": Color("e6c77e"), "lootable": true, "rank": -1, "technique": "", "species": ""})
	if bounds.grow(16).has_point(Town.SECT_GATE):
		result.append({"point": Town.SECT_GATE, "type": "sect", "label": Town.SECT_NAME, "color": Color("87ceb3")})
	result.append_array(society.markers(bounds))
	result.append_array(wildlife.markers(bounds))
	return result

func try_duel() -> bool:
	if town == null or hero.hp <= 0.0 or duel_opponent != null:
		return false
	for city in town.arenas.size():
		var arena: Rect2 = town.arenas[city]
		if not arena.grow(1.0).has_point(hero_point):
			continue
		var challenger := society.closest_person(hero_point, 70.0, func(person: TownResident) -> bool:
			if person.task in Society.TRADE_ERRANDS or person.task in Society.Village.TASKS:
				return false
			return person.home_city == city and person.cultivation != null and person.health() > 1.0 and person.office.is_empty() and person.contract_city < 0 and person.rival == null and person.den_order < 0 and not hostile_to_hero(person))
		if challenger == null:
			hero_notice = "На арене пока нет свободного соперника."
			return true
		duel_opponent = challenger
		duel_city = city
		stop_hero_meditation("")
		cancel_cast("")
		hero_point = town.duel_pad(city, false)
		challenger.activity = "Выходит на арену"
		challenger.managed = true
		challenger.task = &"duel"
		society.route_to(challenger, town.duel_pad(city, true), city)
		next_duel_hit = -1.0
		hero_notice = "Дождись %s на противоположной отметке." % challenger.person_name
		return true
	return false

func advance_duel() -> void:
	if duel_opponent == null:
		return
	var arena: Rect2 = town.arenas[duel_city]
	if not duel_opponent.alive or not arena.grow(1.0).has_point(hero_point):
		if duel_opponent.alive and next_duel_hit >= 0.0:
			remember_meeting(duel_opponent)
			duel_opponent.memory.duel = Memory.Duel.FORFEIT
			hero_notice = "Ты покинул арену и уступил в поединке."
			record_world_event(duel_opponent.person_name + " · " + hero_notice)
		finish_duel()
		return
	if next_duel_hit < 0.0:
		if duel_opponent.point.distance_to(town.duel_pad(duel_city, true)) > 0.35:
			return
		if hero_point.distance_to(town.duel_pad(duel_city, false)) > 0.35:
			hero_notice = "Встань на южную отметку, чтобы начать поединок."
			return
		next_duel_hit = elapsed + 1.3
		duel_opponent.activity = "Сражается на арене"
		hero_notice = "Поединок начался. Выход за границу означает сдачу."
		record_world_event("Ты начал поединок. Соперник — %s." % duel_opponent.person_name)
	if hero.hp <= 1.0 or duel_opponent.health() <= 1.0:
		remember_meeting(duel_opponent)
		if duel_opponent.health() <= 1.0 and hero.hp > 1.0:
			duel_opponent.memory.duel = Memory.Duel.HERO_WON
			var reward := gain_victory_knowledge(duel_opponent.cultivation.rank)
			hero_notice = "Ты победил в поединке. " + victory_knowledge_text(reward)
		else:
			duel_opponent.memory.duel = Memory.Duel.RESIDENT_WON
			hero_notice = "Ты уступил в поединке."
			if hero.hp <= 1.0 and duel_opponent.health() > 1.0:
				grant_victory_knowledge(duel_opponent.cultivation, hero.rank if hero.active_manual >= 0 else 0, DUEL_KNOWLEDGE)
		record_world_event(duel_opponent.person_name + " · " + hero_notice)
		finish_duel()
		return
	var distance := duel_opponent.point.distance_to(hero_point)
	if distance < DUEL_MIN_SPACING and duel_opponent.path.is_empty():
		var bounds := arena.grow(-1.0)
		var retreat := duel_opponent.point + hero_point.direction_to(duel_opponent.point) * 5.0
		retreat = retreat.clamp(bounds.position, bounds.end)
		if retreat.distance_to(hero_point) < DUEL_MIN_SPACING + 1.0:
			for corner: Vector2 in [bounds.position, bounds.end, Vector2(bounds.position.x, bounds.end.y), Vector2(bounds.end.x, bounds.position.y)]:
				if corner.distance_squared_to(hero_point) > retreat.distance_squared_to(hero_point):
					retreat = corner
		duel_opponent.path = PackedVector2Array([retreat])
	elif elapsed >= next_duel_hit and distance <= DUEL_ATTACK_RANGE and arena.has_point(duel_opponent.point):
		next_duel_hit = elapsed + 1.3
		queue_resident_strike(duel_opponent, duel_opponent.strength() * 0.24, DUEL_ATTACK_RANGE, true)

func duel_blocks_step(from: Vector2, to: Vector2) -> bool:
	if duel_opponent == null:
		return false
	var distance := to.distance_squared_to(duel_opponent.point)
	return distance < 2.0 * 2.0 and distance < from.distance_squared_to(duel_opponent.point)

func finish_duel() -> void:
	if duel_opponent != null:
		pending_strikes.erase(duel_opponent)
		if resident_fights.has(duel_opponent):
			cancel_resident_target(resident_fights[duel_opponent])
		duel_opponent.task = &"idle"
		duel_opponent.path.clear()
		duel_opponent.path_index = 0
		duel_opponent = null
	duel_city = -1
	next_duel_hit = 0.0

func find_wildlife_target(point: Vector2, radius: float, cultivators_only: bool) -> Variant:
	var person := society.closest_wildlife_person(point, radius, func(candidate: TownResident) -> bool:
		return not cultivators_only or candidate.cultivation != null)
	if hero.hp > 0.0 and current_cave() < 0 and (not cultivators_only or hero.active_manual >= 0) and point.distance_to(hero_point) < radius:
		if person == null or hero_point.distance_squared_to(point) < person.point.distance_squared_to(point):
			return &"hero"
	if person != null and person.task == &"merchant" and not cultivators_only:
		var guard := society.intercept_beast(person, point, radius)
		if guard != null:
			return guard
	return person

func wildlife_target_position(target: Variant) -> Vector2:
	if target is StringName and target == &"hero":
		return hero_point if hero.hp > 0.0 and current_cave() < 0 else Vector2.INF
	if target is TownResident and target.alive and target.task not in Mountains.INDOOR_TASKS:
		return target.point
	return Vector2.INF

func wildlife_hit_target(target: Variant, damage: float, source: Vector2) -> void:
	if target is StringName and target == &"hero":
		var beast := wildlife.beast_at(source, 1.0)
		var name: String = Wildlife.SPECIES_NAMES.get(beast.get("type"), "Дикий зверь")
		receive_region_hit(damage, source, true, false, name)
	elif target is TownResident:
		if (target.paid_guard or target.task == &"escort") and target.cultivation == null:
			queue_guard_counterattack(source, target.strength() * 0.3, target)
		society.damage_person(target, damage, true, false, "", source)
		if target.alive and target.cultivation != null and not target.meditating and not target.cultivation.breaking_through():
			queue_guard_counterattack(source, target.strength() * 0.3, target)

func wildlife_hit_city(city: int, damage: float, source: Vector2) -> void:
	var defender := society.closest_wildlife_person(source, 35.0, func(person: TownResident) -> bool: return person.home_city == city)
	if defender != null:
		society.damage_person(defender, damage, true, false, "", source)
	var guard := society.closest_wildlife_person(source, 10.0, func(person: TownResident) -> bool: return person.paid_guard and person.home_city == city)
	if guard != null:
		queue_guard_counterattack(source, guard.strength() * 0.3, guard)

func queue_guard_counterattack(source: Vector2, damage: float, guard: TownResident = null) -> void:
	var beast := wildlife.beast_at(source, 1.0)
	if not beast.is_empty():
		if guard != null and guard.cultivation != null:
			var enemy := wildlife.visible_beast(beast.id)
			if enemy != null:
				queue_npc_attack(guard, enemy, damage, HeroAbilities.BASIC_ATTACK_RANGE, resolve_beast_counter.bind(enemy, guard))
			return
		guard_counterattacks.append({"type": beast.type, "id": beast.id, "damage": damage})
		if guard != null:
			society.show_strike(guard, source, guard.point.distance_to(source) > 2.7)

func resolve_beast_counter(amount: float, _from: Vector2, enemy: Wildlife.Beast, guard: TownResident) -> void:
	wildlife.strike_target(enemy.kind, enemy.id, amount, floori(elapsed / SECONDS_PER_DAY), guard)

func combat_status() -> Dictionary:
	return {"point": hero_point, "alive": hero.hp > 0.0 and current_cave() < 0, "cultivates": hero.active_manual >= 0,
		"combat_strength": Society.combat_strength(hero.attack(), hero, hero.hp)}

func receive_region_hit(damage: float, source: Vector2, from_animals := false, nonlethal := false, attacker := "", killer: TownResident = null) -> void:
	if hero.hp <= 0.0 or current_cave() >= 0:
		return
	var before := hero.hp
	var reduced := abilities.guard_hit(maxf(1.0, damage - hero.absorption()))
	var losses := hero.take_qi_damage(reduced, 1.0 if nonlethal else 0.0)
	if losses.x > 0.0:
		show_hero_impact(source, losses.x, &"hero_qi_impact")
	if losses.y > 0.0:
		show_hero_impact(source, losses.y)
	stop_hero_meditation("")
	hero_notice = "Потеряно " + damage_text(losses)
	if not attacker.is_empty():
		hero_notice = attacker + " · −" + damage_text(losses)
	if losses.y > 0.0 and not nonlethal:
		hero.injury.after_hit(hero.hp, hero.max_hp())
		if hero.injured:
			hero_notice += "\n" + hero.injury.description()
	if hero.hp > 0.0 and not nonlethal and abilities.try_escape(hero, hero_point, source, before, teleport_landing):
		hero_point = abilities.teleport_destination
		hero_notice = Cultivation.ability_definition(abilities.teleport_ability).name
	if hero.hp > 0.0:
		return
	finish_duel()
	cancel_cast("")
	hero.cancel_breakthrough()
	if society.hero_oath.bounty > 0:
		if killer != null and killer.alive:
			killer.silver += society.hero_oath.claim()
		else:
			society.treasuries[society.hero_oath.city] += society.hero_oath.claim()
	var body := society.add_remains(hero_point, "Странник", silver, scrolls, hero.pills, medicines, herbs, from_animals)
	body.rank = hero.rank if hero.active_manual >= 0 else 0
	body.technique = hero.technique_name()
	body.spirit_herbs = spirit_herbs.duplicate()
	spirit_herbs.fill(0)
	body.beast_materials = beast_materials.duplicate()
	silver = 0
	scrolls.fill(0)
	hero.pills.fill(0)
	medicines.fill(0)
	herbs.fill(0)
	beast_materials.fill(0)
	hero_notice = "Ты погиб. Скоро вернёшься к пристани." if attacker.is_empty() else "Ты погиб. Последний удар: %s." % attacker
	var cause := "Ты погиб от нападения зверя" if from_animals else "Ты погиб в бою"
	record_world_event(cause + (". Последний удар: %s." % attacker if not attacker.is_empty() else "."))
	recover_hero_at = elapsed + 8.0

func hostile_to_hero(person: TownResident) -> bool:
	if society.factions.enemies(society.factions.hero, Factions.of(person)):
		return true
	if person.oath.deserted >= 0 or (person.paid_guard and society.hero_oath.enemy_of(person.home_city)):
		return true
	return (person == duel_opponent and next_duel_hit >= 0.0) or person.role == "Бандит"

func region_target(point: Vector2, radius: float) -> Dictionary:
	var best := radius * radius
	var selected := {}
	var opponent := society.closest_person(point, radius, hostile_to_hero)
	if opponent != null:
		best = point.distance_squared_to(opponent.point)
		selected = {"type": "person", "person": opponent, "point": opponent.point}
	for candidate in wildlife.markers(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)):
		if candidate.type == "den":
			continue
		var distance := point.distance_squared_to(candidate.point)
		if distance < best:
			best = distance
			selected = candidate
	return selected

func area_strike(point: Vector2, radius: float, damage: float, actor: TownResident = null) -> int:
	var hits := 0
	var primary: Variant = null
	if actor != null:
		var fight := resident_fights[actor]
		primary = fight.target
		if point.distance_to(resident_target_point(primary)) <= radius:
			hit_resident_target(actor, fight, damage)
			hits += 1
		if fight.duel:
			return hits
	for person in residents.duplicate():
		if person == actor or person == primary or not person.alive or point.distance_to(person.point) > radius:
			continue
		if actor == null:
			if hostile_to_hero(person) and not region_damage({"type": "person", "person": person}, damage).is_empty():
				hits += 1
		elif person.role == "Бандит" and actor.role != "Бандит":
			society.damage_person(person, damage, false, false, actor.person_name, point, actor.merits, actor)
			hits += 1
	for marker in wildlife.markers(Rect2(point - Vector2.ONE * radius, Vector2.ONE * (radius * 2.0))):
		if marker.type == "den" or point.distance_to(marker.point) > radius:
			continue
		if actor == null:
			if not region_damage(marker, damage).is_empty():
				hits += 1
		elif wildlife.visible_beast(marker.id) != primary and wildlife.strike_target(marker.type, marker.id, damage, int(elapsed / SECONDS_PER_DAY)):
			hits += 1
	return hits

func region_strike(from: Vector2, to: Vector2, width: float, damage: float) -> Dictionary:
	var target := wildlife.target_in_segment(from, to, width)
	var first := INF if target.is_empty() else from.distance_squared_to(target.point)
	for person in residents:
		if not person.alive or not hostile_to_hero(person):
			continue
		var collision := Geometry2D.get_closest_point_to_segment(person.point, from, to)
		var distance := from.distance_squared_to(collision)
		if person.point.distance_squared_to(collision) <= width * width and distance < first:
			first = distance
			target = {"type": "person", "person": person, "point": person.point}
	if target.is_empty():
		return {}
	var notice := region_damage(target, damage)
	return {"point": target.point, "notice": notice} if not notice.is_empty() else {}

func region_damage(target: Dictionary, damage: float) -> String:
	var day := int(elapsed / SECONDS_PER_DAY)
	if target.type == "person":
		var person: TownResident = target.person
		if not person.alive or not hostile_to_hero(person):
			return ""
		var duel := person == duel_opponent
		var before := person_resources(person)
		society.damage_person(person, damage, false, duel, "атака странника", hero_point, merits, null, true)
		if not person.alive:
			var reward := person.oath.claim()
			if reward > 0:
				silver += reward
				record_world_event("Награда за беглеца %s · %d серебра." % [person.person_name, reward])
			var rank := person.cultivation.rank if person.cultivation != null else 0
			return record_outdoor_victory(person.person_name, rank, DUEL_KNOWLEDGE)
		return "%s · −%s" % [person.person_name, damage_text(before - person_resources(person))]
	var beast := wildlife.visible_beast(target.id) if target.type != "den" else null
	var before := Vector2(beast.qi, beast.hp) if beast != null else Vector2.ZERO
	if not wildlife.strike_target(target.type, target.id, damage, day):
		return ""
	if beast == null:
		return "%s · %.0f урона" % [target.get("label", "Логово"), damage]
	if beast.hp <= 0.0:
		return record_outdoor_victory(beast.display_name(), beast.rank, 10.0 if beast.kind == "bear" else 8.0)
	return "%s · −%s" % [beast.display_name(), damage_text(before - Vector2(beast.qi, beast.hp))]

func show_beast_damage(point: Vector2, losses: Vector2) -> void:
	if losses.x > 0.0:
		record_combat_visual(Vector2.INF, point, &"qi_impact", losses.x)
	if losses.y > 0.0:
		record_combat_visual(Vector2.INF, point, &"impact", losses.y)

func add_beast_remains(beast: Wildlife.Beast) -> void:
	var body := society.add_remains(beast.point, beast.display_name(), 0, Cultivation.empty_scrolls(),
		PackedInt32Array([0, 0]), PackedInt32Array([0, 0, 0, 0, 0]), PackedInt32Array([0, 0, 0, 0]))
	body.rank = beast.rank
	body.technique = Wildlife.BEAST_HEART if beast.rank > 0 else ""
	body.species = beast.kind
	body.beast_id = beast.id
	body.beast_materials = BeastLoot.drops(beast.kind, beast.rank)

func gain_victory_knowledge(opponent_rank: int, base := DUEL_KNOWLEDGE) -> float:
	return grant_victory_knowledge(hero, opponent_rank, base)

static func grant_victory_knowledge(cultivator: Cultivation, opponent_rank: int, base: float) -> float:
	return cultivator.gain_knowledge(clampf(base + (opponent_rank - cultivator.rank) * 2.0, 2.0, 20.0))

func record_outdoor_victory(opponent: String, rank: int, base: float) -> String:
	var learned := gain_victory_knowledge(rank, base)
	var notice := "Победа · %s. %s" % [opponent, victory_knowledge_text(learned)]
	record_world_event(notice)
	return notice

func victory_knowledge_text(amount: float) -> String:
	if amount > 0.0:
		return "+%s познания (%s)." % [knowledge_amount_text(amount), hero.technique_name()]
	if hero.active_manual < 0:
		return "Изучи мануал, чтобы получать познание."
	if hero.injured:
		return "Травма мешает получать познание."
	return "Сейчас эта техника не может получить познание."

static func person_resources(person: TownResident) -> Vector2:
	return Vector2(person.cultivation.qi if person.cultivation != null else 0.0, person.health())

static func damage_text(losses: Vector2) -> String:
	if losses.x > 0.0 and losses.y > 0.0:
		return "%.0f ци и %.0f ХП" % [losses.x, losses.y]
	return "%.0f ци" % losses.x if losses.x > 0.0 else "%.0f ХП" % losses.y

static func knowledge_amount_text(amount: float) -> String:
	return String.num(amount, 1).trim_suffix(".0").replace(".", ",")

func break_through(use_pill := true) -> void:
	if not hero.begin_breakthrough(elapsed, use_pill, hero_lotus() >= 0):
		return
	stop_hero_meditation("")
	cancel_cast("")
	hero_notice = ""

func finish_hero_breakthrough() -> void:
	var method := "без пилюли" if hero.natural_attempt else "с пилюлей"
	var result := hero.finish_breakthrough(elapsed, rng)
	if result == Cultivation.Transition.SUCCEEDED:
		record_combat_visual(Vector2.INF, hero_point, &"breakthrough_success", float(hero.realm()))
		hero_notice = "Прорыв удался. " + hero.title()
		record_world_event("Большой прорыв %s · %s." % [method, hero.title()])
	elif result == Cultivation.Transition.FAILED:
		record_combat_visual(Vector2.INF, hero_point, &"breakthrough_failed", float(hero.realm()))
		record_world_event("Большой прорыв %s не удался." % method)
		hero_notice = "Прорыв не удался. " + hero.injury.description() if hero.injured \
			else "Прорыв не удался. Продолжи медитацию, чтобы подготовиться заново."
