extends RefCounted

const Roster = preload("res://crane_settlements.gd")

signal combat_detected(from: Vector2, to: Vector2)

const Terrain = preload("res://terrain_generator.gd")
const Town = preload("res://region17_town.gd")
const Admission = preload("res://sect_admission.gd")
const Yin=preload("res://yin_hero.gd")
const Merits = preload("res://sect_merits.gd")
const TownResident = preload("res://town_resident.gd")
const BuildingInterior = preload("res://building_interior.gd")
const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const Market = preload("res://region_market.gd")
const Society = preload("res://region_society.gd")
const Distant = preload("res://distant_regions.gd")
const Factions = preload("res://regional_factions.gd")
const Memory = preload("res://hero_memory.gd")
const WorldNews = preload("res://world_news.gd")
const TALK_RANGE := 2.4
const Wildlife = preload("res://region_wildlife.gd")
const Mountains = preload("res://mountain_sites.gd")
const Sense = preload("res://spirit_sense.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const SECONDS_PER_DAY := Society.DAY
const Calendar = preload("res://world_calendar.gd")
const Life = preload("res://lifespan.gd")
var hero_life := Life.new()
var ended_by_breakthrough := false
const LEGACY_SECONDS_PER_DAY := 60.0
const START_TIME := SECONDS_PER_DAY / 3.0
const FOOT_RADIUS := 0.20
const STARTING_SILVER := Society.ARRIVAL_SILVER
static var CITY_CAPACITIES := Society.CAPACITIES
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
const Transport = preload("res://road_transport.gd")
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
const Province = preload("res://settled_province.gd")
var provinces := {}
const RegionContext=preload("res://region_context.gd")
var context:=RegionContext.new()

func region_at(point:Vector2) -> int:
	return context.region_at(point)

var crossing: Province.Crossing:
	get:
		return provinces[Terrain.Winter.ID].crossing if town!=null and provinces.has(Terrain.Winter.ID) else null
const Migration=preload("res://regional_migration.gd")
var migration:=Migration.new()
var distant := Distant.new()
var relations: Distant.Relations:
	get: return distant.relations
var region_layout: Array = []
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
const Mines = Society.Mines
var ore := Mines.empty()
var wares := Society.Specialties.empty()
var mining_site := -1
var mining_until := 0.0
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
const Equipment = Cultivation.Equipment
const Flight = preload("res://spirit_flight.gd")
var flights: Array[Flight] = []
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

func connect_souls() -> void:
	var north=Yin.branch(self)
	if north==null:return
	var archive=north.yin.transfers
	for area in provinces.values():area.bodies.receiver=archive
	migration.bodies.receiver=archive
	society.bodies.receiver=archive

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
	hero_life.start_hero(seed)
	ended_by_breakthrough = false
	rng.seed = int(seed)
	elapsed = START_TIME
	region_layout = world.regions
	distant = Distant.new()
	provinces.clear()
	for id in terrain.provinces:
		provinces[id] = Province.new(terrain.provinces[id],floori(elapsed/SECONDS_PER_DAY))
	distant.setup(region_layout, int(seed), elapsed / SECONDS_PER_DAY, SECONDS_PER_DAY, Town.REGION if town != null else -1, provinces.keys())
	regional_day=null
	migration=Migration.new()
	migration.setup(region_layout,terrain.coast,distant)
	context.build(town,provinces,migration)
	hero = Cultivation.new(1, 1.0, false)
	hero.gear.owned[0] = 1
	hero.gear.owned[Equipment.JADE] = 1
	abilities = HeroAbilities.new()
	market = Market.new()
	society = Society.new()
	connect_souls()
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
	ore = Mines.empty()
	wares = Society.Specialties.empty()
	mining_site = -1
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
		society.now = elapsed
		society.manual_sites.generate(town, region_outline, is_regional_land)
		society.grove.setup(town, is_regional_land, society.manual_sites.star_seed)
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
	population.geography=context
	population.npc_attack = queue_npc_attack
	population.npc_guard_hit = resident_guard_hit
	population.npc_escape = try_resident_escape
	population.mountain_days = mountain_days
	population.orders.hero = merits
	population.hero_profile = current_hero
	population.hero_age = current_hero_age
	population.economy.dissolved.connect(lose_school)
	population.families.hero_inherits.connect(receive_estate)
	population.order_notice.connect(show_order_notice)
	population.event_recorded.connect(record_world_event)
	population.news_recorded.connect(record_news)
	population.combat_visual.connect(record_combat_visual)

func bind_combat() -> void:
	if crossing!=null:
		society.border_response=crossing.border.response
		crossing.siege.vault=society.raid_objective(0,"treasury")
		society.border_response.city_alert=crossing.siege.alarms[0]*society.DAY
	abilities.region_targets = region_target
	abilities.region_strike = region_strike
	abilities.region_damage = region_damage
	abilities.area_damage = area_strike
	abilities.lake.connect_world(self)

const RegionalDay=preload("res://regional_day.gd")
const DAILY_US:=2400
var regional_day:RegionalDay
var realtime_step:=false
var last_slice:=-1

func advance_frame(delta:float,speaker:TownResident=null) -> void:
	realtime_step=true
	advance(delta,speaker)
	realtime_step=false

func advance_regions(budget_us:=0) -> void:
	var date := elapsed / SECONDS_PER_DAY
	var until:=Time.get_ticks_usec()+budget_us
	while regional_day!=null or migration.day<floori(date):
		if regional_day==null:regional_day=RegionalDay.new(self)
		if regional_day.step(self):regional_day=null
		if budget_us>0 and regional_day!=null and Time.get_ticks_usec()>=until:return
	distant.advance(date)

func province_news(area:Province,count:int) -> void:
	if area.lake:
		for note in area.legends.events:
			record_world_event(note)
		area.legends.events.clear()
	if area.crossing==null:return
	var arrivals := area.crossing.south_visits-count
	if arrivals>0:
		var names := PackedStringArray()
		for guest in area.crossing.explorers:
			if area.crossing.explorers[guest]+area.crossing.walk_days(guest)==area.day:
				names.append(area.people[guest].name)
		var who := ", ".join(names) if names.size()==arrivals else "Путешественники · %d" % arrivals
		record_world_event("Из Вечной Зимы через древнюю формацию · "+who)

func save_state() -> Dictionary:
	advance_regions()
	if crossing!=null:
		crossing.prune(society)
	var saved_provinces := {}
	for id in provinces:
		saved_provinces[id] = provinces[id].save_state()
	var region := {}
	if town != null:
		region = {"layout": Town.Network.LAYOUT, "society": society.save_state(), "wildlife": wildlife.save_state(society.all_people)}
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
		"hero_life": hero_life.save_state(),
		"admission": admission.save_state(),
		"merits": merits.save_state(),
		"abilities": abilities.save_state(),
		"market": market.save_state(),
		"wares":wares.duplicate(),"ore":ore.duplicate(),
		"beast_materials": beast_materials.duplicate(),
		"spirit_herbs": spirit_herbs.duplicate(), "mountain_days": mountain_days.duplicate(),
		"world_events": world_events.duplicate(),
		"news": news.save_state(),
		"region": region,
		"migration":migration.save_state(),"provinces": saved_provinces, "region_wars":relations.wars.duplicate(),
		"distant": distant.areas.duplicate(true),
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
	var saved_ore: Variant = Mines.unpack(state.get("ore",Mines.empty()))
	var saved_wares: Variant = state.get("wares",Society.Specialties.empty())
	if saved_materials == null or not Mines.valid(saved_ore) or not TownResident.valid_stack(saved_wares,2):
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
	if not region is Dictionary or (town != null and region.get("layout") != Town.Network.LAYOUT):
		return false
	var restored_society := Society.new()
	var restored_wildlife := Wildlife.new()
	if town != null:
		initialize_region(restored_society, restored_market, restored_wildlife)
		restored_society.orders.hero = restored_merits
		if not restored_society.restore_state(region.get("society")) or not restored_wildlife.restore_state(region.get("wildlife"), restored_society.all_people):
			return false
		if not restored_society.expeditions.lives.valid_contracts(restored_society,restored_hero):
			return false
		if restored_society.transport.mode == Transport.Mode.WAGON and (fields.hero_meditating or restored_hero.hp <= 0):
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
	if restored_admission.branch >= 0 and restored_society.economy.books[restored_admission.side()].closed:
		return false
	if restored_admission.joined:
		restored_society.factions.hero = restored_admission.side()
	elif restored_society.factions.hero in Roster.sect_ids:
		return false
	var remote := Distant.new()
	var saved_day: float = fields.elapsed / saved_day_length
	var restored_life := Life.new()
	restored_life.start_hero(seed)
	if state.has("hero_life"):
		if not restored_life.restore(state.hero_life, int(saved_day), true):
			return false
	var saved_provinces: Variant = state.get("provinces",{})
	if not saved_provinces is Dictionary or (saved_day_length == SECONDS_PER_DAY and saved_provinces.size()!=terrain.provinces.size()):
		return false
	var restored_provinces := {}
	for id in terrain.provinces:
		var region_state := Province.new(terrain.provinces[id],floori(saved_day))
		if saved_day_length == SECONDS_PER_DAY and not region_state.restore(saved_provinces.get(id)):
			return false
		if region_state.crossing != null and (not restored_society.ties.valid_north(region_state.people.size()) or not region_state.crossing.valid_visitors(restored_society)):
			return false
		restored_provinces[id] = region_state
	remote.setup(region_layout, int(seed), saved_day, SECONDS_PER_DAY, Town.REGION if town != null else -1, restored_provinces.keys())
	if not remote.relations.restore(state.get("region_wars",remote.relations.wars)):
		return false
	var restored_migration:=Migration.new()
	restored_migration.setup(region_layout,terrain.coast,remote)
	if state.has("migration") and saved_day_length == SECONDS_PER_DAY:
		if not restored_migration.restore(state.migration,floori(saved_day)): return false
	else:
		restored_migration.day=floori(saved_day)
	if state.has("distant") and saved_day_length == SECONDS_PER_DAY and not remote.restore(state.distant, saved_day):
		return false
	for area in restored_provinces.values():
		if area.yin==null:continue
		if area.yin.council.hero!="":
			if area.yin.council.hero!=restored_society.families.hero_uid() or area.yin.community.leader=="" or restored_admission.joined or restored_society.factions.hero!=Factions.NONE or not restored_migration.realms.seat.is_empty():return false
		if area.yin.hero.is_empty():continue
		if area.yin.archive.tablets[area.yin.hero.cell].uid!=restored_society.families.hero_uid():return false
		if restored_admission.joined or restored_society.factions.hero!=Factions.NONE or restored_hero.manual_levels[Cultivation.YIN]<1 or not restored_migration.realms.seat.is_empty():return false
		Yin.Art.bind(restored_hero,area.yin.hero.puppet)
		if restored_hero.consciousness()<restored_hero.gear.used:return false
	if not restored_migration.unique_owners(restored_society,restored_provinces,remote,restored_hero):return false
	if not restored_migration.growth.apply(restored_society,restored_provinces):return false
	if town!=null and not restored_migration.domains.valid_owners(restored_migration.growth.areas[Town.REGION],restored_society.bands):return false
	if not restored_migration.realms.seat.is_empty() and (restored_society.factions.hero!=Factions.NONE or restored_admission.joined):return false
	for id in restored_migration.growth.areas:
		for v in restored_migration.growth.areas[id].villages:
			if not v.locals.is_empty() and (id!=Town.REGION or town==null or v.locals.max()>=restored_society.all_people.size()):return false
	regional_day=null
	migration=restored_migration
	provinces = restored_provinces
	context.build(town,provinces,migration)
	distant = remote
	hero_life = restored_life
	ended_by_breakthrough = false
	Snapshot.apply(self, fields, SAVE_FIELDS)
	admission = restored_admission
	merits = restored_merits
	herb_contract_kind = saved_job
	spirit_herbs = plants.duplicate()
	mountain_days = harvest.duplicate()
	ore = saved_ore.duplicate()
	wares = saved_wares.duplicate()
	mining_site = -1
	beast_materials = saved_materials
	clear_combat_visuals()
	world_events.assign(saved_events)
	world_events_revision += 1
	rng.state = state.rng_state
	hero = restored_hero
	abilities = restored_abilities
	market = restored_market
	society = restored_society
	connect_souls()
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
		if not counter is Dictionary or not counter.get("defender",-1) is int or not counter.get("type") is String or not counter.get("id") is int or not counter.get("damage") is float:
			return false
	return true

func life_ended() -> bool:
	return hero_life.death_day >= 0

func advance(delta: float, talking_to: TownResident = null) -> void:
	if life_ended():
		return
	var deadline := hero_life.last_day(hero) * SECONDS_PER_DAY
	var previous_day := int(elapsed / SECONDS_PER_DAY)
	var advanced := false
	# Resolve the charge at its exact time. Success may extend life and failure
	# can exhaust it even when a large time step would cross another midnight.
	if hero.breaking_through() and hero.breakthrough_finish_at < deadline and hero.breakthrough_finish_at <= elapsed + delta:
		var first := maxf(hero.breakthrough_finish_at - elapsed, 0.0)
		advance_world(first, talking_to)
		advanced = true
		if life_ended():
			return
		delta -= first
		deadline = hero_life.last_day(hero) * SECONDS_PER_DAY
	if elapsed + delta >= deadline:
		hero.cancel_breakthrough()
		if deadline > elapsed:
			advance_world(deadline - elapsed, talking_to)
		end_life()
		return
	if not advanced or delta > 0.0:
		advance_world(delta, talking_to)
	var day := int(elapsed / SECONDS_PER_DAY)
	if day > previous_day:
		var left := hero_life.last_day(hero) - day
		if left in [Life.YEAR, Calendar.DAYS_PER_SEASON, 1]:
			hero_notice = "Срок жизни подходит к концу. " + hero_life.remaining(day, hero)
			record_world_event(hero_notice)

func lose_school(side: int) -> void:
	if admission.branch < 0 or admission.side() != side:
		return
	admission = Admission.new()
	merits = Merits.new()
	society.orders.hero = merits
	society.pharmacy.balances = Roster.sect_counters()
	hero_notice = "Секта распалась. Изученные техники остались с тобой."

func current_hero_age(day: int) -> int:
	return hero_life.age(day)

func current_hero() -> Cultivation:
	return hero

func receive_estate(estate: Dictionary) -> void:
	silver += estate.silver
	var bags := {"wares":wares,"ore":ore,"artifacts":hero.gear.owned,"scrolls":scrolls,"pills":hero.pills,"medicines":medicines,"herbs":herbs,
		"beast_materials":beast_materials,"spirit_herbs":spirit_herbs,"longevity":hero_life.goods}
	for key in bags:
		for i in bags[key].size():
			bags[key][i] += estate[key][i]

func succeed_hero() -> bool:
	if not life_ended():
		return false
	var heir := society.families.heir(society.last_day)
	if heir == null:
		return false
	if merits.joint and not merits.band.is_empty():
		society.recall_party(merits.band)
	if not migration.realms.seat.is_empty():migration.realms.resign(migration)
	var old_pills := hero.pills.duplicate()
	var old_goods := hero_life.goods.duplicate()
	var old_items := hero.gear.owned.duplicate()
	society.transport.leave(heir)
	society.transport.horse = society.transport.horse or heir.horse
	society.abodes.succession(heir)
	society.ties.retire(society,-1,true)
	society.families.succeed(heir)
	Yin.owner_lost(self,true)
	hero = heir.cultivation
	for id in old_items.size():
		hero.gear.owned[id] += old_items[id]
	hero_life = heir.life
	for i in old_pills.size():
		hero.pills[i] += old_pills[i] + heir.breakthrough_pills[i]
	for i in old_goods.size():
		hero_life.goods[i] += old_goods[i]
	silver += heir.silver
	for key in ["scrolls","herbs","medicines","beast_materials","spirit_herbs","ore","wares"]:
		for i in heir.get(key).size():
			get(key)[i] += heir.get(key)[i]
	hero_point = clear_map_obstacle(heir.point)
	ended_by_breakthrough = false
	hero_greeted = false
	hero_meditating = false
	meditation_ability = -1
	qi_pill_chain = 0
	last_qi_pill_at = -INF
	guard_counterattacks.clear()
	clear_combat_visuals()
	abilities = HeroAbilities.new()
	bind_combat()
	admission = Admission.new()
	merits = Merits.new()
	society.orders.hero = merits
	society.pharmacy.balances = Roster.sect_counters()
	society.factions.hero = Factions.NONE
	if society.hero_oath.bounty > 0:
		society.treasuries[society.hero_oath.city] += society.hero_oath.claim()
	society.hero_oath = Society.Contract.new()
	if herb_contract >= 0:
		market.cancel_job(herb_contract,herb_contract_kind)
	herb_contract = -1
	herb_contract_kind = Market.Job.COMMON
	for person in residents:
		person.memory = Memory.new()
	explore(hero_point)
	hero_notice = "Путь продолжает %s. Возраст · %s." % [heir.person_name,Life.year_text(hero_life.age(society.last_day))]
	record_world_event(hero_notice)
	return true

func try_rebirth() -> bool:
	if not society.abodes.awaken(-1,hero,hero_life,int(elapsed/SECONDS_PER_DAY)):
		return false
	dismount()
	finish_duel()
	cancel_cast("")
	stop_hero_meditation("")
	mining_site=-1
	recover_hero_at=-1
	pending_strikes.clear()
	guard_counterattacks.clear()
	clear_combat_visuals()
	hero_point=society.abodes.owners[-1].point
	hero_notice="Отпечаток души рассеялся. Ты возродился в своей обители."
	record_world_event(hero_notice)
	return true

func end_life(failed_breakthrough := false) -> void:
	if try_rebirth():
		return
	if town != null:
		society.expeditions.lives.release(society,hero,-1,"Странник",hero_point)
	Yin.owner_lost(self,true)
	ended_by_breakthrough = failed_breakthrough
	dismount()
	hero_life.death_day = int(elapsed / SECONDS_PER_DAY)
	finish_duel()
	cancel_cast("")
	stop_hero_meditation("")
	hero.cancel_breakthrough()
	recover_hero_at = -1.0
	hero.hp = 0.0
	var reason := "Неудачный прорыв отнял последние годы жизни." if failed_breakthrough else "Твой жизненный путь завершён."
	hero_notice = "%s Возраст · %s." % [reason, Life.year_text(hero_life.age(hero_life.death_day))]
	record_world_event(hero_notice)

# Cumulative microseconds, enabled only by the headless simulation runner.
var profile_ticks := false
var timings := {}

func sample_cost(label: String,start: int) -> int:
	var finish := Time.get_ticks_usec()
	timings[label]=timings.get(label,0)+finish-start
	return finish

func advance_world(delta: float, talking_to: TownResident) -> void:
	if society.transport.mode == Transport.Mode.FLIGHT and not Transport.can_fly(hero):
		dismount()
	elapsed += delta
	if town!=null and hero_meditating:
		Sense.check_meditation(self,delta)
	if not realtime_step:
		advance_regions()
	elif regional_day==null or last_slice!=Engine.get_process_frames() or DisplayServer.get_name()=="headless":
		last_slice=Engine.get_process_frames()
		advance_regions(DAILY_US)
	var days := delta / SECONDS_PER_DAY
	Yin.advance(self,delta)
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
		if life_ended():
			return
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
				hero_notice = (hero_notice + "\n" if book >= 0 else "") + "Озарение · +%s познания. %s" % [knowledge_amount_text(insight), Mountains.LOTUS_INSIGHTS[lotus % Mountains.LOTUS_INSIGHTS.size()]]
				record_world_event(hero_notice)
			hero.practice(practice_days, 1.0, bonus)
			if hero.rank > previous_rank:
				record_world_event("Малый прорыв · %s." % hero.title())
	if town != null:
		advance_resident_fights()
		for i in range(flights.size()-1,-1,-1):
			if flights[i].advance(self,delta):
				flights.remove_at(i)
		if society.hero_oath.serving() and hero.hp > 0.0:
			society.hero_oath.on_watch(hero_point, town.gates, days * 24.0)
		var clock := Time.get_ticks_usec() if profile_ticks else 0
		society.expeditions.watch_hero(self,day)
		if not town.has_landscape(hero_point):
			var den=migration.habitat(self,context.region_at(hero_point))
			if den!=null:den.watch_hero(self)
		society.advance(delta, elapsed, talking_to,self)
		if profile_ticks:
			clock=sample_cost("people",clock)
		if crossing!=null:
			crossing.crane_tick(self,day,talking_to)
			crossing.border.tick(self,provinces[Terrain.Winter.ID],crossing)
			crossing.control.tick(self,provinces[Terrain.Winter.ID],crossing,relations.hostile(Town.REGION,Terrain.Winter.ID))
		if profile_ticks:
			clock=sample_cost("border",clock)
		if mining_site >= 0:
			advance_mining()
		wildlife.advance(delta, day, residents, hero_point)
		if profile_ticks:
			sample_cost("beasts",clock)
		for counter in guard_counterattacks:
			var defender: int=counter.get("defender",-1)
			var actor: TownResident=society.all_people[defender] if defender>=0 and defender<society.all_people.size() else null
			wildlife.strike_target(counter.type,counter.id,counter.damage,day,actor)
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

func clock_text(calendar := false) -> String:
	var days := int(elapsed / SECONDS_PER_DAY)
	var date := Calendar.date_text(days) if calendar else "День %d" % (days + 1)
	var minutes := int(fposmod(elapsed, SECONDS_PER_DAY) * 1440.0 / SECONDS_PER_DAY)
	@warning_ignore("integer_division")
	return "%s · %02d:%02d" % [date, minutes / 60, minutes % 60]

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
	if person.social_id>=0:
		society.ties.talk(society,person.social_id,-1,society.last_day)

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
		if WorldNews.fresh(packet,since):
			var bids := Society.Freight.price_text(packet.quote)
			if not bids.is_empty():
				if not report.is_empty():
					report += "\n"
				report += "Скупка трав · день %d · %s" % [1 + int(packet.at / SECONDS_PER_DAY), bids]
		if WorldNews.fresh(packet,since) and packet.quote.has("industry") and not packet.quote.industry.is_empty():
			var item := 1-Society.Specialties.product(source)
			if not report.is_empty():
				report += "\n"
			report += "Торговый двор · %s · %d серебра за первую штуку · спрос до %d" % [Society.Specialties.NAMES[item],packet.quote.industry[0],packet.quote.industry.size()]
		var guild: Dictionary = {}
		if source==city:
			guild=society.guilds.bulletin(society,city)
		elif WorldNews.fresh(packet,since):
			guild=packet.quote.get("guild",{})
		if not guild.is_empty():
			if not report.is_empty():
				report+="\n"
			if guild.units<Society.Guilds.FOUNDING:
				report+="Гильдия собирает паи · %d из %d" % [guild.units,Society.Guilds.FOUNDING]
			else:
				report+="Гильдия · прибыль %+d · выплата за пай %d" % [guild.profit,guild.paid]
				if guild.available:
					report+=" · ищут караванщика"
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
	match answer:
		Memory.Ferry.HELPED: society.ties.remember(person.social_id,-1,society.last_day,30,"Помощь на пристани")
		Memory.Ferry.OFFENDED: society.ties.remember(person.social_id,-1,society.last_day,-30,"Грубость на пристани")
		Memory.Ferry.APOLOGIZED: society.ties.remember(person.social_id,-1,society.last_day,30,"Приняты извинения")
		Memory.Ferry.LESSON: society.ties.remember(person.social_id,-1,society.last_day,10,"Совместный урок")
	record_world_event("%s · %s" % [person.person_name, event if not event.is_empty() else memory.history()])
	return {"bonus": bonus}

func clear_combat_visuals() -> void:
	flights.clear()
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
	if not duel and not society.sees_hero(attacker,combat_status()):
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
	society.transport.interrupt(society,actor)
	var fight := resident_fight(actor)
	var combat := fight.abilities
	if combat.lake.stun > 0:
		return false
	if cultivation.gear.active_count > 0:
		launch_artifacts(actor,target,hit,duel)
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
			-direction if Cultivation.ability_kind(ability) == Cultivation.AbilityType.MOVEMENT and distance < 6 else direction).is_empty():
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
	var ritual := Cultivation.ability_id(manual, Cultivation.AbilityType.RITUAL)
	if cultivation.knows_ability(ritual) and distance <= cultivation.ability_range(ritual) and combat.cast_requirement(cultivation, ritual, actor.point, false).is_empty():
		return ritual
	if manual in [Cultivation.FALCON,Cultivation.BOGATYR,Cultivation.OAK] and distance >= 6:
		var dash := Cultivation.ability_id(manual,Cultivation.AbilityType.MOVEMENT)
		if cultivation.knows_ability(dash) and absf(distance-cultivation.ability_range(dash)) < minf(3,distance*0.4) and combat.cast_requirement(cultivation,dash,actor.point,false).is_empty():
			return dash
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
	combat.lake.connect_world(self,actor)
	combat.region_strike = resident_projectile_hit.bind(actor)
	combat.projectile_launched.connect(show_resident_projectile.bind(actor))
	combat.projectile_ended.connect(hide_resident_projectile.bind(actor))
	combat.skill_impact.connect(show_resident_skill_impact)
	combat.guard_applied.connect(show_resident_guard.bind(actor))
	combat.teleported.connect(show_resident_teleport)
	resident_fights[actor] = fight
	return fight

