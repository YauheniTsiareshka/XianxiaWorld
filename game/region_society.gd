extends RefCounted

signal event_recorded(message: String)
signal combat_visual(from: Vector2, to: Vector2, kind: StringName, amount: float)

const Cultivation = preload("res://cultivation_state.gd")

const Resident = preload("res://town_resident.gd")
const Market = preload("res://region_market.gd")
const Town = preload("res://region17_town.gd")
const BuildingInterior = preload("res://building_interior.gd")
const WalkingCollision = preload("res://walking_collision.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Wildlife = preload("res://region_wildlife.gd")
const Abilities = preload("res://hero_abilities.gd")
const DAY := 600.0
const CAPACITIES := [50, 90]
const CIVIC_FACTION := &"Город Белого Журавля"
const ARRIVAL_INTERVAL := 3
const ARRIVAL_SILVER := 150
const GUARD_WAGE := 16
const SHOP_TAX_PERCENT := 15
const MERCHANT_ENTRY_DUTY := 32
const CITY_ACCOUNTS := ["shop_tax_total", "shop_tax_remainder", "merchant_duty_total", "guard_payroll_total", "white_business_cash"]
const GUARD_LIMIT := 12
const MIN_CITY_WATCH := 4
const SHIFT_TASKS: Array[StringName] = [&"tavern_work", &"trade_work"]
const SHIFT_BUILDINGS := [[Town.TAVERN, Town.TRADE], [Town.BLACK_TAVERN, Town.BLACK_TRADE]]
const SHIFT_OFFICES: Array[StringName] = [&"tavern", &"trader"]
const SHIFT_WAGES := [8, 10]
const SHIFT_SLOTS := [6, 8]
const SHIFT_COOLDOWN := DAY * 0.75
const STARTING_BUSINESS_CASH := [240, 360]
const BLACK_PLAZA_APPROACH := Rect2(24650, 84618, 53, 19)
const SHOP_COUNTER_REACH := 2.8
const SHOP_COUNTER_OFFSET := Vector2(0, 3.8)
const MANUAL_SHOP_WALK := "Идёт за мануалом к алхимику"
const GATE_TRAFFIC_RADIUS := 10.0
const GATE_CLEARANCE := Vector2(0.70, 0.96)
const BODY_CLEARANCE := Vector2(0.56, 0.68)
const BODY_CELL_SIZE := 2.0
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
const LOOT_STACKS := ["scrolls", "pills", "medicines", "herbs", "beast_materials"]
const JOB_TIMEOUT := 8.0 * DAY
const UNEMPLOYMENT_LIMIT := 3.0 * DAY
const HUNTER_LIMIT := 4
const HUNT_RADIUS := 320.0
const HUNT_REACH := 7.0
const HUNT_LOOT_REACH := LOOT_REACH
const HUNT_DAMAGE := 0.55
const HUNT_TIMEOUT := 7.0 * DAY
const NAMES := ["Ань", "Бай", "Вэй", "Гу", "Дин", "Ли", "Лу", "Му", "Сун", "Хэ", "Цзи", "Янь"]
const GIVEN := ["Жэнь", "И", "Лань", "Мин", "Нин", "Пин", "Сяо", "Хуа", "Цин", "Юй"]
const TEMPERS := ["Разговорчивый и любопытный.", "Осторожный, присматривается к людям.", "Прямолинейный и упорный.", "Терпеливый, любит тишину.", "Предприимчивый и расчётливый."]
const AMBITIONS := ["Ищет честный заработок.", "Хочет научиться собирать ци.", "Надеется найти ночлег.", "Верит, что в городе найдётся работа.", "Присматривается к товарам."]
const BAND_ADJECTIVES := ["Серые", "Ночные", "Дикие", "Северные", "Чёрные", "Бесшумные"]
const BAND_NOUNS := ["Когти", "Клинки", "Вороны", "Тени", "Лисы", "Волки"]
const TWIG_COLORS := [Color("e27b80"), Color("a9e3ce"), Color("77b38b"), Color("db9fe9")]

var town: Town
var market: Market
var wildlife: RefCounted
var all_people: Array[Resident] = []
var living: Array[Resident] = []
var plants: Array[Dictionary] = []
var remains: Array[Dictionary] = []
var bands: Array[Dictionary] = []
var treasuries := PackedInt32Array([1600, 2600])
var black_business_cash := PackedInt32Array(STARTING_BUSINESS_CASH)
var white_business_cash := PackedInt32Array(STARTING_BUSINESS_CASH)
var shop_tax_total := PackedInt32Array([0, 0])
var shop_tax_remainder := PackedInt32Array([0, 0])
var merchant_duty_total := PackedInt32Array([0, 0])
var guard_payroll_total := PackedInt32Array([0, 0])
var rng := RandomNumberGenerator.new()
var navigation: Array[AStarGrid2D] = []
var interiors: Array[BuildingInterior] = []
var gate_traffic: Dictionary[Vector2, Array] = {}
var body_cells: Dictionary[Vector2i, Array] = {}
var hero_body := Vector2.INF
var raid_alarm_gates := PackedInt32Array([-1, -1])
var walkable_land: Callable
var hero_hit: Callable
var hero_status: Callable
var npc_attack: Callable
var npc_guard_bonus: Callable
var npc_escape: Callable
var now := 0.0
var last_day := 0
var next_decisions := 0.0
var next_ferry := ARRIVAL_INTERVAL
var arrival_number := 0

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
	var state := {
		"people": people, "living": living_ids, "bands": saved_bands, "plants": plants.duplicate(true),
		"remains": remains.duplicate(true), "treasuries": treasuries.duplicate(),
		"rng_seed": rng.seed, "rng_state": rng.state, "now": now, "last_day": last_day,
		"next_decisions": next_decisions, "next_ferry": next_ferry, "arrival_number": arrival_number,
		"gate_lanes": true,
		"white_gate_arrival_routes": true,
		"black_crane_arrival_routes": true,
		"black_business_cash": black_business_cash.duplicate(),
		"raid_alarm_gates": raid_alarm_gates.duplicate(),
	}
	for account in CITY_ACCOUNTS:
		state[account] = get(account).duplicate()
	return state

func restore_state(data: Variant) -> bool:
	if not data is Dictionary or not valid_save_header(data):
		return false
	var saved_alarms: Variant = data.get("raid_alarm_gates", PackedInt32Array([-1, -1]))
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
		if not person.restore_state(saved):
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
	var restored_remains: Array[Dictionary] = []
	for record in data.remains:
		var body := restore_remains(record)
		if body.is_empty():
			return false
		restored_remains.append(body)
	for index in rivals.size():
		if rivals[index] >= 0:
			people[index].rival = people[rivals[index]]
	all_people = people
	living = restored_living
	raid_alarm_gates = saved_alarms.duplicate()
	bands = restored_bands
	plants = restored_plants
	remains = restored_remains
	treasuries = data.treasuries.duplicate()
	black_business_cash = data.get("black_business_cash", PackedInt32Array(STARTING_BUSINESS_CASH)).duplicate()
	for account in CITY_ACCOUNTS:
		set(account, data.get(account, PackedInt32Array([0, 0])).duplicate())
	rng.seed = data.rng_seed
	rng.state = data.rng_state
	now = data.now
	last_day = data.last_day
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
		if person.task == &"merchant" and person.merchant_destination < 0 and not person.path.is_empty():
			person.merchant_destination = town.city_at(person.path[-1])
			if person.merchant_destination >= 0:
				person.merchant_duty_charged = town.city_at(person.point) == person.merchant_destination
		if person.paid_guard and not person.path.is_empty():
			var room := town.building_at(person.point, 0.0)
			if room in [Town.BARRACKS, Town.BLACK_BARRACKS] and town.building_at(person.path[person.path_index], 0.0) != room:
				var goal := person.path[-1]
				route_to(person, goal, town.city_at(goal))
	if not data.has("black_business_cash"):
		add_black_trader()
	index_gate_traffic()
	return true

func rescale_saved_clock(calendar_scale: float, runtime_offset: float) -> void:
	now *= calendar_scale
	if next_decisions > 0.0:
		next_decisions += runtime_offset
	for person in all_people:
		person.last_income_at *= calendar_scale
		person.shift_ends_at *= calendar_scale
		person.hunt_until *= calendar_scale
		if person.cultivation != null and person.cultivation.breakthrough_finish_at >= 0.0:
			person.cultivation.breakthrough_finish_at += runtime_offset
	for band in bands:
		band.last_raid *= calendar_scale
	for body in remains:
		body.decays_at *= calendar_scale

static func valid_save_header(data: Dictionary) -> bool:
	if data.has("black_business_cash") and not Resident.valid_stack(data.black_business_cash, SHIFT_TASKS.size()):
		return false
	for account in CITY_ACCOUNTS:
		if data.has(account) and not Resident.valid_stack(data[account], CAPACITIES.size()):
			return false
	if data.has("shop_tax_remainder") and (data.shop_tax_remainder[0] >= 100 or data.shop_tax_remainder[1] >= 100):
		return false
	for flag in ["gate_lanes", "white_gate_arrival_routes", "black_crane_arrival_routes"]:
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
	var members: Array = []
	for index in data.members:
		members.append(people[index])
	return {"name": data.name, "camp": data.camp, "members": members, "raid_city": data.raid_city,
		"last_raid": data.last_raid, "split_rule": data.split_rule}

static func restore_plant(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("point") is Vector2 or not data.point.is_finite():
		return {}
	if not valid_id(data.get("city"), CAPACITIES.size()) or not valid_id(data.get("kind"), Market.HERB_NAMES.size()):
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
	var inventory := {"scrolls": 3, "pills": 2, "medicines": 4, "herbs": 4}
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
	var materials: Variant = BeastLoot.restore_stack(data.get("beast_materials", BeastLoot.drops(species, rank)))
	if materials == null:
		return {}
	return {"point": data.point, "name": data.name, "silver": data.silver, "bag": data.bag,
		"wildlife_kill": data.wildlife_kill, "decays_at": data.decays_at, "scrolls": data.scrolls.duplicate(),
		"pills": data.pills.duplicate(), "medicines": data.medicines.duplicate(), "herbs": data.herbs.duplicate(),
		"beast_materials": materials,
		"rank": rank, "technique": technique, "species": species, "beast_id": beast_id}

func setup(layout: Town, shops: Market, animals: RefCounted, land: Callable, hit_player: Callable,
		player_status: Callable, seed: int, rooms: Array[BuildingInterior]) -> void:
	town = layout
	interiors = rooms
	market = shops
	market.sale_completed.connect(tax_shop_sale)
	wildlife = animals
	walkable_land = land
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
	sow_herbs()
	ferry_arrives(9)
	spawn_merchant(0)
	add_black_trader()

func add_black_trader() -> void:
	if office_holder(1, &"trader") == null:
		add_office_holder("Чэн Хай", &"trader", 1, Town.BLACK_TRADE, 1)

func add_person(person: Resident) -> void:
	all_people.append(person)
	living.append(person)
	index_body(person)

func add_office_holder(person_name: String, office: StringName, city: int, building_id: int, art: int) -> void:
	var stage := Resident.CORE if office == &"lord" else Resident.MORTAL
	var person := Resident.new(person_name, "", "Знает своё ремесло и дорожит доверием города.", office_position(building_id), art, building_id, stage)
	if office == &"lord":
		person.practice_hours = Resident.LORD_PRACTICE_HOURS
	person.home_city = city
	person.silver = 100
	add_person(person)
	assign_office(person, office, city)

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
		&"alchemist": person.role = "Алхимик"
		&"tavern": person.role = "Хозяин таверны"
		&"trader": person.role = "Смотритель торгового двора"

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

func ferry_arrives(count: int) -> void:
	var slots := PackedInt32Array([CAPACITIES[0] - population(0), CAPACITIES[1] - population(1)])
	var dock := Vector2(Town.SPAWN)
	var occupied: Array[Vector2] = []
	for resident in living:
		if resident.task == &"arrival":
			slots[resident.market_city] -= 1
		if resident.point.distance_squared_to(dock) < 144.0:
			occupied.append(resident.point)
	var player: Dictionary = hero_status.call()
	if player.alive and dock.distance_squared_to(player.point) < 144.0:
		occupied.append(player.point)
	for index in count:
		var point := dock + Vector2((index % 5 - 2) * 0.65, (index / 5.0 - 0.8) * 1.5 - 2.2)
		var landing := point
		if occupied.any(func(other: Vector2) -> bool: return ((other - landing) / BODY_CLEARANCE).length_squared() < 1.0):
			point = free_gate_position(landing, Town.GATE, occupied, 12, false, BODY_CLEARANCE)
		occupied.append(point)
		var passenger := new_traveler(point)
		passenger.silver = ARRIVAL_SILVER
		passenger.task = &"arrival"
		passenger.market_city = 1 if index % 3 == 2 else 0
		if slots[passenger.market_city] <= 0 and slots[1 - passenger.market_city] > 0:
			passenger.market_city = 1 - passenger.market_city
		slots[passenger.market_city] -= 1
		add_person(passenger)
		route_arrival(passenger)

func arrival_destination(person: Resident) -> Vector2:
	var slot := all_people.find(person) % 10
	return town.portals[person.market_city] + Vector2(9.0 + (slot % 5) * 2.0, 1.8 + (slot / 5.0) * 1.3)

func route_arrival(person: Resident) -> void:
	var city := person.market_city
	person.leaving_south_gate = false
	person.activity = "Идёт в Белый Журавль" if city == 0 else "Идёт в Чёрный Журавль"
	var origin := town.city_at(person.point)
	if origin == 0 and nearby_gate(person.point) == Town.GATE:
		route_south_gate_arrival(person, true)
	elif origin < 0 and person.point.y >= Town.GATE.y - Town.WALL_THICKNESS and person.point.distance_to(Vector2(Town.SPAWN)) < 70.0:
		route_south_gate_arrival(person, false)
	elif city == 1:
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

	var points := PackedVector2Array()
	if origin == 0:
		var departure := gate_lane(person, 0, Town.NORTH_GATE, false)
		points = departure_path(0, person.point, departure, Vector2.DOWN)
	for waypoint in town.intercity_road:
		if waypoint.y >= Town.NORTH_GATE.y or waypoint.y <= gate.y:
			continue
		if origin == 0 or waypoint.y < person.point.y - 0.35:
			points.append(Vector2(waypoint.x + lane.x - gate.x, waypoint.y))
	if person.point.y > gate.y + 0.5 or origin == 0:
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
	var city := person.market_city
	if town.city_at(person.point) != city:
		route_arrival(person)
		return
	if population(city) < CAPACITIES[city]:
		person.home_city = city
		person.role = "Горожанин"
		person.task = &"idle"
		person.last_income_at = now
		return
	var other := 1 - city
	if population(other) < CAPACITIES[other]:
		person.market_city = other
		route_arrival(person)
	else:
		leave_city(person)

func spawn_merchant(origin: int) -> void:
	if town.city_areas.size() < 2:
		return
	var point: Vector2 = town.portals[origin]
	var merchant := new_traveler(point)
	merchant.role = "Путевой торговец"
	merchant.task = &"merchant"
	merchant.activity = "Везёт товар в другой город"
	merchant.silver += 130
	merchant.medicines[0] = 2
	add_person(merchant)
	start_merchant_trip(merchant, origin)

func start_merchant_trip(merchant: Resident, origin: int) -> void:
	merchant.merchant_destination = 1 - origin
	merchant.merchant_duty_charged = false
	set_route(merchant, merchant_route(merchant, origin))

func collect_merchant_duty(merchant: Resident) -> void:
	var city := merchant.merchant_destination
	if merchant.merchant_duty_charged or city < 0 or town.city_at(merchant.point) != city:
		return
	merchant.merchant_duty_charged = true
	var duty := mini(merchant.silver, MERCHANT_ENTRY_DUTY)
	merchant.silver -= duty
	treasuries[city] += duty
	merchant_duty_total[city] += duty
	if duty > 0:
		event_recorded.emit("Въездная пошлина · %s внёс %d серебра в казну. %s." % [merchant.person_name, duty, Town.CITY_NAMES[city]])

func advance(delta: float, elapsed: float, speaker: Resident) -> void:
	now = elapsed
	var day := int(now / DAY)
	while last_day < day:
		last_day += 1
		advance_day(last_day)
	var hour := fposmod(now, DAY) * 24.0 / DAY
	index_gate_traffic()
	for person in living:
		if person.cultivation != null and person.cultivation.breaking_through():
			person.moving = false
			person.reset_walk_recovery()
			finish_resident_breakthrough(person)
			continue
		if person == speaker and not person.guard_defending:
			person.moving = false
			person.meditating = false
			person.reset_walk_recovery()
			continue
		var previous_rank := person.cultivation.rank if person.cultivation != null else 0
		var hunting := person.task in [&"hunt", &"hunt_trade"]
		if person.managed or hunting:
			move_person(person, delta)
			if person.meditating and person.cultivation != null:
				person.cultivation.practice(delta / DAY, 1.0, town.terrain_bonus(person.point))
		else:
			var previous_point := person.point
			person.advance(delta, hour, delta / DAY, day, town.terrain_bonus(person.point), route_step.bind(delta))
			update_body_cell(person, previous_point)
		if person.meditating and person.cultivation != null:
			check_cultivation_progress(person, previous_rank)
		if person.managed or hunting or (person.home_room >= 0 and not person.route.is_empty()):
			person.room = town.building_at(person.point, 0.0)
	if now < next_decisions:
		return
	next_decisions = now + 0.75
	decay_remains()
	act_for_bands()
	update_raid_alarms()
	collect_nearby_loot(speaker)
	for person in living.duplicate():
		if person.cultivation != null and person.cultivation.breaking_through():
			continue
		if (person.paid_guard or person.guard_defending) and defend_gate(person):
			continue
		if person == speaker:
			continue
		if person.managed or person.task in [&"hunt", &"hunt_trade"]:
			decide(person, day, hour)
		elif person.home_room >= 0 and person.cultivation != null and person.cultivation.rank >= 2 and person.office.is_empty() \
			and not person.meditating and hour >= 6.0 and hour < 18.0:
			var home: Vector2 = person.point
			if start_hunt(person):
				person.hunt_home = home
				if person.room >= 0:
					var door: Vector2 = town.buildings[person.room].foot
					set_route(person, PackedVector2Array([door - Vector2.DOWN, door + Vector2.DOWN]))

func check_cultivation_progress(person: Resident, previous_rank: int) -> void:
	var cultivation := person.cultivation
	if cultivation.ready_for_pill():
		var pill := cultivation.realm()
		if cultivation.pills[pill] == 0 and person.breakthrough_pills[pill] > 0:
			person.breakthrough_pills[pill] -= 1
			cultivation.pills[pill] += 1
		if cultivation.begin_breakthrough(now):
			person.meditating = false
			person.moving = false
			person.activity = "Собирает ци для прорыва"
	if cultivation.rank > previous_rank:
		event_recorded.emit("%s — новая ступень · %s." % [person.person_name, cultivation.title()])

func finish_resident_breakthrough(person: Resident) -> void:
	var cultivation := person.cultivation
	var result := cultivation.finish_breakthrough(now, rng)
	if result == Cultivation.Transition.SUCCEEDED:
		combat_visual.emit(Vector2.INF, person.point, &"breakthrough_success", float(cultivation.realm()))
		event_recorded.emit("%s — прорыв · %s." % [person.person_name, cultivation.title()])
	elif result == Cultivation.Transition.FAILED:
		combat_visual.emit(Vector2.INF, person.point, &"breakthrough_failed", float(cultivation.realm()))

func advance_day(day: int) -> void:
	if day >= next_ferry:
		ferry_arrives(10)
		next_ferry += ARRIVAL_INTERVAL
	if day % 3 == 1:
		spawn_merchant(day % 2 if town.city_areas.size() > 1 else 0)
	for city in town.city_areas.size():
		collect_business_revenue(city)
		pay_guards(city)
		if office_holder(city, &"lord") != null:
			recall_city_guards(city)
			fill_vacancy(city, &"alchemist")
			fill_vacancy(city, &"tavern")
			if city == 1:
				fill_vacancy(city, &"trader")
	for plant in plants:
		if not plant.ripe and day >= plant.ready_on:
			plant.ripe = plant.kind != 3 or rng.randf() < 0.07
			plant.ready_on = day + (1 if plant.kind == 3 else 4)

func decay_remains() -> void:
	for index in range(remains.size() - 1, -1, -1):
		var record := remains[index]
		if not record.bag and now >= record.decays_at:
			if has_loot(record):
				record.bag = true
			else:
				remains.remove_at(index)

func fill_vacancy(city: int, office: StringName) -> void:
	if office_holder(city, office) != null:
		return
	for person in living:
		if person.home_city != city or not person.office.is_empty() or not person.faction.is_empty() or person.contract_city >= 0 or person.task in SHIFT_TASKS:
			continue
		var id := (4 if office == &"alchemist" else 2) if city == 0 else (9 if office == &"alchemist" else 7)
		if office == &"trader":
			id = Town.BLACK_TRADE
		person.point = office_position(id)
		person.home_room = id
		person.room = id
		person.path.clear()
		person.route.clear()
		person.managed = false
		person.meditating = false
		assign_office(person, office, city)
		person.activity = "Утверждён лордом"
		return

func pay_guards(city: int) -> void:
	for person in living:
		if not person.paid_guard or person.home_city != city:
			continue
		if treasuries[city] >= GUARD_WAGE and office_holder(city, &"lord") != null:
			pay_guard(person, city)
			person.managed = true
		else:
			if person.den_order >= 0:
				wildlife.release_cleanup(person.den_order)
			person.den_order = -1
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
				person.activity = "Ищет работу после роспуска караула"
				person.task = &"idle"
				person.path.clear()

func pay_guard(person: Resident, city: int) -> void:
	treasuries[city] -= GUARD_WAGE
	guard_payroll_total[city] += GUARD_WAGE
	person.silver += GUARD_WAGE
	person.last_income_at = now

func move_person(person: Resident, delta: float) -> void:
	person.moving = false
	if person.strike_at > now:
		person.reset_walk_recovery()
		return
	var starting_point := person.point
	var base_speed := person.walking_speed() * (GUARD_RESPONSE_SPEED if person.guard_defending else 1.0)
	while delta > 0.0 and person.path_index < person.path.size():
		var target := person.path[person.path_index]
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
			var step := route_step(person, target, duration * speed, delta)
			if step == person.point and person.leaving_south_gate and person.path_index == person.path.size() - 1:
				var alternate := open_south_gate_exit(person, duration * speed)
				if alternate.is_finite():
					target = alternate
					person.path[person.path_index] = target
					step = gate_step(person, target, duration * speed)
			if step == person.point:
				break
			person.walk_toward(step, delta, speed)
		if person.point.distance_to(target) > 0.04:
			break
		if person.point.distance_squared_to(target) > 0.000001 and gate_step(person, target, 0.04) != target:
			break
		person.point = target
		person.path_index += 1
		delta -= needed
	if person.path_index >= person.path.size():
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
	var gate := nearby_gate(person.point) if person.task == &"camp" else Vector2.INF
	var yielding := is_black_crane_traveler(person) or gate == Town.NORTH_GATE or gate == Town.BLACK_SOUTH_GATE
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
	if person.task != &"arrival" or person.path_index != person.path.size() - 1:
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
	if person.home_city >= 0 and person.activity == MANUAL_SHOP_WALK:
		# Buying is possible from the counter's reach even if the remaining path curves around a queue.
		return person.point.distance_squared_to(person.path[-1]) <= SHOP_COUNTER_REACH * SHOP_COUNTER_REACH \
			and town.city_at(person.point) == person.home_city
	if person.task == &"guard_foundation_pill":
		return person.point.distance_squared_to(person.path[-1]) <= SHOP_COUNTER_REACH * SHOP_COUNTER_REACH \
			and town.city_at(person.point) == Market.FOUNDATION_PILL_CITY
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

func nearby_gate(point: Vector2) -> Vector2:
	var approach := point - Town.GATE
	if approach.y >= 0.0 and approach.y <= SOUTH_GATE_APPROACH_DEPTH and absf(approach.x) <= SOUTH_GATE_APPROACH_HALF_WIDTH:
		return Town.GATE
	var north_exit := point - Town.NORTH_GATE
	if north_exit.y >= 0.0 and north_exit.y <= 16.0 and absf(north_exit.x) <= 8.0:
		return Town.NORTH_GATE
	for gates in town.gates:
		for gate in gates:
			if point.distance_squared_to(gate) < GATE_TRAFFIC_RADIUS * GATE_TRAFFIC_RADIUS:
				return gate
	return Vector2.INF

func index_gate_traffic() -> void:
	gate_traffic.clear()
	body_cells.clear()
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
	var cell := body_cell(person.point)
	if not body_cells.has(cell):
		body_cells[cell] = []
	body_cells[cell].append(person)

func update_body_cell(person: Resident, previous: Vector2) -> void:
	var old_cell := body_cell(previous)
	if old_cell == body_cell(person.point):
		return
	if body_cells.has(old_cell):
		body_cells[old_cell].erase(person)
	index_body(person)

func nearby_bodies(center: Vector2, reach: Vector2, ignore: Resident = null) -> Array[Resident]:
	var first := body_cell(center - reach)
	var last := body_cell(center + reach)
	var neighbors: Array[Resident] = []
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for other: Resident in body_cells.get(Vector2i(x, y), []):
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
	var clearance := GATE_CLEARANCE if at_gate else BODY_CLEARANCE
	var neighbors := nearby_bodies(origin, clearance + Vector2.ONE * distance, person)
	if pedestrian_step_is_clear(origin, direct, neighbors, clearance, at_gate):
		return direct
	if origin.distance_squared_to(target) < 0.10 * 0.10:
		return origin
	var stride := direct - origin
	for angle in [0.57, -0.57, 1.11, -1.11, 1.52, -1.52]:
		var candidate := origin + stride.rotated(angle)
		if pedestrian_step_is_clear(origin, candidate, neighbors, clearance, at_gate):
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

func pedestrian_step_is_clear(from: Vector2, to: Vector2, neighbors: Array[Resident], clearance: Vector2, at_gate: bool) -> bool:
	if town.water_crossed(from, to):
		return false
	if at_gate and (town.wall_at(to, 0.22) or town.blocks(to, 0.20)):
		return false
	if not at_gate and (Town.CITY.has_point(to) or Town.BLACK_CITY.has_point(to)):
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
	if person.rival != null:
		fight_rival(person)
		return
	if person.den_order >= 0:
		clear_den(person, day)
		return
	if person.task == &"hunt":
		work_hunt(person, day)
		return
	if person.task == &"hunt_trade" and repel_hunt_pursuer(person, day):
		return
	if person.paid_guard:
		match person.task:
			&"guard_foundation_pill":
				var counter := foundation_pill_counter(person)
				if counter.is_finite():
					buy_foundation_pill(person, counter)
				else:
					return_guard_from_shop(person)
				return
			&"guard_return":
				if person.path.is_empty():
					return_guard_from_shop(person)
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
		&"arrival":
			settle_arrival(person)
			return
		&"merchant":
			var origin := town.city_at(person.point)
			if origin >= 0:
				start_merchant_trip(person, origin)
			elif person.merchant_destination >= 0:
				route_to(person, town.portals[person.merchant_destination], person.merchant_destination)
			return
		&"gather", &"deliver":
			work_herb_job(person, day)
			return
		&"hunt_trade":
			deliver_hunt_goods(person)
			return
		&"outlaw", &"raid", &"duel":
			return
	if person.paid_guard:
		guard_orders(person, hour)
		return
	if person.home_city < 0:
		join_band(person)
		return
	if person.office in [&"alchemist", &"tavern", &"lord", &"trader"]:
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
				event_recorded.emit("%s — покупка мануала «%s» за %d серебра. Начало культивации." % [person.person_name, offer.name, offer.price])
	if recruit_guard(person, city, hour):
		return
	if start_herb_job(person, city):
		return
	if start_hunt(person):
		return
	if start_business_shift(person, city):
		return
	if now - person.last_income_at >= UNEMPLOYMENT_LIMIT:
		leave_city(person)
	elif person.cultivation != null:
		cultivate_in_town(person, city)
	else:
		person.activity = "Ищет работу"
		if city == 1:
			spread_plaza_waiters(person)

func manual_offer(person: Resident, city: int) -> StringName:
	return &"manual_1" if city == 1 and market.can_buy(city, &"manual_1", person.silver) else &"manual_0"

func spread_plaza_waiters(person: Resident) -> void:
	if not BLACK_PLAZA_APPROACH.has_point(person.point):
		return
	if nearby_bodies(person.point, Vector2(2.2, 2.2), person).size() < 3:
		return
	var angle := posmod(person.person_name.hash(), 12) * TAU / 12.0
	for radius: float in [5.0, 7.5]:
		for slot in 12:
			var spot := person.point + Vector2.from_angle(angle + slot * TAU / 12.0) * radius
			if town.city_at(spot) != 1 or nearby_gate(spot).is_finite() or town.terrain_bonus(spot) > 0.0:
				continue
			if town.arenas[1].grow(1.0).has_point(spot) or town.is_street(spot, 0.5):
				continue
			if not nearby_bodies(spot, Vector2(1.6, 1.6), person).is_empty() or not local_segment_clear(person.point, spot):
				continue
			var reserved := living.any(func(other: Resident) -> bool:
				return other.activity == "Ищет работу" and not other.path.is_empty() and other.path[-1].distance_squared_to(spot) < 2.25)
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

func collect_business_revenue(city: int) -> void:
	var before := shop_tax_total[city]
	for index in SHIFT_TASKS.size():
		if business_keeper(city, index) == null:
			continue
		var gross := 0
		for patron in living:
			if patron.cultivation == null or patron.paid_guard:
				continue
			if patron.silver < 18 or (patron.home_city != city and patron.task != &"merchant"):
				continue
			if town.city_at(patron.point) == city:
				patron.silver -= 3
				gross += 3
		var net := gross - collect_shop_tax(city, gross)
		if city == 0:
			white_business_cash[index] += net
		else:
			black_business_cash[index] += net
	var tax := shop_tax_total[city] - before
	if tax > 0:
		event_recorded.emit("%s · налог с таверны и торгового поста +%d серебра. Казна %d." % [Town.CITY_NAMES[city], tax, treasuries[city]])

func business_keeper(city: int, index: int) -> Resident:
	return trading_post_keeper(0) if city == 0 and index == 1 else office_holder(city, SHIFT_OFFICES[index])

func start_business_shift(person: Resident, city: int) -> bool:
	if now - person.last_income_at < SHIFT_COOLDOWN:
		return false
	var cash := white_business_cash if city == 0 else black_business_cash
	for index in SHIFT_TASKS.size():
		var wage: int = SHIFT_WAGES[index]
		if cash[index] < wage or business_keeper(city, index) == null:
			continue
		var reserved: Array[Vector2] = []
		for worker in living:
			if worker.home_city == city and worker.task == SHIFT_TASKS[index]:
				reserved.append(worker.point if worker.path.is_empty() else worker.path[-1])
		if reserved.size() >= SHIFT_SLOTS[index] or cash[index] < (reserved.size() + 1) * wage:
			continue
		var door: Vector2 = town.buildings[SHIFT_BUILDINGS[city][index]].foot
		for slot in SHIFT_SLOTS[index]:
			var spot := door + Vector2(1.7 * (slot % 4 - 1.5), 1.65 + floorf(slot / 4.0) * 1.55)
			if reserved.any(func(point: Vector2) -> bool: return point.distance_squared_to(spot) < 1.0):
				continue
			if not cultivation_seat_is_open(person, spot):
				continue
			person.task = SHIFT_TASKS[index]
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
			var workplace := "в таверне" if index == 0 else ("на торговом посту" if city == 0 else "на торговом дворе")
			person.activity = "Работает " + workplace
			return
		if now < person.shift_ends_at:
			return
		var wage: int = SHIFT_WAGES[index]
		var cash := white_business_cash if city == 0 else black_business_cash
		if cash[index] >= wage:
			cash[index] -= wage
			person.silver += wage
			person.last_income_at = now
	person.shift_ends_at = 0.0
	person.task = &"idle"

func recruit_guard(person: Resident, city: int, hour: float) -> bool:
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
	person.managed = true
	person.faction = StringName(Town.CITY_NAMES[city])
	person.office = &"guard"
	person.role = "Стражник"
	person.last_income_at = now
	person.path.clear()
	person.path_index = 0
	pay_guard(person, city)
	var city_name := "Белого Журавля" if city == 0 else "Чёрного Журавля"
	event_recorded.emit("%s — принят в стражу %s." % [person.person_name, city_name])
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
	for resident in living:
		if resident.task == &"hunt":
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
	event_recorded.emit("%s — добыл трофеи на охоте (%s)." % [person.person_name, loot.name])

func finish_hunt(person: Resident) -> void:
	person.path.clear()
	person.path_index = 0
	person.hunt_target = -1
	person.hunt_until = now + DAY
	person.task = &"hunt_trade"
	person.activity = "Возвращается с охоты"

func trading_post_keeper(city := 0) -> Resident:
	for person in living:
		if person.home_city == city and person.is_trading_post_keeper():
			return person
	return null

func preferred_trading_post(person: Resident) -> Resident:
	var keeper := trading_post_keeper(1) if person.home_city == 1 else trading_post_keeper(0)
	if keeper == null:
		keeper = trading_post_keeper(0) if person.home_city == 1 else trading_post_keeper(1)
	return keeper

func deliver_hunt_goods(person: Resident) -> void:
	var keeper := preferred_trading_post(person)
	var has_trophies := Market.HUNT_PRICES.keys().any(func(item: int) -> bool: return person.beast_materials[item] > 0)
	if keeper != null and has_trophies:
		person.activity = "Несёт шкуры и клыки на торговый пост"
		var counter := keeper.point + Vector2.DOWN * 3.0
		if person.point.distance_to(counter) > 2.5:
			route_between_cities(person, counter, keeper.home_city)
			return
		var payout := 0
		for item in Market.HUNT_PRICES:
			payout += Market.sell_hunt_material(person.beast_materials, item, person.beast_materials[item])
		person.silver += payout
		person.last_income_at = now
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
	follow_intercity_road(person, path, origin, target)

func follow_intercity_road(person: Resident, path: PackedVector2Array, origin: int, target: Vector2) -> void:
	var road := merchant_route(person, origin)
	path.append_array(road)
	path.append_array(local_path(1 - origin, road[-1], target))
	set_route(person, path)

func guard_count(city: int) -> int:
	var count := 0
	for person in living:
		if person.paid_guard and person.home_city == city:
			count += 1
	return count

func update_raid_alarms() -> void:
	for city in raid_alarm_gates.size():
		var gate_index := -1
		var raid_active := false
		for band in bands:
			if band.raid_city != city:
				continue
			for attacker: Resident in band.members:
				if not attacker.alive:
					continue
				raid_active = true
				if gate_index < 0 and (town.city_at(attacker.point) == city or at_raid_approach(attacker.point, city)):
					gate_index = town.gates[city].find(gate_toward(city, attacker.point))
		if not raid_active:
			if raid_alarm_gates[city] >= 0:
				event_recorded.emit("Отбой · %s. Стража возвращается к службе." % Town.CITY_NAMES[city])
			raid_alarm_gates[city] = -1
		elif gate_index >= 0 and raid_alarm_gates[city] < 0 and guard_count(city) > 0:
			raid_alarm_gates[city] = gate_index
			var gate_name := "южным воротам" if gate_index == 0 else "северным воротам"
			event_recorded.emit("Тревога · %s. Стража, к %s!" % [Town.CITY_NAMES[city], gate_name])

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
		target = closest_person(person.point, GUARD_WATCH_RADIUS * 1.5, func(candidate: Resident) -> bool:
			if candidate.role != "Бандит":
				return false
			if alarm:
				return town.city_at(candidate.point) == city or at_raid_approach(candidate.point, city)
			return candidate.point.distance_squared_to(gate) <= GUARD_WATCH_RADIUS * GUARD_WATCH_RADIUS)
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
		person.activity = "Отбивает нападение бандитов"
		if person.point.distance_to(target.point) <= npc_attack_reach(person, BANDIT_REACH) and bandit_strike_clear(person.point, target.point):
			person.path.clear()
			person.path_index = 0
			if now - person.strike_at >= GUARD_STRIKE_PERIOD:
				attack_target(person, target, person.strength() * 0.30, BANDIT_REACH,
					func(damage: float, from: Vector2) -> void:
						damage_person(target, damage, false, false, "атака стражника · " + person.person_name, from))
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
		var counter := foundation_pill_counter(person)
		if counter.is_finite():
			person.task = &"guard_foundation_pill"
			person.path.clear()
			person.path_index = 0
			buy_foundation_pill(person, counter)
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
	else:
		cultivate_on_guard_break(person, city, guard_practice_hours_left(person, hour, slot))

func foundation_pill_counter(person: Resident) -> Vector2:
	var cultivation := person.cultivation
	if cultivation == null or cultivation.realm() != 0 or not cultivation.ready_for_pill() \
			or cultivation.pills[0] > 0 or person.breakthrough_pills[0] > 0:
		return Vector2.INF
	var city := Market.FOUNDATION_PILL_CITY
	if not market.can_buy(city, Market.FOUNDATION_PILL_OFFER, person.silver):
		return Vector2.INF
	var alchemist := office_holder(city, &"alchemist")
	return alchemist.point + SHOP_COUNTER_OFFSET if alchemist != null else Vector2.INF

func buy_foundation_pill(person: Resident, counter: Vector2) -> void:
	var city := Market.FOUNDATION_PILL_CITY
	if town.city_at(person.point) != city or person.point.distance_to(counter) > SHOP_COUNTER_REACH:
		if person.path.is_empty():
			person.activity = "Идёт за пилюлей основания"
			route_between_cities(person, counter, city)
		return
	var offer := market.buy(city, Market.FOUNDATION_PILL_OFFER, person.silver)
	if not offer.is_empty():
		person.silver -= offer.price
		person.breakthrough_pills[offer.index] += 1
		person.activity = "Купил пилюлю основания"
		event_recorded.emit("%s — купил «%s» за %d серебра." % [person.person_name, offer.name, offer.price])
	return_guard_from_shop(person)

func return_guard_from_shop(person: Resident) -> void:
	person.path.clear()
	person.path_index = 0
	var home := person.home_city
	if town.city_at(person.point) == home:
		person.task = &"idle"
		return
	person.task = &"guard_return"
	person.activity = "Возвращается в свой гарнизон"
	route_between_cities(person, town.portals[home] + Vector2.DOWN * 4.0, home)

func daily_watch_slot(person: Resident) -> int:
	var city := person.home_city
	if guard_count(city) < DAILY_GARRISON_MIN:
		return HOURLY_GUARD
	# Living residents keep their saved order. Alternating roster entries form teams.
	var roster_index := 0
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
		person.activity = "Собирает травы для алхимика"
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

func cultivate_in_town(person: Resident, city: int) -> void:
	var first := all_people.find(person)
	var point := Vector2.INF
	for slot in Town.CULTIVATION_SEATS:
		var candidate := town.cultivation_seat(city, first + slot)
		if person.point.distance_squared_to(candidate) <= 0.35 * 0.35:
			person.activity = "Культивирует у журавля"
			person.meditating = true
			return
		if point.is_finite():
			continue
		if not candidate.is_finite() or not cultivation_seat_is_open(person, candidate):
			continue
		var reserved := living.any(func(other: Resident) -> bool:
			return other != person and other.activity == "Идёт к статуе журавля" \
				and not other.path.is_empty() and other.path[-1].distance_squared_to(candidate) < 0.01)
		if not reserved:
			point = candidate
	if point.is_finite():
		person.activity = "Идёт к статуе журавля"
		route_to(person, point, city)
	else:
		person.activity = "Ждёт места у журавля"
		person.meditating = false
		person.path.clear()
		person.path_index = 0

func cultivation_seat_is_open(person: Resident, point: Vector2) -> bool:
	return nearby_bodies(point, BODY_CLEARANCE, person).is_empty() \
		and (not hero_body.is_finite() or ((hero_body - point) / BODY_CLEARANCE).length_squared() >= 1.0)

func start_herb_job(person: Resident, city: int, max_leg := INF) -> bool:
	var seller := office_holder(city, &"alchemist")
	if seller == null:
		return false
	var selected := -1
	for kind in market.job_kinds(city):
		if is_finite(max_leg):
			var offer := market.job(city, kind)
			if offer.is_empty() or not can_run_herb_errand(person, seller, city, offer.requirements, max_leg):
				continue
		if market.accept_job(city, kind):
			selected = kind
			break
	if selected < 0:
		return false
	person.contract_city = city
	person.contract_kind = selected
	person.last_income_at = now
	person.task = &"gather"
	person.activity = "Собирает травы для алхимика"
	person.meditating = false
	work_herb_job(person, int(now / DAY))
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
			person.contract_city = -1
			person.task = &"idle"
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

func sow_herbs() -> void:
	for city in town.city_areas.size():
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

func leave_city(person: Resident) -> void:
	var city := person.home_city if person.home_city >= 0 else person.market_city
	person.home_city = -1
	person.meditating = false
	person.role = "Изгнанник"
	person.task = &"camp"
	person.activity = "Уходит в лес искать заработок"
	var camp := forest_camp(city)
	route_to(person, camp + Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(0.0, 4.0), -1)

func forest_camp(city: int) -> Vector2:
	var base: Vector2 = town.portals[city]
	return base + (Vector2(35, -65) if city == 0 else Vector2(34, 95))

func join_band(person: Resident) -> void:
	for band in bands:
		if person.point.distance_to(band.camp) < 80.0 and band.members.size() < 24:
			add_bandit(person, band)
			return
	var partner := closest_person(person.point, 14.0, func(candidate: Resident) -> bool:
		return candidate != person and candidate.task == &"camp" and candidate.path.is_empty() and candidate.faction.is_empty())
	if partner == null:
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
		if band.raid_city < 0 and band.members.size() >= BANDIT_RAID_SIZE and now - band.last_raid >= 2.0 * DAY:
			var city := 0 if band.camp.distance_to(town.portals[0]) < band.camp.distance_to(town.portals[1]) else 1
			if can_raid(band.members, city):
				band.raid_city = city
				band.last_raid = now
		var city: int = band.raid_city
		if city < 0:
			act_for_ambush(band, player)
			continue
		for person: Resident in band.members:
			if not person.alive or person.rival != null or (person.cultivation != null and person.cultivation.breaking_through()):
				continue
			if not bandit_ready(person):
				person.task = &"outlaw"
				stay_at_bandit_camp(person, band.camp, false)
				continue
			person.meditating = false
			act_for_raider(person, band, player)
		if now - band.last_raid > 2.0 * DAY:
			band.raid_city = -1
			for person: Resident in band.members:
				person.task = &"outlaw"
				route_to(person, band.camp, -1)

func act_for_ambush(band: Dictionary, player: Dictionary) -> void:
	var hour := fposmod(now, DAY) * 24.0 / DAY
	var night := hour >= 21.0 or hour < 5.0
	var party: Array[Resident] = []
	var target: Resident
	var target_point := Vector2.INF
	if not night and band.members.size() >= BANDIT_AMBUSH_SIZE:
		var camp: Vector2 = band.camp
		if player.alive and player.cultivates and camp.distance_squared_to(player.point) < 38.0 * 38.0 and town.city_at(player.point) < 0:
			party = ambush_party(band.members, player.point, player.get("combat_strength", 18.0), 1)
			if not party.is_empty():
				target_point = player.point
		if party.is_empty():
			target = closest_person(camp, 38.0, func(candidate: Resident) -> bool:
				return candidate.faction != band.name and town.city_at(candidate.point) < 0 \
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
	if not target.faction.is_empty():
		for ally in nearby_bodies(target.point, Vector2.ONE * 5.0, target):
			if ally.alive and ally.faction == target.faction and ally.point.distance_squared_to(target.point) < 25.0:
				opponents += 1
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
	if not person.alive or person.rival != null:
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
		person.activity = "Возвращается в лагерь"
		pursue(person, camp)
		return
	person.path.clear()
	person.path_index = 0
	person.moving = false
	person.meditating = false
	if now - maxf(person.hurt_at, person.strike_at) < 2.0:
		return
	if person.cultivation == null:
		for index in person.scrolls.size():
			if person.scrolls[index] > 0:
				person.scrolls[index] -= 1
				person.begin_cultivation(index)
				event_recorded.emit("%s — изучил добытый мануал «%s»." % [person.person_name, person.cultivation.technique_name()])
				break
	var cultivation := person.cultivation
	person.meditating = cultivation != null and (night or cultivation.qi < 0.5 * cultivation.max_qi())
	person.activity = "Культивирует в лагере" if person.meditating else "Высматривает путников на дороге"

func act_for_raider(person: Resident, band: Dictionary, player: Dictionary) -> void:
	var city: int = band.raid_city
	var inside := town.city_at(person.point) == city and not inside_gate_passage(person.point)
	var on_approach := at_raid_approach(person.point, city)
	var hero_city := town.city_at(player.point)
	var hero_outside: bool = hero_city < 0 and at_raid_approach(player.point, city)
	var separation := person.point.distance_to(Vector2(player.point))
	person.task = &"raid"
	if player.alive and (inside or on_approach) and (hero_city == city or hero_outside):
		if separation <= npc_attack_reach(person, BANDIT_REACH) and bandit_strike_clear(person.point, player.point):
			hero_hit.call(person, person.strength() * 0.30, BANDIT_REACH)
			return
		if on_approach and not inside and hero_outside and separation < 9.0 and bandit_strike_clear(person.point, player.point):
			person.activity = "Преследует путника у ворот"
			pursue(person, player.point)
			return
	var target: Resident
	if inside:
		target = closest_person(person.point, 38.0, func(candidate: Resident) -> bool:
			return candidate.home_city == city and candidate.faction != person.faction)
	elif on_approach:
		target = closest_person(person.point, npc_attack_reach(person, BANDIT_REACH), func(candidate: Resident) -> bool:
			return (candidate.home_city == city or candidate.task == &"merchant") and candidate.faction != person.faction \
				and bandit_strike_clear(person.point, candidate.point))
	if target != null:
		if person.strike_at <= now:
			attack_person(person, target, band)
		return
	if inside and player.alive and hero_city == city and separation < RAID_APPROACH_RADIUS:
		pursue(person, player.point)
		return
	var assault_point := raid_destination(person, city)
	if person.point.distance_to(assault_point) > 0.3 and (person.path.is_empty() or person.path[-1].distance_to(assault_point) > 0.3):
		route_to(person, assault_point, city)
	person.activity = "Штурмует город"

func at_raid_approach(point: Vector2, city: int) -> bool:
	for gate in town.gates[city]:
		if point.distance_squared_to(gate) < RAID_APPROACH_RADIUS * RAID_APPROACH_RADIUS:
			return true
	return false

func bandit_strike_clear(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 0.22))
	for step in range(1, steps):
		if town.wall_at(from.lerp(to, float(step) / steps), 0.08):
			return false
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
	var force := 0.0
	var ready := 0
	for person: Resident in members:
		if bandit_ready(person):
			ready += 1
			force += combat_strength(person.strength(), person.cultivation, person.health())
	if ready < BANDIT_RAID_SIZE:
		return false
	var defense := 54.0
	for person in living:
		if person.paid_guard and person.home_city == city:
			defense += person.strength()
	return force >= defense * 1.25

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
	var body := damage_person(target, damage, false, false, "нападение · " + attacker.person_name, from)
	if not body.is_empty():
		share_loot(body, band)
	elif attacker.alive and target.alive and target.point.distance_to(attacker.point) <= npc_attack_reach(target, BANDIT_REACH) \
			and bandit_strike_clear(target.point, attacker.point):
		attack_target(target, attacker, target.strength() * 0.15, BANDIT_REACH,
			func(counter_damage: float, source: Vector2) -> void:
				damage_person(attacker, counter_damage, false, false, "ответный удар · " + target.person_name, source))

func share_loot(body: Dictionary, band: Dictionary) -> void:
	var members: Array = band.members.filter(func(person: Resident) -> bool: return person.alive)
	if members.is_empty():
		return
	var captain: Resident = members[0]
	var reward: int = body.silver
	var unfair := int(band.split_rule) != 0 and members.size() > 1 and reward > 15
	if unfair:
		var leader_take := int(reward * (0.65 if band.split_rule == 1 else 0.45))
		captain.silver += leader_take
		reward -= leader_take
	@warning_ignore("integer_division")
	var each := reward / members.size()
	captain.silver += reward % members.size()
	for member: Resident in members:
		member.silver += each
	for key in LOOT_STACKS:
		var stacks: PackedInt32Array = body[key]
		for index in stacks.size():
			for _count in stacks[index]:
				var recipient: Resident = captain if band.split_rule == 1 else members[rng.randi_range(0, members.size() - 1)]
				store_item(recipient, key, index)
		stacks.fill(0)
		body[key] = stacks
	body.silver = 0
	if unfair:
		var challenger: Resident = members[1]
		if rng.randf() < 0.50:
			challenger.activity = "Спорит о разделе добычи"
		else:
			challenger.rival = captain
			captain.rival = challenger

func store_item(person: Resident, kind: String, index: int, amount := 1) -> void:
	match kind:
		"scrolls": person.scrolls[index] += amount
		"pills": person.breakthrough_pills[index] += amount
		"medicines": person.medicines[index] += amount
		"herbs": person.herbs[index] += amount
		"beast_materials": person.beast_materials[index] += amount

func fight_rival(person: Resident) -> void:
	var rival := person.rival
	if not rival.alive:
		person.rival = null
		return
	person.meditating = false
	var reach := 2.5
	if person.point.distance_to(rival.point) > npc_attack_reach(person, reach) or not bandit_strike_clear(person.point, rival.point):
		route_to(person, rival.point, -1)
	else:
		person.path.clear()
		person.activity = "Дерётся из-за добычи"
		attack_target(person, rival, person.strength() * 0.34, reach,
			func(damage: float, from: Vector2) -> void:
				damage_person(rival, damage, false, false, "драка за добычу · " + person.person_name, from))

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
			wildlife.strike_target(target.type, target.id, damage, day), true)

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

func closest_person(point: Vector2, radius: float, eligible: Callable) -> Resident:
	var nearest: Resident
	var best := radius * radius
	for person in living:
		var measure := person.point.distance_squared_to(point)
		if person.alive and measure < best and eligible.call(person):
			nearest = person
			best = measure
	return nearest

func damage_person(person: Resident, amount: float, wildlife_kill := false, nonlethal := false, cause := "", source := Vector2.INF) -> Dictionary:
	if not person.alive:
		return {}
	var before := person.health()
	var limit := 1.0 if nonlethal else 0.0
	if person.cultivation == null:
		person.mortal_health = maxf(limit, person.mortal_health - amount)
	else:
		var absorption := person.cultivation.absorption()
		if npc_guard_bonus.is_valid():
			absorption += float(npc_guard_bonus.call(person))
		var damage := maxf(1.0, amount - 0.12 * absorption)
		var losses := person.cultivation.take_qi_damage(damage, limit)
		if losses.x > 0.0:
			person.show_hit(source, now)
			combat_visual.emit(source, person.point, &"qi_impact", losses.x)
	var damage := before - person.health()
	if damage > 0.0:
		person.show_hit(source, now)
		combat_visual.emit(source, person.point, &"impact", damage)
	if person.health() > 0.0:
		if damage > 0.0 and not nonlethal and person.cultivation != null and npc_escape.is_valid():
			npc_escape.call(person, before, source)
		return {}
	person.alive = false
	person.meditating = false
	person.path.clear()
	person.route.clear()
	living.erase(person)
	var detail := "нападение зверя" if wildlife_kill else cause
	event_recorded.emit("%s — гибель%s." % [person.person_name, " (%s)" % detail if not detail.is_empty() else ""])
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
	body.rank = person.cultivation.rank if person.cultivation != null else 0
	body.technique = person.cultivation.technique_name() if person.cultivation != null else ""
	body.beast_materials = person.beast_materials.duplicate()
	person.beast_materials.fill(0)
	return body

func add_remains(point: Vector2, name: String, silver: int, scrolls: PackedInt32Array,
		pills: PackedInt32Array, medicines: PackedInt32Array, herbs: PackedInt32Array, wildlife_kill := false) -> Dictionary:
	var body := {"point": point, "name": name, "silver": silver, "scrolls": scrolls.duplicate(),
		"pills": pills.duplicate(), "medicines": medicines.duplicate(), "herbs": herbs.duplicate(),
		"beast_materials": BeastLoot.empty(),
		"bag": false, "decays_at": now + CORPSE_DAYS * DAY, "wildlife_kill": wildlife_kill,
		"rank": -1, "technique": "", "species": "", "beast_id": -1}
	remains.append(body)
	return body

func collect_nearby_loot(speaker: Resident) -> void:
	if remains.is_empty():
		return
	var active_hunts := {}
	for person in living:
		if person.task == &"hunt" and person.hunt_target >= 0:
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

func closest_loot_collector(point: Vector2, speaker: Resident) -> Resident:
	var best := LOOT_REACH * LOOT_REACH
	var collector: Resident
	for person in nearby_bodies(point, Vector2.ONE * LOOT_REACH):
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
	if body.silver > 0:
		return true
	for key in LOOT_STACKS:
		for count in body[key]:
			if count > 0:
				return true
	return false

func markers(bounds: Rect2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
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

func merchant_route(person: Resident, origin: int) -> PackedVector2Array:
	var route := town.intercity_road.duplicate()
	if origin == 1:
		route.reverse()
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
			var destination := 1 if person.path[-1] == town.portals[1] else 0
			var new_route := merchant_route(person, 1 - destination)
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

func route_to(person: Resident, target: Vector2, dest_city: int) -> void:
	var origin := town.city_at(person.point)
	var path := barracks_exit(person.point, target)
	var point := person.point if path.is_empty() else path[-1]
	if origin >= 0 and origin != dest_city:
		var gate := gate_toward(origin, target)
		var inward := gate_inward(origin, gate) * GATE_PASS_DEPTH
		var lane := gate_lane(person, origin, gate, false)
		var inside := lane + inward
		var outside := lane - inward
		if person.task == &"camp" and (gate == Town.NORTH_GATE or gate == Town.BLACK_SOUTH_GATE):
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
	if room not in [Town.BARRACKS, Town.BLACK_BARRACKS] or town.building_at(target, 0.0) == room:
		return PackedVector2Array()
	var door: Vector2 = town.buildings[room].foot
	return PackedVector2Array([Vector2(door.x, minf(from.y, door.y - 0.5)), door + Vector2.DOWN])

func set_route(person: Resident, path: PackedVector2Array) -> void:
	var traversable := PackedVector2Array()
	var previous := person.point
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
