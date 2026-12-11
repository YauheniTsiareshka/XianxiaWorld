extends RefCounted

const Town = preload("res://region17_town.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Market = preload("res://region_market.gd")
const MORTAL := "Не культивирует"
const MORTAL_MAX_HP := 100.0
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
const INVENTORY_SIZES := {"scrolls": 3, "breakthrough_pills": 2, "medicines": 4, "herbs": 4}

var person_name: String
var role: String
var personality: String
var stage: String:
	get:
		return cultivation.title() if cultivation != null else MORTAL
var cultivation: Cultivation
var practice_hours := Vector2.ZERO
var meditating := false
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
var on_trip := false
var alive := true
var home_city := -1
var market_city := 0
var office: StringName
var faction: StringName
var silver := 0
var mortal_health := MORTAL_MAX_HP
var scrolls := PackedInt32Array([0, 0, 0])
var breakthrough_pills := PackedInt32Array([0, 0])
var medicines := PackedInt32Array([0, 0, 0, 0])
var herbs := PackedInt32Array([0, 0, 0, 0])
var beast_materials := BeastLoot.empty()
var hunt_target := -1
var hunt_until := 0.0
var hunt_home := Vector2.INF
var contract_city := -1
var contract_kind := Market.Job.COMMON
var shift_ends_at := 0.0
var paid_guard := false
var guard_defending := false
var managed := false
var task: StringName
var merchant_destination := -1
var merchant_duty_charged := false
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
	role = occupation
	personality = character
	if cultivation == BEGINNER:
		self.cultivation = Cultivation.new()
	elif cultivation == CORE:
		self.cultivation = Cultivation.new(21)
	point = location
	room = building
	home_room = building
	art = frame
	tint = colors

func is_trading_post_keeper() -> bool:
	return alive and home_room in [Town.TRADE, Town.BLACK_TRADE] and room == home_room

func save_state() -> Dictionary:
	var saved := Snapshot.capture(self, SAVE_FIELDS)
	saved.cultivation = cultivation.save_state() if cultivation != null else null
	saved.beast_materials = beast_materials.duplicate()
	saved.hunt_target = hunt_target
	saved.hunt_until = hunt_until
	saved.hunt_home = hunt_home
	saved.guard_defending = guard_defending
	saved.leaving_south_gate = leaving_south_gate
	saved.contract_kind = contract_kind
	saved.shift_ends_at = shift_ends_at
	saved.merchant_destination = merchant_destination
	saved.merchant_duty_charged = merchant_duty_charged
	return saved

func restore_state(data: Variant) -> bool:
	if not Snapshot.valid(self, data, SAVE_FIELDS) or not valid_saved_fields(data):
		return false
	var materials: Variant = data.get("beast_materials", BeastLoot.empty())
	var target_id: Variant = data.get("hunt_target", -1)
	var deadline: Variant = data.get("hunt_until", 0.0)
	var home: Variant = data.get("hunt_home", Vector2.INF)
	var defending: Variant = data.get("guard_defending", false)
	var leaving_gate: Variant = data.get("leaving_south_gate", false)
	var saved_job: Variant = data.get("contract_kind", Market.default_saved_job(data.contract_city))
	var shift_end: Variant = data.get("shift_ends_at", 0.0)
	var destination: Variant = data.get("merchant_destination", -1)
	var duty_charged: Variant = data.get("merchant_duty_charged", false)
	if not valid_stack(materials, BeastLoot.NAMES.size()) or not target_id is int or target_id < -1:
		return false
	if not finite_number(deadline) or deadline < 0.0:
		return false
	if not home is Vector2 or (home != Vector2.INF and not home.is_finite()):
		return false
	if not defending is bool or not leaving_gate is bool:
		return false
	if not saved_job is int or saved_job < Market.Job.COMMON or saved_job > Market.Job.LEGACY:
		return false
	if not finite_number(shift_end) or shift_end < 0:
		return false
	if not destination is int or destination < -1 or destination > 1 or not duty_charged is bool:
		return false
	var restored_cultivation: Cultivation
	if data.cultivation != null:
		restored_cultivation = Cultivation.new()
		if not restored_cultivation.restore_state(data.cultivation):
			return false
	Snapshot.apply(self, data, SAVE_FIELDS)
	beast_materials = materials.duplicate()
	hunt_target = target_id
	hunt_until = deadline
	hunt_home = home
	guard_defending = defending
	leaving_south_gate = leaving_gate
	contract_kind = saved_job
	shift_ends_at = shift_end
	merchant_destination = destination
	merchant_duty_charged = duty_charged
	cultivation = restored_cultivation
	rival = null
	reset_walk_recovery()
	return true

static func valid_saved_fields(data: Dictionary) -> bool:
	for key in ["route", "path"]:
		for position: Vector2 in data[key]:
			if not position.is_finite():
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
	if data.home_city < -1 or data.home_city > 1 or data.market_city < 0 or data.market_city > 1:
		return false
	if data.contract_city < -1 or data.contract_city > 1 or data.silver < 0 or data.mortal_health < 0:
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

func advance(delta: float, hour: float, days: float, day: int, terrain_bonus := 0.0, steer := Callable()) -> void:
	moving = false
	meditating = cultivation != null and practice_hours.x != practice_hours.y and fposmod(
		hour - practice_hours.x, 24.0
	) < fposmod(practice_hours.y - practice_hours.x, 24.0)
	if meditating:
		reset_walk_recovery()
		activity = "Медитирует"
		cultivation.practice(days, 1.0, terrain_bonus)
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
	cultivation.learn_manual(index)

func health() -> float:
	return mortal_health if cultivation == null else cultivation.hp

func strength() -> float:
	return 18.0 if cultivation == null else cultivation.attack()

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
	match home_room:
		Town.TAVERN:
			return "Принимает гостей" if art == 5 else "Проводит время в таверне"
		Town.ALCHEMIST: return "Занимается травами и мануалами"
		Town.TRADE: return "Ведёт учёт грузов"
		Town.LORD_HOUSE: return "Занимается делами дома"
	return "Отдыхает"

func is_gate_guard() -> bool:
	return role == "Стражник"