func artifact_target(marker: Dictionary) -> Variant:
	if marker.type=="rogue":return null
	if marker.type == "person":
		return marker.person
	return marker if marker.type in ["den","northerner","spirit"] else wildlife.visible_beast(marker.id)

func launch_artifacts(actor: TownResident,target: Variant,hit := Callable(),duel := false) -> void:
	var c := hero if actor == null else actor.cultivation
	if target == null or c == null or c.gear.active_count == 0 or elapsed < c.gear.ready_at or c.breaking_through() or c.hp <= 0.0:
		return
	var origin := hero_point if actor == null else actor.point
	var destination := resident_target_point(target)
	if not destination.is_finite() or origin.distance_to(destination) > Equipment.REACH or not society.bandit_strike_clear(origin,destination):
		return
	if actor == null and target is TownResident and not hostile_to_hero(target):
		return
	for flight in flights:
		if flight.actor == actor:
			return
	var slot := 0
	for id in Equipment.ACTIVE:
		for n in c.gear.worn[id]:
			if c.qi < Equipment.QI[id]:
				continue
			c.qi -= Equipment.QI[id]
			flights.append(Flight.new(actor,target,id,n,slot,origin,hit,duel))
			slot += 1
	if slot > 0:
		c.gear.ready_at = elapsed + Equipment.RECOVERY

