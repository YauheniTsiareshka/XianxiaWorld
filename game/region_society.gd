extends RefCounted

const Transport = preload("res://road_transport.gd")
var transport := Transport.new()
const Roster = preload("res://crane_settlements.gd")

signal event_recorded(message: String)
signal pill_brewed(person: Resident, id: int, success: bool, paid: int)
const Independent = preload("res://independent_alchemy.gd")
const Factions = preload("res://regional_factions.gd")
var factions := Factions.new()
const Campaigns = preload("res://faction_campaigns.gd")
var campaigns := Campaigns.new()
const Watch = preload("res://settlement_watch.gd")
signal order_notice(message: String)
signal freight_delivered(city: int, count: int)
signal caravan_departed(driver: Resident, origin: int, destination: int)
signal caravan_arrived(driver: Resident, city: int)
signal news_recorded(message: String, person: Resident, city: int)
signal combat_visual(from: Vector2, to: Vector2, kind: StringName, amount: float)

const Cultivation = preload("res://cultivation_state.gd")
const Alchemy = preload("res://alchemy.gd")
const FURNACE_RESERVE_DAYS := 7
const LORD_SHOP_TRIPS := [&"furnace_exit", &"furnace_shop", &"furnace_home", &"life_exit", &"life_shop"]
const Workshops = preload("res://region_workshops.gd")
const ManualSites = preload("res://manual_sites.gd")
var manual_sites := ManualSites.new()
const Pharmacy = preload("res://sect_pharmacy.gd")
var pharmacy := Pharmacy.new()
const Families = preload("res://family_register.gd")
var families := Families.new()
var ties := preload("res://personal_ties.gd").new()
const Abodes = preload("res://spirit_abodes.gd")
var abodes := Abodes.new()
const Expeditions = preload("res://spirit_expeditions.gd")
var expeditions := Expeditions.new()
const Economy = preload("res://sect_economy.gd")
var economy := Economy.new()
var hero_profile: Callable
var hero_age: Callable
const Post = preload("res://resource_post.gd")
const Grove = preload("res://longevity_grove.gd")
var grove := Grove.new()
const Mines = preload("res://metal_mines.gd")
var mines := Mines.new()
const Smithies = preload("res://forge_shops.gd")
var smithies := Smithies.new()
const Freight = preload("res://herb_freight.gd")
const Caravans = preload("res://freight_caravans.gd")
const Specialties = preload("res://city_specialties.gd")
var specialties := Specialties.new()
const Guilds = preload("res://trade_guilds.gd")
var guilds := Guilds.new()
var next_trade_search := 0.0
const Gathering = preload("res://herb_gathering.gd")
const Village = preload("res://herbalist_village.gd")
var village := Village.new()
var gathering := Gathering.new()
const BandTrade = preload("res://band_trade.gd")
var band_trade := BandTrade.new()

