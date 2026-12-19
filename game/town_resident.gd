extends RefCounted

const Town = preload("res://region17_town.gd")
const Life = preload("res://lifespan.gd")
var life := Life.new()
const Cultivation = preload("res://cultivation_state.gd")
const Training = preload("res://npc_cultivation.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const Memory = preload("res://hero_memory.gd")
const Mountains = preload("res://mountain_sites.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Market = preload("res://region_market.gd")
const Merits = preload("res://sect_merits.gd")
const MORTAL := "Не культивирует"
const MORTAL_MAX_HP := 100.0
const MEAL := 1
const SUPPLIES := 2
const BEGINNER := "Сбор ци · начальная ступень"
const CORE := "Формирование ядра"
const LORD_PRACTICE_HOURS := Vector2(21.0, 4.0)
const SPEED := 1.15
const POSES_PER_ROW := 4
const WALK_POSES := [1, 2, 3, 2]
const METERS_PER_POSE := 0.25
const ROAM_STOP_RADIUS := 0.85
const GUARD_ART := 2

enum Facing { SOUTH, EAST, NORTH, WEST }

const SAVE_FIELDS := [
	"person_name", "role", "personality", "practice_hours", "meditating", "activity", "point",
	"room", "home_room", "art", "tint", "route", "next_stop", "pause", "facing", "moving",
	"walk_distance", "visits", "pause_activity", "departure_hour", "last_trip_day", "on_trip",
	"alive", "home_city", "market_city", "office", "faction", "silver", "mortal_health",
	"scrolls", "breakthrough_pills", "medicines", "herbs", "contract_city", "paid_guard",
	"managed", "task", "path", "path_index", "last_income_at", "den_order",
]
const INVENTORY_SIZES := {"breakthrough_pills": 4, "medicines": Market.INSIGHT + 1, "herbs": 4}

var social_id := -1 # Stable slot in the regional roster, rebuilt on load.
var person_name: String
var role: String
const Contract = preload("res://lord_contract.gd")
var oath := Contract.new()
var personality: String
var stage: String:
	get:
		return cultivation.title() if cultivation != null else MORTAL
var cultivation: Cultivation
var stored_artifacts := Cultivation.Equipment.empty()
var artifacts: PackedInt32Array:
	get: return stored_artifacts if cultivation == null else cultivation.gear.owned

func receive_artifact(id: int,amount := 1) -> void:
	var bag := artifacts
	bag[id] += amount
	if cultivation != null:
		cultivation.gear.auto_equip(cultivation)

var traits := Cultivation.Traits.new()
var admission := preload("res://sect_admission.gd").new()
var merits: Merits
var hidden_fruit := 0
var deserted_sects := PackedInt32Array()
var wanted_by := PackedInt32Array()
var practice_hours := Vector2.ZERO
var meditating := false
# Elapsed seconds waiting for the next off-screen update.
const PRACTICE_LIMIT := 30.0
var practice_span := -1.0
var pending_practice := 0.0
var pending_walk := 0.0
var practice_point := Vector2.INF
var practice_bonus := 0.0
var indexed_point := Vector2.INF
var room_point := Vector2.INF
var activity := ""
var point: Vector2
var room: int
var home_room: int
var art: int
var appearance: int:
	get:
		return GUARD_ART if paid_guard else art
var tint: Color
var route := PackedVector2Array()
var next_stop := 0
var pause := 0.0
var facing := Facing.SOUTH
var horse := false
var freight_carts := 0
var freight_cart: bool:
	get: return freight_carts > 0
	set(value): freight_carts = 1 if value else 0
var freight_stop := false
var travel_mode := 0
var moving := false
var walk_distance := 0.0
var strike_at := -INF
var strike_direction := Vector2.ZERO
var hurt_at := -INF
var hurt_direction := Vector2.ZERO
var visits := {}
var pause_activity := ""
var departure_hour := -1.0
var last_trip_day := -1
var last_forage_day := -1
var on_trip := false
var alive := true
var home_city := -1
var market_city := 0
var office: StringName
var faction: StringName
var silver := 0
var mortal_health := MORTAL_MAX_HP
var mortal_injury := Cultivation.Injury.new()

func injury() -> Cultivation.Injury:
	return mortal_injury if cultivation == null else cultivation.injury
var scrolls := Cultivation.empty_scrolls()
var breakthrough_pills := PackedInt32Array([0, 0, 0, 0])
var medicines := PackedInt32Array([0, 0, 0, 0, 0])
var herbs := PackedInt32Array([0, 0, 0, 0])
var known_caves := 0
var mountain_id := -1
var last_mountain_day := -1
var last_star_day := -1
var spirit_herbs := Mountains.empty_stock()
const Mines = preload("res://metal_mines.gd")
var ore := Mines.empty()
var wares := PackedInt32Array([0,0])
var industry_trip := false
var beast_materials := BeastLoot.empty()
var hunt_target := -1
var hunt_until := 0.0
var hunt_home := Vector2.INF
var contract_city := -1
var contract_kind := Market.Job.LEAF
var shift_ends_at := 0.0
var daily_needs := 0
var paid_guard := false
var ring_warning := 0.0
var guard_defending := false
var managed := false
var plan_at := 0.0
var plan_factor := 1
var task: StringName:
	set(value):
		if task != value:
			plan_at = 0.0
		task = value
var merchant_destination := -1
var merchant_duty_charged := false
var merchant_robbed := false
var memory := Memory.new()
var leaving_south_gate := false
var path := PackedVector2Array()
var path_index := 0
# Recovery is local to the current walk. The saved route still points to the original destination.
var walk_goal := Vector2.INF
var walk_best_distance := INF
var walk_stalled_for := 0.0
var walk_detour := PackedVector2Array()
var walk_detour_left := 0.0
var walk_detour_attempts := 0
var last_income_at := 0.0
var away:=false
var uid:=""
var travel_credit:=0
var origin_region := 0
var migration_day := -10
var den_order := -1
var rival: RefCounted:
	get:
		return rival_reference.get_ref() if rival_reference != null else null
	set(value):
		rival_reference = weakref(value) if value != null else null
var rival_reference: WeakRef

func _init(person: String, occupation: String, character: String, location: Vector2, frame: int,
		building := -1, cultivation := MORTAL, colors := Color.WHITE) -> void:
	person_name = person
	traits.assign_resident(person)
	role = occupation
	personality = character
	if cultivation == BEGINNER:
		self.cultivation = Cultivation.new()
	elif cultivation == CORE:
		self.cultivation = Cultivation.new(21)
	if self.cultivation != null:
		self.cultivation.traits = traits
	point = location
	room = building
	home_room = building
	art = frame
	tint = colors

func pending_fruit() -> bool:
	return life.goods[4] > hidden_fruit and Town.Roster.sect_id(faction) >= 0

func is_trading_post_keeper() -> bool:
	return alive and office != &"smith" and home_room in Town.TRADERS and room == home_room

func save_state() -> Dictionary:
	var saved := Snapshot.capture(self, SAVE_FIELDS)
	saved.horse = horse
	if freight_cart:
		saved.freight_cart = true
		saved.freight_carts = freight_carts
	if freight_stop:
		saved.freight_stop = true
	saved.life = life.save_state()
	if oath.city >= 0:
		saved.oath = oath.save_state()
	if hidden_fruit > 0:
		saved.hidden_fruit = hidden_fruit
	if not deserted_sects.is_empty():
		saved.deserted_sects = deserted_sects.duplicate()
	if not wanted_by.is_empty():
		saved.wanted_by = wanted_by.duplicate()
	if admission.branch >= 0:
		saved.admission = admission.save_state()
	if merits != null:
		saved.merits = merits.save_state()
	saved.cultivation = cultivation.save_state() if cultivation != null else null
	if cultivation == null:
		saved.traits = traits.save_state()
		saved.mortal_injury = mortal_injury.save_state()
		saved.artifacts = stored_artifacts.duplicate()
	if known_caves != 0 or last_mountain_day >= 0 or last_star_day >= 0:
		saved.last_star_day = last_star_day
		saved.known_caves = known_caves
		saved.mountain_id = mountain_id
		saved.last_mountain_day = last_mountain_day
	saved.spirit_herbs = spirit_herbs.duplicate()
	saved.ore = ore.duplicate()
	saved.wares = wares.duplicate()
	saved.industry_trip = industry_trip
	saved.beast_materials = beast_materials.duplicate()
	saved.hunt_target = hunt_target
	saved.hunt_until = hunt_until
	saved.hunt_home = hunt_home
	saved.guard_defending = guard_defending
	if ring_warning>0:
		saved.ring_warning=ring_warning
	saved.leaving_south_gate = leaving_south_gate
	saved.contract_kind = contract_kind
	if last_forage_day >= 0:
		saved.last_forage_day = last_forage_day
	saved.shift_ends_at = shift_ends_at
	if plan_at > 0.0:
		saved.plan_at = plan_at
		saved.plan_factor = plan_factor
	if pending_practice > 0.0:
		saved.pending_practice = pending_practice
	if pending_walk > 0.0:
		saved.pending_walk = pending_walk
	if daily_needs != 0:
		saved.daily_needs = daily_needs
	if away:saved.away=true
	if uid!="":saved.uid=uid
	if travel_credit:saved.travel_credit=travel_credit
	if origin_region:
		saved.origin_region=origin_region
	if migration_day >= 0:
		saved.migration_day = migration_day
	saved.merchant_destination = merchant_destination
	saved.merchant_duty_charged = merchant_duty_charged
	if merchant_robbed:
		saved.merchant_robbed = true
	if memory.visits > 0 or memory.ferry != Memory.Ferry.NONE:
		saved.memory = memory.save_state()
	return saved

func restore_state(data: Variant, day := 2147483647) -> bool:
	data = Market.expand_medicines(Cultivation.expand_scrolls(data))
	if not Snapshot.valid(self, data, SAVE_FIELDS) or not valid_saved_fields(data):
		return false
	var restored_memory := Memory.new()
	var restored_admission := preload("res://sect_admission.gd").new()
	if data.has("admission") and not restored_admission.restore_state(data.admission):
		return false
	if restored_admission.joined and data.faction != restored_admission.sect_name():
		return false
	if restored_admission.joined and restored_admission.crimson() and (data.office not in [&"crimson_pupil", &"crimson_scout", &"crimson_elder", &"crimson_head", &"smith"] or data.home_city != -1):
		return false
	if restored_admission.pending() != (data.task == &"sect_trial"):
		return false
	var restored_merits: Merits
	if (data.faction == Town.SECT_NAME and (data.office == &"disciple" or (data.office in [&"elder", &"mentor", &"sect_head", &"smith"] and data.has("merits")))) \
			or (Town.Roster.sect_id(data.faction) >= 0 and data.has("merits")):
		restored_merits = Merits.new()
		if data.has("merits") and not restored_merits.restore_state(data.merits, day):
			return false
	elif data.has("merits"):
		return false
	if data.has("memory") and not restored_memory.restore_state(data.memory):
		return false
	var known: Variant = data.get("known_caves", 0)
	var mountain: Variant = data.get("mountain_id", -1)
	var departed: Variant = data.get("last_mountain_day", -1)
	var searched: Variant = data.get("last_star_day", -1)
	if not searched is int or searched < -1 or searched > day:
		return false
	if not known is int or known < 0 or known >= (1 << Mountains.DOORS.size()):
		return false
	if not departed is int or departed < -1 or departed > day:
		return false
	if not mountain is int or mountain < -1 or mountain >= Mountains.DOORS.size():
		return false
	if (mountain >= 0) != (data.task in Mountains.VISIT_TASKS):
		return false
	if mountain >= 0:
		if (departed < 0 and searched < 0) or data.cultivation == null or (data.home_city < 0 and data.office not in [&"disciple", &"elder", &"mentor", &"sect_head", &"crimson_pupil", &"crimson_elder"]):
			return false
		var indoor: bool = data.task in Mountains.INDOOR_TASKS
		if Mountains.cave_at(data.point) != (mountain if indoor else -1):
			return false
		if indoor and ((known & (1 << mountain)) == 0 or not data.path.is_empty()):
			return false
		if not finite_number(data.pause) or data.pause < 0 or data.pause > Mountains.PRACTICE_TIME:
			return false
	var plants: Variant = data.get("spirit_herbs", Mountains.empty_stock())
	if not valid_stack(plants, Mountains.HERBS.size()):
		return false
	var metals: Variant = Mines.unpack(data.get("ore",Mines.empty()))
	if not Mines.valid(metals):
		return false
	var materials: Variant = BeastLoot.restore_stack(data.get("beast_materials", BeastLoot.empty()))
	var target_id: Variant = data.get("hunt_target", -1)
	var deadline: Variant = data.get("hunt_until", 0.0)
	var home: Variant = data.get("hunt_home", Vector2.INF)
	if not data.get("ring_warning",0.0) is float or not is_finite(data.get("ring_warning",0.0)):
		return false
	ring_warning=data.get("ring_warning",0.0)
	var defending: Variant = data.get("guard_defending", false)
	var leaving_gate: Variant = data.get("leaving_south_gate", false)
	var gathered: Variant = data.get("last_forage_day", -1)
	if not gathered is int or gathered < -1 or gathered > day:
		return false
	var saved_job: Variant = data.get("contract_kind", Market.default_saved_job(data.contract_city))
	var shift_end: Variant = data.get("shift_ends_at", 0.0)
	var factor: Variant = data.get("plan_factor", 1)
	if not factor is int or factor not in [1, 2, 4, 8]:
		return false
	var planned: Variant = data.get("plan_at", 0.0)
	if not finite_number(planned) or planned < 0.0:
		return false
	var practice_time: Variant = data.get("pending_practice", 0.0)
	var walk_time: Variant = data.get("pending_walk", 0.0)
	if not finite_number(practice_time) or practice_time < 0.0 or practice_time >= PRACTICE_LIMIT:
		return false
	if not finite_number(walk_time) or walk_time < 0.0 or walk_time >= 0.125:
		return false
	if practice_time > 0.0 and (data.cultivation == null or walk_time > 0.0):
		return false
	var origin:Variant=data.get("origin_region",0)
	if not origin is int or origin<0 or origin>20:
		return false
	var moved: Variant = data.get("migration_day", -10)
	if not moved is int or moved < -10 or moved > day:
		return false
	var destination: Variant = data.get("merchant_destination", -1)
	var duty_charged: Variant = data.get("merchant_duty_charged", false)
	var robbed: Variant = data.get("merchant_robbed", false)
	if not robbed is bool or (robbed and data.task != &"merchant"):
		return false
	if materials == null or not target_id is int or target_id < -1:
		return false
	if not finite_number(deadline) or deadline < 0.0:
		return false
	if not home is Vector2 or (home != Vector2.INF and not home.is_finite()):
		return false
	if not defending is bool or not leaving_gate is bool:
		return false
	if not Market.valid_saved_job(data.contract_city, saved_job):
		return false
	if not finite_number(shift_end) or shift_end < 0:
		return false
	var needs: Variant = data.get("daily_needs", 0)
	if not needs is int or needs < 0 or needs > (MEAL | SUPPLIES):
		return false
	if data.task == &"craft" and (shift_end <= 0 or data.home_city < 0 or not data.managed):
		return false
	if not destination is int or destination < -1 or destination >= Town.CITY_NAMES.size() or not duty_charged is bool:
		return false
	var restored_cultivation: Cultivation
	var restored_traits := Cultivation.Traits.new()
	restored_traits.assign_resident(data.person_name)
	if data.cultivation != null:
		restored_cultivation = Cultivation.new()
		restored_cultivation.traits = restored_traits
		if not restored_cultivation.restore_state(data.cultivation) or restored_cultivation.insight_day > day:
			return false
	elif data.has("traits") and not restored_traits.restore_state(data.traits):
		return false
	mortal_injury = Cultivation.Injury.new()
	if data.has("mortal_injury") and not mortal_injury.restore_state(data.mortal_injury):
		return false
	var agreement := Contract.new()
	if not agreement.restore(data.get("oath", {}), day):
		return false
	if restored_admission.joined and (restored_cultivation == null or restored_cultivation.manual_levels[restored_admission.branch] == 0):
		return false
	if agreement.city >= 0 and (restored_cultivation == null or restored_cultivation.manual_levels[agreement.book] == 0):
		return false
	if agreement.serving() and data.alive and (not data.paid_guard or data.home_city != agreement.city):
		return false
	oath = agreement
	if not data.get("horse",false) is bool:
		return false
	horse = data.get("horse",false)
	if not data.get("freight_cart",false) is bool or not data.get("freight_stop",false) is bool:
		return false
	var carts: Variant = data.get("freight_carts",int(data.get("freight_cart",false)))
	if not carts is int or carts < 0 or carts > 3 or (carts > 0) != data.get("freight_cart",false):
		return false
	if carts > 1 and data.get("industry_trip",false) != true:
		return false
	freight_carts = carts
	freight_stop = data.get("freight_stop",false)
	if freight_stop and data.task != &"merchant":
		return false
	if freight_cart and data.task not in [&"merchant",&"village_market",&"village_home"]:
		return false
	Snapshot.apply(self, data, SAVE_FIELDS)
	known_caves = known
	mountain_id = mountain
	last_mountain_day = departed
	last_star_day = searched
	spirit_herbs = plants.duplicate()
	ore = metals.duplicate()
	if not valid_stack(data.get("wares",PackedInt32Array([0,0])),2) or not data.get("industry_trip",false) is bool:
		return false
	wares = data.get("wares",PackedInt32Array([0,0])).duplicate()
	industry_trip = data.get("industry_trip",false)
	if industry_trip and (data.task != &"merchant" or data.home_city <= 0):
		return false
	beast_materials = materials
	hunt_target = target_id
	hunt_until = deadline
	hunt_home = home
	guard_defending = defending
	leaving_south_gate = leaving_gate
	contract_kind = saved_job
	last_forage_day = gathered
	shift_ends_at = shift_end
	plan_factor = factor
	plan_at = planned
	practice_span = -1.0
	pending_practice = practice_time
	pending_walk = walk_time
	practice_point = Vector2.INF
	daily_needs = needs
	if not data.get("uid","") is String or not data.get("travel_credit",0) is int or data.get("travel_credit",0)<0:return false
	uid=data.get("uid","")
	travel_credit=data.get("travel_credit",0)
	origin_region=origin
	migration_day = moved
	merchant_destination = destination
	merchant_duty_charged = duty_charged
	merchant_robbed = robbed
	memory = restored_memory
	admission = restored_admission
	merits = restored_merits
	if merits != null and merits.inner() and office == &"disciple":
		role = merits.title()
	cultivation = restored_cultivation
	if data.has("artifacts") and (cultivation != null or not Cultivation.Equipment.valid(data.artifacts)):
		return false
	stored_artifacts = Cultivation.Equipment.load_stack(data.get("artifacts",Cultivation.Equipment.empty()))
	traits = restored_traits
	if data.has("life"):
		if not data.get("away",false) is bool:return false
		away=data.get("away",false)
		if away and (alive or cultivation!=null or uid==""):return false
		if not life.restore(data.life, day, alive or away):
			return false
	else:
		life.start_resident(person_name, cultivation, 0)
		if not alive:
			life.death_day = day
	if not data.get("hidden_fruit",0) is int or data.get("hidden_fruit",0) < 0 or data.get("hidden_fruit",0) > life.goods[4]:
		return false
	var former: Variant = data.get("deserted_sects",PackedInt32Array())
	if not former is PackedInt32Array or former.size() > Town.Roster.SECT_COUNT:
		return false
	for side in former:
		if !Town.Roster.sect(side) or former.count(side) != 1:
			return false
	hidden_fruit = data.get("hidden_fruit",0)
	deserted_sects = former.duplicate()
	var notices: Variant = data.get("wanted_by",PackedInt32Array())
	if not notices is PackedInt32Array or notices.size() > former.size():
		return false
	for side in notices:
		if not alive or not former.has(side) or notices.count(side) != 1:
			return false
	wanted_by = notices.duplicate()
	rival = null
	reset_walk_recovery()
	return true

static func valid_saved_fields(data: Dictionary) -> bool:
	for key in ["route", "path"]:
		for position: Vector2 in data[key]:
			if not position.is_finite():
				return false
	if not valid_stack(data.get("scrolls"), Cultivation.MANUALS.size()):
		return false
	for field in INVENTORY_SIZES:
		if not valid_stack(data.get(field), INVENTORY_SIZES[field]):
			return false
	if not data.has("cultivation"):
		return false
	var color: Color = data.tint
	if not is_finite(color.r) or not is_finite(color.g) or not is_finite(color.b) or not is_finite(color.a):
		return false
	if data.art < 0 or data.art > 5 or data.facing < Facing.SOUTH or data.facing > Facing.WEST:
		return false
	if data.room < -1 or data.home_room < -1 or data.den_order < -1 or data.last_trip_day < -1:
		return false
	if data.home_city < -1 or data.home_city >= Town.CITY_NAMES.size() or data.market_city < 0 or data.market_city >= Town.CITY_NAMES.size():
		return false
	if data.contract_city < -1 or data.contract_city >= Town.CITY_NAMES.size() or data.silver < 0 or data.mortal_health < 0:
		return false
	if data.next_stop < 0 or (not data.route.is_empty() and data.next_stop >= data.route.size()):
		return false
	if data.path_index < 0 or (not data.path.is_empty() and data.path_index > data.path.size()):
		return false
	for index in data.visits:
		var visit: Variant = data.visits[index]
		if not index is int or index < 0 or not visit is Array or visit.size() != 2:
			return false
		if not finite_number(visit[0]) or visit[0] < 0 or not visit[1] is String:
			return false
	return true

static func finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func valid_stack(value: Variant, expected_size: int) -> bool:
	if not value is PackedInt32Array or value.size() != expected_size:
		return false
	for count in value:
		if count < 0:
			return false
	return true

static func populate() -> Array:
	var people := [
		new("Сунь Бо", "Хозяин таверны", "Радушный. Помнит, кто ушёл, не оплатив ужин.", Vector2(24662.05, 85605.15), 5, Town.TAVERN),
		new("Оу Ян", "Рыбак", "Терпеливый на воде, азартный за игральными костями.", Vector2(24654.7, 85609.4), 0, Town.TAVERN),
		new("Шэнь Лань", "Швея", "Наблюдательная. Запоминает людей по одежде.", Vector2(24656.5, 85609.5), 1, Town.TAVERN, MORTAL, Color("c7ab96")),
		new("Тан Цю", "Лодочник", "Суеверный. Перед выходом всегда считает вёсла дважды.", Vector2(24658.3, 85609.35), 0, Town.TAVERN, MORTAL, Color("b9c9b9")),
		new("Цай Мэй", "Торговка чаем", "Общительная. Всегда знает, кто недавно прибыл в порт.", Town.TAVERN_TEA_STALL, 1, Town.TAVERN),
		new("Пэй Шань", "Плотник", "Обстоятельный. Сначала проверяет, потом обещает.", Vector2(24666.15, 85609.55), 0, Town.TAVERN, MORTAL, Color("ccd0ad")),
		new("Гу Жун", "Посыльная", "Нетерпеливая. Знает все короткие пути между домами.", Vector2(24667.6, 85609.37), 1, Town.TAVERN, MORTAL, Color("d2c7ae")),
		new("Чэн Ху", "Грузчик", "Задиристый. Своих товарищей в обиду не даёт.", Vector2(24659.5, 85606.2), 0, Town.TAVERN, MORTAL, Color("cbb7af")),
		new("Яо Су", "Переписчица", "Рассеянная в быту и щепетильная в работе.", Vector2(24662.1, 85607.65), 1, Town.TAVERN, MORTAL, Color("a9c5e0")),
		new("Вэй Чжун", "Путник", "Молчаливый. С расспросами обращается только к хозяину.", Vector2(24659.4, 85608.4), 0, Town.TAVERN, MORTAL, Color("aaaabe")),
		new("Хэ Сяо", "Мастерица фонарей", "Любопытная. Любит истории о странствующих культиваторах.", Vector2(24655.6, 85604.6), 1, Town.TAVERN, MORTAL, Color("c7a7ca")),
		new("Ло Вэнь", "Хозяйка лавки алхимика", "Дотошная. Перевешивает травы при каждом заказе.", Vector2(24656.6, 85591.4), 1, Town.ALCHEMIST),
		new("Цинь Цзе", "Смотритель торгового поста", "Деловитый. Охотно меняет товар на сведения о дороге.", Vector2(24695, 85591.2), 0, Town.TRADE),
		new("Линь Шоу", "Лорд города", "Сдержанный и бережливый. Лично разбирает споры о долгах.", Vector2(24676.8, 85591.4), 3, Town.LORD_HOUSE, CORE),
		new("Линь Цин", "Дочь лорда", "Упорная. Ведёт записи о каждой тренировке.", Vector2(24674.4, 85590.9), 4, Town.LORD_HOUSE, BEGINNER),
		new("Линь Юэ", "Племянница лорда", "Изобретательная. Легко меняет подход, когда упражнение не даётся.", Vector2(24681.6, 85590.9), 4, Town.LORD_HOUSE, BEGINNER, Color("cdc3d9")),
		new("Хань Ши", "Начальник караула", "Прямолинейный. Проверяет засовы перед сменой.", Vector2(24693.6, 85610.1), 2, Town.BARRACKS),
		new("Чжао Мин", "Стражник", "Бдительный. Спрашивает незнакомцев, откуда они пришли.", Town.GATE + Vector2(-Town.GUARD_POST_X, -Town.GUARD_POST_INSET), 2),
		new("У Цзянь", "Стражник", "Добродушный. Узнаёт постоянных рыбаков издалека.", Town.GATE + Vector2(Town.GUARD_POST_X, -Town.GUARD_POST_INSET), 2, -1, MORTAL, Color("bfceb9")),
	]
	var itineraries := [
		[new("Лю Хуа", "Горожанка", "Разговорчивая. Носит новости с пристани на рынок.", Vector2(24656, 85596), 1),
			[Vector2(24668, 85596), Vector2(24682, 85596), Vector2(24697, 85596), Vector2(24697, 85598), Vector2(24656, 85598)], 0.4],
		[new("Ду Мо", "Горожанин", "Медлительный. После работы подолгу бродит возле ворот.", Vector2(24674, 85618), 0),
			[Vector2(24674, 85597), Vector2(24683, 85597), Vector2(24683, 85617)], 1.8],
		[new("Бай Нин", "Горожанка", "Независимая. Знает, у кого можно раздобыть морскую соль.", Vector2(24677, 85615), 1, -1, MORTAL, Color("c8af97")),
			[Vector2(24686, 85615), Vector2(24694, 85615), Vector2(24694, 85618), Vector2(24677, 85618)], 2.4],
	]
	for itinerary in itineraries:
		var resident = itinerary[0]
		resident.route = PackedVector2Array(itinerary[1] + [resident.point])
		resident.pause = itinerary[2]
		people.append(resident)
	for resident in people:
		match resident.person_name:
			"Линь Шоу": resident.practice_hours = LORD_PRACTICE_HOURS
			"Линь Цин": resident.practice_hours = Vector2(5, 13)
			"Линь Юэ": resident.practice_hours = Vector2(14, 21)
			"Лю Хуа": resident.visits = {2: [4.0, "Расспрашивает о новостях у торгового поста"]}
			"Ду Мо": resident.visits = {2: [4.0, "Отдыхает возле ворот"]}
			"Бай Нин": resident.visits = {1: [3.0, "Договаривается о поставке соли"]}
			"Пэй Шань":
				resident.departure_hour = 10.0
				resident.route = PackedVector2Array([
					Vector2(24661, 85609.55), Vector2(24661, 85616), Vector2(24676, 85616),
					Vector2(24661, 85616), Vector2(24661, 85609.55), resident.point,
				])
				resident.visits = {2: [6.0, "Проверяет дерево и крепления возле ворот"]}
	return people

func training_ability() -> int:
	return Training.training_ability(cultivation)

func practice_activity(fallback: String) -> String:
	var id := training_ability()
	if id < 0:
		return fallback
	var kind := "атаку" if Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK else "защиту"
	return "Тренирует %s · %s" % [kind, Cultivation.ability_definition(id).name]

func practice(days: float, terrain_bonus: float) -> void:
	var prepared := cultivation.breakthrough >= Cultivation.BREAKTHROUGH_TARGET
	Training.practice(cultivation,days,life.today,terrain_bonus)
	if not prepared and cultivation.breakthrough >= Cultivation.BREAKTHROUGH_TARGET:
		plan_at = 0.0

func advance(delta: float, hour: float, days: float, day: int, terrain_bonus := 0.0, steer := Callable()) -> void:
	moving = false
	meditating = cultivation != null and practice_hours.x != practice_hours.y and fposmod(
		hour - practice_hours.x, 24.0
	) < fposmod(practice_hours.y - practice_hours.x, 24.0)
	if meditating:
		reset_walk_recovery()
		activity = practice_activity("Медитирует")
		practice(days, terrain_bonus)
		return
	activity = occupation_at(hour)
	if route.is_empty():
		reset_walk_recovery()
		return
	if departure_hour >= 0.0 and not on_trip:
		if hour < departure_hour or hour >= 20.0 or day == last_trip_day:
			reset_walk_recovery()
			return
		last_trip_day = day
		on_trip = true
	if pause > 0.0:
		reset_walk_recovery()
		pause -= delta
		activity = pause_activity if not pause_activity.is_empty() else activity
		return
	activity = "Идёт по своим делам"
	var target := route[next_stop]
	var speed := walking_speed()
	var step: Vector2 = steer.call(self, target, speed * delta) if steer.is_valid() else target
	walk_toward(step, delta, speed)
	if point == target or (steer.is_valid() and point.distance_squared_to(target) <= ROAM_STOP_RADIUS * ROAM_STOP_RADIUS):
		var stop: Array = visits.get(next_stop, [0.8, ""])
		pause = stop[0]
		pause_activity = stop[1]
		next_stop = (next_stop + 1) % route.size()
		if departure_hour >= 0.0 and next_stop == 0:
			on_trip = false

func reset_walk_recovery() -> void:
	walk_goal = Vector2.INF
	walk_best_distance = INF
	walk_stalled_for = 0.0
	walk_detour.clear()
	walk_detour_left = 0.0
	walk_detour_attempts = 0

func walking_speed() -> float:
	return SPEED if cultivation == null else SPEED * cultivation.movement_speed_multiplier()

func walk_toward(target: Vector2, delta: float, speed: float) -> void:
	var travel := target - point
	var last := point
	point = point.move_toward(target, speed * delta)
	moving = point != last
	if moving:
		face_direction(travel)
		walk_distance = fposmod(walk_distance + last.distance_to(point), METERS_PER_POSE * WALK_POSES.size())

func face_direction(direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	if absf(direction.x) > absf(direction.y):
		facing = Facing.EAST if direction.x > 0.0 else Facing.WEST
	else:
		facing = Facing.SOUTH if direction.y > 0.0 else Facing.NORTH

func show_strike(target: Vector2, release: float) -> void:
	strike_at = release
	strike_direction = point.direction_to(target)
	face_direction(strike_direction)
	meditating = false

func show_hit(source: Vector2, time: float) -> void:
	hurt_at = time
	hurt_direction = source.direction_to(point) if source.is_finite() else Vector2.ZERO

func begin_cultivation(index: int) -> void:
	if cultivation == null:
		cultivation = Cultivation.new(1, 1.0, false)
		cultivation.traits = traits
		cultivation.injury = mortal_injury
		cultivation.qi = minf(cultivation.qi, cultivation.max_qi())
		cultivation.gear.owned = stored_artifacts
		stored_artifacts = Cultivation.Equipment.empty()
	cultivation.learn_manual(index)
	cultivation.gear.auto_equip(cultivation)

func health() -> float:
	return mortal_health if cultivation == null else cultivation.hp

func strength() -> float:
	return 18.0 * mortal_injury.capacity_multiplier() if cultivation == null else cultivation.attack()

func pose_index(allow_walking: bool) -> int:
	var row := Facing.EAST if facing == Facing.WEST else facing
	var column := 0
	if allow_walking and moving:
		var phase := int(walk_distance / METERS_PER_POSE) % WALK_POSES.size()
		column = WALK_POSES[phase]
	return row * POSES_PER_ROW + column

func occupation_at(hour: float) -> String:
	if is_gate_guard() or role == "Начальник караула":
		return "На службе"
	if hour < 6.0 or hour >= 22.0:
		return "Отдыхает"
	if office == &"smith":
		return "Работает в кузнице"
	match home_room:
		Town.TAVERN:
			return "Принимает гостей" if art == 5 else "Проводит время в таверне"
		Town.ALCHEMIST: return "Занимается травами и мануалами"
		Town.TRADE: return "Ведёт учёт грузов"
		Town.LORD_HOUSE: return "Занимается делами дома"
	return "Отдыхает"

func is_gate_guard() -> bool:
	return role == "Стражник"