func resident_target_point(target: Variant) -> Vector2:
	if target is StringName and target == &"training":
		return HeroAbilities.TARGET_POINT if abilities.target_hp > 0 else Vector2.INF
	if target is Wildlife.Beast:
		return target.point if wildlife.visible_beast(target.id) == target else Vector2.INF
	if target is Dictionary:
		if target.type=="spirit":
			if target.has("region"):
				var den=migration.habitat(self,target.region)
				return den.target_point(target) if den!=null else Vector2.INF
			var lives:=society.expeditions.lives
			return lives.ranges.war.target_point(lives,target)
		if target.type=="northerner":
			var north: Province = provinces[Terrain.Winter.ID]
			var p := north.people[target.id]
			var at := north.position(p,elapsed/SECONDS_PER_DAY)
			return at if crossing.border.hostile(self,p,at) else Vector2.INF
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
		hit_radius += 0.5 if fight.target.type=="spirit" else Wildlife.DEN_HIT_RADIUS
	if contact.distance_squared_to(point) > hit_radius * hit_radius:
		return {}
	hit_resident_target(actor, fight, damage)
	return {"point": contact, "notice": "Попадание"}

func hit_resident_target(actor: TownResident, fight: ResidentFight, damage: float) -> void:
	apply_npc_hit(actor,fight.target,fight.hit,fight.duel,damage)

