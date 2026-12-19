extends RefCounted

# The floors occupy sealed parts of the ridges. Only door transitions
# can reach them. World navigation and the outside collision mesh stay intact.
const NAMES := ["Грот Тихого Лотоса", "Пещера Синего Инея",
	"Грот Тёплых Камней","Пещера Тысячи Капель","Каменное Лёгкое","Пещера Лунной Рыбы",
	"Грот Ласточек","Грот Горного Чая","Пещера Долгого Сна","Пещера Облаков",
	"Пещера Рудокопа","Пещера Белой Лисицы","Подземный Сад","Грот Красной Луны",
	"Пещера Семи Врат","Грот Зимней Сливы","Пещера Отшельника","Грот Жёлтого Яшмового Дракона",
	"Пещера Вечернего Колокола","Грот Каменного Крыла"]
const CENTERS := [Vector2(24578,85487), Vector2(24750,84850),
	Vector2(33475,70700),Vector2(21500,77700),Vector2(24190,76200),Vector2(30730,69400),
	Vector2(25920,80650),Vector2(20010,71450),Vector2(26980,65550),Vector2(21650,69450),
	Vector2(23120,82970),Vector2(22900,79580),Vector2(22500,73600),Vector2(27300,75100),
	Vector2(30200,73250),Vector2(24140,70650),Vector2(25800,71000),Vector2(31700,71800),
	Vector2(24800,79250),Vector2(25400,81740)]
const SPRING_COUNT := 10
static var DOORS := sites([Vector2(24572,85517),Vector2(24779,84931)], CENTERS.size(), Vector2(0,30))
static var FALLS := sites([Vector2(24591,85538),Vector2(24761,84920)], SPRING_COUNT, Vector2(-19,22))

static func sites(points: Array, total: int, offset: Vector2) -> Array:
	for id in range(points.size(),total):
		points.append(CENTERS[id] + offset)
	return points
const STAIRS := Vector2(0, 5.5)
const ARRIVAL := Vector2(0, 4)
const ALTAR_RADIUS := 2.0
const LOTUS_INSIGHTS := [
	"Вода стекает с лепестков, и ты понимаешь, как направить ци без усилия.",
	"В узорах инея ты различаешь пути, по которым ци собирается в одной точке.",
	"Камень хранит тепло после заката. Так и ци остаётся в ладонях после выдоха.",
	"Следуя ритму капель, ты выравниваешь дыхание.",
	"В расщелинах дышит ветер. Ты чувствуешь, как расширяются каналы ци.",
	"В отражении луны мелькает рыба. Течение ци меняется вслед за её поворотом.",
	"Ласточки скользят между скалами. Ты находишь короткий путь для ци.",
	"Запах чайных листьев помогает сосредоточиться на движении ци.",
	"Даже во сне дыхание не прерывается. Ты учишься сохранять течение ци без усилий.",
	"Облако на миг закрывает солнце. Мысли тоже проходят, и ты вновь слышишь дыхание.",
	"Следы кирки сходятся в одну точку. Ты собираешь ци так же точно.",
	"Лисий след обрывается у камня. Ты замечаешь, где теряешь ци.",
	"Корни огибают камни. Ты направляешь ци мимо напряжённых мышц.",
	"Красное сияние гаснет. Ты ощущаешь слабый ток ци в темноте.",
	"Семь глубоких вдохов помогают открыть путь застоявшейся ци.",
	"Слива цветёт на холоде. Ты сохраняешь тепло в даньтяне.",
	"На стене остались зарубки отшельника. Ты повторяешь его счёт вдохов.",
	"Яшмовая жила изгибается вдоль свода. Ты повторяешь её движение кистью.",
	"Вслед за звоном колокола уходит напряжение в груди.",
	"Каменное крыло отбрасывает лёгкую тень. Ты учишься дозировать силу.",
]
const REGROW_DAYS := 7
const VISIT_TASKS := [&"spirit_hunt", &"vault_guard", &"vault_home", &"seek_cub", &"seek_vault", &"star_exit", &"star_search", &"star_return", &"mountain_spring", &"mountain_door", &"cave_plant", &"cave_lotus", &"cave_exit", &"mountain_home"]
const INDOOR_TASKS := [&"cave_plant", &"cave_lotus", &"cave_exit"]
const PRACTICE_TIME := 90.0
const HERBS := ["Лилия ясности", "Киноварная ягода"]
const DESCRIPTIONS := ["До +45 познания активной техники.", "Восстанавливает по 50% от максимума здоровья и ци."]
# Shared harvest IDs. All springs come first, then one plant in each cave.
static var SPOTS := plant_sites()
static var KINDS := range(SPRING_COUNT).map(func(i): return 1-i%2) + range(CENTERS.size()).map(func(i): return i%2)

static func plant_sites() -> Array:
	var points := FALLS.map(func(p): return p + Vector2(-2.2,1.3))
	for id in CENTERS.size():
		points.append(CENTERS[id] + Vector2(-6 if id%2 == 0 else 6,0))
	return points

static func empty_stock() -> PackedInt32Array:
	return PackedInt32Array([0, 0])

static func new_harvest() -> PackedInt32Array:
	var days := PackedInt32Array()
	days.resize(SPOTS.size())
	return days

static func lotus_at(point: Vector2) -> int:
	for id in CENTERS.size():
		if point.distance_squared_to(CENTERS[id]) <= ALTAR_RADIUS * ALTAR_RADIUS:
			return id
	return -1

static func cave_at(point: Vector2) -> int:
	for i in CENTERS.size():
		var offset: Vector2 = point - CENTERS[i]
		if absf(offset.x) > 9.4 or absf(offset.y) > 6.5:
			continue
		if absf(offset.x) <= 1.1 and offset.y >= 4.0:
			return i
		if ((offset - Vector2(0, 0.65)) / Vector2(9.4, 4.35)).length_squared() <= 1.0:
			return i
	return -1

static func surface(point: Vector2) -> Vector2:
	var id := cave_at(point)
	return DOORS[id] if id >= 0 else point

static func nearby_plant(point: Vector2, ready_on: PackedInt32Array, day: int, reach: float) -> int:
	for i in SPOTS.size():
		if ready_on[i] <= day and point.distance_squared_to(SPOTS[i]) <= reach * reach:
			return i
	return -1

static func harvest(spot: int, stock: PackedInt32Array, ready_on: PackedInt32Array, day: int) -> bool:
	if spot < 0 or ready_on[spot] > day:
		return false
	stock[KINDS[spot]] += 1
	ready_on[spot] = day + REGROW_DAYS
	return true

static func nearby_door(point: Vector2, reach: float) -> int:
	var inside := cave_at(point)
	if inside >= 0:
		return inside if point.distance_to(CENTERS[inside] + STAIRS) <= 2.0 else -1
	for i in DOORS.size():
		if point.distance_to(DOORS[i]) <= reach:
			return i
	return -1