const Resident = preload("res://town_resident.gd")
const Sect = preload("res://three_branches.gd")
const Orders = preload("res://sect_orders.gd")
const Petitions = preload("res://sect_petitions.gd")
const Market = preload("res://region_market.gd")
const Finances = preload("res://resident_finances.gd")
const WorldNews = preload("res://world_news.gd")
const Town = preload("res://region17_town.gd")
const BuildingInterior = preload("res://building_interior.gd")
const WalkingCollision = preload("res://walking_collision.gd")
const Mountains = preload("res://mountain_sites.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Wildlife = preload("res://region_wildlife.gd")
const Abilities = preload("res://hero_abilities.gd")
const Schedule = preload("res://npc_schedule.gd")
const DAY := Schedule.DAY
var schedule := Schedule.new()
var threaded_npcs := true
var npc_batches := 0
var _watch_counts: Array[int] = []
var _watch_positions: Dictionary[Resident, int] = {}
var _deciding := false
var _hunters: Array[Resident] = []
var _workers: Array[Resident] = []
var _seats: Array[Resident] = []
# Physical occupants are stable between movement steps. Routes can change
# during decisions, so reservation owners are rechecked individually.
var _seat_bodies := {}
var _seat_claims := {}
var _allied_cells: Dictionary[Vector2i, StringName] = {}
const QUIET_TRIPS := [&"visit_home", &"visit_white", &"visit_black", &"idle", &"sect", &"crimson",
	&"gather", &"deliver", &"sell_herbs", &"herb_return", &"goal_shop", &"goal_return",
	&"buy_remedy", &"buy_insight", &"brew_pick", &"brew_shop", &"broker_deliver", &"forage_quote"]
static var CAPACITIES := PackedInt32Array(Roster.city_values("capacity"))
var capacity:=CAPACITIES.duplicate()
const CIVIC_FACTION := &"Город Белого Журавля"
const Migration=preload("res://regional_migration.gd")
const ARRIVAL_INTERVAL := Migration.INTERVAL
const ARRIVAL_SILVER := 150
const Contract = Resident.Contract
var hero_oath := Contract.new()
const GUARD_WAGE := Contract.WAGE
const SHOP_TAX_PERCENT := 15
const MERCHANT_ENTRY_DUTY := 32
const MERCHANT_REST := 12.0
const MERCHANT_SURRENDER_HP := 0.7
const MERCHANT_STOLEN_SHARE := 0.6
const ESCORT_FEE := 60
const ROAD_WARNING_DAYS := 4
const PROTECTED_RISK := 0.10
const UNESCORTED_RISK := 0.20
const SHOP_TRIPS := [&"goal_shop", &"guard_foundation_pill"]
const SHOP_RETURNS := [&"goal_return", &"guard_return"]
const TRADE_ERRANDS := [&"brew_pick", &"brew_shop", &"furnace_exit", &"furnace_shop", &"furnace_home", &"life_exit", &"life_shop",
	&"sell_herbs", &"herb_return", &"trade_tip", &"buy_remedy", &"buy_insight", &"escort", &"escort_return",
	&"visit_white", &"visit_black", &"visit_home", &"goal_shop", &"goal_return", &"guard_foundation_pill", &"guard_return"]
const CITY_ACCOUNTS := ["shop_tax_total", "shop_tax_remainder", "merchant_duty_total", "guard_payroll_total"]
const GUARD_LIMIT := 12
const MIN_CITY_WATCH := 4
const SHIFT_TASKS: Array[StringName] = [&"tavern_work", &"trade_work"]
static var ALCHEMISTS := Town.ALCHEMISTS
static var SHIFT_BUILDINGS := range(Roster.CITY_COUNT).map(func(i): return [Town.TAVERNS[i], Town.TRADERS[i]])
const SHIFT_OFFICES: Array[StringName] = [&"tavern", &"trader"]
const SHIFT_WAGES := [8, 10]
const SHIFT_SLOTS := [6, 8]
const SHIFT_COOLDOWN := DAY * 0.75
const CRAFT_WAGE := 14
const CRAFT_COMMISSION := 4
static var CRAFT_ACTIVITIES := Roster.city_values("work")
const LIVING_RESERVE := 50
const SERVICE_PRICE := 3
const STARTING_BUSINESS_CASH := [240, 360]
const BLACK_PLAZA_APPROACH := Rect2(Town.BLACK_PORTAL + Vector2(-22,19), Vector2(53,19))
const SHOP_COUNTER_REACH := 2.8
const SHOP_COUNTER_OFFSET := Vector2(0, 3.8)
const MANUAL_SHOP_WALK := "Идёт за мануалом к алхимику"
const GATE_TRAFFIC_RADIUS := 10.0
const GATE_CLEARANCE := Vector2(0.70, 0.96)
const BODY_CLEARANCE := Vector2(0.56, 0.68)
const BODY_CELL_SIZE := 8.0
# Most beasts look 12 or 15 metres ahead. Keep their queries separate from
# the fine-grained collision grid used for walking.
const WILDLIFE_CELL_SIZE := 16.0
const WALK_STALL_TIME := 6.0
const WALK_PROGRESS_DISTANCE := 0.35
const WALK_DETOUR_TIME := 6.0
const GATE_PASS_DEPTH := 3.2
const GATE_LANE_INNER := 0.48
const GATE_LANE_OUTER := 2.16
const SOUTH_GATE_APPROACH_DEPTH := 16.0
const SOUTH_GATE_APPROACH_HALF_WIDTH := 8.0
const PURSUIT_REPATH_DISTANCE := 3.0
const BANDIT_REACH := 2.7
const BANDIT_AMBUSH_SIZE := 3
const BANDIT_RAID_SIZE := 8
const BANDIT_RAID_ADVANTAGE := 1.25
const BANDIT_SUPPORT_RADIUS := 16.0
const BANDIT_CAMP_RADIUS := 6.0
const BANDIT_ADVANTAGE := 1.35
const RAID_APPROACH_RADIUS := 20.0
const GUARD_WATCH_RADIUS := 12.0
const GUARD_RESPONSE_SPEED := 1.5
const GUARD_STRIKE_PERIOD := 0.6
const GUARD_WATCH_HOURS := 9.0
const GUARD_PRACTICE_END := 16.0
const DAILY_GARRISON_MIN := 8
const HOURLY_GUARD := -2
const GUARD_DAY_OFF := -1
const DAILY_PRACTICE_START := 6.0
const DAILY_PRACTICE_END := 22.0
const GUARD_LOCAL_WALK := "Идёт к месту медитации"
const GUARD_LOCAL_PRACTICE := "Медитирует вне поста"
enum GuardDuty { WATCH, PRACTICE, REST }
const CORPSE_DAYS := 10
const LOOT_REACH := 3.2
const LOOT_COMBAT_DELAY := 0.75
const LOOT_STACKS := ["wares","ore", "artifacts", "scrolls", "pills", "medicines", "herbs", "beast_materials", "spirit_herbs", "longevity"]
const JOB_TIMEOUT := 8.0 * DAY
const UNEMPLOYMENT_LIMIT := 3.0 * DAY
const MIGRATION_INTERVAL := 9
const RECOVERY_TIME := 9.0 * DAY
const BAND_LIMIT := 12
const RAID_GOALS := ["tribute", "treasury", "shop"]
static var LORD_HOUSES := Town.LORD_HOUSES
const HUNTER_LIMIT := 4
const HUNT_RADIUS := 320.0
const HUNT_REACH := 7.0
const HUNT_LOOT_REACH := LOOT_REACH
const HUNT_DAMAGE := 0.55
const HUNT_TIMEOUT := 7.0 * DAY
const NAMES := ["Ань", "Бай", "Вэй", "Гу", "Дин", "Ли", "Лу", "Му", "Сун", "Хэ", "Цзи", "Янь"]
const GIVEN := ["Жэнь", "И", "Лань", "Мин", "Нин", "Пин", "Сяо", "Хуа", "Цин", "Юй"]
const TEMPERS := Resident.Training.TEMPERS
const AMBITIONS := ["Ищет честный заработок.", "Хочет научиться собирать ци.", "Надеется найти ночлег.", "Верит, что в городе найдётся работа.", "Присматривается к товарам."]
const BAND_ADJECTIVES := ["Серые", "Ночные", "Дикие", "Северные", "Чёрные", "Бесшумные"]
const BAND_NOUNS := ["Когти", "Клинки", "Вороны", "Тени", "Лисы", "Волки"]
const TWIG_COLORS := [Color("e27b80"), Color("a9e3ce"), Color("77b38b"), Color("db9fe9")]

const RegionContext=preload("res://region_context.gd")
var geography:RegionContext

func region_at(point:Vector2) -> int:
	return geography.region_at(point) if geography!=null else town.REGION

var town: Town
var market: Market
var wildlife: RefCounted
var all_people: Array[Resident] = []
# Roster indices can close up when a missing profession is restored.
var next_town_uid:=0
var living: Array[Resident] = []
var plants: Array[Dictionary] = []
var remains: Array[Dictionary] = []
var bodies:=preload("res://yin_bodies.gd").new()
var bands: Array[Dictionary] = []
var treasuries := PackedInt32Array(Roster.city_values("treasury"))
var businesses := Roster.CITIES.map(func(_c): return PackedInt32Array(STARTING_BUSINESS_CASH))
var white_business_cash: PackedInt32Array:
	get: return businesses[0]
	set(value): businesses[0] = value
var black_business_cash: PackedInt32Array:
	get: return businesses[1]
	set(value): businesses[1] = value
var shop_tax_total := Roster.ints(Roster.CITY_COUNT)
var shop_tax_remainder := Roster.ints(Roster.CITY_COUNT)
var merchant_duty_total := Roster.ints(Roster.CITY_COUNT)
var guard_payroll_total := Roster.ints(Roster.CITY_COUNT)
var rng := RandomNumberGenerator.new()
var navigation: Array[AStarGrid2D] = []
var interiors: Array[BuildingInterior] = []
var gate_traffic: Dictionary[Vector2, Array] = {}
var gate_cells: Dictionary[Vector2i, Array] = {}
var body_cells: Dictionary[Vector2i, Array] = {}
var _wildlife_cells: Dictionary[Vector2i, Array] = {}
var hero_body := Vector2.INF
var raid_alarm_gates := Roster.ints(Roster.CITY_COUNT,-1)
var walkable_land: Callable
var hero_hit: Callable
var hero_status: Callable
var npc_attack: Callable
var npc_guard_hit: Callable
var npc_escape: Callable
var sect := Sect.new()
var portals := preload("res://portal_service.gd").new()
var now := 0.0
const BorderResponse = preload("res://border_response.gd")
var border_response: BorderResponse
var last_day := 0
var last_craft_day := -1
var mountain_days := Mountains.new_harvest()
var next_decisions := 0.0
var next_ferry := ARRIVAL_INTERVAL
var arrival_number := 0
# Last visible traces on each freight line. A second attack cannot erase the first road's evidence.
var attack_sites := {}
var last_visit_days := Roster.ints(Roster.CITY_COUNT,-1)
var news := WorldNews.new()
var petitions := Petitions.new()
var orders := Orders.new()
var next_market_check := 0.0
var escorts: Dictionary[Resident, Resident] = {} # Merchant -> hired resident

func save_state() -> Dictionary:
	var indices := {}
	for index in all_people.size():
		indices[all_people[index]] = index
	var people: Array[Dictionary] = []
	for person in all_people:
		var saved := person.save_state()
		saved.rival = indices.get(person.rival, -1)
		people.append(saved)
	var living_ids := PackedInt32Array()
	for person in living:
		living_ids.append(indices[person])
	var saved_bands: Array[Dictionary] = []
	for band in bands:
		var members := PackedInt32Array()
		for member: Resident in band.members:
			members.append(indices[member])
		var saved_band := band.duplicate()
		saved_band.members = members
		saved_bands.append(saved_band)
	var contracts := []
	for client in escorts:
		contracts.append(Vector2i(indices[client], indices[escorts[client]]))
	var state := {
		"transport": transport.save_state(indices),
		"people": people, "living": living_ids, "bands": saved_bands, "plants": plants.duplicate(true),
		"bodies":bodies.ground.duplicate(true), "remains": remains.duplicate(true), "treasuries": treasuries.duplicate(),
		"guilds":guilds.save_state(), "trade_orders":specialties.save_orders(self),
		"specialties":specialties.stock.duplicate(true), "next_trade_search":next_trade_search,
		"mines":mines.save_state(),"smithies":smithies.save_state(),
		"grove_seed": grove.layout_seed, "longevity_harvest": grove.ready.duplicate(), "rng_seed": rng.seed, "rng_state": rng.state, "now": now, "last_day": last_day,
		"next_decisions": next_decisions, "next_ferry": next_ferry, "arrival_number": arrival_number,
		"attack_sites": attack_sites.duplicate(true), "next_market_check": next_market_check,
		"pending_decisions": schedule.snapshot(indices),
		"petitions": petitions.save_state(),
		"orders": orders.postings.duplicate(true),
		"sect_influence": orders.influence.duplicate(),
		"last_visit_days": last_visit_days.duplicate(),
		"last_craft_day": last_craft_day,
		"escort_pairs": contracts,
		"band_trade": band_trade.save_state(indices),
		"village": village.save_state(), "families": families.save_state(), "ties": ties.save_state(), "economy": economy.books.duplicate(true),
		"abodes": abodes.save_state(),
		"expeditions": expeditions.save_state(),
		"hero_oath": hero_oath.save_state(),
		"factions": factions.save_state(),
		"campaigns": campaigns.save_state(), "pharmacy": pharmacy.save_state(),
		"gate_lanes": true,
		"white_gate_arrival_routes": true,
		"black_crane_arrival_routes": true,
		"settlement_watch": true,
		"businesses": businesses.duplicate(true),
		"raid_alarm_gates": raid_alarm_gates.duplicate(),
	}
	for account in CITY_ACCOUNTS:
		state[account] = get(account).duplicate()
	return state

func restore_state(data: Variant) -> bool:
	var legacy: bool = Roster.CITY_COUNT == 3 and data is Dictionary and data.get("treasuries") is PackedInt32Array and data.treasuries.size() == 2
	if legacy:
		data = data.duplicate(true)
		data.treasuries.append(2100)
		for key in CITY_ACCOUNTS + ["raid_alarm_gates"]:
			if data.has(key):
				if not data[key] is PackedInt32Array or data[key].size() != 2:
					return false
				data[key].append(-1 if key == "raid_alarm_gates" else 0)
	if not data is Dictionary or not valid_save_header(data):
		return false
	if data.has("factions") and not factions.restore(data.factions):
		return false
	if data.has("specialties") and not specialties.restore(data.specialties):
		return false
	if not data.get("next_trade_search",0.0) is float or not is_finite(data.get("next_trade_search",0.0)):
		return false
	next_trade_search = data.get("next_trade_search",0.0)
	if data.has("mines") and not mines.restore(data.mines,data.last_day):
		return false
	if data.has("smithies") and not smithies.restore(data.smithies):
		return false
	var saved_alarms: Variant = data.get("raid_alarm_gates", Roster.ints(Roster.CITY_COUNT,-1))
	if not saved_alarms is PackedInt32Array or saved_alarms.size() != town.gates.size():
		return false
	for city in saved_alarms.size():
		if not valid_id(saved_alarms[city], town.gates[city].size(), -1):
			return false
	var people: Array[Resident] = []
	var rivals := PackedInt32Array()
	var alive_count := 0
	for saved in data.people:
		if not saved is Dictionary or not valid_id(saved.get("rival"), data.people.size(), -1):
			return false
		if saved.rival == people.size():
			return false
		var person := Resident.new("", "", "", Vector2.ZERO, 0)
		if not person.restore_state(saved, data.last_day) or person.plan_at > data.now + Schedule.PLAN_SECONDS[0] * person.plan_factor:
			return false
		people.append(person)
		rivals.append(saved.rival)
		alive_count += int(person.alive)
	var living_ids: PackedInt32Array = data.living
	if alive_count != living_ids.size() or not valid_ids(living_ids, people.size()):
		return false
	var restored_living: Array[Resident] = []
	for index in living_ids:
		if not people[index].alive:
			return false
		restored_living.append(people[index])
	var restored_bands: Array[Dictionary] = []
	for record in data.bands:
		var band := restore_band(record, people)
		if band.is_empty():
			return false
		restored_bands.append(band)
	var restored_plants: Array[Dictionary] = []
	for record in data.plants:
		var plant := restore_plant(record)
		if plant.is_empty():
			return false
		restored_plants.append(plant)
	if not village.restore(data.get("village", {"treasury": 0, "stock": PackedInt32Array([0, 0, 0]), "shipped": 0}), restored_plants, restored_living):
		return false
	if not bodies.restore(data.get("bodies",{})):return false
	var restored_remains: Array[Dictionary] = []
	for record in data.remains:
		var body := restore_remains(record)
		if body.is_empty():
			return false
		restored_remains.append(body)
	for index in rivals.size():
		# Retire loot disputes from older campaigns without losing other relationships.
		var person := people[index]
		if person.role == "Бандит":
			if person.activity in ["Спорит о разделе добычи", "Дерётся из-за добычи"]:
				person.activity = "Делит добычу"
			if rivals[index] >= 0 and people[rivals[index]].role == "Бандит":
				person.path.clear()
				person.path_index = 0
				continue
		if rivals[index] >= 0:
			people[index].rival = people[rivals[index]]
	var contracts: Variant = data.get("escort_pairs", [])
	if not contracts is Array:
		return false
	if not data.has("escort_pairs"):
		var guard_id: Variant = data.get("escort", -1)
		var client_id: Variant = data.get("escort_client", -1)
		if not valid_id(guard_id, people.size(), -1) or not valid_id(client_id, people.size(), -1) or (guard_id < 0) != (client_id < 0):
			return false
		if guard_id >= 0:
			contracts.append(Vector2i(client_id, guard_id))
	for field in ["road_warning_until", "next_market_check"]:
		if not Resident.finite_number(data.get(field, 0.0)) or data.get(field, 0.0) < 0.0:
			return false
	escorts.clear()
	for pair in contracts:
		if not pair is Vector2i or not valid_id(pair.x, people.size()) or not valid_id(pair.y, people.size()):
			return false
		var client: Resident = people[pair.x]
		var guard: Resident = people[pair.y]
		if not client.alive or not guard.alive or client.task != &"merchant" or guard.task != &"escort":
			return false
		if escorts.has(client) or escorts.find_key(guard) != null:
			return false
		escorts[client] = guard
	for worker in restored_living:
		if worker.task == &"escort" and escorts.find_key(worker) == null:
			return false
	var sites: Variant = data.get("attack_sites", {})
	if not sites is Dictionary:
		return false
	if not data.has("attack_sites") and data.has("road_warning_point"):
		sites[1] = {"point": data.road_warning_point, "until": data.get("road_warning_until", 0.0)}
	for route in sites:
		var site: Variant = sites[route]
		if not valid_id(route, CAPACITIES.size(), 1) or not site is Dictionary:
			return false
		if not site.get("point") is Vector2 or not site.point.is_finite() or not Resident.finite_number(site.get("until")) or site.until < 0:
			return false
	attack_sites = sites.duplicate(true)
	if not petitions.restore_state(data.get("petitions", {}), people, data.last_day):
		return false
	if not data.get("last_visit_day", -1) is int or data.get("last_visit_day", -1) < -1 or data.get("last_visit_day", -1) > data.last_day:
		return false
	var defaults := Roster.ints(Roster.CITY_COUNT,-1)
	defaults[1] = data.get("last_visit_day", -1)
	var visits: Variant = data.get("last_visit_days", defaults)
	if not visits is PackedInt32Array or visits.size() != CAPACITIES.size():
		return false
	for day in visits:
		if day < -1 or day > data.last_day:
			return false
	last_visit_days = visits.duplicate()
	var craft_day: Variant = data.get("last_craft_day", -1)
	if not craft_day is int or craft_day < -1 or craft_day > data.last_day:
		return false
	last_craft_day = craft_day
	next_market_check = data.get("next_market_check", 0.0)
	if not schedule.restore(data.get("pending_decisions", {}), people):
		return false
	all_people = people
	next_town_uid=0
	for person in people:
		if person.uid.begins_with("town/"):
			next_town_uid=maxi(next_town_uid,person.uid.trim_prefix("town/").to_int()+1)
	for index in people.size():
		people[index].social_id=index
		assign_identity(people[index])
	living = restored_living
	if data.has("guilds") and not guilds.restore(data.guilds,people):
		return false
	if not specialties.restore_orders(self,data.get("trade_orders",[]),data.now):
		return false
	for city in town.city_areas.size():
		var artisan := office_holder(city, &"alchemist")
		market.register_artisan(city, null)
		if artisan != null:
			train_artisan(artisan, city)
	if not hero_oath.restore(data.get("hero_oath", {}), data.last_day):
		return false
	if not band_trade.restore(data.get("band_trade", []), all_people, data.last_day):
		return false
	raid_alarm_gates = saved_alarms.duplicate()
	bands = restored_bands
	plants = restored_plants
	remains = restored_remains
	treasuries = data.treasuries.duplicate()
	if data.has("businesses"):
		businesses = data.businesses.duplicate(true)
	else:
		for city in Roster.CITY_COUNT:
			var key: String = Roster.CITIES[city].key + "_business_cash"
			businesses[city] = data.get(key,PackedInt32Array(STARTING_BUSINESS_CASH)).duplicate()
	for account in CITY_ACCOUNTS:
		set(account, data.get(account, Roster.ints(Roster.CITY_COUNT)).duplicate())
	rng.seed = data.rng_seed
	rng.state = data.rng_state
	now = data.now
	last_day = data.last_day
	if data.has("grove_seed"):
		if not data.grove_seed is int:
			return false
		grove.setup(town, walkable_land, data.grove_seed)
	if data.has("longevity_harvest") and not grove.restore(data.longevity_harvest, last_day):
		return false
	for actor in living:
		actor.life.today = last_day
	next_decisions = data.next_decisions
	next_ferry = data.next_ferry
	arrival_number = data.arrival_number
	var black_lord := office_holder(1, &"lord")
	if black_lord != null:
		if black_lord.faction.is_empty():
			black_lord.faction = StringName(Town.CITY_NAMES[1])
		if black_lord.practice_hours == Vector2.ZERO:
			black_lord.practice_hours = Resident.LORD_PRACTICE_HOURS
	if not data.get("gate_lanes", false):
		update_legacy_gate_routes()
	if not data.get("white_gate_arrival_routes", false):
		restore_south_gate_arrivals()
	if not data.get("black_crane_arrival_routes", false):
		index_gate_traffic()
		restore_intercity_gate_crowd(Town.NORTH_GATE, 0)
		restore_intercity_gate_crowd(Town.BLACK_SOUTH_GATE, 1)
		for person in living:
			if person.task == &"arrival" and person.market_city == 1 and not person.leaving_south_gate:
				route_arrival(person)
	clear_staff_from_doorways()
	for person in living:
		if person.task == &"merchant" and person.market_city == 0:
			person.market_city = 1
		if person.task == &"merchant" and person.merchant_destination < 0 and not person.path.is_empty():
			person.merchant_destination = town.city_at(person.path[-1])
			if person.merchant_destination >= 0:
				person.merchant_duty_charged = town.city_at(person.point) == person.merchant_destination
		if person.paid_guard and not person.path.is_empty():
			var room := town.building_at(person.point, 0.0)
			if room in Town.BARRACKS_IDS and town.building_at(person.path[person.path_index], 0.0) != room:
				var goal := person.path[-1]
				route_to(person, goal, town.city_at(goal))
	if not data.has("businesses") and not data.has("black_business_cash"):
		add_black_trader()
	if data.has("economy") and not economy.restore(data.economy,last_day):
		return false
	if economy.books[Factions.BRANCHES].closed:
		sect.members.clear()
		sect.formation.clear()
	elif not sect.restore(all_people, add_person, economy.books[Factions.BRANCHES].get("rebuilt",false)):
		return false
	if not orders.restore_state(data.get("orders", {}), sect, bands, petitions.inbox, now, data.get("sect_influence", Roster.ints(Roster.CITY_COUNT))):
		return false
	if legacy:
		populate_inland()
	if not portals.setup(town, all_people, add_person, last_day):
		return false
	for side in Pharmacy.SIDES:
		if economy.books[side].closed and (factions.hero == side or living.any(func(p): return Factions.of(p) == side)):
			return false
	if data.has("expeditions") and not expeditions.restore(data.expeditions,self):
		return false
	if not abodes.restore(data.get("abodes",{}),self):
		return false
	if data.has("ties") and not ties.restore(data.ties,self):
		return false
	if data.has("families") and not families.restore(data.families,all_people,last_day):
		return false
	if data.has("pharmacy") and not pharmacy.restore(data.pharmacy):
		return false
	if village.last_tribute_day > last_day:
		return false
	if data.has("campaigns") and not campaigns.restore(data.campaigns, all_people, grove.points, now):
		return false
	if data.has("transport") and not transport.restore(data.transport,self):
		return false
	if not data.get("settlement_watch", false):
		Watch.review(self, true)
	schedule.rebuild(living, SHIFT_TASKS)
	index_gate_traffic()
	return true

func rescale_saved_clock(calendar_scale: float, runtime_offset: float) -> void:
	now *= calendar_scale
	for group in campaigns.groups:
		group.until *= calendar_scale
		if group.has("watch_start"):
			group.watch_start *= calendar_scale
		if group.has("claim_since"):
			group.claim_since *= calendar_scale
	for posting in orders.postings.values():
		posting.issued *= calendar_scale
	for site in attack_sites.values():
		site.until *= calendar_scale
	next_market_check *= calendar_scale
	if next_decisions > 0.0:
		next_decisions += runtime_offset
	for person in all_people:
		person.plan_at = 0.0
		person.last_income_at *= calendar_scale
		person.shift_ends_at *= calendar_scale
		person.hunt_until *= calendar_scale
		if person.cultivation != null and person.cultivation.breakthrough_finish_at >= 0.0:
			person.cultivation.breakthrough_finish_at += runtime_offset
	for band in bands:
		band.last_raid *= calendar_scale
	for body in remains:
		body.decays_at *= calendar_scale
	schedule.rebuild(living, SHIFT_TASKS)

static func valid_save_header(data: Dictionary) -> bool:
	if data.has("businesses"):
		if not data.businesses is Array or data.businesses.size() != Roster.CITY_COUNT:
			return false
		for cash in data.businesses:
			if not Resident.valid_stack(cash, SHIFT_TASKS.size()):
				return false
	for city in Roster.CITY_COUNT:
		var key: String = Roster.CITIES[city].key + "_business_cash"
		if data.has(key) and not Resident.valid_stack(data[key], SHIFT_TASKS.size()):
			return false
	for account in CITY_ACCOUNTS:
		if data.has(account) and not Resident.valid_stack(data[account], CAPACITIES.size()):
			return false
	for rest in data.get("shop_tax_remainder", []):
		if rest >= 100:
			return false
	for flag in ["gate_lanes", "white_gate_arrival_routes", "black_crane_arrival_routes", "settlement_watch"]:
		if data.has(flag) and not data[flag] is bool:
			return false
	for key in ["people", "bands", "plants", "remains"]:
		if not data.get(key) is Array:
			return false
	for key in ["last_day", "next_ferry", "arrival_number"]:
		var value: Variant = data.get(key)
		if not value is int or value < 0:
			return false
	for key in ["now", "next_decisions"]:
		var value: Variant = data.get(key)
		if not Resident.finite_number(value) or value < 0.0:
			return false
	return data.get("living") is PackedInt32Array and data.get("rng_seed") is int and data.get("rng_state") is int \
		and Resident.valid_stack(data.get("treasuries"), CAPACITIES.size())

static func valid_id(value: Variant, size_in: int, minimum := 0) -> bool:
	return value is int and value >= minimum and value < size_in

static func valid_ids(ids: PackedInt32Array, size_in: int) -> bool:
	var seen := {}
	for id in ids:
		if not valid_id(id, size_in) or seen.has(id):
			return false
		seen[id] = true
	return true

static func restore_band(data: Variant, people: Array[Resident]) -> Dictionary:
	if not data is Dictionary or not data.get("name") is String or not data.get("camp") is Vector2:
		return {}
	if not data.camp.is_finite() or not data.get("members") is PackedInt32Array or not valid_ids(data.members, people.size()):
		return {}
	if not valid_id(data.get("raid_city"), CAPACITIES.size(), -1) or not valid_id(data.get("split_rule"), 3):
		return {}
	if not Resident.finite_number(data.get("last_raid")):
		return {}
	if data.get("raid_goal", "treasury") not in RAID_GOALS or not valid_id(data.get("last_target", -1), CAPACITIES.size(), -1):
		return {}
	var members: Array = []
	for index in data.members:
		members.append(people[index])
	var result:={"name": data.name, "camp": data.camp, "members": members, "raid_city": data.raid_city,
		"raid_goal": data.get("raid_goal", "shop" if data.raid_city < 0 else "treasury"), "last_target": data.get("last_target", -1),
		"last_raid": data.last_raid, "split_rule": data.split_rule}
	if data.has("id"):
		var domains=preload("res://regional_domains.gd")
		if not domains.valid_camp(data) or data.get("point")!=data.camp:return {}
		for key in ["id","supplies","wins"]:
			if not data.get(key) is int or data[key]<0:return {}
			result[key]=data[key]
		result.point=data.camp
		for key in domains.camp_fields():result[key]=data[key]
	return result

static func restore_plant(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("point") is Vector2 or not data.point.is_finite():
		return {}
	if not valid_id(data.get("city"), CAPACITIES.size(), -1) or not valid_id(data.get("kind"), Market.HERB_NAMES.size()):
		return {}
	if not data.get("ripe") is bool or not data.get("ready_on") is int or data.ready_on < 0:
		return {}
	return {"city": data.city, "point": data.point, "kind": data.kind, "ripe": data.ripe, "ready_on": data.ready_on}

static func restore_remains(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("point") is Vector2 or not data.point.is_finite():
		return {}
	if not data.get("name") is String or not data.get("silver") is int or data.silver < 0:
		return {}
	if not data.get("bag") is bool or not data.get("wildlife_kill") is bool or not Resident.finite_number(data.get("decays_at")):
		return {}
	data = Market.expand_medicines(Cultivation.expand_scrolls(data))
	var inventory := {"scrolls": Cultivation.MANUALS.size(), "pills": Cultivation.PILLS.size(), "medicines": Market.MEDICINE_NAMES.size(), "herbs": 4}
	for key in inventory:
		if not Resident.valid_stack(data.get(key), inventory[key]):
			return {}
	var rank: Variant = data.get("rank", -1)
	var technique: Variant = data.get("technique", "")
	var species: Variant = data.get("species", "")
	if not rank is int or rank < -1 or rank > Cultivation.STAGES.size() * Cultivation.LEVELS_PER_REALM or not technique is String or (species != "" and species not in Wildlife.SPECIES):
		return {}
	var beast_id: Variant = data.get("beast_id", -1)
	if not beast_id is int or beast_id < -1 or (beast_id >= 0 and species.is_empty()):
		return {}
	var longevity: Variant = data.get("longevity", PackedInt32Array([0,0,0,0,0]))
	if not Resident.valid_stack(longevity, 5):
		return {}
	var plants: Variant = data.get("spirit_herbs", Mountains.empty_stock())
	if not Resident.valid_stack(plants, Mountains.HERBS.size()):
		return {}
	var materials: Variant = BeastLoot.restore_stack(data.get("beast_materials", BeastLoot.drops(species, rank)))
	if materials == null:
		return {}
	var ore: Variant = Mines.unpack(data.get("ore",Mines.empty()))
	var wares: Variant = data.get("wares",Specialties.empty())
	if not Mines.valid(ore) or not Resident.valid_stack(wares,2):
		return {}
	var artifacts: Variant = data.get("artifacts",Cultivation.Equipment.empty())
	if not Cultivation.Equipment.valid(artifacts):
		return {}
	return {"wares":wares.duplicate(),"ore":ore.duplicate(),"artifacts": Cultivation.Equipment.load_stack(artifacts), "point": data.point, "name": data.name, "silver": data.silver, "bag": data.bag,
		"wildlife_kill": data.wildlife_kill, "decays_at": data.decays_at, "scrolls": data.scrolls.duplicate(),
		"pills": data.pills.duplicate(), "medicines": data.medicines.duplicate(), "herbs": data.herbs.duplicate(),
		"beast_materials": materials, "spirit_herbs": plants.duplicate(), "longevity": longevity.duplicate(),
		"rank": rank, "technique": technique, "species": species, "beast_id": beast_id}

func setup(layout: Town, shops: Market, animals: RefCounted, land: Callable, hit_player: Callable,
		player_status: Callable, seed: int, rooms: Array[BuildingInterior]) -> void:
	town = layout
	index_gate_areas()
	interiors = rooms
	market = shops
	market.sale_completed.connect(tax_shop_sale)
	wildlife = animals
	if wildlife != null:
		wildlife.beast_slain.connect(on_beast_slain)
		wildlife.rescue.connect(on_rescue)
	walkable_land = land
	grove.setup(town, land, seed)
	hero_hit = hit_player
	hero_status = player_status
	rng.seed = seed + 1705
	for person: Resident in Resident.populate():
		person.home_city = 0
		person.silver = rng.randi_range(10, 70)
		add_person(person)
	for city in town.city_areas.size():
		navigation.append(build_navigation(town.city_areas[city]))
	assign_office(living[0], &"tavern", 0)
	assign_office(living[11], &"alchemist", 0)
	assign_office(living[13], &"lord", 0)
	for index in [16, 17, 18]:
		living[index].paid_guard = true
		living[index].faction = CIVIC_FACTION
		living[index].office = &"guard"
	if town.city_areas.size() > 1:
		add_office_holder("Мо Юнь", &"lord", 1, 10, 3)
		add_office_holder("Хэ Сюэ", &"alchemist", 1, 9, 1)
		add_office_holder("Сю Вэй", &"tavern", 1, 7, 5)
		for index in 12:
			var center := town.city_areas[1].get_center()
			var person := new_traveler(nearest_walkable(1, center + Vector2(index % 4 * 3, 10 + index / 4.0 * 4)))
			person.home_city = 1
			person.market_city = 1
			person.role = "Горожанин"
			add_person(person)
	sow_herbs(0, 2)
	ferry_arrives(9, true)
	spawn_merchant()
	add_black_trader()
	sect.populate(add_person)
	populate_inland()
	portals.setup(town, all_people, add_person, last_day)
	Factions.populate(add_person)
	Factions.populate_schools(add_person)
	for p in living:
		if Pharmacy.teacher(p):
			Pharmacy.train(p)
		if p.office in [&"sect_head",&"crimson_head"]:
			p.receive_artifact(2)
			p.receive_artifact(Cultivation.Equipment.SHELL)
		elif p.office == &"crimson_scout" or p.person_name == "Лу Ин":
			p.receive_artifact(0)
			p.receive_artifact(Cultivation.Equipment.JADE)
	village.populate(self)
	for city in town.city_areas.size():
		add_office_holder(Smithies.NAMES[city],&"smith",city,SHIFT_BUILDINGS[city][1],3)
	for side in Roster.sect_ids:
		smithies.appoint(self,side)

func populate_inland() -> void:
	for city in range(2, Roster.CITY_COUNT):
		var staff: Array = Roster.CITIES[city].staff
		add_office_holder(staff[0], &"lord", city, LORD_HOUSES[city], 3)
		add_office_holder(staff[1], &"alchemist", city, ALCHEMISTS[city], 1)
		add_office_holder(staff[2], &"tavern", city, Town.TAVERNS[city], 5)
		add_office_holder(staff[3], &"trader", city, Town.TRADERS[city], 1)
		for index in 12:
			var point := town.portals[city] + Vector2(4 + index % 4 * 3, 10 + index / 4.0 * 4)
			var person := new_traveler(nearest_walkable(city, point))
			person.home_city = city
			person.market_city = city
			person.role = "Горожанин"
			add_person(person)
		sow_herbs(city, 3)
		var merchant := new_traveler(town.portals[city])
		merchant.role = "Путевой торговец"
		merchant.task = &"merchant"
		merchant.market_city = city
		merchant.silver = 750
		add_person(merchant)
		start_merchant_trip(merchant, city)

func add_black_trader() -> void:
	if office_holder(1, &"trader") == null:
		add_office_holder("Чэн Хай", &"trader", 1, Town.BLACK_TRADE, 1)

func assign_identity(person:Resident) -> void:
	if not person.uid.is_empty():return
	next_town_uid=maxi(next_town_uid,person.social_id)
	person.uid="town/%d"%next_town_uid
	next_town_uid+=1

func add_person(person: Resident, initialize_life := true) -> void:
	if initialize_life:
		person.life.start_resident(person.person_name, person.cultivation, last_day)
	person.social_id=all_people.size()
	assign_identity(person)
	all_people.append(person)
	living.append(person)
	_wildlife_cells.clear()
	index_body(person)

func add_office_holder(person_name: String, office: StringName, city: int, building_id: int, art: int) -> void:
	var stage := Resident.CORE if office == &"lord" else Resident.MORTAL
	var person := Resident.new(person_name, "", "Знает своё ремесло и дорожит доверием города.", office_position(building_id), art, building_id, stage)
	if office == &"lord":
		person.practice_hours = Resident.LORD_PRACTICE_HOURS
	person.home_city = city
	person.silver = 100
	if office == &"smith":
		assign_office(person,office,city)
	add_person(person)
	if office != &"smith":
		assign_office(person,office,city)

func office_position(building_id: int) -> Vector2:
	return Vector2(town.buildings[building_id].foot) - Vector2(1.2, 1.7)

func clear_staff_from_doorways() -> void:
	for person in living:
		if person.person_name == "Цай Мэй" and person.room == Town.TAVERN \
			and person.point.distance_squared_to(Vector2(24664, 85609.45)) < 0.04:
			person.point = Town.TAVERN_TEA_STALL
		if person.office not in [&"lord", &"alchemist", &"tavern"] or person.room != person.home_room \
			or person.home_room < 0 or person.home_room >= town.buildings.size():
			continue
		var foot: Vector2 = town.buildings[person.home_room].foot
		var offset := person.point - foot
		if absf(offset.x) < 0.75 and offset.y > -2.6 and offset.y < -0.5:
			person.point.x = office_position(person.home_room).x

func assign_office(person: Resident, office: StringName, city: int) -> void:
	person.office = office
	person.market_city = city
	match office:
		&"lord":
			person.role = "Лорд города"
			person.faction = StringName(Town.CITY_NAMES[city])
		&"alchemist":
			person.role = "Алхимик"
			train_artisan(person, city)
		&"tavern": person.role = "Хозяин таверны"
		&"trader":
			person.role = "Смотритель торгового двора"
		&"smith":
			person.point = town.buildings[person.home_room].foot + Vector2(1.75,-1.7)
			person.practice_hours = Vector2(20,6)
			Smithies.train(person,false)

func train_artisan(person: Resident, city: int) -> void:
	if person.cultivation == null:
		person.cultivation = Cultivation.new(10, 1.0, false)
		person.cultivation.traits = person.traits
	var c := person.cultivation
	if c.alchemy_level() == 0:
		# City professionals have a copy of the workshop manual and its recipes.
		c.learn_manual(Cultivation.ALCHEMY)
		c.manual_levels[Cultivation.ALCHEMY] = mini(c.rank, 20)
		if c.rank < 10:
			c.select_manual(Cultivation.ALCHEMY)
			person.practice_hours = Resident.LORD_PRACTICE_HOURS
	for id in 7:
		c.alchemy.learn(id)
	c.alchemy.learn(Alchemy.LONGEVITY)
	if city == Market.CORE_PILL_CITY:
		c.alchemy.learn(Alchemy.LONGEVITY + 1)
		c.alchemy.learn(Alchemy.LONGEVITY + 2)
	market.register_artisan(city, c)

func office_holder(city: int, office: StringName) -> Resident:
	for person in living:
		if person.home_city == city and person.office == office and person.alive:
			return person
	return null

func population(city: int) -> int:
	var count := 1 if city == 0 else 0
	for person in living:
		if person.home_city == city:
			count += 1
	return count

func new_traveler(point: Vector2) -> Resident:
	var id := arrival_number
	arrival_number += 1
	@warning_ignore("integer_division")
	var given_index := (id + id / NAMES.size()) % GIVEN.size()
	var name: String = NAMES[id % NAMES.size()] + " " + GIVEN[given_index]
	if all_people.any(func(existing: Resident) -> bool: return existing.person_name == name):
		name += " (%d)" % (id + 1)
	var character: String = "%s %s" % [TEMPERS[id % TEMPERS.size()], AMBITIONS[given_index % AMBITIONS.size()]]
	var person := Resident.new(name,
		"Приезжий", character, point, id % 2, -1,
		Resident.MORTAL, Color.from_hsv(fposmod(id * 0.137, 1.0), 0.22, 0.93))
	person.silver = 100 if id % 3 == 0 else rng.randi_range(25, 92)
	person.managed = true
	person.last_income_at = now
	return person

func free_beds() -> PackedInt32Array:
	var slots := PackedInt32Array()
	for city in town.city_areas.size():
		slots.append(0 if under_attack(city) else maxi(0, capacity[city] - population(city)))
	return slots

func settlement_slots() -> PackedInt32Array:
	var slots := free_beds()
	for resident in living:
		if resident.task == &"arrival" and slots[resident.market_city] > 0:
			slots[resident.market_city] -= 1
	return slots

func ferry_arrives(count: int, initial := false, announced:=false) -> void:
	if not initial and not announced:
		news_recorded.emit("В Белый Журавль прибыла лодка. Пассажиров на борту — %d." % count, null, 0)
	var slots := settlement_slots()
	var guard := Watch.officer(self, 0)
	var asking := 0
	var dock := Vector2(Town.SPAWN)
	var occupied: Array[Vector2] = []
	for resident in living:
		if resident.point.distance_squared_to(dock) < 144.0:
			occupied.append(resident.point)
	var player: Dictionary = hero_status.call()
	if player.alive and dock.distance_squared_to(player.point) < 144.0:
		occupied.append(player.point)
	for index in count:
		var point := dock + Vector2((index % 5 - 2) * 0.65, (index / 5.0 - 0.8) * 1.5 - 2.2)
		var companion := initial and index == 7
		if companion:
			point = dock + Vector2(-1.9, -0.25)
		var landing := point
		if occupied.any(func(other: Vector2) -> bool: return ((other - landing) / BODY_CLEARANCE).length_squared() < 1.0):
			point = free_gate_position(landing, Town.GATE, occupied, 12, false, BODY_CLEARANCE)
		occupied.append(point)
		var passenger := new_traveler(point)
		passenger.silver = ARRIVAL_SILVER
		add_person(passenger)
		if guard != null and slots[0] <= 0:
			asking += 1
			passenger.task = &"ask_guard"
			passenger.market_city = 0
			passenger.activity = "Идёт спросить стражу о жилье в других городах"
			set_route(passenger, PackedVector2Array([Town.GATE + Vector2(index % 5 - 2, 6.0)]))
			continue
		passenger.task = &"arrival"
		passenger.market_city = 1 if index % 3 == 2 else 0
		if not initial and index == count-1 and count>=5 and slots.size() > 2:
			passenger.market_city = 2 + last_day % (slots.size() - 2)
		if not initial and index < 3:
			var priority := 0
			for city in slots.size():
				var missing: int = 20 - (capacity[city] - slots[city])
				if missing > priority and recovering(city):
					priority = missing
					passenger.market_city = city
		if slots[passenger.market_city] <= 0:
			for city in slots.size():
				if slots[city] > 0:
					passenger.market_city = city
					break
		slots[passenger.market_city] -= 1
		route_arrival(passenger)
		if companion:
			passenger.memory.ferry = Resident.Memory.Ferry.WAITING
			passenger.pause = 12.0
			passenger.activity = "Ждёт у пристани"
	if asking > 0:
		news_recorded.emit("Стражник %s предупреждает прибывших у южных ворот. В Белом Журавле нет мест." % guard.person_name, guard, 0)

func arrival_destination(person: Resident) -> Vector2:
	var slot := all_people.find(person) % 10
	return town.portals[person.market_city] + Vector2(9.0 + (slot % 5) * 2.0, 1.8 + (slot / 5.0) * 1.3)

func route_arrival(person: Resident) -> void:
	var city := person.market_city
	person.leaving_south_gate = false
	person.activity = "Идёт в " + Town.DESTINATIONS[city]
	var origin := town.city_at(person.point)
	if origin == 0 and nearby_gate(person.point) == Town.GATE:
		route_south_gate_arrival(person, true)
	elif origin < 0 and person.point.y >= Town.GATE.y - Town.WALL_THICKNESS and person.point.distance_to(Vector2(Town.SPAWN)) < 70.0:
		route_south_gate_arrival(person, false)
	elif city == 1 and origin < 1:
		if origin == 0 and can_pay_portal(person, portals.fare(origin, city)):
			route_between_cities(person, arrival_destination(person), city)
		else:
			route_black_crane_arrival(person, origin)
	else:
		route_between_cities(person, arrival_destination(person), city)

func route_black_crane_arrival(person: Resident, origin: int) -> void:
	var gate := Town.BLACK_SOUTH_GATE
	var lane := gate_lane(person, 1, gate, true)
	var arrival := Vector2(lane.x, gate.y - GATE_PASS_DEPTH)
	var offset := posmod(person.person_name.hash(), 5)
	var district := Vector2(0, -23.0 - offset * 1.4)
	if lane.x < gate.x + 0.9:
		district = Vector2(-18.0 - offset * 2.0, -17.5 - offset * 1.1)
	elif lane.x > gate.x + 1.7:
		district = Vector2(17.0 + offset * 2.0, -13.6 - offset * 0.7)
	var destination := gate + district
	if origin == 1:
		set_route(person, local_path(1, person.point, destination))
		return

	if origin < 0:
		route_to(person,destination,1)
		return
	var points := departure_path(0,person.point,gate_lane(person,0,Town.NORTH_GATE,false),Vector2.DOWN)
	# Keep the approach lane until the turn into the district.
	var road := town.intercity_road
	for i in range(road.find(Town.NORTH_GATE)+1, road.find(gate)):
		points.append(road[i])
	points.append(Vector2(lane.x, gate.y + GATE_PASS_DEPTH))
	points.append(lane)
	points.append(arrival)
	points.append(destination)
	set_route(person, points)

func departure_path(city: int, point: Vector2, lane: Vector2, inward: Vector2) -> PackedVector2Array:
	var inside := lane + inward * GATE_PASS_DEPTH
	var outside := lane - inward * GATE_PASS_DEPTH
	if (point - inside).dot(inward) <= 0.2 and absf(point.x - lane.x) < 3.0 and local_segment_clear(point, outside):
		return PackedVector2Array([outside])
	if local_segment_clear(point, inside):
		return PackedVector2Array([inside, lane, outside])
	var approach := lane + inward * 12.0
	var path := local_path(city, point, approach)
	path.append_array(PackedVector2Array([inside, lane, outside]))
	return path

func route_south_gate_arrival(person: Resident, inside: bool) -> void:
	person.leaving_south_gate = true
	var points := PackedVector2Array()
	var start := person.point
	if not inside:
		var lane := gate_lane(person, 0, Town.GATE, true)
		var inward := gate_inward(0, Town.GATE) * GATE_PASS_DEPTH
		start = lane + inward
		points.append_array(PackedVector2Array([lane - inward, lane, start]))
	elif start.y > Town.GATE.y - GATE_PASS_DEPTH:
		start.y = Town.GATE.y - GATE_PASS_DEPTH
		points.append(start)
	points.append(south_gate_exit(person, start))
	set_route(person, points)

static func south_gate_exit(person: Resident, point: Vector2) -> Vector2:
	var offset := point.x - Town.GATE.x
	var depth := clampf(Town.GATE.y - point.y + 0.6, 7.0, 9.5)
	var spacing := posmod(person.person_name.hash(), 5) * 0.8
	if offset < 0.85:
		# Pass the west end of the tavern before turning toward the center.
		return Town.GATE + Vector2(-20.0, -7.6 - spacing * 0.30)
	if offset > 1.75:
		return Town.GATE + Vector2(12.0 + spacing, -depth)
	return Vector2(point.x, Town.GATE.y - 12.0 - spacing)

func settle_arrival(person: Resident) -> void:
	if person.memory.ferry == Resident.Memory.Ferry.WAITING:
		person.memory.ferry = Resident.Memory.Ferry.NONE
	var city := person.market_city
	if town.city_at(person.point) != city:
		route_arrival(person)
		return
	if population(city) < capacity[city] and not person.oath.enemy_of(city):
		var migrant := person.role == "Переселенец"
		person.home_city = city
		person.role = "Горожанин"
		person.task = &"idle"
		if migrant:
			if recruit_guard_for_recovery(person, city) or start_business_shift(person, city):
				return
		person.last_income_at = now
		return
	var guard := Watch.officer(self, city)
	var other := Watch.vacancy(self, person, settlement_slots(), guard)
	if other >= 0:
		Watch.transfer(self, person, city, other, guard)
		return
	if guard != null:
		Watch.disperse(self, person, city, guard)
		return
	# All towns are full. Do not bounce rejected applicants between the same
	# camp and gate, or count a wait for housing as a spell of unemployment.
	person.task = &"settlement_wait"
	person.activity = "Ждёт свободного места в городе"

func resettle_waiters() -> void:
	Watch.review(self)

# Residents have first refusal via seek_trade. A vacancy still open on market
# day brings one new trader with their own capital through the White Crane gate.
func replace_merchants() -> void:
	if last_day % 3 != 0 or town.city_areas.size() < 2:
		return
	var covered := {}
	var active := 0
	for p in living:
		if p.task in [&"merchant",&"trade_tip"] and p.home_city <= 0 and guilds.trip_for(self,p).is_empty():
			covered[p.market_city] = true
			active += 1
	if active >= town.city_areas.size() - 1:
		return
	for city in range(1,town.city_areas.size()):
		if not covered.has(city):
			spawn_merchant(city,true)
			return

func spawn_merchant(destination := 1,replacement := false) -> void:
	if town.city_areas.size() < 2:
		return
	var merchant := new_traveler(town.portals[0])
	merchant.role = "Путевой торговец"
	merchant.task = &"merchant"
	merchant.market_city = destination
	merchant.merchant_destination = destination
	merchant.silver = 750
	add_person(merchant)
	if replacement:
		news_recorded.emit("%s прибыл в Белый Журавль, чтобы заняться путевой торговлей." % merchant.person_name,merchant,0)
	trade_at_shop(merchant)

func local_quote(city := 1) -> Dictionary:
	if office_holder(city, &"alchemist") == null:
		return {}
	var quote := Freight.attach_prices(market, city, market.freight_quote(city) if city > 0 else {})
	if Specialties.product(city) >= 0:
		quote.industry = specialties.bids(self,city)
	var bulletin := guilds.bulletin(self,city)
	if not bulletin.is_empty():
		quote.guild = bulletin
	return quote

func trade_rumor(city: int, source := -1) -> String:
	if source < 0:
		source = maxi(1, city)
	if town == null or source >= town.city_areas.size() or office_holder(city, &"tavern") == null:
		return ""
	var packet := news.latest(city, source)
	var quote: Dictionary = local_quote(city) if city == source else packet.get("quote", {})
	if city != source and (packet.is_empty() or not WorldNews.fresh(packet,now - WorldNews.RUMOR_DAYS * DAY)):
		return ""
	if not quote.has("price") or quote.price <= Market.IMPORT_PRICE or quote.bids.is_empty():
		return ""
	if city == source:
		return "Не хватает лечебных пилюль. Цена в лавке — %d, за привозную дают %d серебра." % [quote.price, quote.bids[0]]
	return "День %d · Не хватало лечебных пилюль. Просили %d, за привозную давали %d серебра." % [1 + int(packet.at / DAY), quote.price, quote.bids[0]]

func free_for_trade(person: Resident, city: int) -> bool:
	return person.alive and person.home_city == city and person.task in [&"", &"idle"] \
		and person.office.is_empty() and person.faction.is_empty() and not person.paid_guard and not person.guard_defending \
		and person.contract_city < 0 and person.den_order < 0 and person.rival == null and not person.is_trading_post_keeper() \
		and (person.cultivation == null or not person.cultivation.breaking_through()) \
		and town.city_at(person.point) == city and town.building_at(person.point, 0.0) < 0

func end_trade_errand(person: Resident) -> void:
	person.task = &"idle" if person.managed else &""
	person.path.clear()
	person.path_index = 0
	person.activity = "Вернулся в город"

func wants_escort(person: Resident, destination := -1) -> bool:
	if destination < 0:
		destination = maxi(1, person.market_city)
	var quote := news.delivered_quote(now - WorldNews.RUMOR_DAYS * DAY, destination)
	var overdue: bool = quote.get("price", 0) >= Market.IMPORT_PRICE + 2 * Market.PRICE_STEP
	var risky := quote.is_empty() or news.dangerous(0, destination, now) or overdue
	return risky and (person.cultivation == null or person.cultivation.rank < 10 or person.personality.contains("Осторожн"))

# Estimate at the supplier. A packet contains the successive bids the shop
# could pay at departure, including its stock and cash limits at that time.
func estimate_trip(person: Resident, destination: int, opening := false) -> Dictionary:
	var quote := news.delivered_quote(now - WorldNews.RUMOR_DAYS * DAY, destination)
	if quote.is_empty() and not opening:
		return {}
	var bids := PackedInt32Array()
	if opening:
		bids.resize(Market.FREIGHT_BATCH)
		bids.fill(Market.DELIVERY_PRICE)
	else:
		bids = quote.bids
	var protected_trip := escorts.has(person) or wants_escort(person, destination)
	var best := outbound_offer(person,destination,opening,quote,bids,protected_trip,false)
	# Teams are available with an escort. Owners can also hitch their own horse.
	if not opening and (protected_trip or person.horse):
		var wagon := outbound_offer(person,destination,opening,quote,bids,protected_trip,true)
		if not wagon.is_empty() and (best.is_empty() or wagon.daily > best.daily):
			return wagon
	return best

func outbound_offer(person: Resident, destination: int, opening: bool, quote: Dictionary, bids: PackedInt32Array, protected_trip: bool, cart: bool) -> Dictionary:
	var rent := Freight.rent(person) if cart else 0
	var fee := ESCORT_FEE if protected_trip and not escorts.has(person) else 0
	var expenses := fee + rent + 2 * MERCHANT_ENTRY_DUTY
	var cost := market.price_at(0, Market.Item.MEDICINE_FIRST)
	var supply := maxi(0, market.stock[0][Market.Item.MEDICINE_FIRST] - Market.LOCAL_RESERVE)
	var owned := person.medicines[0]
	var budget := maxi(0, person.silver - expenses)
	@warning_ignore("integer_division")
	var count := mini(mini(bids.size(),Freight.pill_slots(person,cart)), owned + mini(supply, budget / cost))
	if count < owned or person.silver < expenses:
		return {}
	var revenue := 0
	for unit in count:
		revenue += bids[unit]
	var herb_plan := Freight.plan(market, person, 0, quote, budget - (count - owned) * cost, revenue, Freight.CART if cart else Freight.capacity(person))
	if cart and not Freight.needs_cart(person,herb_plan,count):
		return {}
	revenue += herb_plan.sales
	if revenue == 0:
		return {}
	var risk := 0
	if news.dangerous(0, destination, now):
		risk = ceili(revenue * (PROTECTED_RISK if protected_trip else UNESCORTED_RISK))
	var margin := revenue - (count - owned) * cost - expenses - risk - int(herb_plan.cost)
	var distance := town.freight_distances[destination]
	var duration := 2.0 * distance / Caravans.speed(person,cart)
	return {"city": destination, "buy": count - owned, "margin": margin, "daily": margin * DAY / duration,
		"fee": fee, "risk": risk, "distance": distance, "bid": bids[0] if count > 0 else 0, "opening": opening, "herbs": herb_plan, "cart":cart, "rent":rent}

func trade_margin(person: Resident, destination := -1) -> int:
	if destination < 0:
		destination = maxi(1, person.market_city)
	return estimate_trip(person, destination).get("margin", 0)

func choose_trip(person: Resident, recruiting := false, excluded := {}) -> Dictionary:
	var best := {}
	var uninformed := true
	for destination in range(1, town.city_areas.size()):
		if not news.latest(0, destination).is_empty():
			uninformed = false
		if excluded.has(destination):
			continue
		var offer := estimate_trip(person, destination)
		if recruiting and trade_rumor(0, destination).is_empty() and offer.get("herbs", {}).get("sales", 0) <= 0:
			continue
		if offer.is_empty() or offer.margin <= 0 or (recruiting and not accepts_trade_risk(person, offer.margin)):
			continue
		if best.is_empty() or offer.daily > best.daily:
			best = offer
	# Before anyone has visited White Crane, the original carrier opens the road
	# at the customary rate. Later, wait for a fresh report if none is profitable.
	if uninformed and not recruiting and excluded.is_empty():
		var opening := estimate_trip(person, maxi(1, person.market_city), true)
		if not opening.is_empty() and opening.margin > 0:
			return opening
	return best

func accepts_trade_risk(person: Resident, margin: int) -> bool:
	var minimum := 100 if person.personality.contains("Осторожн") else 25
	return margin >= minimum

func seek_trade(speaker: Resident) -> void:
	if office_holder(0, &"alchemist") == null:
		return
	var covered := {}
	var carriers := 0
	for person in living:
		if person.task in [&"merchant", &"trade_tip"] and person.home_city <= 0 and guilds.trip_for(self,person).is_empty():
			covered[person.market_city] = true
			carriers += 1
			if carriers >= town.city_areas.size() - 1:
				return
	var candidate: Resident
	var best := {}
	for person in living:
		if person == speaker or not free_for_trade(person, 0) or Finances.goal(person) != Finances.NONE:
			continue
		var offer := choose_trip(person, true, covered)
		if not offer.is_empty() and (best.is_empty() or offer.daily > best.daily):
			best = offer
			candidate = person
	if candidate != null:
		candidate.task = &"trade_tip"
		candidate.market_city = best.city
		candidate.activity = "Идёт в таверну узнать цены на тракте"
		route_to(candidate, town.buildings[Town.TAVERN].foot + Vector2.DOWN * 2.0, 0)

func hear_trade_tip(person: Resident) -> void:
	var door: Vector2 = town.buildings[Town.TAVERN].foot
	var plan := estimate_trip(person, person.market_city)
	if person.point.distance_to(door) > 5.0 or plan.is_empty() or not accepts_trade_risk(person, plan.margin) or office_holder(0, &"alchemist") == null \
			or (trade_rumor(0, person.market_city).is_empty() and plan.herbs.sales == 0):
		person.market_city = 0
		end_trade_errand(person)
		return
	# The destination can still change on the way to the counter. Pay only when loading.
	person.managed = true
	person.task = &"merchant"
	person.role = "Путевой торговец"
	person.home_city = -1
	person.home_room = -1
	person.route.clear()
	person.next_stop = 0
	person.pause = 0.0
	person.merchant_destination = person.market_city
	news_recorded.emit("%s узнал в таверне закупочные цены. Рассматривает рейс в %s." % [person.person_name, Town.DESTINATIONS[person.market_city]], person, 0)
	trade_at_shop(person)

func escort_candidate(merchant: Resident, city: int) -> Resident:
	var recruit: Resident
	for candidate in living:
		if candidate == merchant or not free_for_trade(candidate,city) or candidate.health() < Resident.MORTAL_MAX_HP * 0.8 or candidate.admission.pending() or candidate.mountain_id >= 0:
			continue
		if recruit == null or candidate.strength() > recruit.strength():
			recruit = candidate
	return recruit

func hire_escort(merchant: Resident, city := -1, purse := {}) -> bool:
	if not merchant.alive or merchant.task != &"merchant" or escorts.has(merchant) or purse.get("cash",merchant.silver) < ESCORT_FEE:
		return false
	if city < 0:
		city = maxi(merchant.home_city,0)
	if city < 0 or town.city_at(merchant.point) != city:
		return false
	var recruit := escort_candidate(merchant,city)
	if recruit == null:
		return false
	escorts[merchant] = recruit
	if purse.is_empty():
		merchant.silver -= ESCORT_FEE
	else:
		purse.cash -= ESCORT_FEE
	recruit.silver += ESCORT_FEE
	recruit.last_income_at = now
	recruit.task = &"escort"
	recruit.activity = "Охраняет торговца · " + merchant.person_name
	route_to(recruit, merchant.point, city)
	news_recorded.emit("%s нанял охрану за %d серебра. В рейс идёт %s." % [merchant.person_name, ESCORT_FEE, recruit.person_name], merchant, city)
	return true

func release_escort(merchant: Resident) -> void:
	var worker: Resident = escorts.get(merchant)
	escorts.erase(merchant)
	if worker == null or not worker.alive:
		return
	worker.last_income_at = now
	if town.city_at(worker.point) == worker.home_city:
		end_trade_errand(worker)
	else:
		worker.task = &"escort_return"
		worker.activity = "Возвращается после охраны рейса"
		route_between_cities(worker, town.portals[worker.home_city], worker.home_city)

func intercept_beast(client: Resident, source: Vector2, radius: float) -> Resident:
	var guard: Resident = campaigns.escort(self,client) if client.task == Campaigns.TASK else escorts.get(client)
	if guard == null or not guard.alive or guard.point.distance_to(client.point) > 4.0:
		return null
	if guard.point.distance_to(source) >= radius or not local_segment_clear(guard.point, source):
		return null
	return guard

func follow_carrier(worker: Resident, escort_client: Resident = null) -> void:
	if escort_client == null:
		escort_client = escorts.find_key(worker)
	if escort_client == null:
		end_trade_errand(worker)
		return
	var distance := worker.point.distance_to(escort_client.point)
	if wildlife != null and distance <= 4.0:
		# Protect this pair only. Never chase prey away from the cargo.
		var reach := npc_attack_reach(worker, HUNT_REACH)
		var threat: Wildlife.Beast = wildlife.hunt_target(worker.point, reach, func(b: Wildlife.Beast) -> bool:
			return b.target is Resident and (b.target == escort_client or b.target == worker) \
				and local_segment_clear(worker.point, b.point))
		if threat != null:
			if threat.target != worker and (not threat.berserk or worker.cultivation != null):
				threat.target = worker
				wildlife.cancel_attack_windup(threat)
			hunt_strike(worker, threat, floori(now / DAY))
		elif escort_client.path_index < escort_client.path.size() and town.city_at(escort_client.point) < 0:
			var goal := escort_client.path[escort_client.path_index]
			var via: Vector2 = wildlife.scout_detour(escort_client.point, goal)
			if via.is_finite() and walk_detour_ground_clear(escort_client.point, via, -1, -1) \
					and walk_detour_ground_clear(via, goal, -1, -1):
				escort_client.path.insert(escort_client.path_index, via)
	if distance < 1.6:
		worker.path.clear()
		worker.path_index = 0
	elif worker.path.is_empty() or worker.path[-1].distance_to(escort_client.point) >= 1.0:
		if distance > 6.0 and escort_client.task == Campaigns.TASK:
			route_to(worker,escort_client.point,town.city_at(escort_client.point))
		elif distance > 6.0 and town.city_at(worker.point) >= 0:
			route_to(worker, escort_client.point, town.city_at(escort_client.point))
		else:
			set_route(worker, PackedVector2Array([escort_client.point]))

func wants_insight(person: Resident) -> bool:
	var day := int(now / DAY)
	return person.cultivation != null and person.cultivation.insight_day != day and person.cultivation.can_take_insight(day) \
		and person.medicines[Market.INSIGHT] == 0 and not ties.goals.pursuing(person,ties.goals.WEALTH) \
		and market.can_buy(person.home_city, Market.INSIGHT_OFFER, person.silver - Finances.reserve(person, market))

func herb_buyer_city(person: Resident) -> int:
	return 0 if Sect.belongs(person) else Gathering.city_for(person)

func free_to_sell_herbs(person: Resident, city: int) -> bool:
	if person.pending_fruit():
		return false
	if person.cultivation == null or person.contract_city >= 0 or person.admission.pending() or person.on_trip \
			or person.mountain_id >= 0 or person.rival != null or person.cultivation.breaking_through():
		return false
	if Sect.belongs(person):
		return person.office == &"disciple" and person.task == &"sect" and person.merits.task < 0 \
			and person.last_trip_day != int(now / DAY)
	return free_for_trade(person, city)

# Only check affordability on departure. Each batch is priced again at the counter,
# after earlier batches may have changed both the shop's cash and its recipes.
func trade_surplus(person: Resident, city: int, commit: bool) -> int:
	var income := 0
	for kind in Market.TRADE_HERBS.size():
		var rare := kind >= person.herbs.size()
		var bag := person.spirit_herbs if rare else person.herbs
		var index := kind - person.herbs.size() if rare else kind
		if rare and index >= person.spirit_herbs.size():
			bag = person.life.goods
			index = 3 + index - person.spirit_herbs.size()
		if bag[index] <= 0:
			continue
		var spare := bag[index]
		if rare and index == 4:
			if Factions.of(person) in Pharmacy.SIDES:
				continue
			spare -= person.hidden_fruit
			if spare <= 0:
				continue
		if Independent.independent(person) and not rare:
			spare -= 2 if kind in [0, 1] else 1
			if spare <= 0:
				continue
		var quote := market.herb_quote(city, kind, spare if commit else 1)
		if quote.count == 0:
			continue
		if not commit:
			return quote.total
		var paid := market.receive_herbs(city, kind, quote.count, quote.total)
		if paid > 0:
			bag[index] -= quote.count
			income += paid
	return income

func seek_herb_sellers(speaker: Resident) -> void:
	for city in town.city_areas.size():
		var buyer := office_holder(city, &"alchemist")
		if buyer == null or market.funds[city] <= 0:
			continue
		var seller: Resident
		for person in living:
			if herb_buyer_city(person) != city:
				continue
			if person.task in [&"sell_herbs", &"forage_quote", &"forage_back"]:
				seller = null
				break
			if seller == null and person != speaker and free_to_sell_herbs(person, city) and trade_surplus(person, city, false) > 0:
				seller = person
		if seller != null:
			# The round trip from the sect takes hours, even if the shop runs out of silver.
			if Sect.belongs(seller):
				seller.last_trip_day = int(now / DAY)
			seller.task = &"sell_herbs"
			seller.activity = "Несёт травы на продажу"
			route_to(seller, buyer.point + SHOP_COUNTER_OFFSET, city)

func sell_herbs(person: Resident) -> void:
	var city := herb_buyer_city(person)
	var buyer := office_holder(city, &"alchemist")
	if buyer != null and person.contract_city < 0 and person.point.distance_to(buyer.point + SHOP_COUNTER_OFFSET) <= SHOP_COUNTER_REACH:
		var income := trade_surplus(person, city, true)
		if income > 0:
			person.silver += income
			person.last_income_at = now
			person.daily_needs |= Resident.SUPPLIES
			event_recorded.emit("%s продал травы алхимику за %d серебра." % [person.person_name, income])
	end_trade_errand(person)
	if Sect.belongs(person):
		person.task = &"herb_return"
		person.activity = "Возвращается в секту"
		route_to(person, Town.SECT_COURT + Vector2(3, 2), -1)

func seek_insight(speaker: Resident) -> void:
	for city in town.city_areas.size():
		if market.stock[city][Market.Item.MEDICINE_FIRST + Market.INSIGHT] == 0:
			continue
		var seller := office_holder(city, &"alchemist")
		if seller == null:
			continue
		var buyer: Resident
		for person in living:
			if person.home_city != city:
				continue
			if person.task == &"buy_insight":
				buyer = null
				break
			if person != speaker and wants_insight(person) and free_for_trade(person, city):
				if buyer == null or person.silver > buyer.silver:
					buyer = person
		if buyer != null:
			buyer.meditating = false
			buyer.task = &"buy_insight"
			buyer.activity = "Идёт за пилюлей понимания"
			route_to(buyer, seller.point + SHOP_COUNTER_OFFSET, city)

func buy_insight(person: Resident) -> void:
	end_trade_errand(person)
	var seller := office_holder(person.home_city, &"alchemist")
	if seller == null or person.point.distance_to(seller.point + SHOP_COUNTER_OFFSET) > SHOP_COUNTER_REACH or not wants_insight(person):
		return
	var sale := market.buy(person.home_city, Market.INSIGHT_OFFER, person.silver)
	if not sale.is_empty():
		person.silver -= sale.price
		person.medicines[Market.INSIGHT] += 1
		event_recorded.emit("%s купил пилюлю понимания за %d серебра." % [person.person_name, sale.price])
		use_insight(person, int(now / DAY))

func use_insight(person: Resident, day: int) -> void:
	var cultivation := person.cultivation
	if cultivation == null or cultivation.insight_day == day or person.medicines[Market.INSIGHT] <= 0:
		return
	var before := cultivation.rank
	if cultivation.take_insight(day) > 0.0:
		person.medicines[Market.INSIGHT] -= 1
		check_cultivation_progress(person, before)

func seek_remedies(speaker: Resident) -> void:
	for city in town.city_areas.size():
		var seller := office_holder(city, &"alchemist")
		if seller == null:
			continue
		var buyer: Resident
		for person in living:
			if person.home_city != city:
				continue
			if person.task == &"buy_remedy":
				buyer = null
				break
			if person == speaker or not free_for_trade(person, city):
				continue
			var maximum := Resident.MORTAL_MAX_HP if person.cultivation == null else person.cultivation.max_hp()
			var wounded := person.health() < maximum or person.injury().severity != Cultivation.Injury.Severity.NONE
			if person.medicines[0] > 0:
				if wounded:
					use_remedy(person)
				continue
			if not market.can_buy(city, &"medicine_0", person.silver):
				continue
			if wounded:
				buyer = person
				break
			if city > 0 and person.cultivation != null and person.silver - Finances.reserve(person, market) >= 2 * market.import_price(0, city):
				buyer = person
		if buyer != null:
			buyer.task = &"buy_remedy"
			buyer.activity = "Идёт за лечебной пилюлей"
			route_to(buyer, seller.point + SHOP_COUNTER_OFFSET, city)

func buy_remedy(person: Resident) -> void:
	var city := person.home_city
	var seller := office_holder(city, &"alchemist")
	end_trade_errand(person)
	if seller == null or person.point.distance_to(seller.point + SHOP_COUNTER_OFFSET) > SHOP_COUNTER_REACH or person.medicines[0] > 0:
		return
	var maximum := Resident.MORTAL_MAX_HP if person.cultivation == null else person.cultivation.max_hp()
	var wounded := person.health() < maximum or person.injury().severity != Cultivation.Injury.Severity.NONE
	var available := person.silver if wounded else person.silver - Finances.reserve(person, market)
	var sale := market.buy(city, &"medicine_0", available)
	if sale.is_empty():
		return
	person.silver -= sale.price
	person.medicines[0] += 1
	event_recorded.emit("%s купил лечебную пилюлю за %d серебра." % [person.person_name, sale.price])
	use_remedy(person)

func use_remedy(person: Resident) -> void:
	var maximum := Resident.MORTAL_MAX_HP if person.cultivation == null else person.cultivation.max_hp()
	if person.medicines[0] <= 0 or (person.health() >= maximum and person.injury().severity == Cultivation.Injury.Severity.NONE):
		return
	person.medicines[0] -= 1
	person.injury().heal()
	var healed := minf(maximum, person.health() + Market.MEDICINE_AMOUNTS[0])
	if person.cultivation == null:
		person.mortal_health = healed
	else:
		person.cultivation.hp = healed
	person.activity = "Принял лечебную пилюлю"

func trade_at_shop(merchant: Resident) -> void:
	if not merchant.alive or merchant.pause > 0.0:
		return
	var city := town.city_at(merchant.point)
	if city < 0:
		var destination := merchant.merchant_destination
		if destination >= 0:
			route_to(merchant, town.portals[destination], destination)
		return
	if city == 0 and escorts.has(merchant) and merchant.merchant_destination == 0:
		release_escort(merchant)
	var vendor := trading_post_keeper(city) if merchant.industry_trip else office_holder(city, &"alchemist")
	if vendor == null:
		merchant.activity = "Ждёт открытия лавки"
		return
	var counter := vendor.point + SHOP_COUNTER_OFFSET
	if merchant.point.distance_to(counter) > SHOP_COUNTER_REACH:
		merchant.activity = "Идёт на торговый двор" if merchant.industry_trip else ("Идёт за товаром к алхимику" if city == 0 else "Идёт сдавать груз алхимику")
		route_to(merchant, counter, city)
		return
	if not guilds.trip_for(self,merchant).is_empty():
		guilds.Convoys.counter(self,merchant,city,guilds.accounts[guilds.trip_for(self,merchant).get("sponsor",merchant.home_city)])
		return
	if merchant.industry_trip:
		specialties.counter(self,merchant,city)
		return
	if merchant.home_city > 0:
		Caravans.local_counter(self,merchant,city)
		return
	if city == 0:
		merchant.freight_stop = false
		merchant.freight_cart = false
		Freight.unload(self, merchant, city)
		guilds.Partners.merchant(self,merchant,city)
		merchant.injury().heal() # At the White Crane alchemist, without consuming freight.
		var plan := choose_trip(merchant)
		if not plan.is_empty() and plan.fee > 0 and not hire_escort(merchant):
			# If no guard is available, a safer alternative may still pay.
			plan = choose_trip(merchant, false, {plan.city: true})
			if plan.is_empty() or plan.fee > 0:
				merchant.activity = "Ждёт охрану для рейса"
				return
		if plan.is_empty():
			merchant.activity = "Ждёт свежих вестей о выгодных ценах"
			if market.stock[0][Market.Item.MEDICINE_FIRST] <= Market.LOCAL_RESERVE:
				merchant.activity = "Ждёт, когда алхимик сварит пилюли"
			return
		merchant.market_city = plan.city
		if plan.cart:
			Caravans.rent_cart(self,merchant,city)
		var price := market.price_at(0, Market.Item.MEDICINE_FIRST)
		var count := market.buy_freight(merchant.silver - 2 * MERCHANT_ENTRY_DUTY, plan.buy)
		if count > 0:
			merchant.silver -= price * count
			merchant.medicines[0] += count
			var basis := "обычная цена" if plan.opening else "по слухам %d за первую" % plan.bid
			var safety := " · риск нападения" if plan.risk > 0 else ""
			news_recorded.emit("%s · закупка лечебных пилюль в Белом Журавле · %d шт. за %d серебра. В %s · %s · %d м · ожидает +%d за сутки%s." % [
				merchant.person_name, count, count * price, Town.DESTINATIONS[plan.city], basis,
				roundi(plan.distance), roundi(plan.daily), safety], merchant, city)
		if plan.herbs.cost > 0:
			var report := news.delivered_quote(now - WorldNews.RUMOR_DAYS * DAY, plan.city)
			var committed := 0
			for i in mini(merchant.medicines[0], report.bids.size()):
				committed += report.bids[i]
			var load_order := Freight.plan(market, merchant, city, report, merchant.silver - 2 * MERCHANT_ENTRY_DUTY, committed)
			Freight.load_goods(self, merchant, city, load_order)
	else:
		guilds.finance_pills(self,city,merchant.medicines[0])
		var cash := market.funds[city]
		var count := market.receive_freight(merchant.medicines[0], city)
		if count > 0:
			var payment := cash - market.funds[city]
			merchant.medicines[0] -= count
			merchant.silver += payment
			freight_delivered.emit(city, count)
			news_recorded.emit("%s доставил в %s лечебные пилюли · %d шт. за %d серебра." % [merchant.person_name, Town.DESTINATIONS[city], count, payment], merchant, city)
		Freight.unload(self, merchant, city)
		if merchant.medicines[0] > 0:
			merchant.activity = "Ждёт места в лавке" if market.stock[city][Market.Item.MEDICINE_FIRST] >= Market.IMPORT_LIMIT else "Ждёт оплаты за груз"
			return
		guilds.Partners.merchant(self,merchant,city)
		var next := Caravans.load_return(self,merchant,city)
		start_merchant_trip(merchant,city,next)
		return
	start_merchant_trip(merchant, city)

func start_merchant_trip(merchant: Resident, origin: int, destination := -1) -> void:
	if destination < 0:
		destination = maxi(1, merchant.market_city) if origin == 0 else 0
	merchant.merchant_destination = destination
	merchant.merchant_duty_charged = false
	merchant.merchant_robbed = false
	merchant.activity = merchant_travel_text(merchant)
	var path := local_path(origin, merchant.point, town.portals[origin])
	path.append_array(merchant_route(merchant, origin, merchant.merchant_destination))
	set_route(merchant, path)
	caravan_departed.emit(merchant,origin,destination)

func merchant_travel_text(merchant: Resident) -> String:
	for kind in merchant.wares.size():
		if merchant.wares[kind] > 0:
			var convoy := "Караван · повозок %d · " % merchant.freight_carts if merchant.freight_cart else ""
			return convoy+"Везёт в %s · %s ×%d" % [Town.DESTINATIONS[merchant.merchant_destination],Specialties.NAMES[kind],merchant.wares[kind]]
	if merchant.freight_cart:
		return "Грузовой караван в %s · травы %d/%d · пилюли %d/%d" % [Town.DESTINATIONS[merchant.merchant_destination],
			Freight.cargo(merchant),Freight.CART,merchant.medicines[0],Market.IMPORT_LIMIT]
	if Freight.cargo(merchant) > 0:
		return "Везёт товар в %s · %s" % [Town.DESTINATIONS[merchant.merchant_destination], Freight.manifest(merchant)]
	if merchant.merchant_destination == 0:
		return "Возвращается в Белый Журавль за товаром"
	return "Везёт лечебные пилюли в %s · %d шт." % [Town.DESTINATIONS[merchant.merchant_destination], merchant.medicines[0]] if merchant.medicines[0] > 0 else "Идёт в %s без груза" % Town.DESTINATIONS[merchant.merchant_destination]

func collect_merchant_duty(merchant: Resident) -> void:
	var city := merchant.merchant_destination
	if merchant.merchant_duty_charged or city < 0 or town.city_at(merchant.point) != city:
		return
	merchant.merchant_duty_charged = true
	caravan_arrived.emit(merchant,city)
	var trip := guilds.trip_for(self,merchant)
	var duty := mini(trip.get("cash",merchant.silver),MERCHANT_ENTRY_DUTY)
	if trip.is_empty():
		merchant.silver -= duty
	else:
		trip.cash -= duty
	treasuries[city] += duty
	merchant_duty_total[city] += duty
	if duty > 0:
		event_recorded.emit("Въездная пошлина · %s внёс %d серебра в казну. %s." % [merchant.person_name, duty, Town.CITY_NAMES[city]])

# Cumulative microseconds, enabled only by the headless simulation runner.
var profile_ticks := false
var timings := {}

func sample_cost(label: String,start: int) -> int:
	var finish := Time.get_ticks_usec()
	timings[label]=timings.get(label,0)+finish-start
	return finish

func advance(delta: float, elapsed: float, speaker: Resident, sim = null) -> void:
	now = elapsed
	transport.advance(self,sim,elapsed)
	mines.refresh(int(elapsed/DAY))
	market.advance_supply(delta / DAY)
	var day := int(now / DAY)
	if day > last_day:
		# Close pending meditation before aging. Apply rewards in roster order.
		var closing:=Schedule.Practice.new()
		for person in living:
			var seconds:=person.pending_practice
			if seconds<=0:continue
			person.pending_practice=0.0
			if person.cultivation==null or person.cultivation.breaking_through():continue
			var bonus:=0.5 if person.task==&"winter_visit" else Schedule.terrain(person,town)+abodes.bonus_for(self,person)
			closing.add(person,seconds,bonus)
		run_practice(closing,last_day)
	while last_day < day:
		advance_day(last_day+1,sim)
	if sim!=null:
		guilds.pay_hero(sim)
	var hour := fposmod(now, DAY) * 24.0 / DAY
	sync_bodies()
	if speaker != null:
		speaker.plan_at = 0.0
	schedule.release(now)
	expeditions.tick(self,day,speaker)
	var spirits := expeditions.lives
	expeditions.patrols.rally(self,speaker)
	spirits.ranges.war.update(self,spirits.ranges,spirits.free,speaker,sim)
	var clock := Time.get_ticks_usec() if profile_ticks else 0
	var practice := Schedule.Practice.new()
	var thinking := now >= next_decisions
	var spread := delta < Schedule.MIDDLE_INTERVAL and living.size() >= Schedule.MIN_SPREAD
	var fatal_attempts: Array[Resident] = []
	for person in living:
		if person.pending_practice > 0.0 and (not person.meditating or person == speaker or not person.path.is_empty() \
				or not person.managed or person.mountain_id >= 0 or person.office == &"portal" or person.admission.pending()):
			settle_practice(person)
		person.injury().advance(delta / DAY)
		if transport.tickets.has(person):
			continue
		if person.oath.serving():
			if person.guard_defending or person.den_order >= 0 or person.task in BorderResponse.TASKS:
				person.oath.hours = minf(Contract.SHIFT, person.oath.hours + delta * 24.0 / DAY)
			else:
				person.oath.on_watch(person.point, town.gates, delta * 24.0 / DAY)
		if person.cultivation != null and person.cultivation.breaking_through():
			person.moving = false
			person.reset_walk_recovery()
			if finish_resident_breakthrough(person):
				fatal_attempts.append(person)
			continue
		if person == speaker and not person.guard_defending:
			person.pending_walk = 0.0
			person.admission.progress = 0.0
			person.moving = false
			person.meditating = false
			person.reset_walk_recovery()
			continue
		# Quiet workers and meditators have no path to follow. Their position
		# remains indexed for collision, hostile AI and animal target searches.
		if person.managed and person.path.is_empty() and person.mountain_id < 0 and person.office != &"portal" \
				and not person.admission.pending() and person.task not in [&"merchant", &"arrival"] \
				and not person.walk_goal.is_finite() and not person.leaving_south_gate:
			person.moving = false
			if person.task != &"escort":
				person.travel_mode = Transport.Mode.FOOT
			person.pending_walk = 0.0
			if person.room_point != person.point:
				person.room = town.building_at(person.point, 0.0)
				person.room_point = person.point
			if person.meditating and person.cultivation != null:
				var interval := Schedule.interval(person.point.distance_squared_to(hero_body))
				if now - maxf(person.strike_at, person.hurt_at) < 3.0 or person.guard_defending or person.rival != null:
					interval = 0.0
				elif interval > 0.0 and person.plan_at > now:
					# Recompute the prediction only on entry or after a reload.
					if person.pending_practice == 0.0 or person.practice_span < 0.0:
						var bonus := Schedule.terrain(person, town)
						if person.task == &"camp":
							bonus += abodes.bonus_for(self,person)
						person.practice_span = Schedule.practice_span(person, bonus)
					interval = person.practice_span
				person.pending_practice += delta
				if (thinking and not spread and person.plan_at <= now) or person.pending_practice >= interval:
					var extra := abodes.bonus_for(self,person) if person.task==&"camp" else 0.0
					practice.add(person, person.pending_practice, Schedule.terrain(person, town)+extra)
					person.pending_practice = 0.0
			continue
		var previous_rank := person.cultivation.rank if person.cultivation != null else 0
		var on_mountain_trip := person.mountain_id >= 0
		var on_errand := person.task in Mines.TASKS or person.task in [&"hunt", &"hunt_trade", &"hunt_home"] or person.task in TRADE_ERRANDS or person.task in Petitions.TASKS
		if person.office == &"portal":
			portals.update_shift(person, day)
			if person.meditating:
				person.practice(delta / DAY, town.terrain_bonus(person.point))
		elif on_mountain_trip:
			advance_mountain(person, delta, day)
		elif person.managed or on_errand:
			var travel := delta + person.pending_walk
			person.pending_walk = 0.0
			# Limit a quiet off-screen walk to the wildlife tick. Keep guards,
			# fights, conversations, gates and freight on the original clock.
			if travel < Schedule.MIDDLE_INTERVAL and (not thinking or spread) and not person.path.is_empty() \
					and person.task in QUIET_TRIPS \
					and not person.paid_guard and not person.guard_defending and person.rival == null \
					and now - maxf(person.strike_at, person.hurt_at) >= 3.0 and not person.admission.pending() \
					and person.point.distance_squared_to(hero_body) > Schedule.NEAR * Schedule.NEAR and not nearby_gate(person.point).is_finite():
				person.pending_walk = travel
				continue
			var travelling := not person.path.is_empty()
			move_person(person, travel)
			if travelling and person.path.is_empty():
				person.plan_at = 0.0
			if person.admission.pending():
				advance_applicant(person, delta)
			elif person.meditating and person.cultivation != null:
				person.practice(delta / DAY, town.terrain_bonus(person.point))
				if person.merits != null and person.office == &"disciple":
					advance_disciple_merits(person, delta, day)
		else:
			var previous_point := person.point
			person.advance(delta, hour, delta / DAY, day, town.terrain_bonus(person.point), route_step.bind(delta))
			update_body_cell(person, previous_point)
		if person.meditating and person.cultivation != null:
			check_cultivation_progress(person, previous_rank)
		# The final step into an office can also finish the trip and clear mountain_id.
		if on_mountain_trip or person.managed or on_errand or (person.home_room >= 0 and not person.route.is_empty()):
			if person.room_point != person.point:
				person.room = town.building_at(person.point, 0.0)
				person.room_point = person.point
	# Death removes a resident from living. Wait until all their neighbours have updated.
	for person in fatal_attempts:
		die_from_breakthrough(person)
	if profile_ticks:
		clock=sample_cost("movement_and_status",clock)
	run_practice(practice, day)
	sect.teach(delta / DAY, hour, speaker, hero_body, town)
	# Large steps keep one complete decision cycle per call. Flush any
	# outstanding slots first when switching from live play to a time skip.
	if schedule.pending():
		var until := next_decisions - now
		var goal := Schedule.SLOTS + 1 - ceili(until * (Schedule.SLOTS + 1) / Schedule.PERIOD)
		if goal > schedule.slot:
			begin_decisions()
			while schedule.pending() and schedule.slot < goal:
				schedule.slot += 1
				if schedule.market and schedule.slot % 2 == 1:
					market_stage((schedule.slot + 1) >> 1, day, hour, speaker)
				decide_group(schedule.groups[schedule.slot - 1], day, hour, speaker, {})
			end_decisions()
	if not thinking:
		return
	next_decisions = now + Schedule.PERIOD
	begin_decisions()
	decay_remains()
	act_for_bands()
	advance_orders(speaker)
	update_raid_alarms()
	campaigns.advance(self, day, hour, speaker)
	collect_nearby_loot(speaker)
	var market_due := now >= next_market_check
	if market_due:
		next_market_check = now + 6.0
	if profile_ticks:
		clock=sample_cost("practice_orders_and_campaigns",clock)
	if market_due and not spread:
		for stage in range(1, 6):
			market_stage(stage, day, hour, speaker)
	if profile_ticks:
		clock=sample_cost("market",clock)
	sect.plan_formation(hour, hero_body)
	var due := schedule.due(now)
	var immediate: Array[Resident] = []
	if spread:
		schedule.start(market_due)
	var index := 0
	for p in living:
		Schedule.approach(p, hero_body)
		# Fighters still scan for threats on the original clock. Unarmed
		# civilians without rivals only need the queue and external events.
		if p != speaker and p.shift_ends_at > now and p.path.is_empty() and (p.task == &"craft" or p.task in SHIFT_TASKS) \
				and not p.paid_guard and not p.guard_defending and p.rival == null and p.faction.is_empty() \
				and families.schemes.fighters.is_empty() and not ties.foes.has(p.social_id) and p.life.goods[4] <= p.hidden_fruit:
			continue
		if p.plan_at > 0.0 and p != speaker and Schedule.quiet(p, now) \
				and not ties.foes.has(p.social_id) and families.schemes.fighters.is_empty() \
				and Roster.sect_id(p.faction) < 0:
			continue
		if spread and p.task in [&"idle", &"sect", &"crimson", &"settlement_wait"] and not p.paid_guard \
				and not p.guard_defending and p.rival == null and p != speaker and p.den_order < 0 \
				and now - maxf(p.strike_at, p.hurt_at) > 3.0 and p.point.distance_squared_to(hero_body) > 18.0 * 18.0:
			schedule.groups[index % Schedule.SLOTS].append(p)
			index += 1
		else:
			immediate.append(p)
	decide_group(immediate, day, hour, speaker, due)
	if profile_ticks:
		sample_cost("decisions",clock)
	end_decisions()
	# A conversation or fight can postpone the handover until the next decision.
	for waiting: Resident in due:
		if waiting.alive:
			schedule.book(waiting)

func market_stage(stage: int, day: int, hour: float, speaker: Resident) -> void:
	if stage == 1:
		mines.recruit(self,day,hour,speaker)
		dispatch_envoys(day, speaker)
		if day > 0 and hour >= 7.0 and hour < 15.0:
			seek_star_manuals(day, hour, speaker)
		seek_cultivation_purchases(speaker)
	if stage == 2:
		band_trade.recruit(self, speaker)
		if hour >= 12.0 and town.city_areas.size() > 1:
			seek_visitor(day, speaker)
		if hour >= 6.0 and hour < 18.0:
			for artisan in living:
				if artisan == speaker or artisan.task not in [&"idle", &"settlement_wait", &"", &"sect"] or not artisan.path.is_empty():
					continue
				if artisan.pending_fruit():
					pharmacy.offer(self,artisan)
					continue
				if Independent.independent(artisan) and town.building_at(artisan.point, 0.0) < 0:
					Independent.start(self, artisan, herb_buyer_city(artisan), hour)
	if stage == 3:
		if now >= next_trade_search:
			next_trade_search = now + DAY/4.0
			Caravans.recruit(self,speaker)
		seek_herb_sellers(speaker)
		Gathering.recruit(self, speaker)
		seek_trade(speaker)
	if stage == 4:
		for patient in living:
			if patient != speaker and patient.task != &"merchant" and patient.medicines[0] > 0 and patient.injury().severity != Cultivation.Injury.Severity.NONE:
				use_remedy(patient)
			if patient != speaker and patient.medicines[Market.INSIGHT] > 0 and patient.task in [&"idle", &""]:
				use_insight(patient, day)
		seek_remedies(speaker)
		seek_insight(speaker)
	if stage == 5:
		if day >= 1 and hour >= 6.0 and hour < 12.0:
			issue_craft_orders(day, speaker)
		if day >= 1 and hour >= 14 and hour < 18:
			seek_mountain(day, speaker)

func decide_group(group: Array[Resident], day: int, hour: float, speaker: Resident, due: Dictionary) -> void:
	for person in group:
		if not person.alive:
			continue
		if person.mountain_id >= 0:
			continue
		if person.cultivation != null and person.cultivation.breaking_through():
			continue
		if person.pending_practice > 0.0 and (person.plan_at <= now or not Schedule.quiet(person, now)):
			settle_practice(person)
			if person.cultivation != null and person.cultivation.breaking_through():
				continue
		if border_response!=null and person.task in border_response.TASKS:
			continue
		if person!=speaker and not families.schemes.fighters.is_empty() and families.schemes.engage(self,person):
			person.plan_at = 0.0
			continue
		if person!=speaker and ties.engage(self,person):
			person.plan_at = 0.0
			continue
		if factions.engage(self, person):
			person.plan_at = 0.0
			continue
		if person.task == Campaigns.TASK or person.task in [&"winter_road",&"winter_visit",&"winter_home"]:
			continue
		if person.task in Mines.TASKS:
			if person != speaker:
				mines.work(self,person,day)
			continue
		if person != speaker and not schedule.plan_due(person, now, hero_body):
			continue
		if person != speaker and person.life.goods[4] > person.hidden_fruit and pharmacy.offer(self,person):
			continue
		if person.faction != Town.SECT_NAME and Roster.sect_id(person.faction) >= 0:
			if person != speaker:
				factions.routine(self, person, day, hour)
			continue
		if (person.paid_guard or person.guard_defending) and defend_gate(person):
			continue
		if person == speaker:
			continue
		if person.shift_ends_at > 0.0 and (person.task == &"craft" or person.task in SHIFT_TASKS) and person.path.is_empty():
			if not due.has(person):
				continue
			due.erase(person)
		if person.managed or person.task in [&"hunt", &"hunt_trade", &"hunt_home"] or person.task in TRADE_ERRANDS or person.task in Petitions.TASKS:
			decide(person, day, hour)
		elif person.home_room >= 0 and person.cultivation != null and person.cultivation.rank >= 2 and person.office.is_empty() \
			and not person.meditating and hour >= 6.0 and hour < 18.0:
			var home: Vector2 = person.point
			if start_hunt(person):
				person.hunt_home = home
				if person.room >= 0:
					var door: Vector2 = town.buildings[person.room].foot
					set_route(person, PackedVector2Array([door - Vector2.DOWN, door + Vector2.DOWN]))

func end_decisions() -> void:
	_deciding = false
	_allied_cells.clear()
	wildlife.end_hunt_queries()
	_hunters.clear()
	_workers.clear()
	_seats.clear()
	_seat_bodies.clear()
	_seat_claims.clear()
	_watch_positions.clear()

func begin_decisions() -> void:
	_deciding = true
	wildlife.begin_hunt_queries()
	_watch_counts.clear()
	for p in living:
		if p.task == &"hunt":
			_hunters.append(p)
		if p.task in SHIFT_TASKS:
			_workers.append(p)
		if p.activity == "Идёт к статуе журавля":
			_seats.append(p)

func run_practice(practice:Schedule.Practice,day:int) -> void:
	if practice.run(threaded_npcs):
		npc_batches += 1
	for i in practice.pupils.size():
		var pupil := practice.pupils[i]
		if pupil.merits != null and pupil.office == &"disciple":
			advance_disciple_merits(pupil, practice.durations[i] * DAY, day)
		check_cultivation_progress(pupil, practice.ranks[i])

func settle_practice(person: Resident) -> void:
	var seconds := person.pending_practice
	person.pending_practice = 0.0
	if seconds <= 0.0 or person.cultivation == null or person.cultivation.breaking_through():
		return
	var previous_rank := person.cultivation.rank
	var bonus := 0.5 if person.task==&"winter_visit" else Schedule.terrain(person, town)+abodes.bonus_for(self,person)
	person.practice(seconds / DAY, bonus)
	if person.merits != null and person.office == &"disciple":
		advance_disciple_merits(person, seconds, last_day)
	check_cultivation_progress(person, previous_rank)

func check_cultivation_progress(person: Resident, previous_rank: int) -> void:
	var cultivation := person.cultivation
	if cultivation.ready_for_pill():
		if person.life.needs_pill(cultivation):
			take_longevity(person)
		var pill := cultivation.realm()
		if cultivation.pills[pill] == 0 and person.breakthrough_pills[pill] > 0:
			person.breakthrough_pills[pill] -= 1
			cultivation.pills[pill] += 1
		var use_pill := cultivation.pills[pill] > 0
		var at_lotus := Mountains.lotus_at(person.point) >= 0
		if not use_pill and not willing_to_risk(person, at_lotus):
			return
		if cultivation.begin_breakthrough(now, use_pill, at_lotus):
			person.meditating = false
			person.moving = false
			person.activity = "Собирает ци для прорыва" if use_pill else "Рискует прорваться без пилюли"
			if not use_pill and person.life.desperation(last_day, cultivation) > 0.0:
				person.activity = "Боится умереть от старости и рискует без пилюли"
				event_recorded.emit("%s решился на прорыв без пилюли. %s · на кону %s." % [
					person.person_name, person.life.remaining(last_day, cultivation), Resident.Life.cost_text(cultivation)])
	if cultivation.rank > previous_rank:
		person.plan_at = 0.0
		news_recorded.emit("%s — новая ступень · %s." % [person.person_name, cultivation.title()], person, town.city_at(person.point))

func willing_to_risk(person: Resident, at_lotus: bool) -> bool:
	if not person.meditating or person.task in TRADE_ERRANDS or person.guard_defending or person.admission.pending() or person.rival != null:
		return false
	var c := person.cultivation
	var advancement := Finances.cultivation_goal(person) if c.realm()<2 else -1
	var price := market.price_at(Finances.CITY, advancement) if advancement>=0 else 0
	var can_buy := advancement>=0 and market.can_buy(Finances.CITY, Market.CATALOG[advancement].id, person.silver)
	return Resident.Training.risk(c,person.life,last_day,person.person_name,person.personality.contains("упорн"),
		at_lotus,person.silver*2>=price,can_buy)

# True when the lost years used up the resident's remaining lifespan.
func finish_resident_breakthrough(person: Resident) -> bool:
	var cultivation := person.cultivation
	var natural := cultivation.natural_attempt
	var result := cultivation.finish_breakthrough(now, rng)
	if result in [Cultivation.Transition.SUCCEEDED, Cultivation.Transition.FAILED]:
		person.plan_at = 0.0
	if result == Cultivation.Transition.SUCCEEDED:
		cultivation.gear.auto_equip(cultivation)
		combat_visual.emit(Vector2.INF, person.point, &"breakthrough_success", float(cultivation.realm()))
		var method := " без пилюли" if natural else ""
		news_recorded.emit("%s — прорыв%s · %s." % [person.person_name, method, cultivation.title()], person, town.city_at(person.point))
	elif result == Cultivation.Transition.FAILED:
		combat_visual.emit(Vector2.INF, person.point, &"breakthrough_failed", float(cultivation.realm()))
		var method := "без пилюли" if natural else "с пилюлей"
		event_recorded.emit("%s не смог прорваться %s. %s" % [person.person_name, method, Resident.Life.failure_description(cultivation, natural)])
		return natural and person.life.last_day(cultivation) <= last_day
	return false

func die_from_breakthrough(person: Resident) -> void:
	person.cultivation.hp = 0.0
	finish_death(person, false, "исчерпан срок жизни при прорыве", null, null, false)

func advance_disciple_merits(person: Resident, delta: float, day: int) -> void:
	var merits := person.merits
	if merits.task == -1 and not merits.accept(Resident.Merits.Task.COURT, day):
		return
	if merits.advance(delta, person.point, person.meditating):
		var was_inner := merits.inner()
		merits.submit(person.herbs, day)
		if not was_inner and merits.inner():
			person.role = merits.title()
			news_recorded.emit("%s — внутренний ученик секты Трёх Ветвей." % person.person_name, person, -1)

func available_for_sect(person: Resident) -> bool:
	if band_trade.pending(person):
		return false
	if not person.alive or person.paid_guard or person.guard_defending or person.den_order >= 0 or person.contract_city >= 0:
		return false
	if not person.office.is_empty() or person.admission.pending() or (person.cultivation != null and person.cultivation.breaking_through()):
		return false
	if person.task == &"outlaw":
		return person.path.is_empty() and now - maxf(person.hurt_at, person.strike_at) >= 2.0
	return person.faction.is_empty() and person.task in [&"", &"idle", &"camp", &"settlement_wait"]

func apply_to_preferred_school(person: Resident) -> bool:
	var available := []
	for side in Roster.sect_ids:
		if not economy.books[side].closed and not person.deserted_sects.has(side):
			available.append(side)
	if available.is_empty():
		return false
	var side: int = available[posmod(hash(person.person_name + "обитель"), available.size())]
	var options := person.admission.manuals(side)
	return apply_to_sect(person,options[posmod(hash(person.person_name + "ветвь"), options.size())],side)

func apply_to_sect(person: Resident, branch: int, side := -1) -> bool:
	if side < 0:
		side = person.admission.default_side(branch)
	if not Roster.sect(side) or economy.books[side].closed or person.deserted_sects.has(side):
		return false
	if not living.has(person) or not available_for_sect(person) or not person.admission.apply(branch,side):
		return false
	if person.task == &"outlaw":
		for band in bands:
			band.members.erase(person)
		person.faction = &""
		person.role = "Странник"
	news_recorded.emit("%s идёт на испытание · %s." % [person.person_name, person.admission.sect_name()], person, town.city_at(person.point))
	person.managed = true
	person.task = &"sect_trial"
	person.home_city = -1
	person.home_room = -1
	person.route.clear()
	person.next_stop = 0
	person.activity = "Идёт на испытание в секту"
	route_to_sect(person)
	return true

func expedition_party(group: Dictionary, speaker: Resident, hero_led := false) -> Array[Resident]:
	var party: Array[Resident] = []
	var strength: float = hero_status.call().combat_strength if hero_led else 0.0
	var threat := raid_force(group.members)
	var candidates := orders.volunteers(sect, speaker)
	candidates.sort_custom(func(a: Resident, b: Resident) -> bool:
		return combat_strength(a.strength(), a.cultivation, a.health()) > combat_strength(b.strength(), b.cultivation, b.health()))
	for pupil in candidates:
		party.append(pupil)
		strength += combat_strength(pupil.strength(), pupil.cultivation, pupil.health())
		if threat < strength * BANDIT_ADVANTAGE:
			return party
		if party.size() + int(hero_led) >= Orders.MAX_PARTY:
			break
	return []

func start_expedition(group: Dictionary, party: Array[Resident], hero_led: bool) -> void:
	var names := PackedStringArray()
	for pupil in party:
		pupil.merits.accept_order(group.name, hero_led or party.size() > 1)
		names.append(pupil.person_name)
		pupil.meditating = false
		set_route(pupil, PackedVector2Array() if hero_led else PackedVector2Array([group.camp]))
	var caption := "С тобой идут" if hero_led else "В поход отправляются"
	if party.size() == 1:
		caption = "С тобой идёт" if hero_led else "В поход отправляется"
	news_recorded.emit("%s %s · шайка «%s»." % [caption, ", ".join(names), group.name], party[0], -1)

func recall_party(target: String) -> void:
	for pupil in orders.participants(sect, target):
		pupil.merits.cancel()
		pupil.task = &"sect_return"
		route_to(pupil, Town.SECT_COURT + Vector2(4, 1), -1)

func credit_expedition(victor: Resident.Merits, enemy: Resident) -> void:
	if victor.band.is_empty() or victor.band != enemy.faction:
		return
	victor.credit_defeat(enemy.faction)
	if not victor.joint:
		return
	# Support counts only at the battle, never back at the sect.
	if orders.hero.band == victor.band:
		var player: Dictionary = hero_status.call()
		if player.alive and player.point.distance_to(enemy.point) <= BANDIT_SUPPORT_RADIUS:
			orders.hero.credit_defeat(enemy.faction)
	for p in orders.participants(sect, victor.band):
		if p.point.distance_to(enemy.point) <= BANDIT_SUPPORT_RADIUS:
			p.merits.credit_defeat(enemy.faction)

func on_rescue(target: Variant,attacker: Variant,point: Vector2) -> void:
	ties.beast_rescue(self,target,attacker,point)

func on_beast_slain(id: int, attacker: Variant) -> void:
	Campaigns.Jobs.victory(self,id,attacker)

func advance_orders(speaker: Resident) -> void:
	if petitions.inbox.is_empty() and orders.postings.is_empty():
		return
	var head := sect.find_member(&"sect_head")
	for message in orders.review(petitions.inbox, bands, head, now):
		news_recorded.emit(message, head, -1)
	for target in orders.postings.keys():
		var group := Orders.find_band(bands, target)
		if not Orders.active(group):
			var helped := false
			if orders.hero.band == target:
				helped = orders.hero.resolve_order()
				if helped:
					order_notice.emit("Шайка «%s» разгромлена. Доложи в секте." % target)
				else:
					order_notice.emit("Шайка «%s» распалась без твоего участия. Поручение снято." % target)
			for p in orders.participants(sect, target):
				if p.merits.resolve_order():
					helped = true
				p.task = &"sect_return"
				route_to(p, Town.SECT_COURT + Vector2(4, 1), -1)
			if helped:
				Campaigns.Jobs.band_won(self,orders.postings[target].cities)
			for message in orders.close(target, petitions.inbox, helped):
				event_recorded.emit(message)
			continue
		if now - orders.postings[target].issued < DAY * 0.5 or orders.assignees(sect).has(target):
			continue
		var party := expedition_party(group, speaker)
		if not party.is_empty() and economy.finance(Factions.BRANCHES,"band",party.size()):
			start_expedition(group, party, false)

func regroup(pupil: Resident, enemy: Resident) -> bool:
	var target := pupil.merits.band
	if orders.hero.band == target:
		if hero_body.is_finite() and hero_body.distance_to(enemy.point) <= BANDIT_SUPPORT_RADIUS:
			return false
		if hero_body.is_finite() and pupil.point.distance_to(hero_body) > 5.0:
			pupil.activity = "Следует за тобой · «%s»" % target
			pursue(pupil, hero_body)
			return true
		pupil.activity = "Ждёт тебя · «%s»" % target
	else:
		var distance := pupil.point.distance_to(enemy.point)
		if distance <= npc_attack_reach(pupil, BANDIT_REACH):
			return false
		var ahead := false
		for other in orders.participants(sect, target):
			if other.point.distance_to(enemy.point) > distance + 3.0:
				ahead = true
				break
		if not ahead:
			return false
		pupil.activity = "Ждёт остальных учеников"
	pupil.path.clear()
	pupil.path_index = 0
	return true

func act_for_order(pupil: Resident, day: int) -> void:
	var book := pupil.merits
	if pupil.task == &"sect_return":
		pupil.activity = "Возвращается с поручения в секту"
		if pupil.point.distance_to(Town.SECT_COURT) > 8.0:
			if pupil.path.is_empty():
				route_to(pupil, Town.SECT_COURT + Vector2(4, 1), -1)
			return
		if book.ready(pupil.herbs):
			var target := book.band
			var reward := book.submit(pupil.herbs, day)
			pupil.role = book.title()
			news_recorded.emit("%s доложил о разгроме шайки «%s» · +%d заслуг." % [pupil.person_name, target, reward], pupil, -1)
		pupil.task = &"sect"
		return
	var group := Orders.find_band(bands, book.band)
	var enemy: Resident
	for member: Resident in group.members:
		if member.alive and (enemy == null or pupil.point.distance_squared_to(member.point) < pupil.point.distance_squared_to(enemy.point)):
			enemy = member
	if enemy == null:
		return
	if book.joint and regroup(pupil, enemy):
		return
	pupil.activity = "Поручение секты · шайка «%s»" % book.band
	pupil.meditating = false
	if pupil.point.distance_to(enemy.point) > npc_attack_reach(pupil, BANDIT_REACH) or not bandit_strike_clear(pupil.point, enemy.point):
		pursue(pupil, enemy.point)
		return
	pupil.path.clear()
	pupil.path_index = 0
	if now - pupil.strike_at >= GUARD_STRIKE_PERIOD:
		attack_target(pupil, enemy, pupil.strength() * 0.30, BANDIT_REACH,
			func(hit: float, source: Vector2) -> void:
				if enemy.alive and enemy.faction == book.band:
					damage_person(enemy, hit, false, false, "поручение секты · " + pupil.person_name, source, book, pupil))

func dispatch_envoys(day: int, speaker: Resident) -> void:
	if economy.books[Factions.BRANCHES].closed:
		return
	for city in petitions.reports:
		if not petitions.needed(city, day):
			continue
		var lord := office_holder(city, &"lord")
		if lord == null:
			continue
		for person in living:
			if person == speaker or not free_for_trade(person, city) or person.admission.pending():
				continue
			petitions.dispatch(city, lord.person_name, all_people.find(person), day)
			var band: String = petitions.letters[city].band
			person.task = &"sect_envoy"
			person.activity = "Несёт в секту просьбу лорда о помощи против шайки «%s»" % band
			route_envoy(person, false)
			news_recorded.emit("Лорд %s отправляет посланника в секту · %s · шайка «%s»." % [lord.person_name, person.person_name, band], person, city)
			break

func route_envoy(person: Resident, returning: bool) -> void:
	if returning:
		route_to(person,town.portals[person.home_city],person.home_city)
	else:
		route_to(person,Town.SECT_COURT + Vector2(4,-1),-1)

func advance_envoy(person: Resident, day: int) -> void:
	var city := person.home_city
	var letter: Dictionary = petitions.letters[city]
	if person.task == &"sect_envoy":
		if person.point.distance_to(Town.SECT_COURT) > 7.0:
			if person.path.is_empty():
				route_to(person, Town.SECT_COURT, -1)
			return
		var elder := sect.find_member(&"elder")
		if elder == null:
			elder = sect.find_member(&"sect_head")
		if elder == null or elder.point.distance_to(Town.SECT_COURT) > 12.0:
			person.activity = "Ждёт приёма у старейшин"
			return
		petitions.deliver(city, day)
		news_recorded.emit("%s передаёт просьбу лорда %s · %s просит остановить шайку «%s»." % [
			person.person_name, letter.lord, Town.CITY_NAMES[city], letter.band], person, -1)
		person.task = &"envoy_return"
		person.activity = "Возвращается из секты с ответом о получении письма"
		route_envoy(person, true)
		return
	if town.city_at(person.point) == city and not inside_gate_passage(person.point):
		letter.phase = &"home"
		end_trade_errand(person)
		news_recorded.emit("%s вернулся · секта получила просьбу %s о помощи против шайки «%s»." % [
			person.person_name, Town.FROM_CITY[city], letter.band], person, city)
	elif person.path.is_empty():
		route_to(person, town.portals[city], city)

func route_to_sect(person: Resident) -> void:
	route_to(person,Roster.court(person.admission.side()) + Vector2(1.7,-1.3),-1)

func advance_applicant(person: Resident, delta: float) -> void:
	person.meditating = person.admission.at_trial(person.point) and not person.moving and person.strike_at <= now
	if person.meditating:
		person.activity = "Проходит испытание на мозаике"
	if person.admission.advance(delta, person.traits, person.point, person.meditating):
		person.path.clear()
		person.path_index = 0
		if person.admission.crimson():
			Factions.admit(person)
		elif person.admission.three_branches_member():
			sect.admit(person)
		else:
			var side := person.admission.side()
			person.begin_cultivation(person.admission.branch)
			person.cultivation.select_manual(person.admission.branch)
			person.merits = Resident.Merits.new()
			person.faction = StringName(Factions.NAMES[side])
			person.tint = Roster.SECTS[side-Roster.CITY_COUNT].color
			person.role = "Ученик секты"
			person.office = &"disciple"
			person.task = &"sect"
			person.meditating = false
		news_recorded.emit("%s — внешний ученик · %s." % [person.person_name, person.cultivation.technique_name()], person, -1)

func guest_slot(origin: int) -> bool:
	var residents := 0
	var travelling := 0
	for p in living:
		if p.home_city==origin:
			residents+=1
			if p.task in [&"visit_white",&"visit_black",&"visit_home"]:
				travelling+=1
	return travelling<ceili(residents*0.1)

func seek_visitor(day: int, speaker: Resident) -> void:
	# Count the entire round trip, including the homeward leg. Each city
	# has a different departure day. Other jobs never consume guest slots.
	for origin in range(1, town.city_areas.size()):
		if last_visit_days[origin] >= day or (day+origin)%3!=0:
			continue
		last_visit_days[origin]=day
		if under_attack(origin) or not guest_slot(origin):
			continue
		for person in living:
			if person == speaker or not free_for_trade(person, origin) or person.admission.pending():
				continue
			var destination := 1 if origin >= 2 and day % 2 == 0 else 0
			if under_attack(destination):
				break
			person.task = &"visit_white" if destination == 0 else &"visit_black"
			person.activity = "Идёт в гости в " + Town.DESTINATIONS[destination]
			route_between_cities(person, town.portals[destination], destination)
			break

func advance_day(day: int,sim=null) -> void:
	last_day = maxi(last_day,day)
	# Resolve age before jobs, wages and recruitment. The death handler removes
	# people from living, including residents inside caves or on an expedition.
	for person in living.duplicate():
		person.life.today = day
		if day < person.life.last_day(person.cultivation):
			take_longevity(person)
			continue
		if person.cultivation != null and person.cultivation.breaking_through() and person.cultivation.breakthrough_finish_at < day * DAY:
			if finish_resident_breakthrough(person):
				die_from_breakthrough(person)
				continue
			if day < person.life.last_day(person.cultivation):
				continue
		if person.cultivation == null:
			person.mortal_health = 0.0
		elif abodes.awaken(all_people.find(person),person.cultivation,person.life,day):
			event_recorded.emit("Возрождение · "+person.person_name)
			continue
		else:
			person.cultivation.hp = 0.0
		finish_death(person, false, "старость", null, null, false)
	# Resolve life and service deadlines at midnight. The remaining city
	# work can share the regional cursor, including during a forced flush.
	if sim!=null and sim.regional_day!=null:
		sim.regional_day.town_step=0
		close_service_day(day)
		return
	for task in 9:
		city_task(task,day,sim)
	close_service_day(day)
	resettle_waiters()
	receive_ferry(day,sim)
	for city in town.city_areas.size():
		city_accounts(city,day)
	finish_city_day(day)

func city_task(task:int,day:int,sim) -> void:
	match task:
		0:
			for p in living:
				if p.cultivation != null and (Workshops.fangs(p.beast_materials)>0 or Workshops.hides(p.beast_materials)>0):
					craft_equipment(p)
		1:ties.daily(self,day,sim)
		2:
			families.daily(self,day)
			abodes.daily(self,day)
		3:economy.daily(self,day)
		4:mines.auction(self,day)
		5:smithies.daily(self)
		6:guilds.daily(self,day)
		7:village.new_day(self)
		8:replace_merchants()

func close_service_day(day:int) -> void:
	var serving := hero_oath.serving()
	hero_oath.close_day(day)
	if hero_oath.enemy_of(factions.hero) and factions.hero >= 0:
		factions.hero = Factions.NONE
	if serving and not hero_oath.serving():
		event_recorded.emit(hero_oath.status() if hero_oath.deserted >= 0 else "Долг за мануал погашен. Ты свободен от службы.")
	petitions.expire(day)

func receive_ferry(day:int,sim) -> void:
	if sim!=null:sim.migration.gangs.crane(self,day)
	if day >= next_ferry:
		var landed:=Migration.PASSENGERS
		if sim!=null:
			landed=sim.migration.crane_passengers(sim,day)
		if landed>0: ferry_arrives(landed,false,landed<Migration.PASSENGERS)
		if landed<Migration.PASSENGERS:
			news_recorded.emit("В Белый Журавль прибыла лодка. %d из %d переселенцев решили искать дом за пределами старых городов."%[Migration.PASSENGERS-landed,Migration.PASSENGERS],null,0)
		next_ferry += ARRIVAL_INTERVAL

func city_accounts(city:int,day:int) -> void:
	var rebuilding := recovering(city)
	if office_holder(city, &"lord") == null and (rebuilding or lord_died_of_age(city)):
		fill_vacancy(city, &"lord")
	if office_holder(city, &"alchemist") != null:
		market.brew_daily(city)
	collect_business_revenue(city)
	pay_guards(city)
	if office_holder(city, &"lord") != null:
		recall_city_guards(city)
		fill_vacancy(city, &"alchemist")
		fill_vacancy(city, &"smith")
		fill_vacancy(city, &"tavern")
		if city > 0 or trading_post_keeper(city) == null:
			fill_vacancy(city, &"trader")
		fill_portal_vacancies(city, day)
		if rebuilding:
			for person in living:
				if guard_count(city) >= MIN_CITY_WATCH:
					break
				if available_for_office(person, city):
					recruit_guard_for_recovery(person, city)

func finish_city_day(day:int) -> void:
	for person in living:
		person.daily_needs = 0
		if person.oath.deserted >= 0:
			consider_bounty(person.oath, person.person_name, day)
	consider_bounty(hero_oath, "Странник", day)
	for plant in plants:
		if not plant.ripe and day >= plant.ready_on:
			plant.ripe = plant.kind != 3 or rng.randf() < 0.07
			plant.ready_on = day + (1 if plant.kind == 3 else 4)
	# One volunteer every three days, when free of duties and contracts.
	if day % 3 == 2:
		var candidates := living.filter(available_for_sect)
		if not candidates.is_empty():
			var applicant: Resident = candidates[rng.randi_range(0, candidates.size() - 1)]
			apply_to_preferred_school(applicant)

func decay_remains() -> void:
	bodies.expire(last_day)
	for index in range(remains.size() - 1, -1, -1):
		var record := remains[index]
		if not record.bag and now >= record.decays_at:
			if has_loot(record):
				record.bag = true
			else:
				remains.remove_at(index)

func lord_died_of_age(city: int) -> bool:
	# A city without a free successor retries on later days, including after loading.
	var latest: Resident
	for person in all_people:
		if person.home_city == city and person.office == &"lord" and not person.alive:
			if latest == null or person.life.death_day > latest.life.death_day:
				latest = person
	return latest != null and latest.life.death_day >= latest.life.last_day(latest.cultivation)

func available_for_office(person: Resident, city: int) -> bool:
	if person.oath.enemy_of(city):
		return false
	return person.home_city == city and person.office.is_empty() and person.faction.is_empty() \
		and person.task in [&"idle", &""] and person.contract_city < 0 and not person.paid_guard \
		and not person.is_trading_post_keeper() and person.rival == null and town.city_at(person.point) == city \
		and (person.cultivation == null or not person.cultivation.breaking_through())

func fill_portal_vacancies(city: int, day: int) -> void:
	for slot in portals.SHIFTS.size():
		if portals.crews[city][slot].alive:
			continue
		for person in living:
			if person.cultivation == null or not available_for_office(person, city) or person.admission.pending() or person.on_trip:
				continue
			var previous := person.point
			portals.assign(person, city, slot)
			portals.update_shift(person, day)
			update_body_cell(person, previous)
			news_recorded.emit("%s · %s заступает на службу у портала." % [Town.CITY_NAMES[city], person.person_name], person, city)
			break

func office_candidate(city: int,office: StringName) -> Resident:
	if office==&"lord" and not families.clans.is_empty():
		var poll:=families.politics.ballot(self,city)
		if not poll.winner.is_empty():
			return poll.winner.person
	var chosen: Resident
	var best:=-INF
	for person in living:
		if available_for_office(person,city):
			var weight:=ties.goals.influence(person,last_day)
			if weight>best:
				chosen=person
				best=weight
	return chosen

func replace_city_lord(city: int,lord: Resident,next: Resident) -> bool:
	if office_holder(city,&"lord")!=lord or not available_for_office(next,city):
		return false
	if lord.on_trip or lord.mountain_id>=0 or lord.rival!=null or lord.task not in [&"",&"idle"] \
			or town.city_at(lord.point)!=city or (lord.cultivation!=null and lord.cultivation.breaking_through()):
		return false
	var previous:=lord.point
	lord.office=&""
	lord.faction=&""
	lord.role="Горожанин"
	lord.home_room=-1
	lord.room=-1
	lord.point=town.buildings[LORD_HOUSES[city]].foot+Vector2.DOWN*2
	lord.practice_hours=Vector2.ZERO
	lord.meditating=false
	lord.managed=true
	lord.task=&"idle"
	lord.activity="Передал власть совету"
	lord.route.clear()
	lord.path.clear()
	lord.path_index=0
	lord.next_stop=0
	lord.last_income_at=now
	update_body_cell(lord,previous)
	install_officer(city,&"lord",next)
	return true

func fill_vacancy(city: int, office: StringName) -> void:
	if office_holder(city, office) != null:
		return
	var person:=office_candidate(city,office)
	if person==null:
		return
	install_officer(city,office,person)

func install_officer(city: int,office: StringName,person: Resident) -> void:
	var id: int = ALCHEMISTS[city] if office == &"alchemist" else SHIFT_BUILDINGS[city][0]
	if office in [&"trader",&"smith"]:
		id = SHIFT_BUILDINGS[city][1]
	elif office == &"lord":
		id = LORD_HOUSES[city]
		person.practice_hours = Resident.LORD_PRACTICE_HOURS
	var previous := person.point
	person.point = office_position(id)
	person.home_room = id
	person.room = id
	person.path.clear()
	person.path_index = 0
	person.task = &""
	person.route.clear()
	person.managed = false
	person.meditating = false
	assign_office(person, office, city)
	update_body_cell(person,previous)
	person.activity = "Восстанавливает управление городом" if office == &"lord" else "Утверждён лордом"
	news_recorded.emit("%s · %s занимает должность «%s»." % [Town.CITY_NAMES[city], person.person_name, person.role], person, city)

func seek_core_manual(person: Resident) -> bool:
	var c := person.cultivation
	if c == null or c.rank != 20 or not c.needs_higher_manual() or c.injured or person.home_city < 0 or Sect.belongs(person):
		return false
	if person.contract_city >= 0 or person.den_order >= 0 or person.rival != null or person.oath.serving():
		return false
	var city := person.home_city
	var lord := office_holder(city, &"lord")
	if lord != null and (lord.mountain_id >= 0 or lord.task in LORD_SHOP_TRIPS):
		return false
	var terms := Contract.offer(lord)
	var route := hash(person.person_name) % 3
	if not person.paid_guard:
		if route == 2 and (person.last_mountain_day < 0 or last_day - person.last_mountain_day >= 3):
			for i in manual_sites.caves.size():
				if manual_sites.caves[i] >= 0:
					start_mountain_visit(person, i, last_day)
					if person.mountain_id >= 0:
						return true
		if route == 1 or terms.is_empty() or person.oath.deserted >= 0:
			return apply_to_preferred_school(person)
	if terms.is_empty() or person.oath.city >= 0:
		return false
	person.task = &"lord_copy"
	person.managed = true
	person.meditating = false
	person.path.clear()
	person.path_index = 0
	person.activity = "Идёт к лорду за мануалом «%s»" % terms.name
	visit_lord(person)
	return true

func visit_lord(person: Resident) -> void:
	var city := person.home_city
	var lord := office_holder(city, &"lord")
	if lord != null and (lord.mountain_id >= 0 or lord.task in LORD_SHOP_TRIPS):
		end_trade_errand(person)
		return
	var terms := Contract.offer(lord)
	var c := person.cultivation
	if terms.is_empty() or c == null or c.rank != 20 or not c.needs_higher_manual() or person.oath.city >= 0 or Finances.alternative(person) >= 0:
		end_trade_errand(person)
		return
	var door: Vector2 = town.buildings[LORD_HOUSES[city]].foot + Vector2.DOWN * 1.5
	if person.point.distance_to(door) > 3.0:
		if person.path.is_empty():
			route_to(person, door, city)
		return
	end_trade_errand(person)
	if not c.learn_manual(terms.book):
		return
	c.select_manual(terms.book)
	var credit := person.silver < int(terms.price)
	if credit:
		person.oath.sign(city, terms, last_day)
		person.paid_guard = true
		_watch_counts.clear()
		person.office = &"guard"
		person.faction = StringName(Town.CITY_NAMES[city])
		person.role = "Стражник"
		person.last_income_at = now
	else:
		person.silver -= terms.price
		treasuries[city] += terms.price
	event_recorded.emit("%s получил у лорда «%s» за %d серебра%s." % [person.person_name, terms.name, terms.price, " в счёт службы" if credit else ""])

func desert_guard(person: Resident) -> void:
	if not person.oath.serving() or not person.paid_guard:
		return
	var city := person.home_city
	person.oath.desert(last_day)
	_watch_counts.clear()
	person.paid_guard = false
	person.guard_defending = false
	person.office = &""
	person.faction = &""
	person.home_city = -1
	person.home_room = -1
	person.role = "Беглец"
	person.task = &"arrival"
	person.meditating = false
	person.market_city = (city + 1) % town.city_areas.size()
	person.path.clear()
	person.path_index = 0
	route_arrival(person)
	news_recorded.emit("%s бежал со службы. %s объявляет его врагом." % [person.person_name, Town.CITY_NAMES[city]], person, city)

func consider_bounty(oath: Contract, fugitive: String, day: int) -> void:
	if oath.deserted < 0 or oath.bounty != 0 or day <= oath.deserted:
		return
	var city := oath.city
	var lord := office_holder(city, &"lord")
	if lord == null or treasuries[city] < 500 + GUARD_WAGE * guard_count(city):
		return
	oath.bounty = 500
	treasuries[city] -= oath.bounty
	news_recorded.emit("Лорд %s назначил награду за беглеца %s · %d серебра." % [lord.person_name, fugitive, oath.bounty], lord, city)

func bounty_board(city: int) -> String:
	var notices := PackedStringArray()
	if hero_oath.enemy_of(city) and hero_oath.bounty > 0:
		notices.append("Странник · %d" % hero_oath.bounty)
	for person in living:
		if person.oath.enemy_of(city) and person.oath.bounty > 0:
			notices.append("%s · %d" % [person.person_name, person.oath.bounty])
	return "Наград за беглецов нет." if notices.is_empty() else "Награды за беглецов · серебро\n" + "\n".join(notices)

func pay_guards(city: int) -> void:
	for person in living:
		if not person.paid_guard or person.home_city != city:
			continue
		if person.oath.serving():
			if person.personality.contains(Finances.CALCULATING) and last_day - person.oath.signed >= 3 and not person.guard_defending and person.den_order < 0 and person.task == &"idle":
				desert_guard(person)
			elif person.oath.hours >= Contract.SHIFT - 0.00001:
				person.oath.serve(last_day)
				person.oath.hours = 0.0
				if not person.oath.serving():
					event_recorded.emit("%s погасил долг за мануал." % person.person_name)
			continue
		if treasuries[city] >= GUARD_WAGE and office_holder(city, &"lord") != null:
			pay_guard(person, city)
			person.managed = true
		else:
			if person.den_order >= 0:
				wildlife.release_cleanup(person.den_order)
			person.den_order = -1
			campaigns.release(self, person)
			person.paid_guard = false
			person.managed = true
			person.office = &""
			person.faction = &""
			if person.contract_city >= 0:
				person.role = "Сборщик трав"
				if person.task not in [&"gather", &"deliver"]:
					person.task = &"gather"
					person.path.clear()
					person.path_index = 0
			else:
				person.role = "Бывший стражник"
				if person.task in SHOP_TRIPS or person.task in SHOP_RETURNS:
					continue
				person.activity = "Ищет работу после роспуска караула"
				person.task = &"idle"
				person.path.clear()

func pay_guard(person: Resident, city: int) -> void:
	treasuries[city] -= GUARD_WAGE
	guard_payroll_total[city] += GUARD_WAGE
	person.silver += GUARD_WAGE
	person.last_income_at = now

func can_pay_portal(person: Resident, fare: int) -> bool:
	if person.task in BandTrade.TASKS or person.task in Gathering.TASKS:
		return false
	if fare <= 0 or person.silver < fare:
		return false
	var reserve := 20
	match person.task:
		&"visit_white", &"visit_black":
			reserve += fare # Leave enough for the journey home.
		&"guard_foundation_pill":
			reserve = market.price_at(Market.FOUNDATION_PILL_CITY, Market.Item.FOUNDATION_PILL)
		&"goal_shop":
			reserve = Finances.reserve(person, market)
		&"merchant":
			# Keep freight and hired pairs on the road. An empty carrier can
			# shorten the return trip while keeping capital for two loads.
			if person.industry_trip or person.freight_cart or Freight.cargo(person) > 0 or escorts.has(person) or person.merchant_destination != 0 or person.medicines[0] > 0:
				return false
			reserve = 2 * Market.FREIGHT_BATCH * market.price_at(0, Market.Item.MEDICINE_FIRST) + MERCHANT_ENTRY_DUTY
		&"arrival":
			if person.migration_day < 0:
				return false
		&"furnace_shop", &"furnace_home", &"visit_home", &"guard_return", &"goal_return", &"hunt_trade", &"hunt_home", &"escort_return":
			pass
		_:
			return false
	return person.silver >= fare + maxi(reserve, Finances.reserve(person, market))

# Intercity routes already visit both portals. Keep the walking route intact
# until the traveler reaches a staffed portal and pays from their own purse.
func try_portal_trip(person: Resident, origin: int) -> bool:
	var goal := person.path[-1]
	var destination := town.city_at(goal)
	if destination < 0 or destination == origin:
		return false
	var keeper := portals.on_duty(origin, last_day)
	if keeper == null or keeper.point.distance_to(person.point) > 3.2:
		return false
	var fee := portals.fare(origin, destination)
	if not can_pay_portal(person, fee):
		return transport.try_depart(self,person,origin,destination)
	var landing := Vector2.INF
	for dx in [0.0, -1.6, 1.6, -3.2, 3.2]:
		var spot := town.portals[destination] + Vector2(dx, 4)
		if cultivation_seat_is_open(person, spot) and not town.blocks(spot, 0.3) and not town.arenas[destination].has_point(spot):
			landing = spot
			break
	if not landing.is_finite():
		return false
	person.silver -= fee
	portals.distribute(keeper, fee, treasuries)
	person.point = landing
	person.reset_walk_recovery()
	person.leaving_south_gate = false
	if goal == town.portals[destination]:
		person.path.clear()
		person.path_index = 0
	else:
		route_to(person, goal, destination)
	event_recorded.emit("%s · портал · %s → %s · −%d серебра." % [person.person_name, Town.DESTINATIONS[origin], Town.DESTINATIONS[destination], fee])
	return true

static func sect_destination(person: Resident) -> Vector2:
	var side := Roster.sect_id(person.faction)
	if side >= 0:
		return Roster.court(side)
	return Roster.court(person.admission.side())

func travel_speed(person: Resident) -> float:
	var normal := person.walking_speed()
	if person.guard_defending or person.rival != null or person.room >= 0 or town.city_at(person.point) >= 0 \
			or person.strike_at + 3.0 > now or person.hurt_at + 3.0 > now or person.task in [&"hunt",&"raid",&"duel"]:
		return normal
	if person.task == &"escort":
		var client: Resident = escorts.find_key(person)
		if client != null and (client.horse or client.freight_cart):
			person.travel_mode = Transport.Mode.HORSE
			return Transport.HORSE_SPEED
	if person.freight_cart:
		person.travel_mode = Transport.Mode.FREIGHT
		return Transport.WAGON_SPEED
	if person.point.distance_squared_to(person.path[-1]) < 40.0 * 40.0:
		return normal
	if Transport.npc_can_fly(self,person):
		var c := person.cultivation
		person.travel_mode = Transport.Mode.FLIGHT
		return Transport.flight_speed(c)
	# The city and sect lend mounts for long-range relief missions.
	if person.horse or person.task in [BorderResponse.ENVOY,BorderResponse.SWEEP,BorderResponse.BACK]:
		person.travel_mode = Transport.Mode.HORSE
		return Transport.HORSE_SPEED
	return normal

func move_person(person: Resident, delta: float) -> void:
	# Resolve both riders before wildlife chooses targets, even on a five-second
	# simulation tick. The guard follows the merchant through each bend.
	var guard: Resident = escorts.get(person) if person.horse or person.freight_cart else null
	if guard != null and not person.path.is_empty() and not guard.guard_defending and guard.rival == null \
			and guard.strike_at + 3.0 <= now and guard.hurt_at + 3.0 <= now and town.city_at(person.point) < 0 \
			and guard.point.distance_to(person.point) <= 4.0:
		while delta > 0.0:
			var step := minf(0.4,delta)
			move_solo(person,step)
			delta -= step
			if not person.moving:
				break
			var distance := guard.point.distance_to(person.point)
			if distance > 1.5:
				var previous := guard.point
				var length := minf(distance - 1.5,step * Transport.HORSE_SPEED)
				var target := previous.move_toward(person.point,length)
				if town.ridge_crossed(previous,target,Town.RIDGE_ROUTE_MARGIN):
					break
				guard.walk_toward(gate_step(guard,target,length),step,Transport.HORSE_SPEED)
				update_body_cell(guard,previous)
				guard.path.clear()
				guard.path_index = 0
				guard.travel_mode = Transport.Mode.HORSE if person.travel_mode == Transport.Mode.FREIGHT else person.travel_mode
			if person.path.is_empty() or town.city_at(person.point) >= 0:
				break
		return
	move_solo(person,delta)

func move_solo(person: Resident, delta: float) -> void:
	if transport.tickets.has(person):
		return
	person.travel_mode = Transport.Mode.FOOT
	person.moving = false
	if person.task == Campaigns.TASK:
		var guard := campaigns.escort(self,person)
		if guard != null and person.point.distance_to(guard.point) > 4.0 and now < campaigns.duty[person].until + DAY:
			return
	if escorts.has(person) and person.point.distance_to(escorts[person].point) > 4.0:
		return
	if person.task == &"merchant" and person.pause > 0.0:
		person.pause = maxf(0.0, person.pause - delta)
		if person.pause == 0.0:
			person.mortal_health = Resident.MORTAL_MAX_HP
			person.activity = merchant_travel_text(person)
		return
	if person.task == &"arrival" and person.pause > 0.0:
		person.pause = maxf(0.0, person.pause - delta)
		if person.pause > 0.0:
			return
		route_arrival(person)
	if person.strike_at > now:
		person.reset_walk_recovery()
		return
	var starting_point := person.point
	var base_speed := 0.0
	if person.path_index < person.path.size():
		gathering.detour(self, person)
		base_speed = travel_speed(person) * (GUARD_RESPONSE_SPEED if person.guard_defending else 1.0)
	while delta > 0.0 and person.path_index < person.path.size():
		var target := person.path[person.path_index]
		var clearing := person.task == &"forest_exile" and person.path_index + 1 < person.path.size()
		if clearing:
			target = Watch.exit_target(self, person, target)
			if not target.is_finite():
				person.path_index += 1
				continue
		var portal := town.portals.find(target)
		if portal >= 0 and person.point.distance_squared_to(target) <= 1.6 * 1.6 and try_portal_trip(person, portal):
			break
		if reached_arrival_area(person, target) or reached_work_area(person, target):
			person.path.clear()
			person.path_index = 0
			person.leaving_south_gate = false
			break
		var speed := base_speed
		var gate := nearby_gate(person.point)
		if gate.is_finite():
			if advance_south_gate_arrival(person, target):
				target = person.path[person.path_index]
			if advance_northbound_traffic(person, gate):
				target = person.path[person.path_index]
			if align_gate_entry(person, target):
				target = person.path[person.path_index]
			if can_skip_gate_waypoint(person, target):
				person.path_index += 1
				continue
			# Standing-height sprites need longitudinal room as well as a personal pace.
			speed *= 0.89 + posmod(person.person_name.hash(), 9) * 0.0275
		if can_pass_occupied_waypoint(person, target):
			person.path_index += 1
			continue
		var needed := person.point.distance_to(target) / speed
		if needed > 0.0:
			var duration := minf(delta, needed)
			if person.travel_mode == Transport.Mode.FLIGHT:
				var c := person.cultivation
				duration = minf(duration,maxf(0.0,c.qi - c.max_qi() * 0.25) / Transport.QI_PER_METRE / speed)
				if duration <= 0.0:
					break
			# Long simulation ticks cannot safely take a five-metre stride
			# through a moving queue or a crowd around the trial mosaic.
			var crowded := person.task in [&"forest_exile", &"band_seek"] or (person.task == &"arrival" and gate.is_finite() and not person.leaving_south_gate) \
				or (person.task in [&"sect_trial", &"sect", &"crimson", Campaigns.TASK] and person.point.distance_squared_to(sect_destination(person)) <= 24.0 * 24.0)
			if crowded:
				duration = minf(duration, 0.6)
			var step := route_step(person, target, duration * speed, duration if crowded else delta)
			if step == person.point and person.task in [&"sect_trial", Campaigns.TASK] and duration > 0.125:
				# At the edge of a crowded camp a full simulation step can be
				# blocked in every direction even though there is room to walk.
				duration = 0.125
				step = gate_step(person, target, duration * speed)
				crowded = true
			if step == person.point and person.leaving_south_gate and person.path_index == person.path.size() - 1:
				var alternate := open_south_gate_exit(person, duration * speed)
				if alternate.is_finite():
					target = alternate
					person.path[person.path_index] = target
					step = gate_step(person, target, duration * speed)
			if step == person.point:
				break
			var before := person.point
			person.walk_toward(step, delta, speed)
			if person.travel_mode == Transport.Mode.FLIGHT:
				person.cultivation.qi = maxf(0.0,person.cultivation.qi - before.distance_to(person.point) * Transport.QI_PER_METRE)
			if crowded and duration < needed and delta > duration:
				delta -= duration
				continue
		if person.point.distance_to(target) > 0.04:
			break
		if person.point.distance_squared_to(target) > 0.000001 and gate_step(person, target, 0.04) != target:
			break
		person.point = target
		gathering.reached(self, person, target)
		person.path_index += 1
		delta -= needed
	if person.path_index >= person.path.size():
		person.travel_mode = Transport.Mode.FOOT
		person.path.clear()
		person.path_index = 0
		person.leaving_south_gate = false
		if person.walk_goal.is_finite():
			person.reset_walk_recovery()
	update_body_cell(person, starting_point)
	if person.task == &"merchant":
		collect_merchant_duty(person)

func can_pass_occupied_waypoint(person: Resident, waypoint: Vector2) -> bool:
	if person.path_index + 1 >= person.path.size():
		return false
	# Rural junctions serve as turn markers. Patrols can be standing on the
	# exact vertex. Only pass it if the next road leg is still traversable.
	if person.point.distance_squared_to(waypoint) < 12.0*12.0 and Town.network.ids.has(waypoint):
		var next := person.path[person.path_index+1]
		if Town.network.ids.has(next) and town.city_at(person.point) < 0 and town.city_at(waypoint) < 0 \
				and not town.route_crossed(person.point,next) and local_segment_clear(person.point,person.point.move_toward(next,12.0)):
			return true
	# The fork is a direction marker, not a destination. A large group can
	# turn together from either side of the road if the next leg is open.
	if person.task == &"sect_trial" and waypoint in Town.SECT_PATH and person.point.distance_squared_to(waypoint) < 12.0 * 12.0:
		return not town.route_crossed(person.point, person.path[person.path_index + 1])
	if person.task == &"forest_exile" and person.point.distance_squared_to(waypoint) < 1.5 * 1.5:
		return local_segment_clear(person.point, person.path[person.path_index + 1])
	var gate := nearby_gate(person.point) if person.task == &"camp" or person.mountain_id >= 0 else Vector2.INF
	var yielding := is_black_crane_traveler(person) or gate == Town.NORTH_GATE or gate == Town.BLACK_SOUTH_GATE or (person.market_city >= 2 and gate in town.gates[person.market_city])
	var reach := 2.3 if yielding else 1.0
	if person.point.distance_squared_to(waypoint) > reach * reach:
		return false
	var city := town.city_at(person.point)
	var following := person.path[person.path_index + 1]
	if not yielding and (city < 0 or town.city_at(following) != city or nearby_gate(person.point).is_finite()):
		return false
	var occupied := not nearby_bodies(waypoint, BODY_CLEARANCE, person).is_empty() \
		or (hero_body.is_finite() and ((hero_body - waypoint) / BODY_CLEARANCE).length_squared() < 1.0)
	if not occupied:
		return false
	if city < 0 and town.city_at(following) < 0 and person.point.distance_squared_to(following) > 36.0:
		return not town.route_crossed(person.point, following) \
			and local_segment_clear(person.point, person.point.move_toward(following, 6.0))
	return local_segment_clear(person.point, following)

static func is_black_crane_traveler(person: Resident) -> bool:
	return person.task == &"arrival" and person.market_city == 1 and not person.leaving_south_gate

func advance_northbound_traffic(person: Resident, gate: Vector2) -> bool:
	if not is_black_crane_traveler(person) and not (gate == Town.NORTH_GATE and person.task == &"camp"):
		return false
	if gate != Town.NORTH_GATE and gate != Town.BLACK_SOUTH_GATE:
		return false
	var relative := person.point - gate
	if relative.y > -0.55 or absf(relative.x) > Town.GATE_WIDTH * 0.5:
		return false
	var index := person.path_index
	while index + 1 < person.path.size() and person.path[index].y > relative.y + gate.y + 0.30:
		index += 1
	if index == person.path_index or not local_segment_clear(person.point, person.path[index]):
		return false
	person.path_index = index
	return true

func reached_arrival_area(person: Resident, target: Vector2) -> bool:
	if person.task == &"ask_guard":
		return person.point.distance_to(target) <= 3.0
	if person.task == &"forest_exile" and person.path_index == person.path.size() - 1:
		return Watch.reached_forest(person, target) and town.city_at(person.point) < 0
	if person.task != &"arrival":
		return false
	# Jade's roads converge on one portal. A settler already in the square
	# need not squeeze through its occupied center to register.
	if person.market_city >= 2 and person.point.distance_squared_to(town.portals[person.market_city]) <= 8.0 * 8.0:
		return town.city_at(person.point) == person.market_city
	if person.path_index != person.path.size() - 1:
		return false
	if person.market_city == 1 and not person.leaving_south_gate:
		var offset := person.point - Town.BLACK_SOUTH_GATE
		var district_x := target.x - Town.BLACK_SOUTH_GATE.x
		if offset.y > -10.0 or town.city_at(person.point) != 1:
			return false
		# Residents can settle from any open spot in their destination district.
		return absf(offset.x) <= 10.0 if absf(district_x) <= 10.0 else offset.x * signf(district_x) > 10.0
	if person.point.distance_squared_to(target) > 1.55 * 1.55:
		return false
	if person.leaving_south_gate:
		return person.point.y < Town.GATE.y and person.point.distance_squared_to(Town.GATE) > GATE_TRAFFIC_RADIUS * GATE_TRAFFIC_RADIUS
	return town.city_at(person.point) == person.market_city

func reached_work_area(person: Resident, target: Vector2) -> bool:
	if person.task in Village.TASKS and person.path_index == person.path.size() - 1:
		if person.task in [&"village_market", &"village_sale"]:
			return town.city_at(person.point) == Town.VILLAGE_CITY and person.point.distance_to(target) <= SHOP_COUNTER_REACH
		return person.point.distance_to(target) <= 0.95
	if person.task == &"sect_trial" and person.admission.at_trial(person.point):
		return true
	# A volunteer can talk to the gang from the edge of camp. The approach
	# ends six metres from the camp center and join_band checks actual range.
	if person.task == &"band_seek" and person.path_index == person.path.size() - 1:
		return person.point.distance_squared_to(target) <= 7.0 * 7.0 or person.walk_detour_attempts > 0
	if person.task == &"camp" and person.path_index == person.path.size() - 1:
		for band in bands:
			if not band.members.is_empty() and person.point.distance_squared_to(band.camp) <= 8.0 * 8.0:
				return true
	if person.task in [&"forage_pick", &"brew_pick"] and person.path_index == person.path.size() - 1:
		return person.point.distance_to(target) <= Gathering.REACH and loot_reachable(person.point, target)
	if person.task in [&"sell_herbs", &"buy_remedy", &"buy_insight", &"forage_quote", &"forage_back", &"brew_shop"]:
		return person.point.distance_squared_to(person.path[-1]) <= SHOP_COUNTER_REACH * SHOP_COUNTER_REACH \
			and town.city_at(person.point) == herb_buyer_city(person)
	if person.task in [&"trade_tip", &"escort_return", &"visit_white", &"visit_black", &"visit_home"] and person.path_index == person.path.size() - 1:
		return person.point.distance_to(target) <= 1.6
	if person.task == &"merchant" and person.path_index == person.path.size() - 1:
		return person.point.distance_squared_to(target) <= 1.5 * 1.5
	if person.home_city >= 0 and person.activity == MANUAL_SHOP_WALK:
		# Buying is possible from the counter's reach even if the remaining path curves around a queue.
		return person.point.distance_squared_to(person.path[-1]) <= SHOP_COUNTER_REACH * SHOP_COUNTER_REACH \
			and town.city_at(person.point) == person.home_city
	if person.task in SHOP_TRIPS:
		return person.point.distance_squared_to(person.path[-1]) <= SHOP_COUNTER_REACH * SHOP_COUNTER_REACH \
			and town.city_at(person.point) == town.city_at(person.path[-1])
	if person.path_index != person.path.size() - 1:
		return false
	var distance := person.point.distance_squared_to(target)
	if person.task in SHIFT_TASKS:
		return distance <= 0.6 * 0.6
	if person.home_city == 1 and person.task == &"deliver":
		return distance <= 2.5 * 2.5 and town.city_at(person.point) == 1
	return false

func open_south_gate_exit(person: Resident, stride: float) -> Vector2:
	var offset := person.point - Town.GATE
	if absf(offset.x) > 5.0 or offset.y > -0.45:
		return Vector2.INF
	if absf(offset.x) > GATE_LANE_OUTER and offset.y > -6.0:
		# A traveler beside the posts can turn back into the opening before dispersing.
		var inner_lane := -signf(offset.x) * (GATE_LANE_INNER + GATE_LANE_OUTER) * 0.5
		var bypass := Town.GATE + Vector2(inner_lane, -GATE_TRAFFIC_RADIUS - 1.65)
		if local_segment_clear(person.point, bypass) and gate_step(person, bypass, stride) != person.point:
			return bypass
	if offset.y > -3.2 or offset.length_squared() < 7.0 * 7.0:
		return Vector2.INF
	var outward := offset.normalized()
	for angle in [0.0, -0.5, 0.5, -1.0, 1.0]:
		var candidate := person.point + outward.rotated(angle) * 4.0
		if candidate.y > Town.GATE.y - 2.0 or candidate.distance_squared_to(Town.GATE) <= GATE_TRAFFIC_RADIUS * GATE_TRAFFIC_RADIUS:
			continue
		if gate_step(person, candidate, stride) != person.point and local_segment_clear(person.point, candidate):
			return candidate
	return Vector2.INF

func advance_south_gate_arrival(person: Resident, waypoint: Vector2) -> bool:
	if not person.leaving_south_gate or person.path_index + 1 >= person.path.size():
		return false
	var point := person.point - Town.GATE
	var last := person.path.size() - 1
	if point.y <= -0.45 and point.y >= -6.0 and absf(point.x) <= 5.0:
		var exit := south_gate_exit(person, person.point)
		if local_segment_clear(person.point, exit):
			person.path_index = last
			person.path[last] = exit
			return true
	if absf(point.x) <= 2.4 and absf(point.y) <= 1.55 and waypoint.y >= Town.GATE.y - 0.1:
		# Once in the opening, keep moving across it even if avoidance bent the original lane.
		var inward := Vector2(person.point.x, Town.GATE.y - GATE_PASS_DEPTH)
		if local_segment_clear(person.point, inward):
			person.path_index = last - 1
			person.path[last - 1] = inward
			person.path[last] = south_gate_exit(person, inward)
			return true
	return false

func align_gate_entry(person: Resident, waypoint: Vector2) -> bool:
	var index := person.path_index
	if index + 2 >= person.path.size():
		return false
	var gate := nearby_gate(waypoint)
	var middle := person.path[index + 1]
	var beyond := person.path[index + 2]
	var direction := signf(middle.y - waypoint.y)
	if not gate.is_finite() or absf(middle.y - gate.y) > 0.03 or absf(waypoint.y - gate.y + direction * GATE_PASS_DEPTH) > 0.03:
		return false
	if absf(middle.x - waypoint.x) > 0.03 or absf(beyond.x - waypoint.x) > 0.03 or absf(beyond.y - gate.y - direction * GATE_PASS_DEPTH) > 0.03:
		return false
	var offset := (gate.x - person.point.x) * direction
	var progress := (person.point.y - waypoint.y) * direction
	var past_approach := direction < 0.0 and person.task == &"arrival" and progress >= 0.32 \
		and (gate == Town.GATE or gate == Town.NORTH_GATE or gate == Town.BLACK_SOUTH_GATE) \
		and absf(person.point.x - gate.x) <= Town.GATE_WIDTH * 0.5
	if (not past_approach and (offset < 0.0 or offset > GATE_LANE_OUTER + 0.65)) or progress < -1.65 or progress > GATE_PASS_DEPTH:
		return false
	# Inside the queue, keep the current lateral order instead of aiming across other travelers.
	var lane_x := gate.x - direction * clampf(offset, GATE_LANE_INNER, GATE_LANE_OUTER)
	person.path[index + 1].x = lane_x
	person.path[index + 2].x = lane_x
	if gate == Town.GATE and direction < 0.0 and person.leaving_south_gate and index + 4 == person.path.size():
		person.path[index + 3] = south_gate_exit(person, Vector2(lane_x, beyond.y))
	person.path_index += 1
	return true

func can_skip_gate_waypoint(person: Resident, waypoint: Vector2) -> bool:
	if person.path_index + 1 >= person.path.size() or person.point.distance_squared_to(waypoint) > 0.85 * 0.85:
		return false
	var gate := nearby_gate(waypoint)
	if not gate.is_finite() or absf(waypoint.x - gate.x) >= Town.GATE_WIDTH * 0.5 or absf(waypoint.y - gate.y) > GATE_PASS_DEPTH + 0.05:
		return false
	var following := person.path[person.path_index + 1]
	var along := following.y - waypoint.y
	return absf(following.x - waypoint.x) < 0.02 and absf(along) > GATE_PASS_DEPTH - 0.05 and signf(along) * (person.point.y - waypoint.y) >= -0.16 and local_segment_clear(person.point, following)

# Gate positions are static. Keep the original iteration order when two
# approaches share a cell and check the exact radius only for candidates.
func index_gate_areas() -> void:
	gate_cells.clear()
	for gates in town.gates:
		for gate: Vector2 in gates:
			var center := Vector2i((gate / GATE_TRAFFIC_RADIUS).floor())
			for y in range(center.y - 1, center.y + 2):
				for x in range(center.x - 1, center.x + 2):
					var cell := Vector2i(x, y)
					if not gate_cells.has(cell):
						gate_cells[cell] = []
					gate_cells[cell].append(gate)

func nearby_gate(point: Vector2) -> Vector2:
	var approach := point - Town.GATE
	if approach.y >= 0.0 and approach.y <= SOUTH_GATE_APPROACH_DEPTH and absf(approach.x) <= SOUTH_GATE_APPROACH_HALF_WIDTH:
		return Town.GATE
	var north_exit := point - Town.NORTH_GATE
	if north_exit.y >= 0.0 and north_exit.y <= 16.0 and absf(north_exit.x) <= 8.0:
		return Town.NORTH_GATE
	var cell := Vector2i((point / GATE_TRAFFIC_RADIUS).floor())
	if gate_cells.has(cell):
		for gate: Vector2 in gate_cells[cell]:
			if point.distance_squared_to(gate) < GATE_TRAFFIC_RADIUS * GATE_TRAFFIC_RADIUS:
				return gate
	return Vector2.INF

# Normal movement updates its own bucket. Also handle direct relocations
# (offices, portals and scripts) without rebuilding every bucket per frame.
func sync_bodies() -> void:
	var player: Dictionary = hero_status.call()
	hero_body = player.point if player.alive else Vector2.INF
	for person in living:
		if person.indexed_point != person.point:
			remove_body(person)
			index_body(person)
			_wildlife_cells.clear()

func remove_body(person: Resident) -> void:
	if _deciding:
		_seat_bodies.clear()
	if not person.indexed_point.is_finite():
		return
	var cell := body_cell(person.indexed_point)
	if body_cells.has(cell):
		body_cells[cell].erase(person)
		if body_cells[cell].is_empty():
			body_cells.erase(cell)
	person.indexed_point = Vector2.INF

func index_gate_traffic() -> void:
	gate_traffic.clear()
	body_cells.clear()
	_wildlife_cells.clear()
	var player: Dictionary = hero_status.call()
	hero_body = player.point if player.alive else Vector2.INF
	for person in living:
		index_body(person)
		var gate := nearby_gate(person.point)
		if gate.is_finite():
			if not gate_traffic.has(gate):
				gate_traffic[gate] = []
			gate_traffic[gate].append(person)

static func body_cell(point: Vector2) -> Vector2i:
	return Vector2i((point / BODY_CELL_SIZE).floor())

func index_body(person: Resident) -> void:
	if _deciding:
		_seat_bodies.clear()
	person.indexed_point = person.point
	var cell := body_cell(person.point)
	if not body_cells.has(cell):
		body_cells[cell] = []
	body_cells[cell].append(person)

func update_body_cell(person: Resident, previous: Vector2) -> void:
	if _deciding:
		_seat_bodies.clear()
	if previous == person.point:
		return
	# A defensive teleport can happen between two searches in one wildlife step.
	if not _wildlife_cells.is_empty() and wildlife_cell(previous) != wildlife_cell(person.point):
		_wildlife_cells.clear()
	if person.role != "Бандит":
		carry_news(person, previous)
	if person.indexed_point.is_finite() and body_cell(person.indexed_point) == body_cell(person.point):
		person.indexed_point = person.point
		return
	remove_body(person)
	index_body(person)

func carry_news(person: Resident, previous: Vector2) -> void:
	var origin := town.city_at(previous)
	var city := town.city_at(person.point)
	if origin < 0 or city < 0:
		petitions.observe(person, all_people, previous, city, last_day)
	var id := -1
	var since := now - WorldNews.RUMOR_DAYS * DAY
	if origin >= 0 and city != origin:
		id = all_people.find(person)
		if id >= 0:
			var beds := 0 if under_attack(origin) else maxi(0, capacity[origin] - population(origin))
			expeditions.patrols.depart(person,origin)
			news.depart(id, origin, now, since, local_quote(origin), beds)
	if origin < 0 or city < 0:
		for route in attack_sites:
			var site: Dictionary = attack_sites[route]
			if now >= site.until or person.point.distance_squared_to(site.point) >= 25.0 * 25.0:
				continue
			if id < 0:
				id = all_people.find(person)
			if news.carried.has(id):
				news.carried[id].warning[route] = site.until
	if city >= 0 and city != origin:
		expeditions.patrols.arrive(self,person,city)
		news.arrive(all_people.find(person), city, since, now)

func nearby_bodies(center: Vector2, reach: Vector2, ignore: Resident = null) -> Array[Resident]:
	var first := body_cell(center - reach)
	var last := body_cell(center + reach)
	var neighbors: Array[Resident] = []
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if not body_cells.has(key):
				continue
			for other: Resident in body_cells[key]:
				if other == ignore or not other.alive:
					continue
				var offset := (other.point - center).abs()
				if offset.x < reach.x and offset.y < reach.y:
					neighbors.append(other)
	return neighbors

func hero_step_is_clear(from: Vector2, to: Vector2) -> bool:
	var center := (from + to) * 0.5
	var reach := (to - from).abs() * 0.5 + BODY_CLEARANCE
	for person in nearby_bodies(center, reach):
		if not WalkingCollision.step_is_clear(from, to, person.point, BODY_CLEARANCE):
			return false
	return true

func gate_step(person: Resident, target: Vector2, distance: float) -> Vector2:
	var origin := person.point
	var direct := origin.move_toward(target, distance)
	var gate := nearby_gate(origin)
	var at_gate := gate.is_finite()
	var leaving := person.task == &"forest_exile"
	var clearance := GATE_CLEARANCE if at_gate else BODY_CLEARANCE
	var neighbors := nearby_bodies(origin, clearance + Vector2.ONE * distance, person)
	if (person.mountain_id<0 or not town.ridge_crossed(origin,direct,Town.RIDGE_ROUTE_MARGIN)) and pedestrian_step_is_clear(origin, direct, neighbors, clearance, at_gate, leaving):
		return direct
	if origin.distance_squared_to(target) < 0.10 * 0.10:
		return origin
	var stride := direct - origin
	for angle in [0.57, -0.57, 1.11, -1.11, 1.52, -1.52]:
		var candidate := origin + stride.rotated(angle)
		if (person.mountain_id<0 or not town.ridge_crossed(origin,candidate,Town.RIDGE_ROUTE_MARGIN)) and pedestrian_step_is_clear(origin, candidate, neighbors, clearance, at_gate, leaving):
			return candidate
	return origin

func route_step(person: Resident, target: Vector2, stride: float, delta: float) -> Vector2:
	if person.guard_defending or person.rival != null or person.task in [&"raid", &"hunt", &"duel"]:
		if person.walk_goal.is_finite():
			person.reset_walk_recovery()
		return gate_step(person, target, stride)
	if person.walk_goal.distance_squared_to(target) > 0.6 * 0.6:
		person.reset_walk_recovery()
		person.walk_goal = target
	var distance := person.point.distance_to(target)
	if not person.walk_detour.is_empty():
		if person.point.distance_squared_to(person.walk_detour[0]) <= 0.15 * 0.15:
			person.walk_detour.remove_at(0)
		if person.walk_detour_left > 0.0 and not person.walk_detour.is_empty():
			person.walk_detour_left -= delta
			var step := person.point.move_toward(person.walk_detour[0], maxf(stride, person.walking_speed() * delta))
			return step if gate_step(person, step, person.point.distance_to(step)) == step else person.point
		person.walk_detour.clear()
		person.walk_best_distance = distance
	if distance < person.walk_best_distance - WALK_PROGRESS_DISTANCE:
		person.walk_best_distance = distance
		person.walk_stalled_for = 0.0
	else:
		person.walk_stalled_for += delta
		# A busy gate should not make everyone turn at the same time.
		var wait := WALK_STALL_TIME + posmod(person.person_name.hash(), 8) * 0.25
		if person.walk_stalled_for >= wait:
			person.walk_stalled_for = 0.0
			person.walk_detour = find_walk_detour(person, target)
			person.walk_detour_left = WALK_DETOUR_TIME
	return gate_step(person, target, stride)

func find_walk_detour(person: Resident, target: Vector2) -> PackedVector2Array:
	var origin := person.point
	var city := town.city_at(origin)
	var room := town.building_at(origin, 0.0)
	var direction := origin.direction_to(target)
	var side := 1.0 if posmod(person.person_name.hash() + person.walk_detour_attempts, 2) == 0 else -1.0
	person.walk_detour_attempts += 1
	var fallback := PackedVector2Array()
	for radius: float in [2.6, 1.5]:
		for angle: float in [1.85 * side, -1.85 * side, 2.45 * side, -2.45 * side]:
			var point := origin + direction.rotated(angle) * radius
			if walk_detour_segment_clear(person, origin, point, city, room):
				return PackedVector2Array([point])
		var retreat := origin - direction * radius
		if not walk_detour_segment_clear(person, origin, retreat, city, room):
			continue
		for turn: float in [side, -side]:
			var point := retreat + direction.orthogonal() * turn * radius
			if walk_detour_segment_clear(person, retreat, point, city, room):
				return PackedVector2Array([retreat, point])
		if fallback.is_empty():
			fallback.append(retreat)
	return fallback

func walk_detour_segment_clear(person: Resident, origin: Vector2, point: Vector2, city: int, room: int) -> bool:
	if town.city_at(point) != city or not walk_detour_ground_clear(origin, point, city, room):
		return false
	var at_gate := nearby_gate(origin).is_finite()
	var clearance := GATE_CLEARANCE if at_gate else BODY_CLEARANCE
	var center := (origin + point) * 0.5
	var reach := (point - origin).abs() * 0.5 + clearance
	return pedestrian_step_is_clear(origin, point, nearby_bodies(center, reach, person), clearance, at_gate)

func walk_detour_ground_clear(origin: Vector2, point: Vector2, city: int, room: int) -> bool:
	if town.ridge_crossed(origin, point, Town.RIDGE_ROUTE_MARGIN):
		return false
	if room < 0 and not local_segment_clear(origin, point):
		return false
	var interior := interiors[room] if room >= 0 else null
	if room >= 0 and interior == null:
		return false
	if room < 0 and city >= 0:
		return true
	var samples := ceili(origin.distance_to(point) / 0.28)
	for index in range(1, samples + 1):
		var sample := origin.lerp(point, float(index) / samples)
		if not (interior.can_walk(sample, 0.20) if interior != null else walkable_land.call(sample)):
			return false
	return true

func pedestrian_step_is_clear(from: Vector2, to: Vector2, neighbors: Array[Resident], clearance: Vector2, at_gate: bool, leaving := false) -> bool:
	if Town.SECT_HALL.has_point(to) or town.water_crossed(from, to):
		return false
	if at_gate and town.blocks(to, 0.20):
		return false
	if (at_gate or leaving) and town.wall_at(to, 0.22):
		# Older saves can have someone clipped into the south wall. Only
		# permit movement back to the same side, never across the wall.
		if not leaving or not town.wall_at(from, 0.22):
			return false
		var gate := nearby_gate(from)
		if not gate.is_finite() or (to.y - from.y) * (from.y - gate.y) <= 0.0:
			return false
	if not at_gate and town.in_city_bounds(to):
		var building := town.building_at(to, 0.20)
		if building >= 0:
			var room := interiors[building]
			if room == null or not room.can_walk(to, 0.20):
				return false
		if town.statue_base_at(to, 0.20):
			return false
	if hero_body.is_finite() and not WalkingCollision.step_is_clear(from, to, hero_body, BODY_CLEARANCE):
		return false
	for other: Resident in neighbors:
		if not WalkingCollision.step_is_clear(from, to, other.point, clearance):
			return false
	return true

static func gate_clearance_squared(a: Vector2, b: Vector2) -> float:
	return ((a - b) / GATE_CLEARANCE).length_squared()

func decide(person: Resident, day: int, hour: float) -> void:
	if transport.tickets.has(person):
		return
	if person.task in Village.TASKS:
		village.decide(self, person, day, hour)
		return
	if person.task in Independent.TASKS:
		Independent.advance(self, person)
		return
	if person.task in Gathering.TASKS:
		Gathering.advance(self, person)
		return
	if person.task == &"lord_copy":
		visit_lord(person)
		return
	if person.task in BandTrade.TASKS:
		band_trade.advance(self, person)
		return
	if person.task in Petitions.TASKS:
		advance_envoy(person, day)
		return
	if person.task in TRADE_ERRANDS:
		if person.task in LORD_SHOP_TRIPS:
			advance_lord_purchase(person)
		elif person.task in SHOP_TRIPS:
			visit_goal_shop(person)
		elif person.task in SHOP_RETURNS:
			if person.path.is_empty():
				finish_goal_trip(person)
		elif person.task == &"escort":
			follow_carrier(person)
		elif person.path.is_empty():
			match person.task:
				&"sell_herbs": sell_herbs(person)
				&"herb_return":
					person.task = &"sect"
					person.activity = "Вернулся в секту"
				&"trade_tip": hear_trade_tip(person)
				&"buy_remedy": buy_remedy(person)
				&"buy_insight": buy_insight(person)
				&"escort_return": end_trade_errand(person)
				&"visit_white", &"visit_black", &"visit_home":
					if town.city_at(person.point) == person.home_city:
						end_trade_errand(person)
					else:
						person.task = &"visit_home"
						person.activity = "Возвращается в " + Town.DESTINATIONS[person.home_city]
						route_between_cities(person, town.portals[person.home_city], person.home_city)
		return
	if Sect.belongs(person):
		if person.merits != null and (not person.merits.band.is_empty() or person.task == &"sect_return"):
			act_for_order(person, day)
			return
		sect.decide(person, hour, hero_body, set_route)
		return
	if person.admission.pending():
		if person.path.is_empty() and not person.admission.at_trial(person.point):
			route_to_sect(person)
		elif not person.path.is_empty() and person.walk_detour_attempts > 0 and town.water_crossed(person.point, person.path[person.path_index]):
			# Avoidance can take an applicant around a river bend. Rebuild the
			# remaining route from this bank, just as on a save reload.
			set_route(person, person.path.slice(person.path_index))
			person.reset_walk_recovery()
		return
	if person.den_order >= 0:
		clear_den(person, day)
		return
	if person.task == &"hunt":
		work_hunt(person, day)
		return
	if person.task in [&"hunt_trade",&"hunt_home"] and repel_hunt_pursuer(person, day):
		return
	if person.paid_guard and not person.guard_defending and person.task in [&"gather", &"deliver"]:
		var slot := daily_watch_slot(person)
		var duty := guard_duty(person, hour, slot)
		if duty != GuardDuty.REST:
			person.path.clear()
			person.path_index = 0
			person.task = &"idle"
			guard_orders(person, hour)
			return
		if person.path.is_empty():
			continue_guard_herb_job(person, hour, slot)
			return
	if person.home_city >= 0 and person.activity == MANUAL_SHOP_WALK:
		var city := person.home_city
		if office_holder(city, &"alchemist") == null or not market.can_buy(city, manual_offer(person, city), person.silver):
			person.path.clear()
			person.path_index = 0
			# Resume job hunting with enough time before the resident considers leaving town.
			person.last_income_at = maxf(person.last_income_at, now - SHIFT_COOLDOWN)
			person.activity = "Ищет работу"
	if not person.path.is_empty():
		if person.paid_guard and not person.guard_defending and person.task not in [&"gather", &"deliver"]:
			if refresh_guard_route(person, hour):
				return
		if person.home_city >= 0 and person.activity == "Идёт к статуе журавля":
			var seat := person.path[-1]
			if person.point.distance_squared_to(seat) <= 16.0 and not cultivation_seat_is_open(person, seat):
				cultivate_in_town(person, person.home_city)
		return
	var shift := SHIFT_TASKS.find(person.task)
	if shift >= 0:
		work_business_shift(person, shift)
		return
	match person.task:
		&"craft":
			finish_craft_order(person)
			return
		&"arrival":
			settle_arrival(person)
			return
		&"merchant":
			trade_at_shop(person)
			return
		&"gather", &"deliver":
			work_herb_job(person, day)
			return
		&"hunt_trade", &"hunt_home":
			deliver_hunt_goods(person)
			return
		&"forest_exile":
			Watch.in_forest(self, person)
			return
		&"ask_guard":
			Watch.ask(self, person)
			return
		&"settlement_wait":
			person.activity = "Ждёт свободного места в городе"
			return
		&"outlaw", &"raid", &"raid_retreat", &"duel":
			return
	if person.paid_guard:
		guard_orders(person, hour)
		return
	if person.home_city < 0:
		join_band(person)
		return
	if person.office in [&"alchemist", &"smith", &"tavern", &"lord", &"trader"]:
		return
	var city := person.home_city
	var vendor := office_holder(city, &"alchemist")
	if person.cultivation == null and vendor != null:
		var offer_id := manual_offer(person, city)
		if market.can_buy(city, offer_id, person.silver):
			var entrance := vendor.point + SHOP_COUNTER_OFFSET
			if person.point.distance_to(entrance) > SHOP_COUNTER_REACH:
				person.activity = MANUAL_SHOP_WALK
				route_to(person, entrance, city)
				return
			var offer := market.buy(city, offer_id, person.silver)
			if not offer.is_empty():
				person.silver -= offer.price
				person.begin_cultivation(offer.index)
				person.activity = "Изучил мануал"
				news_recorded.emit("%s — покупка мануала «%s» за %d серебра. Начало культивации." % [person.person_name, offer.name, offer.price], person, city)
				if person.memory.ferry == Resident.Memory.Ferry.HELPED:
					var medicine := market.buy(city, &"medicine_0", person.silver)
					if not medicine.is_empty():
						person.silver -= medicine.price
						person.medicines[0] += 1
						event_recorded.emit("%s купил лечебную пилюлю за %d серебра." % [person.person_name, medicine.price])
	if Independent.start(self, person, city, hour):
		return
	if Independent.independent(person) and now - person.last_income_at < 4.0 * DAY:
		cultivate_in_town(person, city)
		return
	if recruit_guard(person, city, hour):
		return
	if ties.goals.pursuing(person, ties.goals.STUDY) and person.cultivation!=null and now-person.last_income_at<DAY and hour<12:
		cultivate_in_town(person,city)
		return
	if start_herb_job(person, city):
		return
	if start_hunt(person):
		return
	if start_business_shift(person, city):
		return
	var unemployed := now - person.last_income_at
	if unemployed >= UNEMPLOYMENT_LIMIT:
		if day - person.migration_day >= MIGRATION_INTERVAL and migrate_for_work(person, day):
			return
		# Each 20 silver buys another day of searching, up to six extra days.
		var grace := mini(6, floori(person.silver / 20.0))
		if unemployed >= UNEMPLOYMENT_LIMIT + grace * DAY:
			leave_city(person)
			return
	if person.cultivation != null:
		cultivate_in_town(person, city)
	else:
		person.activity = "Ищет работу"
		spread_waiters(person, city)

func manual_offer(person: Resident, city: int) -> StringName:
	return &"manual_1" if city == 1 and market.can_buy(city, &"manual_1", person.silver) else &"manual_0"

func near_shop_entrance(point: Vector2, city: int) -> bool:
	for building in [ALCHEMISTS[city], SHIFT_BUILDINGS[city][1]]:
		if point.distance_squared_to(office_position(building) + SHOP_COUNTER_OFFSET) < 4.5 * 4.5:
			return true
	return false

func spread_waiters(person: Resident, city: int) -> void:
	if not near_shop_entrance(person.point, city):
		if city != 1 or not BLACK_PLAZA_APPROACH.has_point(person.point) \
				or nearby_bodies(person.point, Vector2(2.2, 2.2), person).size() < 3:
			return
	var angle := posmod(person.person_name.hash(), 12) * TAU / 12.0
	for radius: float in [5.0, 7.5, 10.0]:
		for slot in 12:
			var spot := person.point + Vector2.from_angle(angle + slot * TAU / 12.0) * radius
			if town.city_at(spot) != city or nearby_gate(spot).is_finite() or town.terrain_bonus(spot) > 0.0 or near_shop_entrance(spot, city):
				continue
			if town.arenas[city].grow(1.0).has_point(spot) or town.is_street(spot, 0.5):
				continue
			if not nearby_bodies(spot, Vector2(1.6, 1.6), person).is_empty() or not local_segment_clear(person.point, spot):
				continue
			var reserved := living.any(func(other: Resident) -> bool:
				return other != person and not other.path.is_empty() and other.path[-1].distance_squared_to(spot) < 2.25)
			if not reserved:
				set_route(person, PackedVector2Array([spot]))
				return

func collect_shop_tax(city: int, gross: int) -> int:
	var tax_units := gross * SHOP_TAX_PERCENT + shop_tax_remainder[city]
	@warning_ignore("integer_division")
	var tax := tax_units / 100
	shop_tax_remainder[city] = tax_units % 100
	treasuries[city] += tax
	shop_tax_total[city] += tax
	return tax

func tax_shop_sale(city: int, gross: int) -> void:
	var tax := collect_shop_tax(city, gross)
	market.funds[city] -= tax
	if tax > 0:
		event_recorded.emit("%s · налог с продажи алхимика +%d серебра в казну." % [Town.CITY_NAMES[city], tax])

func issue_craft_orders(day: int, speaker: Resident) -> void:
	if last_craft_day >= day:
		return
	last_craft_day = day
	for city in town.city_areas.size():
		if under_attack(city) or business_keeper(city, 1) == null:
			continue
		var workers: Array[Resident] = []
		for person in living:
			if person != speaker and person.managed and person.path.is_empty() and not person.admission.pending() \
					and free_for_trade(person, city):
				workers.append(person)
		workers.sort_custom(func(a: Resident, b: Resident) -> bool:
			return a.silver < b.silver if a.silver != b.silver else a.last_income_at < b.last_income_at)
		# Piecework is done locally. No queue at the trade counter.
		var quota := floori(capacity[city] / 3.0)
		for i in mini(quota, workers.size()):
			var worker := workers[i]
			worker.task = &"craft"
			worker.meditating = false
			worker.activity = CRAFT_ACTIVITIES[city]
			worker.shift_ends_at = now + DAY * 0.25
			schedule.book(worker)

func finish_craft_order(worker: Resident) -> void:
	if now < worker.shift_ends_at:
		return
	var city := worker.home_city
	worker.shift_ends_at = 0.0
	worker.task = &"idle"
	worker.activity = "Заказ отменён"
	if city < 0 or town.city_at(worker.point) != city or business_keeper(city, 1) == null:
		return
	# Buyers from outside the region pay the worker and the post separately.
	var cash := business_cash(city)
	cash[1] += CRAFT_COMMISSION - collect_shop_tax(city, CRAFT_COMMISSION)
	worker.silver += CRAFT_WAGE
	worker.last_income_at = now
	worker.daily_needs |= Resident.MEAL
	worker.activity = "Сдал заказ на вывоз · +%d серебра" % CRAFT_WAGE
	specialties.finish_order(self,worker)

func collect_business_revenue(city: int) -> void:
	var before := shop_tax_total[city]
	for index in SHIFT_TASKS.size():
		if business_keeper(city, index) == null:
			continue
		var gross := 0
		var need := Resident.MEAL if index == 0 else Resident.SUPPLIES
		for patron in living:
			if (patron.daily_needs & need) == 0 or patron.paid_guard or patron.task in BandTrade.TASKS:
				continue
			if patron.silver < maxi(LIVING_RESERVE, Finances.reserve(patron, market)) + SERVICE_PRICE:
				continue
			if town.city_at(patron.point) == city:
				patron.daily_needs &= ~need
				patron.silver -= SERVICE_PRICE
				gross += SERVICE_PRICE
		var net := gross - collect_shop_tax(city, gross)
		var cash := business_cash(city)
		cash[index] += net
	var tax := shop_tax_total[city] - before
	if tax > 0:
		event_recorded.emit("%s · налог с таверны и торгового поста +%d серебра. Казна %d." % [Town.CITY_NAMES[city], tax, treasuries[city]])

func business_cash(city: int) -> PackedInt32Array:
	return businesses[city]

func business_keeper(city: int, index: int) -> Resident:
	return trading_post_keeper(0) if city == 0 and index == 1 else office_holder(city, SHIFT_OFFICES[index])

func start_business_shift(person: Resident, city: int) -> bool:
	var cooldown := SHIFT_COOLDOWN
	if Finances.plans_early(person) and Finances.goal(person) == Market.Item.ICE_FOUNDATION and person.silver < market.price_at(Finances.CITY, Market.Item.ICE_FOUNDATION):
		cooldown = DAY * 0.25
	if now - person.last_income_at < cooldown:
		return false
	var cash := business_cash(city)
	for index in SHIFT_TASKS.size():
		var wage: int = SHIFT_WAGES[index]
		if cash[index] < wage or business_keeper(city, index) == null:
			continue
		var reserved: Array[Vector2] = []
		for worker in (_workers if _deciding else living):
			if worker.alive and worker.home_city == city and worker.task == SHIFT_TASKS[index]:
				reserved.append(worker.point if worker.path.is_empty() else worker.path[-1])
		var reserve := 3*Specialties.IMPORT_COST if index == 1 and Specialties.product(city) >= 0 else 0
		if reserved.size() >= SHIFT_SLOTS[index] or cash[index] < reserve + (reserved.size() + 1) * wage:
			continue
		var door: Vector2 = town.buildings[SHIFT_BUILDINGS[city][index]].foot
		for slot in SHIFT_SLOTS[index]:
			var spot := door + Vector2(1.7 * (slot % 4 - 1.5), 1.65 + floorf(slot / 4.0) * 1.55)
			if reserved.any(func(point: Vector2) -> bool: return point.distance_squared_to(spot) < 1.0):
				continue
			if not cultivation_seat_is_open(person, spot):
				continue
			person.task = SHIFT_TASKS[index]
			if _deciding and not _workers.has(person):
				_workers.append(person)
			var destination := "в таверну" if index == 0 else ("на торговый пост" if city == 0 else "на торговый двор")
			person.activity = "Идёт на смену " + destination
			person.shift_ends_at = 0.0
			route_to(person, spot, city)
			return true
	return false

func work_business_shift(person: Resident, index: int) -> void:
	var city := person.home_city
	if city < 0:
		person.shift_ends_at = 0.0
		person.task = &"idle"
		return
	var door: Vector2 = town.buildings[SHIFT_BUILDINGS[city][index]].foot
	if person.point.distance_squared_to(door) <= 25.0 and business_keeper(city, index) != null:
		if person.shift_ends_at == 0.0:
			person.shift_ends_at = now + DAY * 0.5
			schedule.book(person)
			var workplace := "в таверне" if index == 0 else ("на торговом посту" if city == 0 else "на торговом дворе")
			person.activity = "Работает " + workplace
			return
		if now < person.shift_ends_at:
			return
		var wage: int = SHIFT_WAGES[index]
		var cash := business_cash(city)
		if cash[index] >= wage:
			cash[index] -= wage
			if index == 1:
				specialties.produce(self,city)
			person.silver += wage
			person.last_income_at = now
			person.daily_needs |= Resident.MEAL
	person.shift_ends_at = 0.0
	person.task = &"idle"

func recruit_guard(person: Resident, city: int, hour: float) -> bool:
	if person.oath.enemy_of(city):
		return false
	if not person.office.is_empty() or not person.faction.is_empty() or office_holder(city, &"lord") == null:
		return false
	var count := guard_count(city)
	if treasuries[city] < GUARD_WAGE * (count + 2):
		return false
	var cultivator := person.cultivation != null
	var eligible := count < MIN_CITY_WATCH or person.role == "Бывший стражник" or (cultivator and all_people.find(person) % 5 < 3)
	if not eligible or count >= GUARD_LIMIT:
		return false
	person.paid_guard = true
	_watch_counts.clear()
	person.managed = true
	person.faction = StringName(Town.CITY_NAMES[city])
	person.office = &"guard"
	person.role = "Стражник"
	person.last_income_at = now
	person.path.clear()
	person.path_index = 0
	pay_guard(person, city)
	var city_name: String = Town.FROM_CITY[city]
	news_recorded.emit("%s — принят в стражу %s." % [person.person_name, city_name], person, city)
	guard_orders(person, hour)
	return true

func recall_city_guards(city: int) -> void:
	var hour := fposmod(now, DAY) * 24.0 / DAY
	for person in living:
		if person.home_city != city or person.role != "Бывший стражник" or person.task not in [&"idle", &""]:
			continue
		if person.rival == null and town.city_at(person.point) == city:
			recruit_guard(person, city, hour)
	if city != 0 or guard_count(city) >= MIN_CITY_WATCH:
		return
	for person in living:
		if person.home_city != city or person.managed or person.cultivation == null or person.task not in [&"idle", &""]:
			continue
		if person.rival == null and town.city_at(person.point) == city:
			if recruit_guard(person, city, hour) and guard_count(city) >= MIN_CITY_WATCH:
				return

func start_hunt(person: Resident) -> bool:
	if person.cultivation == null or now < person.hunt_until or preferred_trading_post(person) == null:
		return false
	var assigned := {}
	for resident in (_hunters if _deciding else living):
		if resident.alive and resident.task == &"hunt":
			assigned[resident.hunt_target] = true
	if assigned.size() >= HUNTER_LIMIT:
		return false
	var strength := person.strength() * HUNT_DAMAGE
	var resources := person.cultivation.qi + person.health()
	var beast: Wildlife.Beast = wildlife.hunt_target(person.point, HUNT_RADIUS, func(candidate: Wildlife.Beast) -> bool:
		var strikes := ceilf((candidate.hp + candidate.qi) / strength)
		return not assigned.has(candidate.id) and not candidate.berserk and town.city_at(candidate.point) < 0 \
			and resources >= candidate.attack() * (strikes + 3.0))
	if beast == null:
		return false
	person.task = &"hunt"
	if _deciding and not _hunters.has(person):
		_hunters.append(person)
	person.hunt_target = beast.id
	person.hunt_until = now + HUNT_TIMEOUT
	person.activity = "Выследил зверя · " + beast.display_name()
	person.meditating = false
	return true

func work_hunt(person: Resident, day: int) -> void:
	var beast: Wildlife.Beast = wildlife.visible_beast(person.hunt_target)
	if now >= person.hunt_until:
		finish_hunt(person)
		return
	if beast == null:
		var corpse := hunt_corpse(person.hunt_target)
		if corpse.is_empty():
			finish_hunt(person)
		elif person.point.distance_to(corpse.point) <= HUNT_LOOT_REACH:
			collect_hunt_loot(person)
			finish_hunt(person)
		elif not repel_hunt_pursuer(person, day):
			pursue(person, corpse.point)
		return
	if person.cultivation.qi + person.health() < beast.attack() * 3.0:
		finish_hunt(person)
		return
	if person.room >= 0 and not person.path.is_empty():
		return
	if repel_hunt_pursuer(person, day, beast.id):
		return
	if person.point.distance_to(beast.point) > npc_attack_reach(person, HUNT_REACH) or not local_segment_clear(person.point, beast.point):
		pursue(person, beast.point)
		return
	person.path.clear()
	person.moving = false
	person.activity = "Сражается со зверем"
	hunt_strike(person, beast, day)
	if beast.hp <= 0.0 and person.point.distance_to(beast.point) <= HUNT_LOOT_REACH:
		collect_hunt_loot(person)
		finish_hunt(person)

func repel_hunt_pursuer(person: Resident, day: int, ignore_id := -1) -> bool:
	var pursuer: Wildlife.Beast = wildlife.hunt_target(person.point, npc_attack_reach(person, HUNT_REACH), func(candidate: Wildlife.Beast) -> bool:
		return candidate.id != ignore_id and candidate.target == person and local_segment_clear(person.point, candidate.point))
	if pursuer == null:
		return false
	hunt_strike(person, pursuer, day)
	return true

func hunt_strike(person: Resident, beast: Wildlife.Beast, day: int) -> void:
	attack_target(person, beast, person.strength() * HUNT_DAMAGE, HUNT_REACH,
		func(damage: float, _from: Vector2) -> void:
			wildlife.strike_target(beast.kind, beast.id, damage, day, person), true)

func hunt_corpse(beast_id: int) -> Dictionary:
	for body in remains:
		if body.beast_id == beast_id and has_loot(body):
			return body
	return {}

func collect_hunt_loot(person: Resident) -> void:
	var loot := take_loot(person.point, HUNT_LOOT_REACH, person.hunt_target)
	if loot.is_empty():
		return
	credit_loot(person, loot)
	news_recorded.emit("%s — добыл трофеи на охоте (%s)." % [person.person_name, loot.name], person, person.home_city)

func finish_hunt(person: Resident) -> void:
	person.path.clear()
	person.path_index = 0
	person.hunt_target = -1
	person.hunt_until = now + DAY
	if campaigns.duty.has(person) and campaigns.duty[person].kind in ["core_hunt","forge_hunt"]:
		var g := campaigns.duty[person]
		g.success = person.beast_materials[BeastLoot.Item.CORE] > 0 if g.kind == "core_hunt" else (Workshops.fangs(person.beast_materials) + Workshops.hides(person.beast_materials) > 0)
		campaigns.recall(self,g,"return")
		return
	person.task = &"hunt_trade"
	person.activity = "Возвращается с охоты"

func trading_post_keeper(city := 0) -> Resident:
	for person in living:
		if person.home_city == city and person.is_trading_post_keeper():
			return person
	return null

func preferred_trading_post(person: Resident) -> Resident:
	var keeper := trading_post_keeper(person.home_city)
	for city in town.city_areas.size():
		if keeper == null:
			keeper = trading_post_keeper(city)
	return keeper

func craft_equipment(p: Resident) -> bool:
	var c := p.cultivation
	if c == null or p.task in [&"merchant",&"campaign",&"brew_shop",&"brew_pick"] or p.contract_city >= 0 or p.rival != null:
		return false
	for id in range(c.realm(),-1,-1):
		if c.gear.owned[id] > 0:
			break
		if prepare_forge(p,id):
			return attempt_forge(p,id)
	for id in Workshops.special_items(region_at(p.point)):
		if c.gear.owned[id] == 0 and prepare_forge(p,id):
			return attempt_forge(p,id)
	return false

func prepare_forge(p: Resident,id: int) -> bool:
	if not Workshops.ready_except_ore(region_at(p.point),p.cultivation,p.beast_materials,id):
		return false
	var kind: int = Cultivation.Equipment.STAGE[id]
	var missing: int = Workshops.ORE[id]-p.ore[kind]
	if missing <= 0:
		return true
	var side := Mines.home(p)
	if side < 0 or mines.stock[side][kind] < missing:
		return false
	var wallet := p.silver
	if side < Roster.CITY_COUNT:
		if town.city_at(p.point) != side or trading_post_keeper(side) == null:
			return false
	else:
		if p.merits == null or economy.books[side].closed or p.point.distance_to(Roster.court(side)) > 25.0:
			return false
		wallet = p.merits.balance
	if wallet < missing*mines.ask(side,kind):
		return false
	for i in missing:
		wallet -= mines.buy(side,kind,p.ore,wallet)
	if side < Roster.CITY_COUNT:
		p.silver = wallet
	else:
		p.merits.balance = wallet
	event_recorded.emit("%s берёт со склада для ковки · %s ×%d." % [p.person_name,Mines.NAMES[kind],missing])
	return true

func attempt_forge(p: Resident,id: int) -> bool:
	var name: String = Cultivation.Equipment.NAMES[id]
	if not Workshops.forge(region_at(p.point),p.cultivation,p.beast_materials,id,rng,p.ore):
		event_recorded.emit("%s · неудачная ковка «%s»." % [p.person_name,name])
		return false
	p.cultivation.gear.auto_equip(p.cultivation)
	event_recorded.emit("%s создаёт «%s»." % [p.person_name,name])
	return true

func buy_hunter_manual(p: Resident,keeper: Resident) -> void:
	var c := p.cultivation
	if c == null or c.manual_levels[Cultivation.HEAVENLY_FORGE] > 0 or p == keeper:
		return
	var book := Cultivation.HEAVENLY_FORGE if c.realm() >= Cultivation.CORE_REALM else Cultivation.FORGING
	var price: int = Cultivation.FORGE_PRICES[book]
	if c.manual_levels[book] > 0 or p.scrolls[book] > 0 or p.silver < price + 500:
		return
	p.silver -= price
	keeper.silver += price
	p.begin_cultivation(book)
	if not Sect.belongs(p) and Cultivation.MANUALS[c.active_manual].ceiling <= Cultivation.MANUALS[book].ceiling:
		c.select_manual(book)
	event_recorded.emit("%s покупает «%s» за %d серебра." % [p.person_name,Cultivation.MANUALS[book].name,price])

func deliver_hunt_goods(person: Resident) -> void:
	if person.task != &"hunt_home":
		craft_equipment(person)
	var keeper := preferred_trading_post(person)
	var has_trophies := Market.HUNT_PRICES.keys().any(func(item: int) -> bool: return person.beast_materials[item] > 0)
	if person.task != &"hunt_home" and keeper != null and has_trophies:
		person.activity = "Несёт шкуры и клыки на торговый пост"
		var counter := keeper.point + Vector2.DOWN * 3.0
		if person.point.distance_to(counter) > 2.5:
			route_between_cities(person, counter, keeper.home_city)
			return
		var keep := smithies.shop(self,keeper.home_city,person)
		var extra := Smithies.surplus(person.beast_materials,keep)
		person.task = &"hunt_home"
		var payout := 0
		for item in Market.HUNT_PRICES:
			smithies.offer_trophy(keeper.home_city,item,extra[item])
			payout += Market.sell_hunt_material(person.beast_materials, item, extra[item])
		person.silver += payout
		person.last_income_at = now
		person.daily_needs |= Resident.SUPPLIES
		buy_hunter_manual(person,keeper)
		if payout > 0:
			event_recorded.emit("%s — продал шкуры и клыки за %d серебра." % [person.person_name, payout])
		return
	var alchemist := office_holder(Market.CORE_PILL_CITY, &"alchemist")
	var cores := person.beast_materials[BeastLoot.Item.CORE]
	if alchemist != null and cores > 0:
		person.activity = "Несёт ядра зверей алхимику"
		var counter := alchemist.point + Vector2.DOWN * 3.0
		if person.point.distance_to(counter) > 2.5:
			route_between_cities(person, counter, Market.CORE_PILL_CITY)
			return
		market.receive_beast_cores(cores)
		person.beast_materials[BeastLoot.Item.CORE] = 0
		event_recorded.emit("%s — передал алхимику ядра зверей ×%d." % [person.person_name, cores])
		return
	var city := person.home_city
	if person.hunt_home.is_finite():
		if person.point.distance_to(person.hunt_home) > 0.15:
			var door: Vector2 = town.buildings[person.home_room].foot
			var outside := door + Vector2.DOWN
			if outside.distance_to(person.point) > 0.15:
				route_between_cities(person, outside, city)
			else:
				set_route(person, PackedVector2Array([door - Vector2.DOWN, person.hunt_home]))
			return
		person.hunt_home = Vector2.INF
	if city >= 0 and town.city_at(person.point) != city:
		route_between_cities(person, town.portals[city] + Vector2.DOWN * 4.0, city)
		return
	person.task = &"idle"

func route_between_cities(person: Resident, target: Vector2, dest_city: int) -> void:
	var origin := town.city_at(person.point)
	if origin < 0 or origin == dest_city:
		route_to(person, target, dest_city)
		return
	var path := barracks_exit(person.point, target)
	var start := person.point if path.is_empty() else path[-1]
	path.append_array(local_path(origin, start, town.portals[origin]))
	follow_intercity_road(person, path, origin, dest_city, target)

func follow_intercity_road(person: Resident, path: PackedVector2Array, origin: int, destination: int, target: Vector2) -> void:
	var road := merchant_route(person, origin, destination)
	path.append_array(road)
	path.append_array(local_path(destination, road[-1], target))
	set_route(person, path)

func guard_count(city: int) -> int:
	if _deciding and city >= 0 and city < CAPACITIES.size():
		if _watch_counts.is_empty():
			_watch_counts.resize(CAPACITIES.size())
			_watch_counts.fill(0)
			_watch_positions.clear()
			for guard in living:
				if guard.paid_guard and guard.home_city >= 0:
					_watch_positions[guard] = _watch_counts[guard.home_city]
					_watch_counts[guard.home_city] += 1
		return _watch_counts[city]
	var count := 0
	for person in living:
		if person.paid_guard and person.home_city == city:
			count += 1
	return count

func update_raid_alarms() -> void:
	for city in raid_alarm_gates.size():
		var gate_index := -1
		var raid_active := city==0 and border_response!=null and border_response.city_alert>now
		if raid_active:
			gate_index=town.gates[city].find(Town.NORTH_GATE)
		for band in bands:
			if band.raid_city != city:
				continue
			for attacker: Resident in band.members:
				if not attacker.alive:
					continue
				raid_active = true
				if gate_index < 0 and (town.city_at(attacker.point) == city or at_raid_approach(attacker.point, city)):
					petitions.report(city, band.name, last_day, true)
					gate_index = town.gates[city].find(gate_toward(city, attacker.point))
		if not raid_active:
			if raid_alarm_gates[city] >= 0:
				news_recorded.emit("Отбой · %s. Стража возвращается к службе." % Town.CITY_NAMES[city], null, city)
			raid_alarm_gates[city] = -1
		elif gate_index >= 0 and raid_alarm_gates[city] < 0 and guard_count(city) > 0:
			raid_alarm_gates[city] = gate_index
			var gate_name := "южным воротам" if gate_index == 0 else "северным воротам"
			news_recorded.emit("Тревога · %s. Стража, к %s!" % [Town.CITY_NAMES[city], gate_name], null, city)

func alarm_city_at(point: Vector2) -> int:
	var city_at_point := town.city_at(point)
	for city in raid_alarm_gates.size():
		if raid_alarm_gates[city] >= 0 and (city_at_point == city or at_raid_approach(point, city)):
			return city
	return -1

func defend_gate(person: Resident) -> bool:
	if not person.paid_guard or person.home_city < 0:
		end_guard_response(person)
		return false
	var city := person.home_city
	var alarm_index := raid_alarm_gates[city]
	var alarm := alarm_index >= 0
	var gate := town.gates[city][alarm_index] if alarm else gate_toward(city, person.point)
	var target: Resident
	if alarm or person.point.distance_to(gate) <= GUARD_WATCH_RADIUS:
		target = closest_wildlife_person(person.point, GUARD_WATCH_RADIUS * 1.5, func(candidate: Resident) -> bool:
			if candidate.oath.enemy_of(city) and town.city_at(candidate.point) == city:
				return true
			if candidate.role != "Бандит" and not candidate.oath.enemy_of(city):
				return false
			if alarm:
				return town.city_at(candidate.point) == city or at_raid_approach(candidate.point, city)
			return candidate.point.distance_squared_to(gate) <= GUARD_WATCH_RADIUS * GUARD_WATCH_RADIUS)
	if hero_oath.enemy_of(city) and person.point.distance_to(hero_body) <= GUARD_WATCH_RADIUS * 1.5 \
			and (hero_body.distance_to(gate) <= GUARD_WATCH_RADIUS or town.city_at(hero_body) == city):
		person.guard_defending = true
		person.meditating = false
		person.activity = "Преследует беглеца"
		if person.point.distance_to(hero_body) <= npc_attack_reach(person, BANDIT_REACH) and bandit_strike_clear(person.point, hero_body):
			person.path.clear()
			if now - person.strike_at >= GUARD_STRIKE_PERIOD:
				hero_hit.call(person, person.strength() * 0.30, BANDIT_REACH)
		else:
			pursue(person, hero_body)
		return true
	if target == null and not alarm:
		end_guard_response(person)
		return false
	if not person.guard_defending:
		person.path.clear()
		person.path_index = 0
		person.guard_defending = true
		person.managed = true
	person.meditating = false
	if target != null:
		person.activity = "Преследует беглеца" if target.oath.enemy_of(city) else "Отбивает нападение бандитов"
		if person.point.distance_to(target.point) <= npc_attack_reach(person, BANDIT_REACH) and bandit_strike_clear(person.point, target.point):
			person.path.clear()
			person.path_index = 0
			if now - person.strike_at >= GUARD_STRIKE_PERIOD:
				attack_target(person, target, person.strength() * 0.30, BANDIT_REACH,
					func(damage: float, from: Vector2) -> void:
						damage_person(target, damage, false, false, "атака стражника · " + person.person_name, from, null, person))
		else:
			pursue(person, target.point)
		return true
	person.activity = "Спешит к воротам по тревоге"
	var post := guard_post(person, city, gate)
	if post.is_finite() and person.point.distance_to(post) > 0.16:
		if person.path.is_empty() or person.path[-1].distance_to(post) > 0.16:
			route_to(person, post, city)
	elif not person.path.is_empty():
		person.path.clear()
		person.path_index = 0
	return true

func end_guard_response(person: Resident) -> void:
	if person.guard_defending:
		person.guard_defending = false
		person.path.clear()
		person.path_index = 0

func guard_orders(person: Resident, hour: float) -> void:
	var city := person.home_city
	var slot := daily_watch_slot(person)
	var duty := guard_duty(person, hour, slot)
	person.meditating = false
	if duty != GuardDuty.WATCH:
		use_owned_manual(person)
		if seek_core_manual(person) or start_goal_trip(person):
			return
	if duty == GuardDuty.WATCH:
		var order := -1
		if person.cultivation != null and (slot >= 4 or (slot == HOURLY_GUARD and guard_count(city) >= 4 and all_people.find(person) % 3 != 2)):
			order = wildlife.take_cleanup_order(city, 200.0)
		if order >= 0:
			person.den_order = order
			person.activity = "Зачищает логово по приказу лорда"
			route_to(person, wildlife.den_point(order), -1)
			return
		person.activity = "На страже у ворот"
		var post := guard_post(person, city, daily_watch_gate(city, slot), daily_watch_side(slot))
		if post.is_finite() and person.point.distance_to(post) > 0.16:
			route_to(person, post, city)
		elif post.is_finite():
			person.face_direction(-gate_inward(city, nearby_gate(post)))
	elif duty == GuardDuty.REST:
		person.activity = "Отдыхает"
		continue_guard_herb_job(person, hour, slot)
		if person.task == &"idle" and person.path.is_empty():
			spread_waiters(person, city)
	else:
		cultivate_on_guard_break(person, city, guard_practice_hours_left(person, hour, slot))

func use_owned_manual(person: Resident) -> void:
	var manual := Finances.alternative(person)
	if manual == Finances.NONE:
		return
	var c := person.cultivation
	if c.manual_levels[manual] == 0:
		if not c.learn_manual(manual):
			return
		person.scrolls[manual] -= 1
	c.select_manual(manual)
	event_recorded.emit("%s продолжает культивацию по технике «%s»." % [person.person_name, c.technique_name()])

func take_longevity(person: Resident) -> bool:
	var c := person.cultivation
	if not person.life.needs_pill(c) or person.task in BandTrade.TASKS or person.rival != null:
		return false
	for i: int in person.life.preference(c):
		var added := person.life.consume(i, c)
		if added > 0:
			event_recorded.emit("%s · %s · +%s жизни." % [person.person_name, Alchemy.LIFE_NAMES[i], Resident.Life.duration(added)])
			return true
	return false

func seek_cultivation_purchases(speaker: Resident) -> void:
	for person in living:
		if person == speaker or person.paid_guard or (person.cultivation != null and person.cultivation.breaking_through()) \
				or person.mountain_id >= 0 or person.admission.pending() or person.on_trip:
			continue
		if Sect.belongs(person):
			if person.office != &"disciple" or person.task != &"sect" or person.merits.task >= 0:
				continue
		elif person.home_city < 0 or not free_for_trade(person, person.home_city):
			continue
		use_owned_manual(person)
		if seek_core_manual(person):
			continue
		if person.cultivation != null and person.cultivation.ready_for_pill():
			check_cultivation_progress(person, person.cultivation.rank)
		start_goal_trip(person)

func start_goal_trip(person: Resident) -> bool:
	var item := Finances.purchase(person, market)
	if item == Finances.NONE:
		return false
	var seller := office_holder(Finances.seller_city(person, market, item), &"alchemist")
	if seller == null:
		return false
	# Stagger arrivals. Stock still belongs to the shop until a real purchase.
	for other in living:
		if other.task in SHOP_TRIPS and Finances.goal(other, market) == item:
			return false
	person.task = &"goal_shop"
	person.activity = "Идёт к алхимику за покупкой · " + Market.CATALOG[item].name
	person.path.clear()
	person.path_index = 0
	person.meditating = false
	visit_goal_shop(person)
	return true

func visit_goal_shop(person: Resident) -> void:
	var item := Finances.purchase(person, market)
	var city := Finances.seller_city(person, market, item)
	var seller := office_holder(city, &"alchemist")
	if seller != null and item != Finances.NONE:
		var counter := seller.point + SHOP_COUNTER_OFFSET
		if town.city_at(person.point) != city or person.point.distance_to(counter) > SHOP_COUNTER_REACH:
			if person.path.is_empty() or person.path[-1].distance_to(counter) > SHOP_COUNTER_REACH:
				route_between_cities(person, counter, city)
			return
		var offer := market.buy(city, Market.CATALOG[item].id, person.silver)
		if not offer.is_empty():
			person.silver -= offer.price
			if offer.kind == &"manual":
				person.cultivation.learn_manual(offer.index)
				person.cultivation.select_manual(offer.index)
				event_recorded.emit("%s — покупка мануала «%s» за %d серебра. Продолжает культивацию." % [person.person_name, offer.name, offer.price])
			elif offer.kind == &"longevity":
				person.life.goods[offer.index] += 1
				event_recorded.emit("%s купил «%s» за %d серебра." % [person.person_name, offer.name, offer.price])
				take_longevity(person)
			else:
				person.breakthrough_pills[offer.index] += 1
				event_recorded.emit("%s — купил «%s» за %d серебра." % [person.person_name, offer.name, offer.price])
	person.path.clear()
	person.path_index = 0
	person.task = &"goal_return"
	if Sect.belongs(person):
		person.activity = "Возвращается в секту от алхимика"
		route_to_sect(person)
	elif town.city_at(person.point) != person.home_city:
		person.activity = "Возвращается от алхимика в " + Town.DESTINATIONS[person.home_city]
		route_between_cities(person, town.portals[person.home_city] + Vector2.DOWN * 4.0, person.home_city)
	else:
		person.activity = "Закончил дела у алхимика"

func finish_goal_trip(person: Resident) -> void:
	if Sect.belongs(person):
		if person.point.distance_to(Town.SECT_COURT) > 8.0:
			route_to_sect(person)
			return
		person.task = &"sect"
	elif person.home_city >= 0:
		if town.city_at(person.point) != person.home_city:
			route_between_cities(person, town.portals[person.home_city] + Vector2.DOWN * 4.0, person.home_city)
			return
		end_trade_errand(person)
	else:
		end_trade_errand(person)
	if person.cultivation != null and person.cultivation.ready_for_pill():
		check_cultivation_progress(person, person.cultivation.rank)

func daily_watch_slot(person: Resident) -> int:
	var city := person.home_city
	if guard_count(city) < DAILY_GARRISON_MIN:
		return HOURLY_GUARD
	# Living residents keep their saved order. Alternating roster entries form teams.
	var roster_index := 0
	if _deciding and _watch_positions.has(person):
		roster_index = _watch_positions[person]
	else:
		for guard in living:
			if guard == person:
				break
			if guard.paid_guard and guard.home_city == city:
				roster_index += 1
	var day := int(now / DAY)
	if roster_index % 2 != day % 2:
		return GUARD_DAY_OFF
	@warning_ignore("integer_division")
	return roster_index / 2

func daily_watch_gate(city: int, slot: int) -> Vector2:
	if slot < 0:
		return Vector2.INF
	@warning_ignore("integer_division")
	return town.gates[city][(slot / 2) % town.gates[city].size()]

static func daily_watch_side(slot: int) -> float:
	return float(slot % 2) * 2.0 - 1.0 if slot >= 0 else 0.0

func guard_duty(person: Resident, hour: float, slot: int) -> GuardDuty:
	if slot >= 0:
		return GuardDuty.WATCH
	if slot == GUARD_DAY_OFF:
		if person.cultivation != null and hour >= DAILY_PRACTICE_START and hour < DAILY_PRACTICE_END:
			return GuardDuty.PRACTICE
		return GuardDuty.REST
	var shift_hour := guard_shift_hour(person, hour)
	if shift_hour < GUARD_WATCH_HOURS:
		return GuardDuty.WATCH
	return GuardDuty.PRACTICE if person.cultivation != null and shift_hour < GUARD_PRACTICE_END else GuardDuty.REST

func guard_practice_hours_left(person: Resident, hour: float, slot: int) -> float:
	return DAILY_PRACTICE_END - hour if slot == GUARD_DAY_OFF else GUARD_PRACTICE_END - guard_shift_hour(person, hour)

func continue_guard_herb_job(person: Resident, hour: float, slot: int) -> void:
	var hours_left := 24.0 - guard_shift_hour(person, hour)
	if slot == GUARD_DAY_OFF:
		var rest_end := DAILY_PRACTICE_START if person.cultivation != null and hour < DAILY_PRACTICE_START else 24.0
		hours_left = rest_end - hour
	# Save room for the return trip, gate detours and collection itself.
	var reach := maxf(0.0, hours_left * DAY / 24.0 - 2.0) * person.walking_speed() / 3.0
	if person.contract_city < 0:
		start_herb_job(person, person.home_city, reach)
		return
	var contract := market.active_job(person.contract_city, person.contract_kind)
	var seller := office_holder(person.contract_city, &"alchemist")
	if contract.is_empty() or seller == null:
		work_herb_job(person, int(now / DAY))
	elif can_run_herb_errand(person, seller, person.contract_city, contract.requirements, reach):
		person.task = &"gather"
		person.activity = "По заказу алхимика · " + Market.JOBS[person.contract_kind].name
		work_herb_job(person, int(now / DAY))
	else:
		person.task = &"idle"
		person.activity = "Отдыхает"

func guard_shift_hour(person: Resident, hour: float) -> float:
	return fposmod(hour - float(all_people.find(person) % 3) * 8.0, 24.0)

func refresh_guard_route(person: Resident, hour: float) -> bool:
	var slot := daily_watch_slot(person)
	var duty := guard_duty(person, hour, slot)
	match person.activity:
		"На страже у ворот":
			if duty == GuardDuty.WATCH and slot < 0:
				return false
			if duty == GuardDuty.WATCH:
				var gate := daily_watch_gate(person.home_city, slot)
				var offset := person.path[-1] - gate
				if nearby_gate(person.path[-1]) == gate and signf(offset.x) == daily_watch_side(slot):
					return false
		"Идёт к статуе журавля":
			if duty == GuardDuty.PRACTICE and guard_route_fits_break(person, guard_practice_hours_left(person, hour, slot)):
				return false
		GUARD_LOCAL_WALK:
			if duty == GuardDuty.PRACTICE:
				return false
		_:
			return false
	person.path.clear()
	person.path_index = 0
	guard_orders(person, hour)
	return true

func guard_break_travel_distance(person: Resident, hours_left: float) -> float:
	return maxf(0.0, hours_left * DAY / 24.0 - 1.5) * person.walking_speed()

func guard_route_fits_break(person: Resident, hours_left: float) -> bool:
	var distance := 0.0
	var from := person.point
	for index in range(person.path_index, person.path.size()):
		var point := person.path[index]
		distance += from.distance_to(point)
		from = point
	return distance <= guard_break_travel_distance(person, hours_left)

func cultivate_on_guard_break(person: Resident, city: int, hours_left: float) -> void:
	var returning_to_local_spot := person.activity in [GUARD_LOCAL_WALK, GUARD_LOCAL_PRACTICE]
	if not returning_to_local_spot and person.point.distance_to(town.statues[city]) <= guard_break_travel_distance(person, hours_left) + Town.STATUE_RADIUS:
		cultivate_in_town(person, city)
		if person.meditating or (not person.path.is_empty() and guard_route_fits_break(person, hours_left)):
			return
		person.path.clear()
		person.path_index = 0
	cultivate_near_guard_post(person, city)

func cultivate_near_guard_post(person: Resident, city: int) -> void:
	var gate := nearby_gate(person.point)
	var inside := town.city_at(person.point) == city
	if inside and not gate in town.gates[city]:
		if near_shop_entrance(person.point, city):
			person.activity = GUARD_LOCAL_WALK
			spread_waiters(person, city)
			return
		person.activity = GUARD_LOCAL_PRACTICE
		person.meditating = true
		return
	if not gate in town.gates[city]:
		gate = gate_toward(city, person.point)
	var inward := gate_inward(city, gate)
	var offset := person.point - gate
	var depth := offset.dot(inward)
	if inside and absf(offset.x) >= 5.2 and depth >= 1.5 and depth <= GATE_PASS_DEPTH:
		person.activity = GUARD_LOCAL_PRACTICE
		person.meditating = true
		return
	var side := -1.0 if offset.x < 0.0 else 1.0
	for lateral in [side * 6.4, side * 8.0, -side * 6.4]:
		# Use the strip along the wall, clear of the street leading away from the gate.
		var spot := gate + inward * 2.45 + Vector2(lateral, 0)
		if town.city_at(spot) != city or not cultivation_seat_is_open(person, spot):
			continue
		if town.blocks(spot, 0.22) or (inside and not local_segment_clear(person.point, spot)):
			continue
		person.activity = GUARD_LOCAL_WALK
		if inside:
			set_route(person, PackedVector2Array([spot]))
		else:
			route_to(person, spot, city)
		return
	person.activity = "Ищет место для медитации"

func guard_post(person: Resident, city: int, required_gate := Vector2.INF, required_side := 0.0) -> Vector2:
	var rows := GUARD_LIMIT if required_gate.is_finite() else 3
	var best := INF
	var chosen := Vector2.INF
	for row in rows:
		for gate in town.gates[city]:
			if required_gate.is_finite() and gate != required_gate:
				continue
			for side in [-1.0, 1.0]:
				if required_side != 0.0 and side != required_side:
					continue
				var point := gate + Vector2(side * Town.GUARD_POST_X, 0) + gate_inward(city, gate) * (Town.GUARD_POST_INSET + row * 1.14)
				var distance := person.point.distance_squared_to(point)
				if distance < 0.16 * 0.16:
					return point
				var score := sqrt(distance) + row * 2.0
				if score >= best or town.wall_at(point, 0.23) or town.blocks(point, 0.25):
					continue
				var occupied := living.any(func(other: Resident) -> bool:
					if other == person or not other.paid_guard or other.home_city != city:
						return false
					var assigned := other.activity == "На страже у ворот" or other.guard_defending
					return other.point.distance_squared_to(point) < 0.64 or (assigned and not other.path.is_empty() and other.path[-1].distance_squared_to(point) < 0.64))
				if not occupied:
					best = score
					chosen = point
		if required_gate.is_finite() and chosen.is_finite():
			return chosen
	return chosen

func can_buy_furnace(lord: Resident) -> bool:
	var city := lord.home_city
	var c := lord.cultivation
	if not lord.alive or lord.office != &"lord" or city < 0 or city >= town.city_areas.size() or lord.home_room < 0 or lord.home_room >= town.buildings.size():
		return false
	if c == null or c.rank < 21 or c.rank > 30 or c.injured or c.breaking_through() or Finances.owned_for_rank(lord, 31) >= 0:
		return false
	if office_holder(Alchemy.FURNACE_CITY, &"alchemist") == null or office_holder(city, &"lord") != lord:
		return false
	var reserve := FURNACE_RESERVE_DAYS * guard_count(city) * GUARD_WAGE
	return treasuries[city] >= Alchemy.price(Alchemy.FURNACE_OFFER) + reserve

func lord_longevity_order(lord: Resident) -> Dictionary:
	var city := lord.home_city
	var c := lord.cultivation
	if city < 0 or lord.office != &"lord" or not lord.life.needs_pill(c) or (c != null and (c.injured or c.breaking_through())):
		return {}
	if c != null and c.ready_for_pill() and Finances.goal(lord, market) < Market.LIFE_FIRST:
		return {}
	var reserve := FURNACE_RESERVE_DAYS * guard_count(city) * GUARD_WAGE
	for i: int in lord.life.preference(c):
		if lord.life.gain(i, c) == 0:
			continue
		var item := Market.LIFE_FIRST + i
		var destination := Finances.seller_city(lord, market, item)
		if destination < 0:
			continue
		var price := market.price_at(destination, item)
		if lord.silver >= price or treasuries[city] >= price + reserve:
			return {"item":item, "city":destination, "personal":lord.silver >= price}
	return {}

func start_lord_purchase(lord: Resident, longevity := false) -> void:
	lord.task = &"life_exit" if longevity else &"furnace_exit"
	lord.activity = "Отправляется за пилюлей долголетия" if longevity else "Отправляется в Нефритовый Журавль за мануалом «Печь небесной души»"
	if lord.room >= 0:
		var door: Vector2 = town.buildings[lord.room].foot
		set_route(lord, PackedVector2Array([door + Vector2.UP, door + Vector2.DOWN]))
	else:
		lord.path.clear()
		lord.path_index = 0
		lord.meditating = false
	event_recorded.emit("%s · %s" % [lord.person_name, lord.activity])

func advance_lord_purchase(lord: Resident) -> void:
	var city := lord.home_city
	if lord.office != &"lord" or city < 0 or city >= town.city_areas.size() or lord.home_room < 0 or lord.home_room >= town.buildings.size():
		end_trade_errand(lord)
		return
	var door: Vector2 = town.buildings[lord.home_room].foot
	if lord.task == &"furnace_home":
		if lord.point.distance_to(office_position(lord.home_room)) < 0.3:
			end_trade_errand(lord)
		elif lord.path.is_empty():
			if lord.point.distance_to(door + Vector2.DOWN) < 0.3:
				set_route(lord, PackedVector2Array([door + Vector2.UP, office_position(lord.home_room)]))
			else:
				route_between_cities(lord, door + Vector2.DOWN, city)
		return
	if lord.task == &"life_exit":
		if not lord.path.is_empty():
			return
		lord.task = &"life_shop"
	if lord.task == &"furnace_exit":
		if not lord.path.is_empty():
			return
		lord.task = &"furnace_shop"
	# The money stays available for city expenses until the lord reaches the counter.
	if lord.task == &"life_shop":
		var order := lord_longevity_order(lord)
		if not order.is_empty():
			var vendor := office_holder(order.city, &"alchemist")
			var counter := vendor.point + SHOP_COUNTER_OFFSET
			if town.city_at(lord.point) != order.city or lord.point.distance_to(counter) > SHOP_COUNTER_REACH:
				if lord.path.is_empty() or lord.path[-1].distance_to(counter) > SHOP_COUNTER_REACH:
					route_between_cities(lord, counter, order.city)
				return
			var sale := market.buy(order.city, Market.CATALOG[order.item].id, lord.silver if order.personal else treasuries[city])
			if not sale.is_empty():
				if order.personal:
					lord.silver -= sale.price
				else:
					treasuries[city] -= sale.price
				lord.life.goods[sale.index] += 1
				news_recorded.emit("%s купил «%s» за %d серебра %s." % [lord.person_name, sale.name, sale.price,
					"на свои деньги" if order.personal else "из городской казны"], lord, order.city)
				take_longevity(lord)
	elif can_buy_furnace(lord):
		var vendor := office_holder(Alchemy.FURNACE_CITY, &"alchemist")
		var counter := vendor.point + SHOP_COUNTER_OFFSET
		if town.city_at(lord.point) != Alchemy.FURNACE_CITY or lord.point.distance_to(counter) > SHOP_COUNTER_REACH:
			if lord.path.is_empty() or lord.path[-1].distance_to(counter) > SHOP_COUNTER_REACH:
				route_between_cities(lord, counter, Alchemy.FURNACE_CITY)
			return
		var price := market.sell_alchemy(Alchemy.FURNACE_CITY, Alchemy.FURNACE_OFFER, treasuries[city])
		if price > 0:
			treasuries[city] -= price
			lord.cultivation.learn_manual(Cultivation.SOUL_ALCHEMY)
			lord.cultivation.select_manual(Cultivation.SOUL_ALCHEMY)
			news_recorded.emit("%s покупает «Печь небесной души» за %d серебра из казны города %s." % [lord.person_name, price, Town.CITY_NAMES[city]], lord, Alchemy.FURNACE_CITY)
	else:
		event_recorded.emit("%s отменяет покупку «Печи небесной души»." % lord.person_name)
	lord.task = &"furnace_home"
	lord.activity = "Возвращается в резиденцию"
	route_between_cities(lord, door + Vector2.DOWN, city)

func seek_star_manuals(day: int, hour: float, speaker: Resident) -> void:
	for person in living:
		var c := person.cultivation
		if c == null or ((c.rank < 21 or c.rank > 40) and person.office != &"lord") or person == speaker or c.injured or c.breaking_through():
			continue
		if person.mountain_id >= 0 or person.last_star_day == day or person.last_mountain_day == day or person.rival != null or person.guard_defending or person.on_trip or person.admission.pending():
			continue
		if person.task not in [&"idle", &"", &"sect"] or person.den_order >= 0 or person.contract_city >= 0 or person.oath.serving():
			continue
		if Sect.belongs(person):
			if person.merits != null and person.merits.task >= 0:
				continue
		elif person.home_city < 0 or person.office not in [&"", &"lord", &"guard"] or town.city_at(person.point) != person.home_city:
			continue
		if person.paid_guard and (raid_alarm_gates[person.home_city] >= 0 or not person.meditating):
			continue
		if person.office == &"lord" and not lord_longevity_order(person).is_empty():
			start_lord_purchase(person, true)
			continue
		if c.rank < 21 or c.rank > 40:
			continue
		var goal := 41 if c.rank>=31 else 31
		if Finances.owned_for_rank(person, goal) >= 0:
			if c.rank == goal-1:
				use_owned_manual(person)
			continue
		if person.office == &"lord" and can_buy_furnace(person):
			start_lord_purchase(person)
			continue
		# A stable daily draw prevents more simulation ticks from increasing the chance.
		var draw := hash(Vector3i(person.person_name.hash(), day, manual_sites.star_seed))
		if posmod(draw, 100) >= ManualSites.search_chance(c.rank) or hour < 7.0 + posmod(draw >> 8, 24) * 0.25:
			continue
		# The search ends at midnight after the next day. Allow for detours.
		var id := -1
		var nearest := (2.0-hour/24.0)*DAY*person.walking_speed()*0.8
		for i in Mountains.FALLS.size():
			var distance := person.point.distance_to(Mountains.SPOTS[i])
			if manual_sites.searched[i]!=day and distance<nearest:
				nearest=distance
				id=i
		if id>=0:
			start_star_search(person, id, day)

func start_star_search(person: Resident, id: int, day: int) -> void:
	person.mountain_id = id
	person.last_star_day = day
	person.activity = ("Ищет северный мануал · " if person.cultivation.rank>=31 else "Ищет «Звёздную Душу» · ") + Town.RIDGE_NAMES[id]
	person.task = &"star_search"
	if person.room >= 0:
		var door: Vector2 = town.buildings[person.room].foot
		person.task = &"star_exit"
		set_route(person, PackedVector2Array([door + Vector2.UP, door + Vector2.DOWN]))
	else:
		route_to(person, Mountains.SPOTS[id], -1)
	event_recorded.emit("%s · %s" % [person.person_name, person.activity])

func return_from_search(person: Resident) -> void:
	if Sect.belongs(person):
		return_from_mountain(person)
		return
	person.task = &"star_return"
	person.activity = "Возвращается с поисков свитка"
	if person.home_room < 0:
		route_to(person, town.portals[person.home_city], person.home_city)
		return
	var door: Vector2 = town.buildings[person.home_room].foot
	route_to(person, door + Vector2.DOWN, person.home_city)
	if not person.path.is_empty() and person.path[-1] == door + Vector2.DOWN:
		person.path.append(door + Vector2.UP)
		person.path.append(office_position(person.home_room))

func try_star_find(person: Resident, id: int, day: int) -> bool:
	var found := manual_sites.find_book(id,day,person.cultivation.rank if person.cultivation!=null else 0)
	if found<0:
		return false
	person.begin_cultivation(found)
	person.cultivation.select_manual(found)
	if found in Cultivation.NORTHERN:
		person.receive_artifact(ManualSites.heirloom(found))
	news_recorded.emit("%s находит мануал «%s» у водопада · %s." % [person.person_name, Cultivation.MANUALS[found].name, Town.RIDGE_NAMES[id]], person, -1)
	return true

func advance_star_search(person: Resident, id: int, day: int) -> void:
	if person.task == &"star_return":
		if (person.home_room >= 0 and person.point.distance_to(office_position(person.home_room)) < 0.3) or \
				(person.home_room < 0 and town.city_at(person.point) == person.home_city and not inside_gate_passage(person.point)):
			person.mountain_id = -1
			end_trade_errand(person)
		elif person.path.is_empty():
			return_from_search(person)
		return
	if person.injury().severity != Cultivation.Injury.Severity.NONE or day > person.last_star_day + 1:
		return_from_search(person)
	elif person.task == &"star_exit" and person.path.is_empty():
		person.task = &"star_search"
		route_to(person, Mountains.SPOTS[id], -1)
	elif person.point.distance_to(Mountains.SPOTS[id]) <= 2.0:
		if not try_star_find(person, id, day):
			event_recorded.emit("%s · поиски звёздного свитка не принесли результата." % person.person_name)
		return_from_search(person)
	elif person.path.is_empty():
		return_from_search(person)

func seek_mountain(day: int, speaker: Resident) -> void:
	var id := (day - 1) % Mountains.DOORS.size()
	var dwelling := abodes.nearby(Mountains.CENTERS[id])
	var best := INF
	var visitor: Resident
	for person in living:
		if person.task in [&"star_exit", &"star_search", &"star_return"]:
			continue
		if person.last_star_day == day or (person.task == &"mountain_home" and person.last_star_day > person.last_mountain_day):
			continue
		if person.last_mountain_day == day or person.mountain_id == id:
			return
		if person == speaker or person.cultivation == null or person.cultivation.breaking_through() \
				or person.cultivation.injured or person.rival != null or person.mountain_id >= 0 \
				or person.pause > 0.0 or person.admission.pending() or person.on_trip \
				or (person.last_mountain_day >= 0 and day - person.last_mountain_day < 3):
			continue
		if Sect.belongs(person):
			if person.task != &"sect" or person.office != &"disciple" or person.merits.task >= 0:
				continue
		elif person.home_city < 0 or not free_for_trade(person, person.home_city) or person.home_room >= 0:
			continue
		var site:=expeditions.RIDGES.find(id)
		if expeditions.patrols.known(expeditions.patrols.side_of(person),site,day)>expeditions.patrols.strength(person.cultivation):
			continue
		var distance := person.point.distance_to(Mountains.DOORS[id])
		if not dwelling.is_empty() and dwelling.owner>=0 and all_people[dwelling.owner]==person:
			visitor=person
			break
		if person.known_caves & (1 << id):
			distance *= 0.75
		if distance < best:
			best = distance
			visitor = person
	if visitor == null:
		return
	start_mountain_visit(visitor, id, day)

func start_mountain_visit(visitor: Resident, id: int, day: int) -> void:
	var known := (visitor.known_caves & (1 << id)) != 0
	var spring := id < Mountains.FALLS.size() and (not known or mountain_days[id] <= day)
	var goal: Vector2 = Mountains.SPOTS[id] if spring else Mountains.DOORS[id]
	var original_task := visitor.task
	visitor.task = &"mountain_spring" if spring else &"mountain_door"
	route_to(visitor, goal, -1)
	if visitor.path.is_empty() or visitor.path[-1] != goal:
		visitor.task = original_task
		visitor.path.clear()
		return
	visitor.last_mountain_day = day
	visitor.mountain_id = id
	visitor.activity = "Идёт в " + Mountains.NAMES[id] if known else "Исследует склон · " + Town.RIDGE_NAMES[id]

func gather_spirit(person: Resident, spot: int, day: int) -> void:
	if Mountains.harvest(spot, person.spirit_herbs, mountain_days, day):
		event_recorded.emit("%s · сбор духовных трав · %s." % [person.person_name, Mountains.HERBS[Mountains.KINDS[spot]]])

func return_from_mountain(person: Resident) -> void:
	person.task = &"mountain_home"
	person.activity = "Возвращается с гор"
	if Sect.belongs(person):
		var path := PackedVector2Array()
		# From the northern cave the straight line crosses the sect hall.
		if person.point.y < Town.SECT_HALL.position.y:
			var side := Town.SECT_HALL.end.x + 3.0
			path.append(Vector2(side, Town.SECT_HALL.position.y - 3.0))
			path.append(Vector2(side, Town.SECT_COURT.y))
		path.append(Town.SECT_COURT + Vector2(3, 2))
		set_route(person, path)
	else:
		route_to(person, town.portals[person.home_city], person.home_city)

func advance_mountain(person: Resident, delta: float, day: int) -> void:
	var id := person.mountain_id
	if person.task in Mountains.INDOOR_TASKS:
		advance_in_cave(person, id, delta, day)
		return
	# Collision avoidance used to permit lateral steps into the ridge. Walk
	# out by the shortest free radius before asking the route graph for a path.
	if town.ridge_at(person.point,Town.RIDGE_ROUTE_MARGIN):
		for radius in [1.0,2.0,4.0,8.0,16.0,32.0]:
			for ray in 16:
				var clear:Vector2=person.point+Vector2.from_angle(ray*TAU/16)*radius
				if not town.route_crossed(clear,clear) and walkable_land.call(clear):
					var before:=person.point
					person.walk_toward(clear,delta,person.walking_speed())
					update_body_cell(person,before)
					person.reset_walk_recovery()
					return
		return
	move_person(person, delta)
	match person.task:
		&"spirit_hunt", &"vault_guard":
			expeditions.patrols.walk(self,person,day)
			return
		&"seek_cub", &"seek_vault", &"vault_home":
			expeditions.walk(self,person,day)
			return
		&"star_exit", &"star_search", &"star_return":
			advance_star_search(person, id, day)
			return
		&"mountain_spring":
			if person.point.distance_to(Mountains.SPOTS[id]) <= 2.0:
				gather_spirit(person, id, day)
				person.task = &"mountain_door"
				person.activity = "Ищет проход в скалах"
				set_route(person, PackedVector2Array([Mountains.DOORS[id]]))
		&"mountain_door":
			if person.point.distance_to(Mountains.DOORS[id]) <= 2.0:
				if not (person.known_caves & (1 << id)):
					person.known_caves |= 1 << id
					event_recorded.emit("%s · открыта пещера «%s»." % [person.person_name, Mountains.NAMES[id]])
				person.task = &"cave_plant" if mountain_days[id + Mountains.FALLS.size()] <= day else &"cave_lotus"
				person.activity = "Исследует " + Mountains.NAMES[id]
				person.pause = Mountains.PRACTICE_TIME
				var previous := person.point
				person.point = Mountains.CENTERS[id] + Mountains.ARRIVAL
				person.path.clear()
				person.path_index = 0
				person.reset_walk_recovery()
				update_body_cell(person, previous)
				return
		&"mountain_home":
			if (Sect.belongs(person) and person.point.distance_to(Town.SECT_COURT) <= 6.0) \
					or (person.home_city >= 0 and town.city_at(person.point) == person.home_city and not inside_gate_passage(person.point)):
				person.mountain_id = -1
				end_trade_errand(person)
				if Sect.belongs(person):
					person.task = &"sect"
					person.activity = "Вернулся в секту"
				return
	if person.path.is_empty():
		return_from_mountain(person)

# The floor is convex and sealed off from the surface navigation graph.
func advance_in_cave(person: Resident, id: int, delta: float, day: int) -> void:
	var center: Vector2 = Mountains.CENTERS[id]
	var target := center + Mountains.ARRIVAL
	if person.task == &"cave_plant":
		target = Mountains.SPOTS[id + Mountains.FALLS.size()]
	elif person.task == &"cave_lotus":
		var player: Dictionary = hero_status.call()
		target = center + Vector2(-1.35 if player.point.x >= center.x else 1.35, 0)
		if person.point.distance_to(center) <= Mountains.ALTAR_RADIUS and person.point.distance_to(player.point) >= 1.0:
			person.moving = false
			person.face_direction(Vector2.DOWN)
			person.activity = "Медитирует · " + Mountains.NAMES[id]
			person.meditating = true
			var practice := minf(person.pause, delta)
			if practice > 0.0:
				var book := manual_sites.take_cave(id, person.cultivation)
				if book >= 0:
					receive_found_manual(person, book, Mountains.NAMES[id])
				var gained := person.cultivation.lotus_insight(id)
				if gained > 0.0:
					event_recorded.emit("%s · озарение в пещере · +%.1f познания." % [person.person_name, gained])
			abodes.visit(self,person)
			person.practice(practice / DAY, town.terrain_bonus(person.point)+abodes.bonus_for(self,person))
			person.pause -= practice
			if person.pause <= 0.0:
				person.task = &"cave_exit"
			return
	person.meditating = false
	var previous := person.point
	person.walk_toward(target, delta, person.walking_speed())
	if person.task == &"cave_plant" and person.point.distance_to(target) <= 1.5:
		gather_spirit(person, id + Mountains.FALLS.size(), day)
		person.task = &"cave_lotus"
	elif person.task == &"cave_exit":
		person.activity = "Идёт к выходу"
		if person.point == target:
			person.point = Mountains.DOORS[id]
			return_from_mountain(person)
	update_body_cell(person, previous)

static func claims_seat(p: Resident, seat: Vector2) -> bool:
	return p.alive and p.activity == "Идёт к статуе журавля" and not p.path.is_empty() and p.path[-1].distance_squared_to(seat) < 0.01

func free_statue_seat(person: Resident, seat: Vector2) -> bool:
	if not _deciding:
		if not cultivation_seat_is_open(person, seat):
			return false
		for p in living:
			if p != person and claims_seat(p, seat):
				return false
		return true
	if not _seat_bodies.has(seat):
		_seat_bodies[seat] = nearby_bodies(seat, BODY_CLEARANCE)
	for p in _seat_bodies[seat]:
		if p != person and p.alive:
			return false
	if hero_body.is_finite() and ((hero_body - seat) / BODY_CLEARANCE).length_squared() < 1.0:
		return false
	if not _seat_claims.has(seat):
		var claims: Array[Resident] = []
		for p in _seats:
			if claims_seat(p, seat):
				claims.append(p)
		_seat_claims[seat] = claims
	for p in _seat_claims[seat]:
		if p != person and claims_seat(p, seat):
			return false
	return true

func cultivate_in_town(person: Resident, city: int) -> void:
	var seats := town.cultivation_seats(city)
	for candidate in seats:
		if person.point.distance_squared_to(candidate) <= 0.35 * 0.35:
			person.activity = person.practice_activity("Культивирует у журавля")
			person.meditating = true
			return
	var point := Vector2.INF
	var first := all_people.find(person)
	for slot in seats.size():
		var candidate := seats[posmod(first + slot, seats.size())]
		if free_statue_seat(person, candidate):
			point = candidate
			break
	if point.is_finite():
		person.activity = "Идёт к статуе журавля"
		if _deciding and not _seats.has(person):
			_seats.append(person)
		route_to(person, point, city)
		if _deciding and not _seat_claims[point].has(person):
			_seat_claims[point].append(person)
	else:
		person.activity = "Ждёт места у журавля"
		person.meditating = false
		person.path.clear()
		person.path_index = 0
		spread_waiters(person, city)
		if person.path.is_empty() and not near_shop_entrance(person.point, city) and person.training_ability() >= 0:
			person.activity = person.practice_activity(person.activity)
			person.meditating = true

func cultivation_seat_is_open(person: Resident, point: Vector2) -> bool:
	return nearby_bodies(point, BODY_CLEARANCE, person).is_empty() \
		and (not hero_body.is_finite() or ((hero_body - point) / BODY_CLEARANCE).length_squared() >= 1.0)

func start_herb_job(person: Resident, city: int, max_leg := INF) -> bool:
	var seller := office_holder(city, &"alchemist")
	if seller == null:
		return false
	var selected := -1
	var lowest := Market.HERB_LIMIT
	for kind in market.job_kinds(city):
		var herb := Market.HERB_JOBS.find(kind)
		var held := market.herb_stock[city][herb] + market.reserved_herbs(city, herb)
		var limit := Market.MAX_GATHERERS if held < 6 and herb != Market.CORE_LOTUS else 1
		if held >= lowest or market.job_count(city, kind) >= limit:
			continue
		var offer := market.job(city, kind)
		if offer.is_empty() or not can_run_herb_errand(person, seller, city, offer.requirements, max_leg):
			continue
		selected = kind
		lowest = held
	if selected < 0 or not market.accept_job(city, selected):
		return false

	person.contract_city = city
	person.contract_kind = selected
	person.last_income_at = now
	person.task = &"gather"
	person.activity = "По заказу алхимика · " + Market.JOBS[selected].name
	person.meditating = false
	work_herb_job(person, int(now / DAY))
	if person.task == &"gather" and person.memory.visits > 0:
		var city_name: String = Town.FROM_CITY[city]
		news_recorded.emit("%s отправился за травами для алхимика %s." % [person.person_name, city_name], person, city)
	return true

func can_run_herb_errand(person: Resident, seller: Resident, city: int, required: PackedInt32Array, reach: float) -> bool:
	if Market.has_herbs(person.herbs, required):
		return person.point.distance_squared_to(seller.point + Vector2.DOWN * 3.5) <= reach * reach
	return closest_order_plant(person, city, required, reach * reach) >= 0

func closest_order_plant(person: Resident, city: int, required: PackedInt32Array, max_distance_squared := INF) -> int:
	var best := max_distance_squared
	var chosen := -1
	for index in plants.size():
		var plant := plants[index]
		if not plant.ripe or plant.city != city or person.herbs[plant.kind] >= required[plant.kind]:
			continue
		var distance := person.point.distance_squared_to(plant.point)
		if distance < best:
			best = distance
			chosen = index
	return chosen

func work_herb_job(person: Resident, day: int) -> void:
	var city := person.contract_city
	var home := office_holder(city, &"alchemist")
	var job := market.active_job(city, person.contract_kind)
	if home == null or job.is_empty() or now - person.last_income_at >= JOB_TIMEOUT:
		market.cancel_job(city, person.contract_kind)
		person.contract_city = -1
		person.task = &"idle"
		return
	var required: PackedInt32Array = job.requirements
	if Market.has_herbs(person.herbs, required):
		var outside := home.point + Vector2(0, 3.5)
		if person.point.distance_to(outside) > 3.0:
			person.task = &"deliver"
			person.activity = "Несёт травы алхимику"
			route_to(person, outside, city)
			return
		var reward := market.deliver(city, person.herbs, person.contract_kind)
		if reward > 0:
			for i in required.size():
				person.herbs[i] -= required[i]
			person.silver += reward
			person.last_income_at = now
			person.daily_needs |= Resident.SUPPLIES
			person.contract_city = -1
			person.task = &"idle"
			if person.memory.visits > 0:
				news_recorded.emit("%s сдал травы алхимику и получил %d серебра." % [person.person_name, reward], person, city)
		return
	var chosen := closest_order_plant(person, city, required)
	if chosen >= 0:
		var plant := plants[chosen]
		if person.point.distance_squared_to(plant.point) <= 5.0:
			plant.ripe = false
			plant.ready_on = day + 4
			person.herbs[plant.kind] += 1
		else:
			route_to(person, plant.point, -1)

func sow_herbs(first: int, end: int) -> void:
	for city in range(first, end):
		var center := town.city_areas[city].get_center()
		var common := 0
		for attempt in 420:
			var point := (center + Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(51, 135)).snapped(Vector2.ONE)
			if town.city_at(point) >= 0 or town.is_street(point, 2.0) or not walkable_land.call(point):
				continue
			if plants.any(func(plant: Dictionary) -> bool: return point.distance_to(plant.point) < 4.0):
				continue
			if common < 42:
				plants.append({"city": city, "point": point, "kind": common % 3, "ripe": true, "ready_on": 0})
				common += 1
			elif city == 1 and attempt % 3 == 0:
				plants.append({"city": 1, "point": point, "kind": 3, "ripe": rng.randf() < 0.07, "ready_on": 1})
			if common >= 42 and (city == 0 or plants.size() >= 105):
				break

func collect_herb(origin: Vector2, reach: float) -> int:
	var best := reach * reach
	var chosen: Dictionary
	for plant in plants:
		var distance := origin.distance_squared_to(plant.point)
		if plant.ripe and distance <= best:
			best = distance
			chosen = plant
	if chosen.is_empty():
		return -1
	chosen.ripe = false
	chosen.ready_on = int(now / DAY) + 4
	return chosen.kind

func under_attack(city: int) -> bool:
	return bands.any(func(b: Dictionary) -> bool: return b.raid_city == city)

func recovering(city: int) -> bool:
	if under_attack(city):
		return false
	for band in bands:
		if band.get("last_target", -1) == city and now - band.last_raid < RECOVERY_TIME:
			return true
	# Also support towns already devastated in older saves.
	return population(city) < 10

func recruit_guard_for_recovery(person: Resident, city: int) -> bool:
	return guard_count(city) < MIN_CITY_WATCH and recruit_guard(person, city, fposmod(now, DAY) * 24.0 / DAY)

func job_openings(city: int) -> int:
	if under_attack(city) or population(city) >= capacity[city]:
		return 0
	var available := 0
	var guards := guard_count(city)
	if office_holder(city, &"lord") != null and treasuries[city] >= GUARD_WAGE * (guards + 2):
		available += maxi(0, MIN_CITY_WATCH - guards)
	var cash := business_cash(city)
	for index in SHIFT_TASKS.size():
		if business_keeper(city, index) == null:
			continue
		var slots := mini(SHIFT_SLOTS[index], floori(float(cash[index]) / SHIFT_WAGES[index]))
		for p in living:
			if p.home_city == city and p.task == SHIFT_TASKS[index]:
				slots -= 1
		available += maxi(0, slots)
	var incoming := 0
	for p in living:
		if p.task == &"arrival" and p.market_city == city:
			incoming += 1
	return maxi(0, mini(available, capacity[city] - population(city)) - incoming)

func migrate_for_work(person: Resident, day: int) -> bool:
	var best := -1
	var score := 0
	for city in town.city_areas.size():
		if city == person.home_city:
			continue
		var vacancies := job_openings(city)
		if vacancies > 0 and recovering(city):
			vacancies += 4
		if vacancies > score:
			best = city
			score = vacancies
	if best < 0:
		return false
	var origin := person.home_city
	person.migration_day = day
	person.market_city = best
	person.home_city = -1
	person.home_room = -1
	person.task = &"arrival"
	person.role = "Переселенец"
	person.meditating = false
	route_arrival(person)
	person.activity = "Ищет работу в другом городе · " + Town.CITY_NAMES[best]
	news_recorded.emit("%s уходит на заработки в %s." % [person.person_name, Town.DESTINATIONS[best]], person, origin)
	return true

func leave_city(person: Resident) -> void:
	var city := person.home_city if person.home_city >= 0 else person.market_city
	person.market_city = city
	person.home_city = -1
	person.meditating = false
	person.role = "Изгнанник"
	person.task = &"camp"
	person.activity = "Уходит в лес искать заработок"
	var camp := forest_camp(city)
	route_to(person, camp + Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(0.0, 4.0), -1)

func forest_camp(city: int) -> Vector2:
	return Watch.camp(city)

func join_band(person: Resident) -> void:
	var volunteer := person.task == &"band_seek"
	var recruiting := Vector2.INF
	for band in bands:
		if band.members.is_empty():
			continue
		var distance := person.point.distance_to(band.camp)
		var open: bool = band.raid_city < 0 and band.members.size() < BAND_LIMIT
		if volunteer and distance >= 14.0:
			if open and distance < 38.0 and distance < person.point.distance_to(recruiting):
				recruiting = band.camp
			continue
		if distance >= 80.0:
			continue
		if open and (volunteer or person.silver < 60):
			add_bandit(person, band)
			news_recorded.emit("%s принят в шайку «%s»." % [person.person_name, band.name], person, -1)
		elif volunteer:
			continue
		else:
			var taken := 0
			if band.raid_city < 0 and person.silver >= 60:
				taken = floori(person.silver / 3.0)
				person.silver -= taken
				share_silver(band.members, band.split_rule, taken)
			var result := "забрала %d серебра у путника" % taken if taken > 0 else "прогнала путника"
			news_recorded.emit("Шайка «%s» %s · %s." % [band.name, result, person.person_name], person, -1)
			person.role = "Странник"
			person.task = &"arrival"
			route_arrival(person)
		return
	var partner := closest_person(person.point, 14.0, func(candidate: Resident) -> bool:
		return candidate != person and candidate.task in [&"camp", &"band_seek"] and candidate.path.is_empty() and candidate.faction.is_empty())
	if partner == null:
		if recruiting.is_finite():
			person.activity = "Идёт к лагерю разбойников"
			set_route(person, PackedVector2Array([recruiting.move_toward(person.point, 6.0)]))
			return
		person.activity = "Ищет товарищей в лесу"
		return
	var name := "%s %s" % [BAND_ADJECTIVES[rng.randi_range(0, BAND_ADJECTIVES.size() - 1)], BAND_NOUNS[rng.randi_range(0, BAND_NOUNS.size() - 1)]]
	if bands.any(func(band: Dictionary) -> bool: return band.name == name):
		name += " %d" % (bands.size() + 1)
	var new_band := {"name": name, "camp": person.point, "members": [], "raid_city": -1, "last_raid": -DAY, "split_rule": rng.randi_range(0, 2)}
	bands.append(new_band)
	add_bandit(person, new_band)
	add_bandit(partner, new_band)

func add_bandit(person: Resident, band: Dictionary) -> void:
	band.members.append(person)
	person.faction = StringName(band.name)
	person.task = &"outlaw"
	person.activity = "Высматривает путников на дороге"
	person.role = "Бандит"

func act_for_bands() -> void:
	var player: Dictionary = hero_status.call()
	for band in bands:
		band.members = band.members.filter(func(person: Resident) -> bool: return person.alive)
		if band.members.is_empty():
			band.raid_city = -1
			continue
		if band.raid_city < 0 and band.get("watch",-1)>=last_day:
			for guard in band.members:
				if guard.rival==null:stay_at_bandit_camp(guard,band.camp,false)
			continue
		if band.raid_city < 0 and band.members.size() >= BANDIT_RAID_SIZE and now - band.last_raid >= 6.0 * DAY:
			var city := 0
			for candidate in town.portals.size():
				if band.camp.distance_to(town.portals[candidate]) < band.camp.distance_to(town.portals[city]):
					city = candidate
			if not under_attack(city) and can_raid(band.members, city):
				var goal := choose_raid_goal(band, city)
				if goal.is_empty():
					act_for_ambush(band, player)
					continue
				band.raid_goal = goal
				band.raid_city = city
				band.last_raid = now
				var action: String = {"tribute": "требует дань", "shop": "идёт грабить торговый двор", "treasury": "идёт за городской казной"}[goal]
				news_recorded.emit("Шайка «%s» начинает штурм · %s · %s." % [band.name, Town.CITY_NAMES[city], action], null, city)
				continue
		var city: int = band.raid_city
		if city < 0:
			act_for_ambush(band, player)
			continue
		var ready: Array = band.members.filter(bandit_ready)
		if raid_force(ready) <= raid_defense(city):
			news_recorded.emit("Шайка «%s» потеряла перевес и отступает. Цель штурма — %s." % [band.name, Town.CITY_NAMES[city]], null, city)
			end_raid(band)
			continue
		if now - band.last_raid > DAY or settle_raid(band, ready):
			end_raid(band)
			continue
		for person: Resident in band.members:
			if not person.alive or person.rival != null or (person.cultivation != null and person.cultivation.breaking_through()):
				continue
			if not bandit_ready(person):
				if person.task != &"raid_retreat":
					person.task = &"outlaw"
				stay_at_bandit_camp(person, band.camp, false)
				continue
			person.meditating = false
			act_for_raider(person, band, player)

func choose_raid_goal(band: Dictionary, city: int) -> String:
	var first := (RAID_GOALS.find(band.get("raid_goal", "shop")) + 1) % RAID_GOALS.size()
	for offset in RAID_GOALS.size():
		var goal: String = RAID_GOALS[(first + offset) % RAID_GOALS.size()]
		if goal == "shop":
			if business_keeper(city, 1) != null and business_cash(city)[1] >= 4:
				return goal
		elif treasuries[city] >= GUARD_WAGE * guard_count(city) + 10:
			return goal
	return ""

func raid_objective(city: int, goal: String) -> Vector2:
	var building: int = SHIFT_BUILDINGS[city][1] if goal == "shop" else LORD_HOUSES[city]
	return town.buildings[building].foot

func settle_raid(band: Dictionary, ready: Array) -> bool:
	var city: int = band.raid_city
	var goal: String = band.get("raid_goal", "treasury")
	if goal == "tribute":
		var present := 0
		for p: Resident in ready:
			if at_raid_approach(p.point, city) or town.city_at(p.point) == city:
				present += 1
		if present < BANDIT_AMBUSH_SIZE:
			return false
	else:
		var destination := raid_objective(city, goal)
		if not ready.any(func(p: Resident) -> bool:
			return town.city_at(p.point) == city and p.point.distance_to(destination) <= 3.0):
			return false
	var amount := 0
	var source := "дань"
	if goal == "shop":
		source = "торговый двор"
		var cash := business_cash(city)
		amount = mini(180, floori(cash[1] * 0.25))
		cash[1] -= amount
	else:
		var surplus := maxi(0, treasuries[city] - GUARD_WAGE * guard_count(city))
		if goal == "tribute":
			amount = mini(120, floori(surplus * 0.1))
		else:
			source = "казна"
			amount = mini(300, floori(surplus * 0.25))
		treasuries[city] -= amount
	share_silver(band.members, band.split_rule, amount)
	petitions.report(city, band.name, last_day, true)
	news_recorded.emit("%s · шайка «%s» отступает · %s · добыча %d серебра." % [Town.CITY_NAMES[city], band.name, source, amount], null, city)
	return true

func end_raid(band: Dictionary) -> void:
	band.last_target = band.raid_city
	band.raid_city = -1
	for person: Resident in band.members:
		person.task = &"raid_retreat"
		person.activity = "Отступает в лагерь"
		route_to(person, band.camp, -1)

func act_for_ambush(band: Dictionary, player: Dictionary) -> void:
	var hour := fposmod(now, DAY) * 24.0 / DAY
	var night := hour >= 21.0 or hour < 5.0
	var party: Array[Resident] = []
	var target: Resident
	var target_point := Vector2.INF
	if not night and band.members.size() >= BANDIT_AMBUSH_SIZE:
		var camp: Vector2 = band.camp
		if player.alive and player.cultivates and camp.distance_squared_to(player.point) < 38.0 * 38.0 and town.city_at(player.point) < 0 and band.members.any(func(p): return sees_hero(p,player)):
			party = ambush_party(band.members, player.point, player.get("combat_strength", 18.0), 1)
			if not party.is_empty():
				target_point = player.point
		if party.is_empty():
			target = closest_wildlife_person(camp, 38.0, func(candidate: Resident) -> bool:
				return candidate.task != &"camp" and candidate.task not in BandTrade.TASKS and not (candidate.task == &"arrival" and candidate.role == "Странник") \
					and candidate.faction != band.name and not candidate.merchant_robbed and town.city_at(candidate.point) < 0 \
					and (candidate.task == &"merchant" or candidate.cultivation != null) \
					and not ambush_against(band.members, candidate).is_empty())
			if target != null:
				target_point = target.point
				party = ambush_against(band.members, target)
	for person: Resident in band.members:
		if not person.alive or person.rival != null or (person.cultivation != null and person.cultivation.breaking_through()):
			continue
		if person not in party:
			stay_at_bandit_camp(person, band.camp, night)
			continue
		person.meditating = false
		if person.strike_at > now:
			continue
		person.activity = "Идёт на засаду с шайкой"
		if target != null:
			if target.alive:
				attack_person(person, target, band)
		elif person.point.distance_to(target_point) <= npc_attack_reach(person, BANDIT_REACH):
			person.path.clear()
			person.activity = "Ведёт бой"
			hero_hit.call(person, person.strength() * 0.30, BANDIT_REACH)
		else:
			pursue(person, target_point)

func ambush_against(members: Array, target: Resident) -> Array[Resident]:
	var opponents := 1
	var strength := combat_strength(target.strength(), target.cultivation, target.health())
	var partner: Resident = escorts.get(target) if target.task == &"merchant" else escorts.find_key(target)
	if partner != null and partner.alive and partner.point.distance_to(target.point) <= 5.0:
		opponents += 1
		strength += combat_strength(partner.strength(), partner.cultivation, partner.health())
	if not target.faction.is_empty():
		for ally in nearby_bodies(target.point, Vector2.ONE * 5.0, target):
			if ally.alive and ally.faction == target.faction and ally.point.distance_squared_to(target.point) < 25.0:
				opponents += 1
				if opponents * BANDIT_AMBUSH_SIZE > members.size():
					return []
				strength += combat_strength(ally.strength(), ally.cultivation, ally.health())
	return ambush_party(members, target.point, strength, opponents)

func ambush_party(members: Array, point: Vector2, strength: float, opponents: int) -> Array[Resident]:
	var party: Array[Resident] = []
	var force := 0.0
	for person: Resident in members:
		if person.point.distance_squared_to(point) > BANDIT_SUPPORT_RADIUS * BANDIT_SUPPORT_RADIUS \
				or not bandit_ready(person) or not bandit_strike_clear(person.point, point):
			continue
		party.append(person)
		force += combat_strength(person.strength(), person.cultivation, person.health())
	if party.size() < opponents * BANDIT_AMBUSH_SIZE or force < strength * BANDIT_ADVANTAGE:
		party.clear()
	return party

func bandit_ready(person: Resident) -> bool:
	if not person.alive or person.rival != null or person.task == &"raid_retreat":
		return false
	var cultivation := person.cultivation
	if cultivation == null:
		return person.health() >= 0.35 * Resident.MORTAL_MAX_HP
	return not cultivation.breaking_through() and cultivation.hp >= 0.35 * cultivation.max_hp() \
		and cultivation.qi >= 0.25 * cultivation.max_qi()

static func combat_strength(attack: float, cultivation: Cultivation, hp: float) -> float:
	var capacity := float(Resident.MORTAL_MAX_HP)
	if cultivation != null:
		hp += cultivation.qi
		capacity = cultivation.max_hp() + cultivation.max_qi()
	return attack * clampf(hp / capacity, 0.0, 1.0)

func stay_at_bandit_camp(person: Resident, camp: Vector2, night: bool) -> void:
	if person.strike_at > now:
		return
	if person.point.distance_squared_to(camp) > BANDIT_CAMP_RADIUS * BANDIT_CAMP_RADIUS:
		person.activity = "Отступает в лагерь" if person.task == &"raid_retreat" else "Возвращается в лагерь"
		pursue(person, camp)
		return
	if person.task == &"raid_retreat":
		person.task = &"outlaw"
	person.path.clear()
	person.path_index = 0
	person.moving = false
	person.meditating = false
	if now - maxf(person.hurt_at, person.strike_at) < 2.0:
		return
	if person.cultivation != null:
		use_owned_manual(person)
	else:
		for index in person.scrolls.size():
			if person.scrolls[index] > 0:
				person.scrolls[index] -= 1
				person.begin_cultivation(index)
				event_recorded.emit("%s — изучил добытый мануал «%s»." % [person.person_name, person.cultivation.technique_name()])
				break
	var cultivation := person.cultivation
	person.meditating = cultivation != null and (night or cultivation.qi < 0.5 * cultivation.max_qi())
	person.activity = "Культивирует в лагере" if person.meditating else "Высматривает путников на дороге"

func sees_hero(person: Resident,player: Dictionary) -> bool:
	var veil: int = player.get("veil",0)
	return veil<=0 or person.point.distance_to(player.point)<=3.2 or Abodes.Sense.detects(person.cultivation,person.point,player.point,veil)

func act_for_raider(person: Resident, band: Dictionary, player: Dictionary) -> void:
	var city: int = band.raid_city
	var inside := town.city_at(person.point) == city and not inside_gate_passage(person.point)
	var on_approach := at_raid_approach(person.point, city)
	var hero_city := town.city_at(player.point)
	var hero_outside: bool = hero_city < 0 and at_raid_approach(player.point, city)
	var separation := person.point.distance_to(Vector2(player.point))
	person.task = &"raid"
	if player.alive and (inside or on_approach) and (hero_city == city or hero_outside) and sees_hero(person,player):
		if separation <= npc_attack_reach(person, BANDIT_REACH) and bandit_strike_clear(person.point, player.point):
			hero_hit.call(person, person.strength() * 0.30, BANDIT_REACH)
			return
		if on_approach and not inside and hero_outside and separation < 9.0 and bandit_strike_clear(person.point, player.point):
			person.activity = "Преследует путника у ворот"
			pursue(person, player.point)
			return
	var target: Resident
	if inside:
		target = closest_person(person.point, 8.0, func(candidate: Resident) -> bool:
			return candidate.home_city == city and (candidate.paid_guard or candidate.office == &"lord") and candidate.faction != person.faction)
	elif on_approach:
		target = closest_person(person.point, npc_attack_reach(person, BANDIT_REACH), func(candidate: Resident) -> bool:
			return candidate.home_city == city and candidate.paid_guard and candidate.faction != person.faction \
				and bandit_strike_clear(person.point, candidate.point))
	if target != null:
		if person.strike_at <= now:
			attack_person(person, target, band)
		return
	if inside and player.alive and hero_city == city and separation < RAID_APPROACH_RADIUS:
		pursue(person, player.point)
		return
	var assault_point := raid_destination(person, city)
	var goal: String = band.get("raid_goal", "treasury")
	if inside and goal != "tribute":
		assault_point = raid_objective(city, goal)
	if person.point.distance_to(assault_point) > 0.3 and (person.path.is_empty() or person.path[-1].distance_to(assault_point) > 0.3):
		route_to(person, assault_point, city)
	person.activity = "Штурмует город"

func at_raid_approach(point: Vector2, city: int) -> bool:
	for gate in town.gates[city]:
		if point.distance_squared_to(gate) < RAID_APPROACH_RADIUS * RAID_APPROACH_RADIUS:
			return true
	return false

func bandit_strike_clear(from: Vector2, to: Vector2) -> bool:
	var bounds := Rect2(from, Vector2.ZERO).expand(to).grow(0.1)
	for city in town.city_areas:
		if not bounds.intersects(city, true):
			continue
		var steps := maxi(1, ceili(from.distance_to(to) / 0.22))
		for step in range(1, steps):
			if town.wall_at(from.lerp(to, float(step) / steps), 0.08):
				return false
		break
	return not town.ridge_crossed(from, to)

func raid_destination(person: Resident, city: int) -> Vector2:
	var slot := all_people.find(person) % 35
	var center: Vector2 = town.portals[city]
	var point := center + Vector2(0.7 + (slot % 7) * 1.28, 2.5 + floorf(slot / 7.0) * 1.34)
	return point if not town.blocks(point, 0.28) else nearest_walkable(city, point)

func inside_gate_passage(point: Vector2) -> bool:
	var gate := nearby_gate(point)
	return gate.is_finite() and absf(point.x - gate.x) < Town.GATE_WIDTH * 0.5 and absf(point.y - gate.y) < GATE_PASS_DEPTH

func pursue(person: Resident, target: Vector2) -> void:
	if person.path.is_empty() or (not inside_gate_passage(person.point) and person.path[-1].distance_squared_to(target) > PURSUIT_REPATH_DISTANCE * PURSUIT_REPATH_DISTANCE):
		route_to(person, target, town.city_at(target))

func can_raid(members: Array, city: int) -> bool:
	var ready := members.filter(bandit_ready)
	return ready.size() >= BANDIT_RAID_SIZE and raid_force(ready) >= raid_defense(city) * BANDIT_RAID_ADVANTAGE

func raid_force(ready: Array) -> float:
	var force := 0.0
	for person: Resident in ready:
		force += combat_strength(person.strength(), person.cultivation, person.health())
	return force

func raid_defense(city: int) -> float:
	var defense := 54.0
	for person in living:
		if person.home_city == city and (person.paid_guard or person.office == &"lord"):
			defense += combat_strength(person.strength(), person.cultivation, person.health())
	return defense

func attack_person(attacker: Resident, target: Resident, band: Dictionary) -> void:
	if attacker.point.distance_to(target.point) > npc_attack_reach(attacker, BANDIT_REACH) or not bandit_strike_clear(attacker.point, target.point):
		pursue(attacker, target.point)
		return
	attacker.path.clear()
	attacker.activity = "Ведёт бой"
	attack_target(attacker, target, attacker.strength() * 0.30, BANDIT_REACH,
		func(damage: float, from: Vector2) -> void:
			resolve_bandit_hit(attacker, target, band, damage, from))

func resolve_bandit_hit(attacker: Resident, target: Resident, band: Dictionary, damage: float, from: Vector2) -> void:
	# Other members may have started a strike before the carrier surrendered.
	if target.merchant_robbed or target.faction == band.name or same_faction(attacker, target):
		return
	if target.alive and band.raid_city < 0 and town.city_at(target.point) < 0:
		petitions.mark_road(band.name, target.point, last_day)
	var defender: Resident = campaigns.escort(self,target) if target.task == Campaigns.TASK else escorts.get(target)
	if defender != null and defender.alive and defender.point.distance_to(attacker.point) <= npc_attack_reach(defender, BANDIT_REACH) and bandit_strike_clear(defender.point, attacker.point):
		attack_target(defender, attacker, defender.strength() * 0.30, BANDIT_REACH,
			func(hit: float, source: Vector2) -> void:
				if not same_faction(attacker, defender):
					damage_person(attacker, hit, false, false, "охрана · " + defender.person_name, source, null, defender))
	var body := damage_person(target, damage, false, false, "нападение · " + attacker.person_name, from, null, attacker)
	if not body.is_empty():
		share_loot(body, band)
	elif target.alive and target.task == &"merchant" and (target.medicines[0] > 0 or Freight.cargo(target) > 0 or target.wares[0] + target.wares[1] > 0) and target.health() <= Resident.MORTAL_MAX_HP * MERCHANT_SURRENDER_HP:
		var members: Array = band.members.filter(func(person: Resident) -> bool: return person.alive)
		if members.is_empty():
			return
		var stolen := roundi(target.medicines[0] * MERCHANT_STOLEN_SHARE)
		target.medicines[0] -= stolen
		for herb in Freight.KINDS:
			var lost := roundi(target.herbs[herb] * MERCHANT_STOLEN_SHARE)
			target.herbs[herb] -= lost
			share_items(members, band.split_rule, "herbs", herb, lost)
		for kind in target.wares.size():
			var stolen_goods := roundi(target.wares[kind] * MERCHANT_STOLEN_SHARE)
			target.wares[kind] -= stolen_goods
			share_items(members,band.split_rule,"wares",kind,stolen_goods)
		target.merchant_robbed = true
		share_items(members, band.split_rule, "medicines", 0, stolen)
		news_recorded.emit("%s отдал шайке «%s» часть груза. Осталось пилюль · %d, трав · %d." % [target.person_name, band.name, target.medicines[0], Freight.cargo(target)], target, -1)
	elif attacker.alive and target.alive and target.point.distance_to(attacker.point) <= npc_attack_reach(target, BANDIT_REACH) \
			and bandit_strike_clear(target.point, attacker.point):
		attack_target(target, attacker, target.strength() * 0.15, BANDIT_REACH,
			func(counter_damage: float, source: Vector2) -> void:
				if not same_faction(attacker, target):
					damage_person(attacker, counter_damage, false, false, "ответный удар · " + target.person_name, source, target.merits, target))

static func same_faction(a: Resident, b: Resident) -> bool:
	return not a.faction.is_empty() and a.faction == b.faction

func share_silver(members: Array, rule: int, reward: int) -> void:
	var captain: Resident = members[0]
	if rule != 0 and members.size() > 1 and reward > 15:
		var leader_take := int(reward * (0.65 if rule == 1 else 0.45))
		captain.silver += leader_take
		reward -= leader_take
	@warning_ignore("integer_division")
	var each := reward / members.size()
	captain.silver += reward % members.size()
	for member: Resident in members:
		member.silver += each

func share_loot(body: Dictionary, band: Dictionary) -> void:
	var members: Array = band.members.filter(func(person: Resident) -> bool: return person.alive)
	if members.is_empty():
		return
	share_silver(members, band.split_rule, body.silver)
	for key in LOOT_STACKS:
		var stacks: PackedInt32Array = body[key]
		for index in stacks.size():
			share_items(members, band.split_rule, key, index, stacks[index])
		stacks.fill(0)
		body[key] = stacks
	body.silver = 0

func share_items(members: Array, rule: int, kind: String, index: int, amount: int) -> void:
	for _count in amount:
		var recipient: Resident = members[0] if rule == 1 else members[rng.randi_range(0, members.size() - 1)]
		store_item(recipient, kind, index)

func store_item(person: Resident, kind: String, index: int, amount := 1) -> void:
	match kind:
		"wares": person.wares[index] += amount
		"ore": person.ore[index] += amount
		"artifacts": person.receive_artifact(index,amount)
		"scrolls": person.scrolls[index] += amount
		"pills": person.breakthrough_pills[index] += amount
		"medicines": person.medicines[index] += amount
		"herbs": person.herbs[index] += amount
		"spirit_herbs": person.spirit_herbs[index] += amount
		"longevity": person.life.goods[index] += amount
		"beast_materials": person.beast_materials[index] += amount

func clear_den(person: Resident, day: int) -> void:
	var order := person.den_order
	var point: Vector2 = wildlife.den_point(order)
	if not point.is_finite():
		wildlife.release_cleanup(order)
		person.den_order = -1
		return
	var base_reach := 9.0
	var reach := npc_attack_reach(person, base_reach)
	var target: Dictionary = wildlife.cleanup_target(order, person.point, reach)
	if target.is_empty() or not bandit_strike_clear(person.point, target.point):
		if person.path.is_empty():
			route_to(person, point, -1)
		return
	var combat_target: Variant = target if target.type == "den" else wildlife.visible_beast(target.id)
	if combat_target == null:
		return
	if person.cultivation != null and npc_attack.is_valid():
		person.path.clear()
	attack_target(person, combat_target, person.strength() * HUNT_DAMAGE, base_reach,
		func(damage: float, _from: Vector2) -> void:
			wildlife.strike_target(target.type, target.id, damage, day,person), true)

func npc_attack_reach(person: Resident, base_reach: float) -> float:
	return Abilities.BASIC_ATTACK_RANGE if person.cultivation != null and npc_attack.is_valid() else base_reach

func attack_target(person: Resident, target: Variant, damage: float, reach: float, on_hit: Callable, ranged := false) -> void:
	if person.cultivation != null and npc_attack.is_valid():
		npc_attack.call(person, target, damage, reach, on_hit)
		return
	show_strike(person, target.point, ranged)
	on_hit.call(damage, person.point)

func show_strike(person: Resident, target: Vector2, ranged := false) -> void:
	person.show_strike(target, now)
	combat_visual.emit(person.point, target, &"pulse" if ranged else &"slash", 0.0)

static func wildlife_cell(point: Vector2) -> Vector2i:
	return Vector2i((point / WILDLIFE_CELL_SIZE).floor())

func closest_wildlife_person(point: Vector2, radius: float, eligible: Callable, allied_sect := &"") -> Resident:
	# Berserk beasts can pursue a cultivator anywhere in the region.
	if not is_finite(radius) or radius > WILDLIFE_CELL_SIZE * 3.0:
		return closest_person(point, radius, eligible)
	if radius <= 0.0 or not point.is_finite():
		return null
	# Build lazily, after the residents have moved, only on ticks with searches.
	if _wildlife_cells.is_empty():
		_allied_cells.clear()
		for person in living:
			var cell := wildlife_cell(person.point)
			if not _wildlife_cells.has(cell):
				_wildlife_cells[cell] = []
			_wildlife_cells[cell].append(person)
	var center := wildlife_cell(point)
	var span := ceili(radius / WILDLIFE_CELL_SIZE)
	var nearest: Resident
	var best := radius * radius
	for y in range(center.y - span, center.y + span + 1):
		for x in range(center.x - span, center.x + span + 1):
			var cell := Vector2i(x, y)
			if not _wildlife_cells.has(cell):
				continue
			# A courtyard often contains a hundred members of one school.
			# Cache only within this batch, before the next movement or intake.
			if _deciding and not allied_sect.is_empty():
				if not _allied_cells.has(cell):
					var team: StringName = _wildlife_cells[cell][0].faction
					for member: Resident in _wildlife_cells[cell]:
						if member.faction != team:
							team = &""
							break
					_allied_cells[cell] = team
				if _allied_cells[cell] == allied_sect:
					continue
			for person: Resident in _wildlife_cells[cell]:
				if not allied_sect.is_empty() and person.faction == allied_sect:
					continue
				var measure := person.point.distance_squared_to(point)
				if measure > best or not person.alive or person.task in Mountains.INDOOR_TASKS:
					continue
				# The original scan used a strict radius and preferred the first
				# living resident on ties, regardless of spatial cell order.
				if measure == best and (nearest == null or living.find(person) > living.find(nearest)):
					continue
				if eligible.call(person):
					best = measure
					nearest = person
	return nearest

func closest_person(point: Vector2, radius: float, eligible: Callable) -> Resident:
	var nearest: Resident
	var best := radius * radius
	for person in living:
		var measure := person.point.distance_squared_to(point)
		if person.alive and measure < best and person.task not in Mountains.INDOOR_TASKS and eligible.call(person):
			nearest = person
			best = measure
	return nearest

func damage_person(person: Resident, amount: float, wildlife_kill := false, nonlethal := false, cause := "", source := Vector2.INF, victor: Resident.Merits = null, killer: Resident = null, by_hero := false) -> Dictionary:
	if not person.alive or person.task in Mountains.INDOOR_TASKS:
		return {}
	if amount > 0.0:
		person.plan_at = 0.0
		transport.interrupt(self,person)
	if person.pending_practice > 0.0:
		settle_practice(person)
	person.pending_walk = 0.0
	var before := person.health()
	var limit := 1.0 if nonlethal else 0.0
	if not nonlethal and not abodes.owners.is_empty():
		amount=maxf(1,amount-abodes.shield(all_people.find(person),person.point,source))
	if person.cultivation == null:
		person.mortal_health = maxf(limit, person.mortal_health - amount)
	else:
		var damage := maxf(1.0, amount - person.cultivation.absorption())
		if npc_guard_hit.is_valid():
			damage = npc_guard_hit.call(person, damage)
		var losses := person.cultivation.take_qi_damage(damage, limit)
		if losses.x > 0.0:
			person.show_hit(source, now)
			combat_visual.emit(source, person.point, &"qi_impact", losses.x)
	var damage := before - person.health()
	if not nonlethal and (by_hero or killer!=null) and amount>0.0:
		ties.attacked(self,person.social_id,-1 if by_hero else killer.social_id,person.health()>0)
	if killer != null and factions.enemies(Factions.of(person), Factions.of(killer)):
		if Factions.of(killer) == Factions.CRIMSON and person.home_city >= 0 and \
				(person.paid_guard or town.city_areas[person.home_city].grow(20).has_point(person.point)):
			campaigns.alerts[person.home_city] = last_day + 7
	if damage > 0.0:
		person.show_hit(source, now)
		combat_visual.emit(source, person.point, &"impact", damage)
		if person.task == &"merchant" and not nonlethal and town.city_at(person.point) < 0:
			attack_sites[maxi(1,person.merchant_destination if person.merchant_destination > 0 else person.market_city)] = {"until": now + DAY * ROAD_WARNING_DAYS, "point": person.point}
	if person.health() > 0.0:
		if damage > 0.0 and not nonlethal:
			var maximum := Resident.MORTAL_MAX_HP if person.cultivation == null else person.cultivation.max_hp()
			person.injury().after_hit(person.health(), maximum)
		if damage > 0.0 and person.task == &"merchant" and person.cultivation == null:
			person.pause = MERCHANT_REST
			person.activity = "Перевязывает раны · рейс задержан"
		if damage > 0.0 and not nonlethal and person.cultivation != null and npc_escape.is_valid():
			npc_escape.call(person, before, source)
		return {}
	return finish_death(person, wildlife_kill, cause, victor, killer, by_hero)

func finish_death(person: Resident, wildlife_kill: bool, cause: String, victor: Resident.Merits, killer: Resident, by_hero: bool) -> Dictionary:
	if not person.alive:
		return {}
	expeditions.on_death(self,person)
	ties.death(self,person,killer,by_hero)
	specialties.release(self,person)
	guilds.on_death(self,person)
	person.life.death_day = last_day
	# Closing the workplace interrupts an active shift before its payday.
	# A replacement can offer a new one through the ordinary hiring rules.
	if person.office == &"tavern" or person.is_trading_post_keeper():
		var shift := SHIFT_TASKS[0 if person.office == &"tavern" else 1]
		for worker in living:
			if worker.task == shift and worker.home_city == person.home_city and worker.shift_ends_at > 0.0:
				worker.shift_ends_at = 0.0
				worker.task = &"idle"
	var assignment: Dictionary = campaigns.duty.get(person,{})
	var carried_goods := Campaigns.carries(assignment,all_people,person)
	transport.leave(person)
	person.alive = false
	if not person.wanted_by.is_empty():
		campaigns.Warrants.resolve(self,person,victor,killer,by_hero)
	campaigns.release(self,person)
	if person.office == &"alchemist":
		market.register_artisan(person.home_city, null)
	band_trade.on_death(self, person)
	if person.oath.bounty > 0 and not by_hero:
		if killer != null and killer.alive:
			killer.silver += person.oath.claim()
		else:
			treasuries[person.oath.city] += person.oath.claim()
	if victor != null:
		credit_expedition(victor, person)
	if person.merits != null and not person.merits.band.is_empty():
		if orders.postings.has(person.merits.band):
			var target := person.merits.band
			orders.postings[target].issued = now
			if person.merits.joint and orders.hero.band != target:
				var group := Orders.find_band(bands, target)
				var survivors := orders.participants(sect, target)
				if not survivors.is_empty() and raid_force(group.members) >= raid_force(survivors) * BANDIT_ADVANTAGE:
					recall_party(target)
					event_recorded.emit("После потери бойца отряд отступает · «%s»." % target)
		person.merits.cancel()
	petitions.death(person, all_people.find(person))
	news.carried.erase(all_people.find(person))
	person.meditating = false
	person.path.clear()
	person.route.clear()
	living.erase(person)
	remove_body(person)
	_watch_counts.clear()
	families.schemes.death(self,person,killer)
	if escorts.has(person):
		release_escort(person)
	elif person.task == &"escort":
		escorts.erase(escorts.find_key(person))
	var detail := "нападение зверя" if wildlife_kill else cause
	var message := "%s — гибель%s." % [person.person_name, " (%s)" % detail if not detail.is_empty() else ""]
	if cause == "старость":
		message = "%s — смерть от старости. Возраст · %s." % [person.person_name, Resident.Life.year_text(person.life.age(last_day))]
	news_recorded.emit(message, person, town.city_at(person.point))
	if person.contract_city >= 0:
		market.cancel_job(person.contract_city, person.contract_kind)
	if person.den_order >= 0:
		wildlife.release_cleanup(person.den_order)
	var pills := person.breakthrough_pills.duplicate()
	if person.cultivation != null:
		person.cultivation.cancel_breakthrough()
		for index in pills.size():
			pills[index] += person.cultivation.pills[index]
	var body := add_remains(person.point, person.person_name, person.silver, person.scrolls, pills, person.medicines, person.herbs, wildlife_kill)
	if person.task == &"merchant":
		person.medicines.fill(0)
		person.herbs.fill(0)
		person.silver = 0
	var uid:=person.uid if not person.uid.is_empty() else "crane/"+str(person.social_id)
	var key:=bodies.fallen(uid,person.person_name,person.cultivation,17,person.point,last_day,cause,person.role=="Бандит",
		families.hero_uid() if by_hero else (killer.uid if killer!=null else ""),families.hero_name if by_hero else (killer.person_name if killer!=null else ""),person.life.birth_day)
	if not key.is_empty():
		bodies.ground[key].guarded=bodies.ground[key].get("vacant",false) or expeditions.lives.guarded(body)
		bodies.ground[key].links=preload("res://yin_community.gd").crane_circle(self,person)
	body.rank = person.cultivation.rank if person.cultivation != null else 0
	body.technique = person.cultivation.technique_name() if person.cultivation != null else ""
	body.longevity = person.life.goods.duplicate()
	person.life.goods.fill(0)
	person.hidden_fruit = 0
	body.spirit_herbs = person.spirit_herbs.duplicate()
	person.spirit_herbs.fill(0)
	body.beast_materials = person.beast_materials.duplicate()
	person.beast_materials.fill(0)
	body.wares = person.wares.duplicate()
	person.wares.fill(0)
	body.ore = person.ore.duplicate()
	person.ore.fill(0)
	body.artifacts = person.artifacts.duplicate()
	person.artifacts.fill(0)
	if person.cultivation != null:
		person.cultivation.gear.reset_slots()
	var natural := cause in ["старость","исчерпан срок жизни при прорыве"]
	var named := abodes.bequeath(self,person,body,natural)
	var inherited := families.death(self,person,body,natural and not named)
	abodes.vacate(self,person,body,natural and not named and not inherited)
	if carried_goods:
		body.silver += assignment.cash
		for i in assignment.goods.size():
			body.medicines[i] += assignment.goods[i]
		for i in assignment.plants.size():
			body.herbs[i] += assignment.plants[i]
	return body

func add_remains(point: Vector2, name: String, silver: int, scrolls: PackedInt32Array,
		pills: PackedInt32Array, medicines: PackedInt32Array, herbs: PackedInt32Array, wildlife_kill := false) -> Dictionary:
	var body := {"wares":Specialties.empty(),"ore":Mines.empty(),"artifacts": Cultivation.Equipment.empty(), "point": point, "name": name, "silver": silver, "scrolls": scrolls.duplicate(),
		"pills": pills.duplicate(), "medicines": medicines.duplicate(), "herbs": herbs.duplicate(),
		"beast_materials": BeastLoot.empty(), "spirit_herbs": Mountains.empty_stock(), "longevity": PackedInt32Array([0,0,0,0,0]),
		"bag": false, "decays_at": now + CORPSE_DAYS * DAY, "wildlife_kill": wildlife_kill,
		"rank": -1, "technique": "", "species": "", "beast_id": -1}
	body.scrolls.resize(Cultivation.MANUALS.size())
	body.pills.resize(Cultivation.PILLS.size())
	body.medicines.resize(Market.MEDICINE_NAMES.size())
	remains.append(body)
	return body

func receive_found_manual(person: Resident, book: int, place: String) -> void:
	var c := person.cultivation
	if book in Cultivation.CRAFT_BOOKS and (c == null or c.manual_levels[book] == 0):
		person.begin_cultivation(book)
		if not Sect.belongs(person) and (c == null or c.active_manual < 0 or Cultivation.MANUALS[c.active_manual].ceiling <= Cultivation.MANUALS[book].ceiling):
			person.cultivation.select_manual(book)
	elif not Sect.belongs(person) and (c == null or c.active_manual < 0 or Cultivation.MANUALS[c.active_manual].ceiling < Cultivation.MANUALS[book].ceiling) and (c == null or c.manual_levels[book] == 0):
		person.begin_cultivation(book)
		person.cultivation.select_manual(book)
	else:
		person.scrolls[book] += 1
	event_recorded.emit("%s · %s · найден мануал «%s»." % [person.person_name, place, Cultivation.MANUALS[book].name])

func collect_nearby_loot(speaker: Resident) -> void:
	var day := int(now / DAY)
	for i in grove.points.size():
		if grove.ready[i] > day:
			continue
		var finder := closest_loot_collector(grove.points[i], speaker)
		if finder != null and (finder.task != Campaigns.TASK or i != Grove.TREE):
			harvest_longevity(finder, i)
	for id in manual_sites.searched.size():
		if manual_sites.searched[id] >= day:
			continue
		var passerby := closest_loot_collector(Mountains.SPOTS[id], speaker, true)
		if passerby != null:
			try_star_find(passerby, id, day)
	for i in manual_sites.points.size():
		if manual_sites.books[i] < 0:
			continue
		var finder := closest_loot_collector(manual_sites.points[i], speaker)
		if finder != null:
			var book := manual_sites.take(i)
			receive_found_manual(finder, book, "погибший ученик")
			var item := Cultivation.Equipment.find_at(i,manual_sites.star_seed)
			finder.receive_artifact(item)
			event_recorded.emit("%s находит «%s» у погибшего ученика." % [finder.person_name,Cultivation.Equipment.NAMES[item]])
			if finder.cultivation != null:
				finder.cultivation.alchemy.learn(ManualSites.recipe_for(i, book))
	if remains.is_empty():
		return
	var active_hunts := {}
	for person in living:
		if person.task in [&"hunt",Campaigns.TASK] and person.hunt_target >= 0:
			active_hunts[person.hunt_target] = true
	for index in range(remains.size() - 1, -1, -1):
		var body := remains[index]
		if active_hunts.has(body.beast_id) or not has_loot(body):
			continue
		var collector := closest_loot_collector(body.point, speaker)
		if collector == null:
			continue
		var loot := take_remains_loot(index)
		var message := "%s — подобрал добычу «%s»" % [collector.person_name, loot.name]
		if loot.silver > 0:
			message += " · %d серебра" % loot.silver
		var shared := false
		if collector.role == "Бандит":
			for band in bands:
				if band.name == collector.faction and collector in band.members:
					share_loot(loot, band)
					message += " · разделено с шайкой"
					shared = true
					break
		if not shared:
			credit_loot(collector, loot)
		event_recorded.emit(message + ".")

func harvest_longevity(finder: Resident, i: int) -> bool:
	if i < 0 or i >= grove.points.size() or finder.point.distance_to(grove.points[i]) > LOOT_REACH or not loot_reachable(finder.point, grove.points[i]):
		return false
	if i == Grove.TREE and not Post.can_pick(self, Factions.of(finder)):
		return false
	if not grove.harvest(i, finder.life.goods, last_day):
		return false
	news_recorded.emit("%s · находка в лесу · %s." % [finder.person_name, Grove.name_for(i)], finder, -1)
	return true

func closest_loot_collector(point: Vector2, speaker: Resident, at_waterfall := false) -> Resident:
	var best := LOOT_REACH * LOOT_REACH
	var collector: Resident
	for person in nearby_bodies(point, Vector2.ONE * LOOT_REACH):
		# Dedicated seekers resolve their own arrival. Passersby need no prior training.
		if at_waterfall:
			if person.task == &"star_search":
				continue
			if person.cultivation!=null and person.cultivation.rank>=31:
				if Finances.owned_for_rank(person,41)>=0:
					continue
			elif person.scrolls[Cultivation.STAR]>0 or (person.cultivation!=null and person.cultivation.manual_levels[Cultivation.STAR]>0):
				continue
		if person == speaker or person.meditating or person.guard_defending or person.rival != null or person.task in [&"duel", &"hunt"]:
			continue
		if now - maxf(person.strike_at, person.hurt_at) < LOOT_COMBAT_DELAY or (person.cultivation != null and person.cultivation.breaking_through()):
			continue
		var distance := person.point.distance_squared_to(point)
		if distance <= best and loot_reachable(person.point, point):
			best = distance
			collector = person
	return collector

func loot_reachable(from: Vector2, to: Vector2) -> bool:
	var building := town.building_at(from, 0.0)
	if building < 0 or town.building_at(to, 0.0) != building:
		return local_segment_clear(from, to) and not town.ridge_crossed(from, to, 0.0)
	var interior := interiors[building]
	if interior == null:
		return false
	var samples := maxi(1, ceili(from.distance_to(to) / 0.28))
	for index in range(1, samples + 1):
		if not interior.can_walk(from.lerp(to, float(index) / samples), 0.0):
			return false
	return true

func credit_loot(person: Resident, loot: Dictionary) -> void:
	if loot.silver > 0:
		person.silver += loot.silver
		person.last_income_at = now
	for key in LOOT_STACKS:
		var stack: PackedInt32Array = loot[key]
		for index in stack.size():
			if stack[index] > 0:
				store_item(person, key, index, stack[index])
	if loot.longevity[4] > 0:
		news_recorded.emit("%s подобрал плод долголетия · %s." % [person.person_name,loot.name],person,-1)

func take_loot(point: Vector2, reach: float, beast_id := -1) -> Dictionary:
	var best := reach * reach
	var index := -1
	for i in remains.size():
		if beast_id >= 0 and remains[i].beast_id != beast_id:
			continue
		var measure := point.distance_squared_to(remains[i].point)
		if measure <= best and has_loot(remains[i]):
			index = i
			best = measure
	return take_remains_loot(index) if index >= 0 else {}

func take_remains_loot(index: int) -> Dictionary:
	var loot := remains[index].duplicate()
	if loot.bag:
		remains.remove_at(index)
	else:
		var body := remains[index]
		body.silver = 0
		for key in LOOT_STACKS:
			var empty: PackedInt32Array = body[key].duplicate()
			empty.fill(0)
			body[key] = empty
	return loot

func has_loot(body: Dictionary) -> bool:
	if expeditions.lives.guarded(body):
		return false
	if body.silver > 0:
		return true
	for key in LOOT_STACKS:
		for count in body[key]:
			if count > 0:
				return true
	return false

func markers(bounds: Rect2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in Mines.POINTS.size():
		if bounds.grow(4).has_point(Mines.POINTS[i]):
			result.append({"type":"mine","point":Mines.POINTS[i],"label":mines.title(i),"color":Mines.TINT[Mines.grade(i,50)],"kind":i,"left":mines.remaining[i]})
	grove.markers(bounds, last_day, result, Post.owner(self), Post.contested(self))
	for plant in plants:
		if plant.ripe and bounds.has_point(plant.point):
			result.append({"point": plant.point, "type": "herb", "label": Market.HERB_NAMES[plant.kind],
				"kind": plant.kind, "color": TWIG_COLORS[plant.kind]})
	for body in remains:
		if bounds.has_point(body.point):
			result.append({"point": body.point, "type": "loot" if body.bag else "corpse",
				"label": "Мешочек с добычей" if body.bag else body.name, "color": Color("cda76b"),
				"rank": body.rank, "technique": body.technique, "species": body.species, "lootable": has_loot(body)})
	for band in bands:
		if not band.members.is_empty() and bounds.has_point(band.camp):
			result.append({"point": band.camp, "type": "camp", "label": band.name, "color": Color("f49e79")})
	return result

func build_navigation(area: Rect2) -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	var start := Vector2i((area.position / 2.0).floor()) - Vector2i(3, 3)
	var end := Vector2i((area.end / 2.0).ceil()) + Vector2i(3, 3)
	grid.region = Rect2i(start, end - start + Vector2i.ONE)
	grid.cell_size = Vector2(2, 2)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for y in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var id := Vector2i(x, y)
			var sample := Vector2(id) * 2.0
			grid.set_point_solid(id, town.wall_at(sample, 0.67) or town.blocks(sample, 0.67) or town.statue_base_at(sample, 0.67))
	return grid

func nearest_cell(city: int, point: Vector2) -> Vector2i:
	var grid := navigation[city]
	var center := Vector2i((point / 2.0).round())
	var best := INF
	var candidate := center
	for y in range(-3, 4):
		for x in range(-3, 4):
			var id := center + Vector2i(x, y)
			if grid.region.has_point(id) and not grid.is_point_solid(id):
				var distance := (Vector2(id) * 2.0).distance_squared_to(point)
				if distance < best:
					candidate = id
					best = distance
	return candidate

func nearest_walkable(city: int, point: Vector2) -> Vector2:
	return Vector2(nearest_cell(city, point)) * 2.0

func gate_toward(city: int, destination: Vector2) -> Vector2:
	var selected := Vector2.INF
	var best := INF
	for gate: Vector2 in town.gates[city]:
		var measure := gate.distance_squared_to(destination)
		if measure < best:
			best = measure
			selected = gate
	return selected

func gate_inward(city: int, gate: Vector2) -> Vector2:
	return Vector2(0, signf(town.city_areas[city].get_center().y - gate.y))

func gate_lane(person: Resident, city: int, gate: Vector2, entering: bool) -> Vector2:
	var right := -gate_inward(city, gate).y
	var offset := lerpf(GATE_LANE_INNER, GATE_LANE_OUTER, posmod(all_people.find(person), 3) / 2.0)
	return gate + Vector2(right * offset * (1.0 if entering else -1.0), 0)

func merchant_route(person: Resident, origin: int, destination := -1) -> PackedVector2Array:
	if destination < 0:
		destination = maxi(1, person.market_city) if origin == 0 else 0
	var route := town.road(origin, destination)
	var waypoints := PackedVector2Array()
	for point in route:
		var at_gate := false
		for city in town.gates.size():
			if point in town.gates[city]:
				var entering := origin != city
				var lane := gate_lane(person, city, point, entering)
				var ahead := gate_inward(city, point) * (GATE_PASS_DEPTH if entering else -GATE_PASS_DEPTH)
				waypoints.append_array(PackedVector2Array([lane - ahead, lane, lane + ahead]))
				at_gate = true
				break
		if not at_gate:
			waypoints.append(point)
	return waypoints

func update_legacy_gate_routes() -> void:
	spread_legacy_gate_crowds()
	for person in living:
		if not person.managed or person.path.is_empty():
			continue
		if person.task == &"merchant":
			var destination := town.city_at(person.path[-1])
			if destination < 0:
				continue
			var origin := maxi(1, person.market_city) if destination == 0 else 0
			var new_route := merchant_route(person, origin, destination)
			var route_index := 0
			for index in new_route.size():
				if person.point.distance_squared_to(new_route[index]) < person.point.distance_squared_to(new_route[route_index]):
					route_index = index
			person.path = new_route.slice(route_index)
			person.path_index = 0
		elif person.task == &"arrival":
			route_arrival(person)
		else:
			for point in person.path.slice(person.path_index):
				if town.gates.any(func(gates: PackedVector2Array) -> bool: return point in gates):
					var target := person.path[-1]
					route_to(person, target, town.city_at(target))
					break

func spread_legacy_gate_crowds() -> void:
	for person in living:
		if person.paid_guard and not person.managed and person.role == "Стражник":
			var gate := nearby_gate(person.point)
			if gate.is_finite() and absf(person.point.x - gate.x) > 0.5:
				person.point.x = gate.x + signf(person.point.x - gate.x) * Town.GUARD_POST_X
				person.point.y = gate.y + signf(person.point.y - gate.y) * Town.GUARD_POST_INSET
	index_gate_traffic()
	for gate in gate_traffic:
		var group: Array = gate_traffic[gate]
		group.sort_custom(func(a: Resident, b: Resident) -> bool: return a.paid_guard and not b.paid_guard)
		var placed: Array[Vector2] = []
		for person: Resident in group:
			var origin := person.point
			if placed.any(func(point: Vector2) -> bool: return gate_clearance_squared(point, origin) < 1.0):
				person.point = free_gate_position(origin, gate, placed)
			placed.append(person.point)
	gate_traffic.clear()

func restore_south_gate_arrivals() -> void:
	index_gate_traffic()
	var occupied: Array[Vector2] = []
	var arrivals: Array[Resident] = []
	for person: Resident in gate_traffic.get(Town.GATE, []):
		if person.task == &"arrival":
			arrivals.append(person)
		else:
			occupied.append(person.point)
	arrivals.sort_custom(func(a: Resident, b: Resident) -> bool:
		return absf(a.point.y - Town.GATE.y) < absf(b.point.y - Town.GATE.y))
	for person in arrivals:
		var origin := person.point
		if occupied.any(func(point: Vector2) -> bool: return gate_clearance_squared(point, origin) < 1.0):
			person.point = free_gate_position(origin, Town.GATE, occupied, 18, true)
		occupied.append(person.point)
		route_arrival(person)
	gate_traffic.clear()

func restore_intercity_gate_crowd(gate: Vector2, city: int) -> void:
	var occupied: Array[Vector2] = []
	var walkers: Array[Resident] = []
	for person: Resident in gate_traffic.get(gate, []):
		if is_black_crane_traveler(person) or (person.task == &"camp" and not person.path.is_empty()):
			walkers.append(person)
		else:
			occupied.append(person.point)
	for person in walkers:
		var origin := person.point
		if occupied.any(func(point: Vector2) -> bool: return gate_clearance_squared(point, origin) < 1.0):
			person.point = free_gate_position(origin, gate, occupied, 12, true)
		occupied.append(person.point)
		if person.task == &"camp" and town.city_at(person.point) == city:
			var destination := person.path[-1]
			route_to(person, destination, -1)

func free_gate_position(origin: Vector2, gate: Vector2, occupied: Array[Vector2], rings := 6, stay_near_gate := false, clearance := GATE_CLEARANCE) -> Vector2:
	var side := signf(origin.y - gate.y)
	for ring in range(1, rings + 1):
		for angle in (ring * 8):
			var candidate := origin + Vector2.from_angle(angle * TAU / (ring * 8)) * (ring * 0.68)
			if side * (candidate.y - gate.y) < 0.0 or (stay_near_gate and nearby_gate(candidate) != gate):
				continue
			if not occupied.any(func(point: Vector2) -> bool: return ((point - candidate) / clearance).length_squared() < 1.0) \
				and not town.wall_at(candidate, 0.22) and not town.blocks(candidate, 0.2) and walkable_land.call(candidate):
				return candidate
	return origin

# Only use the network for long trips between known stops. Local jobs and
# wilderness exploration keep their own paths and obstacle avoidance.
func regional_route(person: Resident, origin: int, target: Vector2, destination: int) -> bool:
	if person.point.distance_squared_to(target) < 250.0 * 250.0:
		return false
	var network := Town.network
	var start := network.entrances[origin] if origin >= 0 else network.near_node(person.point)
	var end := network.entrances[destination] if destination >= 0 else network.near_node(target)
	if not start.is_finite() or not end.is_finite() or start == end:
		return false
	var path := barracks_exit(person.point,target)
	if origin >= 0:
		var gate := town.road_gate(origin)
		var lane := gate_lane(person,origin,gate,false)
		var point := person.point if path.is_empty() else path[-1]
		path.append_array(departure_path(origin,point,lane,gate_inward(origin,gate)))
	path.append_array(network.path(start,end))
	if destination >= 0:
		var gate := town.road_gate(destination)
		var lane := gate_lane(person,destination,gate,true)
		var inward := gate_inward(destination,gate) * GATE_PASS_DEPTH
		path.append_array(PackedVector2Array([lane-inward,lane,lane+inward]))
		path.append_array(local_path(destination,lane+inward,target))
	elif path[-1] != target:
		path.append(target)
	set_route(person,path)
	return true

func route_to(person: Resident, target: Vector2, dest_city: int) -> void:
	var origin := town.city_at(person.point)
	if regional_route(person,origin,target,dest_city):
		return
	var path := barracks_exit(person.point, target)
	var point := person.point if path.is_empty() else path[-1]
	if origin >= 0 and origin != dest_city:
		var gate := gate_toward(origin, target)
		var inward := gate_inward(origin, gate) * GATE_PASS_DEPTH
		var lane := gate_lane(person, origin, gate, false)
		var inside := lane + inward
		var outside := lane - inward
		if person.task in [&"camp", &"sect_trial", &"sect_envoy", &"mountain_spring", &"mountain_door", &"star_search", &"seek_cub", &"seek_vault",&"vault_guard",&"spirit_hunt",&"winter_road",BorderResponse.ENVOY,BorderResponse.WATCH] and (gate == Town.NORTH_GATE or gate == Town.BLACK_SOUTH_GATE):
			path.append_array(departure_path(origin, point, lane, gate_inward(origin, gate)))
		else:
			path.append_array(local_path(origin, point, inside))
			path.append(lane)
			path.append(outside)
		point = outside
	if dest_city >= 0 and origin != dest_city:
		var gate := gate_toward(dest_city, point)
		var inward := gate_inward(dest_city, gate) * GATE_PASS_DEPTH
		var lane := gate_lane(person, dest_city, gate, true)
		if gate == Town.NORTH_GATE and person.task in [&"star_return", &"mountain_home",&"winter_home"]:
			# Approach the north wall from outside even if the ridge detour ended beside it.
			path.append(lane - Vector2(0, 12))
		path.append(lane - inward)
		path.append(lane)
		point = lane + inward
		path.append(point)
	if dest_city >= 0:
		path.append_array(local_path(dest_city, point, target))
	else:
		path.append(target)
	set_route(person, path)

func barracks_exit(from: Vector2, target: Vector2) -> PackedVector2Array:
	var room := town.building_at(from, 0.0)
	if room not in Town.BARRACKS_IDS or town.building_at(target, 0.0) == room:
		return PackedVector2Array()
	var door: Vector2 = town.buildings[room].foot
	return PackedVector2Array([Vector2(door.x, minf(from.y, door.y - 0.5)), door + Vector2.DOWN])

func set_route(person: Resident, path: PackedVector2Array) -> void:
	person.plan_at = 0.0
	if transport.tickets.has(person):
		transport.leave(person)
	if person.pending_practice > 0.0:
		settle_practice(person)
	person.pending_walk = 0.0
	var traversable := PackedVector2Array()
	var previous := person.point
	if person.task == Campaigns.TASK and campaigns.duty.get(person,{}).get("kind") in [Economy.TRADE,Campaigns.Protection.MISSION,Campaigns.Protection.WATCH,Campaigns.Supplies.FIELD,Campaigns.Supplies.VILLAGE]:
		path = Economy.around_hall(previous,path)
	if border_response!=null and person.ring_warning>now:
		path=border_response.avoid(person,path,now)
	for waypoint in path:
		var segment := town.ridge_detour(previous, waypoint)
		if segment.is_empty():
			break
		traversable.append_array(segment)
		previous = waypoint
	person.path = traversable
	person.path_index = 0
	person.meditating = false

func local_path(city: int, from: Vector2, target: Vector2) -> PackedVector2Array:
	if from.distance_squared_to(target) < 0.04 * 0.04:
		return PackedVector2Array()
	if from.distance_squared_to(target) <= 16.0 and local_segment_clear(from, target):
		return PackedVector2Array([target])
	var grid := navigation[city]
	var start := nearest_cell(city, from)
	var end := nearest_cell(city, target)
	if not grid.region.has_point(start) or not grid.region.has_point(end):
		return PackedVector2Array([target])
	var result := grid.get_point_path(start, end, true)
	if result.size() >= 2 and local_segment_clear(from, result[1]):
		result.remove_at(0)
	elif not result.is_empty() and result[0].distance_to(from) <= 0.35:
		result.remove_at(0)
	if not town.blocks(target, 0.1) and not town.wall_at(target, 0.1) and not town.statue_base_at(target, 0.1):
		result.append(target)
	return result

func local_segment_clear(from: Vector2, target: Vector2) -> bool:
	if town.water_crossed(from, target):
		return false
	var samples := maxi(1, ceili(from.distance_to(target) / 0.28))
	for index in range(1, samples + 1):
		var point := from.lerp(target, float(index) / samples)
		if town.wall_at(point, 0.23) or town.blocks(point, 0.22) or town.statue_base_at(point, 0.22):
			return false
	return true