func apply_npc_hit(actor: TownResident,target: Variant,hit: Callable,duel: bool,damage: float) -> void:
	if not duel and actor.cultivation != null and actor.cultivation.companion.species >= 0:
		damage += actor.cultivation.beast_assist(elapsed,resident_target_point(target)-actor.point)
	hit.call(damage, actor.point)
	if target is TownResident and not target.alive:
		grant_victory_knowledge(actor.cultivation, target.cultivation.rank if target.cultivation != null else 0, DUEL_KNOWLEDGE)
	elif target is Wildlife.Beast and target.hp <= 0.0:
		grant_victory_knowledge(actor.cultivation, target.rank, 10.0 if target.kind == "bear" else 8.0)
	elif target is StringName and target == &"hero" and not duel and hero.hp <= 0.0:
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
				and not combat.lake.active() and combat.basic_cooldown <= 0.0 and combat.ability_cooldowns.count(0.0) == combat.ability_cooldowns.size():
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

func wall_protection(actor: TownResident) -> float:
	var point := actor.point if actor else hero_point
	var side := Factions.of(actor) if actor else society.factions.hero
	var best := 0.0
	var id := Cultivation.ability_id(Cultivation.OAK,Cultivation.AbilityType.AREA)
	if abilities.lake.wall > 0 and hero.hp > 0 and point.distance_to(abilities.lake.wall_point) <= 10:
		if actor == null or (duel_opponent == null and side != Factions.NONE and side == society.factions.hero):
			best = hero.ability_power(id)
	for ally:TownResident in resident_fights:
		var fight := resident_fights[ally]
		if fight.abilities.lake.wall <= 0 or not ally.alive or point.distance_to(fight.abilities.lake.wall_point) > 10:
			continue
		if actor == ally or (not fight.duel and side != Factions.NONE and side == Factions.of(ally)):
			best = maxf(best,ally.cultivation.ability_power(id))
	return best

func resident_guard_hit(actor: TownResident, damage: float) -> float:
	var fight: ResidentFight = resident_fights.get(actor)
	damage = maxf(1,damage-wall_protection(actor))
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
	actor.room = town.building_at(destination,0.0)
	actor.room_point = destination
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
	if Yin.joined(self) or admission.joined or society.hero_oath.enemy_of(city) or society.factions.enemies(society.factions.hero, city):
		hero_notice = "Присяга недоступна."
		return false
	if join and not migration.realms.seat.is_empty():
		hero_notice="Сначала передай управление своим владением."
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

func hero_freight_space() -> int:
	var slots := Society.Freight.PACK if society.transport.horse else Society.Freight.CAPACITY
	return maxi(0,slots-herbs[0]-herbs[1]-herbs[2]-wares[0]-wares[1])

func buy_village_herb(person: TownResident, kind: int, amount: int) -> bool:
	if person == null or person != society.village.elder(society) or hero.hp <= 0 or hostile_to_hero(person) \
			or hero_point.distance_to(person.point) > TALK_RANGE or person.point.distance_to(Society.Village.COUNTER) > 3.0:
		return false
	if amount > hero_freight_space():
		hero_notice = "Для покупки трав осталось мест · %d. Вьючная лошадь увеличивает вместимость до %d." % [hero_freight_space(),Society.Freight.PACK]
		return false
	var cost := society.village.sell(kind, amount, silver, herbs)
	if cost == 0:
		hero_notice = "Не хватает серебра или трав на складе."
		return false
	silver -= cost
	hero_notice = "%s ×%d · уплачено %d серебра." % [Market.HERB_NAMES[kind], amount, cost]
	return true

func sect_pharmacy(person: TownResident, action: StringName) -> bool:
	var side := society.factions.hero
	var store := society.pharmacy
	if not admission.joined or side not in Society.Pharmacy.SIDES or not residents.has(person) or not person.alive \
			or Factions.of(person) != side or hero.hp <= 0 or hero_point.distance_to(person.point) > TALK_RANGE:
		hero_notice = "Обратись к своей секте."
		return false
	if action == &"request":
		if person != store.head(society,side) or store.pills[side] <= 0:
			hero_notice = "В хранилище нет пилюли."
			return false
		hero_life.today = society.last_day
		if not store.eligible(hero_life,hero):
			hero_notice = "Глава бережёт пилюли для тех, кому осталось не больше десятой части срока жизни и кому поможет новая доза."
			return false
		store.pills[side] -= 1
		hero_life.goods[2] += 1
		hero_notice = "Глава выдал пилюлю небесного долголетия · в рюкзаке (B)."
	elif person != store.brewer(society,side):
		hero_notice = "Ингредиенты принимает алхимик в обители."
		return false
	elif action == &"fruit" and hero_life.goods[4] > 0:
		hero_life.goods[4] -= 1
		store.stock[side][8] += 1
		if side == Factions.BRANCHES:
			store.reward(merits)
		else:
			store.balances[side] += Society.Pharmacy.REWARD
		hero_notice = "Плод передан алхимику · +500 заслуг."
	elif action == &"materials":
		var amount := store.supply(side,hero_life.goods,beast_materials)
		hero_notice = "Передано ингредиентов · %d" % amount if amount > 0 else "Нет недостающих ингредиентов для передачи."
		if amount == 0:
			return false
	else:
		hero_notice = "В рюкзаке нет плода."
		return false
	record_world_event(hero_notice)
	return true

func sect_transaction(person: TownResident, item: int, quoted: int) -> bool:
	var side := Factions.of(person)
	if side not in Society.Pharmacy.SIDES or not residents.has(person) or not person.alive or hero.hp <= 0 \
			or person.point.distance_to(hero_point) > TALK_RANGE or hostile_to_hero(person) or society.economy.books[side].closed:
		return false
	if item == -1:
		if silver < 100 or quoted != 100 or person != society.Pharmacy.head(society,side):
			return false
		silver -= 100
		society.economy.earn(side,100)
		hero_notice = "В казну передано 100 серебра."
		return true
	if quoted <= 0 or person != society.Pharmacy.brewer(society,side):
		return false
	if society.factions.hero == side and admission.joined:
		if quoted != society.economy.supply_merits(society,side,item):
			return false
		if item in [7,4]:
			var supplies := hero_life.goods if item == 7 else beast_materials
			var index := 3 if item == 7 else Society.Pharmacy.CORE
			if supplies[index] < 1:
				return false
			supplies[index] -= 1
			society.pharmacy.stock[side][item] += 1
		else:
			if herbs[item] < 1:
				return false
			herbs[item] -= 1
			society.economy.books[side].herbs[item] += 1
		if side == Factions.BRANCHES:
			society.pharmacy.reward(merits,quoted)
		else:
			society.pharmacy.balances[side] += quoted
		hero_notice = "Ингредиент передан · +%d заслуг." % quoted
		return true
	if item in [7,4]:
		var bag := hero_life.goods if item == 7 else beast_materials
		var slot := 3 if item == 7 else Society.Pharmacy.CORE
		if bag[slot] <= 0 or quoted != society.economy.rare_offer(society,side,item):
			return false
		bag[slot] -= 1
		silver += society.economy.buy_rare(society,side,item)
		hero_notice = "За ингредиент получено %d серебра." % quoted
		return true
	if quoted != society.economy.herb_offer(side,item) or herbs[item] <= 0:
		return false
	var unit := PackedInt32Array([0,0,0,0])
	unit[item] = 1
	var paid := society.economy.buy_herbs(side,unit)
	if paid == 0:
		return false
	herbs[item] -= 1
	silver += paid
	hero_notice = "%s · +%d серебра" % [Market.HERB_NAMES[item],paid]
	return true

func crimson_trade(person: TownResident, item: int) -> bool:
	if not residents.has(person) or not person.alive or person.faction != Town.CRIMSON_NAME or hero.hp <= 0 \
			or hero_point.distance_to(person.point) > TALK_RANGE or hostile_to_hero(person):
		return false
	if admission.joined and admission.crimson() and item != -1:
		return false
	var bank: Dictionary = society.economy.books[Factions.CRIMSON]
	var price := Factions.PRICE
	if item == -1 and person.office == &"crimson_head":
		if person.scrolls[Cultivation.CRIMSON] + bank.manuals[Cultivation.CRIMSON] < 1 or hero.manual_levels[Cultivation.CRIMSON] > 0 or scrolls[Cultivation.CRIMSON] > 0:
			hero_notice = "Копия недоступна."
			return false
	elif person.office == &"crimson_brewer" and item in [0, Market.INSIGHT]:
		price = 160 if item == Market.INSIGHT else 45
		if bank.pills[item] <= 0:
			hero_notice = "Запас закончился."
			return false
	elif person.office == &"crimson_brewer" and item == -2:
		if herbs[0] < 2 or herbs[1] < 2 or herbs[2] < 2 or bank.silver < 36:
			hero_notice = "Нужны по две травы каждого вида и 36 серебра в казне."
			return false
		for i in 3:
			herbs[i] -= 2
			bank.herbs[i] += 2
		bank.silver -= 36
		bank.purchases += 36
		silver += 36
		hero_notice = "Алхимик купил шесть трав за 36 серебра."
		return true
	else:
		return false
	if silver < price:
		hero_notice = "Не хватает серебра."
		return false
	silver -= price
	society.economy.earn(Factions.CRIMSON,price)
	if item == -1:
		if person.scrolls[Cultivation.CRIMSON] > 0:
			person.scrolls[Cultivation.CRIMSON] -= 1
		else:
			bank.manuals[Cultivation.CRIMSON] -= 1
		scrolls[Cultivation.CRIMSON] += 1
		hero_notice = "В рюкзаке мануал «Сердце Багровой Звезды»."
	else:
		bank.pills[item] -= 1
		medicines[item] += 1
		hero_notice = "В рюкзаке · " + Market.MEDICINE_NAMES[item]
	return true

