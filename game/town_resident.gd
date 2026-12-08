extends RefCounted

const Town = preload("res://region17_town.gd")
const Cultivation = preload("res://cultivation_state.gd")
const MORTAL := "Не культивирует"
const BEGINNER := "Сбор ци · начальная ступень"
const CORE := "Формирование ядра"
const SPEED := 1.15
const POSES_PER_ROW := 4
const WALK_POSES := [1, 2, 3, 2]
const METERS_PER_POSE := 0.25

enum Facing { SOUTH, EAST, NORTH, WEST }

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
var tint: Color
var route := PackedVector2Array()
var next_stop := 0
var pause := 0.0
var facing := Facing.SOUTH
var moving := false
var walk_distance := 0.0
var visits := {}
var pause_activity := ""
var departure_hour := -1.0
var last_trip_day := -1
var on_trip := false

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

static func populate() -> Array:
	var people := [
		new("Сунь Бо", "Хозяин таверны", "Радушный. Помнит, кто ушёл, не оплатив ужин.", Vector2(24662.05, 85605.15), 5, Town.TAVERN),
		new("Оу Ян", "Рыбак", "Терпеливый на воде, азартный за игральными костями.", Vector2(24654.7, 85609.4), 0, Town.TAVERN),
		new("Шэнь Лань", "Швея", "Наблюдательная. Запоминает людей по одежде.", Vector2(24656.5, 85609.5), 1, Town.TAVERN, MORTAL, Color("c7ab96")),
		new("Тан Цю", "Лодочник", "Суеверный. Перед выходом всегда считает вёсла дважды.", Vector2(24658.3, 85609.35), 0, Town.TAVERN, MORTAL, Color("b9c9b9")),
		new("Цай Мэй", "Торговка чаем", "Общительная. Всегда знает, кто недавно прибыл в порт.", Vector2(24664, 85609.45), 1, Town.TAVERN),
		new("Пэй Шань", "Плотник", "Обстоятельный. Сначала проверяет, потом обещает.", Vector2(24666.15, 85609.55), 0, Town.TAVERN, MORTAL, Color("ccd0ad")),
		new("Гу Жун", "Посыльная", "Нетерпеливая. Знает все короткие пути между домами.", Vector2(24667.6, 85609.37), 1, Town.TAVERN, MORTAL, Color("d2c7ae")),
		new("Чэн Ху", "Грузчик", "Задиристый. Своих товарищей в обиду не даёт.", Vector2(24659.5, 85606.2), 0, Town.TAVERN, MORTAL, Color("cbb7af")),
		new("Яо Су", "Переписчица", "Рассеянная в быту и щепетильная в работе.", Vector2(24662.1, 85607.65), 1, Town.TAVERN, MORTAL, Color("a9c5e0")),
		new("Вэй Чжун", "Путник", "Молчаливый. С расспросами обращается только к хозяину.", Vector2(24659.4, 85608.4), 0, Town.TAVERN, MORTAL, Color("aaaabe")),
		new("Хэ Сяо", "Мастерица фонарей", "Любопытная. Любит истории о странствующих культиваторах.", Vector2(24655.6, 85604.6), 1, Town.TAVERN, MORTAL, Color("c7a7ca")),
		new("Ло Вэнь", "Хозяйка лавки алхимика", "Дотошная. Перевешивает травы при каждом заказе.", Vector2(24656.6, 85591.4), 1, Town.ALCHEMIST),
		new("Цинь Цзе", "Смотритель торгового поста", "Деловитый. Охотно меняет товар на сведения о дороге.", Vector2(24695, 85591.2), 0, Town.TRADE),
		new("Линь Шоу", "Лорд города", "Сдержанный и бережливый. Лично разбирает споры о долгах.", Vector2(24678, 85591.4), 3, Town.LORD_HOUSE, CORE),
		new("Линь Цин", "Дочь лорда", "Упорная. Ведёт записи о каждой тренировке.", Vector2(24674.4, 85590.9), 4, Town.LORD_HOUSE, BEGINNER),
		new("Линь Юэ", "Племянница лорда", "Изобретательная. Легко меняет подход, когда упражнение не даётся.", Vector2(24681.6, 85590.9), 4, Town.LORD_HOUSE, BEGINNER, Color("cdc3d9")),
		new("Хань Ши", "Начальник караула", "Прямолинейный. Проверяет засовы перед сменой.", Vector2(24693.6, 85610.1), 2, Town.BARRACKS),
		new("Чжао Мин", "Стражник", "Бдительный. Спрашивает незнакомцев, откуда они пришли.", Vector2(24669.75, 85621.1), 2),
		new("У Цзянь", "Стражник", "Добродушный. Узнаёт постоянных рыбаков издалека.", Vector2(24674.25, 85621.1), 2, -1, MORTAL, Color("bfceb9")),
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
			"Линь Шоу": resident.practice_hours = Vector2(21, 4)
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

func advance(delta: float, hour: float, days: float, day: int) -> void:
	moving = false
	meditating = cultivation != null and practice_hours.x != practice_hours.y and fposmod(
		hour - practice_hours.x, 24.0
	) < fposmod(practice_hours.y - practice_hours.x, 24.0)
	if meditating:
		activity = "Медитирует"
		cultivation.practice(days, 1.0)
		return
	activity = occupation_at(hour)
	if route.is_empty():
		return
	if departure_hour >= 0.0 and not on_trip:
		if hour < departure_hour or hour >= 20.0 or day == last_trip_day:
			return
		last_trip_day = day
		on_trip = true
	if pause > 0.0:
		pause -= delta
		activity = pause_activity if not pause_activity.is_empty() else activity
		return
	activity = "Идёт по своим делам"
	var target := route[next_stop]
	var travel := target - point
	var last := point
	point = point.move_toward(target, SPEED * delta)
	moving = point != last
	if moving:
		if absf(travel.x) > absf(travel.y):
			facing = Facing.EAST if travel.x > 0.0 else Facing.WEST
		else:
			facing = Facing.SOUTH if travel.y > 0.0 else Facing.NORTH
		walk_distance = fposmod(walk_distance + last.distance_to(point), METERS_PER_POSE * WALK_POSES.size())
	if point == target:
		var stop: Array = visits.get(next_stop, [0.8, ""])
		pause = stop[0]
		pause_activity = stop[1]
		next_stop = (next_stop + 1) % route.size()
		if departure_hour >= 0.0 and next_stop == 0:
			on_trip = false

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
