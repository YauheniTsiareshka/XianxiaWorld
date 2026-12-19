extends RefCounted

const Resident = preload("res://town_resident.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Town = preload("res://region17_town.gd")
const FIRE := Cultivation.FIRE
const STEEL := Cultivation.STEEL
const VINE := Cultivation.VINE
const COLORS := {FIRE: Color("ffac8b"), STEEL: Color("b4d6ff"), VINE: Color("b5f7a3")}
const TITLES := {&"smith": "Кузнец секты", &"sect_head": "Глава секты", &"elder": "Старейшина", &"mentor": "Наставник", &"disciple": "Ученик"}
const DUTIES := {
	&"sect_head": "Принимает посетителей", &"elder": "Проверяет записи ветви",
	&"mentor": "Готовит следующий урок", &"disciple": "Убирает двор",
}
# Positions are relative to the centre of the mosaic. Leave the main steps open.
const ROSTER := {
	"Юй Тяньхэ": [&"sect_head", STEEL, 28, 3, Vector2(-1.6,-3.6), "Знает по имени каждого ученика."],
	"Дань Хун": [&"elder", FIRE, 24, 5, Vector2(-3.65,-2.1), "Помнит, как сгорел старый зал."],
	"Гао Шань": [&"elder", STEEL, 23, 3, Vector2(3.65,-2.1), "Звонит в утренний колокол уже сорок лет."],
	"Су Жун": [&"elder", VINE, 22, 3, Vector2(1.6,-3.6), "Вырастила сад из одного черенка."],
	"Чи Ян": [&"mentor", FIRE, 15, 4, Vector2(-3.25,0.3), "Учит удерживать пламя на кончике пальца."],
	"Те Мин": [&"mentor", STEEL, 17, 0, Vector2(3.25,0.3), "Считает дыхание в такт колоколу."],
	"Му Цин": [&"mentor", VINE, 13, 1, Vector2(0,-1.25), "Вместо следов на песке оставляет листья."],
	"Ань Чэнь": [&"disciple", FIRE, 3, 0, Vector2(-2.85,2.85), "Дважды прожёг рукав за одно занятие."],
	"Цзинь Бо": [&"disciple", STEEL, 5, 4, Vector2(2.85,2.85), "Хочет однажды заменить старшего у колокола."],
	"Лу Ин": [&"disciple", VINE, 7, 4, Vector2(0,3.8), "Ищет товарища, пропавшего в Области Журавля."],
	"Ши Ган": [&"smith", STEEL, 15, 3, Vector2(-7.0,1.0), "Следит за горном и обучает учеников разбирать руду."],
}

enum Period { REST, PRACTICE, LESSON, DUTY }
var members: Dictionary[String, Resident] = {}
var active_lessons: Dictionary[Resident, Resident] = {}

const LESSONS := {
	FIRE: "Сначала научись держать искру на ладони. «Искра солнца» достанет цель за двенадцать метров, но за каждый удар придётся отдать много ци.",
	STEEL: "На пятом уровне освоения откроется «Стальная чешуя». Подними её до первого удара. Пока чешуя держится, успеешь подойти вплотную.",
	VINE: "На тринадцатом уровне освоения лоза перенесёт тебя на двадцать восемь метров. Заранее приглядись, где можно приземлиться.",
}

static func school_of(person: Resident) -> int:
	if ROSTER.has(person.person_name):
		return ROSTER[person.person_name][1]
	return person.admission.branch

func dialogue(person: Resident, searched: bool) -> Array:
	var branch := school_of(person)
	var school: String = Cultivation.MANUALS[branch].name
	var clue := "От развилки ученики разошлись по всей Области Журавля. У каждого был мануал одной из трёх ветвей. Поищи следы у дорог и в глуши."
	if searched:
		clue = "Некоторые из наших товарищей погибли. Если найдёшь их мануалы, сохрани знания трёх ветвей."
	match person.office:
		&"sect_head":
			return ["Подойди к мозаике. Видишь три знака вокруг одного лотоса?", [
				["Почему у секты три ветви?", "Огонь учит силе удара, сталь — стойкости, лоза — движению. У каждой ветви свой старейшина. Все три пути ведут к Созданию Ядра."],
				["Когда можно увидеть занятия?", "С шести до десяти мы медитируем. Затем до двух часов дня наставники учат во дворе. В шесть вечера вновь садимся на круг."],
			]]
		&"elder":
			var mentor := find_member(&"mentor", branch)
			var teacher := "Наставник нашей ветви погиб." if mentor == null else "Наш наставник — %s. Ищи во дворе с десяти до двух." % mentor.person_name
			return ["Я храню мануал «%s». Хочешь узнать о нашей ветви?" % school, [
				["Чему учит ваша ветвь?", LESSONS[branch]],
				["Кто ведёт занятия?", teacher],
			]]
		&"mentor":
			var pupil := find_member(&"disciple", branch)
			var report := "Того, кого я учил, уже нет с нами."
			if pupil != null:
				var skill := Cultivation.ability_id(branch, Cultivation.AbilityType.ATTACK)
				report = "%s осваивает приём «%s». Уровень мастерства — %d. До следующего уровня осталось %s ед. опыта." % [
					pupil.person_name, Cultivation.ability_definition(skill).name, pupil.cultivation.ability_mastery(skill),
					("%.1f" % (pupil.cultivation.ability_mastery_target(skill) - pupil.cultivation.ability_progress(skill))).replace(".", ",")]
			return ["Я преподаю технику «%s». Начинаем с первого приёма." % school, [
				["Как применять эту технику?", LESSONS[branch]],
				["Как идут дела у ученика?", report],
			]]
	var guide := find_member(&"mentor", branch)
	var training := "После гибели наставника я повторяю всё по памяти." if guide == null else "Мой наставник — %s. Мы встречаемся на мозаике каждый день в десять и вместе отрабатываем первый приём." % guide.person_name
	return ["Я изучаю технику «%s». Ты тоже пришёл сюда по дороге от развилки?" % school, [
		["Кто тебя обучает?", training],
		["Что случилось с пропавшими учениками?", clue],
	]]

static func belongs(person: Resident) -> bool:
	return person != null and person.faction == Town.SECT_NAME

func populate(add_person: Callable) -> void:
	members.clear()
	for identity: String in ROSTER:
		var spec: Array = ROSTER[identity]
		var office: StringName = spec[0]
		var branch: int = spec[1]
		var rank: int = spec[2]
		var seat: Vector2 = Town.SECT_COURT + spec[4]
		var person := Resident.new(identity, TITLES[office], spec[5], seat, spec[3])
		person.faction = StringName(Town.SECT_NAME)
		person.office = office
		if office == &"disciple":
			person.merits = Resident.Merits.new()
		person.managed = true
		person.task = &"sect"
		person.tint = Color("ffe6a4") if office == &"sect_head" else COLORS[branch]
		person.cultivation = Cultivation.new(rank, 1.0, false)
		person.cultivation.traits = person.traits
		person.cultivation.manual_levels[branch] = rank
		person.cultivation.select_manual(branch)
		for kind in 3:
			var id := Cultivation.ability_id(branch, kind)
			if person.cultivation.knows_ability(id):
				person.cultivation.ability_levels[id] = maxi(1, rank - Cultivation.ABILITY_UNLOCK_LEVELS[kind])
		person.activity = "Утренняя медитация"
		person.meditating = true
		members[identity] = person
		add_person.call(person)

func restore(people: Array[Resident], add_person: Callable, rebuilt := false) -> bool:
	members.clear()
	active_lessons.clear()
	var founders := 0
	for person in people:
		if not belongs(person):
			if person.deserted_sects.has(Town.Roster.BRANCHES) and ROSTER.has(person.person_name):
				founders += 1
			continue
		var identity := person.person_name
		if members.has(identity) or person.cultivation == null:
			return false
		if ROSTER.has(identity) and not person.admission.joined:
			if (person.office != ROSTER[identity][0] and person.office not in [&"elder", &"sect_head", &"smith"]) or person.cultivation.manual_levels[ROSTER[identity][1]] == 0:
				return false
			founders += 1
		elif not person.admission.three_branches_member() or person.office not in [&"disciple", &"elder", &"sect_head", &"smith"] or person.cultivation.manual_levels[person.admission.branch] == 0:
			return false
		members[identity] = person
	# After a siege the founding council dispersed. New pupils keep their own IDs.
	if rebuilt:
		return true
	# Old campaigns have no sect records. Append after all old IDs, including the dead.
	if members.is_empty():
		populate(add_person)
		return true
	return founders == ROSTER.size() or (founders == ROSTER.size()-1 and not members.has("Ши Ган"))

func admit(person: Resident) -> void:
	person.merits = Resident.Merits.new()
	var branch := person.admission.branch
	person.begin_cultivation(branch)
	person.cultivation.select_manual(branch)
	person.office = &"disciple"
	person.faction = StringName(Town.SECT_NAME)
	person.role = person.merits.title()
	person.task = &"sect"
	person.activity = "Принят во внешние ученики"
	person.meditating = false
	person.tint = Color.WHITE
	members[person.person_name] = person

func find_member(office: StringName, branch := -1) -> Resident:
	for person in members.values():
		if person.alive and person.office == office and (branch < 0 or school_of(person) == branch):
			return person
	return null

static func period(hour: float) -> Period:
	if hour < 6.0 or hour >= 21.0:
		return Period.REST
	if hour < 10.0 or hour >= 18.0:
		return Period.PRACTICE
	return Period.LESSON if hour < 14.0 else Period.DUTY

# New recruits normally meditate in rows behind their branch. While a daily
# formation task is pending, lend them a free place inside the mosaic.
const FORMATION_SPOTS := [
	Vector2(-1.6,2.7), Vector2(1.6,2.7), Vector2(-0.55,2.7), Vector2(0.55,2.7),
	Vector2(-1.3,3.8), Vector2(1.3,3.8), Vector2(-2.2,0), Vector2(2.2,0),
	Vector2(-1.1,0), Vector2(1.1,0), Vector2(-2.2,-1.3), Vector2(2.2,-1.3),
	Vector2(-1.1,-1.3), Vector2(1.1,-1.3), Vector2(0,-2.5),
	Vector2(-1.5,-2.5), Vector2(1.5,-2.5), Vector2(0,-3.75),
]
var formation: Dictionary[Resident, Vector2] = {}

func plan_formation(hour: float, visitor: Vector2) -> void:
	if period(hour) != Period.PRACTICE:
		formation.clear()
		return
	var waiting: Array[Resident] = []
	var taken := {}
	var count := {}
	for p: Resident in members.values():
		if not p.alive or not p.admission.joined:
			continue
		var branch := p.admission.branch
		count[branch] = count.get(branch, 0) + 1
		if count[branch] <= 3 or p.task != &"sect" or p.merits == null or p.merits.task != Resident.Merits.Task.COURT:
			continue
		if formation.has(p) and visitor.distance_to(formation[p]) > 0.85:
			taken[formation[p]] = p
		else:
			waiting.append(p)
	formation.clear()
	for point: Vector2 in taken:
		formation[taken[point]] = point
	if waiting.is_empty():
		return
	# Prioritize those waiting longest. A blocked pupil never monopolizes
	# the next session, as all places are released after practice.
	waiting.sort_custom(func(a: Resident, b: Resident) -> bool:
		return a.merits.claimed[Resident.Merits.Task.COURT] < b.merits.claimed[Resident.Merits.Task.COURT])
	var index := 0
	for offset: Vector2 in FORMATION_SPOTS:
		var point := Town.SECT_COURT + offset
		if taken.has(point) or visitor.distance_to(point) <= 0.85:
			continue
		formation[waiting[index]] = point
		index += 1
		if index == waiting.size():
			break

func station(person: Resident, phase: Period, visitor: Vector2) -> Vector2:
	if phase == Period.PRACTICE and formation.has(person):
		return formation[person]
	if person.admission.joined:
		var number := 0
		for pupil in members.values():
			if pupil == person:
				break
			if pupil.alive and pupil.admission.joined and pupil.admission.branch == person.admission.branch:
				number += 1
		var lane: float = {FIRE: -1.0, STEEL: 1.0, VINE: 0.0}[person.admission.branch]
		var row := floorf(number / 3.0)
		var x := lane * 3.2 + (number % 3 - 1) * 1.05
		var y := 1.38 if phase in [Period.LESSON, Period.PRACTICE] else 4.65
		return Town.SECT_COURT + Vector2(x, y if row == 0 else 5.2 + row)
	var seat: Vector2 = ROSTER[person.person_name][4]
	if phase == Period.PRACTICE:
		return Town.SECT_COURT + seat
	if person.office == &"sect_head":
		return Town.SECT_COURT + (Vector2(-5.6,-2.4) if phase == Period.REST else Vector2(-2.8,-3.7))
	var lane: float = {FIRE: -1.0, STEEL: 1.0, VINE: 0.0}[school_of(person)]
	if phase == Period.LESSON:
		var row: float = {&"elder": -2.0, &"mentor": 0.25, &"disciple": 2.45}[person.office]
		var spot := Town.SECT_COURT + Vector2(lane * 4.2, row)
		# Let a visitor meditate on the lotus without blocking a lesson.
		if visitor.distance_squared_to(spot) < 0.85 * 0.85:
			spot.x += 1.0 if visitor.x <= spot.x else -1.0
		return spot
	if phase == Period.REST:
		var row: float = {&"elder": -2.0, &"mentor": 0.0, &"disciple": 2.0}[person.office]
		return Town.SECT_COURT + Vector2(lane * 6.5 + 1.9, row)
	var row: float = {&"elder": -1.65, &"mentor": 1.3, &"disciple": 5.4}[person.office]
	return Town.SECT_COURT + Vector2(lane * 6.0, row)

func decide(person: Resident, hour: float, visitor: Vector2, route: Callable) -> void:
	var phase := period(hour)
	if person.office == &"smith":
		var bench: Vector2 = Town.SECT_COURT + ROSTER["Ши Ган"][4]
		if person.point.distance_to(bench) > 0.4:
			if person.path.is_empty() or person.path[-1] != bench:
				route.call(person,PackedVector2Array([bench]))
			person.activity = "Идёт в кузницу"
		else:
			person.meditating = phase == Period.PRACTICE
			person.activity = "Медитирует" if person.meditating else ("Отдыхает у зала" if phase == Period.REST else "Работает в кузнице")
		return
	var goal := station(person, phase, visitor)
	if person.point.distance_to(goal) > 0.2:
		if person.path.is_empty() or person.path[-1] != goal:
			route.call(person, PackedVector2Array([goal]))
		person.activity = "Идёт по двору"
		if phase == Period.LESSON:
			person.activity = "Идёт на занятие"
		elif phase == Period.PRACTICE:
			person.activity = "Идёт к месту практики"
		return
	if not person.path.is_empty() and person.path[-1] != goal:
		person.path.clear()
		person.path_index = 0
	person.meditating = phase == Period.PRACTICE
	person.face_direction(Vector2.DOWN)
	match phase:
		Period.PRACTICE:
			person.activity = "Утренняя медитация" if hour < 10.0 else "Вечерняя медитация"
		Period.REST:
			person.activity = "Работает у алхимической печи" if person.person_name == "Су Жун" and hour < 2.0 else "Отдыхает у зала"
		Period.DUTY:
			person.activity = DUTIES[person.office]
		Period.LESSON:
			if person.office == &"sect_head":
				person.activity = "Наблюдает за занятиями"
			elif person.office == &"elder":
				person.activity = "Проверяет технику ветви"
			else:
				var pupil := person.office == &"disciple"
				var other := find_member(&"mentor" if pupil else &"disciple", school_of(person))
				if other == null:
					person.activity = "Повторяет приёмы в одиночку"
				elif not ready(other, visitor):
					person.activity = "Ждёт · " + other.person_name
				else:
					person.face_direction(other.point - person.point)
					person.activity = ("Учится · " if pupil else "Обучает · ") + other.person_name

func ready(person: Resident, visitor: Vector2) -> bool:
	return person.alive and not person.moving and not person.cultivation.breaking_through() \
		and person.point.distance_to(station(person, Period.LESSON, visitor)) <= 0.2

func teach(days: float, hour: float, speaker: Resident, visitor: Vector2, town: Town) -> void:
	active_lessons.clear()
	if period(hour) != Period.LESSON:
		return
	for pupil: Resident in members.values():
		if pupil.office != &"disciple" or not pupil.alive or pupil.task != &"sect":
			continue
		var branch := school_of(pupil)
		var mentor := find_member(&"mentor", branch)
		if mentor == null or pupil == speaker or mentor == speaker or not ready(pupil, visitor) or not ready(mentor, visitor):
			continue
		var skill := Cultivation.ability_id(branch, Cultivation.AbilityType.ATTACK)
		if mentor.cultivation.ability_mastery(skill) > pupil.cultivation.ability_mastery(skill):
			active_lessons[mentor] = pupil
			pupil.cultivation.practice_ability(skill, days, 1.0, town.terrain_bonus(pupil.point))