func request_admission(person: TownResident, branch: int) -> bool:
	if Yin.joined(self):
		hero_notice="Сначала покинь текущее братство или секту через панель Y."
		return false
	if not migration.realms.seat.is_empty():
		hero_notice="Сначала передай управление своим владением."
		return false
	if not residents.has(person) or not person.alive or hero.hp <= 0 or hero_point.distance_to(person.point) > TALK_RANGE:
		return false
	var side := Factions.of(person)
	if not Roster.sect(side) or society.economy.books[side].closed:
		return false
	if side == Factions.CRIMSON:
		if person.office not in [&"crimson_head", &"crimson_elder"]:
			return false
	elif person.office not in [&"sect_head", &"elder", &"mentor"]:
		return false
	if hostile_to_hero(person) or not admission.apply(branch,side):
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
	if with_party and not society.economy.finance(Factions.BRANCHES,"band",party.size()):
		merits.cancel()
		hero_notice = "Секте не хватает денег на поход."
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
	if task == Merits.Task.HERBS:
		for i in 3:
			society.economy.books[Factions.BRANCHES].herbs[i] += 1
	hero_notice = "%s · +%d заслуг" % [Merits.TASKS[task].name, reward]
	if merits.inner() and not was_inner:
		hero_notice += "\nТы стал внутренним учеником. Библиотека секты открыта."
	record_world_event(hero_notice.replace("\n", " · "))
	return true

func can_exchange(person: TownResident) -> bool:
	if can_manage_merits(person):
		return true
	return admission.joined and not admission.three_branches_member() and society.factions.hero == admission.side() \
		and hero.hp > 0 and residents.has(person) and person.alive and Factions.of(person) == admission.side() \
		and person.office in [&"crimson_brewer",&"crimson_head",&"crimson_elder",&"sect_head",&"elder",&"mentor"] and hero_point.distance_to(person.point) <= TALK_RANGE

func merit_balance() -> int:
	return merits.balance if admission.side() == Factions.BRANCHES else society.pharmacy.balances[admission.side()]

func redeem_medicine(person: TownResident, index: int) -> bool:
	if not can_exchange(person):
		return false
	var store: Dictionary = society.economy.books[Factions.of(person)]
	var cost := Society.Economy.exchange(store,medicines,index,merit_balance())
	if cost == 0:
		return false
	if admission.side() != Factions.BRANCHES:
		society.pharmacy.balances[admission.side()] -= cost
	else:
		merits.balance -= cost
	hero_notice = "%s · −%d заслуг" % [Market.MEDICINE_NAMES[index], cost]
	record_world_event(hero_notice)
	return true

func study_library_manual(person: TownResident, branch: int) -> bool:
	if not can_manage_merits(person) or not merits.inner() or branch not in Cultivation.BRANCHES:
		return false
	var store: Dictionary = society.economy.books[Factions.BRANCHES]
	if store.manuals[branch] <= 0 or merits.balance < Merits.BOOK_COST or scrolls[branch] > 0 or not hero.learn_manual(branch):
		return false
	store.manuals[branch] -= 1
	merits.balance -= Merits.BOOK_COST
	store.spent_merits += Merits.BOOK_COST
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
	society.factions.hero = admission.side()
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
	elif not admission.three_branches_member():
		hero_notice = "%s · ты принят. Техника · %s" % [admission.sect_name(), Cultivation.MANUALS[branch].name]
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
	dismount()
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
	if crossing!=null and crossing.active() and hero_point.distance_squared_to(crossing.palace)<=25.0:
		return 0.5
	return town.terrain_bonus(hero_point)+(0.5 if society.abodes.active(-1,0,hero_point) else 0.0) if town != null else 0.0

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
	dismount()
	stop_hero_meditation("")
	hero_notice = ""
	return true

func fire_basic_attack(direction: Vector2) -> bool:
	if current_cave() >= 0 or not abilities.fire_basic_attack(hero, hero_point, direction, has_training_target()):
		return false
	dismount()
	hero_strike_at = elapsed
	hero_strike_direction = direction.normalized()
	if hero.gear.active_count > 0 and hero.gear.ready_at <= elapsed and town != null:
		var aimed := strike_target(hero_point,hero_point+hero_strike_direction*Equipment.REACH,HeroAbilities.BASIC_HIT_RADIUS)
		if not aimed.is_empty():
			launch_artifacts(null,artifact_target(aimed))
		elif is_finite(abilities.projectiles.back().time_to_hit) and abilities.target_hp > 0:
			launch_artifacts(null,&"training")
	stop_hero_meditation("")
	hero_notice = ""
	return true

func cancel_cast(reason: String) -> void:
	if abilities.cancel():
		hero_notice = reason

func craft_equipment(id: int) -> bool:
	var local_region:=region_at(hero_point)
	if current_cave() >= 0 or not Society.Workshops.can_forge(local_region,hero,beast_materials,id,ore):
		hero_notice = "Проверь ранг, материалы и место изготовления."
		return false
	stop_hero_meditation("")
	if not Society.Workshops.forge(local_region,hero,beast_materials,id,rng,ore):
		hero_notice = "Ковка не удалась · %s. Материалы потеряны." % Equipment.NAMES[id]
		record_world_event(hero_notice)
		return false
	hero_notice = "Изготовлено · %s" % Equipment.NAMES[id]
	record_world_event(hero_notice)
	return true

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

func trade_guild_shares(keeper: TownResident, amount: int) -> bool:
	if not at_trading_post(keeper) or hostile_to_hero(keeper):
		hero_notice = "Подойди к торговцу на торговом дворе."
		return false
	if not society.guilds.change(society,keeper.home_city,Society.Guilds.HERO,amount,self):
		hero_notice = "Проверь паи, свободную кассу и доступность сделки."
		return false
	hero_notice = ("Куплено паёв · %d" if amount > 0 else "Возвращено паёв · %d") % absi(amount)
	return true

func trade_specialty(keeper: TownResident, amount: int) -> bool:
	if not at_trading_post(keeper) or hostile_to_hero(keeper):
		hero_notice = "Подойди к торговцу на торговом дворе."
		return false
	var city := keeper.home_city
	var own := Society.Specialties.product(city)
	if own < 0:
		return false
	if amount == -1:
		var before := wares[1-own]
		var paid := society.specialties.sell(society,city,wares)
		if paid == 0:
			hero_notice = "Нет груза для продажи или двор пока не принимает товар."
			return false
		silver += paid
		hero_notice = "%s ×%d · получено %d серебра." % [Society.Specialties.NAMES[1-own],before-wares[1-own],paid]
	else:
		var cost := 0
		if amount > 0 and amount <= hero_freight_space():
			cost = society.specialties.buy(society,city,wares,amount,silver)
		if cost <= 0:
			hero_notice = "Проверь свободные места, серебро и запас на складе."
			return false
		silver -= cost
		hero_notice = "%s ×%d · уплачено %d серебра." % [Society.Specialties.NAMES[own],amount,cost]
	record_world_event(hero_notice)
	return true

func buy_forge_book(keeper: TownResident,book: int) -> bool:
	if not at_trading_post(keeper) or book not in Cultivation.FORGE_BOOKS or scrolls[book] > 0 or hero.manual_levels[book] > 0:
		return false
	var price: int = Cultivation.FORGE_PRICES[book]
	if silver < price:
		return false
	silver -= price
	keeper.silver += price
	scrolls[book] += 1
	hero_notice = "Куплена книга «%s» · B" % Cultivation.MANUALS[book].name
	return true

func smith_trade(id: int,custom: bool) -> bool:
	var side := ore_market()
	if side < 0:
		return false
	var wallet := silver if side < Roster.CITY_COUNT else merit_balance()
	var result := society.smithies.trade(society,side,id,custom,hero,beast_materials,ore,wallet)
	if result < 0:
		return false
	var cost := Society.Smithies.fee(side,id) if custom else Society.Smithies.price(side,id)
	if side < Roster.CITY_COUNT:
		silver -= cost
	elif side != Factions.BRANCHES:
		society.pharmacy.balances[side] -= cost
	else:
		merits.balance -= cost
	hero_notice = ("Получено · " + Cultivation.Equipment.NAMES[id]) if result else "Ковка не удалась. Материалы и плата потрачены."
	return true

func supply_smith() -> bool:
	var side := ore_market()
	if side < Roster.CITY_COUNT:
		return false
	var gain := society.smithies.supply_sect(side,beast_materials)
	if gain <= 0:
		return false
	if side != Factions.BRANCHES:
		society.pharmacy.balances[side] += gain
	else:
		merits.earned += gain
		merits.balance += gain
	hero_notice = "Трофеи для кузницы · +%d заслуг" % gain
	return true

func sell_hunt_material(keeper: TownResident, item: int) -> bool:
	if not at_trading_post(keeper):
		return false
	var price := Market.sell_hunt_material(beast_materials, item, 1)
	if price == 0:
		return false
	society.smithies.offer_trophy(keeper.home_city,item,1)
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
	stock.append_array(hero_life.goods.slice(3))
	return stock

func brewing_blocked(id: int) -> String:
	if hero.hp <= 0 or hero.injured or hero.breaking_through() or abilities.casting >= 0 or duel_opponent != null:
		return "Нужны здоровье и покой"
	return hero.alchemy.blocked(id, hero.alchemy_level(), ingredients())

func pill_owned(id: int) -> int:
	if Market.pill_item(id) < 0:
		return 0
	if id >= Alchemy.LONGEVITY:
		return hero_life.goods[id - Alchemy.LONGEVITY]
	return medicines[id] if id < Alchemy.MEDICINES else hero.pills[id - Alchemy.MEDICINES]

func sell_pill(city: int, id: int, expected: int) -> bool:
	if not Market.valid_city(city) or not at_market(city) or pill_owned(id) <= 0 or hero.breaking_through():
		return false
	var paid := market.receive_pill(city, id, expected)
	if paid == 0:
		hero_notice = "Цена изменилась или лавка больше не покупает эту пилюлю."
		return false
	if id >= Alchemy.LONGEVITY:
		hero_life.goods[id - Alchemy.LONGEVITY] -= 1
	elif id < Alchemy.MEDICINES:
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
	for k in 2:
		hero_life.goods[3 + k] -= costs[7 + k]
	if not hero.alchemy.attempt(id, hero.alchemy_level(), rng.randi_range(0, 99)):
		hero_notice = "Варка не удалась · ингредиенты сгорели."
		return false
	if id >= Alchemy.LONGEVITY:
		hero_life.goods[id - Alchemy.LONGEVITY] += 1
	elif id < Alchemy.MEDICINES:
		medicines[id] += 1
	else:
		hero.pills[id - Alchemy.MEDICINES] += 1
	hero_notice = "Готово · %s · +%d опыта" % [Alchemy.title(id), Alchemy.GRADES[id]]
	return true

func consume_longevity(index: int) -> bool:
	var gain := hero_life.consume(index, hero)
	if gain <= 0:
		return false
	hero_notice = "%s · +%s жизни. %s" % [Alchemy.LIFE_NAMES[index], Life.duration(gain), hero_life.remaining(int(elapsed / SECONDS_PER_DAY), hero)]
	record_world_event(hero_notice)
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
		&"longevity": hero_life.goods[index] += 1
	hero_notice = "Куплено: %s · −%d серебра" % [offer.name, offer.price]
	return true

func herb_amount(kind: int) -> int:
	if kind < 0 or kind >= Market.TRADE_HERBS.size():
		return 0
	if kind >= herbs.size() + spirit_herbs.size():
		return hero_life.goods[3 + kind - herbs.size() - spirit_herbs.size()]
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
	elif kind >= herbs.size() + spirit_herbs.size():
		hero_life.goods[3 + kind - herbs.size() - spirit_herbs.size()] -= quantity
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

func dismount() -> void:
	society.transport.leave(Transport.HERO)
	society.transport.mode = Transport.Mode.FOOT

func toggle_travel(requested: int) -> bool:
	var t := society.transport
	if t.mode == Transport.Mode.WAGON or t.mode == requested:
		dismount()
		hero_notice = "Дальше пешком"
		return true
	if town == null or hero.hp <= 0 or current_cave() >= 0 or town.building_at(hero_point,FOOT_RADIUS) >= 0:
		hero_notice = "Выйди на открытое место."
		return false
	if hero.breaking_through() or duel_opponent != null or mining_site >= 0 or elapsed - maxf(hero_hurt_at,hero_strike_at) < 3.0:
		hero_notice = "Сейчас нельзя отправиться в путь."
		return false
	match requested:
		Transport.Mode.HORSE:
			if not t.horse:
				hero_notice = "Лошадь продаётся у дежурного при портале · %d серебра." % Transport.HORSE_PRICE
				return false
			hero_notice = "Верхом · H — спешиться"
		Transport.Mode.FLIGHT:
			if not Transport.can_fly(hero) or flights.any(func(f): return f.actor == null):
				hero_notice = "Для полёта нужны ци и свободный экипированный меч или духовный журавль."
				return false
			hero_notice = "Полёт · 1 ци на 10 м · F — приземлиться"
		_:
			return false
	stop_hero_meditation("")
	cancel_cast("")
	t.mode = requested
	return true

func transport_purchase(keeper: TownResident, destination := -1) -> bool:
	if keeper == null or keeper != portal_keeper_at(hero_point) or not residents.has(keeper) or not keeper.alive:
		hero_notice = "Подойди к дежурному управляющему порталом."
		return false
	var t := society.transport
	if t.mode == Transport.Mode.WAGON or hero.hp <= 0 or hero.breaking_through() or duel_opponent != null:
		hero_notice = "Сейчас нельзя отправиться в путь."
		return false
	var a := keeper.home_city
	var price := Transport.HORSE_PRICE
	if destination == -1:
		if t.horse:
			hero_notice = "У тебя уже есть лошадь."
			return false
	else:
		if not Roster.city(destination) or destination == a:
			hero_notice = "Выбери другой город."
			return false
		price = Transport.ticket_price(society.portals,a,destination)
	if silver < price:
		hero_notice = "Не хватает %d серебра." % (price-silver)
		return false
	if destination == -1:
		t.horse = true
		society.treasuries[a] += price
		hero_notice = "Лошадь куплена · −%d серебра · H — сесть в седло" % price
	else:
		if t.book(society,Transport.HERO,a,destination,elapsed) == 0:
			hero_notice = "В этом караване мест уже нет."
			return false
		stop_hero_meditation("")
		cancel_cast("")
		t.mode = Transport.Mode.WAGON
		hero_notice = "Караван в %s · −%d серебра · движение прервёт поездку." % [Town.DESTINATIONS[destination],price]
	silver -= price
	record_world_event(hero_notice)
	return true

func travel_hint() -> String:
	var t := society.transport
	match t.mode:
		Transport.Mode.WAGON:
			var key: Vector3i = t.tickets[Transport.HERO]
			var loaded: int = t.groups[key].members.size()
			var left := key.z - elapsed
			var state := "выезд через %d с" % ceili(left) if left > 0 else "осталось %.1f дн." % ((society.portals.distance(key.x,key.y) / Transport.WAGON_SPEED + left) / SECONDS_PER_DAY)
			return "%s · %d/%d · %s · WASD — выйти" % [Town.DESTINATIONS[key.y],loaded,Transport.SEATS,state]
		Transport.Mode.FLIGHT:
			return "Полёт · %.1f км на остатке ци · F — приземлиться" % (hero.qi / Transport.QI_PER_METRE / 1000.0)
		Transport.Mode.HORSE:
			return "Верхом · H — спешиться"
	var actions := PackedStringArray()
	if t.horse:
		actions.append("H — лошадь")
	if hero.gear.active_count > 0:
		actions.append("F — полёт")
	return "   ·   ".join(actions)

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
	dismount()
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

func nearby_longevity() -> int:
	if town == null:
		return -1
	var id := society.grove.nearby(hero_point, REACH, society.last_day)
	return id if id >= 0 and society.loot_reachable(hero_point, society.grove.points[id]) else -1

func at_life_tree() -> bool:
	return town != null and not society.grove.points.is_empty() and hero_point.distance_to(society.grove.points[0]) <= REACH \
		and society.loot_reachable(hero_point, society.grove.points[0])

func tree_hint() -> String:
	var status := Society.Post.status(society)
	var days := society.grove.ready[0] - society.last_day
	if days > 0:
		return "%s · плод через %d дн." % [status,days]
	if not Society.Post.can_pick(society,society.factions.hero):
		return status + " · сбор недоступен"
	return "собрать плод долголетия · " + status

func mountain_hint() -> String:
	if at_life_tree():
		return tree_hint()
	var rare := nearby_longevity()
	if rare >= 0:
		return "собрать · " + Society.Grove.name_for(rare)
	var door := Mountains.nearby_door(hero_point, REACH)
	if door >= 0:
		return "выйти на склон" if current_cave() >= 0 else "войти · " + Mountains.NAMES[door]
	var spot := nearby_spirit()
	if spot >= 0:
		return "собрать · " + Mountains.HERBS[Mountains.KINDS[spot]]
	return "искать свиток в заводи" if society.manual_sites.nearby_search(hero_point, int(elapsed / SECONDS_PER_DAY), REACH) >= 0 else ""

# Keep desert deposits out of the Crane guild auction and ownership tables.
func hero_mine() -> int:
	if terrain!=null and terrain.sands!=null and terrain.sands.bounds.has_point(hero_point):
		for home in terrain.sands.mines:
			if hero_point.distance_to(terrain.sands.mines[home])<=REACH:
				return Mines.POINTS.size()+home
	return Mines.nearby(hero_point,REACH)

func sand_mine_ready() -> bool:
	return provinces.has(Terrain.Sands.ID) and provinces[Terrain.Sands.ID].sand.hero_day<floori(elapsed/SECONDS_PER_DAY)

func mine_hint() -> String:
	if mining_site >= 0:
		return "Добыча · %.1f с · E отменить" % maxf(0.0,mining_until-elapsed)
	var mine := hero_mine()
	if mine < 0:
		return ""
	if mine>=Mines.POINTS.size():
		return "Алые Пески · добыть руду · 5 с" if sand_mine_ready() else "Следующая смена завтра"
	if not society.mines.accessible(society,society.factions.hero,mine):
		return society.mines.title(mine)+" · доступ закрыт"
	var count: int = society.mines.remaining[mine]
	return "%s · добыть руду (%d) · 5 с" % [society.mines.title(mine),count] if count > 0 else "Шахта истощена до завтра"

func start_mining(mine: int) -> void:
	if mining_site >= 0:
		mining_site = -1
		hero_notice = "Добыча прервана."
		return
	if duel_opponent != null or hero.breaking_through() or abilities.casting >= 0:
		hero_notice = "Сейчас нельзя добывать руду."
		return
	if mine>=Mines.POINTS.size():
		if mine!=hero_mine() or not sand_mine_ready():
			hero_notice="Следующая смена завтра."
			return
	elif not society.mines.accessible(society,society.factions.hero,mine):
		hero_notice = "Хозяин шахты не допускает враждебную фракцию."
		return
	elif society.mines.remaining[mine] <= 0:
		hero_notice = "Новая руда появится завтра."
		return
	stop_hero_meditation("")
	mining_site = mine
	mining_until = elapsed+Mines.SECONDS
	hero_notice = "Добыча руды · оставайся у входа 5 с."

func advance_mining() -> void:
	var mine := mining_site
	if hero.hp <= 0 or hero.breaking_through() or hero_meditating or abilities.casting >= 0 or duel_opponent != null \
			or maxf(hero_hurt_at,hero_strike_at) > mining_until-Mines.SECONDS or hero_mine() != mine:
		mining_site = -1
		hero_notice = "Добыча прервана."
		return
	if elapsed < mining_until:
		return
	mining_site = -1
	if mine>=Mines.POINTS.size():
		if not sand_mine_ready(): return
		provinces[Terrain.Sands.ID].sand.hero_day=floori(elapsed/SECONDS_PER_DAY)
		var grade:=Mines.grade(1,rng.randi_range(0,99))
		ore[grade]+=1
		hero_notice="Алые Пески · %s +1 · всего %d"%[Mines.NAMES[grade],ore[grade]]
		record_world_event(hero_notice)
		return
	if not society.mines.accessible(society,society.factions.hero,mine):
		hero_notice = "Владелец закрыл шахту."
		return
	var kind := society.mines.extract(mine,ore,rng)
	if kind < 0:
		hero_notice = "Шахта истощена до завтра."
		return
	hero_notice = "%s · %s +1 · всего %d" % [Mines.ROMAN[kind],Mines.NAMES[kind],ore[kind]]
	record_world_event(hero_notice)

func ore_market() -> int:
	if town == null or hero.hp <= 0 or current_cave() >= 0:
		return -1
	var side := society.factions.hero
	if side in Roster.sect_ids and admission.joined and not society.economy.books[side].closed \
			and hero_point.distance_to(Roster.court(side)) <= 12.0:
		return side
	var city := town.city_at(hero_point)
	if city < 0:
		return -1
	var master := society.office_holder(city,&"smith")
	if master != null and hero_point.distance_to(master.point) <= 5.0:
		return city
	return city if at_trading_post(society.trading_post_keeper(city)) else -1

func trade_ore(kind: int,buying: bool) -> bool:
	var side := ore_market()
	if side < 0 or kind < 0 or kind >= Mines.NAMES.size():
		return false
	var wallet := silver if side < Roster.CITY_COUNT else merit_balance()
	var delta := -society.mines.buy(side,kind,ore,wallet) if buying else society.mines.sell(side,kind,ore)
	if delta == 0:
		return false
	if side < Roster.CITY_COUNT:
		silver += delta
	elif side != Factions.BRANCHES:
		society.pharmacy.balances[side] += delta
	else:
		merits.balance += delta
		merits.earned += maxi(delta,0)
	hero_notice = "%s · %+d %s" % [Mines.NAMES[kind],delta,"серебра" if side < Roster.CITY_COUNT else "заслуг"]
	record_world_event(hero_notice)
	return true

func legend_hint(point:Vector2) -> String:
	var area:Province = provinces.get(Terrain.Lake.ID)
	if area == null or not area.land.bounds.has_point(point):
		return ""
	var where := area.legends.nearby(area,point)
	return "" if where.is_empty() else area.legends.hint(area,where,hero)

func interact_region() -> bool:
	var area:Province = provinces.get(Terrain.Lake.ID)
	if area != null and area.land.bounds.has_point(hero_point):
		var where := area.legends.nearby(area,hero_point)
		if not where.is_empty():
			hero_notice = area.legends.interact(self,area,where)
			return true
	if town == null or hero.hp <= 0.0:
		return false
	var mine := hero_mine()
	if mine >= 0:
		start_mining(mine)
		return true
	var rare := nearby_longevity()
	if at_life_tree() and (rare < 0 or not Society.Post.can_pick(society,society.factions.hero)):
		hero_notice = tree_hint()
		return true
	if rare >= 0 and society.grove.harvest(rare, hero_life.goods, society.last_day):
		hero_notice = "%s · в рюкзаке (B)\nНовый урожай через %d дн." % [Society.Grove.name_for(rare), society.grove.ready[rare] - society.last_day]
		record_world_event(hero_notice)
		return true
	var door := Mountains.nearby_door(hero_point, REACH)
	if door >= 0 and duel_opponent == null:
		dismount()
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
		var found := sites.find_book(site,day,hero.rank)
		if found>=0:
			scrolls[found] += 1
			hero_notice = "Под водопадом найден мануал «%s» · B" % Cultivation.MANUALS[found].name
			if found in Cultivation.NORTHERN:
				var relic := sites.heirloom(found)
				hero.gear.owned[relic] += 1
				hero_notice += "\nНаследие севера · "+Equipment.NAMES[relic]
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
		var item := Equipment.find_at(i,sites.star_seed)
		hero.gear.owned[item] += 1
		hero_notice += "\nАртефакт · %s · Экипировка" % Equipment.NAMES[item]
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
		credit_border_loot(loot)
		return true
	var kind := society.collect_herb(hero_point, REACH)
	if kind < 0:
		return false
	herbs[kind] += 1
	hero_notice = "Собрано: %s" % Market.HERB_NAMES[kind]
	return true

func credit_border_loot(loot: Dictionary) -> void:
	silver += loot.silver
	for id in loot.artifacts.size():
		hero.gear.owned[id] += loot.artifacts[id]
	for index in scrolls.size():
		scrolls[index] += loot.scrolls[index]
	for index in hero.pills.size():
		hero.pills[index] += loot.pills[index]
	for index in medicines.size():
		medicines[index] += loot.medicines[index]
	for index in herbs.size():
		herbs[index] += loot.herbs[index]
	var found := PackedStringArray()
	for i in hero_life.goods.size():
		hero_life.goods[i] += loot.longevity[i]
		if loot.longevity[i] > 0:
			found.append("%s ×%d" % [(Alchemy.LIFE_NAMES + Alchemy.RARE)[i], loot.longevity[i]])
	for id in loot.artifacts.size():
		if loot.artifacts[id] > 0:
			found.append("%s ×%d" % [Equipment.NAMES[id],loot.artifacts[id]])
	if loot.silver > 0:
		found.append("+%d серебра" % loot.silver)
	for index in Mountains.HERBS.size():
		var amount: int = loot.spirit_herbs[index]
		spirit_herbs[index] += amount
		if amount > 0:
			found.append("%s ×%d" % [Mountains.HERBS[index], amount])
	for kind in wares.size():
		if loot.wares[kind] > 0:
			wares[kind] += loot.wares[kind]
			found.append("%s ×%d" % [Society.Specialties.NAMES[kind],loot.wares[kind]])
	for index in Mines.NAMES.size():
		if loot.ore[index] > 0:
			ore[index] += loot.ore[index]
			found.append("%s ×%d" % [Mines.NAMES[index],loot.ore[index]])
	for index in BeastLoot.NAMES.size():
		var count: int = loot.beast_materials[index]
		beast_materials[index] += count
		if count > 0:
			found.append("%s ×%d" % [BeastLoot.NAMES[index], count])
	hero_notice = "Добыча: %s" % loot.name
	if not found.is_empty():
		hero_notice += " · " + ", ".join(found)

func region_markers(bounds: Rect2) -> Array[Dictionary]:
	if town == null or current_cave() >= 0:
		return []
	var result: Array[Dictionary] = []
	for place: Vector2 in Town.RUIN_SITES:
		if bounds.grow(5).has_point(place):
			result.append({"point":place,"type":"ruins","label":Town.RUIN_SITES[place],"ruins":true,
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
		dismount()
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
	if person != null and ((person.task == &"merchant" and not cultivators_only) or person.task == Society.Campaigns.TASK):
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
		if hero.hp>0:
			call_friend(-1,source)
	elif target is TownResident:
		if (target.paid_guard or target.task == &"escort") and target.cultivation == null:
			queue_guard_counterattack(source, target.strength() * 0.3, target)
		society.damage_person(target, damage, true, false, "", source)
		if target.alive and target.cultivation != null and not target.meditating and not target.cultivation.breaking_through():
			queue_guard_counterattack(source, target.strength() * 0.3, target)
		if target.alive:
			call_friend(target.social_id,source)

func call_friend(id: int,source: Vector2) -> void:
	var friend := society.ties.protect(society,id,source)
	if friend!=null:
		queue_guard_counterattack(source,friend.strength()*0.3,friend)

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
		guard_counterattacks.append({"type": beast.type, "id": beast.id, "damage": damage, "defender":guard.social_id if guard!=null else -1})
		if guard != null:
			society.show_strike(guard, source, guard.point.distance_to(source) > 2.7)

func resolve_beast_counter(amount: float, _from: Vector2, enemy: Wildlife.Beast, guard: TownResident) -> void:
	wildlife.strike_target(enemy.kind, enemy.id, amount, floori(elapsed / SECONDS_PER_DAY), guard)

func combat_status() -> Dictionary:
	return {"point": hero_point, "alive": hero.hp > 0.0 and current_cave() < 0, "cultivates": hero.active_manual >= 0,
		"veil":maxi(Sense.concealment(hero),Sense.power(hero)+10 if society.abodes.active(-1,1,hero_point) else 0),
		"combat_strength": Society.combat_strength(hero.attack(), hero, hero.hp)}

func receive_region_hit(damage: float, source: Vector2, from_animals := false, nonlethal := false, attacker := "", killer: TownResident = null) -> void:
	if hero.hp <= 0.0 or current_cave() >= 0:
		return
	dismount()
	var before := hero.hp
	if not nonlethal:
		damage-=society.abodes.shield(-1,hero_point,source)
	var reduced := abilities.guard_hit(maxf(1.0, damage - hero.absorption() - wall_protection(null)))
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
	if not nonlethal and killer!=null and killer.social_id>=0:
		society.ties.attacked(society,-1,killer.social_id,hero.hp>0)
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
	society.expeditions.lives.release(society,hero,-1,"Странник",hero_point)
	Yin.owner_lost(self,false)
	var body := society.add_remains(hero_point, "Странник", silver, scrolls, hero.pills, medicines, herbs, from_animals)
	body.artifacts = hero.gear.owned.duplicate()
	hero.gear.owned.fill(0)
	hero.gear.reset_slots()
	body.rank = hero.rank if hero.active_manual >= 0 else 0
	body.technique = hero.technique_name()
	body.longevity = hero_life.goods.duplicate()
	hero_life.goods.fill(0)
	body.spirit_herbs = spirit_herbs.duplicate()
	spirit_herbs.fill(0)
	body.wares = wares.duplicate()
	wares.fill(0)
	body.ore = ore.duplicate()
	ore.fill(0)
	mining_site = -1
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
	society.families.schemes.hero_defeated(society,killer)
	if not try_rebirth():
		recover_hero_at = elapsed + 8.0

func hostile_to_hero(person: TownResident) -> bool:
	if society.families.schemes.threatens(society,person):
		return true
	if society.ties.hostile(person.social_id,-1):
		return true
	if person.wanted_by.has(society.factions.hero):
		return true
	if society.factions.enemies(society.factions.hero, Factions.of(person)):
		return true
	if person.oath.deserted >= 0 or (person.paid_guard and society.hero_oath.enemy_of(person.home_city)):
		return true
	return (person == duel_opponent and next_duel_hit >= 0.0) or person.role == "Бандит"

func northern_markers(center: Vector2,radius: float,enemies_only:=true) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if crossing==null or (enemies_only and (society.factions.hero==Factions.NONE or not relations.hostile(Town.REGION,Terrain.Winter.ID))):
		return result
	var north: Province=provinces[Terrain.Winter.ID]
	var winter: bool=north.land.contains(center)
	var ids: Array=range(north.people.size()) if winter else crossing.explorers.keys()
	for id in ids:
		var p := north.people[id]
		if p.life.death_day>=0:
			continue
		var point := north.position(p,elapsed/SECONDS_PER_DAY)
		if point.distance_squared_to(center)>radius*radius:
			continue
		if enemies_only and (not crossing.border.hostile(self,p,point) or not Factions.clear_path(society,hero_point,point)):
			continue
		result.append({"type":"northerner","id":id,"point":point,"label":p.name})
	return result

func wild_spirits(point:Vector2,radius:float) -> Array:
	if current_cave()>=0:
		return []
	var lives:=society.expeditions.lives
	var candidates:=lives.ranges.war.markers(lives,point,radius)
	var den=migration.habitat(self,context.region_at(point))
	if den!=null:candidates.append_array(den.markers(point,radius))
	return candidates.filter(func(m):return society.loot_reachable(hero_point,m.point))

func region_target(point: Vector2, radius: float) -> Dictionary:
	var best := radius * radius
	var selected := {}
	var opponent := society.closest_person(point, radius, hostile_to_hero)
	if opponent != null:
		best = point.distance_squared_to(opponent.point)
		selected = {"type": "person", "person": opponent, "point": opponent.point}
	for candidate in northern_markers(point,radius)+wild_spirits(point,radius)+Yin.targets(self,point,radius):
		var distance := point.distance_squared_to(candidate.point)
		if distance<best:
			best=distance
			selected=candidate
	for candidate in wildlife.markers(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)):
		if candidate.type == "den":
			continue
		var distance := point.distance_squared_to(candidate.point)
		if distance < best:
			best = distance
			selected = candidate
	return selected

func area_strike(point: Vector2, radius: float, damage: float, actor: TownResident = null, limit := 2147483647) -> int:
	var hits := 0
	var primary: Variant = null
	if actor==null:
		if duel_opponent != null:
			if point.distance_to(duel_opponent.point) <= radius:
				return int(not region_damage({"type":"person","person":duel_opponent},damage).is_empty())
			return 0
		for marker in northern_markers(point,radius)+wild_spirits(point,radius)+Yin.targets(self,point,radius):
			if hits >= limit:
				return hits
			if not region_damage(marker,damage).is_empty():
				hits+=1
	if actor != null:
		var fight := resident_fights[actor]
		primary = fight.target
		if point.distance_to(resident_target_point(primary)) <= radius:
			hit_resident_target(actor, fight, damage)
			hits += 1
		if fight.duel:
			return hits
	for person in residents.duplicate():
		if hits >= limit:
			return hits
		if person == actor or is_same(person,primary) or not person.alive or point.distance_to(person.point) > radius:
			continue
		if actor == null:
			if hostile_to_hero(person) and not region_damage({"type": "person", "person": person}, damage).is_empty():
				hits += 1
		elif (person.role == "Бандит" and actor.role != "Бандит") or society.factions.enemies(Factions.of(person),Factions.of(actor)):
			society.damage_person(person, damage, false, false, actor.person_name, point, actor.merits, actor)
			hits += 1
	for marker in wildlife.markers(Rect2(point - Vector2.ONE * radius, Vector2.ONE * (radius * 2.0))):
		if hits >= limit:
			return hits
		if marker.type == "den" or point.distance_to(marker.point) > radius:
			continue
		if actor == null:
			if not region_damage(marker, damage).is_empty():
				hits += 1
		elif not is_same(wildlife.visible_beast(marker.id),primary) and wildlife.strike_target(marker.type, marker.id, damage, int(elapsed / SECONDS_PER_DAY),actor):
			hits += 1
	return hits

func strike_target(from: Vector2,to: Vector2,width: float) -> Dictionary:
	var target := wildlife.target_in_segment(from, to, width)
	var first := INF if target.is_empty() else from.distance_squared_to(target.point)
	for marker in northern_markers(from,from.distance_to(to)+width)+wild_spirits(from,from.distance_to(to)+width+0.5)+Yin.targets(self,from,from.distance_to(to)+width):
		var collision := Geometry2D.get_closest_point_to_segment(marker.point,from,to)
		var distance := from.distance_squared_to(collision)
		var reach:=width+(0.5 if marker.type=="spirit" else 0.0)
		if marker.point.distance_squared_to(collision)<=reach*reach and distance<first:
			first=distance
			target=marker
	for person in residents:
		if not person.alive or not hostile_to_hero(person):
			continue
		var collision := Geometry2D.get_closest_point_to_segment(person.point, from, to)
		var distance := from.distance_squared_to(collision)
		if person.point.distance_squared_to(collision) <= width * width and distance < first:
			first = distance
			target = {"type": "person", "person": person, "point": person.point}
	return target

func region_strike(from: Vector2, to: Vector2, width: float, damage: float) -> Dictionary:
	var target := strike_target(from,to,width)
	if target.is_empty():
		return {}
	var notice := region_damage(target, damage)
	return {"point": target.point, "notice": notice} if not notice.is_empty() else {}

func region_damage(target: Dictionary, damage: float, artifact := false) -> String:
	if target.type=="rogue":return Yin.hurt(self,target.vessel,damage)
	if not artifact and hero.companion.species >= 0 and duel_opponent == null:
		var enemy = artifact_target(target)
		if enemy != null:
			damage += hero.beast_assist(elapsed,resident_target_point(enemy)-hero_point)
	if not artifact and hero.gear.active_count > 0:
		launch_artifacts(null,artifact_target(target))
	var day := int(elapsed / SECONDS_PER_DAY)
	if target.type=="spirit":
		if target.has("region"):
			var den=migration.habitat(self,target.region)
			return den.counter(self,target,damage) if den!=null else ""
		var lives:=society.expeditions.lives
		if not resident_target_point(target).is_finite():
			return ""
		var b=lives.free[target.id].beast
		var dealt:=lives.ranges.war.counter(damage,hero_point,society,target.site,target.id,-1)
		if not lives.free.has(target.id):
			return record_outdoor_victory(b.title(0),1+b.stage()*10,10.0)
		return "%s · −%d" % [b.title(0),roundi(dealt)]
	if target.type=="northerner":
		return crossing.border.hero_damage(self,provinces[Terrain.Winter.ID],target.id,damage)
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
	if not wildlife.strike_target(target.type, target.id, damage, day,&"hero"):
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
	if beast.rank >= 31:
		body.artifacts[3] = 1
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
	var natural := hero.natural_attempt
	var method := "без пилюли" if natural else "с пилюлей"
	var result := hero.finish_breakthrough(elapsed, rng)
	if result == Cultivation.Transition.SUCCEEDED:
		record_combat_visual(Vector2.INF, hero_point, &"breakthrough_success", float(hero.realm()))
		hero_notice = "Прорыв удался. " + hero.title()
		record_world_event("Большой прорыв %s · %s." % [method, hero.title()])
	elif result == Cultivation.Transition.FAILED:
		record_combat_visual(Vector2.INF, hero_point, &"breakthrough_failed", float(hero.realm()))
		hero_notice = "Прорыв %s не удался. %s" % [method, Life.failure_description(hero, natural)]
		record_world_event(hero_notice)
		if natural and hero_life.last_day(hero) * SECONDS_PER_DAY <= elapsed:
			end_life(true)
